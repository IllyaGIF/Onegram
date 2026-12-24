#pragma once

#include "layout/inline_content.h"
#include "layout/layout_context.h"

namespace mh::layout {

void collectInlineItems(BlockBox& block, LayoutContext& context);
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
