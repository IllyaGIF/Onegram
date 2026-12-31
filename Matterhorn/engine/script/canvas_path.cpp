#include "script/canvas_path.h"

#include "css/path_data.h"

#include <math.h>
#include <string.h>

namespace mh::script {

namespace {

constexpr double kPi = 3.14159265358979323846;
constexpr u32 kMaximumDashPieces = 32768;
constexpr usize kMaximumStrokeNumbers = (2u << 20) / sizeof(double);
constexpr u32 kRoundDotSides = 24;
constexpr u8 kVerbNumbers[] = { 0, 2, 2, 4, 6, 0, 8, 14, 11 };
constexpr usize kMostVerbNumbers = 14;
constexpr usize kEllipseMatrix = 8;
constexpr usize kTangentArcMatrix = 5;
constexpr double kIdentity[] = { 1, 0, 0, 1, 0, 0 };
static_assert(sizeof(kVerbNumbers) == static_cast<usize>(CanvasPath::Verb::Count));

struct Point {
    double x;
    double y;

    bool operator==(const Point& other) const { return x == other.x && y == other.y; }
};

Point mapPoint(const double* m, double x, double y)
{
    return { m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5] };
}

void prependTransform(const double* m, double* n)
{
    const double product[6] = { m[0] * n[0] + m[2] * n[1], m[1] * n[0] + m[3] * n[1], m[0] * n[2] + m[2] * n[3], m[1] * n[2] + m[3] * n[3],
        m[0] * n[4] + m[2] * n[5] + m[4], m[1] * n[4] + m[3] * n[5] + m[5] };
    memcpy(n, product, sizeof(product));
}

struct DashRun {
    usize start { 0 };
    usize count { 0 };
    bool closed { false };
    bool startsAtOrigin { false };
    bool endsAtOrigin { false };
    bool directed { false };
    Point tangent { 0, 0 };
};

struct DashedPath {
    Vector<Point, Pool::Raster> points;
    Vector<DashRun, Pool::Raster> runs;

