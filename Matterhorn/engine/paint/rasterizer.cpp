#include "paint/rasterizer.h"

#include "base/memory.h"
#include "paint/box_blur.h"

#include <ft2build.h>
#include FT_FREETYPE_H
#include FT_OUTLINE_H
#include <math.h>
#include <string.h>

#if defined(__aarch64__) || defined(__ARM_NEON)
#include <arm_neon.h>
#endif

namespace mh::paint {

namespace {

constexpr float kKappa = 0.5522847498f;
constexpr i32 kSampleBits = 7;
constexpr i32 kSampleOne = 1 << kSampleBits;
constexpr i32 kSampleRun = 256;
constexpr float kMaximumSampleExtent = 32000;
constexpr float kFullSizeBlur = 8;
constexpr i32 kMaximumShrink = 5;
constexpr float kMaximumFilterReach = 512;
constexpr u32 kFactorBits = 10;

MH_ALWAYS_INLINE u32 scaleColor(u32 color, u32 alpha)
{
    u32 rb = (color & 0x00ff00ffu) * alpha;
    u32 ag = ((color >> 8) & 0x00ff00ffu) * alpha;
    rb = ((rb + ((rb >> 8) & 0x00ff00ffu) + 0x00800080u) >> 8) & 0x00ff00ffu;
    ag = (ag + ((ag >> 8) & 0x00ff00ffu) + 0x00800080u) & 0xff00ff00u;
    return rb | ag;
}

MH_ALWAYS_INLINE u32 blendOver(u32 destination, u32 source)
{
    u32 inverse = 255 - (source >> 24);
    return source + scaleColor(destination, inverse);
}

MH_ALWAYS_INLINE void fillSpanFast(u32* dst, i32 count, u32 value)
{
    i32 i = 0;
#if defined(__aarch64__) || defined(__ARM_NEON)
    uint32x4_t v = vdupq_n_u32(value);
    for (; i + 16 <= count; i += 16) {
        vst1q_u32(dst + i, v);
        vst1q_u32(dst + i + 4, v);
        vst1q_u32(dst + i + 8, v);
        vst1q_u32(dst + i + 12, v);
    }
    for (; i + 4 <= count; i += 4)
        vst1q_u32(dst + i, v);
#endif
    for (; i < count; ++i)
        dst[i] = value;
}

MH_ALWAYS_INLINE void blendOverSpanFast(u32* dst, i32 count, u32 source)
{
    i32 i = 0;
#if defined(__aarch64__) || defined(__ARM_NEON)
    u8 inv = static_cast<u8>(255u - (source >> 24));
    uint8x8_t vInv = vdup_n_u8(inv);
    uint16x8_t vHalf = vdupq_n_u16(128);
    uint8x16_t vSrc = vreinterpretq_u8_u32(vdupq_n_u32(source));
    for (; i + 4 <= count; i += 4) {
        uint8x16_t d = vld1q_u8(reinterpret_cast<const u8*>(dst + i));
        uint16x8_t lo = vaddq_u16(vmull_u8(vget_low_u8(d), vInv), vHalf);
        uint16x8_t hi = vaddq_u16(vmull_u8(vget_high_u8(d), vInv), vHalf);
        lo = vaddq_u16(lo, vshrq_n_u16(lo, 8));
        hi = vaddq_u16(hi, vshrq_n_u16(hi, 8));
        uint8x16_t scaled = vcombine_u8(vshrn_n_u16(lo, 8), vshrn_n_u16(hi, 8));
        vst1q_u8(reinterpret_cast<u8*>(dst + i), vqaddq_u8(vSrc, scaled));
    }
#endif
    for (; i < count; ++i)
        dst[i] = blendOver(dst[i], source);
}

void blendPixels(u32* destination, const u32* source, i32 count, u32 alpha)
{
    i32 index = 0;
#if defined(__aarch64__) || defined(__ARM_NEON)
    const uint8x8_t opacity = vdup_n_u8(static_cast<u8>(alpha));
    const uint16x8_t half = vdupq_n_u16(128);
    const auto multiply = [half](uint8x8_t value, uint8x8_t factor) {
        const uint16x8_t product = vaddq_u16(vmull_u8(value, factor), half);
        return vshrn_n_u16(vsraq_n_u16(product, product, 8), 8);
    };
    for (; index + 8 <= count; index += 8) {
        uint8x8x4_t pixels = vld4_u8(reinterpret_cast<const u8*>(source + index));
        const u64 coverage = vget_lane_u64(vreinterpret_u64_u8(pixels.val[3]), 0);
        if (!coverage)
            continue;
        if (alpha != 255) {
            for (auto& channel : pixels.val)
                channel = multiply(channel, opacity);
        } else if (coverage == ~static_cast<u64>(0)) {
            vst4_u8(reinterpret_cast<u8*>(destination + index), pixels);
            continue;
        }
        const uint8x8_t inverse = vmvn_u8(pixels.val[3]);
        uint8x8x4_t backdrop = vld4_u8(reinterpret_cast<const u8*>(destination + index));
        for (int channel = 0; channel < 4; ++channel)
            backdrop.val[channel] = vqadd_u8(pixels.val[channel], multiply(backdrop.val[channel], inverse));
        vst4_u8(reinterpret_cast<u8*>(destination + index), backdrop);
    }
#endif
    for (; index < count; ++index) {
        const u32 pixel = alpha == 255 ? source[index] : scaleColor(source[index], alpha);
        if (pixel)
            destination[index] = blendOver(destination[index], pixel);
    }
}

MH_ALWAYS_INLINE u8 multiplyCoverage(u32 a, u32 b)
{
    u32 value = a * b + 128;
    return static_cast<u8>((value + (value >> 8)) >> 8);
}

MH_ALWAYS_INLINE i32 endOfRun(const u8* mask, i32 start, i32 count)
{
    const u8 value = mask[start];
    const u32 pattern = value * 0x01010101u;
    i32 stop = start + 1;
    for (u32 word; stop + 4 <= count; stop += 4) {
        memcpy(&word, mask + stop, sizeof(word));
        if (word != pattern)
            break;
    }
    while (stop < count && mask[stop] == value)
        ++stop;
    return stop;
}

void blendMaskedPixels(u32* destination, const u32* source, const u8* mask, i32 count, u32 opacity = 255)
{
    if (!mask) {
        blendPixels(destination, source, count, opacity);
        return;
    }
    for (i32 column = 0; column < count;) {
        const u8 value = mask[column];
        const i32 stop = endOfRun(mask, column, count);
        if (value)
            blendPixels(destination + column, source + column, stop - column, opacity == 255 ? value : multiplyCoverage(value, opacity));
        column = stop;
    }
}

MH_ALWAYS_INLINE u32 interpolate(u32 a, u32 b, u32 weight)
{
    u32 inverse = 256 - weight;
    u32 rb = (((a & 0x00ff00ffu) * inverse + (b & 0x00ff00ffu) * weight) >> 8) & 0x00ff00ffu;
    u32 ag = (((a >> 8) & 0x00ff00ffu) * inverse + ((b >> 8) & 0x00ff00ffu) * weight) & 0xff00ff00u;
    return rb | ag;
}

MH_ALWAYS_INLINE void sampleQuad(const u32* upper, const u32* lower, u32 weightX, u32 weightY, u32* output)
{
#if defined(__aarch64__) || defined(__ARM_NEON)
    const uint8x8_t top = vld1_u8(reinterpret_cast<const u8*>(upper));
    const uint8x8_t bottom = vld1_u8(reinterpret_cast<const u8*>(lower));
    uint16x8_t columns = vmull_u8(top, vdup_n_u8(static_cast<u8>(kSampleOne - weightY)));
    columns = vmlal_u8(columns, bottom, vdup_n_u8(static_cast<u8>(weightY)));
    uint32x4_t sum = vmull_n_u16(vget_low_u16(columns), static_cast<u16>(kSampleOne - weightX));
    sum = vmlal_n_u16(sum, vget_high_u16(columns), static_cast<u16>(weightX));
    const uint16x4_t channels = vrshrn_n_u32(sum, 2 * kSampleBits);
    vst1_lane_u32(output, vreinterpret_u32_u8(vmovn_u16(vcombine_u16(channels, channels))), 0);
#else
    const u32 x = weightX << (8 - kSampleBits), y = weightY << (8 - kSampleBits);
    *output = interpolate(interpolate(upper[0], upper[1], x), interpolate(lower[0], lower[1], x), y);
#endif
}

void sampleImage(const image::Bitmap& bitmap, i32 x, i32 y, i32 stepX, i32 stepY, u32* output, i32 count)
{
    const i32 lastX = static_cast<i32>(bitmap.width) - 1;
    const i32 lastY = static_cast<i32>(bitmap.height) - 1;
    const i32 limitX = lastX << 16, limitY = lastY << 16;
    constexpr i32 shift = 16 - kSampleBits;
    constexpr i32 mask = kSampleOne - 1;
    for (i32 index = 0; index < count; ++index, x += stepX, y += stepY) {
        const i32 sampleX = clamp(x, 0, limitX), sampleY = clamp(y, 0, limitY);
        i32 left = sampleX >> 16;
        u32 weightX = static_cast<u32>((sampleX >> shift) & mask);
        const i32 top = sampleY >> 16;
        const u32 weightY = static_cast<u32>((sampleY >> shift) & mask);
        const u32* upper = bitmap.pixels + static_cast<usize>(top) * bitmap.width;
        const u32* lower = top < lastY ? upper + bitmap.width : upper;
        if (left == lastX) {
            if (!lastX) {
                output[index] = interpolate(*upper, *lower, weightY << (8 - kSampleBits));
                continue;
            }
            --left;
            weightX = kSampleOne;
        }
        sampleQuad(upper + left, lower + left, weightX, weightY, output + index);
    }
}

#if defined(__aarch64__) || defined(__ARM_NEON)
constexpr i32 kMaximumColumnSpan = 2 * kSampleRun + 4;

struct SampleColumns {
    i32 first;
    i32 span;
    u16 offsets[kSampleRun];
    u16 weights[kSampleRun];
};

bool prepareColumns(const image::Bitmap& bitmap, i32 x, i32 stepX, i32 count, SampleColumns& columns)
{
    const i32 last = static_cast<i32>(bitmap.width) - 1;
    if (!last || stepX < 0)
        return false;
    for (i32 index = 0; index < count; ++index, x += stepX) {
        const i32 sample = clamp(x, 0, last << 16);
        i32 left = sample >> 16;
        u32 weight = static_cast<u32>((sample >> (16 - kSampleBits)) & (kSampleOne - 1));
        if (left == last) {
            --left;
            weight = kSampleOne;
        }
        if (!index)
            columns.first = left;
        columns.span = left + 2 - columns.first;
        if (columns.span > kMaximumColumnSpan)
            return false;
        columns.offsets[index] = static_cast<u16>(left - columns.first);
        columns.weights[index] = static_cast<u16>(weight);
    }
    return true;
}

MH_ALWAYS_INLINE uint16x4_t sampleColumn(const u16* row, u32 offset, u16 weight)
{
    const uint16x8_t pair = vld1q_u16(row + offset * 4);
    uint32x4_t sum = vmull_u16(vget_low_u16(pair), vdup_n_u16(static_cast<u16>(kSampleOne - weight)));
    sum = vmlal_u16(sum, vget_high_u16(pair), vdup_n_u16(weight));
    return vrshrn_n_u32(sum, 2 * kSampleBits);
}

void sampleRow(const image::Bitmap& bitmap, i32 y, const SampleColumns& columns, u32* output, i32 count)
{
    const i32 top = y >> 16;
    const u32 weight = static_cast<u32>((y >> (16 - kSampleBits)) & (kSampleOne - 1));
    const u32* upper = bitmap.pixels + static_cast<usize>(top) * bitmap.width + columns.first;
    const u32* lower = top + 1 < static_cast<i32>(bitmap.height) ? upper + bitmap.width : upper;
    const uint8x8_t lowerWeight = vdup_n_u8(static_cast<u8>(weight));
    const uint8x8_t upperWeight = vdup_n_u8(static_cast<u8>(kSampleOne - weight));
    u16 row[kMaximumColumnSpan * 4];
    const auto blend = [&](i32 pixel) {
        const uint16x8_t mixed = vmull_u8(vld1_u8(reinterpret_cast<const u8*>(upper + pixel)), upperWeight);
        vst1q_u16(row + pixel * 4, vmlal_u8(mixed, vld1_u8(reinterpret_cast<const u8*>(lower + pixel)), lowerWeight));
    };
    for (i32 pixel = 0; pixel + 2 <= columns.span; pixel += 2)
        blend(pixel);
    if (columns.span & 1)
        blend(columns.span - 2);
    i32 index = 0;
    for (; index + 2 <= count; index += 2) {
        const uint16x4_t first = sampleColumn(row, columns.offsets[index], columns.weights[index]);
        const uint16x4_t second = sampleColumn(row, columns.offsets[index + 1], columns.weights[index + 1]);
        vst1_u8(reinterpret_cast<u8*>(output + index), vmovn_u16(vcombine_u16(first, second)));
    }
    if (index < count) {
        const uint16x4_t last = sampleColumn(row, columns.offsets[index], columns.weights[index]);
        vst1_lane_u32(output + index, vreinterpret_u32_u8(vmovn_u16(vcombine_u16(last, last))), 0);
    }
}
#endif

void narrowRange(float start, float step, float low, float high, i32& first, i32& last)
{
    if (first >= last)
        return;
    if (fabsf(step) < 1e-6f) {
        if (start < low || start > high)
            last = first;
        return;
    }
    const float a = (low - start) / step, b = (high - start) / step;
    const float from = fminf(a, b), to = fmaxf(a, b);
    if (from > last || to < first) {
        last = first;
        return;
    }
    if (from > first)
        first = static_cast<i32>(floorf(from));
    if (to + 2 < last)
        last = static_cast<i32>(floorf(to)) + 2;
}

u32 layerAlpha(float opacity)
{
    return static_cast<u32>(lroundf(opacity * 255));
}

const u8* skipGroup(const u8* cursor, const u8* end, Op begin, Op finish)
{
    u32 depth = 0;
    while (cursor < end) {
        CommandHeader header;
        memcpy(&header, cursor, sizeof(header));
        cursor += header.size;
        if (header.op == begin)
            ++depth;
        else if (header.op == finish && !--depth)
            break;
    }
    return cursor;
}

FT_Pos rasterCoordinate(float value)
{
    return static_cast<FT_Pos>(lroundf(fmaxf(-1048576, fminf(1048576, value)) * 64));
}

class ProjectedOutline {
public:
    ProjectedOutline(const PlaneTransform& transform, float x = 0, float y = 0)
        : m_transform(transform), m_x(x), m_y(y)
    {
    }

