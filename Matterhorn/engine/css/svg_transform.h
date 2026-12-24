#pragma once

#include "base/plane_transform.h"
#include "base/string_view.h"

namespace mh::css {

bool parseSvgTransform(StringView input, PlaneTransform& transform);

}
