#include "paint/hit_test.h"

#include "paint/box_clip.h"

#include "layout/inline_content.h"
#include "paint/paint_order.h"
#include "paint/svg.h"
#include "layout/box_model.h"
#include "layout/layout_engine.h"

namespace mh::paint {

using layout::Box;
using layout::BoxKind;
using layout::FragmentItem;
using layout::FragmentType;
using style::Keyword;

namespace {

bool visible(const Box& box)
{
    Keyword visibility = box.computed().text().visibility;
    return visibility == Keyword::Visible || visibility == Keyword::Invalid;
}

bool contains(float left, float top, float width, float height, float x, float y)
{
    return x >= left && y >= top && x < left + width && y < top + height;
}

bool finish(Box* box, HitResult& result, float localX, float localY, style::StyleResolver& resolver, layout::LayoutContext& context, SvgCache* cache, bool inside)
{
    if (box->kind == BoxKind::Replaced && box->node && box->node->ns == LXB_NS_SVG
        && dom::isElement(box->node) && dom::tagId(dom::asElement(box->node)) == LXB_TAG_SVG
        && (inside || !box->has(layout::kBoxClipsOverflow))) {
        const float x = localX - (box->border.left + box->padding.left).toFloat();
        const float y = localY - (box->border.top + box->padding.top).toFloat();
        if (auto* element = inlineSvgHit(dom::asElement(box->node), box->contentWidth().toFloat(), box->contentHeight().toFloat(), x, y, resolver, context, cache)) {
            result = { box, dom::asNode(element) };
            return true;
        }
    }
    if (!inside)
        return false;
    if (box->computed().text().pointerEvents == Keyword::None)
        return false;
    for (Box* owner = box; owner; owner = owner->parent) {
        if (owner->node) {
            result.box = box;
            result.node = owner->node;
            return true;
        }
    }
    return false;
}

class HitTester {
public:
    HitTester(float x, float y, HitResult& result, style::StyleResolver& resolver, layout::LayoutContext& context, float scrollX, float scrollY, Vector<dom::Node*>* all, SvgCache* cache)
        : m_screenX(x)
        , m_screenY(y)
        , m_x(x)
        , m_y(y)
        , m_result(result)
        , m_resolver(resolver)
        , m_context(context)
        , m_scrollX(scrollX)
        , m_scrollY(scrollY)
        , m_all(all)
        , m_svgCache(cache)
    {
    }

