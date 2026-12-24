#pragma once

#include "base/vector.h"

namespace mh::paint {

enum class CanvasOperation : u8 {
    SourceOver,
    DestinationOver,
    Clear,
    Opaque,
    Count,
};

struct CanvasSurface {
    u8* pixels;
    u32 width;
    u32 height;
    bool opaque;
};

struct CanvasPaint {
    CanvasOperation operation;
    u32 color;
    float opacity;
    Span<const double> gradient;
    Span<const double> clips;
};

struct CanvasBitmap {
    const u8* pixels;
    u32 width;
    u32 height;
};

struct CanvasPlacement {
    double matrix[6];
    double sourceX;
    double sourceY;
    double sourceWidth;
    double sourceHeight;
    double x;
    double y;
    double width;
    double height;
};

bool paintCanvasShape(const CanvasSurface& surface, const CanvasPaint& paint, Span<const double> shape);
bool paintCanvasImage(const CanvasSurface& surface, const CanvasPaint& paint, const CanvasBitmap& image, bool smooth, const CanvasPlacement& placement);
bool paintCanvasMask(const CanvasSurface& surface, const CanvasPaint& paint, const CanvasBitmap& mask, const CanvasPlacement& placement);
void resampleCanvasBitmap(const CanvasBitmap& source, bool smooth, bool flipped, u32 width, u32 height, u8* output);
void unpackCanvasPixels(u32* pixels, usize count);

}
