#pragma once

#include "base/vector.h"

namespace mh::paint {

enum class CanvasOperation : u8 {
    SourceOver,
    DestinationOver,
    Clear,
    Opaque,
    Copy,
    FirstBlended = Copy,
    SourceIn,
    SourceOut,
    DestinationIn,
    DestinationAtop,
    LastUnbounded = DestinationAtop,
    Empty,
    SourceAtop,
    DestinationOut,
    Xor,
    Lighter,
    Multiply,
    Screen,
    Exclusion,
    Overlay,
    Darken,
    Lighten,
    ColorDodge,
    ColorBurn,
    HardLight,
    SoftLight,
    Difference,
    Hue,
    Saturation,
    Color,
    Luminosity,
    Count,
};

enum class CanvasGradientKind : u8 {
    Linear,
    Radial,
    Conic,
    Count,
};

struct CanvasScaling {
    double scale;
    double x;
    double y;
};

struct CanvasSurface {
    u8* pixels;
    u32 width;
    u32 height;
    bool opaque;
};

struct CanvasBitmap {
    const u8* pixels;
    u32 width;
    u32 height;
};

struct CanvasPattern {
    CanvasBitmap image;
    double inverse[6];
    bool repeatsX;
    bool repeatsY;
    bool smooth;
};

struct CanvasPaint {
    CanvasOperation operation;
    u32 color;
    float opacity;
    Span<const double> gradient;
    Span<const double> clips;
    const CanvasPattern* pattern { nullptr };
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

struct CanvasClip {
    i32 left;
    i32 top;
    i32 right;
    i32 bottom;

    bool isEmpty() const { return left >= right || top >= bottom; }
    bool operator==(const CanvasClip& other) const { return left == other.left && top == other.top && right == other.right && bottom == other.bottom; }
};

struct CanvasDisc {
    double x;
    double y;
    double outerRadius;
    double innerRadius;
};

bool paintCanvasShape(const CanvasSurface& surface, const CanvasPaint& paint, Span<const double> shape);
bool paintCanvasDisc(const CanvasSurface& surface, const CanvasPaint& paint, const CanvasDisc& disc);
bool paintCanvasImage(const CanvasSurface& surface, const CanvasPaint& paint, const CanvasBitmap& image, bool smooth, const CanvasPlacement& placement);
bool paintCanvasMask(const CanvasSurface& surface, const CanvasPaint& paint, const CanvasBitmap& mask, const CanvasPlacement& placement);
bool paintCanvasCoverage(const CanvasSurface& surface, const CanvasPaint& paint, const u8* coverage, const CanvasClip& area);
using CanvasSpanVisitor = void (*)(void* context, i32 y, i32 first, i32 last, u8 coverage);
bool scanCanvasClip(const CanvasSurface& surface, Span<const double> clips, const CanvasClip& area, void* context, CanvasSpanVisitor visit);
bool readRectangularClips(u32 width, u32 height, Span<const double> clips, CanvasClip& output);
bool readClipBounds(u32 width, u32 height, Span<const double> clips, CanvasClip& output);
void scaleCanvasGradient(double* gradient, const CanvasScaling&);
void scaleInverseMatrix(double* inverse, const CanvasScaling&);
void alignMaskToPixels(CanvasPlacement& placement);
void resampleCanvasBitmap(const CanvasBitmap& source, bool smooth, bool flipped, u32 width, u32 height, u8* output);
void unpackCanvasPixels(u32* pixels, usize count);

}
