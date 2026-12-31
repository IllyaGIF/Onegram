#include "paint/canvas_batch.h"

#include <math.h>
#include <string.h>

namespace mh::paint {

namespace {

constexpr double kEdgeMargin = 1;
constexpr double kFilledCenter = -2;
constexpr u32 kSlotPadding = 1;
constexpr usize kRectangleNumbers = 11;

i32 clampedPixel(double value, i32 lowest, i32 highest)
{
    return static_cast<i32>(max<double>(lowest, min<double>(highest, value)));
}

bool isUprightRectangle(const double* points)
{
    const bool horizontal = points[1] == points[3];
    const usize along = horizontal ? 0 : 1, across = 1 - along;
    return points[across] == points[2 + across] && points[4 + across] == points[6 + across]
        && points[2 + along] == points[4 + along] && points[6 + along] == points[along];
}

const double* singleRectangle(Span<const double> shape)
{
    constexpr usize kHeader = 3;
    if (shape.size() < kRectangleNumbers || shape[1] != 1)
        return nullptr;
    const double* corners = shape.data() + kHeader;
    const bool repeatsStart = shape[2] == 5 && corners[0] == corners[8] && corners[1] == corners[9];
    if ((shape[2] != 4 && !repeatsStart) || !isfinite(corners[0] + corners[1] + corners[4] + corners[5]) || !isUprightRectangle(corners))
        return nullptr;
    return corners;
}

bool isPositiveInteger(double value)
{
    return value > 0 && value == floor(value);
}

u8 roundedByte(float value)
{
    return static_cast<u8>(max(0.0f, min(255.0f, value)) + 0.5f);
}

}

CanvasBatch::CanvasBatch(u32 width, u32 height, bool opaque)
    : m_width(width)
    , m_height(height)
    , m_opaque(opaque)
    , m_clip { 0, 0, static_cast<i32>(width), static_cast<i32>(height) }
{
}

bool CanvasBatch::setClips(Span<const double> clips)
{
    return readRectangularClips(m_width, m_height, clips, m_clip);
}

void CanvasBatch::setColor(u32 color, float opacity)
{
    const float alpha = static_cast<float>(color & 0xff) * opacity;
    for (u32 channel = 0; channel < 3; ++channel)
        m_color[channel] = roundedByte(static_cast<float>((color >> (24 - channel * 8)) & 0xff) * alpha / 255);
    m_color[3] = roundedByte(alpha);
}

void CanvasBatch::addDisc(double x, double y, double outerRadius, double innerRadius)
{
    const double reach = outerRadius + kEdgeMargin;
    const Corner corners[4] = {
        { x - reach, y - reach, -reach, -reach },
        { x + reach, y - reach, reach, -reach },
        { x - reach, y + reach, -reach, reach },
        { x + reach, y + reach, reach, reach },
    };
    addQuad(CanvasPrimitive::Disc, corners, outerRadius, innerRadius > 0 ? innerRadius : kFilledCenter);
}

void CanvasBatch::addBox(double x, double y, double axisX, double axisY, double halfLength, double halfWidth)
{
    const double reachX = halfLength + kEdgeMargin, reachY = halfWidth + kEdgeMargin;
    Corner corners[4];
    for (u32 index = 0; index < 4; ++index) {
        const double localX = index & 1 ? reachX : -reachX, localY = index & 2 ? reachY : -reachY;
        corners[index] = { x + axisX * localX - axisY * localY, y + axisY * localX + axisX * localY, localX, localY };
    }
    addQuad(CanvasPrimitive::Box, corners, halfLength, halfWidth);
}

bool CanvasBatch::addMask(const CanvasBitmap& mask, const CanvasPlacement& placement)
{
    const double* m = placement.matrix;
    if (isPositiveInteger(m[0]) && m[1] == 0 && m[2] == 0 && isPositiveInteger(m[3]) && placement.width == mask.width && placement.height == mask.height) {
        const double x = m[0] * placement.x + m[4], y = m[3] * placement.y + m[5];
        if (x == floor(x) && y == floor(y)) {
            Slot slot;
            if (!reserveSlot(mask.width, mask.height, slot))
                return false;
            for (u32 row = 0; row < mask.height; ++row)
                memcpy(atlasRow(slot, row), mask.pixels + static_cast<usize>(row) * mask.width, mask.width);
            addMaskQuad(slot, mask.width, mask.height, x, y, m[0], m[3]);
            return true;
        }
    }
    double left = HUGE_VAL, top = HUGE_VAL, right = -HUGE_VAL, bottom = -HUGE_VAL;
    for (u32 index = 0; index < 4; ++index) {
        const double x = placement.x + (index & 1 ? placement.width : 0), y = placement.y + (index & 2 ? placement.height : 0);
        const double placedX = m[0] * x + m[2] * y + m[4], placedY = m[1] * x + m[3] * y + m[5];
        left = min(left, placedX);
        top = min(top, placedY);
        right = max(right, placedX);
        bottom = max(bottom, placedY);
    }
    return addCoverage(left, top, right, bottom, [&](const CanvasSurface& surface, const CanvasPaint& paint, const CanvasClip& area) {
        CanvasPlacement moved = placement;
        moved.matrix[4] -= area.left;
        moved.matrix[5] -= area.top;
        paintCanvasMask(surface, paint, mask, moved);
    });
}

template <typename Paint> bool CanvasBatch::addCoverage(double left, double top, double right, double bottom, Paint&& paint)
{
    if (!isfinite(left + top + right + bottom))
        return true;
    const CanvasClip area { clampedPixel(floor(left), m_clip.left, m_clip.right), clampedPixel(floor(top), m_clip.top, m_clip.bottom),
        clampedPixel(ceil(right), m_clip.left, m_clip.right), clampedPixel(ceil(bottom), m_clip.top, m_clip.bottom) };
    if (area.isEmpty())
        return true;
    const u32 width = static_cast<u32>(area.right - area.left), height = static_cast<u32>(area.bottom - area.top);
    Slot slot;
    if (!reserveSlot(width, height, slot))
        return false;
    Vector<u8, Pool::Raster> pixels;
    pixels.resize(static_cast<usize>(width) * height * 4);
    paint({ pixels.data(), width, height, false }, { CanvasOperation::SourceOver, 0xffffffffu, 1, {}, {} }, area);
    for (u32 row = 0; row < height; ++row) {
        const u8* source = pixels.data() + static_cast<usize>(row) * width * 4 + 3;
        u8* target = atlasRow(slot, row);
        for (u32 column = 0; column < width; ++column)
            target[column] = source[column * 4];
    }
    addMaskQuad(slot, width, height, area.left, area.top, 1, 1);
    return true;
}

bool CanvasBatch::addShape(Vector<double, Pool::Raster>& shape)
{
    if (const double* corners = singleRectangle({ shape.data(), shape.size() })) {
        const double halfWidth = fabs(corners[4] - corners[0]) / 2, halfHeight = fabs(corners[5] - corners[1]) / 2;
        addBox((corners[0] + corners[4]) / 2, (corners[1] + corners[5]) / 2, 1, 0, halfWidth, halfHeight);
        return true;
    }
    double left = HUGE_VAL, top = HUGE_VAL, right = -HUGE_VAL, bottom = -HUGE_VAL;
    const auto eachPoint = [&](auto&& visit) {
        for (usize offset = 2; offset < shape.size();) {
            const usize points = static_cast<usize>(shape[offset++]);
            for (usize index = 0; index < points; ++index, offset += 2)
                visit(shape[offset], shape[offset + 1]);
        }
    };
    eachPoint([&](double x, double y) {
        left = min(left, x);
        top = min(top, y);
        right = max(right, x);
        bottom = max(bottom, y);
    });
    return addCoverage(left, top, right, bottom, [&](const CanvasSurface& surface, const CanvasPaint& paint, const CanvasClip& area) {
        eachPoint([&](double& x, double& y) {
            x -= area.left;
            y -= area.top;
        });
        paintCanvasShape(surface, paint, { shape.data(), shape.size() });
    });
}

void CanvasBatch::addQuad(CanvasPrimitive primitive, const Corner (&corners)[4], double extentX, double extentY)
{
    if (m_clip.isEmpty())
        return;
    if (m_runs.isEmpty() || m_runs.last().primitive != primitive || !(m_runs.last().clip == m_clip))
        m_runs.push({ primitive, m_clip, static_cast<u32>(m_vertices.size() / 4), 0 });
    ++m_runs.last().quads;
    CanvasVertex* vertex = m_vertices.appendUninitialized(4);
    for (const Corner& corner : corners) {
        *vertex = { static_cast<float>(corner.x), static_cast<float>(corner.y), static_cast<float>(corner.localX), static_cast<float>(corner.localY),
            static_cast<float>(extentX), static_cast<float>(extentY), { m_color[0], m_color[1], m_color[2], m_color[3] } };
        ++vertex;
    }
}

bool CanvasBatch::reserveSlot(u32 width, u32 height, Slot& slot)
{
    const u32 paddedWidth = width + kSlotPadding, paddedHeight = height + kSlotPadding;
    if (width >= kAtlasWidth || height >= kMaximumAtlasHeight)
        return false;
    if (m_nextSlot.x + paddedWidth > kAtlasWidth) {
        m_nextSlot = { 0, m_nextSlot.y + m_shelfHeight };
        m_shelfHeight = 0;
    }
    m_shelfHeight = max(m_shelfHeight, paddedHeight);
    const u32 bottom = m_nextSlot.y + m_shelfHeight;
    if (bottom > kMaximumAtlasHeight)
        return false;
    if (bottom > atlasHeight())
        m_atlas.resize(static_cast<usize>(bottom) * kAtlasWidth);
    slot = m_nextSlot;
    m_nextSlot.x += paddedWidth;
    return true;
}

u8* CanvasBatch::atlasRow(const Slot& slot, u32 row)
{
    return m_atlas.data() + static_cast<usize>(slot.y + row) * kAtlasWidth + slot.x;
}

void CanvasBatch::addMaskQuad(const Slot& slot, u32 width, u32 height, double x, double y, double scaleX, double scaleY)
{
    Corner corners[4];
    for (u32 index = 0; index < 4; ++index) {
        const u32 stepX = index & 1 ? width : 0, stepY = index & 2 ? height : 0;
        corners[index] = { x + stepX * scaleX, y + stepY * scaleY, static_cast<double>(slot.x + stepX), static_cast<double>(slot.y + stepY) };
    }
    addQuad(CanvasPrimitive::Mask, corners, 0, 0);
}

void unpremultiplyCanvasPixels(u8* pixels, usize count)
{
    u32 scales[256] {};
    for (u32 alpha = 1; alpha < 256; ++alpha)
        scales[alpha] = ((255u << 16) + alpha / 2) / alpha;
    u32 input = 0, output = 0;
    u32* pixel = reinterpret_cast<u32*>(pixels);
    u32* const end = pixel + count;
    const auto resolve = [&](u32& value) {
        const u32 alpha = value >> 24;
        if (alpha == 0 || alpha == 255)
            return;
        if (value != input) {
            const auto channel = [&](u32 shift) { return min(255u, (((value >> shift) & 0xff) * scales[alpha] + 0x8000u) >> 16) << shift; };
            input = value;
            output = channel(0) | channel(8) | channel(16) | (alpha << 24);
        }
        value = output;
    };
    for (; end - pixel >= 4; pixel += 4) {
        const u32 any = pixel[0] | pixel[1] | pixel[2] | pixel[3], all = pixel[0] & pixel[1] & pixel[2] & pixel[3];
        if (any == 0 || all >> 24 == 255)
            continue;
        for (u32 index = 0; index < 4; ++index)
            resolve(pixel[index]);
    }
    for (; pixel < end; ++pixel)
        resolve(*pixel);
}

void copyPremultipliedCanvasPixels(const u8* pixels, u32* output, usize count)
{
    const u32* input = reinterpret_cast<const u32*>(pixels);
    for (usize index = 0; index < count; ++index) {
        const u32 value = input[index];
        output[index] = (value & 0xff00ff00) | ((value & 0xff) << 16) | ((value >> 16) & 0xff);
    }
}

}