    FT_Outline convert(const FT_Outline& outline)
    {
        if (m_transform.affine()) {
            for (short index = 0; index < outline.n_points; ++index)
                append(source(outline.points + index), reinterpret_cast<const u8*>(outline.tags)[index]);
            for (short index = 0; index < outline.n_contours; ++index)
                m_contours.push(outline.contours[index]);
        } else {
            FT_Outline_Funcs functions { &move, &line, &quadratic, &cubic, 0, 0 };
            FT_Outline copy = outline;
            FT_Outline_Decompose(&copy, &functions, this);
            emitContour();
        }
        FT_Outline result {};
        result.n_points = static_cast<short>(m_points.size());
        result.n_contours = static_cast<short>(m_contours.size());
        result.points = m_points.data();
        result.tags = reinterpret_cast<decltype(result.tags)>(m_tags.data());
        result.contours = reinterpret_cast<decltype(result.contours)>(m_contours.data());
        result.flags = outline.flags;
        return result;
    }

private:
    PlanePoint source(const FT_Vector* point) const
    {
        return { m_x + point->x / 64.0f, m_y - point->y / 64.0f };
    }

    void append(PlanePoint input, unsigned tag)
    {
        const auto point = m_transform.map(input.x, input.y);
        m_points.push({ rasterCoordinate(point.x), rasterCoordinate(-point.y) });
        m_tags.push(static_cast<u8>(tag));
    }

    void emitContour()
    {
        constexpr float nearPlane = 1e-5f;
        const usize first = m_points.size();
        for (usize index = 0; index < m_source.size(); ++index) {
            const auto from = m_source[index], to = m_source[index + 1 == m_source.size() ? 0 : index + 1];
            const float w = m_transform.denominator(from.x, from.y);
            const float next = m_transform.denominator(to.x, to.y);
            if (w >= nearPlane)
                append(from, FT_CURVE_TAG_ON);
            if ((w >= nearPlane) != (next >= nearPlane)) {
                const float t = (nearPlane - w) / (next - w);
                append({ from.x + (to.x - from.x) * t, from.y + (to.y - from.y) * t }, FT_CURVE_TAG_ON);
            }
            if (m_points.size() >= 32767)
                break;
        }
        if (m_points.size() - first >= 3)
            m_contours.push(static_cast<i16>(m_points.size() - 1));
        else {
            m_points.resize(first);
            m_tags.resize(first);
        }
        m_source.clear();
    }

    static PlanePoint midpoint(PlanePoint a, PlanePoint b)
    {
        return { (a.x + b.x) * 0.5f, (a.y + b.y) * 0.5f };
    }

    void flatten(PlanePoint a, PlanePoint b, PlanePoint c, PlanePoint d, unsigned depth)
    {
        const auto ab = midpoint(a, b), bc = midpoint(b, c), cd = midpoint(c, d);
        const auto left = midpoint(ab, bc), right = midpoint(bc, cd), middle = midpoint(left, right);
        const auto begin = m_transform.map(a.x, a.y), end = m_transform.map(d.x, d.y);
        const auto center = m_transform.map(middle.x, middle.y);
        const auto projected = midpoint(begin, end);
        const float error = fmaxf(fabsf(center.x - projected.x), fabsf(center.y - projected.y));
        const float sourceError = fmaxf(fabsf(middle.x - (a.x + d.x) / 2), fabsf(middle.y - (a.y + d.y) / 2));
        if (depth >= 9 || (error <= 0.15f && sourceError <= 0.15f)) {
            m_source.push(d);
            return;
        }
        flatten(a, ab, left, middle, depth + 1);
        flatten(middle, right, cd, d, depth + 1);
    }

    static int move(const FT_Vector* point, void* user)
    {
        auto& self = *static_cast<ProjectedOutline*>(user);
        self.emitContour();
        self.m_source.push(self.source(point));
        return 0;
    }
    static int line(const FT_Vector* point, void* user)
    {
        auto& self = *static_cast<ProjectedOutline*>(user);
        self.m_source.push(self.source(point));
        return 0;
    }
    static int quadratic(const FT_Vector* control, const FT_Vector* point, void* user)
    {
        auto& self = *static_cast<ProjectedOutline*>(user);
        const auto a = self.m_source.last(), b = self.source(control), d = self.source(point);
        self.flatten(a, { (a.x + 2 * b.x) / 3, (a.y + 2 * b.y) / 3 },
            { (d.x + 2 * b.x) / 3, (d.y + 2 * b.y) / 3 }, d, 0);
        return 0;
    }
    static int cubic(const FT_Vector* first, const FT_Vector* second, const FT_Vector* point, void* user)
    {
        auto& self = *static_cast<ProjectedOutline*>(user);
        self.flatten(self.m_source.last(), self.source(first), self.source(second), self.source(point), 0);
        return 0;
    }

    PlaneTransform m_transform;
    float m_x;
    float m_y;
    Vector<PlanePoint, Pool::Raster> m_source;
    Vector<FT_Vector, Pool::Raster> m_points;
    Vector<u8, Pool::Raster> m_tags;
    Vector<i16, Pool::Raster> m_contours;
};

class PathBuilder {
public:
    explicit PathBuilder(PlaneTransform transform = {}) : m_transform(transform), m_projected(transform) {}
    void moveTo(float x, float y)
    {
        if (!m_points.isEmpty())
            m_contours.push(static_cast<i16>(m_points.size() - 1));
        point(x, y, FT_CURVE_TAG_ON);
    }

