#pragma once

#include "dom/element.h"
#include "image/image.h"
#include "layout/layout_unit.h"
#include "style/computed_style.h"

namespace mh::layout {

using style::ComputedStyle;
using style::Keyword;
using style::StyleRef;

enum class BoxKind : u8 {
    Viewport,
    Block,
    Inline,
    Text,
    LineBreak,
    Replaced,
    Flex,
    Grid,
    Table,
    TableSection,
    TableRow,
    TableCell,
    TableColumn,
    TableCaption,
    ListMarker,
};

enum BoxFlag : u32 {
    kBoxAnonymous = 1u << 0,
    kBoxInlineLevel = 1u << 1,
    kBoxFloating = 1u << 2,
    kBoxOutOfFlow = 1u << 3,
    kBoxFixed = 1u << 4,
    kBoxFormattingRoot = 1u << 5,
    kBoxChildrenInline = 1u << 6,
    kBoxNeedsLayout = 1u << 7,
    kBoxChildNeedsLayout = 1u << 8,
    kBoxGenerated = 1u << 9,
    kBoxRelative = 1u << 10,
    kBoxSticky = 1u << 11,
    kBoxClipsOverflow = 1u << 12,
    kBoxListItem = 1u << 13,
    kBoxBlockInInline = 1u << 14,
    kBoxRtl = 1u << 15,
    kBoxPositionedContainer = 1u << 16,
    kBoxOutsideMarker = 1u << 17,
    kBoxTopLayer = 1u << 18,
    kBoxBackdrop = 1u << 19,
    kBoxCollapsedBorder = 1u << 20,
    kBoxCollapsedCell = 1u << 21,
    kBoxClippedTableSpan = 1u << 22,
    kBoxOverflowValid = 1u << 23,
    kBoxCounterScope = 1u << 24,
    kBoxCounterReader = 1u << 25,
    kBoxButton = 1u << 26,
    kBoxFieldset = 1u << 27,
    kBoxPaintsScrollerWhole = 1u << 28,
    kBoxPaintsScrollerApart = 1u << 29,
    kBoxPaintsInlineLayer = kBoxPaintsScrollerApart,
    kBoxMultiColumn = 1u << 30,
    kBoxColumnSpan = 1u << 31,
};

struct InlineContent;

struct Box {
    BoxKind kind;
    u32 flags;
    StyleRef style;
    dom::Node* node;
    Box* parent;
    Box* firstChild;
    Box* lastChild;
    Box* previous;
    Box* next;
    const dom::ElementData* styleOwner;
    Box* previousForStyleOwner;
    Box* nextForStyleOwner;
    LayoutUnit x;
    LayoutUnit y;
    LayoutUnit width;
    LayoutUnit height;
    BoxStrut margin;
    BoxStrut border;
    BoxStrut padding;
    LayoutUnit baseline;
    LayoutUnit staticX;
    LayoutUnit staticY;
    LayoutUnit intrinsicMinimum;
    LayoutUnit intrinsicMaximum;
    u32 intrinsicPass;
    LayoutUnit contentMinimum;
    LayoutUnit contentMaximum;
    u32 contentIntrinsicPass;
    LayoutUnit naturalHeight;
    LayoutUnit naturalHeightWidth;
    LayoutUnit naturalHeightContaining;
    LayoutUnit naturalHeightEdges;
    u32 naturalHeightPass;

    bool has(u32 flag) const { return flags & flag; }
    bool hasFlowStorage() const { return kind == BoxKind::Block || kind == BoxKind::Flex || kind == BoxKind::Grid; }
    bool supportsPaintRecords() const { return hasFlowStorage() || kind == BoxKind::Replaced; }
    bool isInlineLevel() const { return flags & kBoxInlineLevel; }
    bool isAtomicInline() const { return (flags & kBoxInlineLevel) && kind != BoxKind::Inline && kind != BoxKind::Text && kind != BoxKind::LineBreak; }
    bool isOutOfFlow() const { return flags & kBoxOutOfFlow; }
    bool isFloating() const { return flags & kBoxFloating; }
    bool isInFlow() const { return !(flags & (kBoxOutOfFlow | kBoxFloating)); }
    bool isBlockContainer() const { return kind == BoxKind::Block || kind == BoxKind::Viewport || kind == BoxKind::TableCell || kind == BoxKind::TableCaption; }
    bool childrenInline() const { return flags & kBoxChildrenInline; }
    const ComputedStyle& computed() const { return *style; }
    LayoutUnit contentWidth() const { return width - border.horizontal() - padding.horizontal(); }
    LayoutUnit contentHeight() const { return height - border.vertical() - padding.vertical(); }
    LayoutUnit marginBoxWidth() const { return width + margin.horizontal(); }
    LayoutUnit marginBoxHeight() const { return height + margin.vertical(); }

