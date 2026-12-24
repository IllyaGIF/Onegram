#include "paint/canvas_raster.h"

#include <math.h>
#include <stdlib.h>
#include <string.h>

namespace mh::paint {

namespace {

constexpr float kByteScale = 1.0f / 255;
constexpr usize kLinearHeader = 5;
constexpr usize kRadialHeader = 13;
constexpr usize kStopSize = 5;

enum class FillRule : u8 {
    NonZero,
    EvenOdd,
    Rectangle,
    Count,
};

struct RowSpan {
    double start;
    double end;
};

using RowSpans = Vector<RowSpan, Pool::Raster>;

struct Pixel {
    float red;
    float green;
    float blue;
    float alpha;
};

struct PixelRange {
    i32 left;
    i32 top;
    i32 right;
    i32 bottom;

    bool isEmpty() const { return left >= right || top >= bottom; }
};

struct Bounds {
    double left { HUGE_VAL };
    double top { HUGE_VAL };
    double right { -HUGE_VAL };
    double bottom { -HUGE_VAL };

    void include(double x, double y)
    {
        left = fmin(left, x);
        top = fmin(top, y);
        right = fmax(right, x);
        bottom = fmax(bottom, y);
    }
};

i32 pixelBoundary(double value, i32 limit)
{
    const double boundary = ceil(value - 0.5);
    return boundary <= 0 ? 0 : boundary >= limit ? limit : static_cast<i32>(boundary);
}

PixelRange pixelRange(const Bounds& bounds, const CanvasSurface& surface)
{
    const i32 width = static_cast<i32>(surface.width), height = static_cast<i32>(surface.height);
    return { pixelBoundary(bounds.left, width), pixelBoundary(bounds.top, height),
        pixelBoundary(bounds.right, width), pixelBoundary(bounds.bottom, height) };
}

bool readCount(double value, usize limit, usize& count)
{
    if (!(value >= 0) || value > static_cast<double>(limit) || value != floor(value))
        return false;
    count = static_cast<usize>(value);
    return true;
}

class ScanShape {
public:
    ScanShape() = default;

    explicit ScanShape(const Bounds& bounds)
        : m_bounds(bounds)
        , m_rule(FillRule::Rectangle)
    {
    }

    bool read(Span<const double> values, usize& offset)
    {
        const usize size = values.size();
        usize rule = 0, polygons = 0;
        if (size - offset < 2 || !readCount(values[offset], static_cast<usize>(FillRule::Count) - 1, rule)
            || !readCount(values[offset + 1], size, polygons))
            return false;
        offset += 2;
        m_rule = static_cast<FillRule>(rule);
        for (usize polygon = 0; polygon < polygons; ++polygon) {
            usize points = 0;
            if (offset >= size || !readCount(values[offset], (size - offset - 1) / 2, points))
                return false;
            ++offset;
            if (!readPolygon(values, offset, points))
                return false;
            offset += points * 2;
        }
        qsort(m_edges.data(), m_edges.size(), sizeof(Edge), [](const void* first, const void* second) {
            const double a = static_cast<const Edge*>(first)->top, b = static_cast<const Edge*>(second)->top;
            return a < b ? -1 : a > b ? 1 : 0;
        });
        return true;
    }

    const Bounds& bounds() const { return m_bounds; }

    void spans(double y, RowSpans& output)
    {
        output.clear();
        if (m_rule == FillRule::Rectangle) {
            if (y >= m_bounds.top && y < m_bounds.bottom)
                output.push({ m_bounds.left, m_bounds.right });
            return;
        }
        advance(y);
        const i32 mask = m_rule == FillRule::EvenOdd ? 1 : -1;
        i32 count = 0;
        double start = 0;
        for (const Crossing& crossing : m_active) {
            const bool inside = count & mask;
            count += m_edges[crossing.edge].direction;
            if (!inside && (count & mask))
                start = crossing.position;
            else if (inside && !(count & mask) && start < crossing.position)
                output.push({ start, crossing.position });
        }
    }

private:
    struct Edge {
        double top;
        double bottom;
        double x;
        double slope;
        i32 direction;
    };

    struct Crossing {
        double position;
        u32 edge;
    };

