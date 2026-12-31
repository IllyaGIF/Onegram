#include "page/touch_map.h"

#include "base/memory.h"

#include <math.h>

namespace mh::page {

namespace {

bool intersects(const paint::Rect& first, const paint::Rect& second)
{
    return first.x < second.right() && second.x < first.right() && first.y < second.bottom() && second.y < first.bottom();
}

bool encloses(const paint::Rect& outer, const paint::Rect& inner)
{
    return inner.x >= outer.x && inner.y >= outer.y && inner.right() <= outer.right() && inner.bottom() <= outer.bottom();
}

float limited(float value, float minimum, float maximum)
{
    return fmaxf(minimum, fminf(maximum, value));
}

}

Ref<TouchMap> TouchMap::create()
{
    return Ref<TouchMap>::adopt(constructAt<TouchMap>(memory::allocate(Pool::Base, sizeof(TouchMap))));
}

void TouchMap::destroy(TouchMap* map)
{
    destroyAt(map);
    memory::deallocate(Pool::Base, map, sizeof(TouchMap));
}

i32 TouchMap::effective(i32 region) const
{
    while (region >= 0 && regions[static_cast<usize>(region)].isPlain())
        region = regions[static_cast<usize>(region)].parent;
    return region;
}

bool TouchMap::isAncestor(i32 ancestor, i32 region) const
{
    while (region >= 0 && region != ancestor)
        region = regions[static_cast<usize>(region)].parent;
    return region == ancestor;
}

void TouchMap::prune()
{
    Vector<i32> reactive;
    for (usize index = 0; index < regions.size(); ++index) {
        if (!regions[index].isPlain())
            reactive.push(static_cast<i32>(index));
    }
    Vector<i32> kept;
    i32 count = 0;
    for (usize index = 0; index < regions.size(); ++index) {
        const TouchRegion& region = regions[index];
        const i32 self = static_cast<i32>(index);
        bool needed = !region.isPlain();
        if (!needed) {
            const i32 owner = effective(self);
            const TouchRegion* container = owner >= 0 ? &regions[static_cast<usize>(owner)] : nullptr;
            needed = container && (container->frame != region.frame || !encloses(container->bounds, region.bounds))
                && !(container->scrolls() && container->port == region.frame);
            for (usize other = 0; !needed && other < reactive.size(); ++other) {
                const i32 position = reactive[other];
                const TouchRegion& candidate = regions[static_cast<usize>(position)];
                needed = position != owner && (candidate.frame != region.frame || intersects(candidate.bounds, region.bounds))
                    && isAncestor(owner, position) && !isAncestor(self, position);
            }
        }
        kept.push(needed ? count++ : -1);
    }
    for (usize index = 0; index < regions.size(); ++index) {
        i32 parent = regions[index].parent;
        while (parent >= 0 && kept[static_cast<usize>(parent)] < 0)
            parent = regions[static_cast<usize>(parent)].parent;
        regions[index].parent = parent;
    }
    Vector<TouchRegion> compact;
    for (usize index = 0; index < regions.size(); ++index) {
        if (kept[index] < 0)
            continue;
        TouchRegion region = regions[index];
        region.parent = region.parent >= 0 ? kept[static_cast<usize>(region.parent)] : -1;
        compact.push(region);
    }
    regions = move(compact);
}

PlanePoint TouchMap::shift(i32 frame, const TouchQuery& query, const TouchScrollSource& source) const
{
    PlanePoint result { 0, 0 };
    while (frame >= 0) {
        const TouchFrame& current = frames[static_cast<usize>(frame)];
        const i32 port = current.sticky ? current.port : frame;
        const TouchFrame* owner = port >= 0 ? &frames[static_cast<usize>(port)] : nullptr;
        const float capturedX = owner ? owner->scrollX : scrollX, capturedY = owner ? owner->scrollY : scrollY;
        float x = capturedX, y = capturedY;
        if (!owner) {
            x = query.viewportX;
            y = query.viewportY;
        } else if (!source.scrollPosition(owner->scroller, x, y)) {
            x = capturedX;
            y = capturedY;
        }
        if (current.sticky) {
            result.x += (current.horizontal.offset(x) - current.horizontal.offset(capturedX)) * current.scaleX;
            result.y += (current.vertical.offset(y) - current.vertical.offset(capturedY)) * current.scaleY;
        } else {
            result.x += (capturedX - x) * current.scaleX;
            result.y += (capturedY - y) * current.scaleY;
        }
        frame = current.parent;
    }
    if (frame == kViewportFrame) {
        result.x += scrollX - query.viewportX;
        result.y += scrollY - query.viewportY;
    }
    return result;
}

bool TouchMap::contains(i32 frame, const paint::Rect& bounds, const TouchQuery& query, const TouchScrollSource& source) const
{
    const PlanePoint offset = shift(frame, query, source);
    const float x = query.x - offset.x, y = query.y - offset.y;
    return x >= bounds.x && y >= bounds.y && x < bounds.right() && y < bounds.bottom();
}

TouchDecision TouchMap::decide(const TouchQuery& query, const TouchScrollSource& source) const
{
    TouchDecision result;
    const auto refuse = [&](const char* reason, const char* name) {
        result.refusal = reason;
        result.label = name;
        return result;
    };
    if (blocked)
        return refuse("dialog", label);
    const auto contest = [&](const char* name) {
        if (!result.contested)
            result.label = name;
        result.contested = true;
    };
    if (contested)
        contest(label);
    Vector<i32> hits;
    i32 deepest = -1;
    u32 deepestLevel = 0;
    for (usize index = 0; index < regions.size(); ++index) {
        const TouchRegion& region = regions[index];
        bool hit = contains(region.frame, region.bounds, query, source);
        for (i32 frame = region.frame; hit && frame >= 0; frame = frames[static_cast<usize>(frame)].parent) {
            const TouchFrame& current = frames[static_cast<usize>(frame)];
            hit = current.sticky || contains(current.parent, current.bounds, query, source);
        }
        if (!hit)
            continue;
        u32 level = 0;
        for (i32 parent = static_cast<i32>(index); parent >= 0; parent = regions[static_cast<usize>(parent)].parent)
            ++level;
        hits.push(static_cast<i32>(index));
        if (level > deepestLevel) {
            deepest = static_cast<i32>(index);
            deepestLevel = level;
        }
    }
    const i32 owner = effective(deepest);
    for (i32 hit : hits) {
        const TouchRegion& region = regions[static_cast<usize>(hit)];
        if (!isAncestor(hit, deepest) && !(region.isPlain() && effective(hit) == owner))
            return refuse("overlap", region.label);
    }
    const bool horizontal = pansHorizontally(query.deltaX, query.deltaY);
    const u8 direction = horizontal ? (query.deltaX >= 0 ? kTouchLeft : kTouchRight) : (query.deltaY >= 0 ? kTouchUp : kTouchDown);
    bool restricted = true;
    for (i32 index = deepest; index >= 0; index = regions[static_cast<usize>(index)].parent) {
        const TouchRegion& region = regions[static_cast<usize>(index)];
        if (region.blocked)
            return refuse("content", region.label);
        if (region.contested)
            contest(region.label);
        if (restricted && !(region.directions & direction))
            return refuse("touch-action", region.label);
        restricted = restricted && !region.scrolls();
    }
    result.horizontal = horizontal;
    for (i32 index = deepest; index >= 0; index = regions[static_cast<usize>(index)].parent) {
        const TouchRegion& region = regions[static_cast<usize>(index)];
        if (!(horizontal ? region.scrollsX : region.scrollsY))
            continue;
        const TouchFrame& port = frames[static_cast<usize>(region.port)];
        float x = port.scrollX, y = port.scrollY;
        const bool layered = source.scrollPosition(port.scroller, x, y);
        const float nextX = limited(x + query.deltaX / port.scaleX, region.minimumX, region.maximumX);
        const float nextY = limited(y + query.deltaY / port.scaleY, region.minimumY, region.maximumY);
        if (horizontal ? nextX != x : nextY != y) {
            if (!layered)
                return refuse("unlayered", region.label);
            result.scroller = port.scroller;
            result.scrollX = x;
            result.scrollY = y;
            result.minimumX = region.minimumX;
            result.minimumY = region.minimumY;
            result.maximumX = region.maximumX;
            result.maximumY = region.maximumY;
            result.unitsX = 1 / port.scaleX;
            result.unitsY = 1 / port.scaleY;
            return result;
        }
        if (horizontal ? region.stopsX : region.stopsY)
            return refuse("edge", region.label);
    }
    const float nextX = limited(query.viewportX + query.deltaX, query.viewportMinimumX, query.viewportMaximumX);
    const float nextY = limited(query.viewportY + query.deltaY, query.viewportMinimumY, query.viewportMaximumY);
    if (horizontal ? nextX == query.viewportX : nextY == query.viewportY)
        return refuse("edge", "viewport");
    return result;
}

}
