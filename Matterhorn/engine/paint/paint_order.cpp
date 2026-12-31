#include "paint/paint_order.h"
#include "layout/box_model.h"
#include "layout/inline_content.h"
#include "layout/layout_engine.h"
#include "paint/box_background.h"

#include <math.h>

namespace mh::paint {

using layout::Box;
using layout::BoxKind;

namespace {

bool ordersChildren(const Box& box)
{
    return box.kind == BoxKind::Grid || box.kind == BoxKind::Flex;
}

bool itemZIndex(const Box& box)
{
    return box.parent && ordersChildren(*box.parent) && !box.isOutOfFlow() && box.computed().box().zIndex != style::kIntegerAuto;
}

i32 zIndexOf(const Box& box)
{
    const style::ComputedStyle& style = box.computed();
    if (box.has(layout::kBoxOutOfFlow) || box.has(layout::kBoxRelative) || box.has(layout::kBoxSticky) || itemZIndex(box))
        return style.box().zIndex == style::kIntegerAuto ? 0 : style.box().zIndex;
    return 0;
}

void sortByLevel(PaintEntries& entries)
{
    const usize count = entries.size();
    usize sorted = 1;
    while (sorted < count && entries[sorted - 1].z <= entries[sorted].z)
        ++sorted;
    if (sorted >= count)
        return;
    PaintEntries merged;
    merged.resize(count);
    for (usize width = 1; width < count; width *= 2) {
        for (usize start = 0; start < count; start += width * 2) {
            const usize middle = start + width < count ? start + width : count;
            const usize end = middle + width < count ? middle + width : count;
            usize left = start, right = middle;
            for (usize output = start; output < end; ++output)
                merged[output] = right == end || (left < middle && entries[left].z <= entries[right].z) ? entries[left++] : entries[right++];
        }
        swap(entries, merged);
    }
}

i32 flexOrder(const Box& child)
{
    return child.isOutOfFlow() ? 0 : child.computed().layout().order;
}

PaintEntries orderedChildren(const Box& parent)
{
    PaintEntries entries;
    bool reordered = false;
    for (Box* child = ordersChildren(parent) ? parent.firstChild : nullptr; child && !reordered; child = child->next)
        reordered = flexOrder(*child) != 0;
    if (!reordered)
        return entries;
    for (Box* child = parent.firstChild; child; child = child->next)
        entries.push({ child, 0, 0, flexOrder(*child), false });
    sortByLevel(entries);
    return entries;
}

bool clipsContents(const Box& box)
{
    return box.has(layout::kBoxClipsOverflow | layout::kBoxClippedTableSpan) && box.kind != BoxKind::Viewport;
}

bool isPositioned(const Box& box)
{
    return box.has(layout::kBoxOutOfFlow | layout::kBoxRelative | layout::kBoxSticky);
}

bool isolatesDescendants(const Box& box)
{
    if (box.kind == BoxKind::Viewport || box.has(layout::kBoxFixed | layout::kBoxSticky | layout::kBoxTopLayer | layout::kBoxOutsideMarker) || itemZIndex(box))
        return true;
    const style::ComputedStyle& style = box.computed();
    if (isPositioned(box) && style.box().zIndex != style::kIntegerAuto)
        return true;
    if ((isPositioned(box) || (box.parent && ordersChildren(*box.parent))) && layout::announcesZIndex(style))
        return true;
    if (layout::hasStackingEffect(style) || layout::establishesTransformContext(box) || (box.parent && layout::preserves3D(*box.parent)))
        return true;
    return hasMask(style) || hasClipPath(style);
}

bool paintsAlone(const Box& box)
{
    return !box.has(layout::kBoxTopLayer | layout::kBoxCollapsedCell | layout::kBoxOutsideMarker)
        && box.kind != BoxKind::Text && box.kind != BoxKind::LineBreak;
}

bool leavesClip(const Box& box, bool absoluteLeaves)
{
    return box.has(layout::kBoxFixed) || (absoluteLeaves && box.isOutOfFlow());
}

bool scrolls(const Box& box)
{
    float x, y;
    layout::LayoutEngine::scrollOffset(box, x, y);
    return x || y || scrollsContent(box);
}

bool within(const PaintClips& clips, i32 clip, i32 ancestor)
{
    while (clip >= 0 && clip != ancestor)
        clip = clips[static_cast<usize>(clip)].parent;
    return clip == ancestor;
}

struct Area {
    float left;
    float top;
    float right;
    float bottom;

    bool intersects(const Area& other) const
    {
        return left < other.right && other.left < right && top < other.bottom && other.top < bottom;
    }
};

Area areaOf(const Box& box, float x, float y)
{
    return { x, y, x + box.width.toFloat(), y + box.height.toFloat() };
}

class PaintedArea {
public:
    explicit PaintedArea(const PaintEntry& entry)
        : m_isolated(entry.box->kind != BoxKind::Inline && isolatesDescendants(*entry.box))
        , m_known(entry.box->kind != BoxKind::Inline && !entry.box->has(layout::kBoxFixed | layout::kBoxSticky))
    {
        if (m_known)
            include(*entry.box, entry.x, entry.y);
    }