    bool readPolygon(Span<const double> values, usize offset, usize points)
    {
        for (usize index = 0, previous = points - 1; index < points; previous = index++) {
            const double ax = values[offset + previous * 2], ay = values[offset + previous * 2 + 1];
            const double bx = values[offset + index * 2], by = values[offset + index * 2 + 1];
            if (!isfinite(bx) || !isfinite(by))
                return false;
            m_bounds.include(bx, by);
            if (ay == by)
                continue;
            const double slope = (bx - ax) / (by - ay);
            if (ay < by)
                m_edges.push({ ay, by, ax, slope, 1 });
            else
                m_edges.push({ by, ay, bx, slope, -1 });
        }
        return true;
    }

    void advance(double y)
    {
        usize kept = 0;
        for (usize index = 0; index < m_active.size(); ++index) {
            const Edge& edge = m_edges[m_active[index].edge];
            if (edge.bottom > y)
                m_active[kept++] = { edge.x + (y - edge.top) * edge.slope, m_active[index].edge };
        }
        m_active.resize(kept);
        for (; m_next < m_edges.size() && m_edges[m_next].top <= y; ++m_next) {
            const Edge& edge = m_edges[m_next];
            if (edge.bottom > y)
                m_active.push({ edge.x + (y - edge.top) * edge.slope, static_cast<u32>(m_next) });
        }
        for (usize index = 1; index < m_active.size(); ++index) {
            const Crossing crossing = m_active[index];
            usize position = index;
            for (; position > 0 && m_active[position - 1].position > crossing.position; --position)
                m_active[position] = m_active[position - 1];
            m_active[position] = crossing;
        }
    }

    Bounds m_bounds;
    FillRule m_rule { FillRule::NonZero };
    Vector<Edge, Pool::Raster> m_edges;
    Vector<Crossing, Pool::Raster> m_active;
    usize m_next { 0 };
};

using ClipShapes = Vector<ScanShape, Pool::Raster>;

bool readClips(Span<const double> values, ClipShapes& clips)
{
    for (usize offset = 0; offset < values.size();) {
        ScanShape shape;
        if (!shape.read(values, offset))
            return false;
        clips.push(move(shape));
    }
    return true;
}

void intersect(const RowSpans& first, const RowSpans& second, RowSpans& output)
{
    output.clear();
    for (usize a = 0, b = 0; a < first.size() && b < second.size();) {
        const double start = fmax(first[a].start, second[b].start), end = fmin(first[a].end, second[b].end);
        if (start < end)
            output.push({ start, end });
        if (first[a].end < second[b].end)
            ++a;
        else
            ++b;
    }
}

template <typename Shade> void shadeRows(const PixelRange& range, i32 width, ScanShape& shape, ClipShapes& clips, Shade&& shade)
{
    RowSpans spans, clipped, combined;
    for (i32 y = range.top; y < range.bottom; ++y) {
        shape.spans(y + 0.5, spans);
        for (ScanShape& clip : clips) {
            if (spans.isEmpty())
                break;
            clip.spans(y + 0.5, clipped);
            intersect(spans, clipped, combined);
            RowSpans remaining = move(spans);
            spans = move(combined);
            combined = move(remaining);
        }
        for (const RowSpan& span : spans) {
            const i32 first = max(range.left, pixelBoundary(span.start, width));
            const i32 last = min(range.right, pixelBoundary(span.end, width));
            if (first < last)
                shade(y, first, last);
        }
    }
}

MH_ALWAYS_INLINE u8 channelByte(float value)
{
    return value <= 0 ? 0 : value >= 255 ? 255 : static_cast<u8>(value + 0.5f);
}

MH_ALWAYS_INLINE void composite(u8* target, bool under, bool opaque, const Pixel& pixel)
{
    if (!(pixel.alpha > 0))
        return;
    if (!under && (pixel.alpha >= 1 || target[3] == 255)) {
        const float first = pixel.alpha >= 1 ? 1 : pixel.alpha, second = 1 - first;
        target[0] = channelByte(pixel.red * first + target[0] * second);
        target[1] = channelByte(pixel.green * first + target[1] * second);
        target[2] = channelByte(pixel.blue * first + target[2] * second);
        target[3] = 255;
        return;
    }
    const float previous = target[3] * kByteScale;
    const float first = under ? pixel.alpha * (1 - previous) : pixel.alpha;
    const float second = under ? previous : previous * (1 - pixel.alpha);
    const float alpha = first + second;
    if (!(alpha > 0))
        return;
    const float scale = 1 / alpha;
    target[0] = channelByte((pixel.red * first + target[0] * second) * scale);
    target[1] = channelByte((pixel.green * first + target[1] * second) * scale);
    target[2] = channelByte((pixel.blue * first + target[2] * second) * scale);
    target[3] = opaque ? 255 : channelByte(alpha * 255);
}

class Gradient {
public:
    bool read(Span<const double> values)
    {
        if (values.isEmpty())
            return true;
        m_radial = values[0] != 0;
        const usize header = m_radial ? kRadialHeader : kLinearHeader;
        if (values.size() < header + kStopSize || (values.size() - header) % kStopSize)
            return false;
        m_axis = values.data() + 1;
        m_stops = values.data() + header;
        m_count = (values.size() - header) / kStopSize;
        return true;
    }

