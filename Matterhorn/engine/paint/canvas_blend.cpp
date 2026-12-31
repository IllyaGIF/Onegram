#include "paint/canvas_blend.h"

#include <math.h>
#include <string.h>

namespace mh::paint {

namespace {

constexpr float kByteScale = 1.0f / 255;

typedef float Channels __attribute__((vector_size(16)));
typedef i32 WholeChannels __attribute__((vector_size(16)));

struct Color {
    float red;
    float green;
    float blue;
};

MH_ALWAYS_INLINE Channels all(float value)
{
    return Channels { value, value, value, value };
}

MH_ALWAYS_INLINE Channels straight(const u8* pixel)
{
    return Channels { static_cast<float>(pixel[0]), static_cast<float>(pixel[1]), static_cast<float>(pixel[2]), 255 } * kByteScale;
}

MH_ALWAYS_INLINE void store(u8* target, Channels value, bool opaque)
{
    const float alpha = value[3];
    if (!(alpha > 0)) {
        const u32 empty = opaque ? 0xff000000u : 0;
        memcpy(target, &empty, sizeof(empty));
        return;
    }
    const Channels bytes = value * (opaque || alpha >= 1 ? 255.0f : 255 / alpha) + 0.5f;
    const WholeChannels whole = __builtin_convertvector(bytes, WholeChannels);
    for (u32 channel = 0; channel < 3; ++channel)
        target[channel] = static_cast<u8>(min(whole[channel], 255));
    target[3] = opaque ? 255 : static_cast<u8>(alpha * 255 + 0.5f);
}

float luminosity(const Color& color)
{
    return 0.3f * color.red + 0.59f * color.green + 0.11f * color.blue;
}

float saturation(const Color& color)
{
    return max(color.red, max(color.green, color.blue)) - min(color.red, min(color.green, color.blue));
}

Color withLuminosity(const Color& color, float target)
{
    const float change = target - luminosity(color);
    Color result { color.red + change, color.green + change, color.blue + change };
    const float lowest = min(result.red, min(result.green, result.blue)), highest = max(result.red, max(result.green, result.blue));
    const auto squeeze = [&](float scale) {
        result = { target + (result.red - target) * scale, target + (result.green - target) * scale, target + (result.blue - target) * scale };
    };
    if (lowest < 0)
        squeeze(target / (target - lowest));
    if (highest > 1)
        squeeze((1 - target) / (highest - target));
    return result;
}

Color withSaturation(const Color& color, float target)
{
    const float lowest = min(color.red, min(color.green, color.blue)), range = saturation(color);
    if (!(range > 0))
        return {};
    const float scale = target / range;
    return { (color.red - lowest) * scale, (color.green - lowest) * scale, (color.blue - lowest) * scale };
}

template <CanvasOperation Operation> MH_ALWAYS_INLINE float blendChannel(float source, float backdrop)
{
    if constexpr (Operation == CanvasOperation::Overlay)
        return blendChannel<CanvasOperation::HardLight>(backdrop, source);
    if constexpr (Operation == CanvasOperation::Darken)
        return min(source, backdrop);
    if constexpr (Operation == CanvasOperation::Lighten)
        return max(source, backdrop);
    if constexpr (Operation == CanvasOperation::ColorDodge)
        return backdrop <= 0 ? 0 : source >= 1 ? 1 : min(1.0f, backdrop / (1 - source));
    if constexpr (Operation == CanvasOperation::ColorBurn)
        return backdrop >= 1 ? 1 : source <= 0 ? 0 : 1 - min(1.0f, (1 - backdrop) / source);
    if constexpr (Operation == CanvasOperation::HardLight)
        return source <= 0.5f ? 2 * source * backdrop : 2 * source - 1 + backdrop * (2 - 2 * source);
    if constexpr (Operation == CanvasOperation::SoftLight) {
        if (source <= 0.5f)
            return backdrop - (1 - 2 * source) * backdrop * (1 - backdrop);
        const float curve = backdrop <= 0.25f ? ((16 * backdrop - 12) * backdrop + 4) * backdrop : sqrtf(backdrop);
        return backdrop + (2 * source - 1) * (curve - backdrop);
    }
    if constexpr (Operation == CanvasOperation::Difference)
        return fabsf(source - backdrop);
}

template <CanvasOperation Operation> MH_ALWAYS_INLINE Color blendColor(const Color& source, const Color& backdrop)
{
    if constexpr (Operation == CanvasOperation::Hue)
        return withLuminosity(withSaturation(source, saturation(backdrop)), luminosity(backdrop));
    if constexpr (Operation == CanvasOperation::Saturation)
        return withLuminosity(withSaturation(backdrop, saturation(source)), luminosity(backdrop));
    if constexpr (Operation == CanvasOperation::Color)
        return withLuminosity(source, luminosity(backdrop));
    if constexpr (Operation == CanvasOperation::Luminosity)
        return withLuminosity(backdrop, luminosity(source));
    if constexpr (Operation < CanvasOperation::Hue)
        return { blendChannel<Operation>(source.red, backdrop.red), blendChannel<Operation>(source.green, backdrop.green), blendChannel<Operation>(source.blue, backdrop.blue) };
}

template <CanvasOperation Operation> MH_ALWAYS_INLINE Channels combine(const u8* sourcePixel, const u8* backdropPixel)
{
    const float sourceAlpha = sourcePixel[3] * kByteScale, backdropAlpha = backdropPixel[3] * kByteScale;
    const Channels sourceColor = straight(sourcePixel), backdropColor = straight(backdropPixel);
    const Channels source = sourceColor * sourceAlpha, backdrop = backdropColor * backdropAlpha;
    if constexpr (Operation == CanvasOperation::Copy)
        return source;
    if constexpr (Operation == CanvasOperation::SourceIn)
        return source * backdropAlpha;
    if constexpr (Operation == CanvasOperation::SourceOut)
        return source * (1 - backdropAlpha);
    if constexpr (Operation == CanvasOperation::DestinationIn)
        return backdrop * sourceAlpha;
    if constexpr (Operation == CanvasOperation::DestinationAtop)
        return source * (1 - backdropAlpha) + backdrop * sourceAlpha;
    if constexpr (Operation == CanvasOperation::SourceAtop)
        return source * backdropAlpha + backdrop * (1 - sourceAlpha);
    if constexpr (Operation == CanvasOperation::DestinationOut || Operation == CanvasOperation::Empty)
        return backdrop * (1 - sourceAlpha);
    if constexpr (Operation == CanvasOperation::Xor)
        return source * (1 - backdropAlpha) + backdrop * (1 - sourceAlpha);
    if constexpr (Operation == CanvasOperation::Lighter)
        return source + backdrop;
    if constexpr (Operation == CanvasOperation::Multiply)
        return source * (1 - backdropAlpha) + backdrop * (1 - sourceAlpha) + source * backdrop;
    if constexpr (Operation == CanvasOperation::Screen)
        return source + backdrop - source * backdrop;
    if constexpr (Operation == CanvasOperation::Exclusion) {
        Channels result = source + backdrop - source * backdrop * 2;
        result[3] = sourceAlpha + backdropAlpha - sourceAlpha * backdropAlpha;
        return result;
    }
    if constexpr (Operation > CanvasOperation::Exclusion) {
        const Color mixed = blendColor<Operation>({ sourceColor[0], sourceColor[1], sourceColor[2] }, { backdropColor[0], backdropColor[1], backdropColor[2] });
        return source * (1 - backdropAlpha) + backdrop * (1 - sourceAlpha) + Channels { mixed.red, mixed.green, mixed.blue, 1 } * (sourceAlpha * backdropAlpha);
    }
}

template <CanvasOperation Operation> void blendRow(u8* target, const u8* source, i32 count, u8 coverage, bool opaque)
{
    constexpr bool isBounded = Operation > CanvasOperation::LastUnbounded;
    const float share = coverage * kByteScale;
    for (i32 index = 0; index < count; ++index, target += 4, source += 4) {
        if (isBounded && !source[3])
            continue;
        Channels result = combine<Operation>(source, target);
        if constexpr (Operation == CanvasOperation::Lighter)
            result[3] = min(result[3], 1.0f);
        if (coverage != 255)
            result = result * share + straight(target) * (target[3] * kByteScale * (1 - share));
        store(target, result, opaque);
    }
}

void eraseRow(u8* target, i32 count, u8 coverage, bool opaque)
{
    const float share = coverage * kByteScale;
    for (i32 index = 0; index < count; ++index, target += 4)
        store(target, coverage == 255 ? all(0) : straight(target) * (target[3] * kByteScale * (1 - share)), opaque);
}

using RowBlender = void (*)(u8* target, const u8* source, i32 count, u8 coverage, bool opaque);

constexpr u8 kFirst = static_cast<u8>(CanvasOperation::FirstBlended);
constexpr u8 kBlenders = static_cast<u8>(CanvasOperation::Count) - kFirst;

template <u8 Index> constexpr void fillBlenders(RowBlender* blenders)
{
    blenders[Index] = &blendRow<static_cast<CanvasOperation>(kFirst + Index)>;
    if constexpr (Index + 1 < kBlenders)
        fillBlenders<Index + 1>(blenders);
}

struct BlenderTable {
    RowBlender rows[kBlenders] {};

