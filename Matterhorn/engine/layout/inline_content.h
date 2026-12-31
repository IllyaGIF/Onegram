#pragma once

#include "layout/box.h"
#include "text/shaper.h"

namespace mh::layout {

enum class InlineItemType : u8 {
    Text,
    OpenTag,
    CloseTag,
    Atomic,
    Floating,
    OutOfFlow,
    ForcedBreak,
    BlockInInline,
    Control,
};

constexpr u8 kItemEndsWithCollapsibleSpace = 1;
constexpr u8 kItemPreserveSpaces = 2;
constexpr u8 kItemNoWrap = 4;
constexpr u8 kItemBreakSpaces = 8;
constexpr u8 kItemOutsideMarker = 16;
constexpr u8 kItemTabs = 32;

struct InlineItem {
    InlineItemType type;
    u8 bidiLevel;
    u8 flags;
    u32 start;
    u32 end;
    Box* box;
    text::FontCascade* fonts;
    text::ShapeResult* shape;
    i32* advances;
};

enum class FragmentType : u8 {
    Line,
    Text,
    InlineBox,
    Atomic,
};

constexpr u8 kFragmentStartEdge = 1;
constexpr u8 kFragmentEndEdge = 2;
constexpr u8 kFragmentHyphen = 4;
constexpr u8 kFragmentEllipsized = 8;

struct FragmentItem {
    FragmentType type;
    u8 bidiLevel;
    u8 flags;
    u32 descendants;
    LayoutUnit x;
    LayoutUnit y;
    LayoutUnit width;
    LayoutUnit height;
    LayoutUnit baseline;
    u32 start;
    u32 end;
    u32 item;
    Box* box;
    const text::ShapeResult* shape;
    LayoutUnit expansion;
    u32 visibleStart;
    u32 visibleEnd;
};

struct TextOffsetRun {
    u32 sourceStart;
    u32 sourceEnd;
    u32 renderedStart;
    u32 renderedEnd;
};

struct InlineContent {
    Vector<u16, Pool::Layout> text;
    Vector<TextOffsetRun, Pool::Layout> offsetRuns;
    Vector<InlineItem, Pool::Layout> items;
    Vector<FragmentItem, Pool::Layout> fragments;
    Vector<FragmentItem, Pool::Layout> ellipses;
    Vector<u8, Pool::Layout> breaks;
    Vector<text::ShapeResult*, Pool::Layout> extraShapes;
    u8 baseLevel;
    bool bidi;
    bool itemsValid;
    bool relative { false };
    bool vertical { false };
    bool sidewaysLeft { false };
};

InlineContent* createInlineContent();
void destroyInlineContent(InlineContent* content);
void clearInlineItems(InlineContent& content);
void clearFragments(InlineContent& content);

}
