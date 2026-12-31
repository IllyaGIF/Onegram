#include "paint/canvas_stroke.h"

#include <math.h>

namespace mh::paint {

namespace {

constexpr double kCoordinateLimit = 1e6;
constexpr double kArcTolerance = 1.0 / 16;
constexpr double kStraight = 1e-9;
constexpr u32 kMaximumArcSteps = 256;
constexpr usize kOutlineNumbersPerInput = 2;
constexpr usize kOutlineHeaderNumbers = 16;
constexpr usize kHeaderNumbers = 2;
constexpr usize kGrowthNumbers = 64;
constexpr double kPi = 3.14159265358979323846;

struct StrokePoint {
    double x;
    double y;

    MH_ALWAYS_INLINE StrokePoint operator+(const StrokePoint& other) const { return { x + other.x, y + other.y }; }
    MH_ALWAYS_INLINE StrokePoint operator-(const StrokePoint& other) const { return { x - other.x, y - other.y }; }
    MH_ALWAYS_INLINE StrokePoint operator*(double factor) const { return { x * factor, y * factor }; }
    bool operator==(const StrokePoint&) const = default;
};

MH_ALWAYS_INLINE double dot(const StrokePoint& a, const StrokePoint& b) { return a.x * b.x + a.y * b.y; }
MH_ALWAYS_INLINE double cross(const StrokePoint& a, const StrokePoint& b) { return a.x * b.y - a.y * b.x; }

struct StrokeSegment {
    StrokePoint start;
    StrokePoint direction;
    StrokePoint normal;
    double length;
    double turn;
    double along;
    StrokePoint joint;
};

class StrokeBuilder {
public:
    StrokeBuilder(const CanvasStroke& stroke, StrokeOutline& shape)
        : m_stroke(stroke)
        , m_half(min(stroke.width, kCoordinateLimit) / 2)
        , m_shape(shape)
    {
        const double* m = stroke.matrix;
        m_upright = m[1] == 0 && m[2] == 0;
        m_shape.clear();
        growOutline(kHeaderNumbers);
        *m_cursor++ = 0;
        *m_cursor++ = 0;
    }

    u32 completeOutline()
    {
        m_shape[0] = 0;
        m_shape[1] = m_polygons;
        m_shape.resize(static_cast<usize>(m_cursor - m_shape.data()));
        return m_polygons;
    }

    bool addPath(const double* points, usize count, bool closed)
    {
        m_segments.clear();
        m_segments.reserve(count + 1);
        StrokePoint previous { points[0], points[1] };
        if (!isDrawable(previous))
            return false;
        const StrokePoint origin = previous;
        for (usize index = 1; index < count; ++index) {
            const StrokePoint point { points[index * 2], points[index * 2 + 1] };
            if (!isDrawable(point))
                return false;
            addSegment(previous, point);
            previous = point;
        }
        if (closed)
            addSegment(previous, origin);
        if (m_segments.isEmpty())
            return true;
        if (closed && m_segments.size() > 1)
            strokeClosed();
        else
            strokeOpen(previous);
        return true;
    }

private:
    static bool isDrawable(const StrokePoint& point) { return fabs(point.x) <= kCoordinateLimit && fabs(point.y) <= kCoordinateLimit; }

    MH_ALWAYS_INLINE void addSegment(const StrokePoint& from, const StrokePoint& to)
    {
        const StrokePoint delta = to - from;
        const double square = dot(delta, delta);
        if (!(square > 0))
            return;
        const double length = sqrt(square);
        const StrokePoint direction = delta * (1 / length);
        m_segments.push({ from, direction, { -direction.y * m_half, direction.x * m_half }, length, 0, 0, {} });
    }

    void strokeClosed()
    {
        const usize count = m_segments.size();
        beginPolygon();
        for (usize index = 0; index < count; ++index) {
            const StrokeSegment& previous = m_segments[index ? index - 1 : count - 1];
            measureCorner(previous, m_segments[index]);
            corner(previous, m_segments[index], 1);
        }
        endPolygon();
        beginPolygon();
        for (usize index = count; index-- > 0;)
            corner(m_segments[index ? index - 1 : count - 1], m_segments[index], -1);
        endPolygon();
    }

    void strokeOpen(const StrokePoint& finish)
    {
        const usize count = m_segments.size();
        const StrokeSegment& first = m_segments[0];
        const StrokeSegment& last = m_segments[count - 1];
        beginPolygon();
        push(first.start + first.normal);
        for (usize index = 1; index < count; ++index) {
            measureCorner(m_segments[index - 1], m_segments[index]);
            corner(m_segments[index - 1], m_segments[index], 1);
        }
        cap(finish, last.normal, last.direction);
        for (usize index = count; index-- > 1;)
            corner(m_segments[index - 1], m_segments[index], -1);
        cap(first.start, first.normal * -1, first.direction * -1);
        endPolygon();
    }

    static MH_ALWAYS_INLINE void measureCorner(const StrokeSegment& previous, StrokeSegment& segment)
    {
        segment.turn = cross(previous.direction, segment.direction);
        segment.along = dot(previous.direction, segment.direction);
        segment.joint = (previous.normal + segment.normal) * (1 / (1 + segment.along));
    }