    bool stackingContext(Box& box, float x, float y, float* depth = nullptr)
    {
        layout::LayoutUnit translateX, translateY;
        layout::LayoutEngine::stickyOffset(box, m_scrollX, m_scrollY, translateX, translateY);
        x += translateX.toFloat();
        y += translateY.toFloat();
        const auto context = layout::LayoutEngine::spatialContext(box, m_scrollX, m_scrollY, m_spatialContext);
        const auto spatial = context.viewportTransform(m_scrollX, m_scrollY);
        if (box.computed().visual().backfaceVisibility == Keyword::Hidden && spatial.backFacing())
            return false;
        const PlaneTransform transform = spatial.project();
        const bool preserve = layout::preserves3D(box);
        const float planeDepth = depth || preserve ? spatial.depthPlane().at(m_screenX, m_screenY) : 0;
        if (depth)
            *depth = planeDepth;
        struct RestorePoint {
            float& currentX;
            float& currentY;
            float x;
            float y;
            const layout::SpatialContext*& current;
            const layout::SpatialContext* ancestor;
            ~RestorePoint() { currentX = x; currentY = y; current = ancestor; }
        } restore { m_x, m_y, m_x, m_y, m_spatialContext, m_spatialContext };
        m_spatialContext = &context;
        PlaneTransform inverse;
        bool onPlane = transform.inverse(inverse);
        if (onPlane) {
            const auto point = inverse.map(m_screenX, m_screenY);
            onPlane = transform.denominator(point.x, point.y) > 0;
            m_x = point.x + x;
            m_y = point.y + y;
        }
        if (!onPlane) {
            if (!layout::preserves3D(box) || box.has(layout::kBoxClipsOverflow | layout::kBoxClippedTableSpan))
                return false;
            m_x = m_y = NAN;
        }
        const bool clipped = box.has(layout::kBoxClipsOverflow | layout::kBoxClippedTableSpan) && box.kind != BoxKind::Viewport
            && !overflowClip(box, x, y).contains(m_x, m_y);
        const auto hitClippedBox = [&] {
            const RoundedClip outer { { x, y, box.width.toFloat(), box.height.toFloat() },
                radiiFor(box.computed(), box.width.toFloat(), box.height.toFloat()).constrained(box.width.toFloat(), box.height.toFloat()) };
            return visible(box) && outer.contains(m_x, m_y) && hit(&box, m_x - x, m_y - y);
        };
        if (clipped && preserve)
            return hitClippedBox();
        float ownScrollX, ownScrollY;
        layout::LayoutEngine::scrollOffset(box, ownScrollX, ownScrollY);
        const float contentX = x - ownScrollX;
        const float contentY = y - ownScrollY;
        PaintLists lists;
        collectPaintOrder(box, contentX, contentY, lists, m_scrollX, m_scrollY);
        const PaintEntries& positioned = lists.positioned;
        if (preserve) {
            HitResult nearest { nullptr, nullptr };
            float front = -INFINITY;
            for (usize index = positioned.size(); index > 0; --index) {
                const PaintEntry& entry = positioned[index - 1];
                float childDepth;
                if (positionedEntry(entry, lists.clips, &childDepth) && (!nearest.node || childDepth > front)) {
                    nearest = m_result;
                    front = childDepth;
                }
            }
            if (nearest.node && front >= planeDepth) {
                m_result = nearest;
                if (depth) *depth = front;
                return true;
            }
            const bool ordinary = contents(box, x, y, contentX, contentY, lists);
            if (ordinary)
                return true;
            if (!nearest.node)
                return false;
            m_result = nearest;
            if (depth) *depth = front;
            return true;
        }
        for (usize index = positioned.size(); index > 0; --index) {
            const PaintEntry& entry = positioned[index - 1];
            if (entry.z >= 0 && (!clipped || entry.escapesClip) && positionedEntry(entry, lists.clips))
                return true;
        }
        if (!clipped && contents(box, x, y, contentX, contentY, lists))
            return true;
        for (usize index = positioned.size(); index > 0; --index) {
            const PaintEntry& entry = positioned[index - 1];
            if (entry.z < 0 && (!clipped || entry.escapesClip) && positionedEntry(entry, lists.clips))
                return true;
        }
        if (clipped)
            return hitClippedBox();
        return visible(box) && hit(&box, m_x - x, m_y - y,
            contains(x, y, box.width.toFloat(), box.height.toFloat(), m_x, m_y));
    }

private:
    bool hit(Box* box, float localX, float localY, bool inside = true)
    {
        if (!finish(box, m_result, localX, localY, m_resolver, m_context, m_svgCache, inside))
            return false;
        if (!m_all)
            return true;
        for (dom::Node* node : *m_all) {
            if (node == m_result.node)
                return false;
        }
        m_all->emplace(m_result.node);
        return false;
    }

    bool contents(Box& box, float x, float y, float contentX, float contentY, const PaintLists& lists)
    {
        for (usize index = lists.clipped.size(); index > 0; --index) {
            const PaintEntry& entry = lists.clipped[index - 1];
            if (stackingContext(*entry.box, entry.x, entry.y))
                return true;
        }
        if (markers(box, contentX, contentY))
            return true;
        const PaintEntries& blocks = lists.blocks;
        for (usize index = blocks.size(); index > 0; --index) {
            const PaintEntry& entry = blocks[index - 1];
            if (markers(*entry.box, entry.x, entry.y) || inlineContent(*entry.box, entry.x, entry.y))
                return true;
        }
        if (inlineContent(box, contentX, contentY))
            return true;
        const PaintEntries& floats = lists.floats;
        for (usize index = floats.size(); index > 0; --index) {
            const PaintEntry& entry = floats[index - 1];
            if (stackingContext(*entry.box, entry.x, entry.y))
                return true;
        }
        for (usize index = blocks.size(); index > 0; --index) {
            const PaintEntry& entry = blocks[index - 1];
            if (visible(*entry.box) && hit(entry.box, m_x - entry.x, m_y - entry.y,
                contains(entry.x, entry.y, entry.box->width.toFloat(), entry.box->height.toFloat(), m_x, m_y)))
                return true;
        }
        return layout::preserves3D(box) && visible(box) &&
            contains(x, y, box.width.toFloat(), box.height.toFloat(), m_x, m_y) && hit(&box, m_x - x, m_y - y);
    }

    bool insideClips(const PaintClips& clips, i32 index, float& scrollX, float& scrollY) const
    {
        if (index < 0)
            return true;
        const PaintClip& clip = clips[static_cast<usize>(index)];
        return insideClips(clips, clip.parent, scrollX, scrollY) && clipOf(clip, scrollX, scrollY).contains(m_x, m_y);
    }

    bool positionedEntry(const PaintEntry& entry, const PaintClips& clips, float* depth = nullptr)
    {
        float scrollX = 0, scrollY = 0;
        if (!insideClips(clips, entry.clip, scrollX, scrollY))
            return false;
        const float x = entry.x - scrollX, y = entry.y - scrollY;
        if (entry.box->kind == BoxKind::Inline)
            return inlineContent(inlineLayerContainer(*entry.box), x, y, entry.box);
        return stackingContext(*entry.box, x, y, depth);
    }

