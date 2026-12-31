#pragma once

#include "paint/canvas_batch.h"
#include "paint/canvas_blend.h"
#include "paint/canvas_shadow.h"
#include "script/canvas_path.h"

namespace mh::script {

class CanvasRecording {
public:
    static constexpr usize kMaximumBytes = 4u << 20;

    CanvasRecording(u32 width, u32 height, bool opaque);

    void castShadow(const paint::CanvasPaint&, const paint::CanvasShadow&);
    void blendNext(const paint::CanvasPaint&);
    void fill(const paint::CanvasPaint&, const CanvasPath&, CanvasPath::Rule);
    void stroke(const paint::CanvasPaint&, const CanvasPath&, const CanvasPath::Stroke&);
    void drawMask(const paint::CanvasPaint&, const paint::CanvasBitmap& mask, const paint::CanvasPlacement&);
    void drawImage(const paint::CanvasPaint&, js::Value buffer, const paint::CanvasBitmap& image, bool smooth, const paint::CanvasPlacement&);

    u32 holdImage(js::Value buffer, const paint::CanvasBitmap& image);

    bool isEmpty() const { return m_commands.isEmpty(); }
    bool isFull() const;
    bool holdsImages() const { return !m_images.isEmpty(); }
    usize bytes() const;
    bool startsEmpty() const;
    bool isWorthAccelerating(double& missedSaving) const;
    bool accelerate(u8* pixels) const;
    void rasterize(u8* pixels) const;

private:
    enum class Kind : u8 { Fill, Stroke, Disc, Mask, Image, Shadow, Blend };

    struct Range {
        u32 start { 0 };
        u32 count { 0 };

        bool operator==(const Range& other) const { return start == other.start && count == other.count; }
    };

    struct Command {
        Kind kind;
        paint::CanvasOperation operation;
        CanvasPath::Rule rule;
        bool smooth;
        u32 color;
        float opacity;
        Range clips;
        Range gradient;
        Range geometry;
        u32 resource;
        u32 pattern;
        u32 width;
        u32 height;
    };

    struct Pen {
        paint::CanvasStroke shape;
        double dashOffset;
        bool transformed;
        Range dash;
    };

    struct StraightLine {
        const double* ends;
        double length;
        double halfLength;
        double halfWidth;
    };

    struct HeldImage {
        js::Global buffer;
        const u8* pixels;
    };

    struct Tracing {
        CanvasPath path;
        CanvasPath::Shape shape;
        Range flattened;
    };

    Command& append(Kind, const paint::CanvasPaint&);
    Range keep(Span<const double> numbers, const Range& previous);
    u32 keepPattern(const paint::CanvasPattern&);
    paint::CanvasPaint paintOf(const Command&) const;
    u32 keepPen(const CanvasPath::Stroke&);
    Span<const double> numbers(const Range& range) const { return { m_numbers.data() + range.start, range.count }; }
    bool coversSurface(const paint::CanvasPaint&, Span<const double> commands) const;
    bool recordDisc(const paint::CanvasPaint&, const CanvasPath&, const CanvasPath::Stroke* stroke);
    double discSaving(const paint::CanvasDisc&) const;
    bool estimateSaving(double& microseconds) const;
    template <typename T> T structure(const Command&) const;
    double savingFor(const Command&) const;
    double boxSaving(double width, double height, double area) const;
    double coveredPixels(const CanvasPath::Extent&) const;
    bool findStraightLine(const Command&, StraightLine&) const;
    bool addToBatch(const Command&, CanvasPath&, CanvasPath::Shape&, paint::CanvasBatch&) const;
    void trace(const Command&, Tracing&) const;
    paint::CanvasArea areaOf(const Command&, Tracing&) const;
    void paintInto(paint::CanvasLayer&, const Command&, float opacity, Tracing&) const;
    void rasterizeShadow(const paint::CanvasSurface&, const Command& shadow, const Command& caster, Tracing&) const;
    void rasterizeBlended(const paint::CanvasSurface&, const Command&, Tracing&) const;
    void discard();

    const u32 m_width;
    const u32 m_height;
    const bool m_opaque;
    Vector<Command, Pool::Raster> m_commands;
    Vector<double, Pool::Raster> m_numbers;
    Vector<u8, Pool::Raster> m_masks;
    Vector<Pen, Pool::Raster> m_pens;
    Vector<HeldImage, Pool::Raster> m_images;
    Vector<paint::CanvasPattern, Pool::Raster> m_patterns;
    usize m_imageBytes { 0 };
    Range m_lastClips;
    Range m_lastGradient;
    Range m_lastGeometry;
};

}