    bool isActive() const { return m_count != 0; }

    Pixel at(double x, double y) const
    {
        const double position = m_radial ? radialPosition(x, y) : m_axis[0] * (x - m_axis[2]) + m_axis[1] * (y - m_axis[3]);
        if (isnan(position))
            return {};
        usize index = 0;
        while (index < m_count && m_stops[index * kStopSize] <= position)
            ++index;
        const double* start = m_stops + (index ? index - 1 : 0) * kStopSize;
        const double* end = m_stops + (index < m_count ? index : m_count - 1) * kStopSize;
        const float delta = end[0] == start[0] ? 0 : static_cast<float>((position - start[0]) / (end[0] - start[0]));
        auto channel = [&](usize item) {
            const float from = static_cast<float>(start[item]);
            return from + (static_cast<float>(end[item]) - from) * delta;
        };
        const float alpha = channel(4);
        if (!(alpha > 0))
            return {};
        const float scale = 1 / alpha;
        return { channel(1) * scale, channel(2) * scale, channel(3) * scale, alpha };
    }

private:
    double radialPosition(double x, double y) const
    {
        const double* inverse = m_axis;
        const double r0 = m_axis[8], dx = m_axis[9], dy = m_axis[10], dr = m_axis[11];
        const double px = inverse[0] * x + inverse[2] * y + inverse[4] - m_axis[6];
        const double py = inverse[1] * x + inverse[3] * y + inverse[5] - m_axis[7];
        const double a = dx * dx + dy * dy - dr * dr;
        const double b = px * dx + py * dy + r0 * dr;
        const double c = px * px + py * py - r0 * r0;
        if (a == 0) {
            if (b == 0)
                return NAN;
            const double omega = c / (2 * b);
            return r0 + omega * dr >= 0 ? omega : NAN;
        }
        const double discriminant = b * b - a * c;
        if (discriminant < 0)
            return NAN;
        const double root = sqrt(discriminant);
        const double first = fmax((b + root) / a, (b - root) / a), second = fmin((b + root) / a, (b - root) / a);
        if (r0 + first * dr >= 0)
            return first;
        return r0 + second * dr >= 0 ? second : NAN;
    }

    const double* m_axis { nullptr };
    const double* m_stops { nullptr };
    usize m_count { 0 };
    bool m_radial { false };
};

Pixel solidPixel(u32 color, float opacity)
{
    return { static_cast<float>(color >> 24), static_cast<float>((color >> 16) & 0xff), static_cast<float>((color >> 8) & 0xff),
        static_cast<float>(color & 0xff) * kByteScale * opacity };
}

MH_ALWAYS_INLINE u32 loadPixel(const u8* source)
{
    u32 pixel;
    memcpy(&pixel, source, sizeof(pixel));
    return pixel;
}

MH_ALWAYS_INLINE void storePixel(u8* target, u32 pixel)
{
    memcpy(target, &pixel, sizeof(pixel));
}

MH_ALWAYS_INLINE u32 interpolate(u32 first, u32 second, u32 weight)
{
    const u32 inverse = 256 - weight;
    const u32 even = (((first & 0x00ff00ffu) * inverse + (second & 0x00ff00ffu) * weight + 0x00800080u) >> 8) & 0x00ff00ffu;
    const u32 odd = (((first >> 8) & 0x00ff00ffu) * inverse + ((second >> 8) & 0x00ff00ffu) * weight + 0x00800080u) & 0xff00ff00u;
    return even | odd;
}

struct Texel {
    u32 first;
    u32 second;
    float fraction;
};

class BitmapSampler {
public:
    BitmapSampler(const CanvasBitmap& source, bool smooth)
        : m_source(source)
        , m_smooth(smooth)
    {
    }