    bool mayIntersect(const Area& other) const { return !m_known || m_area.intersects(other); }

private:
    static constexpr u32 kMaximumBoxes = 512;

    void include(const Area& area)
    {
        if (area.left >= area.right || area.top >= area.bottom)
            return;
        m_area = { fminf(m_area.left, area.left), fminf(m_area.top, area.top), fmaxf(m_area.right, area.right), fmaxf(m_area.bottom, area.bottom) };
    }

    void include(const Box& box, float x, float y)
    {
        if (layout::hasBoxTransform(box) || ++m_boxes > kMaximumBoxes) {
            m_known = false;
            return;
        }
        include(areaOf(box, x, y));
        if (!clipsContents(box) || !box.has(layout::kBoxPositionedContainer))
            includeChildren(box, x, y);
    }

    void includeChildren(const Box& parent, float x, float y)
    {
        const auto* content = layout::hasBlockContainerStorage(parent.kind) && parent.childrenInline() ? layout::asBlock(&parent)->inlineContent : nullptr;
        for (usize index = 0; content && index < content->fragments.size(); ++index) {
            const auto& fragment = content->fragments[index];
            const float left = x + fragment.x.toFloat(), top = y + fragment.y.toFloat();
            include({ left, top, left + fragment.width.toFloat(), top + fragment.height.toFloat() });
        }
        for (const Box* child = parent.firstChild; child && m_known; child = child->next) {
            if (child->kind == BoxKind::Text || child->kind == BoxKind::LineBreak)
                continue;
            if (child->kind == BoxKind::Inline) {
                includeChildren(*child, x, y);
                continue;
            }
            const bool separate = isPositioned(*child) || isolatesDescendants(*child);
            if (separate && !m_isolated)
                continue;
            if (child->has(layout::kBoxFixed | layout::kBoxSticky))
                m_known = false;
            else
                include(*child, x + child->x.toFloat(), y + child->y.toFloat());
        }
    }

    Area m_area { INFINITY, INFINITY, -INFINITY, -INFINITY };
    u32 m_boxes { 0 };
    bool m_isolated;
    bool m_known;
};

struct Scroller {
    Box* box;
    const Box* layer;
    i32 clip;
};

using Scrollers = Vector<Scroller, Pool::Raster>;

bool mayOverlap(const PaintClips& clips, const PaintEntry& entry, i32 scroller)
{
    for (i32 shape = scroller; shape >= 0; shape = clips[static_cast<usize>(shape)].parent) {
        const PaintClip& clip = clips[static_cast<usize>(shape)];
        if (!within(clips, entry.clip, clip.parent))
            continue;
        const Area target = areaOf(*clip.box, clip.x, clip.y);
        i32 outer = entry.clip;
        if (outer == clip.parent)
            return PaintedArea(entry).mayIntersect(target);
        while (clips[static_cast<usize>(outer)].parent != clip.parent)
            outer = clips[static_cast<usize>(outer)].parent;
        const PaintClip& other = clips[static_cast<usize>(outer)];
        return areaOf(*other.box, other.x, other.y).intersects(target);
    }
    return true;
}

void setScrollerPainting(Box& box, u32 painting)
{
    if ((box.flags & kScrollerPainting) == painting)
        return;
    box.flags = (box.flags & ~kScrollerPainting) | painting;
    box.invalidatePaint();
}

template <class Predicate> void removeEntries(PaintEntries& entries, Predicate predicate)
{
    usize kept = 0;
    for (usize index = 0; index < entries.size(); ++index) {
        if (!predicate(entries[index]))
            entries[kept++] = entries[index];
    }
    entries.resize(kept);
}

u32 scrollerPainting(const PaintLists& lists, const Scroller& scroller)
{
    const PaintEntries& entries = lists.positioned;
    const auto inside = [&](const PaintEntry& entry) { return within(lists.clips, entry.clip, scroller.clip); };
    usize start = 0, end = 0;
    for (usize index = 0; index < entries.size(); ++index) {
        const PaintEntry& entry = entries[index];
        if (entry.box == scroller.layer || entry.z < 0)
            start = index + 1;
        if (!entry.reserved && inside(entry)) {
            if (entry.z < 0)
                return layout::kBoxPaintsScrollerApart;
            end = index + 1;
        }
    }
    if (!end)
        return 0;
    for (usize index = start; index < end; ++index) {
        const PaintEntry& entry = entries[index];
        if (!entry.reserved && !inside(entry) && mayOverlap(lists.clips, entry, scroller.clip))
            return layout::kBoxPaintsScrollerApart;
    }
    return layout::kBoxPaintsScrollerWhole;
}

void settleScrollers(PaintLists& lists, const Scrollers& scrollers)
{
    i32 whole = -1;
    for (const Scroller& scroller : scrollers) {
        if (whole >= 0 && within(lists.clips, scroller.clip, whole))
            continue;
        const u32 painting = scrollerPainting(lists, scroller);
        setScrollerPainting(*scroller.box, painting);
        if (painting != layout::kBoxPaintsScrollerWhole)
            continue;
        whole = scroller.clip;
        const auto isScroller = [&](const PaintEntry& entry) { return entry.box == scroller.box; };
        removeEntries(lists.floats, isScroller);
        removeEntries(lists.clipped, isScroller);
        removeEntries(lists.positioned, [&](const PaintEntry& entry) { return within(lists.clips, entry.clip, whole); });
        for (PaintEntry& entry : lists.positioned) {
            if (isScroller(entry))
                entry.reserved = false;
        }
    }
    if (!scrollers.isEmpty())
        removeEntries(lists.positioned, [](const PaintEntry& entry) { return entry.reserved; });
}

struct Collector {
    PaintLists& lists;
    PaintClips& clips;
    Scrollers& scrollers;
    float scrollX;
    float scrollY;
    bool rootClips;
    bool rootIsolates;

