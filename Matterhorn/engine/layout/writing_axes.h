#pragma once

#include "layout/box.h"

namespace mh::layout {

struct WritingAxes {
    bool vertical;
    bool inlineReverse;
    bool blockReverse;

    explicit WritingAxes(const ComputedStyle& style)
        : vertical(style.text().writingMode == Keyword::VerticalRl || style.text().writingMode == Keyword::VerticalLr
            || style.text().writingMode == Keyword::SidewaysRl || style.text().writingMode == Keyword::SidewaysLr)
        , inlineReverse(style.rightToLeft() != (style.text().writingMode == Keyword::SidewaysLr))
        , blockReverse(style.text().writingMode == Keyword::VerticalRl || style.text().writingMode == Keyword::SidewaysRl)
    {
    }

    LayoutUnit inlineSize(LayoutUnit width, LayoutUnit height) const { return vertical ? height : width; }
    LayoutUnit blockSize(LayoutUnit width, LayoutUnit height) const { return vertical ? width : height; }
    bool xReverse() const { return vertical ? blockReverse : inlineReverse; }
    bool yReverse() const { return vertical && inlineReverse; }
};

}
