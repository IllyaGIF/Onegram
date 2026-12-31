#pragma once

#include "paint/display_list.h"
#include "image/image.h"
#include "text/glyph_cache.h"

namespace mh::paint {

struct Surface {
    u32* pixels;
    i32 width;
    i32 height;
    i32 stride;
};

u32 premultiply(u32 rgba);

struct Transform {
    float scale;
    float x;
    float y;
};

enum class PaintPlane : u8 { Complete, Document, Fixed };

class RasterBuffers {
public:
    RasterBuffers() = default;
    ~RasterBuffers();

    RasterBuffers(const RasterBuffers&) = delete;
    RasterBuffers& operator=(const RasterBuffers&) = delete;

    void* tryTake(usize size);
    void* take(usize size);
    void give(void* block);
    void clear();

private:
    struct Buffer {
        void* memory;
        usize capacity;
        bool taken;
    };

    static constexpr usize kMaximumIdle = 8;

    void* reuse(usize size);

    Vector<Buffer, Pool::Raster> m_buffers;
};

class Rasterizer {
public:
    Rasterizer(Surface& target, text::GlyphCache& glyphs, image::ImageCache& images, RasterBuffers& buffers);
    ~Rasterizer();

    Rasterizer(const Rasterizer&) = delete;
    Rasterizer& operator=(const Rasterizer&) = delete;

    void restrict(const PixelRect& region);
    void clear(u32 rgba);
    void draw(const DisplayList& list, const Transform& transform, float viewportX, float viewportY, PaintPlane plane = PaintPlane::Complete);
    void draw(const DisplayList& list, const Transform& transform, const PlaneContent& content);
    void beginTransparent();
    bool finishTransparent();

    struct Clip {
        i32 x0;
        i32 y0;
        i32 x1;
        i32 y1;
        const u8* mask;
        i32 stride;
        u8* storage;

        const u8* maskAt(i32 x, i32 y) const { return mask ? mask + (y - y0) * stride + (x - x0) : nullptr; }
    };

    struct Target {
        u32* pixels;
        i32 stride;
        i32 originX;
        i32 originY;
        bool layer { false };
        PixelRect painted { 0, 0, 0, 0 };
    };

    struct Layer {
        Target target;
        u32* pixels;
        float opacity;
        usize clipDepth;
        LayerBlend blend;
        const FilterStep* steps { nullptr };
        u32 stepCount { 0 };
        i32 shrink { 0 };
        PlaneTransform transform {};
    };

    const Clip& clip() const { return m_clips.last(); }
    void blendSpan(i32 x, i32 y, i32 length, u8 coverage, u32 color);

private:
    struct TransformSpace {
        PlaneTransform base;
        bool layer;
    };

    void fillRect(const Rect& rect, u32 color);
    void fillPolygon(const PolygonPoint* points, u32 count, u32 color, bool evenOdd = false);
    void fillRoundedRect(const Rect& rect, const Radii& radii, u32 color);
    void fillRing(const FillRingCommand& command);
    void drawGlyphs(const GlyphsCommand& command, const GlyphPosition* positions, const DisplayList& list);
    void drawImage(const DrawImageCommand& command, const DisplayList& list);
    void pushClip(const Rect& rect);
    void pushRoundedClip(const Rect& rect, const Radii& radii);
    void pushPathClip(const Rect& rect, const Radii* radii);
    void pushClipBounds(const Rect& bounds);
    void popClip();
    void drawTransformedImage(const DrawImageCommand& command, image::Image& picture);
    void drawTransformedBitmap(const image::Bitmap& bitmap, const Rect& source, const Rect& bounds, u32 opacity, bool joined = false);
    bool drawTransformedColorGlyph(const text::RasterFont& font, const GlyphPosition& position, u32 opacity);
    void prepareTarget(i32 x0, i32 y0, i32 x1, i32 y1);
    void clearTargetRows(i32 from, i32 to);
    void beginLayer(float opacity, LayerBlend blend = LayerBlend::SourceOver);
    void endLayer();
    void compositeLayer(const Target& source, LayerBlend blend);
    PlaneTransform beginFilter(const FilterCommand& command, const FilterStep* steps);
    void applyFilter(const Layer& layer);
    void applyColorStep(const FilterStep& step);
    void applyBlurStep(float sigma);
    void applyShadowStep(const FilterStep& step, float sigma, i32 x, i32 y);
    void compositeFilter(const Target& source, i32 shrink);
    void execute(const DisplayList& list, const u8* cursor, const u8* end, PlaneTransform& base,
        const PlaneTransform& viewport, float viewportX, float viewportY);
    const u8* drawDepthGroup(const DisplayList& list, const u8* cursor, const u8* end, PlaneTransform base,
        const PlaneTransform& viewport, float viewportX, float viewportY);
    Rect map(const Rect& rect) const;
    bool touchesClip(const Rect& rect) const;
    bool containsClip(const Rect& rect, const Radii& radii) const;
    void fillClip(u32 source);

    MH_ALWAYS_INLINE u32* pixelAt(i32 x, i32 y) const { return m_target.pixels + (y - m_target.originY) * m_target.stride + (x - m_target.originX); }

    Target m_target;
    text::GlyphCache& m_glyphs;
    image::ImageCache& m_images;
    RasterBuffers& m_buffers;
    Vector<Clip, Pool::Raster> m_clips;
    Vector<Layer, Pool::Raster> m_layers;
    PlaneTransform m_transform;
    Vector<PlaneTransform, Pool::Raster> m_transforms;
    Vector<TransformSpace, Pool::Raster> m_spaces;
};

}
