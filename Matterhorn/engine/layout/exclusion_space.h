#pragma once

#include "base/vector.h"
#include "layout/layout_unit.h"

namespace mh::layout {

enum class FloatSide : u8 {
    Left,
    Right,
};

struct Exclusion {
    LayoutRect rect;
    FloatSide side;
};

struct LayoutOpportunity {
    LayoutUnit left;
    LayoutUnit right;

    LayoutUnit width() const { return right - left; }
};

class ExclusionSpace {
public:
    bool isEmpty() const { return m_exclusions.isEmpty(); }
    u32 mark() const { return static_cast<u32>(m_exclusions.size()); }
    void rewind(u32 mark);
    void clear() { m_exclusions.clear(); }

    LayoutOpportunity opportunity(LayoutUnit top, LayoutUnit height, LayoutUnit left, LayoutUnit right) const;
    LayoutUnit nextChange(LayoutUnit top, LayoutUnit height, LayoutUnit left, LayoutUnit right) const;
    LayoutUnit clearance(bool clearLeft, bool clearRight) const;
    LayoutUnit lastFloatTop() const;
    LayoutRect place(FloatSide side, LayoutUnit width, LayoutUnit height, LayoutUnit top, LayoutUnit left, LayoutUnit right);
    LayoutUnit fitBlock(LayoutUnit top, LayoutUnit width, LayoutUnit height, LayoutUnit left, LayoutUnit right, LayoutOpportunity& opportunity) const;

private:
    Vector<Exclusion, Pool::Layout> m_exclusions;
};

}
