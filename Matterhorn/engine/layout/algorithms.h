#pragma once

#include "layout/exclusion_space.h"
#include "layout/inline_content.h"
#include "layout/layout_context.h"

namespace mh::layout {

struct LineClamp {
    u32 remaining;
    bool reached;
};

struct BlockSpace {
    LayoutUnit availableWidth;
    LayoutUnit containingHeight;
    LayoutUnit bfcLeft;
    LayoutUnit bfcTop;
    ExclusionSpace* exclusions;
    LayoutUnit fixedHeight { LayoutUnit::indefinite() };
    LineClamp* clamp { nullptr };
    bool passesMargins { false };
    bool collapsesTop { false };
};

struct IntrinsicSizes {
    LayoutUnit minimum;
    LayoutUnit maximum;
};

struct Alignment {
    Keyword position;
    bool last;
    bool safe;
};

enum class StaticEdge : u8 {
    Start,
    Center,
    End,
};

struct StaticAlignment {
    StaticEdge x;
    StaticEdge y;
    bool safeX;
    bool safeY;
};

struct InlineResult {
    LayoutUnit height;
    bool hasLines;
    LayoutUnit firstBaseline;
    LayoutUnit lastBaseline;
    MarginStrut before;
    MarginStrut after;
};

struct ColumnGeometry {
    u32 count;
    LayoutUnit width;
    LayoutUnit gap;
};

LayoutUnit columnGapOf(const ComputedStyle& style, LayoutUnit contentWidth);
ColumnGeometry columnGeometry(const Box& box, LayoutUnit contentWidth);
Box* spannedColumns(const Box& box);
void includeSpanningSizes(Box& box, LayoutContext& context, IntrinsicSizes& sizes);
LayoutUnit distributeColumns(Box& box, const ColumnGeometry& geometry, LayoutUnit top, LayoutUnit bottom, LayoutUnit available);
void layoutBlockFlow(Box& box, LayoutContext& context, const BlockSpace& space, BlockResult& result);
void layoutFieldText(ReplacedBox& box, LayoutContext& context, LayoutUnit width);
void layoutFormattingRoot(Box& box, LayoutContext& context, LayoutUnit availableWidth, LayoutUnit containingHeight, bool shrinkToFit);
void layoutWithSize(Box& box, LayoutContext& context, LayoutUnit width, LayoutUnit fixedHeight, LayoutUnit containingHeight);
bool dependsOnContainingHeight(const Box& box);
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
bool passesPercentageHeight(const Box& box);
LayoutUnit positionInFlow(const Box& child);
bool clearsLeft(Keyword clear, bool rtl);
bool clearsRight(Keyword clear, bool rtl);
MarginStrut expectedTopMargins(const Box& box, LayoutUnit containingWidth);
bool contentFollowsKnownHeight(const Box& box);
bool gridKeepsNaturalRows(const style::StyleLayoutData& layout);
bool fillsWidthByRatio(const Box& box);
LayoutUnit percentageBasisHeight(const Box& box, LayoutUnit containingHeight, LayoutUnit fixedHeight);
void layoutFlex(Box& box, LayoutContext& context, LayoutUnit containingHeight, LayoutUnit fixedHeight);
InlineResult layoutInlineContent(BlockBox& block, LayoutContext& context, const BlockSpace& space, LayoutUnit contentLeft, LayoutUnit contentTop, LayoutUnit contentWidth);
IntrinsicSizes intrinsicSizes(Box& box, LayoutContext& context);
IntrinsicSizes contentIntrinsicSizes(Box& box, LayoutContext& context);
IntrinsicSizes inlineIntrinsicSizes(BlockBox& block, LayoutContext& context, bool& changedEdges);
Alignment alignmentOf(const style::TreeRef& tree, Keyword fallback);
StaticAlignment flexStaticAlignment(const Box& container, const Box& child);
StaticAlignment gridStaticAlignment(const Box& container, const Box& child);
IntrinsicSizes flexIntrinsicSizes(Box& box, LayoutContext& context);
bool ratioUsedWidth(Box& box, LayoutContext& context, LayoutUnit containingHeight, LayoutUnit& width);
LayoutUnit shrinkToFit(Box& box, LayoutContext& context, LayoutUnit available);
bool resolveUsedWidth(Box& box, LayoutContext& context, LayoutUnit containingWidth, LayoutUnit& width);
LayoutUnit lastLineBaseline(Box& box);
LayoutUnit firstLineBaseline(Box& box);
LayoutUnit verticalLineBaseline(const Box& box, bool last);
void positionListMarker(Box& item, LayoutContext& context);
void relativeOffset(const Box& box, LayoutUnit containingWidth, LayoutUnit containingHeight, LayoutUnit& x, LayoutUnit& y);
bool inlineRelativeOffset(const Box& box, const Box& block, LayoutUnit containingWidth, LayoutUnit containingHeight, LayoutUnit& x, LayoutUnit& y);
void shiftContents(Box& box, LayoutUnit offset);
bool shrinksInFlow(const Box& box);
Box* renderedLegend(const Box& box);
void alignInFlow(Box& box, const Box& container, LayoutUnit left, LayoutUnit available);
void applyRelativeOffset(Box& box, LayoutUnit containingWidth, LayoutUnit containingHeight);

}
