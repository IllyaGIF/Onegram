#include "paint/canvas_layer.h"

#include <math.h>
#include <string.h>

namespace mh::paint {

namespace {

void include(CanvasArea& area, double x, double y)
{
    area = { fmin(area.left, x), fmin(area.top, y), fmax(area.right, x), fmax(area.bottom, y) };
}

constexpr CanvasArea kNowhere { HUGE_VAL, HUGE_VAL, -HUGE_VAL, -HUGE_VAL };

}

CanvasArea canvasShapeArea(Span<const double> shape)
{
    CanvasArea area = kNowhere;
    for (usize offset = 2; offset < shape.size();) {
        const usize points = static_cast<usize>(shape[offset++]), end = offset + points * 2;
        for (; points > 2 && offset < end; offset += 2)
            include(area, shape[offset], shape[offset + 1]);
        offset = end;
    }
    return area;
}

CanvasArea canvasDiscArea(const CanvasDisc& disc)
{
    const double reach = disc.outerRadius + 1;
    return { disc.x - reach, disc.y - reach, disc.x + reach, disc.y + reach };
}

CanvasArea canvasPlacementArea(const CanvasPlacement& placement)
{
    const double* m = placement.matrix;
    CanvasArea area = kNowhere;
    for (u32 corner = 0; corner < 4; ++corner) {
        const double x = placement.x + (corner & 1 ? placement.width : 0), y = placement.y + (corner & 2 ? placement.height : 0);
        include(area, m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5]);
    }
    return area;
}

void paintCanvasStencil(const CanvasSurface& surface, const CanvasPaint& paint, const CanvasPlacement& placement)
{
    const double* m = placement.matrix;
    double shape[11] { 0, 1, 4 };
    double* point = shape + 3;
    static constexpr u8 kAround[] = { 0, 1, 3, 2 };
    for (const u8 corner : kAround) {
        const double x = placement.x + (corner & 1 ? placement.width : 0), y = placement.y + (corner & 2 ? placement.height : 0);
        *point++ = m[0] * x + m[2] * y + m[4];
        *point++ = m[1] * x + m[3] * y + m[5];
    }
    paintCanvasShape(surface, paint, { shape, sizeof(shape) / sizeof(double) });
}

void CanvasLayer::allocate(u32 width, u32 height)
{
    m_width = width;
    m_height = height;
    m_pixels = static_cast<u8*>(memory::tryAllocate(Pool::Raster, bytes()));
    if (m_pixels)
        memset(m_pixels, 0, bytes());
}

CanvasLayer::~CanvasLayer()
{
    if (m_pixels)
        memory::deallocate(Pool::Raster, m_pixels, bytes());
}

CanvasPaint CanvasLayer::paintOf(const CanvasPaint& caster, float opacity)
{
    CanvasPaint paint { CanvasOperation::SourceOver, caster.color, opacity, {}, {} };
    if (!caster.gradient.isEmpty()) {
        m_gradient.append(caster.gradient.data(), caster.gradient.size());
        scaleCanvasGradient(m_gradient.data(), m_scaling);
        paint.gradient = { m_gradient.data(), m_gradient.size() };
    }
    if (caster.pattern) {
        m_pattern = *caster.pattern;
        scaleInverseMatrix(m_pattern.inverse, m_scaling);
        paint.pattern = &m_pattern;
    }
    return paint;
}

void CanvasLayer::place(Span<double> shape) const
{
    for (usize offset = 2; offset < shape.size();) {
        const usize end = offset + 1 + static_cast<usize>(shape[offset]) * 2;
        for (++offset; offset < end; offset += 2) {
            shape[offset] = shape[offset] * m_scaling.scale + m_scaling.x;
            shape[offset + 1] = shape[offset + 1] * m_scaling.scale + m_scaling.y;
        }
    }
}

void CanvasLayer::place(CanvasDisc& disc) const
{
    disc = { disc.x * m_scaling.scale + m_scaling.x, disc.y * m_scaling.scale + m_scaling.y, disc.outerRadius * m_scaling.scale, disc.innerRadius * m_scaling.scale };
}

void CanvasLayer::place(CanvasPlacement& placement) const
{
    for (double& value : placement.matrix)
        value *= m_scaling.scale;
    placement.matrix[4] += m_scaling.x;
    placement.matrix[5] += m_scaling.y;
}

}