    void append(Point point)
    {
        points.push(point);
        ++runs.last().count;
    }
};

void joinDashesAtOrigin(DashedPath& output, usize firstRun)
{
    if (output.runs.size() <= firstRun)
        return;
    DashRun& first = output.runs[firstRun];
    DashRun& last = output.runs.last();
    if (first.count < 2 || last.count < 2 || !first.startsAtOrigin || !last.endsAtOrigin)
        return;
    if (&first == &last) {
        output.points.pop();
        --first.count;
        first.closed = true;
        return;
    }
    const usize start = first.start;
    const usize count = first.count;
    for (usize index = 1; index < count; ++index)
        output.append(Point(output.points[start + index]));
    output.runs.remove(firstRun);
}

double dashCycle(const CanvasPath::Stroke& stroke)
{
    double cycle = 0;
    for (double length : stroke.dash)
        cycle += length;
    return cycle > 0 && isfinite(cycle) ? cycle : 0;
}

void appendDashed(Span<const double> points, bool closed, const CanvasPath::Stroke& stroke, double cycle, DashedPath& output)
{
    const auto& dash = stroke.dash;
    const usize count = points.size() / 2;
    const auto pointAt = [&](usize index) { return Point { points[index * 2], points[index * 2 + 1] }; };
    double phase = fmod(stroke.dashOffset, cycle);
    if (phase < 0)
        phase += cycle;
    usize index = 0;
    while (index < dash.size() && phase > 0 && phase >= dash[index])
        phase -= dash[index++];
    if (index == dash.size()) {
        index = 0;
        phase = 0;
    }
    double remaining = dash[index] - phase;
    bool drawing = false;
    const usize firstRun = output.runs.size();
    const auto start = [&](Point at, bool atOrigin) {
        if (drawing)
            return;
        DashRun run;
        run.start = output.points.size();
        run.startsAtOrigin = atOrigin;
        output.runs.push(run);
        output.append(at);
        drawing = true;
    };
    const auto advance = [&] {
        if (index % 2 == 0)
            drawing = false;
        index = (index + 1) % dash.size();
        remaining = dash[index];
    };
    const usize segments = count - (closed ? 0 : 1);
    u32 pieces = 0;
    for (usize edge = 0; edge < segments && pieces < kMaximumDashPieces; ++edge) {
        const Point from = pointAt(edge);
        const Point to = pointAt((edge + 1) % count);
        const double dx = to.x - from.x, dy = to.y - from.y;
        const double length = hypot(dx, dy);
        const auto along = [&](double distance) {
            if (distance == 0)
                return from;
            if (distance == length)
                return to;
            return Point { from.x + dx * (distance / length), from.y + dy * (distance / length) };
        };
        double distance = 0;
        while (distance < length && pieces++ < kMaximumDashPieces) {
            const bool atOrigin = !edge && distance == 0;
            if (remaining == 0) {
                if (index % 2 == 0) {
                    start(along(distance), atOrigin);
                    output.runs.last().tangent = { dx / length, dy / length };
                    output.runs.last().directed = true;
                }
                advance();
                continue;
            }
            const double step = fmin(remaining, length - distance);
            const double next = step == length - distance ? length : distance + step;
            if (next == distance) {
                advance();
                continue;
            }
            if (index % 2 == 0) {
                start(along(distance), atOrigin);
                output.append(along(next));
                output.runs.last().endsAtOrigin = closed && edge + 1 == segments && next == length;
            }
            distance = next;
            remaining = fmax(0, remaining - step);
        }
    }
    if (closed)
        joinDashesAtOrigin(output, firstRun);
}

void outlineLines(const paint::CanvasStroke& pen, const CanvasPath::Shape& lines, CanvasPath::Shape& output)
{
    if (!lines.isEmpty() && lines.size() <= kMaximumStrokeNumbers
        && !paint::strokeCanvasPaths(pen, Span<const double>(lines.data(), lines.size()), output))
        output.clear();
    if (output.size() >= 2)
        return;
    output.clear();
    output.push(0);
    output.push(0);
}

void appendDot(const DashRun& run, Point center, const paint::CanvasStroke& pen, CanvasPath::Shape& output)
{
    const bool square = pen.cap == paint::StrokeCap::Square;
    const u32 sides = square ? 4 : kRoundDotSides;
    const double radius = square ? pen.width / 2 * sqrt(2.0) : pen.width / 2;
    const double rotation = square ? atan2(run.tangent.y, run.tangent.x) + kPi / 4 : 0;
    const double* m = pen.matrix;
    output.push(sides);
    for (u32 index = 0; index < sides; ++index) {
        const double angle = rotation - index * 2 * kPi / sides;
        const double x = center.x + radius * cos(angle), y = center.y + radius * sin(angle);
        output.push(m[0] * x + m[2] * y + m[4]);
        output.push(m[1] * x + m[3] * y + m[5]);
    }
    output[1] += 1;
}

}

class CanvasPath::PenSpace {
public:
    PenSpace(const Stroke& stroke, double determinant)
        : m_matrix(stroke.pen.matrix)
        , m_determinant(determinant)
        , m_inverse(1 / determinant)
        , m_transformed(stroke.transformed)
    {
        int exponent;
        m_invertsExactly = fabs(frexp(determinant, &exponent)) == 0.5 && isfinite(m_inverse);
    }

    Point map(const double* source) const
    {
        if (!m_transformed)
            return { source[0], source[1] };
        const double* m = m_matrix;
        const double x = source[0] - m[4], y = source[1] - m[5];
        const Point scaled { m[3] * x - m[2] * y, m[0] * y - m[1] * x };
        if (m_invertsExactly)
            return { scaled.x * m_inverse, scaled.y * m_inverse };
        return { scaled.x / m_determinant, scaled.y / m_determinant };
    }

private:
    const double* const m_matrix;
    const double m_determinant;
    const double m_inverse;
    const bool m_transformed;
    bool m_invertsExactly;
};

js::ClassId CanvasPath::registerClass(js::Runtime* runtime)
{
    js::ClassDefinition definition;
    definition.name = "CanvasPath";
    definition.finalize = [](js::Runtime*, void* opaque) {
        auto* path = static_cast<CanvasPath*>(opaque);
        destroyAt(path);
        memory::deallocate(Pool::Script, path, sizeof(CanvasPath));
    };
    return js::newClass(runtime, definition);
}

js::Value CanvasPath::create(js::Context* context, js::ClassId id)
{
    js::Value object = js::newObjectOfClass(context, js::kNull, id);
    if (!js::isException(object))
        js::setOpaque(object, constructAt<CanvasPath>(memory::allocate(Pool::Script, sizeof(CanvasPath))));
    return object;
}