    bool markers(Box& box, float x, float y)
    {
        if (!box.has(layout::kBoxListItem) || box.childrenInline())
            return false;
        for (Box* child = box.firstChild; child; child = child->next) {
            if (child->has(layout::kBoxOutsideMarker) && stackingContext(*child, x + child->x.toFloat(), y + child->y.toFloat()))
                return true;
        }
        return false;
    }

    bool inlineContent(Box& box, float x, float y, const Box* layer = nullptr)
    {
        if (!layout::hasBlockContainerStorage(box.kind) || !box.childrenInline())
            return false;
        layout::InlineContent* content = layout::asBlock(&box)->inlineContent;
        if (!content)
            return false;
        for (usize index = content->fragments.size(); index > 0; --index) {
            const FragmentItem& fragment = content->fragments[index - 1];
            const Box* ancestor = fragment.type == FragmentType::InlineBox ? fragment.box : fragment.box ? fragment.box->parent : nullptr;
            if (inlineLayerOf(fragment.type == FragmentType::Text ? content->items[fragment.item].box->parent : ancestor) != layer)
                continue;
            layout::LayoutUnit offsetX, offsetY;
            layout::LayoutEngine::inlineStickyOffset(ancestor, m_scrollX, m_scrollY, offsetX, offsetY);
            const float fragmentX = x + offsetX.toFloat();
            const float fragmentY = y + offsetY.toFloat();
            switch (fragment.type) {
            case FragmentType::Atomic:
                if (!paintsAsPositioned(*fragment.box)
                    && stackingContext(*fragment.box, fragmentX + fragment.box->x.toFloat(), fragmentY + fragment.box->y.toFloat()))
                    return true;
                break;
            case FragmentType::Text: {
                Box* owner = content->items[fragment.item].box;
                if (owner && visible(*owner) && contains(fragmentX + fragment.x.toFloat(), fragmentY + fragment.y.toFloat(), fragment.width.toFloat(), fragment.height.toFloat(), m_x, m_y)
                    && hit(owner, 0, 0))
                    return true;
                break;
            }
            case FragmentType::InlineBox:
                if (fragment.box && visible(*fragment.box) && contains(fragmentX + fragment.x.toFloat(), fragmentY + fragment.y.toFloat(), fragment.width.toFloat(), fragment.height.toFloat(), m_x, m_y)
                    && hit(fragment.box, m_x - fragmentX - fragment.x.toFloat(), m_y - fragmentY - fragment.y.toFloat()))
                    return true;
                break;
            case FragmentType::Line:
                break;
            }
        }
        return false;
    }

    float m_screenX;
    float m_screenY;
    float m_x;
    float m_y;
    HitResult& m_result;
    style::StyleResolver& m_resolver;
    layout::LayoutContext& m_context;
    float m_scrollX;
    float m_scrollY;
    Vector<dom::Node*>* m_all;
    SvgCache* m_svgCache;
    const layout::SpatialContext* m_spatialContext { nullptr };
};

}

static bool run(Box& viewport, float x, float y, HitResult& result, style::StyleResolver& resolver, layout::LayoutContext& context, float scrollX, float scrollY, Vector<dom::Node*>* all, SvgCache* cache)
{
    result = { nullptr, nullptr };
    HitTester tester(x, y, result, resolver, context, scrollX, scrollY, all, cache);
    for (Box* child = viewport.lastChild; child; child = child->previous) {
        if (!child->has(layout::kBoxTopLayer) || child->has(layout::kBoxBackdrop))
            continue;
        if (tester.stackingContext(*child, child->x.toFloat() + (child->has(layout::kBoxFixed) ? scrollX : 0), child->y.toFloat() + (child->has(layout::kBoxFixed) ? scrollY : 0)))
            return true;
        return false;
    }
    return tester.stackingContext(viewport, 0, 0);
}

bool hitTest(Box& viewport, float x, float y, HitResult& result, style::StyleResolver& resolver, layout::LayoutContext& context, float scrollX, float scrollY, SvgCache* cache)
{
    return run(viewport, x, y, result, resolver, context, scrollX, scrollY, nullptr, cache);
}

void hitTestAll(Box& viewport, float x, float y, Vector<dom::Node*>& nodes, style::StyleResolver& resolver, layout::LayoutContext& context, float scrollX, float scrollY, SvgCache* cache)
{
    HitResult result;
    run(viewport, x, y, result, resolver, context, scrollX, scrollY, &nodes, cache);
}

}
