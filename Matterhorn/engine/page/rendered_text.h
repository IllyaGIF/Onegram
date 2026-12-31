#pragma once

#include "base/vector.h"
#include "dom/element.h"

namespace mh::page {

bool isBeingRendered(dom::Element* element);
Vector<u16, Pool::Layout> renderedText(dom::Element* element);

}