    constexpr BlenderTable() { fillBlenders<0>(rows); }
};

constexpr BlenderTable kBlenderTable;

struct Blending {
    const CanvasSurface& target;
    const CanvasSurface layer;
    const CanvasClip area;
    RowBlender blend;
    bool isBounded;
};

void blendSpan(void* context, i32 y, i32 first, i32 last, u8 coverage)
{
    const auto& blending = *static_cast<const Blending*>(context);
    const CanvasSurface& surface = blending.target;
    const CanvasClip& area = blending.area;
    const bool covers = blending.layer.pixels && y >= area.top && y < area.bottom;
    const i32 start = covers ? min(max(first, area.left), last) : last, end = covers ? max(min(last, area.right), start) : last;
    u8* const row = surface.pixels + static_cast<usize>(y) * surface.width * 4;
    if (start < end)
        blending.blend(row + start * 4, blending.layer.pixels + (static_cast<usize>(y - area.top) * blending.layer.width + static_cast<usize>(start - area.left)) * 4,
            end - start, coverage, surface.opaque);
    if (blending.isBounded)
        return;
    eraseRow(row + first * 4, start - first, coverage, surface.opaque);
    eraseRow(row + end * 4, last - end, coverage, surface.opaque);
}

}

CanvasBlendLayer::CanvasBlendLayer(const CanvasSurface& target, const CanvasPaint& paint, const CanvasArea& caster)
{
    CanvasClip clip;
    if (!readClipBounds(target.width, target.height, paint.clips, clip))
        return;
    const auto boundary = [](double value, i32 lowest, i32 highest) { return static_cast<i32>(fmax(lowest, fmin(highest, value))); };
    m_area = { boundary(floor(caster.left), clip.left, clip.right), boundary(floor(caster.top), clip.top, clip.bottom),
        boundary(ceil(caster.right), clip.left, clip.right), boundary(ceil(caster.bottom), clip.top, clip.bottom) };
    if (m_area.isEmpty())
        return;
    m_scaling = { 1, -static_cast<double>(m_area.left), -static_cast<double>(m_area.top) };
    allocate(static_cast<u32>(m_area.right - m_area.left), static_cast<u32>(m_area.bottom - m_area.top));
}

void CanvasBlendLayer::tint(const u8* coverage, const CanvasPaint& paint)
{
    const u32 color = __builtin_bswap32(paint.color) & 0x00ffffffu;
    const float scale = (paint.color & 0xff) * kByteScale * paint.opacity;
    u32* const pixels = reinterpret_cast<u32*>(m_pixels);
    const usize count = static_cast<usize>(m_width) * m_height;
    for (usize index = 0; index < count; ++index)
        pixels[index] = color | static_cast<u32>(coverage[index] * scale + 0.5f) << 24;
}

void CanvasBlendLayer::blend(const CanvasSurface& target, const CanvasPaint& paint) const
{
    const bool isBounded = paint.operation > CanvasOperation::LastUnbounded;
    if (isBounded && isEmpty())
        return;
    Blending blending { target, surface(), m_area, kBlenderTable.rows[static_cast<u8>(paint.operation) - kFirst], isBounded };
    const CanvasClip whole { 0, 0, static_cast<i32>(target.width), static_cast<i32>(target.height) };
    scanCanvasClip(target, paint.clips, isBounded ? m_area : whole, &blending, &blendSpan);
}

}