    Texel column(double x) const { return texel(x, m_source.width); }
    Texel row(double y) const { return texel(y, m_source.height); }

    MH_ALWAYS_INLINE bool sample(const Texel& column, const Texel& row, u32& packed, Pixel& pixel) const
    {
        const u8* top = m_source.pixels + static_cast<usize>(row.first) * m_source.width * 4;
        const u8* first = top + column.first * 4;
        if (!m_smooth || (column.fraction == 0 && row.fraction == 0)) {
            packed = loadPixel(first);
            if (first[3] == 255)
                return true;
            pixel = { static_cast<float>(first[0]), static_cast<float>(first[1]), static_cast<float>(first[2]), first[3] * kByteScale };
            return false;
        }
        const u8* bottom = m_source.pixels + static_cast<usize>(row.second) * m_source.width * 4;
        const u8* second = top + column.second * 4;
        const u8* third = bottom + column.first * 4;
        const u8* fourth = bottom + column.second * 4;
        if ((first[3] & second[3] & third[3] & fourth[3]) == 255) {
            const u32 horizontal = static_cast<u32>(column.fraction * 256 + 0.5f);
            packed = interpolate(interpolate(loadPixel(first), loadPixel(second), horizontal),
                interpolate(loadPixel(third), loadPixel(fourth), horizontal), static_cast<u32>(row.fraction * 256 + 0.5f));
            return true;
        }
        const float a = first[3] * kByteScale * (1 - column.fraction) * (1 - row.fraction);
        const float b = second[3] * kByteScale * column.fraction * (1 - row.fraction);
        const float c = third[3] * kByteScale * (1 - column.fraction) * row.fraction;
        const float d = fourth[3] * kByteScale * column.fraction * row.fraction;
        const float alpha = a + b + c + d;
        if (!(alpha > 0)) {
            pixel = {};
            return false;
        }
        const float scale = 1 / alpha;
        pixel = { (first[0] * a + second[0] * b + third[0] * c + fourth[0] * d) * scale,
            (first[1] * a + second[1] * b + third[1] * c + fourth[1] * d) * scale,
            (first[2] * a + second[2] * b + third[2] * c + fourth[2] * d) * scale, alpha };
        return false;
    }

private:
    MH_ALWAYS_INLINE Texel texel(double position, u32 size) const
    {
        const i32 limit = static_cast<i32>(size) - 1;
        if (!m_smooth) {
            const u32 nearest = static_cast<u32>(clamp(static_cast<i32>(position), limit));
            return { nearest, nearest, 0 };
        }
        const i32 next = static_cast<i32>(position + 0.5);
        return { static_cast<u32>(clamp(next - 1, limit)), static_cast<u32>(clamp(next, limit)), static_cast<float>(position + 0.5 - next) };
    }

    static MH_ALWAYS_INLINE i32 clamp(i32 value, i32 limit) { return value < 0 ? 0 : value > limit ? limit : value; }

    const CanvasBitmap& m_source;
    const bool m_smooth;
};

struct Axis {
    double scaleX;
    double scaleY;
    double offset;

    MH_ALWAYS_INLINE double at(double x, double y) const { return scaleX * x + scaleY * y + offset; }
};

struct Mapping {
    Axis horizontal;
    Axis vertical;
    Bounds bounds;

