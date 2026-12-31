#pragma once

#include "layout/inline_content.h"
#include "layout/layout_context.h"
#include "text/line_break.h"

namespace mh::layout {

constexpr u16 kZeroWidthSpace = 0x200b;
constexpr u16 kSoftHyphen = 0xad;

void collectInlineItems(BlockBox& block, LayoutContext& context);
void appendTransformedText(Vector<u16, Pool::Layout>& text, u32 code, const ComputedStyle& style, bool& previousLetter);
void placeTabs(InlineItem& item, u32 start, LayoutUnit position);
inline bool breaksAtSoftHyphen(const InlineContent& content, const InlineItem& item, u32 offset)
{
    return offset > item.start && content.text[offset - 1] == kSoftHyphen && content.breaks[offset] == text::kLineBreakAllowed;
}
text::ShapeResult* shapeHyphen(const InlineItem& item, LayoutContext& context);
LayoutUnit itemWidth(const InlineItem& item, u32 start, u32 end);
bool isCollapsibleSpaceAt(const InlineContent& content, const InlineItem& item, u32 offset);

struct TextFragmentRegion {
    LayoutUnit x;
    LayoutUnit y;
    LayoutUnit width;
    LayoutUnit height;
};

u32 renderedTextOffset(const InlineContent& content, const TextBox& box, u32 source, bool trailing);
TextFragmentRegion textFragmentRegion(const InlineContent& content, const FragmentItem& fragment, u32 start, u32 end, bool collapsed);

}