    struct Scope {
        bool contents;
        bool positioned;
        bool outsideRoot;
        bool absoluteLeavesRoot;
        i32 clip;
        i32 absoluteClip;
        const Box* layer;
    };

    void collect(Box& parent, float frameX, float frameY, const Scope& scope)
    {
        const PaintEntries ordered = orderedChildren(parent);
        usize index = 0;
        const auto following = [&](Box* child) {
            return ordered.isEmpty() ? child->next : ++index < ordered.size() ? ordered[index].box : nullptr;
        };
        for (Box* child = ordered.isEmpty() ? parent.firstChild : ordered[0].box; child; child = following(child)) {
            if (paintsAlone(*child))
                visit(*child, frameX, frameY, scope);
        }
    }

    void collectInlineLayer(Box& box, float frameX, float frameY, const Scope& scope)
    {
        PaintLists inside;
        Collector collector { inside, clips, scrollers, scrollX, scrollY, rootClips, rootIsolates };
        collector.collect(box, frameX, frameY, scope);
        const auto append = [](PaintEntries& target, const PaintEntries& entries) {
            for (const PaintEntry& entry : entries)
                target.push(entry);
        };
        append(lists.blocks, inside.blocks);
        append(lists.floats, inside.floats);
        append(lists.clipped, inside.clipped);
        sortByLevel(inside.positioned);
        const i32 specified = box.computed().box().zIndex;
        const bool automatic = specified == style::kIntegerAuto;
        const i32 level = automatic ? 0 : specified;
        bool placed = !scope.positioned;
        const auto placeBox = [&] {
            if (!placed)
                lists.positioned.push({ &box, frameX, frameY, level, scope.outsideRoot, scope.clip });
            placed = true;
        };
        for (PaintEntry entry : inside.positioned) {
            if (entry.z >= 0)
                placeBox();
            if (!automatic)
                entry.z = level;
            lists.positioned.push(entry);
        }
        placeBox();
    }

