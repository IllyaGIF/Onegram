#pragma once

#include "base/spatial_transform.h"
#include "css/value.h"

namespace mh::style {

bool interpolateTransform(Arena&, const css::Value*, const css::Value*, const css::Value*, double, css::Keyword, css::Value&);
SpatialTransform resolveInterpolatedTransform(const SpatialTransform&, const SpatialTransform&, double);

}