CanvasPath* CanvasPath::from(js::Value object, js::ClassId id)
{
    return static_cast<CanvasPath*>(js::opaque(object, id));
}

void CanvasPath::begin()
{
    m_subpaths.push(Subpath { m_points.size(), 0, false });
}

void CanvasPath::continueSubpath()
{
    if (!m_subpaths.isEmpty() && !m_subpaths.last().closed)
        return;
    const bool continues = !m_subpaths.isEmpty() && m_subpaths.last().count;
    const usize origin = continues ? m_subpaths.last().start : 0;
    begin();
    if (continues)
        addPoint(double(m_points[origin]), double(m_points[origin + 1]));
}

void CanvasPath::addPoint(double x, double y)
{
    m_points.push(x);
    m_points.push(y);
    ++m_subpaths.last().count;
}

void CanvasPath::addCurve(const double* controls, int count)
{
    continueSubpath();
    if (!m_subpaths.last().count)
        addPoint(controls[0], controls[1]);
    Point curve[4];
    curve[0] = { m_points[m_points.size() - 2], m_points[m_points.size() - 1] };
    double length = 0;
    for (int index = 1; index <= count; ++index) {
        curve[index] = { controls[index * 2 - 2], controls[index * 2 - 1] };
        length += hypot(curve[index].x - curve[index - 1].x, curve[index].y - curve[index - 1].y);
    }
    const int steps = static_cast<int>(fmin(128, fmax(8, ceil(sqrt(length) * 2))));
    for (int step = 1; step <= steps; ++step) {
        const double t = static_cast<double>(step) / steps;
        Point values[4] { curve[0], curve[1], curve[2], curve[3] };
        for (int remaining = count; remaining > 0; --remaining) {
            for (int edge = 0; edge < remaining; ++edge) {
                values[edge].x = values[edge].x * (1 - t) + values[edge + 1].x * t;
                values[edge].y = values[edge].y * (1 - t) + values[edge + 1].y * t;
            }
        }
        addPoint(values[0].x, values[0].y);
    }
}

void CanvasPath::addEllipse(const Ellipse& ellipse, const double* matrix)
{
    constexpr double kTurn = kPi * 2;
    if (!isfinite(ellipse.x + ellipse.y + ellipse.radiusX + ellipse.radiusY + ellipse.rotation + ellipse.start + ellipse.end))
        return;
    double delta = ellipse.end - ellipse.start;
    if ((!ellipse.reverse && delta >= kTurn) || (ellipse.reverse && delta <= -kTurn))
        delta = ellipse.reverse ? -kTurn : kTurn;
    else if (ellipse.reverse && delta > 0)
        delta = fmod(delta, kTurn) - kTurn;
    else if (!ellipse.reverse && delta < 0)
        delta = fmod(delta, kTurn) + kTurn;
    const double rotationCosine = cos(ellipse.rotation), rotationSine = sin(ellipse.rotation);
    const Point center { matrix[0] * ellipse.x + matrix[2] * ellipse.y + matrix[4], matrix[1] * ellipse.x + matrix[3] * ellipse.y + matrix[5] };
    const Point major { ellipse.radiusX * (matrix[0] * rotationCosine + matrix[2] * rotationSine),
        ellipse.radiusX * (matrix[1] * rotationCosine + matrix[3] * rotationSine) };
    const Point minor { ellipse.radiusY * (matrix[2] * rotationCosine - matrix[0] * rotationSine),
        ellipse.radiusY * (matrix[3] * rotationCosine - matrix[1] * rotationSine) };
    if (!isfinite(center.x + center.y + major.x + major.y + minor.x + minor.y))
        return;
    const double scale = fmax(fabs(matrix[0]) + fabs(matrix[2]), fabs(matrix[1]) + fabs(matrix[3]));
    const double wantedSteps = ceil(fabs(delta) * sqrt(fmax(ellipse.radiusX, ellipse.radiusY) * scale + 1));
    const int steps = static_cast<int>(fmin(256, fmax(1, wantedSteps)));
    const double start = ellipse.start;
    continueSubpath();
    const double turnCosine = cos(delta / steps), turnSine = sin(delta / steps);
    double cosine = cos(start), sine = sin(start);
    for (int step = 0; step <= steps; ++step) {
        if (step == steps) {
            cosine = cos(start + delta);
            sine = sin(start + delta);
        }
        addPoint(center.x + cosine * major.x + sine * minor.x, center.y + cosine * major.y + sine * minor.y);
        const double nextCosine = cosine * turnCosine - sine * turnSine;
        sine = sine * turnCosine + cosine * turnSine;
        cosine = nextCosine;
    }
}