    void lineTo(float x, float y) { point(x, y, FT_CURVE_TAG_ON); }

    void cubicTo(float x1, float y1, float x2, float y2, float x, float y)
    {
        point(x1, y1, FT_CURVE_TAG_CUBIC);
        point(x2, y2, FT_CURVE_TAG_CUBIC);
        point(x, y, FT_CURVE_TAG_ON);
    }

    void finish()
    {
        if (!m_points.isEmpty() && (m_contours.isEmpty() || m_contours.last() != static_cast<i16>(m_points.size() - 1)))
            m_contours.push(static_cast<i16>(m_points.size() - 1));
    }

    void roundedRect(const Rect& rect, const Radii& input)
    {
        Radii radii = input.constrained(rect.width, rect.height);
        float* corners = &radii.topLeftX;
        for (u32 corner = 0; corner < 8; corner += 2) {
            if (!(corners[corner] > 0 && corners[corner + 1] > 0))
                corners[corner] = corners[corner + 1] = 0;
        }
        float left = rect.x;
        float top = rect.y;
        float right = rect.right();
        float bottom = rect.bottom();
        moveTo(left + radii.topLeftX, top);
        lineTo(right - radii.topRightX, top);
        if (radii.topRightX > 0 && radii.topRightY > 0)
            cubicTo(right - radii.topRightX * (1 - kKappa), top, right, top + radii.topRightY * (1 - kKappa), right, top + radii.topRightY);
        lineTo(right, bottom - radii.bottomRightY);
        if (radii.bottomRightX > 0 && radii.bottomRightY > 0)
            cubicTo(right, bottom - radii.bottomRightY * (1 - kKappa), right - radii.bottomRightX * (1 - kKappa), bottom, right - radii.bottomRightX, bottom);
        lineTo(left + radii.bottomLeftX, bottom);
        if (radii.bottomLeftX > 0 && radii.bottomLeftY > 0)
            cubicTo(left + radii.bottomLeftX * (1 - kKappa), bottom, left, bottom - radii.bottomLeftY * (1 - kKappa), left, bottom - radii.bottomLeftY);
        lineTo(left, top + radii.topLeftY);
        if (radii.topLeftX > 0 && radii.topLeftY > 0)
            cubicTo(left, top + radii.topLeftY * (1 - kKappa), left + radii.topLeftX * (1 - kKappa), top, left + radii.topLeftX, top);
    }

    void roundedHole(const Rect& rect, const Radii& radii)
    {
        const usize first = m_points.size();
        roundedRect(rect, radii);
        for (usize from = first, to = m_points.size() - 1; from < to; ++from, --to) {
            swap(m_points[from], m_points[to]);
            swap(m_tags[from], m_tags[to]);
        }
    }

    FT_Outline outline(bool evenOdd)
    {
        finish();
        FT_Outline result {};
        result.n_points = static_cast<short>(m_points.size());
        result.n_contours = static_cast<short>(m_contours.size());
        result.points = m_points.data();
        result.tags = reinterpret_cast<decltype(result.tags)>(m_tags.data());
        result.contours = reinterpret_cast<decltype(result.contours)>(m_contours.data());
        result.flags = evenOdd ? FT_OUTLINE_EVEN_ODD_FILL : FT_OUTLINE_NONE;
        return m_transform.affine() ? result : m_projected.convert(result);
    }

private:
    void point(float x, float y, u8 tag)
    {
        const auto point = m_transform.affine() ? m_transform.map(x, y) : PlanePoint { x, y };
        m_points.push({ rasterCoordinate(point.x), rasterCoordinate(-point.y) });
        m_tags.push(tag);
    }

