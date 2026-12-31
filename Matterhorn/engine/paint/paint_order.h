#pragma once

#include "layout/box.h"
#include "paint/box_clip.h"

namespace mh::paint {

constexpr u32 kScrollerPainting = layout::kBoxPaintsScrollerWhole | layout::kBoxPaintsScrollerApart;

struct PaintEntry {
    layout::Box* box;
    float x;
    float y;
    i32 z;
    bool escapesClip;
    i32 clip { -1 };
    bool reserved { false };
};

struct PaintClip {
    layout::Box* box;
    float x;
    float y;
    i32 parent;
    bool scrolls;
    bool rectangle { false };
};

RoundedClip clipOf(const PaintClip& clip, float& scrollX, float& scrollY);

using PaintEntries = Vector<PaintEntry, Pool::Raster>;
using PaintClips = Vector<PaintClip, Pool::Raster>;

struct PaintLists {
    PaintEntries blocks;
    PaintEntries floats;
    PaintEntries clipped;
    PaintEntries positioned;
    PaintClips clips;

    void clear();
    bool matchesScrolling() const;
};

bool scrollsContent(const layout::Box& box);
bool isInlineLayer(const layout::Box& box);
const layout::Box* inlineLayerOf(const layout::Box* box);
layout::Box& inlineLayerContainer(layout::Box& box);
bool paintsAsPositioned(const layout::Box& box);
void collectPaintOrder(layout::Box& parent, float frameX, float frameY, PaintLists& lists, float scrollX = 0, float scrollY = 0);

}