void CanvasPath::addTangentArc(const double* numbers)
{
    constexpr double kStraightSine = 1e-9;
    const double* m = numbers + kTangentArcMatrix;
    const double radius = numbers[4], determinant = m[0] * m[3] - m[1] * m[2];
    const Point corner = mapPoint(m, numbers[0], numbers[1]);
    continueSubpath();
    if (!m_subpaths.last().count || determinant == 0) {
        addPoint(corner.x, corner.y);
        return;
    }
    const double lastX = m_points[m_points.size() - 2] - corner.x, lastY = m_points[m_points.size() - 1] - corner.y;
    Point from { (m[3] * lastX - m[2] * lastY) / determinant, (m[0] * lastY - m[1] * lastX) / determinant };
    Point to { numbers[2] - numbers[0], numbers[3] - numbers[1] };
    const double fromLength = hypot(from.x, from.y), toLength = hypot(to.x, to.y);
    const double sine = (from.x * to.y - from.y * to.x) / (fromLength * toLength);
    if (!(radius > 0) || !(fabs(sine) > kStraightSine)) {
        addPoint(corner.x, corner.y);
        return;
    }
    const double cosine = (from.x * to.x + from.y * to.y) / (fromLength * toLength);
    const double reach = radius * (1 + cosine) / fabs(sine), side = sine > 0 ? radius : -radius;
    from = { from.x / fromLength, from.y / fromLength };
    to = { to.x / toLength, to.y / toLength };
    const Point center { from.x * reach - from.y * side, from.y * reach + from.x * side };
    addEllipse({ numbers[0] + center.x, numbers[1] + center.y, radius, radius, 0, atan2(from.y * reach - center.y, from.x * reach - center.x),
        atan2(to.y * reach - center.y, to.x * reach - center.x), sine > 0 }, m);
}

void CanvasPath::addRectangle(const double* corners)
{
    begin();
    for (int corner = 0; corner < 4; ++corner)
        addPoint(corners[corner * 2], corners[corner * 2 + 1]);
    m_subpaths.last().closed = true;
}

bool CanvasPath::preservesCircles(const double* m)
{
    return (m[0] == m[3] && m[1] == -m[2]) || (m[0] == -m[3] && m[1] == m[2]);
}

const double* CanvasPath::singleRectangle(Span<const double> commands)
{
    const usize count = 2 + kVerbNumbers[static_cast<usize>(Verb::Rectangle)];
    const bool matches = commands.size() == count && commands[0] == static_cast<double>(Verb::Reset) && commands[1] == static_cast<double>(Verb::Rectangle);
    return matches ? commands.data() + 2 : nullptr;
}

const double* CanvasPath::singleLine(Span<const double> commands)
{
    const usize pointNumbers = kVerbNumbers[static_cast<usize>(Verb::Move)];
    const bool matches = commands.size() == 3 + pointNumbers * 2 && commands[0] == static_cast<double>(Verb::Reset)
        && commands[1] == static_cast<double>(Verb::Move) && commands[2 + pointNumbers] == static_cast<double>(Verb::Line);
    return matches ? commands.data() + 1 : nullptr;
}

bool CanvasPath::singleCircle(Span<const double> commands, Circle& circle)
{
    const usize count = 2 + kVerbNumbers[static_cast<usize>(Verb::Ellipse)];
    const bool closed = commands.size() == count + 1 && commands[count] == static_cast<double>(Verb::Close);
    if ((commands.size() != count && !closed) || commands[0] != static_cast<double>(Verb::Reset) || commands[1] != static_cast<double>(Verb::Ellipse))
        return false;
    const double* ellipse = commands.data() + 2;
    const double* m = ellipse + 8;
    const double turn = ellipse[7] != 0 ? ellipse[5] - ellipse[6] : ellipse[6] - ellipse[5];
    if (!(ellipse[2] > 0) || ellipse[2] != ellipse[3] || !(turn >= kPi * 2) || !preservesCircles(m))
        return false;
    circle = { m[0] * ellipse[0] + m[2] * ellipse[1] + m[4], m[1] * ellipse[0] + m[3] * ellipse[1] + m[5], ellipse[2] * hypot(m[0], m[1]) };
    return isfinite(circle.x + circle.y + circle.radius);
}

