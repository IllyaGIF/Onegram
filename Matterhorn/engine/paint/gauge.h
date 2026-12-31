#pragma once

#include "dom/document.h"
#include "paint/display_list.h"
#include "style/computed_style.h"

namespace mh::paint {

bool isGauge(dom::Element* element);
void paintGauge(DisplayList& list, dom::Element* element, const style::ComputedStyle& style, const Rect& content, float deviceScale);

}
