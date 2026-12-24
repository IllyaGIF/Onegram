#pragma once

#include "layout/box.h"
#include "paint/display_list.h"

#include <math.h>

namespace mh::paint {

using style::ComputedStyle;

inline Radii radiiFor(const ComputedStyle& style, float width, float height)
{
    const style::StyleBorderData& border = style.border();
    auto resolve = [](const style::LengthPair& pair, float w, float h, float& x, float& y) {
        x = pair.first.resolve(w);
        y = pair.second.resolve(h);
        if (x < 0)
            x = 0;
        if (y < 0)
            y = 0;
        if (x == 0 || y == 0)
            x = y = 0;
    };
    Radii radii {};
    resolve(border.borderTopLeftRadius, width, height, radii.topLeftX, radii.topLeftY);
    resolve(border.borderTopRightRadius, width, height, radii.topRightX, radii.topRightY);
    resolve(border.borderBottomRightRadius, width, height, radii.bottomRightX, radii.bottomRightY);
    resolve(border.borderBottomLeftRadius, width, height, radii.bottomLeftX, radii.bottomLeftY);
    return radii;
}

struct RoundedClip {
    Rect rect;
    Radii radii;

    bool contains(float x, float y) const
    {
        if (!(x >= rect.x && x < rect.right() && y >= rect.y && y < rect.bottom()))
            return false;
        const auto inside = [](float dx, float dy, float rx, float ry) {
            if (dx >= rx || dy >= ry)
                return true;
            dx = 1 - dx / rx;
            dy = 1 - dy / ry;
            return dx * dx + dy * dy <= 1;
        };
        return inside(x - rect.x, y - rect.y, radii.topLeftX, radii.topLeftY)
            && inside(rect.right() - x, y - rect.y, radii.topRightX, radii.topRightY)
            && inside(rect.right() - x, rect.bottom() - y, radii.bottomRightX, radii.bottomRightY)
            && inside(x - rect.x, rect.bottom() - y, radii.bottomLeftX, radii.bottomLeftY);
    }
};

inline RoundedClip overflowClip(const layout::Box& box, float x, float y)
{
    const float left = box.border.left.toFloat(), right = box.border.right.toFloat();
    const float top = box.border.top.toFloat(), bottom = box.border.bottom.toFloat();
    const float width = box.width.toFloat(), height = box.height.toFloat();
    const auto outer = radiiFor(box.computed(), width, height).constrained(width, height);
    if (box.has(layout::kBoxClippedTableSpan) && !box.has(layout::kBoxClipsOverflow))
        return { { x, y, width, height }, outer };
    const Rect rect { x + left, y + top, width - left - right, height - top - bottom };
    const Radii radii {
        fmaxf(0, outer.topLeftX - left), fmaxf(0, outer.topLeftY - top),
        fmaxf(0, outer.topRightX - right), fmaxf(0, outer.topRightY - top),
        fmaxf(0, outer.bottomRightX - right), fmaxf(0, outer.bottomRightY - bottom),
        fmaxf(0, outer.bottomLeftX - left), fmaxf(0, outer.bottomLeftY - bottom)
    };
    return { rect, radii.constrained(rect.width, rect.height) };
}

}
