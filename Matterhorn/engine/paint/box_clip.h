#pragma once

#include "layout/box.h"
#include "paint/display_list.h"
#include "paint/style_values.h"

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

inline RoundedClip insetClip(const Rect& outer, const Radii& radii, float left, float top, float right, float bottom)
{
    const Rect rect { outer.x + left, outer.y + top, outer.width - left - right, outer.height - top - bottom };
    const Radii inner {
        fmaxf(0, radii.topLeftX - left), fmaxf(0, radii.topLeftY - top),
        fmaxf(0, radii.topRightX - right), fmaxf(0, radii.topRightY - top),
        fmaxf(0, radii.bottomRightX - right), fmaxf(0, radii.bottomRightY - bottom),
        fmaxf(0, radii.bottomLeftX - left), fmaxf(0, radii.bottomLeftY - bottom)
    };
    return { rect, inner.constrained(rect.width, rect.height) };
}

inline RoundedClip contentClip(const layout::Box& box, const Rect& borderBox)
{
    const auto outer = radiiFor(box.computed(), borderBox.width, borderBox.height).constrained(borderBox.width, borderBox.height);
    return insetClip(borderBox, outer, (box.border.left + box.padding.left).toFloat(), (box.border.top + box.padding.top).toFloat(),
        (box.border.right + box.padding.right).toFloat(), (box.border.bottom + box.padding.bottom).toFloat());
}

inline bool hasClipRectangle(const layout::Box& box)
{
    const css::Value* clip = box.isOutOfFlow() ? box.computed().visual().clip.get() : nullptr;
    return clip && clip->kind == css::ValueKind::Function;
}

inline RoundedClip clipRectangle(const layout::Box& box, float x, float y)
{
    const css::Value* sides = box.computed().visual().clip.get()->items();
    const auto side = [&](u32 index, float automatic) { return sides[index].isKeyword() ? automatic : lengthOf(sides[index], 0); };
    const float top = side(0, 0), right = side(1, box.width.toFloat()), bottom = side(2, box.height.toFloat()), left = side(3, 0);
    return { { x + left, y + top, fmaxf(0, right - left), fmaxf(0, bottom - top) }, {} };
}

inline RoundedClip overflowClip(const layout::Box& box, float x, float y)
{
    const float left = box.border.left.toFloat(), right = box.border.right.toFloat();
    const float top = box.border.top.toFloat(), bottom = box.border.bottom.toFloat();
    const float width = box.width.toFloat(), height = box.height.toFloat();
    const auto outer = radiiFor(box.computed(), width, height).constrained(width, height);
    if (box.has(layout::kBoxClippedTableSpan) && !box.has(layout::kBoxClipsOverflow))
        return { { x, y, width, height }, outer };
    return insetClip({ x, y, width, height }, outer, left, top, right, bottom);
}

}