bool CanvasPath::extent(Span<const double> commands, Extent& output)
{
    output = { HUGE_VAL, HUGE_VAL, -HUGE_VAL, -HUGE_VAL };
    const auto include = [&](double x, double y, double reachX, double reachY) {
        output.left = fmin(output.left, x - reachX);
        output.top = fmin(output.top, y - reachY);
        output.right = fmax(output.right, x + reachX);
        output.bottom = fmax(output.bottom, y + reachY);
    };
    for (usize offset = 0; offset < commands.size();) {
        const Verb verb = static_cast<Verb>(commands[offset++]);
        const double* numbers = commands.data() + offset;
        const usize count = kVerbNumbers[static_cast<usize>(verb)];
        offset += count;
        if (verb == Verb::Ellipse) {
            const double* m = numbers + 8;
            const double radius = fmax(numbers[2], numbers[3]);
            include(m[0] * numbers[0] + m[2] * numbers[1] + m[4], m[1] * numbers[0] + m[3] * numbers[1] + m[5],
                radius * (fabs(m[0]) + fabs(m[2])), radius * (fabs(m[1]) + fabs(m[3])));
            continue;
        }
        for (usize index = 0; index < (verb == Verb::TangentArc ? 4 : count); index += 2) {
            const Point point = verb == Verb::TangentArc ? mapPoint(numbers + kTangentArcMatrix, numbers[index], numbers[index + 1])
                                                         : Point { numbers[index], numbers[index + 1] };
            include(point.x, point.y, 0, 0);
        }
    }
    return isfinite(output.left + output.top + output.right + output.bottom);
}

usize CanvasPath::append(Span<const double> commands)
{
    usize start = 0;
    usize offset = 0;
    while (offset < commands.size()) {
        const double code = commands[offset];
        if (!(code >= 0 && code < static_cast<double>(Verb::Count)))
            break;
        const Verb verb = static_cast<Verb>(code);
        const usize count = kVerbNumbers[static_cast<usize>(verb)];
        if (verb == Verb::Reset) {
            m_commands.clear();
            m_flattened = 0;
            start = offset;
        }
        if (count >= commands.size() - offset)
            break;
        offset += count + 1;
    }
    m_commands.append(commands.data() + start, offset - start);
    return offset;
}

void CanvasPath::record(Verb verb, const double* numbers)
{
    m_commands.push(static_cast<double>(verb));
    m_commands.append(numbers, kVerbNumbers[static_cast<usize>(verb)]);
}

void CanvasPath::recordSubpathStart(Verb first, const double* numbers)
{
    if (first == Verb::Ellipse) {
        const double cosine = cos(numbers[5]) * numbers[2], sine = sin(numbers[5]) * numbers[3];
        const double rotationCosine = cos(numbers[4]), rotationSine = sin(numbers[4]);
        const Point start = mapPoint(numbers + kEllipseMatrix, numbers[0] + cosine * rotationCosine - sine * rotationSine,
            numbers[1] + cosine * rotationSine + sine * rotationCosine);
        record(Verb::Move, &start.x);
    } else if (first == Verb::TangentArc) {
        const Point start = mapPoint(numbers + kTangentArcMatrix, numbers[0], numbers[1]);
        record(Verb::Move, &start.x);
    } else if (first == Verb::Line || first == Verb::Quadratic || first == Verb::Cubic) {
        record(Verb::Move, numbers);
    }
}

void CanvasPath::append(const CanvasPath& path, const double* matrix)
{
    const usize size = path.m_commands.size();
    bool continues = m_commands.size() > 1;
    for (usize offset = 0; offset < size;) {
        const Verb verb = static_cast<Verb>(path.m_commands[offset++]);
        const usize count = kVerbNumbers[static_cast<usize>(verb)];
        double numbers[kMostVerbNumbers];
        for (usize index = 0; index < count; ++index)
            numbers[index] = path.m_commands[offset + index];
        offset += count;
        if (verb == Verb::Reset || (continues && verb == Verb::Close))
            continue;
        if (verb == Verb::Ellipse) {
            prependTransform(matrix, numbers + kEllipseMatrix);
        } else if (verb == Verb::TangentArc) {
            prependTransform(matrix, numbers + kTangentArcMatrix);
        } else {
            for (usize index = 0; index < count; index += 2) {
                const Point point = mapPoint(matrix, numbers[index], numbers[index + 1]);
                numbers[index] = point.x;
                numbers[index + 1] = point.y;
            }
        }
        if (continues)
            recordSubpathStart(verb, numbers);
        continues = false;
        record(verb, numbers);
    }
}

