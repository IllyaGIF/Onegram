#pragma once

#include "dom/element.h"
#include "dom/identified_elements.h"
#include "dom/node_release.h"
#include "layout/replaced_content.h"
#include "paint/display_list.h"

namespace mh::layout { class LayoutContext; }
namespace mh::style { class StyleResolver; }
namespace mh::text { class GlyphCache; }

namespace mh::paint {

class SvgPieces {
public:
    SvgPieces() = default;
    SvgPieces(SvgPieces&& other) : m_pieces(move(other.m_pieces)) {}
    SvgPieces& operator=(SvgPieces&& other);
    ~SvgPieces() { clear(); }
    void clear();

private:
    friend class SvgScene;
    struct Piece;
    Vector<Piece*, Pool::Image> m_pieces;
};

struct SvgDependencies {
    Vector<const dom::ElementData*, Pool::Raster> styles;
    bool instances { false };
    bool selfContained { true };
    bool awaitsFile { false };
    bool restyled { false };
    SvgPieces pieces;

    void forgetNodes(const dom::DetachedTree& tree)
    {
        for (usize index = styles.size(); index-- > 0;) {
            if (tree.containsData(styles[index]))
                styles.removeUnordered(index);
        }
    }
};

class SvgCache {
public:
    SvgCache() = default;
    ~SvgCache();
    SvgCache(const SvgCache&) = delete;
    SvgCache& operator=(const SvgCache&) = delete;
    void clear();

    text::GlyphCache& glyphs();
    dom::IdentifiedElements& identified() { return m_identified; }

private:
    friend class SvgScene;
    struct Entry;
    Vector<Entry*, Pool::Image> m_entries;
    text::GlyphCache* m_glyphs { nullptr };
    dom::IdentifiedElements m_identified;
    usize m_bytes { 0 };
    u64 m_nextReport { 0 };
    u32 m_parsed { 0 };
    u32 m_reused { 0 };
    u32 m_rasterized { 0 };
    u32 m_hits { 0 };
};

float svgAspectRatio(dom::Element* element);
bool isSvgElementSelected(dom::Element* element);
struct SvgRasterLimits {
    float extent { 1024 };
    float area { 512u << 10 };
    Ref<image::Image>* complete { nullptr };
};

void paintInlineSvg(dom::Element* element, const Rect& viewport, DisplayList& list, float scale, style::StyleResolver& resolver, layout::LayoutContext& context,
    SvgCache* cache = nullptr, SvgDependencies* dependencies = nullptr, const layout::ReplacedContent* content = nullptr,
    const SvgRasterLimits& limits = {});
void paintSvgRoot(dom::Element* root, const Rect& viewport, DisplayList& list, style::StyleResolver& resolver, layout::LayoutContext& context,
    const layout::ReplacedContent& content, SvgRasterLimits limits);
dom::Element* inlineSvgHit(dom::Element* root, float width, float height, float x, float y, style::StyleResolver& resolver, layout::LayoutContext& context, SvgCache* cache = nullptr);
bool inlineSvgBounds(dom::Element* root, dom::Element* element, float width, float height,
    const PlaneTransform& coordinates, PlaneRect& result, style::StyleResolver& resolver, layout::LayoutContext& context, SvgCache* cache = nullptr);
bool inlineSvgComputedTransform(dom::Element* root, dom::Element* element, float width, float height, Vector<char>& output, style::StyleResolver& resolver, layout::LayoutContext& context, SvgCache* cache = nullptr);
bool inlineSvgUserTransform(dom::Element* root, dom::Element* element, float width, float height, PlaneTransform& result,
    style::StyleResolver& resolver, layout::LayoutContext& context, SvgCache* cache = nullptr);
bool inlineSvgObjectBounds(dom::Element* root, dom::Element* element, float width, float height, PlaneRect& result,
    style::StyleResolver& resolver, layout::LayoutContext& context, SvgCache* cache = nullptr, const layout::ReplacedContent* content = nullptr);

}
