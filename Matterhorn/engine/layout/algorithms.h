#pragma once

#include "layout/exclusion_space.h"
#include "layout/inline_content.h"
#include "layout/layout_context.h"

namespace mh::layout {

struct BlockSpace {
    LayoutUnit availableWidth;
    LayoutUnit containingHeight;
    LayoutUnit bfcLeft;
    LayoutUnit bfcTop;
    ExclusionSpace* exclusions;
    LayoutUnit fixedHeight { LayoutUnit::indefinite() };
};

struct IntrinsicSizes {
    LayoutUnit minimum;
    LayoutUnit maximum;
};

struct InlineResult {
    LayoutUnit height;
    bool hasLines;
    LayoutUnit firstBaseline;
    LayoutUnit lastBaseline;
};

void layoutBlockFlow(Box& box, LayoutContext& context, const BlockSpace& space, BlockResult& result);
void layoutFormattingRoot(Box& box, LayoutContext& context, LayoutUnit availableWidth, LayoutUnit containingHeight, bool shrinkToFit);
void layoutWithSize(Box& box, LayoutContext& context, LayoutUnit width, LayoutUnit fixedHeight, LayoutUnit containingHeight);
LayoutUnit naturalHeight(Box& box, LayoutContext& context, LayoutUnit width, LayoutUnit containingHeight);
bool resolveOwnHeight(const Box& box, const LayoutContext& context, LayoutUnit containingHeight, LayoutUnit& height);
void layoutAtomicInline(Box& box, LayoutContext& context, LayoutUnit availableWidth, LayoutUnit containingHeight);
void placeFloat(Box& box, LayoutContext& context, const BlockSpace& space, LayoutUnit top, LayoutUnit contentLeft, LayoutUnit contentWidth);
void queueOutOfFlow(Box& box, LayoutContext& context);
void layoutOutOfFlowDescendants(Box& container, LayoutContext& context);
void layoutGrid(Box& box, LayoutContext& context, LayoutUnit containingHeight, LayoutUnit fixedHeight);
IntrinsicSizes gridIntrinsicSizes(Box& box, LayoutContext& context);
void layoutTable(Box& box, LayoutContext& context, LayoutUnit containingHeight, LayoutUnit fixedHeight);
IntrinsicSizes tableIntrinsicSizes(Box& box, LayoutContext& context);
void layoutFlex(Box& box, LayoutContext& context, LayoutUnit containingHeight, LayoutUnit fixedHeight);
InlineResult layoutInlineContent(BlockBox& block, LayoutContext& context, const BlockSpace& space, LayoutUnit contentLeft, LayoutUnit contentTop, LayoutUnit contentWidth);
IntrinsicSizes intrinsicSizes(Box& box, LayoutContext& context);
IntrinsicSizes contentIntrinsicSizes(Box& box, LayoutContext& context);
IntrinsicSizes inlineIntrinsicSizes(BlockBox& block, LayoutContext& context);
IntrinsicSizes flexIntrinsicSizes(Box& box, LayoutContext& context);
bool ratioUsedWidth(Box& box, LayoutContext& context, LayoutUnit containingHeight, LayoutUnit& width);
LayoutUnit shrinkToFit(Box& box, LayoutContext& context, LayoutUnit available);
bool resolveUsedWidth(Box& box, LayoutContext& context, LayoutUnit containingWidth, LayoutUnit& width);
LayoutUnit lastLineBaseline(Box& box);
LayoutUnit firstLineBaseline(Box& box);
LayoutUnit verticalLineBaseline(const Box& box, bool last);
void positionListMarker(Box& item, LayoutContext& context);
void applyRelativeOffset(Box& box, LayoutUnit containingWidth, LayoutUnit containingHeight);

}
