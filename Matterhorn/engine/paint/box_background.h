#pragma once

#include "base/arena.h"
#include "layout/box.h"
#include "layout/replaced_content.h"
#include "paint/display_list.h"
#include "paint/svg.h"

namespace mh::paint {

using style::ComputedStyle;

struct BoxImageKey {
    style::TreeRef tree;
    u32 layer { 0 };
    u32 color { 0 };
    float geometry[11] {};

    bool operator==(const BoxImageKey& other) const;
};

class BoxImageCache {
public:
    struct Entry {
        BoxImageKey key;
        Ref<image::Image> image;
        usize bytes;
        u32 used;
        bool hollow;
    };

    const Entry* find(const BoxImageKey& key);
    const Entry* insert(BoxImageKey&& key, Ref<image::Image>&& image, bool hollow);

private:
    Vector<Entry, Pool::Image> m_entries;
    usize m_bytes { 0 };
    u32 m_clock { 0 };
};

struct BoxEdges {
    float top;
    float right;
    float bottom;
    float left;
};

struct BoxFrame {
    Rect rect;
    Rect canvas;
    Radii radii;
    BoxEdges border;
    BoxEdges padding;
    BoxEdges margin;
    bool coversCanvas;
    bool scrolls;
};

struct ClipShape {
    Vector<PolygonPoint, Pool::Raster> points;
    bool evenOdd { false };
};

void paintBoxShadows(DisplayList& list, BoxImageCache& cache, const ComputedStyle& style, const BoxFrame& frame, bool inset, float deviceScale, Arena& scratch);
struct BoxImageSources {
    BoxImageCache& cache;
    const layout::ReplacedContent* content;
    float deviceScale;
    Arena& scratch;
    u32& awaitedImages;
};

bool hasBackgroundImage(const ComputedStyle& style);
bool paintBorderImage(DisplayList& list, const BoxImageSources& sources, const ComputedStyle& style, const BoxFrame& frame);
void paintGeneratedImage(DisplayList& list, const BoxImageSources& sources, const layout::ReplacedBox& box, const Rect& target);
bool clipsBackgroundToText(const ComputedStyle& style);
void paintBackground(DisplayList& list, const BoxImageSources& sources, const ComputedStyle& style, const BoxFrame& frame, bool textLayers);
bool hasClipPath(const ComputedStyle& style);
void beginClipPath(DisplayList& list, const ComputedStyle& style, const BoxFrame& frame, ClipShape& shape);
void endClipPath(DisplayList& list, const ClipShape& shape);
bool hasMask(const ComputedStyle& style);
void beginMask(DisplayList& list, const BoxFrame& frame);
void endMask(DisplayList& list, const BoxImageSources& sources, const ComputedStyle& style, const BoxFrame& frame);

}