void CanvasPath::recordArc(const float* values, double fromX, double fromY)
{
    double radiusX = fabs(values[0]), radiusY = fabs(values[1]);
    const double toX = values[5], toY = values[6];
    if (fromX == toX && fromY == toY)
        return;
    if (!(radiusX > 0) || !(radiusY > 0)) {
        const double end[] = { toX, toY };
        record(Verb::Line, end);
        return;
    }
    const bool large = values[3] != 0, sweep = values[4] != 0;
    const double rotation = values[2] * kPi / 180, cosine = cos(rotation), sine = sin(rotation);
    const double halfX = (fromX - toX) / 2, halfY = (fromY - toY) / 2;
    const double px = cosine * halfX + sine * halfY, py = cosine * halfY - sine * halfX;
    const double overflow = sqrt(px * px / (radiusX * radiusX) + py * py / (radiusY * radiusY));
    if (overflow > 1) {
        radiusX *= overflow;
        radiusY *= overflow;
    }
    const double weight = radiusX * radiusX * py * py + radiusY * radiusY * px * px;
    const double scale = sqrt(fmax(0, radiusX * radiusX * radiusY * radiusY / weight - 1)) * (large == sweep ? -1 : 1);
    const double cx = scale * radiusX * py / radiusY, cy = -scale * radiusY * px / radiusX;
    double ellipse[kMostVerbNumbers] = { cosine * cx - sine * cy + (fromX + toX) / 2, sine * cx + cosine * cy + (fromY + toY) / 2, radiusX, radiusY, rotation,
        atan2((py - cy) / radiusY, (px - cx) / radiusX), atan2((-py - cy) / radiusY, (-px - cx) / radiusX), sweep ? 0.0 : 1.0 };
    memcpy(ellipse + kEllipseMatrix, kIdentity, sizeof(kIdentity));
    record(Verb::Ellipse, ellipse);
}

void CanvasPath::append(StringView pathData)
{
    css::PathDataParser parser(pathData);
    css::PathSegment segment;
    Point current { 0, 0 }, start { 0, 0 };
    while (parser.next(segment)) {
        double numbers[6];
        for (usize index = 0; index < 6; ++index)
            numbers[index] = segment.values[index];
        switch (segment.command) {
        case css::PathCommand::MoveTo:
            record(Verb::Move, numbers);
            current = start = { numbers[0], numbers[1] };
            break;
        case css::PathCommand::LineTo:
            record(Verb::Line, numbers);
            current = { numbers[0], numbers[1] };
            break;
        case css::PathCommand::QuadTo:
            record(Verb::Quadratic, numbers);
            current = { numbers[2], numbers[3] };
            break;
        case css::PathCommand::CubicTo:
            record(Verb::Cubic, numbers);
            current = { numbers[4], numbers[5] };
            break;
        case css::PathCommand::ArcTo:
            recordArc(segment.values, current.x, current.y);
            current = { segment.values[5], segment.values[6] };
            break;
        case css::PathCommand::Close:
            record(Verb::Close, numbers);
            current = start;
            break;
        }
    }
}

void CanvasPath::assign(Span<const double> commands)
{
    m_points.clear();
    m_subpaths.clear();
    m_commands.clear();
    m_flattened = 0;
    run(commands);
}

void CanvasPath::flatten()
{
    if (m_flattened == m_commands.size())
        return;
    run({ m_commands.data() + m_flattened, m_commands.size() - m_flattened });
    m_flattened = m_commands.size();
}

