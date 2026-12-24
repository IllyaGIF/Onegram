#include "layout/exclusion_space.h"

namespace mh::layout {

namespace {

bool overlapsBand(const LayoutRect& rect, LayoutUnit top, LayoutUnit height)
{
    LayoutUnit bottom = top + (height > LayoutUnit() ? height : LayoutUnit::fromRaw(1));
    return rect.height > LayoutUnit() && rect.y < bottom && rect.bottom() > top;
}

}

void ExclusionSpace::rewind(u32 mark)
{
    while (m_exclusions.size() > mark)
        m_exclusions.pop();
}

LayoutOpportunity ExclusionSpace::opportunity(LayoutUnit top, LayoutUnit height, LayoutUnit left, LayoutUnit right) const
{
    LayoutOpportunity result { left, right };
    for (const Exclusion& exclusion : m_exclusions) {
        if (!overlapsBand(exclusion.rect, top, height))
            continue;
        if (exclusion.side == FloatSide::Left)
            result.left = maxUnit(result.left, exclusion.rect.right());
        else
            result.right = minUnit(result.right, exclusion.rect.x);
    }
    return result;
}

LayoutUnit ExclusionSpace::nextChange(LayoutUnit top, LayoutUnit height, LayoutUnit left, LayoutUnit right) const
{
    LayoutUnit next = LayoutUnit::max();
    for (const Exclusion& exclusion : m_exclusions) {
        if (!overlapsBand(exclusion.rect, top, height))
            continue;
        if (exclusion.rect.right() <= left || exclusion.rect.x >= right)
            continue;
        if (exclusion.rect.bottom() > top)
            next = minUnit(next, exclusion.rect.bottom());
    }
    return next;
}

LayoutUnit ExclusionSpace::clearance(bool clearLeft, bool clearRight) const
{
    LayoutUnit bottom = LayoutUnit::min();
    for (const Exclusion& exclusion : m_exclusions) {
        if ((exclusion.side == FloatSide::Left && clearLeft) || (exclusion.side == FloatSide::Right && clearRight))
            bottom = maxUnit(bottom, exclusion.rect.bottom());
    }
    return bottom;
}

LayoutUnit ExclusionSpace::lastFloatTop() const
{
    LayoutUnit top = LayoutUnit::min();
    for (const Exclusion& exclusion : m_exclusions)
        top = maxUnit(top, exclusion.rect.y);
    return top;
}

LayoutUnit ExclusionSpace::fitBlock(LayoutUnit top, LayoutUnit width, LayoutUnit height, LayoutUnit left, LayoutUnit right, LayoutOpportunity& opportunity) const
{
    LayoutUnit y = top;
    for (u32 guard = 0; guard < 1024; ++guard) {
        opportunity = this->opportunity(y, height, left, right);
        if (opportunity.width() >= width)
            return y;
        LayoutUnit next = nextChange(y, height, left, right);
        if (next == LayoutUnit::max())
            return y;
        y = next;
    }
    return y;
}

LayoutRect ExclusionSpace::place(FloatSide side, LayoutUnit width, LayoutUnit height, LayoutUnit top, LayoutUnit left, LayoutUnit right)
{
    LayoutUnit y = maxUnit(top, lastFloatTop());
    LayoutOpportunity space { left, right };
    for (u32 guard = 0; guard < 1024; ++guard) {
        space = opportunity(y, height, left, right);
        bool blocked = space.left != left || space.right != right;
        if (space.width() >= width || !blocked)
            break;
        LayoutUnit next = nextChange(y, height, left, right);
        if (next == LayoutUnit::max())
            break;
        y = next;
    }
    LayoutRect rect { side == FloatSide::Left ? space.left : space.right - width, y, width, height };
    m_exclusions.push({ rect, side });
    return rect;
}

}
