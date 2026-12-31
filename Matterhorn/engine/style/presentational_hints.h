#pragma once

#include "base/vector.h"
#include "dom/element.h"

namespace mh::style {

bool isSvgDrawingAttribute(StringView name);
void buildPresentationalHints(dom::Element* element, Vector<char, Pool::Style>& hints, Vector<char, Pool::Style>& geometryHints);
bool parseLegacyColor(StringView value, u32& rgb);

}