    MH_ALWAYS_INLINE void corner(const StrokeSegment& previous, const StrokeSegment& segment, double side)
    {
        const bool forward = side > 0;
        const StrokePoint point = segment.start;
        const StrokePoint from = (forward ? previous : segment).normal * side, to = (forward ? segment : previous).normal * side;
        const double turn = segment.turn * side, along = segment.along;
        if (fabs(turn) < kStraight && along > 0) {
            push(point + to);
            return;
        }
        const bool inner = turn > 0;
        const double spread = 1 + along;
        if (inner) {
            const double reach = m_half * fabs(turn);
            if (reach <= spread * previous.length && reach <= spread * segment.length) {
                push(point + segment.joint * side);
                return;
            }
            push(point + from);
            push(point);
            push(point + to);
            return;
        }
        if (m_stroke.join == StrokeJoin::Miter && m_stroke.miterLimit * m_stroke.miterLimit * spread >= 2) {
            push(point + segment.joint * side);
            return;
        }
        push(point + from);
        if (m_stroke.join == StrokeJoin::Round)
            arc(point, from, -fabs(atan2(turn, along)));
        push(point + to);
    }

    void cap(const StrokePoint& point, const StrokePoint& normal, const StrokePoint& direction)
    {
        push(point + normal);
        if (m_stroke.cap == StrokeCap::Square) {
            push(point + normal + direction * m_half);
            push(point - normal + direction * m_half);
        } else if (m_stroke.cap == StrokeCap::Round) {
            arc(point, normal, -kPi);
        }
        push(point - normal);
    }

    void arc(const StrokePoint& center, StrokePoint radius, double sweep)
    {
        const u32 steps = static_cast<u32>(ceil(fabs(sweep) / arcStep()));
        if (steps < 2)
            return;
        const double cosine = cos(sweep / steps), sine = sin(sweep / steps);
        for (u32 step = 1; step < steps; ++step) {
            radius = { radius.x * cosine - radius.y * sine, radius.x * sine + radius.y * cosine };
            push(center + radius);
        }
    }

    double arcStep()
    {
        if (m_arcStep > 0)
            return m_arcStep;
        const double* m = m_stroke.matrix;
        const double radius = m_half * sqrt(max(m[0] * m[0] + m[1] * m[1], m[2] * m[2] + m[3] * m[3]));
        const double turn = radius > kArcTolerance ? 2 * acos(1 - kArcTolerance / radius) : kPi / 2;
        m_arcStep = max(min(turn, kPi / 4), kPi / kMaximumArcSteps);
        return m_arcStep;
    }

    MH_ALWAYS_INLINE void push(const StrokePoint& point)
    {
        if (MH_UNLIKELY(m_limit - m_cursor < 2))
            growOutline(kGrowthNumbers);
        const double* m = m_stroke.matrix;
        if (MH_LIKELY(m_upright)) {
            m_cursor[0] = m[0] * point.x + m[4];
            m_cursor[1] = m[3] * point.y + m[5];
        } else {
            m_cursor[0] = m[0] * point.x + m[2] * point.y + m[4];
            m_cursor[1] = m[1] * point.x + m[3] * point.y + m[5];
        }
        m_cursor += 2;
    }

    MH_NOINLINE void growOutline(usize numbers)
    {
        const usize used = m_cursor ? static_cast<usize>(m_cursor - m_shape.data()) : 0;
        m_shape.resize(used);
        m_shape.appendUninitialized(max(numbers, m_shape.capacity() - used));
        m_cursor = m_shape.data() + used;
        m_limit = m_shape.data() + m_shape.size();
    }

    void beginPolygon()
    {
        if (m_cursor == m_limit)
            growOutline(kGrowthNumbers);
        m_start = static_cast<usize>(m_cursor++ - m_shape.data());
    }

    void endPolygon()
    {
        const usize end = static_cast<usize>(m_cursor - m_shape.data());
        m_shape[m_start] = static_cast<double>((end - m_start - 1) / 2);
        ++m_polygons;
    }

    const CanvasStroke& m_stroke;
    const double m_half;
    double m_arcStep { 0 };
    double* m_cursor { nullptr };
    double* m_limit { nullptr };
    u32 m_polygons { 0 };
    bool m_upright { false };
    StrokeOutline& m_shape;
    usize m_start { 0 };
    Vector<StrokeSegment, Pool::Raster> m_segments;
};

}

bool strokeCanvasPaths(const CanvasStroke& stroke, Span<const double> paths, StrokeOutline& shape)
{
    shape.reserve(paths.size() * kOutlineNumbersPerInput + kOutlineHeaderNumbers);
    StrokeBuilder builder(stroke, shape);
    for (usize offset = 0; offset < paths.size();) {
        if (paths.size() - offset < 2)
            return false;
        const bool closed = paths[offset] != 0;
        const double count = paths[offset + 1];
        offset += 2;
        if (!(count >= 2) || count != floor(count) || count > static_cast<double>((paths.size() - offset) / 2))
            return false;
        const usize points = static_cast<usize>(count);
        if (!builder.addPath(paths.data() + offset, points, closed))
            return false;
        offset += points * 2;
    }
    return builder.completeOutline() > 0;
}

}
