#include "layout/layout_engine.h"

#include "layout/box_builder.h"
#include "layout/box_model.h"
#include "layout/inline_content.h"
#include "platform/clock.h"
#include "platform/trace.h"

namespace mh::layout {

namespace {

using style::Keyword;

void extendOverflow(const Box& box, LayoutUnit x, LayoutUnit y, OverflowBounds& extent)
{
    if (hasBlockContainerStorage(box.kind) && box.childrenInline()) {
        if (const InlineContent* content = asBlock(&box)->inlineContent) {
            for (const FragmentItem& fragment : content->fragments) {
                if (fragment.type == FragmentType::Text || fragment.type == FragmentType::InlineBox)
                    extent.include(x + fragment.x, y + fragment.y, fragment.width, fragment.height);
            }
        }
    }
    for (Box* child = box.firstChild; child; child = child->next) {
        if (child->has(kBoxCollapsedCell) || isViewportFixed(*child))
            continue;
        if (child->kind == BoxKind::Text || child->kind == BoxKind::LineBreak)
            continue;
        if (child->kind == BoxKind::Inline) {
            extendOverflow(*child, x, y, extent);
            continue;
        }
        LayoutUnit childX = x + child->x;
        LayoutUnit childY = y + child->y;
        extent.include(childX, childY, child->width, child->height);
        const bool clipped = child->has(kBoxClipsOverflow | kBoxClippedTableSpan);
        const bool transformed = hasBoxTransform(*child);
        const bool cacheable = !clipped && !child->has(kBoxNeedsLayout | kBoxChildNeedsLayout)
            && (child->kind == BoxKind::Block || child->kind == BoxKind::Flex || child->kind == BoxKind::Grid);
        if (!cacheable && !transformed) {
            if (!clipped)
                extendOverflow(*child, childX, childY, extent);
            continue;
        }
        OverflowBounds local { child->width, child->height, LayoutUnit(), LayoutUnit() };
        auto* flow = cacheable ? static_cast<FlowBox*>(child) : nullptr;
        if (flow && flow->has(kBoxOverflowValid)) {
            local = flow->overflow;
        } else if (!clipped) {
            extendOverflow(*child, LayoutUnit(), LayoutUnit(), local);
            if (flow) {
                flow->overflow = local;
                flow->flags |= kBoxOverflowValid;
            }
        }
        if (transformed) {
            const auto bounds = boxTransform(*child, childX.toFloat(), childY.toFloat()).bounds(
                (childX + local.left).toFloat(), (childY + local.top).toFloat(),
                (local.right - local.left).toFloat(), (local.bottom - local.top).toFloat());
            if (isfinite(bounds.x) && isfinite(bounds.y) && isfinite(bounds.width) && isfinite(bounds.height))
                extent.include(LayoutUnit::fromFloat(bounds.x), LayoutUnit::fromFloat(bounds.y),
                    LayoutUnit::fromFloat(bounds.width), LayoutUnit::fromFloat(bounds.height));
        } else {
            extent.left = minUnit(extent.left, childX + local.left);
            extent.top = minUnit(extent.top, childY + local.top);
            extent.right = maxUnit(extent.right, childX + local.right);
            extent.bottom = maxUnit(extent.bottom, childY + local.bottom);
        }
    }
}

bool scrollsAxis(Keyword overflow)
{
    return overflow == Keyword::Hidden || overflow == Keyword::Scroll || overflow == Keyword::Auto || overflow == Keyword::Overlay;
}

struct ScrollDirections {
    bool fromRight;
    bool fromBottom;
};

ScrollDirections scrollDirections(const Box& box)
{
    const auto writingMode = box.computed().text().writingMode;
    const bool horizontal = writingMode == Keyword::HorizontalTb;
    return { horizontal ? box.has(kBoxRtl) : writingMode == Keyword::VerticalRl || writingMode == Keyword::SidewaysRl,
        !horizontal && (box.has(kBoxRtl) != (writingMode == Keyword::SidewaysLr)) };
}

void scrollGeometry(const Box& box, LayoutUnit& x, LayoutUnit& y)
{
    OverflowBounds extent { box.border.left, box.border.top, box.border.left + box.padding.left, box.border.top + box.padding.top };
    extendOverflow(box, LayoutUnit(), LayoutUnit(), extent);
    const auto direction = scrollDirections(box);
    LayoutUnit zero;
    x = direction.fromRight
        ? minUnit(zero, extent.left - box.padding.left - box.border.left)
        : maxUnit(zero, extent.right + box.padding.right - (box.width - box.border.right));
    y = direction.fromBottom
        ? minUnit(zero, extent.top - box.padding.top - box.border.top)
        : maxUnit(zero, extent.bottom + box.padding.bottom - (box.height - box.border.bottom));
}

StickyAxis stickyAxis(const Length& insetStart, const Length& insetEnd, LayoutUnit size,
    LayoutUnit position, LayoutUnit portStart, LayoutUnit portSize,
    LayoutUnit containingStart, LayoutUnit containingEnd, bool reversed)
{
    if (insetStart.isAuto() && insetEnd.isAuto())
        return {};
    const LayoutUnit zero;
    LayoutUnit start = insetStart.isAuto() ? zero : resolveLength(insetStart, portSize);
    LayoutUnit end = insetEnd.isAuto() ? zero : resolveLength(insetEnd, portSize);
    const LayoutUnit shortage = maxUnit(zero, size + start + end - portSize);
    if (reversed)
        start -= shortage;
    else
        end -= shortage;
    return { portStart + start - position, portStart + portSize - end - position - size,
        minUnit(zero, containingStart), maxUnit(zero, containingEnd), !insetStart.isAuto(), !insetEnd.isAuto() };
}

}

LayoutUnit StickyAxis::offset(LayoutUnit scroll) const
{
    LayoutUnit offset;
    if (hasEnd)
        offset = minUnit(offset, scroll + end);
    if (hasStart)
        offset = maxUnit(offset, scroll + start);
    return maxUnit(minimum, minUnit(maximum, offset));
}

namespace {

template <typename Visit> void forEachBox(Box* root, Visit&& visit)
{
    for (Box* box = root; box;) {
        visit(*box);
        if (box->firstChild) {
            box = box->firstChild;
            continue;
        }
        while (box && !box->next)
            box = box->parent;
        if (box)
            box = box->next;
    }
}

const dom::ElementData* styleOwner(const Box& box)
{
    dom::Node* node = box.node;
    if (node && !dom::isElement(node))
        node = node->parent;
    return node && dom::isElement(node) ? dom::data(dom::asElement(node)) : nullptr;
}

bool transformChanged(const style::StyleVisualData& previous, const style::StyleVisualData& next)
{
    return !(previous.transform == next.transform && previous.translate == next.translate
        && previous.rotate == next.rotate && previous.scale == next.scale
        && previous.transformOrigin == next.transformOrigin && previous.transformBox == next.transformBox);
}

bool onlyLayerChanged(const ComputedStyle& previous, const ComputedStyle& next)
{
    if (previous.flags != next.flags || previous.effectiveZoom != next.effectiveZoom
        || previous.inheritedCustom != next.inheritedCustom || previous.plainCustom != next.plainCustom)
        return false;
    for (u32 i = 0; i < style::kStyleGroupCount; ++i) {
        if (i != static_cast<u32>(style::StyleGroup::Visual) && previous.groups[i] != next.groups[i])
            return false;
    }
    auto visual = previous.visual();
    const auto& replacement = next.visual();
    visual.opacity = replacement.opacity;
    visual.transform = replacement.transform;
    visual.transformOrigin = replacement.transformOrigin;
    visual.transformBox = replacement.transformBox;
    visual.translate = replacement.translate;
    visual.rotate = replacement.rotate;
    visual.scale = replacement.scale;
    return visual.equals(replacement);
}

bool onlyDimensionsChanged(const ComputedStyle& previous, const ComputedStyle& next)
{
    constexpr u32 generated = style::kStyleHasBefore | style::kStyleHasAfter | style::kStyleHasMarker
        | style::kStyleHasFirstLine | style::kStyleHasFirstLetter;
    if (previous.flags != next.flags || (next.flags & generated) || previous.effectiveZoom != next.effectiveZoom)
        return false;
    for (u32 i = 0; i < style::kStyleGroupCount; ++i) {
        if (i != static_cast<u32>(style::StyleGroup::Box) && i != static_cast<u32>(style::StyleGroup::Surround)
            && previous.groups[i] != next.groups[i])
            return false;
    }
    if (&previous.box() == &next.box())
        return true;
    auto box = previous.box();
    box.width = next.box().width;
    box.height = next.box().height;
    box.minWidth = next.box().minWidth;
    box.maxWidth = next.box().maxWidth;
    box.minHeight = next.box().minHeight;
    box.maxHeight = next.box().maxHeight;
    return box.equals(next.box());
}

bool carriesElementStyle(const Box& box)
{
    return box.node && dom::isElement(box.node) && box.kind != BoxKind::Text && !box.has(kBoxAnonymous | kBoxGenerated);
}

}

LayoutEngine::LayoutEngine(text::FontContext& fonts)
    : m_context(fonts, m_shaper)
{
}

LayoutEngine::~LayoutEngine()
{
    clear();
}

void LayoutEngine::clear()
{
    if (m_root)
        destroyTree(m_root);
    reset();
}

void LayoutEngine::reset()
{
    m_scrollLimits.clear();
    m_styleBoxes.clear();
    m_root = nullptr;
    m_retainedBoxes = false;
    m_reusedBoxes = 0;
    m_contentWidth = LayoutUnit();
    m_contentHeight = LayoutUnit();
    m_hasFixedContent = false;
    m_hasStickyContent = false;
    m_context.outOfFlow.clear();
    m_context.gridContainingBlocks.clear();
}

void LayoutEngine::build(dom::Document& document, style::StyleResolver& resolver)
{
    const bool hasTopLayer = !document.topLayer().isEmpty();
    const bool retain = m_root && !document.layoutTreeInvalid() && !document.hasShadowRoots() && !hasTopLayer && !m_hadTopLayer;
    Box* previous = retain ? m_root : nullptr;
    if (retain)
        reset();
    else
        clear();
    m_hadTopLayer = hasTopLayer;
    BoxBuilder builder(resolver, m_context.replacedContent());
    m_root = builder.build(document, retain);
    document.advanceLayoutEpoch();
    if (previous)
        destroyTree(previous);
    m_reusedBoxes = builder.reusedBoxes();
    m_retainedBoxes = m_reusedBoxes > 0;
    m_hasSizeContainers = resolver.hasSizeContainers();
    forEachBox(m_root, [&](Box& box) {
        m_hasFixedContent |= box.has(kBoxFixed);
        m_hasStickyContent |= box.has(kBoxSticky);
        if (const auto* owner = styleOwner(box)) {
            auto entry = m_styleBoxes.add(owner, nullptr);
            box.nextForStyleOwner = *entry.value;
            *entry.value = &box;
        }
    });
}

void LayoutEngine::layout(LayoutUnit width, LayoutUnit height)
{
    if (!m_root)
        return;
    m_context.incremental = m_retainedBoxes && width == m_context.viewportWidth() && height == m_context.viewportHeight();
    m_retainedBoxes = false;
    layoutTree(width, height);
}

void LayoutEngine::layoutTree(LayoutUnit width, LayoutUnit height)
{
    m_context.setViewport(width, height);
    ++m_context.paintOrderRevision;
    if (!m_context.incremental)
        ++m_context.pass;
    m_context.reusedSubtrees = 0;
    m_context.measuredSubtrees = 0;
    m_context.outOfFlow.clear();
    m_context.gridContainingBlocks.clear();
    Box& viewport = *m_root;
    viewport.x = LayoutUnit();
    viewport.y = LayoutUnit();
    viewport.width = width;
    viewport.height = height;
    viewport.margin = {};
    viewport.border = {};
    viewport.padding = {};
    ExclusionSpace exclusions;
    BlockSpace space { width, height, LayoutUnit(), LayoutUnit(), &exclusions, height };
    BlockResult result {};
    layoutBlockFlow(viewport, m_context, space, result);
    viewport.height = height;
    layoutOutOfFlowDescendants(viewport, m_context);
    m_context.outOfFlow.clear();
    m_context.gridContainingBlocks.clear();
    m_context.scratch().reset();
    measureContent();
    m_context.incremental = false;
    const u64 now = platform::monotonicMilliseconds();
    if (m_context.reusedSubtrees && now >= m_nextSubtreeReport) {
        m_nextSubtreeReport = now + 1000;
        platform::trace::event("layout.subtrees", platform::trace::navigation(),
            "measured=%u reused=%u boxes=%u", m_context.measuredSubtrees, m_context.reusedSubtrees, m_reusedBoxes);
    }
}

void LayoutEngine::measureContent()
{
    m_scrollLimits.clear();
    OverflowBounds extent { m_root->width, m_root->height, LayoutUnit(), LayoutUnit() };
    extendOverflow(*m_root, LayoutUnit(), LayoutUnit(), extent);
    m_contentWidth = extent.right;
    m_contentHeight = extent.bottom;
}

bool LayoutEngine::restyle(const style::StyleResolver::RestyledElements& restyled, const style::StyleResolver::GeneratedRestyles& generated)
{
    if (!m_root)
        return false;
    if (restyled.isEmpty() && generated.isEmpty())
        return true;
    struct Update {
        Box* box;
        ComputedStyle* style;
        bool measure;
        bool transform;
        bool retainContent;
    };
    Vector<Update, Pool::Layout> updates;
    bool compatible = true;
    bool overflowChanged = false;
    bool geometryChanged = false;
    auto collect = [&](const dom::ElementData* owner, const StyleRef& previous, ComputedStyle* next, bool pseudoElement) {
        if (!compatible)
            return;
        if (!next || !previous || previous->display() != next->display()) {
            compatible = false;
            return;
        }
        auto* head = m_styleBoxes.find(owner);
        if (!head)
            return;
        bool measure = affectsLayout(*previous, *next);
        if (measure && (m_hasSizeContainers || !onlyDimensionsChanged(*previous, *next))) {
            compatible = false;
            return;
        }
        const auto* layer = pseudoElement ? nullptr : static_cast<const Box*>(owner->box);
        const bool retainLayer = !measure && layer && layer->supportsPaintRecords()
            && (hasBoxTransform(*layer) || layer->has(kBoxFixed))
            && onlyLayerChanged(*previous, *next);
        for (Box* box = *head; box; box = box->nextForStyleOwner) {
            if (box->style.get() != previous.get()) {
                if (!pseudoElement && carriesElementStyle(*box)) {
                    compatible = false;
                    return;
                }
                continue;
            }
            geometryChanged |= measure;
            const auto& previousVisual = previous->visual();
            const auto& nextVisual = next->visual();
            const bool transform = &previousVisual != &nextVisual && hasBoxTransform(*box)
                && transformChanged(previousVisual, nextVisual);
            overflowChanged |= transform;
            const bool retainContent = retainLayer && (box == layer || (box->kind == BoxKind::Text && box->parent == layer));
            updates.push({ box, next, measure, transform, retainContent });
        }
    };
    restyled.forEach([&](const dom::ElementData* owner, const StyleRef& previous) {
        collect(owner, previous, static_cast<ComputedStyle*>(const_cast<void*>(owner->style)), false);
    });
    for (const auto& restyle : generated)
        collect(restyle.owner, restyle.previous, restyle.next.get(), true);
    if (!compatible)
        return false;
    for (const Update& update : updates) {
        if (!update.retainContent)
            update.box->invalidatePaint();
        else if (update.box->kind != BoxKind::Text && update.box->parent)
            update.box->parent->invalidatePaint();
        const auto& visual = update.box->computed().visual();
        const auto& replacement = update.style->visual();
        if (!update.retainContent && ((visual.opacity < 1) != (replacement.opacity < 1)
            || visual.backfaceVisibility != replacement.backfaceVisibility || !(visual.clipPath == replacement.clipPath)))
            ++m_context.paintOrderRevision;
        update.box->style = StyleRef::retain(update.style);
        if (update.measure)
            update.box->invalidateGeometry();
        if (update.transform) {
            for (Box* ancestor = update.box->parent; ancestor; ancestor = ancestor->parent)
                ancestor->flags &= ~kBoxOverflowValid;
        }
    }
    if (geometryChanged) {
        platform::trace::Scope timing("layout.reflow", platform::trace::navigation());
        m_context.incremental = true;
        layoutTree(m_root->width, m_root->height);
    } else if (overflowChanged) {
        measureContent();
    }
    return true;
}

LayoutEngine::ScrollLimits LayoutEngine::measureScroll(const Box& box)
{
    if (const auto* cached = m_scrollLimits.find(&box))
        return *cached;
    ScrollLimits limits;
    scrollGeometry(box, limits.x, limits.y);
    if (box.has(kBoxClipsOverflow))
        m_scrollLimits.set(&box, limits);
    return limits;
}

void LayoutEngine::scrollExtent(const Box& box, LayoutUnit& width, LayoutUnit& height)
{
    const auto limits = measureScroll(box);
    width = box.width - box.border.horizontal() + maxUnit(limits.x, -limits.x);
    height = box.height - box.border.vertical() + maxUnit(limits.y, -limits.y);
}

void LayoutEngine::scrollRange(const Box& box, LayoutUnit& x, LayoutUnit& y)
{
    x = y = LayoutUnit();
    if (!box.has(kBoxClipsOverflow) || box.kind == BoxKind::Inline || !dom::isElement(box.node))
        return;
    const auto limits = measureScroll(box);
    x = scrollsAxis(box.computed().box().overflowX) ? limits.x : LayoutUnit();
    y = scrollsAxis(box.computed().box().overflowY) ? limits.y : LayoutUnit();
}

void LayoutEngine::scrollOffset(const Box& box, float& x, float& y)
{
    const auto* data = box.has(kBoxClipsOverflow) && dom::isElement(box.node) ? dom::data(dom::asElement(box.node)) : nullptr;
    x = data ? data->scrollX : 0;
    y = data ? data->scrollY : 0;
}

static bool stickyGeometry(const Box& box, BoxGeometry& bounds)
{
    if (box.kind != BoxKind::Inline) {
        bounds = { box.x, box.y, box.width, box.height };
        return true;
    }
    const auto* block = box.parent;
    while (block && !(hasBlockContainerStorage(block->kind) && block->childrenInline()))
        block = block->parent;
    const auto* content = block ? asBlock(block)->inlineContent : nullptr;
    if (!content)
        return false;
    bool hasFragments = false;
    LayoutUnit right, bottom;
    for (const auto& fragment : content->fragments) {
        if (fragment.type != FragmentType::InlineBox || fragment.box != &box)
            continue;
        if (!hasFragments) {
            bounds.x = fragment.x;
            bounds.y = fragment.y;
            right = fragment.x + fragment.width;
            bottom = fragment.y + fragment.height;
            hasFragments = true;
            continue;
        }
        bounds.x = minUnit(bounds.x, fragment.x);
        bounds.y = minUnit(bounds.y, fragment.y);
        right = maxUnit(right, fragment.x + fragment.width);
        bottom = maxUnit(bottom, fragment.y + fragment.height);
    }
    bounds.width = right - bounds.x;
    bounds.height = bottom - bounds.y;
    return hasFragments;
}

static void computeStickyOffset(const Box& box, float scrollX, float scrollY, LayoutUnit& x, LayoutUnit& y,
    LayoutUnit ancestorX, LayoutUnit ancestorY, StickyConstraint* constraint = nullptr)
{
    if (!box.has(kBoxSticky) || !box.parent)
        return;
    BoxGeometry bounds {};
    if (!stickyGeometry(box, bounds))
        return;

    struct Ancestor {
        const Box* box;
        LayoutUnit distanceX;
        LayoutUnit distanceY;
    };
    Vector<Ancestor, Pool::Layout> stickyAncestors;
    LayoutUnit positionX = bounds.x + ancestorX, positionY = bounds.y + ancestorY;
    const Box* port = box.parent;
    bool pinned = false;
    for (; port->parent; port = port->parent) {
        if (port->has(kBoxClipsOverflow) && (scrollsAxis(port->computed().box().overflowX)
                || scrollsAxis(port->computed().box().overflowY)))
            break;
        if (isViewportFixed(*port)) {
            scrollX = scrollY = 0;
            pinned = true;
        }
        if (port->kind == BoxKind::Inline)
            continue;
        if (port->has(kBoxSticky))
            stickyAncestors.push({ port, positionX, positionY });
        positionX += port->x;
        positionY += port->y;
    }
    if (port->kind != BoxKind::Viewport)
        LayoutEngine::scrollOffset(*port, scrollX, scrollY);
    const LayoutUnit width = port->width - port->border.horizontal();
    const LayoutUnit height = port->height - port->border.vertical();
    const LayoutUnit portScrollX = LayoutUnit::fromFloat(scrollX);
    const LayoutUnit portScrollY = LayoutUnit::fromFloat(scrollY);
    auto compute = [&](const Box& sticky, LayoutUnit startX, LayoutUnit startY, LayoutUnit& dx, LayoutUnit& dy) {
        BoxGeometry rect {};
        if (!stickyGeometry(sticky, rect))
            return;
        const Box* containing = sticky.parent;
        while (containing->kind == BoxKind::Inline)
            containing = containing->parent;
        const auto& inset = sticky.computed().surround();
        const LayoutUnit left = containing->border.left + containing->padding.left;
        const LayoutUnit top = containing->border.top + containing->padding.top;
        const LayoutUnit right = containing->width - containing->border.right - containing->padding.right;
        const LayoutUnit bottom = containing->height - containing->border.bottom - containing->padding.bottom;
        const auto direction = scrollDirections(*containing);
        const auto horizontal = stickyAxis(inset.left, inset.right, rect.width, startX, port->border.left, width,
            left - rect.x + sticky.margin.left, right - rect.x - rect.width - sticky.margin.right,
            direction.fromRight);
        const auto vertical = stickyAxis(inset.top, inset.bottom, rect.height, startY, port->border.top, height,
            top - rect.y + sticky.margin.top, bottom - rect.y - rect.height - sticky.margin.bottom,
            direction.fromBottom);
        dx += horizontal.offset(portScrollX);
        dy += vertical.offset(portScrollY);
        if (constraint && &sticky == &box && stickyAncestors.isEmpty() && (!pinned || port->kind != BoxKind::Viewport))
            *constraint = { port, horizontal, vertical };
    };
    for (usize index = stickyAncestors.size(); index > 0; --index) {
        const auto& ancestor = stickyAncestors[index - 1];
        compute(*ancestor.box, positionX - ancestor.distanceX, positionY - ancestor.distanceY, positionX, positionY);
    }
    compute(box, positionX, positionY, x, y);
}

void LayoutEngine::stickyOffset(const Box& box, float scrollX, float scrollY, LayoutUnit& x, LayoutUnit& y)
{
    computeStickyOffset(box, scrollX, scrollY, x, y, LayoutUnit(), LayoutUnit());
}

bool LayoutEngine::stickyConstraint(const Box& box, float scrollX, float scrollY, StickyConstraint& constraint)
{
    LayoutUnit x, y;
    constraint = {};
    computeStickyOffset(box, scrollX, scrollY, x, y, LayoutUnit(), LayoutUnit(), &constraint);
    return constraint.port;
}

void LayoutEngine::inlineStickyOffset(const Box* box, float scrollX, float scrollY, LayoutUnit& x, LayoutUnit& y)
{
    Vector<const Box*, Pool::Layout> stack;
    for (; box && box->kind == BoxKind::Inline; box = box->parent) {
        if (box->has(kBoxSticky))
            stack.push(box);
    }
    LayoutUnit dx, dy;
    for (usize index = stack.size(); index > 0; --index)
        computeStickyOffset(*stack[index - 1], scrollX, scrollY, dx, dy, dx, dy);
    x += dx;
    y += dy;
}

PlaneTransform LayoutEngine::absoluteTransform(const Box& box, float scrollX, float scrollY)
{
    return absoluteSpatialTransform(box, scrollX, scrollY).project();
}

SpatialTransform LayoutEngine::absoluteSpatialTransform(const Box& box, float scrollX, float scrollY, bool viewportTranslation)
{
    const auto context = spatialContext(box, scrollX, scrollY, nullptr);
    return viewportTranslation ? context.viewportTransform(scrollX, scrollY) : context.transform;
}

SpatialContext LayoutEngine::spatialContext(const Box& box, float scrollX, float scrollY, const SpatialContext* ancestor)
{
    Vector<const Box*, Pool::Layout> ancestors;
    const Box* fixed = nullptr;
    bool reuse = false;
    const Box* localOrigin = ancestor ? ancestor->localOrigin : nullptr;
    for (auto* current = &box; current; current = current->parent) {
        if (fixed && current == localOrigin)
            break;
        ancestors.push(current);
        if (!fixed && ancestor && ancestor->box == current && current->kind != BoxKind::Inline) {
            reuse = true;
            break;
        }
        if (isViewportFixed(*current))
            fixed = current;
        if (current->kind == BoxKind::Inline) {
            while (current->parent && current->parent->kind == BoxKind::Inline)
                current = current->parent;
        }
    }
    SpatialTransform result;
    bool inFixed = !fixed;
    for (usize index = ancestors.size(); index > 0; --index) {
        const auto* current = ancestors[index - 1];
        if (current->kind == BoxKind::Inline) {
            LayoutUnit x, y;
            inlineStickyOffset(current, scrollX, scrollY, x, y);
            result = result.translated(x.toFloat(), y.toFloat());
            continue;
        }
        if (reuse && index == ancestors.size()) {
            result = ancestor->transform;
        } else {
            LayoutUnit x = current->x, y = current->y;
            inFixed |= current == fixed;
            stickyOffset(*current, scrollX, scrollY, x, y);
            result = result.translated(x.toFloat(), y.toFloat());
            if (hasBoxTransform(*current))
                result = result * boxSpatialTransform(*current);
        }
        if (current != &box) {
            if (!preserves3D(*current))
                result = result.flattened();
            if (hasPerspective(*current))
                result = result * childPerspective(*current);
            float ownScrollX, ownScrollY;
            scrollOffset(*current, ownScrollX, ownScrollY);
            if (inFixed && (ownScrollX || ownScrollY))
                result = result.translated(-ownScrollX, -ownScrollY);
        }
    }
    return { &box, result, !localOrigin && (fixed || (reuse && ancestor->fixed)), localOrigin };
}

bool LayoutEngine::absoluteGeometry(const Box& box, BoxGeometry& geometry, float scrollX, float scrollY)
{
    if (box.kind == BoxKind::Text || box.kind == BoxKind::Inline || box.kind == BoxKind::LineBreak)
        return false;
    const auto bounds = absoluteTransform(box, scrollX, scrollY).bounds(0, 0, box.width.toFloat(), box.height.toFloat());
    const auto unit = [](float value) {
        if (value >= LayoutUnit::max().toFloat()) return LayoutUnit::max();
        if (value <= LayoutUnit::min().toFloat()) return LayoutUnit::min();
        return isfinite(value) ? LayoutUnit::fromFloat(value) : LayoutUnit();
    };
    geometry = { unit(bounds.x), unit(bounds.y), unit(bounds.width), unit(bounds.height) };
    return true;
}

}
