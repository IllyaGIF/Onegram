#pragma once

#include "base/vector.h"
#include "dom/element.h"

namespace mh::style {

void buildPresentationalHints(dom::Element* element, Vector<char, Pool::Style>& hints);
bool parseLegacyColor(StringView value, u32& rgb);

}
