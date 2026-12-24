#pragma once

#include "layout/box.h"

namespace mh::paint {

struct PaintEntry {
    layout::Box* box;
    float x;
    float y;
    i32 z;
};

using PaintEntries = Vector<PaintEntry, Pool::Raster>;

struct PaintLists {
    PaintEntries blocks;
    PaintEntries floats;
    PaintEntries positioned;
};

bool createsStackingContext(const layout::Box& box);
void collectPaintOrder(layout::Box& parent, float frameX, float frameY, PaintLists& lists, float scrollX = 0, float scrollY = 0);

}
