#pragma once

#include "base/vector.h"

namespace mh::paint {

enum class StrokeCap : u8 { Butt, Round, Square };
enum class StrokeJoin : u8 { Miter, Round, Bevel };

struct CanvasStroke {
    double width;
    double miterLimit;
    StrokeCap cap;
    StrokeJoin join;
    double matrix[6];
};

using StrokeOutline = Vector<double, Pool::Raster>;

bool strokeCanvasPaths(const CanvasStroke& stroke, Span<const double> paths, StrokeOutline& shape);

}
