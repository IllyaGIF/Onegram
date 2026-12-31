#pragma once

#include "paint/display_list.h"
#include "style/computed_style.h"

namespace mh::paint {

struct TextShadow {
    float x;
    float y;
    float sigma;
    u32 color;
};

using FilterSteps = Vector<FilterStep, Pool::Raster>;

void collectFilterSteps(const style::ComputedStyle& style, Arena& scratch, FilterSteps& steps);
void collectTextShadows(const style::ComputedStyle& style, Arena& scratch, Vector<TextShadow, Pool::Raster>& shadows);

}
