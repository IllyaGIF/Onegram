#pragma once

#include "dom/element.h"
#include "layout/replaced_content.h"
#include "paint/display_list.h"

namespace mh::style { class StyleResolver; }

namespace mh::paint {

struct SvgDependencies {
    Vector<const dom::ElementData*, Pool::Raster> styles;
    bool instances { false };
};

class SvgCache {
public:
    SvgCache() = default;
    ~SvgCache();
    SvgCache(const SvgCache&) = delete;
    SvgCache& operator=(const SvgCache&) = delete;
    void clear();

private:
    friend class SvgScene;
    struct Entry;
    Vector<Entry*, Pool::Image> m_entries;
    usize m_bytes { 0 };
    u64 m_nextReport { 0 };
    u32 m_parsed { 0 };
    u32 m_reused { 0 };
    u32 m_rasterized { 0 };
    u32 m_hits { 0 };
};

float svgAspectRatio(dom::Element* element);
void paintInlineSvg(dom::Element* element, const Rect& viewport, DisplayList& list, float scale, style::StyleResolver& resolver,
    SvgCache* cache = nullptr, SvgDependencies* dependencies = nullptr, const layout::ReplacedContent* content = nullptr);
Ref<image::Image> rasterizeSvgImage(const image::Image& picture, float width, float height, float scale, SvgCache* cache = nullptr);
void paintSvgImage(const image::Image& picture, const Rect& viewport, const Rect& clip, DisplayList& list, float scale, SvgCache* cache = nullptr);
dom::Element* inlineSvgHit(dom::Element* root, float width, float height, float x, float y, style::StyleResolver& resolver, SvgCache* cache = nullptr);
bool inlineSvgBounds(dom::Element* root, dom::Element* element, float width, float height,
    const PlaneTransform& coordinates, PlaneRect& result, style::StyleResolver& resolver, SvgCache* cache = nullptr);
bool inlineSvgComputedTransform(dom::Element* root, dom::Element* element, float width, float height, Vector<char>& output, style::StyleResolver& resolver, SvgCache* cache = nullptr);

}
