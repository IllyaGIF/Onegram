#pragma once

#include "base/plane_transform.h"
#include "dom/element.h"
#include "layout/layout_context.h"
#include "paint/display_list.h"

namespace mh::style { class StyleResolver; }
namespace mh::text { class GlyphCache; }

namespace mh::paint {

enum SvgTextDecoration : u8 {
    kSvgUnderline = 1,
    kSvgOverline = 2,
    kSvgLineThrough = 4,
};

struct SvgTextEnvironment {
    float width;
    float height;
    style::StyleResolver& resolver;
    layout::LayoutContext& context;
    bool instance;
    Vector<const dom::ElementData*, Pool::Raster>* dependencies;
};

struct SvgGlyphSpan {
    Ref<text::Font> font;
    u32 first;
    u32 count;
};

struct SvgTextRun {
    dom::Element* element;
    style::StyleRef style;
    Ref<text::Font> font;
    PlaneTransform transform;
    float width;
    u32 firstSpan;
    u32 spanCount;
    u8 decorations;
};

struct SvgTextLayout {
    Vector<SvgTextRun> runs;
    Vector<SvgGlyphSpan> spans;
    Vector<GlyphPosition> glyphs;
};

void layoutSvgText(dom::Element* element, const style::ComputedStyle& style, const SvgTextEnvironment& environment, SvgTextLayout& output);
void appendSvgTextOutline(Vector<char>& output, text::GlyphCache& glyphs, const SvgTextLayout& layout, const SvgTextRun& run);
void drawSvgText(DisplayList& list, const SvgTextLayout& layout, const SvgTextRun& run, u32 color);

}
