#include "layout/layout_engine.h"

#include "layout/algorithms.h"
#include "layout/box_builder.h"
#include "layout/box_model.h"
#include "dom/form_control.h"
#include "layout/inline_content.h"
#include "platform/clock.h"
#include "platform/trace.h"
#include "platform/system_memory.h"

namespace mh::layout {

namespace {

using style::Keyword;

struct EscapingBox {
    const Box* box;
    const Box* container;
    LayoutUnit x;
    LayoutUnit y;
};

class OverflowMeasure {
public:
    void extend(const Box& box, LayoutUnit x, LayoutUnit y, OverflowBounds& extent)
    {
        const usize first = m_escaping.size();
        if (hasBlockContainerStorage(box.kind) && box.childrenInline()) {
            if (const InlineContent* content = asBlock(&box)->inlineContent) {
                for (const FragmentItem& fragment : content->fragments) {
                    if (fragment.type == FragmentType::Text || fragment.type == FragmentType::InlineBox)
                        extent.include(x + fragment.x, y + fragment.y, fragment.width, fragment.height);
                    else if (fragment.type == FragmentType::Line)
                        extent.include(x + fragment.x, y + fragment.y, LayoutUnit(), fragment.height);
                }
            }
        }
        for (Box* child = box.firstChild; child; child = child->next) {
            if (child->has(kBoxCollapsedCell) || isViewportFixed(*child))
                continue;
            if (child->kind == BoxKind::Text || child->kind == BoxKind::LineBreak)
                continue;
            if (child->kind == BoxKind::Inline) {
                extend(*child, x, y, extent);
                continue;
            }
            if (child->isOutOfFlow()) {
                const Box* container = containingBlockFor(*child);
                if (container != &box) {
                    m_escaping.push({ child, container, x, y });
                    continue;
                }
            }
            include(*child, x, y, extent);
        }
        usize kept = first;
        for (usize index = first; index < m_escaping.size(); ++index) {
            const EscapingBox escaping = m_escaping[index];
            if (escaping.container == &box)
                include(*escaping.box, escaping.x, escaping.y, extent);
            else
                m_escaping[kept++] = escaping;
        }
        m_escaping.resize(kept);
    }

private:
    void include(const Box& child, LayoutUnit x, LayoutUnit y, OverflowBounds& extent)
    {
        const LayoutUnit childX = x + child.x;
        const LayoutUnit childY = y + child.y;
        const bool clipped = child.has(kBoxClipsOverflow | kBoxClippedTableSpan);
        const bool transformed = hasBoxTransform(child);
        if (!transformed)
            extent.include(childX, childY, child.width, child.height);
        const bool cacheable = !clipped && !child.has(kBoxNeedsLayout | kBoxChildNeedsLayout)
            && (child.kind == BoxKind::Block || child.kind == BoxKind::Flex || child.kind == BoxKind::Grid);
        if (!cacheable && !transformed) {
            if (!clipped)
                extend(child, childX, childY, extent);
            return;
        }
        OverflowBounds local { child.width, child.height, LayoutUnit(), LayoutUnit() };
        auto* flow = cacheable ? static_cast<FlowBox*>(const_cast<Box*>(&child)) : nullptr;
        if (flow && flow->has(kBoxOverflowValid)) {
            local = flow->overflow;
        } else if (!clipped) {
            const usize escaping = m_escaping.size();
            extend(child, LayoutUnit(), LayoutUnit(), local);
            for (usize index = escaping; index < m_escaping.size(); ++index) {
                m_escaping[index].x += childX;
                m_escaping[index].y += childY;
            }
            if (flow && escaping == m_escaping.size()) {
                flow->overflow = local;
                flow->flags |= kBoxOverflowValid;
            }
        }
        if (transformed) {
            const auto bounds = boxTransform(child, childX.toFloat(), childY.toFloat()).bounds(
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

    Vector<EscapingBox, Pool::Layout> m_escaping;
};

bool scrollsAxis(Keyword overflow)
{
    return overflow == Keyword::Hidden || overflow == Keyword::Scroll || overflow == Keyword::Auto || overflow == Keyword::Overlay;
}

OverflowBounds inflowBounds(const Box& box)
{
    OverflowBounds bounds { box.border.left + box.padding.left, box.border.top + box.padding.top, box.border.left + box.padding.left, box.border.top + box.padding.top };
    bounds.left = minUnit(bounds.left, box.width - box.border.right - box.padding.right);
    LayoutUnit cursor = bounds.top;
    MarginStrut strut;
    const auto includeBox = [&](const Box& child) {
        LayoutUnit offsetX, offsetY;
        relativeOffset(child, box.contentWidth(), box.contentHeight(), offsetX, offsetY);
        const bool collapses = child.kind == BoxKind::Block && !child.has(kBoxNeedsLayout | kBoxFormattingRoot);
        const BlockResult* result = collapses ? &asBlock(&child)->blockResult : nullptr;
        const LayoutUnit top = child.y - offsetY;
        if (result && result->selfCollapsing) {
            strut.append(result->after);
            bounds.include(child.x - offsetX - child.margin.left, top, child.marginBoxWidth(), LayoutUnit());
        } else {
            bounds.include(child.x - offsetX - child.margin.left, top - child.margin.top, child.marginBoxWidth(), child.margin.top);
            if (child.isFloating()) {
                bounds.bottom = maxUnit(bounds.bottom, top + child.height + child.margin.bottom);
                return;
            }
            cursor = top + child.height;
            strut = {};
            if (result)
                strut.append(result->after);
            else
                strut.append(child.margin.bottom);
        }
        bounds.bottom = maxUnit(bounds.bottom, cursor + strut.sum());
    };
    if (hasBlockContainerStorage(box.kind) && box.childrenInline() && asBlock(&box)->inlineContent) {
        for (const FragmentItem& fragment : asBlock(&box)->inlineContent->fragments) {
            if (fragment.type == FragmentType::Line) {
                bounds.top = minUnit(bounds.top, fragment.y);
                bounds.bottom = maxUnit(bounds.bottom, fragment.y + fragment.height);
                continue;
            }
            LayoutUnit offsetX, offsetY;
            if (fragment.box)
                inlineRelativeOffset(*fragment.box, box, box.contentWidth(), box.contentHeight(), offsetX, offsetY);
            const LayoutUnit left = fragment.x - offsetX;
            const BoxStrut margin = fragment.type == FragmentType::Atomic ? fragment.box->margin : BoxStrut {};
            bounds.left = minUnit(bounds.left, left - margin.left);
            bounds.right = maxUnit(bounds.right, left + fragment.width + margin.right);
        }
        for (const Box* child = box.firstChild; child; child = child->next) {
            if (child->isFloating())
                includeBox(*child);
        }
        return bounds;
    }
    for (const Box* child = box.firstChild; child; child = child->next) {
        if (!child->isOutOfFlow() && child->kind != BoxKind::Text && child->kind != BoxKind::Inline && child->kind != BoxKind::LineBreak)
            includeBox(*child);
    }
    return bounds;
}

void scrollGeometry(const Box& box, LayoutUnit& x, LayoutUnit& y)
{
    OverflowBounds extent { box.border.left, box.border.top, box.border.left + box.padding.left, box.border.top + box.padding.top };
    OverflowMeasure().extend(box, LayoutUnit(), LayoutUnit(), extent);
    if (isScrollContainer(box)) {
        const auto content = inflowBounds(box);
        extent.left = minUnit(extent.left, content.left - box.padding.left);
        extent.top = minUnit(extent.top, content.top - box.padding.top);
        extent.right = maxUnit(extent.right, content.right + box.padding.right);
        extent.bottom = maxUnit(extent.bottom, content.bottom + box.padding.bottom);
    }
    const auto direction = scrollDirections(box);
    LayoutUnit zero;
    x = direction.fromRight
        ? minUnit(zero, extent.left - box.border.left)
        : maxUnit(zero, extent.right - (box.width - box.border.right));
    y = direction.fromBottom
        ? minUnit(zero, extent.top - box.border.top)
        : maxUnit(zero, extent.bottom - (box.height - box.border.bottom));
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

const dom::ElementData* findStyleOwner(const Box& box)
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
    : m_context(fonts)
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
    m_styleBoxes.clear();
    m_fixedBoxes = 0;
    m_stickyBoxes = 0;
    reset();
}

void LayoutEngine::reset()
{
    m_scrollLimits.clear();
    m_root = nullptr;
    m_retainedBoxes = false;
    m_reusedBoxes = 0;
    m_contentWidth = LayoutUnit();
    m_contentHeight = LayoutUnit();
    m_context.outOfFlow.clear();
    m_context.gridContainingBlocks.clear();
}

void LayoutEngine::build(dom::Document& document, style::StyleResolver& resolver)
{
    if (resolver.setFontUnitSource(&m_context))
        resolver.resolveDocument(document);
    const bool hasTopLayer = !document.topLayer().isEmpty();
    const bool retain = m_root && !document.layoutTreeInvalid() && !hasTopLayer && !m_hadTopLayer;
    Box* previous = retain ? m_root : nullptr;
    if (retain)
        reset();
    else
        clear();
    m_hadTopLayer = hasTopLayer;
    BoxBuilder builder(resolver, m_context);
    builder.setCountersVisible(m_countersVisible);
    m_root = builder.build(document, retain);
    if (previous)
        discardTree(previous);
    if (builder.reusedStaleCounters()) {
        discardTree(m_root);
        m_root = builder.build(document, false);
    }
    document.advanceLayoutEpoch();
    m_countersVisible = builder.readsCounters();
    m_reusedBoxes = builder.reusedBoxes();
    m_retainedBoxes = m_reusedBoxes > 0;
    m_hasSizeContainers = resolver.hasSizeContainers();
    linkStyleOwners();
}

void LayoutEngine::invalidateStickyPaint()
{
    for (Box* box = m_root; box;) {
        if (box->has(kBoxSticky))
            box->invalidatePaint();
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

void LayoutEngine::linkStyleOwners()
{
    for (Box* box = m_root; box;) {
        const bool linked = box->styleOwner;
        if (const auto* owner = linked ? nullptr : findStyleOwner(*box)) {
            if (!m_styleBoxes.tryGrow()) {
                platform::reportShortage(0);
                return;
            }
            m_fixedBoxes += box->has(kBoxFixed);
            m_stickyBoxes += box->has(kBoxSticky);
            Box*& head = *m_styleBoxes.add(owner, nullptr).value;
            box->styleOwner = owner;
            box->nextForStyleOwner = head;
            if (head)
                head->previousForStyleOwner = box;
            head = box;
        }
        if (box->firstChild && !linked) {
            box = box->firstChild;
            continue;
        }
        while (box && !box->next)
            box = box->parent;
        if (box)
            box = box->next;
    }
}

void LayoutEngine::unlinkStyleOwner(Box& box)
{
    if (!box.styleOwner)
        return;
    m_fixedBoxes -= box.has(kBoxFixed);
    m_stickyBoxes -= box.has(kBoxSticky);
    if (box.nextForStyleOwner)
        box.nextForStyleOwner->previousForStyleOwner = box.previousForStyleOwner;
    if (box.previousForStyleOwner)
        box.previousForStyleOwner->nextForStyleOwner = box.nextForStyleOwner;
    else if (box.nextForStyleOwner)
        m_styleBoxes.set(box.styleOwner, box.nextForStyleOwner);
    else
        m_styleBoxes.remove(box.styleOwner);
}

void LayoutEngine::discardTree(Box* root)
{
    forEachBox(root, [&](Box& box) { unlinkStyleOwner(box); });
    destroyTree(root);
}

void LayoutEngine::layout(LayoutUnit width, LayoutUnit height)
{
    if (!m_root)
        return;
    if (!m_retainedBoxes || width != m_context.viewportWidth() || height != m_context.viewportHeight()) {
        ++m_context.pass;
        forEachBox(m_root, [](Box& box) { box.flags |= kBoxNeedsLayout; });
    }
    m_retainedBoxes = false;
    layoutTree(width, height);
}

void LayoutEngine::setRevealedHeight(LayoutUnit height)
{
    if (height == m_context.revealedHeight())
        return;
    m_context.setRevealedHeight(height);
    if (m_root && m_fixedBoxes) {
        forEachBox(m_root, [](Box& box) {
            if (box.has(kBoxFixed))
                box.invalidateGeometry();
        });
    }
}

void LayoutEngine::layoutTree(LayoutUnit width, LayoutUnit height)
{
    m_context.setViewport(width, height);
    ++m_context.paintOrderRevision;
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
    OverflowMeasure().extend(*m_root, LayoutUnit(), LayoutUnit(), extent);
    m_contentWidth = extent.right;
    m_contentHeight = extent.bottom;
}

bool LayoutEngine::usesNodes(const dom::DetachedTree& tree) const
{
    for (const auto* data : tree.data()) {
        if (data->box || (!m_styleBoxes.isEmpty() && m_styleBoxes.contains(data)))
            return true;
    }
    for (const auto* node : tree.nodes()) {
        if (node->type == LXB_DOM_NODE_TYPE_TEXT && node->user)
            return true;
    }
    return false;
}

void LayoutEngine::invalidateElementPaint(const dom::ElementData* owner)
{
    Box* const* head = m_styleBoxes.find(owner);
    for (Box* box = head ? *head : nullptr; box; box = box->nextForStyleOwner)
        box->invalidatePaint();
}

void LayoutEngine::invalidateDecoratedText(const dom::ElementData* owner)
{
    invalidateElementPaint(owner);
    Box* const* head = m_styleBoxes.find(owner);
    for (Box* root = head ? *head : nullptr; root; root = root->nextForStyleOwner) {
        for (Box* box = root->firstChild; box;) {
            if (box->supportsPaintRecords())
                static_cast<PaintRecordBox*>(box)->clearPaintRecords();
            if (box->firstChild) {
                box = box->firstChild;
                continue;
            }
            while (box != root && !box->next)
                box = box->parent;
            box = box == root ? nullptr : box->next;
        }
    }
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
        if (!update.retainContent && (hasStackingEffect(update.box->computed()) != hasStackingEffect(*update.style)
            || !(visual.clipPath == replacement.clipPath)))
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
        layoutTree(m_root->width, m_root->height);
    } else if (overflowChanged) {
        measureContent();
    }
    return true;
}

void LayoutEngine::adoptStyles(dom::Document& document, const style::StyleResolver::RestyledElements& restyled)
{
    if (!m_root || document.layoutTreeInvalid())
        return;
    restyled.forEach([&](const dom::ElementData* owner, const StyleRef& previous) {
        const auto* principal = static_cast<const Box*>(owner->box);
        auto* next = static_cast<ComputedStyle*>(const_cast<void*>(owner->style));
        if (!principal || principal->style.get() == next)
            return;
        Box* const* head = m_styleBoxes.find(owner);
        if (!head || m_hasSizeContainers || principal->style.get() != previous.get()
            || &previous->visual() != &next->visual() || affectsLayout(*previous, *next)) {
            document.noteLayoutChange(principal->node);
            return;
        }
        for (Box* box = *head; box; box = box->nextForStyleOwner) {
            if (box->style.get() != previous.get())
                continue;
            box->invalidatePaint();
            box->style = StyleRef::retain(next);
        }
    });
}

static BlockBox* fieldTextOf(dom::Element* element)
{
    const auto* data = dom::data(element);
    const auto* box = data ? static_cast<const Box*>(data->box) : nullptr;
    return box && holdsFieldText(*box) ? asBlock(box->firstChild) : nullptr;
}

bool LayoutEngine::updateFieldText(dom::Element* element)
{
    BlockBox* lines = fieldTextOf(element);
    Box* text = lines ? lines->firstChild : nullptr;
    if (!text || text->kind != BoxKind::Text)
        return false;
    Vector<char> value;
    dom::fieldLines(element, value);
    if (value.isEmpty() && dom::hasAttribute(element, "placeholder"))
        return false;
    ReplacedBox& box = *asReplaced(lines->parent);
    setText(*asText(text), StringView(value.data(), value.size()));
    if (lines->inlineContent)
        destroyInlineContent(lines->inlineContent);
    lines->inlineContent = nullptr;
    lines->flags = (lines->flags | kBoxNeedsLayout) & ~kBoxOverflowValid;
    lines->forgetIntrinsicSizes();
    layoutFieldText(box, m_context, box.contentWidth());
    m_context.scratch().reset();
    m_scrollLimits.remove(&box);
    return true;
}

bool LayoutEngine::fieldCaret(dom::Element* element, u32 offset, LayoutUnit& top, LayoutUnit& bottom) const
{
    const BlockBox* lines = fieldTextOf(element);
    if (!lines || !lines->inlineContent || !lines->firstChild || lines->firstChild->kind != BoxKind::Text)
        return false;
    const InlineContent& content = *lines->inlineContent;
    const FragmentItem* line = nullptr;
    const FragmentItem* found = nullptr;
    for (const FragmentItem& fragment : content.fragments) {
        if (fragment.type == FragmentType::Line)
            line = &fragment;
        if (fragment.type == FragmentType::Text && fragment.start <= offset)
            found = line;
    }
    if (!found)
        return false;
    top = found->y;
    bottom = found->y + found->height;
    return true;
}

LayoutEngine::ScrollLimits LayoutEngine::measureScroll(const Box& box)
{
    ScrollLimits limits;
    if (isTextField(box)) {
        limits.x = fieldOverflow(box, m_context);
        return limits;
    }
    if (const auto* cached = m_scrollLimits.find(&box))
        return *cached;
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
    x = isTextField(box) || scrollsAxis(box.computed().box().overflowX) ? limits.x : LayoutUnit();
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
        LayoutUnit left = containing->border.left + containing->padding.left;
        LayoutUnit top = containing->border.top + containing->padding.top;
        LayoutUnit right = containing->width - containing->border.right - containing->padding.right;
        LayoutUnit bottom = containing->height - containing->border.bottom - containing->padding.bottom;
        if (containing == port && port->kind != BoxKind::Viewport) {
            LayoutUnit scrollableX, scrollableY;
            scrollGeometry(*port, scrollableX, scrollableY);
            left += minUnit(LayoutUnit(), scrollableX);
            top += minUnit(LayoutUnit(), scrollableY);
            right += maxUnit(LayoutUnit(), scrollableX);
            bottom += maxUnit(LayoutUnit(), scrollableY);
        }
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

static SpatialTransform enterContext(const Box& box, const SpatialTransform& transform)
{
    auto result = preserves3D(box) ? transform : transform.flattened();
    if (hasPerspective(box))
        result = result * childPerspective(box);
    float scrollX, scrollY;
    LayoutEngine::scrollOffset(box, scrollX, scrollY);
    return scrollX || scrollY ? result.translated(-scrollX, -scrollY) : result;
}

static bool plainSpatialContext(const Box& box, const SpatialContext* ancestor, SpatialContext& context)
{
    if (box.kind == BoxKind::Inline || box.has(kBoxSticky | kBoxFixed))
        return false;
    LayoutUnit x = box.x, y = box.y;
    const Box* current = box.parent;
    const Box* origin = ancestor && ancestor->box != &box && ancestor->box->kind != BoxKind::Inline ? ancestor->box : nullptr;
    bool nested = false;
    for (; current && current != origin; current = current->parent) {
        if (current->has(kBoxSticky | kBoxFixed))
            return false;
        if (current->kind == BoxKind::Inline)
            continue;
        float ownScrollX, ownScrollY;
        LayoutEngine::scrollOffset(*current, ownScrollX, ownScrollY);
        if (ownScrollX || ownScrollY || establishesTransformContext(*current))
            return false;
        x += current->x;
        y += current->y;
        nested = true;
    }
    SpatialTransform transform;
    if (current)
        transform = enterContext(*current, ancestor->transform);
    if (nested)
        transform = transform.flattened();
    transform = transform.translated(x.toFloat(), y.toFloat());
    if (hasBoxTransform(box))
        transform = transform * boxSpatialTransform(box);
    const Box* localOrigin = ancestor ? ancestor->localOrigin : nullptr;
    context = { &box, transform, !localOrigin && current && ancestor->fixed, localOrigin };
    return true;
}

SpatialContext LayoutEngine::spatialContext(const Box& box, float scrollX, float scrollY, const SpatialContext* ancestor)
{
    SpatialContext plain;
    if (plainSpatialContext(box, ancestor, plain))
        return plain;
    struct Ancestor {
        const Box* box;
        bool scrolls;
    };
    Vector<Ancestor, Pool::Layout> ancestors;
    const Box* containing = nullptr;
    const Box* fixed = nullptr;
    bool reuse = false;
    const Box* localOrigin = ancestor ? ancestor->localOrigin : nullptr;
    for (auto* current = &box; current; current = current->parent) {
        if (fixed && current == localOrigin)
            break;
        if (current == containing)
            containing = nullptr;
        ancestors.push({ current, !containing });
        if (!containing && current->isOutOfFlow())
            containing = containingBlockFor(*current);
        if (!fixed && ancestor && ancestor->box == current && current->kind != BoxKind::Inline) {
            reuse = true;
            break;
        }
        if (isViewportFixed(*current))
            fixed = current;
        if (current->kind == BoxKind::Inline) {
            while (current->parent && current->parent->kind == BoxKind::Inline) {
                current = current->parent;
                if (current == containing)
                    containing = nullptr;
            }
        }
    }
    SpatialTransform result;
    for (usize index = ancestors.size(); index > 0; --index) {
        const auto* current = ancestors[index - 1].box;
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
            if (ancestors[index - 1].scrolls && (ownScrollX || ownScrollY))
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