    void invalidateGeometry();
    void forgetIntrinsicSizes() { intrinsicPass = contentIntrinsicPass = naturalHeightPass = 0; }
    void invalidatePaint();
    void appendChild(Box* child);
    void insertBefore(Box* child, Box* reference);
    void removeChild(Box* child);
};

struct MarginStrut {
    LayoutUnit positive;
    LayoutUnit negative;

    void append(LayoutUnit margin)
    {
        if (margin > LayoutUnit())
            positive = maxUnit(positive, margin);
        else
            negative = maxUnit(negative, -margin);
    }

    void append(const MarginStrut& other)
    {
        positive = maxUnit(positive, other.positive);
        negative = maxUnit(negative, other.negative);
    }

    LayoutUnit sum() const { return positive - negative; }
};

struct BlockResult {
    MarginStrut before;
    MarginStrut after;
    bool selfCollapsing;
};

struct OverflowBounds {
    LayoutUnit right;
    LayoutUnit bottom;
    LayoutUnit left;
    LayoutUnit top;

    void include(LayoutUnit x, LayoutUnit y, LayoutUnit width, LayoutUnit height)
    {
        right = maxUnit(right, x + width);
        bottom = maxUnit(bottom, y + height);
        left = minUnit(left, x);
        top = minUnit(top, y);
    }
};

struct PaintRecordBox : Box {
    u32 contentRecord;
    u32 decorationRecord;

    void clearPaintRecords() { contentRecord = decorationRecord = 0; }
};

struct FlowBox : PaintRecordBox {
    OverflowBounds overflow;
    LayoutUnit measuredWidth;
    LayoutUnit measuredHeight;
    LayoutUnit containingHeight;
    LayoutUnit fixedHeight;
    BoxStrut measuredPadding;
};

struct BlockBox : FlowBox {
    InlineContent* inlineContent;
    LayoutUnit marginTop;
    LayoutUnit marginBottom;
    BlockResult blockResult;
};

struct CollapsedBorderSegment {
    LayoutUnit x;
    LayoutUnit y;
    LayoutUnit width;
    LayoutUnit height;
    LayoutUnit thickness;
    i64 precedence;
    u32 color;
    Keyword style;
    bool horizontal;
};

struct TableBox : Box {
    Vector<CollapsedBorderSegment, Pool::Layout> collapsedBorders;
};

struct GridRowItem {
    Box* box;
    i32 start;
    i32 span;
    LayoutUnit height;
};

struct InheritedTracks {
    i32 line { 0 };
    i32 span { 0 };
    Vector<LayoutUnit, Pool::Layout> edges {};
};

struct GridBox : FlowBox {
    Vector<LayoutUnit, Pool::Layout> columnSizes;
    Vector<LayoutUnit, Pool::Layout> rowSizes;
    u32 implicitColumns;
    u32 implicitRows;
    InheritedTracks inheritedWidths;
    InheritedTracks inheritedHeights;
    Vector<GridRowItem, Pool::Layout> rowItems;
};

struct TextBox : Box {
    const char* text;
    u32 length;
    u32 firstOffsetRun;
    u32 offsetRunCount;
    bool owned;
};

struct ReplacedBox : PaintRecordBox {
    LayoutUnit intrinsicWidth;
    LayoutUnit intrinsicHeight;
    float intrinsicRatio;
    bool hasIntrinsicWidth;
    bool hasIntrinsicHeight;
    u32 generatedIndex;
    style::TreeRef generatedTree;
    const css::Value* generatedImage;
    Ref<image::Image> picture;
};

Box* createBox(BoxKind kind, StyleRef style, dom::Node* node);
void setText(TextBox& box, StringView text);
void destroyBox(Box* box);
void destroyTree(Box* root);

MH_ALWAYS_INLINE BlockBox* asBlock(Box* box)
{
    return static_cast<BlockBox*>(box);
}

MH_ALWAYS_INLINE const BlockBox* asBlock(const Box* box)
{
    return static_cast<const BlockBox*>(box);
}

MH_ALWAYS_INLINE TextBox* asText(Box* box)
{
    return static_cast<TextBox*>(box);
}

MH_ALWAYS_INLINE ReplacedBox* asReplaced(Box* box)
{
    return static_cast<ReplacedBox*>(box);
}

bool hasBlockContainerStorage(BoxKind kind);

}