    PlaneTransform m_transform;
    ProjectedOutline m_projected;
    Vector<FT_Vector, Pool::Raster> m_points;
    Vector<u8, Pool::Raster> m_tags;
    Vector<i16, Pool::Raster> m_contours;
};

struct SpanTarget {
    Rasterizer* rasterizer;
    u32 color;
};

void blendSpans(int y, int count, const FT_Span* spans, void* user)
{
    SpanTarget& target = *static_cast<SpanTarget*>(user);
    i32 row = -y - 1;
    for (int index = 0; index < count; ++index)
        target.rasterizer->blendSpan(spans[index].x, row, spans[index].len, spans[index].coverage, target.color);
}

struct MaskTarget {
    u8* mask;
    i32 x0;
    i32 y0;
    i32 width;
    i32 height;
};

void writeMaskSpans(int y, int count, const FT_Span* spans, void* user)
{
    MaskTarget& target = *static_cast<MaskTarget*>(user);
    i32 row = -y - 1 - target.y0;
    if (row < 0 || row >= target.height)
        return;
    u8* line = target.mask + row * target.width;
    for (int index = 0; index < count; ++index) {
        i32 start = spans[index].x - target.x0;
        i32 end = start + spans[index].len;
        if (start < 0)
            start = 0;
        if (end > target.width)
            end = target.width;
        for (i32 x = start; x < end; ++x)
            line[x] = spans[index].coverage;
    }
}

bool renderOutline(FT_Library library, FT_Outline& outline, const Rasterizer::Clip& clip, FT_SpanFunc callback, void* user)
{
    if (!library || clip.x1 <= clip.x0 || clip.y1 <= clip.y0)
        return false;
    FT_Raster_Params params {};
    params.source = &outline;
    params.flags = FT_RASTER_FLAG_AA | FT_RASTER_FLAG_DIRECT | FT_RASTER_FLAG_CLIP;
    params.gray_spans = callback;
    params.user = user;
    params.clip_box = { clip.x0, -clip.y1, clip.x1, -clip.y0 };
    return FT_Outline_Render(library, &outline, &params) == 0;
}

}

u32 premultiply(u32 rgba)
{
    u32 alpha = rgba & 0xff;
    u32 argb = (alpha << 24) | (rgba >> 8);
    if (alpha == 255)
        return argb;
    return (scaleColor(argb | 0xff000000u, alpha) & 0x00ffffffu) | (alpha << 24);
}

RasterBuffers::~RasterBuffers()
{
    clear();
}

void* RasterBuffers::reuse(usize size)
{
    Buffer* best = nullptr;
    for (Buffer& buffer : m_buffers) {
        if (!buffer.taken && buffer.capacity >= size && (!best || buffer.capacity < best->capacity))
            best = &buffer;
    }
    if (!best)
        return nullptr;
    best->taken = true;
    return best->memory;
}

void* RasterBuffers::tryTake(usize size)
{
    void* block = reuse(size);
    if (block)
        return block;
    block = memory::tryAllocate(Pool::Raster, size);
    if (block)
        m_buffers.push({ block, size, true });
    return block;
}

void* RasterBuffers::take(usize size)
{
    void* block = reuse(size);
    if (block)
        return block;
    block = memory::allocate(Pool::Raster, size);
    m_buffers.push({ block, size, true });
    return block;
}

void RasterBuffers::give(void* block)
{
    usize idle = 0, smallest = 0;
    for (usize index = 0; index < m_buffers.size(); ++index) {
        Buffer& buffer = m_buffers[index];
        if (buffer.memory == block)
            buffer.taken = false;
        if (buffer.taken)
            continue;
        if (!idle++ || buffer.capacity < m_buffers[smallest].capacity)
            smallest = index;
    }
    if (idle <= kMaximumIdle)
        return;
    memory::deallocate(Pool::Raster, m_buffers[smallest].memory, m_buffers[smallest].capacity);
    m_buffers.removeUnordered(smallest);
}

void RasterBuffers::clear()
{
    for (usize index = m_buffers.size(); index > 0; --index) {
        const Buffer& buffer = m_buffers[index - 1];
        if (buffer.taken)
            continue;
        memory::deallocate(Pool::Raster, buffer.memory, buffer.capacity);
        m_buffers.removeUnordered(index - 1);
    }
}

Rasterizer::Rasterizer(Surface& target, text::GlyphCache& glyphs, image::ImageCache& images, RasterBuffers& buffers)
    : m_target { target.pixels, target.stride, 0, 0 }
    , m_glyphs(glyphs)
    , m_images(images)
    , m_buffers(buffers)
{
    m_images.discardEndedImages();
    m_clips.push({ 0, 0, target.width, target.height, nullptr, 0, nullptr });
}

Rasterizer::~Rasterizer()
{
    while (m_clips.size() > 1)
        popClip();
    while (!m_layers.isEmpty())
        endLayer();
}

void Rasterizer::restrict(const PixelRect& region)
{
    pushClipBounds({ static_cast<float>(region.x0), static_cast<float>(region.y0),
        static_cast<float>(region.x1 - region.x0), static_cast<float>(region.y1 - region.y0) });
}

void Rasterizer::clear(u32 rgba)
{
    u32 color = premultiply(rgba);
    const Clip& current = m_clips.last();
    i32 width = current.x1 - current.x0;
    if (width <= 0)
        return;
    for (i32 y = current.y0; y < current.y1; ++y)
        fillSpanFast(pixelAt(current.x0, y), width, color);
}

Rect Rasterizer::map(const Rect& rect) const
{
    const auto bounds = m_transform.bounds(rect.x, rect.y, rect.width, rect.height);
    return { bounds.x, bounds.y, bounds.width, bounds.height };
}

bool Rasterizer::touchesClip(const Rect& rect) const
{
    const Clip& current = m_clips.last();
    if (current.x0 >= current.x1 || current.y0 >= current.y1)
        return false;
    const Rect bounds = map(rect);
    return !(bounds.x >= current.x1 || bounds.y >= current.y1 || bounds.right() <= current.x0 || bounds.bottom() <= current.y0);
}

bool Rasterizer::containsClip(const Rect& rect, const Radii& input) const
{
    if (!m_transform.uniformPositive())
        return false;
    const Clip& current = m_clips.last();
    const Rect bounds = map(rect);
    if (!(bounds.x <= current.x0 && bounds.y <= current.y0 && bounds.right() >= current.x1 && bounds.bottom() >= current.y1))
        return false;
    const auto radii = input.constrained(rect.width, rect.height);
    const float scale = m_transform.a;
    const float left = current.x0 - bounds.x, top = current.y0 - bounds.y;
    const float right = bounds.right() - current.x1, bottom = bounds.bottom() - current.y1;
    const auto outside = [scale](float x, float y, float radiusX, float radiusY) {
        return x >= radiusX * scale || y >= radiusY * scale;
    };
    return outside(left, top, radii.topLeftX, radii.topLeftY) && outside(right, top, radii.topRightX, radii.topRightY)
        && outside(right, bottom, radii.bottomRightX, radii.bottomRightY) && outside(left, bottom, radii.bottomLeftX, radii.bottomLeftY);
}

void Rasterizer::fillClip(u32 source)
{
    const Clip current = m_clips.last();
    for (i32 y = current.y0; y < current.y1; ++y)
        blendSpan(current.x0, y, current.x1 - current.x0, 255, source);
}

void Rasterizer::blendSpan(i32 x, i32 y, i32 length, u8 coverage, u32 color)
{
    if (!coverage || !color)
        return;
    const Clip& current = m_clips.last();
    if (y < current.y0 || y >= current.y1)
        return;
    i32 start = x < current.x0 ? current.x0 : x;
    i32 end = x + length > current.x1 ? current.x1 : x + length;
    if (start >= end)
        return;
    prepareTarget(start, y, end, y + 1);
    u32* row = pixelAt(start, y);
    i32 count = end - start;
    if (current.mask) {
        const u8* mask = current.maskAt(start, y);
        for (i32 column = 0; column < count;) {
            const u8 value = mask[column];
            const i32 stop = endOfRun(mask, column, count);
            const u8 alpha = multiplyCoverage(coverage, value);
            const u32 source = alpha == 255 ? color : scaleColor(color, alpha);
            if ((source >> 24) == 255)
                fillSpanFast(row + column, stop - column, source);
            else if (alpha && source)
                blendOverSpanFast(row + column, stop - column, source);
            column = stop;
        }
        return;
    }
    u32 source = coverage == 255 ? color : scaleColor(color, coverage);
    if (!source)
        return;
    if ((source >> 24) == 255) {
        fillSpanFast(row, count, source);
        return;
    }
    blendOverSpanFast(row, count, source);
}

void Rasterizer::fillPolygon(const PolygonPoint* points, u32 count, u32 color, bool evenOdd)
{
    float left = points[0].x, right = left, top = points[0].y, bottom = top;
    for (u32 index = 1; index < count; ++index) {
        left = fminf(left, points[index].x);
        right = fmaxf(right, points[index].x);
        top = fminf(top, points[index].y);
        bottom = fmaxf(bottom, points[index].y);
    }
    if (!touchesClip({ left, top, right - left, bottom - top }))
        return;
    PathBuilder builder(m_transform);
    builder.moveTo(points[0].x, points[0].y);
    for (u32 index = 1; index < count; ++index)
        builder.lineTo(points[index].x, points[index].y);
    FT_Outline outline = builder.outline(evenOdd);
    SpanTarget target { this, premultiply(color) };
    renderOutline(m_glyphs.library(), outline, m_clips.last(), &blendSpans, &target);
}

void Rasterizer::fillRect(const Rect& rect, u32 color)
{
    if (!touchesClip(rect))
        return;
    if (!m_transform.uniformPositive()) {
        const PolygonPoint corners[] { { rect.x, rect.y }, { rect.right(), rect.y },
            { rect.right(), rect.bottom() }, { rect.x, rect.bottom() } };
        fillPolygon(corners, 4, color);
        return;
    }
    Rect mapped = map(rect);
    float left = mapped.x;
    float top = mapped.y;
    float right = left + mapped.width;
    float bottom = top + mapped.height;
    u32 source = premultiply(color);
    if (left == floorf(left) && top == floorf(top) && right == floorf(right) && bottom == floorf(bottom)) {
        const Clip& current = m_clips.last();
        if (left >= current.x1 || right <= current.x0 || top >= current.y1 || bottom <= current.y0)
            return;
        i32 x0 = static_cast<i32>(fmaxf(left, current.x0));
        i32 y0 = static_cast<i32>(fmaxf(top, current.y0));
        i32 x1 = static_cast<i32>(fminf(right, current.x1));
        i32 y1 = static_cast<i32>(fminf(bottom, current.y1));
        for (i32 y = y0; y < y1; ++y)
            blendSpan(x0, y, x1 - x0, 255, source);
        return;
    }
    PathBuilder builder;
    builder.moveTo(left, top);
    builder.lineTo(right, top);
    builder.lineTo(right, bottom);
    builder.lineTo(left, bottom);
    FT_Outline outline = builder.outline(false);
    SpanTarget target { this, source };
    renderOutline(m_glyphs.library(), outline, m_clips.last(), &blendSpans, &target);
}

void Rasterizer::fillRoundedRect(const Rect& rect, const Radii& radii, u32 color)
{
    if (!touchesClip(rect))
        return;
    if (containsClip(rect, radii)) {
        fillClip(premultiply(color));
        return;
    }
    PathBuilder builder(m_transform);
    builder.roundedRect(rect, radii);
    FT_Outline outline = builder.outline(false);
    SpanTarget target { this, premultiply(color) };
    renderOutline(m_glyphs.library(), outline, m_clips.last(), &blendSpans, &target);
}

void Rasterizer::fillRing(const FillRingCommand& command)
{
    if (!touchesClip(command.outer) || (!command.inner.isEmpty() && containsClip(command.inner, command.innerRadii)))
        return;
    PathBuilder builder(m_transform);
    builder.roundedRect(command.outer, command.outerRadii);
    if (!command.inner.isEmpty())
        builder.roundedHole(command.inner, command.innerRadii);
    FT_Outline outline = builder.outline(false);
    SpanTarget target { this, premultiply(command.color) };
    renderOutline(m_glyphs.library(), outline, m_clips.last(), &blendSpans, &target);
}

void Rasterizer::drawGlyphs(const GlyphsCommand& command, const GlyphPosition* positions, const DisplayList& list)
{
    const text::RasterFont* font = list.font(command.font);
    if (!font)
        return;
    if (!touchesClip(command.bounds))
        return;
    const Clip& current = m_clips.last();
    u32 color = premultiply(command.color);
    if (!m_transform.uniformPositive()) {
        SpanTarget target { this, color };
        const bool colored = m_glyphs.hasColors(*font);
        for (u32 index = 0; index < command.count; ++index) {
            if (colored && drawTransformedColorGlyph(*font, positions[index], color >> 24))
                continue;
            auto* outline = m_glyphs.outline(*font, positions[index].glyph);
            if (!outline)
                continue;
            ProjectedOutline projected(m_transform, positions[index].x, positions[index].y);
            auto mapped = projected.convert(*outline);
            renderOutline(m_glyphs.library(), mapped, current, &blendSpans, &target);
        }
        return;
    }
    float scale = m_transform.a;
    for (u32 index = 0; index < command.count; ++index) {
        float x = positions[index].x * scale + m_transform.e;
        float y = positions[index].y * scale + m_transform.f;
        float originX = floorf(x);
        u32 subpixel = static_cast<u32>((x - originX) * text::kSubpixelSteps) % text::kSubpixelSteps;
        const text::GlyphBitmap* bitmap = m_glyphs.glyph(*font, positions[index].glyph, subpixel, scale);
        if (!bitmap || !bitmap->pixels)
            continue;
        i32 left = static_cast<i32>(originX) + bitmap->left;
        i32 top = static_cast<i32>(lroundf(y)) - bitmap->top;
        i32 x0 = left < current.x0 ? current.x0 : left;
        i32 x1 = left + bitmap->width > current.x1 ? current.x1 : left + bitmap->width;
        i32 y0 = top < current.y0 ? current.y0 : top;
        i32 y1 = top + bitmap->height > current.y1 ? current.y1 : top + bitmap->height;
        prepareTarget(x0, y0, x1, y1);
        if (bitmap->format == text::kGlyphColor) {
            const auto* pixels = reinterpret_cast<const u32*>(bitmap->pixels);
            for (i32 row = y0; row < y1 && x0 < x1; ++row)
                blendMaskedPixels(pixelAt(x0, row), pixels + (row - top) * bitmap->width + (x0 - left), current.maskAt(x0, row), x1 - x0, color >> 24);
            continue;
        }
        for (i32 row = y0; row < y1; ++row) {
            const u8* coverage = bitmap->pixels + (row - top) * bitmap->width + (x0 - left);
            u32* destination = pixelAt(x0, row);
            const u8* mask = current.maskAt(x0, row);
            for (i32 column = 0; column < x1 - x0; ++column) {
                u32 alpha = coverage[column];
                if (mask)
                    alpha = multiplyCoverage(alpha, mask[column]);
                if (!alpha)
                    continue;
                destination[column] = blendOver(destination[column], alpha == 255 ? color : scaleColor(color, alpha));
            }
        }
    }
}

void Rasterizer::drawTransformedImage(const DrawImageCommand& command, image::Image& picture)
{
    const Rect& source = command.destination;
    if (source.isEmpty())
        return;
    const auto& info = picture.info();
    const float width = source.width * hypotf(m_transform.a, m_transform.b);
    const float height = source.height * hypotf(m_transform.c, m_transform.d);
    u32 level = 0;
    while (level < image::kMaximumLevel && image::scaledDimension(info.width, level + 1) >= width
        && image::scaledDimension(info.height, level + 1) >= height)
        ++level;
    const image::Bitmap* bitmap = picture.decoded(level, m_images);
    if (bitmap && bitmap->width && bitmap->height)
        drawTransformedBitmap(*bitmap, source, command.clip, 255, command.joined);
}

bool Rasterizer::drawTransformedColorGlyph(const text::RasterFont& font, const GlyphPosition& position, u32 opacity)
{
    const float scale = fminf(8, fmaxf(hypotf(m_transform.a, m_transform.b), hypotf(m_transform.c, m_transform.d)));
    if (!(scale > 0))
        return false;
    const text::GlyphBitmap* glyph = m_glyphs.glyph(font, position.glyph, 0, scale);
    if (!glyph || glyph->format != text::kGlyphColor || !glyph->pixels)
        return false;
    const image::Bitmap bitmap { const_cast<u32*>(reinterpret_cast<const u32*>(glyph->pixels)), glyph->width, glyph->height };
    const Rect area { position.x + glyph->left / scale, position.y - glyph->top / scale, glyph->width / scale, glyph->height / scale };
    drawTransformedBitmap(bitmap, area, area, opacity);
    return true;
}

void Rasterizer::drawTransformedBitmap(const image::Bitmap& bitmap, const Rect& source, const Rect& bounds, u32 opacity, bool joined)
{
    PlaneTransform inverse;
    if (source.isEmpty() || !m_transform.inverse(inverse))
        return;
    const bool clipped = bounds.x > source.x || bounds.y > source.y || bounds.right() < source.right() || bounds.bottom() < source.bottom();
    if (clipped && !joined)
        pushClip(bounds);
    pushClip(source);
    const Clip& current = m_clips.last();
    const float scaleX = bitmap.width / source.width, scaleY = bitmap.height / source.height;
    const float stepX = inverse.a * scaleX, stepY = inverse.b * scaleY;
    const float marginX = fabsf(stepX) + fabsf(inverse.c * scaleX) + 1;
    const float marginY = fabsf(stepY) + fabsf(inverse.d * scaleY) + 1;
    const bool linear = inverse.affine() && bitmap.width + 2 * marginX < kMaximumSampleExtent
        && bitmap.height + 2 * marginY < kMaximumSampleExtent;
    prepareTarget(current.x0, current.y0, current.x1, current.y1);
    const float left = bounds.x > source.x ? bounds.x : -INFINITY, right = bounds.right() < source.right() ? bounds.right() : INFINITY;
    const float top = bounds.y > source.y ? bounds.y : -INFINITY, bottom = bounds.bottom() < source.bottom() ? bounds.bottom() : INFINITY;
    u32 samples[kSampleRun];
    for (i32 y = current.y0; y < current.y1; ++y) {
        i32 first = 0, last = current.x1 - current.x0;
        const auto origin = inverse.map(current.x0 + 0.5f, y + 0.5f);
        const float rowX = (origin.x - source.x) * scaleX - 0.5f, rowY = (origin.y - source.y) * scaleY - 0.5f;
        if (linear) {
            narrowRange(rowX, stepX, -marginX, bitmap.width + marginX, first, last);
            narrowRange(rowY, stepY, -marginY, bitmap.height + marginY, first, last);
        }
        for (i32 start = first; start < last; start += kSampleRun) {
            const i32 count = min(kSampleRun, last - start);
            if (linear) {
                sampleImage(bitmap, static_cast<i32>((rowX + start * stepX) * 65536), static_cast<i32>((rowY + start * stepY) * 65536),
                    static_cast<i32>(stepX * 65536), static_cast<i32>(stepY * 65536), samples, count);
            } else {
                for (i32 index = 0; index < count; ++index) {
                    const auto point = inverse.map(current.x0 + start + index + 0.5f, y + 0.5f);
                    const float sampleX = fminf(bitmap.width - 1, fmaxf(0, (point.x - source.x) * scaleX - 0.5f));
                    const float sampleY = fminf(bitmap.height - 1, fmaxf(0, (point.y - source.y) * scaleY - 0.5f));
                    const u32 left = static_cast<u32>(sampleX), top = static_cast<u32>(sampleY);
                    const u32 right = left + (left + 1 < bitmap.width), bottom = top + (top + 1 < bitmap.height);
                    const u32 weightX = static_cast<u32>((sampleX - left) * 256), weightY = static_cast<u32>((sampleY - top) * 256);
                    const u32* upper = bitmap.pixels + static_cast<usize>(top) * bitmap.width;
                    const u32* lower = bitmap.pixels + static_cast<usize>(bottom) * bitmap.width;
                    samples[index] = interpolate(interpolate(upper[left], upper[right], weightX), interpolate(lower[left], lower[right], weightX), weightY);
                }
            }
            const i32 x = current.x0 + start;
            if (joined && clipped) {
                for (i32 index = 0; index < count; ++index) {
                    const auto point = inverse.map(x + index + 0.5f, y + 0.5f);
                    if (point.x < left || point.x >= right || point.y < top || point.y >= bottom)
                        samples[index] = 0;
                }
            }
            blendMaskedPixels(pixelAt(x, y), samples, current.maskAt(x, y), count, opacity);
        }
    }
    popClip();
    if (clipped && !joined)
        popClip();
}

void Rasterizer::drawImage(const DrawImageCommand& command, const DisplayList& list)
{
    image::Image* picture = list.image(command.image);
    if (!picture || !picture->isDecodable() || !touchesClip(command.destination) || !touchesClip(command.clip))
        return;
    if (!m_transform.uniformPositive()) {
        drawTransformedImage(command, *picture);
        return;
    }
    Rect destination = map(command.destination);
    Rect bounds = map(command.clip);
    const Clip& current = m_clips.last();
    float left = destination.x > bounds.x ? destination.x : bounds.x;
    float top = destination.y > bounds.y ? destination.y : bounds.y;
    float right = destination.right() < bounds.right() ? destination.right() : bounds.right();
    float bottom = destination.bottom() < bounds.bottom() ? destination.bottom() : bounds.bottom();
    i32 x0 = static_cast<i32>(ceilf(left - 0.5f));
    i32 y0 = static_cast<i32>(ceilf(top - 0.5f));
    i32 x1 = static_cast<i32>(ceilf(right - 0.5f));
    i32 y1 = static_cast<i32>(ceilf(bottom - 0.5f));
    if (x0 < current.x0)
        x0 = current.x0;
    if (y0 < current.y0)
        y0 = current.y0;
    if (x1 > current.x1)
        x1 = current.x1;
    if (y1 > current.y1)
        y1 = current.y1;
    if (x0 >= x1 || y0 >= y1)
        return;
    const image::ImageInfo& info = picture->info();
    u32 level = 0;
    while (level < image::kMaximumLevel && image::scaledDimension(info.width, level + 1) >= destination.width && image::scaledDimension(info.height, level + 1) >= destination.height)
        ++level;
    const image::Bitmap* bitmap = picture->decoded(level, m_images);
    if (!bitmap || !bitmap->width || !bitmap->height)
        return;
    float scaleX = bitmap->width / destination.width;
    float scaleY = bitmap->height / destination.height;
    const i32 stepX = static_cast<i32>(scaleX * 65536);
    const i32 startX = static_cast<i32>(((x0 + 0.5f - destination.x) * scaleX - 0.5f) * 65536);
    const bool exact = scaleX == 1 && scaleY == 1 && destination.x == floorf(destination.x) && destination.y == floorf(destination.y);
    prepareTarget(x0, y0, x1, y1);
    if (exact) {
        for (i32 y = y0; y < y1; ++y) {
            const u32* source = bitmap->pixels + static_cast<usize>(y - static_cast<i32>(destination.y)) * bitmap->width + (x0 - static_cast<i32>(destination.x));
            blendMaskedPixels(pixelAt(x0, y), source, current.maskAt(x0, y), x1 - x0);
        }
        return;
    }
    u32 samples[kSampleRun];
#if defined(__aarch64__) || defined(__ARM_NEON)
    SampleColumns columns;
#endif
    for (i32 x = x0; x < x1; x += kSampleRun) {
        const i32 count = min(kSampleRun, x1 - x);
        const i32 sourceX = startX + (x - x0) * stepX;
#if defined(__aarch64__) || defined(__ARM_NEON)
        const bool separable = prepareColumns(*bitmap, sourceX, stepX, count, columns);
#endif
        for (i32 y = y0; y < y1; ++y) {
            const i32 sourceY = static_cast<i32>(clamp((y + 0.5f - destination.y) * scaleY - 0.5f, 0.0f, static_cast<float>(bitmap->height - 1)) * 65536);
#if defined(__aarch64__) || defined(__ARM_NEON)
            if (separable)
                sampleRow(*bitmap, sourceY, columns, samples, count);
            else
#endif
                sampleImage(*bitmap, sourceX, sourceY, stepX, 0, samples, count);
            blendMaskedPixels(pixelAt(x, y), samples, current.maskAt(x, y), count);
        }
    }
}

void Rasterizer::pushClip(const Rect& rect)
{
    if (m_transform.uniformPositive())
        pushClipBounds(map(rect));
    else
        pushPathClip(rect, nullptr);
}

void Rasterizer::pushClipBounds(const Rect& mapped)
{
    const Clip& current = m_clips.last();
    i32 x0 = static_cast<i32>(fminf(current.x1, fmaxf(current.x0, floorf(mapped.x))));
    i32 y0 = static_cast<i32>(fminf(current.y1, fmaxf(current.y0, floorf(mapped.y))));
    i32 x1 = static_cast<i32>(fminf(current.x1, ceilf(mapped.right())));
    i32 y1 = static_cast<i32>(fminf(current.y1, ceilf(mapped.bottom())));
    x1 = x1 < x0 ? x0 : x1;
    y1 = y1 < y0 ? y0 : y1;
    Clip clip { x0 > current.x0 ? x0 : current.x0, y0 > current.y0 ? y0 : current.y0, x1 < current.x1 ? x1 : current.x1, y1 < current.y1 ? y1 : current.y1, nullptr, 0, nullptr };
    if (clip.x1 < clip.x0)
        clip.x1 = clip.x0;
    if (clip.y1 < clip.y0)
        clip.y1 = clip.y0;
    if (current.mask && clip.x1 > clip.x0 && clip.y1 > clip.y0) {
        clip.mask = current.maskAt(clip.x0, clip.y0);
        clip.stride = current.stride;
    }
    m_clips.push(clip);
}

void Rasterizer::pushRoundedClip(const Rect& rect, const Radii& radii)
{
    pushPathClip(rect, &radii);
}

void Rasterizer::pushPathClip(const Rect& rect, const Radii* radii)
{
    pushClipBounds(map(rect));
    Clip& clip = m_clips.last();
    i32 width = clip.x1 - clip.x0;
    i32 height = clip.y1 - clip.y0;
    if (width <= 0 || height <= 0 || containsClip(rect, radii ? *radii : Radii {}))
        return;
    u8* mask = static_cast<u8*>(m_buffers.take(static_cast<usize>(width) * height));
    memset(mask, 0, static_cast<usize>(width) * height);
    PathBuilder builder(m_transform);
    builder.roundedRect(rect, radii ? *radii : Radii {});
    FT_Outline outline = builder.outline(false);
    MaskTarget target { mask, clip.x0, clip.y0, width, height };
    Clip bounds { clip.x0, clip.y0, clip.x1, clip.y1, nullptr, 0, nullptr };
    renderOutline(m_glyphs.library(), outline, bounds, &writeMaskSpans, &target);
    if (clip.mask) {
        for (i32 row = 0; row < height; ++row) {
            u8* line = mask + row * width;
            const u8* outer = clip.mask + row * clip.stride;
            for (i32 column = 0; column < width; ++column)
                line[column] = multiplyCoverage(line[column], outer[column]);
        }
    }
    clip.mask = clip.storage = mask;
    clip.stride = width;
}

void Rasterizer::popClip()
{
    if (m_clips.size() <= 1)
        return;
    Clip clip = m_clips.last();
    if (clip.storage)
        m_buffers.give(clip.storage);
    m_clips.pop();
}

void Rasterizer::clearTargetRows(i32 from, i32 to)
{
    memset(m_target.pixels + (from - m_target.originY) * m_target.stride, 0, static_cast<usize>(to - from) * m_target.stride * sizeof(u32));
}

void Rasterizer::prepareTarget(i32 x0, i32 y0, i32 x1, i32 y1)
{
    if (!m_target.layer || x0 >= x1 || y0 >= y1)
        return;
    PixelRect& painted = m_target.painted;
    if (painted.y0 >= painted.y1) {
        clearTargetRows(y0, y1);
        painted = { x0, y0, x1, y1 };
        return;
    }
    if (y0 < painted.y0) {
        clearTargetRows(y0, painted.y0);
        painted.y0 = y0;
    }
    if (y1 > painted.y1) {
        clearTargetRows(painted.y1, y1);
        painted.y1 = y1;
    }
    painted.x0 = min(painted.x0, x0);
    painted.x1 = max(painted.x1, x1);
}

void Rasterizer::beginLayer(float opacity, LayerBlend blend)
{
    const Clip& current = m_clips.last();
    i32 width = current.x1 - current.x0;
    usize count = static_cast<usize>(width) * (current.y1 - current.y0);
    u32* pixels = count ? static_cast<u32*>(m_buffers.tryTake(count * sizeof(u32))) : nullptr;
    Layer layer { m_target, pixels, opacity, m_clips.size(), blend };
    m_layers.push(layer);
    if (!pixels) {
        if (blend != LayerBlend::SourceOver)
            pushClipBounds({ 0, 0, 0, 0 });
        return;
    }
    m_target = { pixels, width, current.x0, current.y0, true, { 0, 0, 0, 0 } };
}

void Rasterizer::endLayer()
{
    if (m_layers.isEmpty())
        return;
    Layer layer = m_layers.last();
    m_layers.pop();
    if (layer.pixels && layer.steps)
        applyFilter(layer);
    while (m_clips.size() > layer.clipDepth)
        popClip();
    if (!layer.pixels) {
        m_target = layer.target;
        return;
    }
    const Target source = m_target;
    const PixelRect& painted = source.painted;
    m_target = layer.target;
    if (layer.steps) {
        compositeFilter(source, layer.shrink);
        m_buffers.give(layer.pixels);
        return;
    }
    if (layer.blend != LayerBlend::SourceOver) {
        if (!m_layers.isEmpty() && m_layers.last().pixels)
            compositeLayer(source, layer.blend);
        m_buffers.give(layer.pixels);
        return;
    }
    const u32 alpha = layerAlpha(layer.opacity);
    prepareTarget(painted.x0, painted.y0, painted.x1, painted.y1);
    for (i32 y = painted.y0; y < painted.y1; ++y) {
        blendPixels(pixelAt(painted.x0, y), source.pixels + (y - source.originY) * source.stride + (painted.x0 - source.originX),
            painted.x1 - painted.x0, alpha);
    }
    m_buffers.give(layer.pixels);
}

void Rasterizer::compositeLayer(const Target& source, LayerBlend blend)
{
    const PixelRect& drawn = source.painted;
    if (blend == LayerBlend::SourceOut || blend == LayerBlend::Exclude)
        prepareTarget(drawn.x0, drawn.y0, drawn.x1, drawn.y1);
    const PixelRect region = m_target.painted;
    if (region.isEmpty())
        return;
    const bool keepsDestination = blend == LayerBlend::Exclude;
    const bool keepsSource = blend != LayerBlend::DestinationIn;
    for (i32 y = region.y0; y < region.y1; ++y) {
        u32* destination = pixelAt(region.x0, y);
        if (y < drawn.y0 || y >= drawn.y1) {
            if (!keepsDestination)
                memset(destination, 0, static_cast<usize>(region.x1 - region.x0) * sizeof(u32));
            continue;
        }
        const u32* row = source.pixels + (y - source.originY) * source.stride - source.originX;
        for (i32 x = region.x0; x < region.x1; ++x, ++destination) {
            const u32 below = *destination;
            const u32 above = x >= drawn.x0 && x < drawn.x1 ? row[x] : 0;
            if (!keepsSource) {
                *destination = scaleColor(below, above >> 24);
                continue;
            }
            const u32 alpha = blend == LayerBlend::SourceIn ? below >> 24 : 255 - (below >> 24);
            *destination = scaleColor(above, alpha) + (keepsDestination ? scaleColor(below, 255 - (above >> 24)) : 0);
        }
    }
}

PlaneTransform Rasterizer::beginFilter(const FilterCommand& command, const FilterStep* steps)
{
    const Clip current = m_clips.last();
    const float scale = scaleOf(m_transform);
    float widest = 0;
    for (u32 index = 0; index < command.count; ++index) {
        if (steps[index].kind == FilterKind::Blur || steps[index].kind == FilterKind::Shadow)
            widest = fmaxf(widest, steps[index].sigma() * scale);
    }
    i32 shrink = 0;
    for (; shrink < kMaximumShrink && widest >= kFullSizeBlur; ++shrink)
        widest /= 2;
    const float ratio = 1.0f / static_cast<float>(1 << shrink);
    const PlaneTransform reduction { ratio, 0, 0, ratio, 0, 0 };
    m_transform = reduction * m_transform;
    const float reach = fminf(kMaximumFilterReach, ceilf(command.reach * scale * ratio) + 2);
    float left = floorf(current.x0 * ratio) - reach, top = floorf(current.y0 * ratio) - reach;
    float right = ceilf(current.x1 * ratio) + reach, bottom = ceilf(current.y1 * ratio) + reach;
    if (command.bounded) {
        const Rect bounds = outset(map(command.bounds), reach, reach);
        left = fmaxf(left, floorf(bounds.x));
        top = fmaxf(top, floorf(bounds.y));
        right = fminf(right, ceilf(bounds.right()));
        bottom = fminf(bottom, ceilf(bounds.bottom()));
    }
    Clip clip { 0, 0, 0, 0, nullptr, 0, nullptr };
    if (left < right && top < bottom)
        clip = { static_cast<i32>(left), static_cast<i32>(top), static_cast<i32>(right), static_cast<i32>(bottom), nullptr, 0, nullptr };
    const i32 width = clip.x1 - clip.x0;
    const usize count = static_cast<usize>(width) * (clip.y1 - clip.y0);
    u32* pixels = count ? static_cast<u32*>(m_buffers.tryTake(count * sizeof(u32))) : nullptr;
    m_layers.push({ m_target, pixels, 1, m_clips.size(), LayerBlend::SourceOver, steps, command.count, shrink, m_transform });
    if (pixels)
        m_target = { pixels, width, clip.x0, clip.y0, true, { 0, 0, 0, 0 } };
    else
        clip = { 0, 0, 0, 0, nullptr, 0, nullptr };
    m_clips.push(clip);
    return reduction;
}

void Rasterizer::applyFilter(const Layer& layer)
{
    while (m_clips.size() > layer.clipDepth + 1)
        popClip();
    const float scale = scaleOf(layer.transform);
    for (u32 index = 0; index < layer.stepCount && !m_target.painted.isEmpty(); ++index) {
        const FilterStep& step = layer.steps[index];
        const float sigma = fminf(step.sigma() * scale, kMaximumFilterReach / 3);
        if (step.kind == FilterKind::Color) {
            applyColorStep(step);
        } else if (step.kind == FilterKind::Blur) {
            applyBlurStep(sigma);
        } else {
            const float depth = layer.transform.i > 0 ? layer.transform.i : 1;
            const float x = step.values[1] / depth, y = step.values[2] / depth;
            const auto offset = [](float value) { return static_cast<i32>(lroundf(clamp(value, -kMaximumFilterReach, kMaximumFilterReach))); };
            applyShadowStep(step, sigma, offset(x * layer.transform.a + y * layer.transform.c), offset(x * layer.transform.b + y * layer.transform.d));
        }
    }
}

void Rasterizer::applyColorStep(const FilterStep& step)
{
    i32 factors[12];
    for (u32 index = 0; index < 12; ++index)
        factors[index] = static_cast<i32>(lroundf(step.values[index] * (1 << kFactorBits)));
    const u32 opacity = layerAlpha(step.values[12]);
    const PixelRect& painted = m_target.painted;
    for (i32 y = painted.y0; y < painted.y1; ++y) {
        u32* row = pixelAt(painted.x0, y);
        for (i32 x = 0; x < painted.x1 - painted.x0; ++x) {
            const u32 pixel = row[x];
            const i32 alpha = static_cast<i32>(pixel >> 24);
            if (!alpha)
                continue;
            const i32 red = (pixel >> 16) & 0xff, green = (pixel >> 8) & 0xff, blue = pixel & 0xff;
            const auto channel = [&](const i32* line) {
                const i32 value = line[0] * red + line[1] * green + line[2] * blue + line[3] * alpha + (1 << (kFactorBits - 1));
                return static_cast<u32>(clamp(value >> kFactorBits, 0, alpha));
            };
            const u32 result = static_cast<u32>(alpha) << 24 | channel(factors) << 16 | channel(factors + 4) << 8 | channel(factors + 8);
            row[x] = opacity == 255 ? result : scaleColor(result, opacity);
        }
    }
}

void Rasterizer::applyBlurStep(float sigma)
{
    const i32 reach = static_cast<i32>(BlurWindow(sigma).reach());
    if (!reach)
        return;
    const Clip bounds = m_clips.last();
    const PixelRect source = m_target.painted;
    const PixelRect area { max(bounds.x0, source.x0 - reach), max(bounds.y0, source.y0 - reach), min(bounds.x1, source.x1 + reach), min(bounds.y1, source.y1 + reach) };
    prepareTarget(area.x0, area.y0, area.x1, area.y1);
    const u32 width = static_cast<u32>(area.x1 - area.x0), height = static_cast<u32>(area.y1 - area.y0);
    auto* samples = static_cast<ColorSample*>(m_buffers.take(static_cast<usize>(width) * height * sizeof(ColorSample)));
    for (u32 y = 0; y < height; ++y) {
        const u32* row = pixelAt(area.x0, area.y0 + static_cast<i32>(y));
        for (u32 x = 0; x < width; ++x) {
            const auto wide = [&](u32 shift) { return static_cast<u16>(((row[x] >> shift) & 0xff) << 4); };
            samples[y * width + x] = ColorSample { wide(0), wide(8), wide(16), wide(24) };
        }
    }
    blurLines<ColorLane>(samples + static_cast<usize>(source.y0 - area.y0) * width, sigma, static_cast<u32>(source.y1 - source.y0), width, width, 1);
    blurLines<ColorLane>(samples, sigma, width, height, 1, width);
    for (u32 y = 0; y < height; ++y) {
        u32* row = pixelAt(area.x0, area.y0 + static_cast<i32>(y));
        for (u32 x = 0; x < width; ++x) {
            const ColorSample sample = (samples[y * width + x] + 8) >> 4;
            row[x] = static_cast<u32>(sample[0]) | static_cast<u32>(sample[1]) << 8 | static_cast<u32>(sample[2]) << 16 | static_cast<u32>(sample[3]) << 24;
        }
    }
    m_buffers.give(samples);
}

void Rasterizer::applyShadowStep(const FilterStep& step, float sigma, i32 shiftX, i32 shiftY)
{
    const Clip bounds = m_clips.last();
    const PixelRect source = m_target.painted;
    const i32 reach = static_cast<i32>(BlurWindow(sigma).reach());
    const PixelRect area { source.x0 - reach, source.y0 - reach, source.x1 + reach, source.y1 + reach };
    const u32 width = static_cast<u32>(area.x1 - area.x0), height = static_cast<u32>(area.y1 - area.y0);
    const usize count = static_cast<usize>(width) * height;
    auto* coverage = static_cast<u16*>(m_buffers.take(count * sizeof(u16)));
    memset(coverage, 0, count * sizeof(u16));
    for (i32 y = source.y0; y < source.y1; ++y) {
        const u32* row = pixelAt(source.x0, y);
        u16* line = coverage + static_cast<usize>(y - area.y0) * width + reach;
        for (i32 x = 0; x < source.x1 - source.x0; ++x)
            line[x] = static_cast<u16>((row[x] >> 24) << 4);
    }
    blurLines<CoverageLane>(coverage + static_cast<usize>(reach) * width, sigma, static_cast<u32>(source.y1 - source.y0), width, width, 1);
    blurLines<CoverageLane>(coverage, sigma, width, height, 1, width);
    const bool keepsSource = step.kind == FilterKind::DropShadow;
    if (!keepsSource)
        m_target.painted = {};
    const PixelRect drawn { max(bounds.x0, area.x0 + shiftX), max(bounds.y0, area.y0 + shiftY), min(bounds.x1, area.x1 + shiftX), min(bounds.y1, area.y1 + shiftY) };
    prepareTarget(drawn.x0, drawn.y0, drawn.x1, drawn.y1);
    const u32 color = premultiply(step.color);
    for (i32 y = drawn.y0; y < drawn.y1 && drawn.x0 < drawn.x1; ++y) {
        const u16* line = coverage + static_cast<usize>(y - shiftY - area.y0) * width + (drawn.x0 - shiftX - area.x0);
        u32* row = pixelAt(drawn.x0, y);
        for (i32 x = 0; x < drawn.x1 - drawn.x0; ++x) {
            const u32 shadow = scaleColor(color, (line[x] + 8u) >> 4);
            row[x] = keepsSource ? blendOver(shadow, row[x]) : shadow;
        }
    }
    m_buffers.give(coverage);
}

void Rasterizer::compositeFilter(const Target& source, i32 shrink)
{
    const Clip current = m_clips.last();
    const PixelRect& painted = source.painted;
    if (painted.isEmpty())
        return;
    const i32 margin = shrink ? 1 : 0, factor = 1 << shrink;
    const PixelRect area { max(current.x0, (painted.x0 - margin) * factor), max(current.y0, (painted.y0 - margin) * factor),
        min(current.x1, (painted.x1 + margin) * factor), min(current.y1, (painted.y1 + margin) * factor) };
    if (area.isEmpty())
        return;
    prepareTarget(area.x0, area.y0, area.x1, area.y1);
    const i32 width = area.x1 - area.x0;
    if (!shrink) {
        for (i32 y = area.y0; y < area.y1; ++y)
            blendMaskedPixels(pixelAt(area.x0, y), source.pixels + (y - source.originY) * source.stride + (area.x0 - source.originX), current.maskAt(area.x0, y), width);
        return;
    }
    const image::Bitmap bitmap { source.pixels + (painted.y0 - source.originY) * source.stride, static_cast<u32>(source.stride), static_cast<u32>(painted.y1 - painted.y0) };
    const i32 step = 1 << (16 - shrink);
    const auto sampleAt = [&](i32 position, i32 origin) { return position * step + step / 2 - (1 << 15) - origin * (1 << 16); };
    auto* line = static_cast<u32*>(m_buffers.take(static_cast<usize>(width) * sizeof(u32)));
    for (i32 y = area.y0; y < area.y1; ++y) {
        sampleImage(bitmap, sampleAt(area.x0, source.originX), sampleAt(y, painted.y0), step, 0, line, width);
        blendMaskedPixels(pixelAt(area.x0, y), line, current.maskAt(area.x0, y), width);
    }
    m_buffers.give(line);
}

void Rasterizer::draw(const DisplayList& list, const Transform& transform, float viewportX, float viewportY, PaintPlane plane)
{
    if (list.isEmpty())
        return;
    const PlaneTransform viewport { transform.scale, 0, 0, transform.scale, transform.x, transform.y };
    m_transform = viewport;
    const u8* cursor = list.data();
    const u8* end = cursor + list.size();
    if (list.hasFixedForeground()) {
        if (plane == PaintPlane::Document)
            end = cursor + list.fixedStart();
        else if (plane == PaintPlane::Fixed)
            cursor += list.fixedStart();
    }
    PlaneTransform base = viewport;
    execute(list, cursor, end, base, viewport, viewportX, viewportY);
}

void Rasterizer::draw(const DisplayList& list, const Transform& transform, const PlaneContent& content)
{
    const PlaneTransform viewport { transform.scale, 0, 0, transform.scale, transform.x, transform.y };
    PlaneTransform base = viewport * content.base;
    m_transform = viewport * content.current;
    for (usize index = 0; index < content.count; ++index) {
        const PlaneRange& range = content.ranges[index];
        execute(list, list.data() + range.start, list.data() + range.end, base, viewport, content.viewportX, content.viewportY);
    }
}

void Rasterizer::beginTransparent()
{
    m_target.layer = true;
    m_target.painted = { 0, 0, 0, 0 };
}

bool Rasterizer::finishTransparent()
{
    const PixelRect painted = m_target.painted;
    const Clip& bounds = m_clips.first();
    m_target.layer = false;
    if (painted.isEmpty())
        return false;
    clearTargetRows(bounds.y0, painted.y0);
    clearTargetRows(painted.y1, bounds.y1);
    return true;
}

const u8* Rasterizer::drawDepthGroup(const DisplayList& list, const u8* cursor, const u8* end, PlaneTransform base,
    const PlaneTransform& viewport, float viewportX, float viewportY)
{
    struct DrawSurface {
        const u8* begin;
        const u8* end;
        DepthPlane depth;
    };
    Vector<DrawSurface, Pool::Raster> surfaces;
    unsigned nesting = 0;
    for (; cursor < end;) {
        CommandHeader header;
        memcpy(&header, cursor, sizeof(header));
        const u8* next = cursor + header.size;
        if (header.op == Op::BeginDepthGroup)
            ++nesting;
        else if (header.op == Op::EndDepthGroup) {
            if (!nesting) {
                if (!surfaces.isEmpty()) surfaces.last().end = cursor;
                cursor = next;
                break;
            }
            --nesting;
        } else if (!nesting && header.op == Op::DepthSurface) {
            if (!surfaces.isEmpty()) surfaces.last().end = cursor;
            DepthPlane plane;
            memcpy(&plane, cursor + sizeof(header), sizeof(plane));
            surfaces.push({ next, end, plane });
        }
        cursor = next;
    }
    const auto clip = m_clips.last();
    const i32 width = clip.x1 - clip.x0, height = clip.y1 - clip.y0;
    PlaneTransform inverse;
    if (surfaces.isEmpty() || width <= 0 || height <= 0 || !base.inverse(inverse))
        return cursor;
    const PlaneTransform initialTransform = m_transform;
    auto render = [&](const DrawSurface& surface) {
        m_transform = initialTransform;
        PlaneTransform surfaceBase = base;
        execute(list, surface.begin, surface.end, surfaceBase, viewport, viewportX, viewportY);
    };
    const auto center = inverse.map((clip.x0 + clip.x1) / 2.0f, (clip.y0 + clip.y1) / 2.0f);
    Vector<usize, Pool::Raster> order;
    for (usize index = 0; index < surfaces.size(); ++index) {
        const float depth = surfaces[index].depth.at(center.x, center.y);
        usize old = order.size();
        order.push(index);
        while (old && surfaces[order[old - 1]].depth.at(center.x, center.y) > depth) {
            order[old] = order[old - 1];
            --old;
        }
        order[old] = index;
    }
    const PlanePoint corners[] { inverse.map(clip.x0, clip.y0), inverse.map(clip.x1, clip.y0),
        inverse.map(clip.x0, clip.y1), inverse.map(clip.x1, clip.y1) };
    bool stable = true;
    for (usize index = 1; index < order.size() && stable; ++index) {
        const auto& front = surfaces[order[index]].depth;
        const auto& back = surfaces[order[index - 1]].depth;
        for (const auto& point : corners) {
            const float a = back.at(point.x, point.y), b = front.at(point.x, point.y);
            if (a > b || (a == b && order[index - 1] > order[index])) {
                stable = false;
                break;
            }
        }
    }
    constexpr usize kMaximumResolvedSurfaces = 256;
    if (stable || surfaces.size() > kMaximumResolvedSurfaces) {
        for (auto index : order)
            render(surfaces[index]);
        m_transform = initialTransform;
        return cursor;
    }
    constexpr usize maximumPixels = 128u * 1024;
    const usize chunkPixels = max<usize>(1, maximumPixels / surfaces.size());
    const i32 chunkWidth = min(width, static_cast<i32>(chunkPixels));
    const i32 chunkHeight = min(height, static_cast<i32>(chunkPixels / chunkWidth));
    const usize surfaceCapacity = static_cast<usize>(chunkWidth) * chunkHeight;
    Vector<u32, Pool::Raster> pixels;
    pixels.resize(surfaceCapacity * surfaces.size());
    prepareTarget(clip.x0, clip.y0, clip.x1, clip.y1);
    const Target initialTarget = m_target;
    struct Fragment { float depth; u32 pixel; };
    Vector<Fragment, Pool::Raster> fragments;
    fragments.reserve(surfaces.size());
    for (i32 y = clip.y0; y < clip.y1; y += chunkHeight) {
        for (i32 x = clip.x0; x < clip.x1; x += chunkWidth) {
            const i32 cols = min(chunkWidth, clip.x1 - x), rows = min(chunkHeight, clip.y1 - y);
            pushClipBounds({ static_cast<float>(x), static_cast<float>(y), static_cast<float>(cols), static_cast<float>(rows) });
            for (usize index = 0; index < surfaces.size(); ++index) {
                u32* samples = pixels.data() + index * surfaceCapacity;
                memset(samples, 0, static_cast<usize>(cols) * rows * sizeof(u32));
                m_target = { samples, cols, x, y };
                render(surfaces[index]);
            }
            m_target = initialTarget;
            popClip();
            for (i32 row = 0; row < rows; ++row) {
                for (i32 col = 0; col < cols; ++col) {
                    const auto point = inverse.map(x + col + .5f, y + row + .5f);
                    fragments.clear();
                    for (usize index = 0; index < surfaces.size(); ++index) {
                        const u32 pixel = pixels[index * surfaceCapacity + row * cols + col];
                        if (!pixel)
                            continue;
                        const float depth = surfaces[index].depth.at(point.x, point.y);
                        usize old = fragments.size();
                        fragments.push({ depth, pixel });
                        while (old && fragments[old - 1].depth > depth) {
                            fragments[old] = fragments[old - 1];
                            --old;
                        }
                        fragments[old] = { depth, pixel };
                    }
                    u32& target = *pixelAt(x + col, y + row);
                    for (const auto& fragment : fragments)
                        target = blendOver(target, fragment.pixel);
                }
            }
        }
    }
    m_transform = initialTransform;
    return cursor;
}

void Rasterizer::execute(const DisplayList& list, const u8* cursor, const u8* end, PlaneTransform& base,
    const PlaneTransform& viewport, float viewportX, float viewportY)
{
    while (cursor < end) {
        CommandHeader header;
        memcpy(&header, cursor, sizeof(header));
        const u8* payload = cursor + sizeof(CommandHeader);
        switch (header.op) {
        case Op::FillRect: {
            FillRectCommand command;
            memcpy(&command, payload, sizeof(command));
            fillRect(command.rect, command.color);
            break;
        }
        case Op::FillRoundedRect: {
            FillRoundedRectCommand command;
            memcpy(&command, payload, sizeof(command));
            fillRoundedRect(command.rect, command.radii, command.color);
            break;
        }
        case Op::FillRing: {
            FillRingCommand command;
            memcpy(&command, payload, sizeof(command));
            fillRing(command);
            break;
        }
        case Op::FillPolygon: {
            FillPolygonCommand command;
            memcpy(&command, payload, sizeof(command));
            fillPolygon(reinterpret_cast<const PolygonPoint*>(payload + sizeof(command)), command.count, command.color, command.evenOdd);
            break;
        }
        case Op::Glyphs: {
            GlyphsCommand command;
            memcpy(&command, payload, sizeof(command));
            drawGlyphs(command, reinterpret_cast<const GlyphPosition*>(payload + sizeof(command)), list);
            break;
        }
        case Op::PushClip: {
            ClipCommand command;
            memcpy(&command, payload, sizeof(command));
            pushClip(command.rect);
            break;
        }
        case Op::PushRoundedClip: {
            RoundedClipCommand command;
            memcpy(&command, payload, sizeof(command));
            pushRoundedClip(command.rect, command.radii);
            break;
        }
        case Op::PopClip:
            popClip();
            break;
        case Op::BeginLayer: {
            LayerCommand command;
            memcpy(&command, payload, sizeof(command));
            const Clip& current = m_clips.last();
            if (!layerAlpha(command.opacity) || current.x0 >= current.x1 || current.y0 >= current.y1) {
                cursor = skipGroup(cursor, end, Op::BeginLayer, Op::EndLayer);
                continue;
            }
            beginLayer(command.opacity, command.blend);
            break;
        }
        case Op::EndLayer:
            endLayer();
            break;
        case Op::BeginFilter: {
            FilterCommand command;
            memcpy(&command, payload, sizeof(command));
            const Clip& current = m_clips.last();
            const float reach = command.reach;
            if (current.x0 >= current.x1 || current.y0 >= current.y1 || (command.bounded && !touchesClip(outset(command.bounds, reach, reach)))) {
                cursor = skipGroup(cursor, end, Op::BeginFilter, Op::EndFilter);
                continue;
            }
            m_transforms.push(m_transform);
            m_spaces.push({ base, false });
            base = beginFilter(command, reinterpret_cast<const FilterStep*>(payload + sizeof(command))) * base;
            break;
        }
        case Op::EndFilter:
            endLayer();
            m_transform = m_transforms.takeLast();
            base = m_spaces.takeLast().base;
            break;
        case Op::BeginFixed:
            m_transforms.push(m_transform);
            m_spaces.push({ base, false });
            m_transform = base = viewport * PlaneTransform::translation(viewportX, viewportY);
            break;
        case Op::EndFixed:
            m_transform = m_transforms.takeLast();
            base = m_spaces.takeLast().base;
            break;
        case Op::PushTransform:
        case Op::PushWorldTransform: {
            PlaneTransform next;
            memcpy(&next, payload, sizeof(next));
            m_transforms.push(m_transform);
            m_transform = (header.op == Op::PushTransform ? m_transform : base) * next;
            break;
        }
        case Op::PopTransform:
            m_transform = m_transforms.takeLast();
            break;
        case Op::BeginTransformSpace:
            m_spaces.push({ base, false });
            base = m_transform;
            break;
        case Op::EndTransformSpace:
            base = m_spaces.takeLast().base;
            break;
        case Op::BeginSurface: {
            SurfaceCommand command;
            memcpy(&command, payload, sizeof(command));
            const bool layer = command.opacity < 1;
            const Clip& current = m_clips.last();
            if (layer && (!layerAlpha(command.opacity) || current.x0 >= current.x1 || current.y0 >= current.y1)) {
                cursor = skipGroup(cursor, end, Op::BeginSurface, Op::EndSurface);
                continue;
            }
            m_transforms.push(m_transform);
            m_spaces.push({ base, layer });
            m_transform = base * command.transform;
            if (command.local())
                base = m_transform;
            if (layer)
                beginLayer(command.opacity);
            break;
        }
        case Op::EndSurface: {
            const TransformSpace space = m_spaces.takeLast();
            if (space.layer)
                endLayer();
            base = space.base;
            m_transform = m_transforms.takeLast();
            break;
        }
        case Op::BeginDepthGroup:
            cursor = drawDepthGroup(list, cursor + header.size, end, base, viewport, viewportX, viewportY);
            continue;
        case Op::DepthSurface:
        case Op::EndDepthGroup:
            break;
        case Op::DrawImage: {
            DrawImageCommand command;
            memcpy(&command, payload, sizeof(command));
            drawImage(command, list);
            break;
        }
        }
        cursor += header.size;
    }
}

}