void CanvasPath::run(Span<const double> commands)
{
    for (usize offset = 0; offset < commands.size();) {
        const Verb verb = static_cast<Verb>(commands[offset++]);
        const usize count = kVerbNumbers[static_cast<usize>(verb)];
        const double* numbers = commands.data() + offset;
        offset += count;
        if (verb == Verb::Ellipse) {
            addEllipse({ numbers[0], numbers[1], numbers[2], numbers[3], numbers[4], numbers[5], numbers[6], numbers[7] != 0 }, numbers + 8);
            continue;
        }
        bool drawable = true;
        for (usize index = 0; index < count; ++index)
            drawable = drawable && isfinite(numbers[index]);
        if (!drawable)
            continue;
        if (verb == Verb::TangentArc) {
            addTangentArc(numbers);
            continue;
        }
        switch (verb) {
        case Verb::Reset:
            m_points.clear();
            m_subpaths.clear();
            break;
        case Verb::Move:
            begin();
            addPoint(numbers[0], numbers[1]);
            break;
        case Verb::Line:
            continueSubpath();
            addPoint(numbers[0], numbers[1]);
            break;
        case Verb::Quadratic:
        case Verb::Cubic:
            addCurve(numbers, static_cast<int>(count / 2));
            break;
        case Verb::Close:
            if (!m_subpaths.isEmpty() && m_subpaths.last().count)
                m_subpaths.last().closed = true;
            break;
        case Verb::Rectangle:
            addRectangle(numbers);
            break;
        default:
            break;
        }
    }
}

void CanvasPath::pack(Rule rule, Shape& output)
{
    flatten();
    output.clear();
    output.reserve(2 + m_subpaths.size() + m_points.size());
    output.push(static_cast<double>(rule));
    output.push(static_cast<double>(m_subpaths.size()));
    for (const Subpath& subpath : m_subpaths) {
        output.push(static_cast<double>(subpath.count));
        output.append(m_points.data() + subpath.start, subpath.count * 2);
    }
}

void CanvasPath::appendLines(const PenSpace& space, Shape& lines) const
{
    lines.reserve(m_points.size() + m_subpaths.size() * 2);
    for (const Subpath& subpath : m_subpaths) {
        const usize header = lines.size();
        double* const first = lines.appendUninitialized(2 + subpath.count * 2) + 2;
        double* end = first;
        for (usize index = 0; index < subpath.count; ++index) {
            const Point point = space.map(m_points.data() + subpath.start + index * 2);
            if (!isfinite(point.x) || !isfinite(point.y))
                break;
            if (end != first && end[-2] == point.x && end[-1] == point.y)
                continue;
            *end++ = point.x;
            *end++ = point.y;
        }
        if (subpath.closed && end - first > 2 && first[0] == end[-2] && first[1] == end[-1])
            end -= 2;
        const usize count = static_cast<usize>(end - first) / 2;
        first[-2] = subpath.closed ? 1 : 0;
        first[-1] = static_cast<double>(count);
        lines.resize(count > 1 ? header + 2 + count * 2 : header);
    }
}

void CanvasPath::packStroke(const Stroke& stroke, Shape& output)
{
    flatten();
    const double* m = stroke.pen.matrix;
    const double determinant = m[0] * m[3] - m[1] * m[2];
    output.clear();
    if (determinant && isfinite(determinant)) {
        Shape lines;
        appendLines(PenSpace(stroke, determinant), lines);
        const double cycle = dashCycle(stroke);
        if (!cycle) {
            outlineLines(stroke.pen, lines, output);
            return;
        }
        DashedPath dashed;
        for (usize offset = 0; offset < lines.size();) {
            const bool closed = lines[offset] != 0;
            const usize numbers = static_cast<usize>(lines[offset + 1]) * 2;
            appendDashed({ lines.data() + offset + 2, numbers }, closed, stroke, cycle, dashed);
            offset += 2 + numbers;
        }
        lines.clear();
        lines.reserve(dashed.points.size() * 2 + dashed.runs.size() * 2);
        for (const DashRun& run : dashed.runs) {
            if (run.count < 2)
                continue;
            lines.push(run.closed ? 1 : 0);
            lines.push(static_cast<double>(run.count));
            for (usize index = 0; index < run.count; ++index) {
                lines.push(dashed.points[run.start + index].x);
                lines.push(dashed.points[run.start + index].y);
            }
        }
        outlineLines(stroke.pen, lines, output);
        for (const DashRun& run : dashed.runs) {
            if (run.count == 1 && run.directed && stroke.pen.cap != paint::StrokeCap::Butt)
                appendDot(run, dashed.points[run.start], stroke.pen, output);
        }
        return;
    }
    output.push(0);
    output.push(0);
}

}