    bool initialize(const CanvasPlacement& placement)
    {
        const double* m = placement.matrix;
        const double determinant = m[0] * m[3] - m[1] * m[2];
        if (determinant == 0 || !isfinite(determinant))
            return false;
        for (u32 corner = 0; corner < 4; ++corner) {
            const double x = placement.x + (corner & 1 ? placement.width : 0), y = placement.y + (corner & 2 ? placement.height : 0);
            const double px = m[0] * x + m[2] * y + m[4], py = m[1] * x + m[3] * y + m[5];
            if (!isfinite(px) || !isfinite(py))
                return false;
            bounds.include(px, py);
        }
        horizontal = axis(m[3] / determinant, -m[2] / determinant, m, placement.x, placement.width);
        vertical = axis(-m[1] / determinant, m[0] / determinant, m, placement.y, placement.height);
        return true;
    }

private:
    static Axis axis(double scaleX, double scaleY, const double* matrix, double origin, double size)
    {
        return { scaleX / size, scaleY / size, (-scaleX * matrix[4] - scaleY * matrix[5] - origin) / size };
    }
};

template <typename Read> void paintMapped(const CanvasSurface& surface, const Mapping& mapping, ClipShapes& clips, Read&& read)
{
    ScanShape area(mapping.bounds);
    shadeRows(pixelRange(mapping.bounds, surface), static_cast<i32>(surface.width), area, clips, [&](i32 y, i32 first, i32 last) {
        u8* target = surface.pixels + (static_cast<usize>(y) * surface.width + static_cast<usize>(first)) * 4;
        for (i32 x = first; x < last; ++x, target += 4) {
            const double u = mapping.horizontal.at(x + 0.5, y + 0.5), v = mapping.vertical.at(x + 0.5, y + 0.5);
            if (u >= 0 && v >= 0 && u < 1 && v < 1)
                read(target, x, y, u, v);
        }
    });
}

}

bool paintCanvasShape(const CanvasSurface& surface, const CanvasPaint& paint, Span<const double> values)
{
    ScanShape shape;
    ClipShapes clips;
    Gradient gradient;
    usize offset = 0;
    if (!shape.read(values, offset) || !readClips(paint.clips, clips) || !gradient.read(paint.gradient))
        return false;
    const PixelRange range = pixelRange(shape.bounds(), surface);
    if (range.isEmpty())
        return false;
    const Pixel solid = solidPixel(paint.color, paint.opacity);
    const bool under = paint.operation == CanvasOperation::DestinationOver;
    const bool covers = !gradient.isActive() && !under && solid.alpha >= 1;
    const u8 bytes[] = { static_cast<u8>(paint.color >> 24), static_cast<u8>(paint.color >> 16), static_cast<u8>(paint.color >> 8), 255 };
    const u32 packed = loadPixel(bytes);
    shadeRows(range, static_cast<i32>(surface.width), shape, clips, [&](i32 y, i32 first, i32 last) {
        u8* target = surface.pixels + (static_cast<usize>(y) * surface.width + static_cast<usize>(first)) * 4;
        u8* end = target + static_cast<usize>(last - first) * 4;
        if (paint.operation == CanvasOperation::Clear)
            memset(target, 0, static_cast<usize>(end - target));
        if (paint.operation == CanvasOperation::Clear || paint.operation == CanvasOperation::Opaque) {
            for (; (surface.opaque || paint.operation == CanvasOperation::Opaque) && target < end; target += 4)
                target[3] = 255;
        } else if (covers) {
            for (; target < end; target += 4)
                storePixel(target, packed);
        } else if (gradient.isActive()) {
            for (i32 x = first; x < last; ++x, target += 4) {
                Pixel pixel = gradient.at(x + 0.5, y + 0.5);
                pixel.alpha *= paint.opacity;
                composite(target, under, surface.opaque, pixel);
            }
        } else {
            for (; target < end; target += 4)
                composite(target, under, surface.opaque, solid);
        }
    });
    return true;
}

bool paintCanvasImage(const CanvasSurface& surface, const CanvasPaint& paint, const CanvasBitmap& image, bool smooth, const CanvasPlacement& placement)
{
    Mapping mapping;
    ClipShapes clips;
    if (!mapping.initialize(placement) || !readClips(paint.clips, clips))
        return false;
    const BitmapSampler sampler(image, smooth);
    const bool under = paint.operation == CanvasOperation::DestinationOver;
    const bool covers = !under && paint.opacity >= 1;
    auto draw = [&](u8* target, const Texel& column, const Texel& row) {
        u32 packed = 0;
        Pixel pixel {};
        if (sampler.sample(column, row, packed, pixel)) {
            if (covers) {
                storePixel(target, packed);
                return;
            }
            pixel = { static_cast<float>(packed & 0xff), static_cast<float>((packed >> 8) & 0xff), static_cast<float>((packed >> 16) & 0xff), 1 };
        }
        pixel.alpha *= paint.opacity;
        composite(target, under, surface.opaque, pixel);
    };
    if (placement.matrix[1] != 0 || placement.matrix[2] != 0) {
        paintMapped(surface, mapping, clips, [&](u8* target, i32, i32, double u, double v) {
            const double x = placement.sourceX + u * placement.sourceWidth, y = placement.sourceY + v * placement.sourceHeight;
            if (x >= 0 && y >= 0 && x < image.width && y < image.height)
                draw(target, sampler.column(x), sampler.row(y));
        });
        return true;
    }
    const PixelRange range = pixelRange(mapping.bounds, surface);
    if (range.isEmpty())
        return false;
    Vector<Texel, Pool::Raster> columns;
    i32 start = range.right, end = range.left;
    for (i32 x = range.left; x < range.right; ++x) {
        const double u = mapping.horizontal.at(x + 0.5, 0), position = placement.sourceX + u * placement.sourceWidth;
        if (!(u >= 0 && u < 1 && position >= 0 && position < image.width))
            continue;
        start = min(start, x);
        end = x + 1;
        columns.push(sampler.column(position));
    }
    ScanShape area(mapping.bounds);
    shadeRows(range, static_cast<i32>(surface.width), area, clips, [&](i32 y, i32 first, i32 last) {
        const double v = mapping.vertical.at(0, y + 0.5), position = placement.sourceY + v * placement.sourceHeight;
        if (!(v >= 0 && v < 1 && position >= 0 && position < image.height))
            return;
        const Texel row = sampler.row(position);
        first = max(first, start);
        last = min(last, end);
        u8* target = surface.pixels + (static_cast<usize>(y) * surface.width + static_cast<usize>(first)) * 4;
        for (i32 x = first; x < last; ++x, target += 4)
            draw(target, columns[static_cast<usize>(x - start)], row);
    });
    return true;
}

bool paintCanvasMask(const CanvasSurface& surface, const CanvasPaint& paint, const CanvasBitmap& mask, const CanvasPlacement& placement)
{
    Mapping mapping;
    ClipShapes clips;
    Gradient gradient;
    if (!mapping.initialize(placement) || !readClips(paint.clips, clips) || !gradient.read(paint.gradient)
        || pixelRange(mapping.bounds, surface).isEmpty())
        return false;
    const Pixel solid = solidPixel(paint.color, paint.opacity);
    const bool under = paint.operation == CanvasOperation::DestinationOver;
    paintMapped(surface, mapping, clips, [&](u8* target, i32 x, i32 y, double u, double v) {
        const u32 column = min(static_cast<u32>(u * mask.width), mask.width - 1);
        const u32 row = min(static_cast<u32>(v * mask.height), mask.height - 1);
        const u8 coverage = mask.pixels[static_cast<usize>(row) * mask.width + column];
        if (!coverage)
            return;
        Pixel pixel = solid;
        if (gradient.isActive()) {
            pixel = gradient.at(x + 0.5, y + 0.5);
            pixel.alpha *= paint.opacity;
        }
        pixel.alpha *= coverage * kByteScale;
        composite(target, under, surface.opaque, pixel);
    });
    return true;
}

void resampleCanvasBitmap(const CanvasBitmap& source, bool smooth, bool flipped, u32 width, u32 height, u8* output)
{
    const BitmapSampler sampler(source, smooth);
    Vector<Texel, Pool::Raster> columns;
    columns.reserve(width);
    for (u32 x = 0; x < width; ++x)
        columns.push(sampler.column((x + 0.5) * source.width / width));
    for (u32 y = 0; y < height; ++y) {
        const Texel row = sampler.row((y + 0.5) * source.height / height);
        u8* target = output + static_cast<usize>(flipped ? height - 1 - y : y) * width * 4;
        for (const Texel& column : columns) {
            u32 packed = 0;
            Pixel pixel {};
            if (sampler.sample(column, row, packed, pixel)) {
                storePixel(target, packed);
            } else {
                target[0] = channelByte(pixel.red);
                target[1] = channelByte(pixel.green);
                target[2] = channelByte(pixel.blue);
                target[3] = channelByte(pixel.alpha * 255);
            }
            target += 4;
        }
    }
}

void unpackCanvasPixels(u32* pixels, usize count)
{
    u32 scales[256] {};
    for (u32 alpha = 1; alpha < 256; ++alpha)
        scales[alpha] = ((255u << 16) + alpha / 2) / alpha;
    for (usize index = 0; index < count; ++index) {
        const u32 pixel = pixels[index], alpha = pixel >> 24;
        if (alpha == 255) {
            pixels[index] = (pixel & 0xff00ff00u) | ((pixel >> 16) & 0xff) | ((pixel & 0xff) << 16);
            continue;
        }
        auto channel = [&](u32 shift) { return min(255u, (((pixel >> shift) & 0xff) * scales[alpha] + 0x8000u) >> 16); };
        pixels[index] = channel(16) | (channel(8) << 8) | (channel(0) << 16) | (alpha << 24);
    }
}

}
