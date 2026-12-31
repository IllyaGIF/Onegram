#pragma once

#include "paint/canvas_raster.h"

namespace mh::paint {

struct CanvasArea {
    double left;
    double top;
    double right;
    double bottom;

    bool isEmpty() const { return !(left < right) || !(top < bottom); }
};

CanvasArea canvasShapeArea(Span<const double> shape);
CanvasArea canvasDiscArea(const CanvasDisc&);
CanvasArea canvasPlacementArea(const CanvasPlacement&);
void paintCanvasStencil(const CanvasSurface&, const CanvasPaint&, const CanvasPlacement&);

class CanvasLayer {
public:
    CanvasLayer(const CanvasLayer&) = delete;
    CanvasLayer& operator=(const CanvasLayer&) = delete;

    bool isEmpty() const { return !m_pixels; }
    CanvasSurface surface() const { return { m_pixels, m_width, m_height, false }; }
    CanvasPaint paintOf(const CanvasPaint& caster, float opacity);

    void place(Span<double> shape) const;
    void place(CanvasDisc&) const;
    void place(CanvasPlacement&) const;

protected:
    CanvasLayer() = default;
    ~CanvasLayer();

    void allocate(u32 width, u32 height);

    CanvasScaling m_scaling { 1, 0, 0 };
    u32 m_width { 0 };
    u32 m_height { 0 };
    u8* m_pixels { nullptr };

private:
    usize bytes() const { return static_cast<usize>(m_width) * m_height * 4; }

    Vector<double, Pool::Raster> m_gradient;
    CanvasPattern m_pattern {};
};

}
