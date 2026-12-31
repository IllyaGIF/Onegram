#include "paint/canvas_shadow.h"

#include "paint/box_blur.h"
#include "paint/canvas_blend.h"

#include <math.h>

namespace mh::paint {

namespace {

constexpr float kFinestSigma = 4;
constexpr float kResamplingVariance = 0.25f;
constexpr double kMaximumSigma = 500;

struct Neighbours {
    u32 first;
    u32 second;
    u32 weight;
};

u8 coverageOf(u32 sample)
{
    return static_cast<u8>((sample * 255 + kBlurSampleMaximum / 2) / kBlurSampleMaximum);
}

Neighbours neighbours(double position, u32 size)
{
    const double inside = fmax(0, fmin(position, size - 1.0));
    const u32 first = static_cast<u32>(inside);
    return { first, min(first + 1, size - 1), static_cast<u32>((inside - first) * 256 + 0.5) };
}

}

CanvasShadowLayer::CanvasShadowLayer(const CanvasSurface& target, const CanvasPaint& paint, const CanvasShadow& shadow, const CanvasArea& caster)
{
    CanvasClip clip;
    if (!readClipBounds(target.width, target.height, paint.clips, clip) || clip.isEmpty())
        return;
    m_sigma = static_cast<float>(fmin(shadow.blur / 2, kMaximumSigma));
    double scale = 1;
    for (; m_sigma > kFinestSigma; m_sigma /= 2)
        scale /= 2;
    if (scale < 1)
        m_sigma = sqrtf(m_sigma * m_sigma - kResamplingVariance);
    const double reach = (BlurWindow(m_sigma).reach() + 1) / scale;
    const double left = fmax(caster.left + shadow.x, clip.left) - reach, right = fmin(caster.right + shadow.x, clip.right) + reach;
    const double top = fmax(caster.top + shadow.y, clip.top) - reach, bottom = fmin(caster.bottom + shadow.y, clip.bottom) + reach;
    if (!(left < right) || !(top < bottom))
        return;
    m_left = floor(left * scale);
    m_top = floor(top * scale);
    m_visible = { max(clip.left, static_cast<i32>(floor(left))), max(clip.top, static_cast<i32>(floor(top))),
        min(clip.right, static_cast<i32>(ceil(right))), min(clip.bottom, static_cast<i32>(ceil(bottom))) };
    if (m_visible.isEmpty())
        return;
    m_scaling = { scale, shadow.x * scale - m_left, shadow.y * scale - m_top };
    allocate(static_cast<u32>(ceil(right * scale) - m_left), static_cast<u32>(ceil(bottom * scale) - m_top));
}

void CanvasShadowLayer::blur()
{
    auto* const samples = reinterpret_cast<u16*>(m_pixels);
    const usize count = static_cast<usize>(m_width) * m_height;
    for (usize index = 0; index < count; ++index)
        samples[index] = static_cast<u16>(m_pixels[index * 4 + 3] * 257u >> 4);
    blurLines<CoverageLane>(samples, m_sigma, m_height, m_width, m_width, 1);
    blurLines<CoverageLane>(samples, m_sigma, m_width, m_height, 1, m_width);
}

void CanvasShadowLayer::cast(const CanvasSurface& target, const CanvasPaint& paint)
{
    if (isEmpty()) {
        if (paint.operation >= CanvasOperation::FirstBlended)
            CanvasBlendLayer(target, paint, { 0, 0, 0, 0 }).blend(target, paint);
        return;
    }
    blur();
    const u32 width = static_cast<u32>(m_visible.right - m_visible.left), height = static_cast<u32>(m_visible.bottom - m_visible.top);
    const auto* const samples = reinterpret_cast<const u16*>(m_pixels);
    Vector<Neighbours, Pool::Raster> columns;
    columns.reserve(width);
    for (u32 x = 0; x < width; ++x)
        columns.push(neighbours((m_visible.left + x + 0.5) * m_scaling.scale - m_left - 0.5, m_width));
    Vector<u8, Pool::Raster> mask;
    u8* output = mask.appendUninitialized(static_cast<usize>(width) * height);
    for (u32 y = 0; y < height; ++y) {
        const Neighbours row = neighbours((m_visible.top + y + 0.5) * m_scaling.scale - m_top - 0.5, m_height);
        const u16* const upper = samples + static_cast<usize>(row.first) * m_width;
        const u16* const lower = samples + static_cast<usize>(row.second) * m_width;
        if (m_scaling.scale == 1) {
            for (const Neighbours& column : columns)
                *output++ = coverageOf(upper[column.first]);
            continue;
        }
        for (const Neighbours& column : columns) {
            const u32 above = upper[column.first] * (256 - column.weight) + upper[column.second] * column.weight;
            const u32 below = lower[column.first] * (256 - column.weight) + lower[column.second] * column.weight;
            *output++ = coverageOf((above * (256 - row.weight) + below * row.weight + (1u << 15)) >> 16);
        }
    }
    if (paint.operation < CanvasOperation::FirstBlended) {
        paintCanvasCoverage(target, paint, mask.data(), m_visible);
        return;
    }
    CanvasBlendLayer layer(target, paint, { static_cast<double>(m_visible.left), static_cast<double>(m_visible.top), static_cast<double>(m_visible.right), static_cast<double>(m_visible.bottom) });
    if (!layer.isEmpty())
        layer.tint(mask.data(), paint);
    layer.blend(target, paint);
}

}
