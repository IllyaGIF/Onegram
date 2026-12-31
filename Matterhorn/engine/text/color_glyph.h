#pragma once

#include "base/vector.h"
#include "text/sfnt.h"

namespace mh::text {

struct ColorGlyph {
    Vector<u32, Pool::Font> pixels;
    u32 width { 0 };
    u32 height { 0 };
    float left { 0 };
    float bottom { 0 };
};

bool loadColorGlyph(const SfntFont& font, u32 glyph, float size, ColorGlyph& result);

}