    void visit(Box& box, float frameX, float frameY, const Scope& scope)
    {
        Scope inner = scope;
        const bool contains = box.has(layout::kBoxPositionedContainer);
        if (contains) {
            inner.absoluteLeavesRoot = false;
            inner.absoluteClip = scope.clip;
        }
        if (box.kind == BoxKind::Inline) {
            if (scope.positioned && box.has(layout::kBoxRelative) && box.computed().box().zIndex == style::kIntegerAuto) {
                const bool covers = !lists.positioned.isEmpty() && lists.positioned.last().box != scope.layer;
                setScrollerPainting(box, covers ? layout::kBoxPaintsInlineLayer : 0);
            }
            if (isInlineLayer(box))
                collectInlineLayer(box, frameX, frameY, inner);
            else
                collect(box, frameX, frameY, inner);
            return;
        }
        float x = frameX + box.x.toFloat();
        float y = frameY + box.y.toFloat();
        if (layout::isViewportFixed(box)) {
            bool fixedAncestor = false;
            for (const Box* ancestor = box.parent; ancestor; ancestor = ancestor->parent)
                fixedAncestor = fixedAncestor || layout::isViewportFixed(*ancestor);
            if (!fixedAncestor) {
                x += scrollX;
                y += scrollY;
            }
        }
        const bool isolated = isolatesDescendants(box);
        const bool clipping = clipsContents(box);
        const bool level = isolated || isPositioned(box);
        i32 clip = box.has(layout::kBoxFixed) ? -1 : box.isOutOfFlow() ? scope.absoluteClip : scope.clip;
        inner.outsideRoot = scope.outsideRoot || (rootClips && leavesClip(box, scope.absoluteLeavesRoot));
        if (scope.positioned && inner.outsideRoot && !rootIsolates)
            return;
        if (scope.positioned && hasClipRectangle(box)) {
            clips.push({ &box, x, y, clip, scrolls(box), true });
            clip = static_cast<i32>(clips.size()) - 1;
        }
        const bool scroller = scope.positioned && !isolated && clipping && scrolls(box);
        if (scope.positioned && !scroller)
            setScrollerPainting(box, 0);
        if (level || scroller) {
            if (scope.positioned)
                lists.positioned.push({ &box, x, y, level ? zIndexOf(box) : 0, inner.outsideRoot, clip, !level });
            if (isolated)
                return;
        }
        if (!level && scope.contents && (scope.positioned || !box.has(layout::kBoxPaintsScrollerWhole))) {
            if (box.isFloating()) {
                lists.floats.push({ &box, x, y, 0, false });
            } else if (clipping && !box.isAtomicInline()) {
                lists.clipped.push({ &box, x, y, 0, false });
            } else if (!box.isAtomicInline()) {
                lists.blocks.push({ &box, x, y, 0, false });
                collect(box, x, y, inner);
                return;
            }
        }
        if (!scope.positioned)
            return;
        inner.contents = false;
        if (level)
            inner.layer = &box;
        inner.clip = clip;
        if (clipping) {
            inner.clip = static_cast<i32>(clips.size());
            clips.push({ &box, x, y, clip, scrolls(box) });
            if (scroller)
                scrollers.push({ &box, inner.layer, inner.clip });
        }
        if (contains)
            inner.absoluteClip = inner.clip;
        collect(box, x, y, inner);
    }
};

}

RoundedClip clipOf(const PaintClip& clip, float& scrollX, float& scrollY)
{
    const float x = clip.x - scrollX, y = clip.y - scrollY;
    if (clip.rectangle)
        return clipRectangle(*clip.box, x, y);
    float ownScrollX, ownScrollY;
    layout::LayoutEngine::scrollOffset(*clip.box, ownScrollX, ownScrollY);
    scrollX += ownScrollX;
    scrollY += ownScrollY;
    return overflowClip(*clip.box, x, y);
}

void PaintLists::clear()
{
    blocks.clear();
    floats.clear();
    clipped.clear();
    positioned.clear();
    clips.clear();
}

bool PaintLists::matchesScrolling() const
{
    for (const PaintClip& clip : clips) {
        if (clip.scrolls != scrolls(*clip.box))
            return false;
    }
    return true;
}

bool scrollsContent(const Box& box)
{
    if (!box.has(layout::kBoxClipsOverflow))
        return false;
    const auto scrollable = [](style::Keyword value) { return value == style::Keyword::Scroll || value == style::Keyword::Auto || value == style::Keyword::Overlay; };
    return scrollable(box.computed().box().overflowX) || scrollable(box.computed().box().overflowY);
}

bool isInlineLayer(const Box& box)
{
    return box.kind == BoxKind::Inline && box.has(layout::kBoxRelative)
        && (box.has(layout::kBoxPaintsInlineLayer) || box.computed().box().zIndex != style::kIntegerAuto)
        && box.parent && !layout::preserves3D(*box.parent);
}

const Box* inlineLayerOf(const Box* box)
{
    for (; box && box->kind == BoxKind::Inline; box = box->parent) {
        if (isInlineLayer(*box))
            return box;
    }
    return nullptr;
}

Box& inlineLayerContainer(Box& box)
{
    Box* container = box.parent;
    while (container->kind == BoxKind::Inline)
        container = container->parent;
    return *container;
}

bool paintsAsPositioned(const Box& box)
{
    return box.kind != BoxKind::Viewport && !box.has(layout::kBoxOutsideMarker)
        && (isPositioned(box) || (box.kind != BoxKind::Inline && (box.has(layout::kBoxPaintsScrollerWhole) || isolatesDescendants(box))));
}

void collectPaintOrder(Box& parent, float frameX, float frameY, PaintLists& lists, float scrollX, float scrollY)
{
    const bool isolates = isolatesDescendants(parent);
    const bool containsFixed = layout::establishesTransformContext(parent);
    Scrollers scrollers;
    Collector collector { lists, lists.clips, scrollers, scrollX, scrollY, clipsContents(parent) && !containsFixed, isolates };
    collector.collect(parent, frameX, frameY, { true, isolates || parent.has(layout::kBoxPaintsScrollerWhole), false,
        !parent.has(layout::kBoxPositionedContainer), -1, -1, nullptr });
    sortByLevel(lists.positioned);
    settleScrollers(lists, scrollers);
}

}
