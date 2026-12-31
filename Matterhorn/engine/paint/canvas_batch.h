#pragma once

#include "paint/canvas_raster.h"

namespace mh::paint {

struct CanvasVertex {
    float x;
    float y;
    float localX;
    float localY;
    float extentX;
    float extentY;
    u8 color[4];
};

enum class CanvasPrimitive : u8 {
    Disc,
    Box,
    Mask,
    Count,
};

struct CanvasRun {
    CanvasPrimitive primitive;
    CanvasClip clip;
    u32 firstQuad;
    u32 quads;
};

class CanvasBatch {
public:
    static constexpr u32 kAtlasWidth = 1024;
    static constexpr u32 kMaximumAtlasHeight = 2048;

    CanvasBatch(u32 width, u32 height, bool opaque);

    bool setClips(Span<const double> clips);
    void setColor(u32 color, float opacity);
    void addDisc(double x, double y, double outerRadius, double innerRadius);
    void addBox(double x, double y, double axisX, double axisY, double halfLength, double halfWidth);
    bool addMask(const CanvasBitmap& mask, const CanvasPlacement& placement);
    bool addShape(Vector<double, Pool::Raster>& shape);

    u32 width() const { return m_width; }
    u32 height() const { return m_height; }
    bool isOpaque() const { return m_opaque; }
    Span<const CanvasVertex> vertices() const { return m_vertices.span(); }
    Span<const CanvasRun> runs() const { return m_runs.span(); }
    const u8* atlas() const { return m_atlas.data(); }
    u32 atlasHeight() const { return static_cast<u32>(m_atlas.size() / kAtlasWidth); }

private:
    struct Slot {
        u32 x;
        u32 y;
    };

    struct Corner {
        double x;
        double y;
        double localX;
        double localY;
    };

    void addQuad(CanvasPrimitive, const Corner (&corners)[4], double extentX, double extentY);
    bool reserveSlot(u32 width, u32 height, Slot& slot);
    u8* atlasRow(const Slot& slot, u32 row);
    void addMaskQuad(const Slot& slot, u32 width, u32 height, double x, double y, double scaleX, double scaleY);
    template <typename Paint> bool addCoverage(double left, double top, double right, double bottom, Paint&& paint);

    const u32 m_width;
    const u32 m_height;
    const bool m_opaque;
    u8 m_color[4] {};
    CanvasClip m_clip;
    Slot m_nextSlot { 0, 0 };
    u32 m_shelfHeight { 0 };
    Vector<CanvasVertex, Pool::Raster> m_vertices;
    Vector<CanvasRun, Pool::Raster> m_runs;
    Vector<u8, Pool::Raster> m_atlas;
};

void unpremultiplyCanvasPixels(u8* pixels, usize count);
void copyPremultipliedCanvasPixels(const u8* pixels, u32* output, usize count);

}
