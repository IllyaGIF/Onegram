#include "paint/canvas_raster.h"

#include <math.h>
#include <stdlib.h>
#include <string.h>

#if defined(__ARM_NEON__) || defined(__ARM_NEON)
#include <arm_neon.h>
#endif

namespace mh::paint {

namespace {

constexpr float kByteScale = 1.0f / 255;
constexpr usize kGradientHeaders[] = { 5, 13, 10 };
constexpr float kTurnsPerRadian = 0.15915494309189535f;
constexpr usize kStopSize = 5;
constexpr i32 kGridBits = 8;
constexpr i32 kGrid = 1 << kGridBits;
constexpr double kGridLimit = 1e12;
constexpr double kFarthestEdge = 1 << 29;
constexpr u8 kFullCoverage = 255;

enum class FillRule : u8 {
    NonZero,
    EvenOdd,
    Rectangle,
    Count,
};

struct RowSpan {
    i32 start;
    i32 end;
    u8 coverage;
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
        left = min(left, x);
        top = min(top, y);
        right = max(right, x);
        bottom = max(bottom, y);
    }
};

MH_ALWAYS_INLINE i32 pixelBoundary(double value, i32 lowest, i32 highest)
{
    const double boundary = value - 0.5;
    if (!(boundary > lowest))
        return lowest;
    if (boundary >= highest)
        return highest;
    const i32 whole = static_cast<i32>(boundary);
    return whole < boundary ? whole + 1 : whole;
}

PixelRange pixelRange(const Bounds& bounds, const PixelRange& area)
{
    return { pixelBoundary(bounds.left, area.left, area.right), pixelBoundary(bounds.top, area.top, area.bottom),
        pixelBoundary(bounds.right, area.left, area.right), pixelBoundary(bounds.bottom, area.top, area.bottom) };
}

PixelRange intersection(const PixelRange& first, const PixelRange& second)
{
    return { max(first.left, second.left), max(first.top, second.top), min(first.right, second.right), min(first.bottom, second.bottom) };
}

bool readCount(double value, usize limit, usize& count)
{
    if (!(value >= 0) || value > static_cast<double>(limit) || value != floor(value))
        return false;
    count = static_cast<usize>(value);
    return true;
}

PixelRange surfaceRange(const CanvasSurface& surface)
{
    return { 0, 0, static_cast<i32>(surface.width), static_cast<i32>(surface.height) };
}

struct ScanEdge {
    i64 x;
    i64 slope;
    i32 top;
    i32 bottom;
    i32 direction;
};

MH_ALWAYS_INLINE i64 toFixed(double value)
{
    constexpr double kHalfUnit = 2147483648.0;
    const i32 whole = static_cast<i32>(value);
    return static_cast<i64>(whole) * (1ll << 32) + static_cast<i64>(static_cast<i32>((value - whole) * kHalfUnit)) * 2;
}

struct CoverageCell {
    i64 area { 0 };
    i32 height { 0 };
};

struct ScanBuffers {
    Vector<ScanEdge, Pool::Raster> edges;
    Vector<ScanEdge, Pool::Raster> active;
    Vector<u32, Pool::Raster> rowStarts;
    Vector<u32, Pool::Raster> order;
    Vector<CoverageCell, Pool::Raster> cells;
    Vector<u32, Pool::Raster> touched;

    usize bytes() const
    {
        return (edges.capacity() + active.capacity()) * sizeof(ScanEdge) + cells.capacity() * sizeof(CoverageCell)
            + (rowStarts.capacity() + order.capacity() + touched.capacity()) * sizeof(u32);
    }
};

MH_ALWAYS_INLINE u8 channelByte(float value)
{
    return value <= 0 ? 0 : value >= 255 ? 255 : static_cast<u8>(value + 0.5f);
}

class BackdropTable {
public:
    struct Entry {
        float kept;
        float scale;
        u8 alpha;
        bool ready;
    };

    void select(float sourceAlpha, bool opaque)
    {
        if (sourceAlpha == m_sourceAlpha && opaque == m_opaque)
            return;
        m_sourceAlpha = sourceAlpha;
        m_opaque = opaque;
        for (Entry& entry : m_entries)
            entry.ready = false;
    }

    MH_ALWAYS_INLINE const Entry& at(u8 backdropAlpha)
    {
        Entry& entry = m_entries[backdropAlpha];
        if (MH_UNLIKELY(!entry.ready))
            prepare(entry, backdropAlpha);
        return entry;
    }

private:
    void prepare(Entry& entry, u8 backdropAlpha) const
    {
        if (backdropAlpha == 255) {
            entry = { 1 - m_sourceAlpha, 1, 255, true };
            return;
        }
        const float kept = backdropAlpha * kByteScale * (1 - m_sourceAlpha);
        const float alpha = m_sourceAlpha + kept;
        entry = { kept, 1 / alpha, m_opaque ? static_cast<u8>(255) : channelByte(alpha * 255), true };
    }

    float m_sourceAlpha { 0 };
    bool m_opaque { false };
    Entry m_entries[256] {};
};

class ScanBufferLease {
public:
    explicit ScanBufferLease(ScanBuffers& target)
        : m_target(target)
        , m_owner(!__atomic_test_and_set(&s_taken, __ATOMIC_ACQUIRE))
    {
        if (m_owner)
            m_target = move(s_buffers);
    }

    ~ScanBufferLease()
    {
        if (!m_owner)
            return;
        if (m_target.bytes() <= kMaximumKeptBytes) {
            m_target.edges.clear();
            s_buffers = move(m_target);
        }
        __atomic_clear(&s_taken, __ATOMIC_RELEASE);
    }

    BackdropTable* backdropTable() const { return m_owner ? &s_backdropTable : nullptr; }

    ScanBufferLease(const ScanBufferLease&) = delete;
    ScanBufferLease& operator=(const ScanBufferLease&) = delete;

private:
    static constexpr usize kMaximumKeptBytes = 192u << 10;

    [[clang::no_destroy]] static ScanBuffers s_buffers;
    static BackdropTable s_backdropTable;
    static bool s_taken;

    ScanBuffers& m_target;
    const bool m_owner;
};

ScanBuffers ScanBufferLease::s_buffers;
BackdropTable ScanBufferLease::s_backdropTable;
bool ScanBufferLease::s_taken;

class ScanShape {
public:
    ScanShape() = default;

    explicit ScanShape(const PixelRange& bounds)
        : m_bounds(bounds)
        , m_rule(FillRule::Rectangle)
    {
    }

    bool read(Span<const double> values, usize& offset, const PixelRange& area, bool snapsRectangles = false)
    {
        const usize size = values.size();
        usize rule = 0, polygons = 0;
        if (size - offset < 2 || !readCount(values[offset], static_cast<usize>(FillRule::Count) - 1, rule)
            || !readCount(values[offset + 1], size, polygons))
            return false;
        offset += 2;
        m_rule = static_cast<FillRule>(rule);
        m_buffers.edges.reserve((size - offset) / 2);
        Bounds bounds;
        for (usize polygon = 0; polygon < polygons; ++polygon) {
            usize points = 0;
            if (offset >= size || !readCount(values[offset], (size - offset - 1) / 2, points))
                return false;
            ++offset;
            if (polygons == 1 && isUprightRectangle(values.data() + offset, points) && (snapsRectangles || touchesPixelEdges(values.data() + offset)))
                m_rule = FillRule::Rectangle;
            if (!readPolygon(values.data() + offset, points, area, bounds))
                return false;
            offset += points * 2;
        }
        m_bounds = isRectangle() ? nearestRange(bounds, area) : coveredRange(bounds, area);
        return true;
    }

    ScanBuffers& buffers() { return m_buffers; }
    const PixelRange& bounds() const { return m_bounds; }
    bool isRectangle() const { return m_rule == FillRule::Rectangle; }

    void restrict(const PixelRange& range)
    {
        m_range = range;
        if (isRectangle())
            return;
        const usize rows = static_cast<usize>(range.bottom - range.top), columns = static_cast<usize>(range.right - range.left) + 1;
        m_buffers.active.clear();
        growTo(m_buffers.cells, columns);
        growTo(m_buffers.touched, (columns + 31) / 32);
        growTo(m_buffers.rowStarts, rows + 1);
        u32* const starts = m_buffers.rowStarts.data();
        memset(starts, 0, (rows + 1) * sizeof(u32));
        for (const ScanEdge& edge : m_buffers.edges) {
            if (isInRange(edge))
                ++starts[firstRow(edge)];
        }
        u32 total = 0;
        for (usize row = 0; row <= rows; ++row) {
            total += starts[row];
            starts[row] = total;
        }
        growTo(m_buffers.order, total);
        for (usize index = m_buffers.edges.size(); index-- > 0;) {
            const ScanEdge& edge = m_buffers.edges[index];
            if (isInRange(edge))
                m_buffers.order[--starts[firstRow(edge)]] = static_cast<u32>(index);
        }
    }

    template <typename Emit> MH_ALWAYS_INLINE void scanRow(i32 y, Emit&& emit)
    {
        if (isRectangle()) {
            emit(m_range.left, m_range.right, kFullCoverage);
            return;
        }
        accumulate(y);
        i32 start = 0, end = 0;
        u8 coverage = 0;
        const auto extend = [&](i32 first, i32 last, u8 value) {
            if (value != coverage || first != end) {
                if (coverage)
                    emit(m_range.left + start, m_range.left + end, coverage);
                start = first;
                coverage = value;
            }
            end = last;
        };
        const i32 width = m_range.right - m_range.left;
        const usize words = static_cast<usize>(width) / 32 + 1;
        i32 height = 0, position = 0;
        for (usize word = 0; word < words; ++word) {
            u32 bits = m_buffers.touched[word];
            m_buffers.touched[word] = 0;
            for (; bits; bits &= bits - 1) {
                const i32 column = static_cast<i32>(word * 32) + __builtin_ctz(bits);
                CoverageCell& cell = m_buffers.cells[static_cast<usize>(column)];
                if (height && position < column)
                    extend(position, column, coverageOf(static_cast<i64>(height) * (kGrid * 2)));
                height += cell.height;
                if (column < width)
                    extend(column, column + 1, coverageOf(static_cast<i64>(height) * (kGrid * 2) - cell.area));
                cell = {};
                position = column + 1;
            }
        }
        if (height && position < width)
            extend(position, width, coverageOf(static_cast<i64>(height) * (kGrid * 2)));
        if (coverage)
            emit(m_range.left + start, m_range.left + end, coverage);
    }

    void spans(i32 y, RowSpans& output)
    {
        output.clear();
        scanRow(y, [&](i32 start, i32 end, u8 coverage) { output.push({ start, end, coverage }); });
    }

private:
    static MH_ALWAYS_INLINE double onGrid(double value)
    {
        constexpr double kRounding = 6755399441055744.0;
        return (max(-kGridLimit, min(kGridLimit, value)) * kGrid + kRounding) - kRounding;
    }

    static bool isUprightRectangle(const double* points, usize count)
    {
        if (count == 5 && points[0] == points[8] && points[1] == points[9])
            count = 4;
        if (count != 4)
            return false;
        const bool horizontal = points[1] == points[3];
        const usize along = horizontal ? 0 : 1, across = 1 - along;
        return points[across] == points[2 + across] && points[4 + across] == points[6 + across]
            && points[2 + along] == points[4 + along] && points[6 + along] == points[along];
    }

    static bool touchesPixelEdges(const double* points)
    {
        static constexpr usize kOppositeCorners[] = { 0, 1, 4, 5 };
        for (const usize index : kOppositeCorners) {
            const double pixel = onGrid(points[index]) / kGrid;
            if (pixel != floor(pixel))
                return false;
        }
        return true;
    }

    static PixelRange gridRange(double left, double top, double right, double bottom, const PixelRange& area)
    {
        const auto boundary = [](double value, i32 lowest, i32 highest) {
            return static_cast<i32>(max<double>(lowest, min<double>(highest, value)));
        };
        return { boundary(left, area.left, area.right), boundary(top, area.top, area.bottom),
            boundary(right, area.left, area.right), boundary(bottom, area.top, area.bottom) };
    }

    static PixelRange nearestRange(const Bounds& bounds, const PixelRange& area)
    {
        const auto nearest = [](double value) { return floor(value / kGrid + 0.5); };
        return gridRange(nearest(bounds.left), nearest(bounds.top), nearest(bounds.right), nearest(bounds.bottom), area);
    }

    static PixelRange coveredRange(const Bounds& bounds, const PixelRange& area)
    {
        return gridRange(floor(bounds.left / kGrid), floor(bounds.top / kGrid), ceil(bounds.right / kGrid), ceil(bounds.bottom / kGrid), area);
    }

    bool readPolygon(const double* points, usize count, const PixelRange& area, Bounds& bounds)
    {
        if (!count)
            return true;
        const double top = area.top * kGrid, bottom = area.bottom * kGrid;
        double ax = onGrid(points[count * 2 - 2]), ay = onGrid(points[count * 2 - 1]);
        for (usize index = 0; index < count; ++index) {
            if (!isfinite(points[index * 2]) || !isfinite(points[index * 2 + 1]))
                return false;
            const double bx = onGrid(points[index * 2]), by = onGrid(points[index * 2 + 1]);
            bounds.include(bx, by);
            if (ay != by && !isRectangle()) {
                const bool down = ay < by;
                const double upperX = down ? ax : bx, upperY = down ? ay : by, lowerY = down ? by : ay;
                const double first = max(upperY, top), last = min(lowerY, bottom);
                if (first < last) {
                    const double slope = (bx - ax) / (by - ay);
                    const double startX = upperX + (first - upperY) * slope, endX = upperX + (last - upperY) * slope;
                    if (fabs(startX) <= kFarthestEdge && fabs(endX) <= kFarthestEdge)
                        addEdge(startX, slope, first, last, down ? 1 : -1);
                    else
                        addFarEdge(startX, endX, slope, first, last, down ? 1 : -1);
                }
            }
            ax = bx;
            ay = by;
        }
        return true;
    }

    MH_ALWAYS_INLINE void addEdge(double x, double slope, double top, double bottom, i32 direction)
    {
        m_buffers.edges.push({ toFixed(x + 0.5), toFixed(slope), static_cast<i32>(top), static_cast<i32>(bottom), direction });
    }

    void addFarEdge(double startX, double endX, double slope, double top, double bottom, i32 direction)
    {
        const auto rowAt = [&](double x) { return max(top, min(bottom, top + (x - startX) / slope)); };
        const double first = rowAt(-kFarthestEdge), second = rowAt(kFarthestEdge);
        const double near = ceil(min(first, second)), far = max(near, floor(max(first, second)));
        if (top < near)
            addEdge(startX < 0 ? -kFarthestEdge : kFarthestEdge, 0, top, near, direction);
        if (near < far)
            addEdge(startX + (near - top) * slope, slope, near, far, direction);
        if (far < bottom)
            addEdge(endX < 0 ? -kFarthestEdge : kFarthestEdge, 0, far, bottom, direction);
    }

    template <typename T> static void growTo(Vector<T, Pool::Raster>& values, usize size)
    {
        if (values.size() < size)
            values.resize(size);
    }

    MH_ALWAYS_INLINE bool isInRange(const ScanEdge& edge) const
    {
        return edge.bottom > m_range.top * kGrid && edge.top < m_range.bottom * kGrid;
    }

    MH_ALWAYS_INLINE usize firstRow(const ScanEdge& edge) const
    {
        return static_cast<usize>(max(edge.top >> kGridBits, m_range.top) - m_range.top);
    }

    MH_ALWAYS_INLINE u8 coverageOf(i64 area) const
    {
        constexpr i64 kFullArea = kGrid * kGrid * 2;
        i64 covered = area < 0 ? -area : area;
        if (m_rule == FillRule::EvenOdd) {
            covered &= kFullArea * 2 - 1;
            if (covered > kFullArea)
                covered = kFullArea * 2 - covered;
        }
        return covered >= kFullArea ? kFullCoverage : static_cast<u8>((static_cast<u32>(covered) * kFullCoverage + kFullArea / 2) / kFullArea);
    }

    void accumulate(i32 y)
    {
        const i32 rowTop = y * kGrid, rowBottom = rowTop + kGrid;
        const i64 left = static_cast<i64>(m_range.left * kGrid) << 32;
        const usize row = static_cast<usize>(y - m_range.top);
        for (u32 index = m_buffers.rowStarts[row]; index < m_buffers.rowStarts[row + 1]; ++index) {
            ScanEdge edge = m_buffers.edges[m_buffers.order[index]];
            const i32 top = max(edge.top, rowTop);
            edge.x += (top - edge.top) * edge.slope - left;
            edge.top = top;
            m_buffers.active.push(edge);
        }
        const u32 limit = static_cast<u32>(m_range.right - m_range.left) * kGrid;
        ScanEdge* const active = m_buffers.active.data();
        usize count = m_buffers.active.size();
        for (usize index = 0; index < count;) {
            ScanEdge& edge = active[index];
            const i32 bottom = min(edge.bottom, rowBottom);
            const i64 x = edge.x + (bottom - edge.top) * edge.slope;
            const i32 from = static_cast<i32>(edge.x >> 32), to = static_cast<i32>(x >> 32);
            if (static_cast<u32>(from) <= limit && static_cast<u32>(to) <= limit)
                addLine(from, to, (bottom - edge.top) * edge.direction);
            else
                addClippedLine(from, edge.top, to, bottom, limit, edge.direction);
            if (bottom == edge.bottom) {
                edge = active[--count];
                continue;
            }
            edge.x = x;
            edge.top = bottom;
            ++index;
        }
        m_buffers.active.resize(count);
    }

    void addClippedLine(double startX, i32 startY, double endX, i32 endY, double limit, i32 direction)
    {
        if (startX >= limit && endX >= limit)
            return;
        if (startX <= 0 && endX <= 0) {
            addCell(0, (endY - startY) * direction, 0);
            return;
        }
        const auto rowAt = [&](double x) { return startY + static_cast<i32>((x - startX) / (endX - startX) * (endY - startY) + 0.5); };
        if (startX < 0) {
            const i32 y = rowAt(0);
            addCell(0, (y - startY) * direction, 0);
            startX = 0;
            startY = y;
        } else if (startX > limit) {
            startY = rowAt(limit);
            startX = limit;
        }
        if (endX < 0) {
            const i32 y = rowAt(0);
            addCell(0, (endY - y) * direction, 0);
            endX = 0;
            endY = y;
        } else if (endX > limit) {
            endY = rowAt(limit);
            endX = limit;
        }
        addLine(static_cast<i32>(startX), static_cast<i32>(endX), (endY - startY) * direction);
    }

    MH_ALWAYS_INLINE void addLine(i32 startX, i32 endX, i32 height)
    {
        constexpr i32 kFraction = kGrid - 1;
        if ((startX ^ endX) >> kGridBits == 0) {
            addCell(startX >> kGridBits, height, (startX & kFraction) + (endX & kFraction));
            return;
        }
        const i32 from = min(startX, endX), to = max(startX, endX);
        const float rise = static_cast<float>(height) / static_cast<float>(to - from);
        i32 column = from >> kGridBits, entry = from & kFraction, reached = 0;
        for (const i32 last = to >> kGridBits; column < last; ++column) {
            const i32 next = static_cast<i32>(rise * static_cast<float>(((column + 1) << kGridBits) - from));
            addCell(column, next - reached, entry + kGrid);
            entry = 0;
            reached = next;
        }
        addCell(column, height - reached, to & kFraction);
    }

    MH_ALWAYS_INLINE void addCell(i32 column, i32 height, i32 doubledDistance)
    {
        CoverageCell& cell = m_buffers.cells[static_cast<usize>(column)];
        cell.height += height;
        cell.area += height * doubledDistance;
        m_buffers.touched[static_cast<usize>(column) >> 5] |= 1u << (column & 31);
    }

    PixelRange m_bounds {};
    FillRule m_rule { FillRule::NonZero };
    PixelRange m_range {};
    ScanBuffers m_buffers;
};

class DiscShape {
public:
    DiscShape(const CanvasDisc& disc, const PixelRange& area)
        : m_x(disc.x)
        , m_y(disc.y)
        , m_outer(static_cast<float>(disc.outerRadius))
        , m_inner(static_cast<float>(disc.innerRadius))
        , m_reach(squared(m_outer + 0.5f))
        , m_filled(squared(m_outer - 0.5f))
        , m_hollow(m_inner > 0 ? squared(m_inner + 0.5f) : 0)
        , m_empty(squared(m_inner - 0.5f))
        , m_range(area)
    {
        const double reach = disc.outerRadius + 0.5;
        m_range = { nearestPixel(disc.x - reach, area.left, area.right), nearestPixel(disc.y - reach, area.top, area.bottom),
            nearestPixel(disc.x + reach, area.left, area.right), nearestPixel(disc.y + reach, area.top, area.bottom) };
    }

    const PixelRange& bounds() const { return m_range; }
    bool isRectangle() const { return false; }
    void restrict(const PixelRange& range) { m_range = range; }

    template <typename Emit> MH_ALWAYS_INLINE void scanRow(i32 y, Emit&& emit) const
    {
        const float vertical = squared(static_cast<float>(y + 0.5 - m_y));
        if (vertical >= m_reach)
            return;
        const float reach = sqrtf(m_reach - vertical);
        const i32 end = nearestPixel(m_x + reach, m_range.left, m_range.right);
        const float origin = static_cast<float>(m_range.left + 0.5 - m_x);
        for (i32 x = nearestPixel(m_x - reach, m_range.left, m_range.right); x < end;) {
            const float horizontal = origin + static_cast<float>(x - m_range.left), distance = squared(horizontal) + vertical;
            if (distance >= m_hollow && distance <= m_filled) {
                const float side = horizontal < 0 && vertical < m_hollow ? -sqrtf(m_hollow - vertical) : sqrtf(m_filled - vertical);
                const i32 next = max(x + 1, nearestPixel(m_x + side, m_range.left, end));
                emit(x, next, kFullCoverage);
                x = next;
                continue;
            }
            if (m_inner > 0.5f && distance <= m_empty) {
                x = max(x + 1, nearestPixel(m_x + sqrtf(m_empty - vertical), m_range.left, end));
                continue;
            }
            const float length = sqrtf(distance);
            const float covered = share(m_outer + 0.5f - length) - (m_inner > 0 ? share(m_inner + 0.5f - length) : 0);
            if (const u8 coverage = static_cast<u8>(covered * kFullCoverage + 0.5f))
                emit(x, x + 1, coverage);
            ++x;
        }
    }

    void spans(i32 y, RowSpans& output) const
    {
        output.clear();
        scanRow(y, [&](i32 start, i32 end, u8 coverage) { output.push({ start, end, coverage }); });
    }

private:
    static MH_ALWAYS_INLINE float squared(float value) { return value * value; }
    static MH_ALWAYS_INLINE float share(float value) { return value <= 0 ? 0 : value >= 1 ? 1 : value; }
    static MH_ALWAYS_INLINE i32 nearestPixel(double value, i32 lowest, i32 highest) { return pixelBoundary(value, lowest, highest); }

    const double m_x;
    const double m_y;
    const float m_outer;
    const float m_inner;
    const float m_reach;
    const float m_filled;
    const float m_hollow;
    const float m_empty;
    PixelRange m_range;
};

struct ClipRegion {
    PixelRange range;
    Vector<ScanShape, Pool::Raster> shapes;

    explicit ClipRegion(const CanvasSurface& surface)
        : range(surfaceRange(surface))
    {
    }

    bool read(Span<const double> values)
    {
        const PixelRange area = range;
        for (usize offset = 0; offset < values.size();) {
            ScanShape shape;
            if (!shape.read(values, offset, area, true))
                return false;
            range = intersection(range, shape.bounds());
            if (!shape.isRectangle())
                shapes.push(move(shape));
        }
        return true;
    }
};

MH_ALWAYS_INLINE u8 scaledCoverage(u32 first, u32 second)
{
    return static_cast<u8>((first * second + kFullCoverage / 2) / kFullCoverage);
}

void intersect(const RowSpans& first, const RowSpans& second, RowSpans& output)
{
    output.clear();
    for (usize a = 0, b = 0; a < first.size() && b < second.size();) {
        const i32 start = max(first[a].start, second[b].start), end = min(first[a].end, second[b].end);
        if (start < end) {
            if (const u8 coverage = scaledCoverage(first[a].coverage, second[b].coverage))
                output.push({ start, end, coverage });
        }
        if (first[a].end < second[b].end)
            ++a;
        else
            ++b;
    }
}

template <typename Shape, typename Shade> void shadeRows(Shape& shape, ClipRegion& clip, Shade&& shade)
{
    const PixelRange range = intersection(shape.bounds(), clip.range);
    if (range.isEmpty())
        return;
    if (shape.isRectangle() && clip.shapes.isEmpty()) {
        for (i32 y = range.top; y < range.bottom; ++y)
            shade(y, range.left, range.right, kFullCoverage);
        return;
    }
    shape.restrict(range);
    for (ScanShape& other : clip.shapes)
        other.restrict(range);
    RowSpans spans, clipped, combined;
    for (i32 y = range.top; y < range.bottom; ++y) {
        shape.spans(y, spans);
        for (ScanShape& other : clip.shapes) {
            other.spans(y, clipped);
            intersect(spans, clipped, combined);
            RowSpans remaining = move(spans);
            spans = move(combined);
            combined = move(remaining);
        }
        for (const RowSpan& span : spans)
            shade(y, span.start, span.end, span.coverage);
    }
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

MH_ALWAYS_INLINE u32 interpolate(u32 first, u32 second, u32 weight)
{
    const u32 inverse = 256 - weight;
    const u32 even = (((first & 0x00ff00ffu) * inverse + (second & 0x00ff00ffu) * weight + 0x00800080u) >> 8) & 0x00ff00ffu;
    const u32 odd = (((first >> 8) & 0x00ff00ffu) * inverse + ((second >> 8) & 0x00ff00ffu) * weight + 0x00800080u) & 0xff00ff00u;
    return even | odd;
}

MH_ALWAYS_INLINE void erasePartly(u8* target, bool opaque, u8 coverage)
{
    const u32 kept = kFullCoverage - coverage;
    if (!opaque) {
        target[3] = scaledCoverage(target[3], kept);
        return;
    }
    for (u32 channel = 0; channel < 3; ++channel)
        target[channel] = scaledCoverage(target[channel], kept);
}

struct AlphaShares {
    u32 values[256] {};

    constexpr AlphaShares()
    {
        for (u32 total = 1; total < 256; ++total)
            values[total] = ((256u << 16) + total / 2) / total;
    }
};

constexpr AlphaShares kAlphaShares;

class SolidBlender {
public:
    SolidBlender(const Pixel& pixel, bool under, bool opaque, BackdropTable* table)
        : m_pixel(pixel)
        , m_packed(static_cast<u32>(pixel.red) | static_cast<u32>(pixel.green) << 8 | static_cast<u32>(pixel.blue) << 16 | 0xff000000u)
        , m_alpha(channelByte(pixel.alpha * 255))
        , m_table(!under && pixel.alpha > 0 && pixel.alpha < 1 ? table : nullptr)
        , m_red(pixel.red * pixel.alpha)
        , m_green(pixel.green * pixel.alpha)
        , m_blue(pixel.blue * pixel.alpha)
        , m_under(under)
        , m_opaque(opaque)
    {
        if (m_table)
            m_table->select(pixel.alpha, opaque);
        m_output = !under && pixel.alpha >= 1 ? m_packed : blend(0);
    }

    u32 packed() const { return m_packed; }

    MH_ALWAYS_INLINE void paint(u8* target, i32 count)
    {
        u32* pixels = reinterpret_cast<u32*>(target);
        u32* const end = pixels + count;
#if defined(__ARM_NEON__) || defined(__ARM_NEON)
        if (m_table) {
            const float32x4_t source = { m_red, m_green, m_blue, 0 };
            for (; end - pixels >= 4; pixels += 4) {
                const u32 pixel = pixels[0];
                if (((pixels[1] ^ pixel) | (pixels[2] ^ pixel) | (pixels[3] ^ pixel)) == 0) {
                    remember(pixel);
                    pixels[0] = pixels[1] = pixels[2] = pixels[3] = m_output;
                } else {
                    blendFour(pixels, source);
                }
            }
        }
#endif
        for (; pixels < end; ++pixels) {
            remember(*pixels);
            *pixels = m_output;
        }
    }

    MH_ALWAYS_INLINE void paintPartly(u8* target, i32 count, u8 coverage) const
    {
        u32* pixel = reinterpret_cast<u32*>(target);
        u32* const end = pixel + count;
        if (m_under) {
            for (; pixel < end; ++pixel)
                *pixel = blendUnder(*pixel, coverage);
            return;
        }
        const u32 alpha = scaledCoverage(m_alpha, coverage), kept = kFullCoverage - alpha;
        if (!alpha)
            return;
        for (; pixel < end; ++pixel) {
            const u32 total = alpha + scaledCoverage(*pixel >> 24, kept);
            const u32 mixed = interpolate(*pixel, m_packed, (alpha * kAlphaShares.values[total] + 0x8000u) >> 16);
            *pixel = (mixed & 0x00ffffffu) | (m_opaque ? 0xff000000u : total << 24);
        }
    }

private:
    u32 blendUnder(u32 pixel, u8 coverage) const
    {
        Pixel source = m_pixel;
        source.alpha *= coverage * kByteScale;
        u8 bytes[4];
        memcpy(bytes, &pixel, sizeof(pixel));
        composite(bytes, true, m_opaque, source);
        memcpy(&pixel, bytes, sizeof(pixel));
        return pixel;
    }

    MH_ALWAYS_INLINE void remember(u32 pixel)
    {
        if (pixel == m_input)
            return;
        m_input = pixel;
        m_output = blend(pixel);
    }

    u32 blend(u32 pixel) const
    {
        if (m_table) {
            const BackdropTable::Entry& entry = m_table->at(static_cast<u8>(pixel >> 24));
            const auto channel = [&](float source, u32 shift) {
                return static_cast<u32>(channelByte((source + static_cast<float>((pixel >> shift) & 0xff) * entry.kept) * entry.scale)) << shift;
            };
            return channel(m_red, 0) | channel(m_green, 8) | channel(m_blue, 16) | static_cast<u32>(entry.alpha) << 24;
        }
        u8 bytes[4];
        memcpy(bytes, &pixel, sizeof(pixel));
        composite(bytes, m_under, m_opaque, m_pixel);
        memcpy(&pixel, bytes, sizeof(pixel));
        return pixel;
    }

#if defined(__ARM_NEON__) || defined(__ARM_NEON)
    MH_ALWAYS_INLINE void blendFour(u32* pixels, float32x4_t source) const
    {
        u8* const bytes = reinterpret_cast<u8*>(pixels);
        const BackdropTable::Entry* const entries[] = { &m_table->at(bytes[3]), &m_table->at(bytes[7]), &m_table->at(bytes[11]), &m_table->at(bytes[15]) };
        const uint8x16_t backdrop = vld1q_u8(bytes);
        const uint16x8_t low = vmovl_u8(vget_low_u8(backdrop)), high = vmovl_u8(vget_high_u8(backdrop));
        const auto mix = [&](uint16x4_t channels, const BackdropTable::Entry& entry) {
            const float32x2_t factors = vld1_f32(&entry.kept);
            const float32x4_t kept = vmulq_lane_f32(vcvtq_f32_u32(vmovl_u16(channels)), factors, 0);
            const float32x4_t mixed = vmulq_lane_f32(vaddq_f32(source, kept), factors, 1);
            return vqmovn_u32(vcvtq_u32_f32(vaddq_f32(mixed, vdupq_n_f32(0.5f))));
        };
        const uint16x8_t first = vcombine_u16(mix(vget_low_u16(low), *entries[0]), mix(vget_high_u16(low), *entries[1]));
        const uint16x8_t second = vcombine_u16(mix(vget_low_u16(high), *entries[2]), mix(vget_high_u16(high), *entries[3]));
        uint8x8_t firstBytes = vqmovn_u16(first), secondBytes = vqmovn_u16(second);
        firstBytes = vld1_lane_u8(&entries[0]->alpha, firstBytes, 3);
        firstBytes = vld1_lane_u8(&entries[1]->alpha, firstBytes, 7);
        secondBytes = vld1_lane_u8(&entries[2]->alpha, secondBytes, 3);
        secondBytes = vld1_lane_u8(&entries[3]->alpha, secondBytes, 7);
        vst1q_u8(bytes, vcombine_u8(firstBytes, secondBytes));
    }
#endif

    const Pixel m_pixel;
    const u32 m_packed;
    const u32 m_alpha;
    BackdropTable* const m_table;
    const float m_red;
    const float m_green;
    const float m_blue;
    const bool m_under;
    const bool m_opaque;
    u32 m_input { 0 };
    u32 m_output { 0 };
};

class Gradient {
public:
    bool read(Span<const double> values)
    {
        if (values.isEmpty())
            return true;
        usize kind = 0;
        if (!readCount(values[0], static_cast<usize>(CanvasGradientKind::Count) - 1, kind))
            return false;
        m_kind = static_cast<CanvasGradientKind>(kind);
        const usize header = kGradientHeaders[kind];
        if (values.size() < header + kStopSize || (values.size() - header) % kStopSize)
            return false;
        m_axis = values.data() + 1;
        m_stops = values.data() + header;
        m_count = (values.size() - header) / kStopSize;
        return true;
    }

    bool isActive() const { return m_count != 0; }

    CanvasGradientKind kind() const { return m_kind; }

    Pixel at(double x, double y) const
    {
        if (m_kind == CanvasGradientKind::Linear)
            return at<CanvasGradientKind::Linear>(x, y);
        return m_kind == CanvasGradientKind::Radial ? at<CanvasGradientKind::Radial>(x, y) : at<CanvasGradientKind::Conic>(x, y);
    }

    template <CanvasGradientKind Kind> MH_ALWAYS_INLINE Pixel at(double x, double y) const
    {
        double position;
        if constexpr (Kind == CanvasGradientKind::Linear)
            position = m_axis[0] * (x - m_axis[2]) + m_axis[1] * (y - m_axis[3]);
        else if constexpr (Kind == CanvasGradientKind::Radial)
            position = radialPosition(x, y);
        else
            position = conicPosition(x, y);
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
    double conicPosition(double x, double y) const
    {
        const double* inverse = m_axis;
        const double px = inverse[0] * x + inverse[2] * y + inverse[4] - m_axis[6];
        const double py = inverse[1] * x + inverse[3] * y + inverse[5] - m_axis[7];
        const double turns = atan2f(static_cast<float>(py), static_cast<float>(px)) * kTurnsPerRadian - m_axis[8];
        return turns - floor(turns);
    }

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
    CanvasGradientKind m_kind { CanvasGradientKind::Linear };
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

MH_ALWAYS_INLINE void fillPixels(u32* target, u32 pixel, i32 count)
{
    for (i32 index = 0; index < count; ++index)
        target[index] = pixel;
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

class PatternSampler {
public:
    explicit PatternSampler(const CanvasPattern& pattern)
        : m_pattern(pattern)
        , m_bitmap(pattern.image, pattern.smooth)
    {
    }

    bool isAligned() const
    {
        const double* m = m_pattern.inverse;
        return m[0] == 1 && m[1] == 0 && m[2] == 0 && m[3] == 1 && isPixelOffset(m[4]) && isPixelOffset(m[5]);
    }

    const u8* alignedRow(i32 y) const
    {
        const i64 row = wrap(y + static_cast<i64>(m_pattern.inverse[5]), m_pattern.image.height, m_pattern.repeatsY);
        return row < 0 ? nullptr : m_pattern.image.pixels + static_cast<usize>(row) * m_pattern.image.width * 4;
    }

    i64 alignedColumn(i32 x) const
    {
        return wrap(x + static_cast<i64>(m_pattern.inverse[4]), m_pattern.image.width, m_pattern.repeatsX);
    }

    void limitColumns(i32& first, i32& last) const
    {
        if (m_pattern.repeatsX)
            return;
        const i64 start = -static_cast<i64>(m_pattern.inverse[4]);
        first = static_cast<i32>(max<i64>(first, start));
        last = static_cast<i32>(min<i64>(last, start + m_pattern.image.width));
    }

    Pixel at(double x, double y) const
    {
        const double* m = m_pattern.inverse;
        Texel column, row;
        if (!locate(m[0] * x + m[2] * y + m[4], m_pattern.image.width, m_pattern.repeatsX, column)
            || !locate(m[1] * x + m[3] * y + m[5], m_pattern.image.height, m_pattern.repeatsY, row))
            return {};
        u32 packed = 0;
        Pixel pixel {};
        return m_bitmap.sample(column, row, packed, pixel) ? unpacked(packed) : pixel;
    }

    static MH_ALWAYS_INLINE Pixel unpacked(u32 packed)
    {
        return { static_cast<float>(packed & 0xff), static_cast<float>((packed >> 8) & 0xff), static_cast<float>((packed >> 16) & 0xff), (packed >> 24) * kByteScale };
    }

private:
    static bool isPixelOffset(double value)
    {
        constexpr double kFarthestOffset = 1 << 30;
        return fabs(value) <= kFarthestOffset && value == static_cast<i32>(value);
    }

    static i64 wrap(i64 position, u32 size, bool repeats)
    {
        if (!repeats)
            return position < size ? position : -1;
        const i64 remainder = position % size;
        return remainder < 0 ? remainder + size : remainder;
    }

    MH_ALWAYS_INLINE bool locate(double position, u32 size, bool repeats, Texel& texel) const
    {
        if (repeats) {
            position -= floor(position / size) * size;
            if (position >= size)
                position = 0;
        }
        if (!(position >= 0 && position < size))
            return false;
        if (!m_pattern.smooth) {
            texel = { static_cast<u32>(position), static_cast<u32>(position), 0 };
            return true;
        }
        const u32 next = static_cast<u32>(position + 0.5);
        texel = { next ? next - 1 : repeats ? size - 1 : 0, next < size ? next : repeats ? 0 : size - 1, static_cast<float>(position + 0.5 - next) };
        return true;
    }

    const CanvasPattern& m_pattern;
    const BitmapSampler m_bitmap;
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

    void settleTies(u32 columns, u32 rows)
    {
        constexpr double kTieShare = 1.0 / 4096;
        horizontal.offset += kTieShare / columns;
        vertical.offset += kTieShare / rows;
    }

private:
    static Axis axis(double scaleX, double scaleY, const double* matrix, double origin, double size)
    {
        return { scaleX / size, scaleY / size, (-scaleX * matrix[4] - scaleY * matrix[5] - origin) / size };
    }
};

template <typename Read> void paintMapped(const CanvasSurface& surface, const Mapping& mapping, ClipRegion& clip, Read&& read)
{
    ScanShape area(pixelRange(mapping.bounds, surfaceRange(surface)));
    shadeRows(area, clip, [&](i32 y, i32 first, i32 last, u8 clipped) {
        u8* target = surface.pixels + (static_cast<usize>(y) * surface.width + static_cast<usize>(first)) * 4;
        for (i32 x = first; x < last; ++x, target += 4) {
            const double u = mapping.horizontal.at(x + 0.5, y + 0.5), v = mapping.vertical.at(x + 0.5, y + 0.5);
            if (u >= 0 && v >= 0 && u < 1 && v < 1)
                read(target, x, y, u, v, clipped);
        }
    });
}

MH_ALWAYS_INLINE u8* pixelAt(const CanvasSurface& surface, i32 x, i32 y)
{
    return surface.pixels + (static_cast<usize>(y) * surface.width + static_cast<usize>(x)) * 4;
}

template <typename Shape> void eraseCovered(const CanvasSurface& surface, Shape& shape, ClipRegion& clip)
{
    shadeRows(shape, clip, [&](i32 y, i32 first, i32 last, u8 coverage) {
        u8* target = pixelAt(surface, first, y);
        u8* const end = pixelAt(surface, last, y);
        if (coverage != kFullCoverage) {
            for (; target < end; target += 4)
                erasePartly(target, surface.opaque, coverage);
            return;
        }
        memset(target, 0, static_cast<usize>(end - target));
        for (; surface.opaque && target < end; target += 4)
            target[3] = 255;
    });
}

template <CanvasGradientKind Kind, typename Shape> void paintGradientOf(const CanvasSurface& surface, const CanvasPaint& paint, const Gradient& gradient, Shape& shape, ClipRegion& clip)
{
    const bool under = paint.operation == CanvasOperation::DestinationOver;
    shadeRows(shape, clip, [&](i32 y, i32 first, i32 last, u8 coverage) {
        u8* target = pixelAt(surface, first, y);
        for (i32 x = first; x < last; ++x, target += 4) {
            Pixel pixel = gradient.at<Kind>(x + 0.5, y + 0.5);
            pixel.alpha *= paint.opacity * coverage * kByteScale;
            composite(target, under, surface.opaque, pixel);
        }
    });
}

template <typename Shape> void paintGradient(const CanvasSurface& surface, const CanvasPaint& paint, const Gradient& gradient, Shape& shape, ClipRegion& clip)
{
    if (gradient.kind() == CanvasGradientKind::Linear)
        paintGradientOf<CanvasGradientKind::Linear>(surface, paint, gradient, shape, clip);
    else if (gradient.kind() == CanvasGradientKind::Radial)
        paintGradientOf<CanvasGradientKind::Radial>(surface, paint, gradient, shape, clip);
    else
        paintGradientOf<CanvasGradientKind::Conic>(surface, paint, gradient, shape, clip);
}

template <typename Shape> void paintPattern(const CanvasSurface& surface, const CanvasPaint& paint, Shape& shape, ClipRegion& clip)
{
    const PatternSampler sampler(*paint.pattern);
    const bool under = paint.operation == CanvasOperation::DestinationOver, covers = !under && paint.opacity >= 1;
    const auto blend = [&](u8* target, Pixel pixel, u8 coverage) {
        pixel.alpha *= paint.opacity * coverage * kByteScale;
        composite(target, under, surface.opaque, pixel);
    };
    if (!sampler.isAligned()) {
        shadeRows(shape, clip, [&](i32 y, i32 first, i32 last, u8 coverage) {
            u8* target = pixelAt(surface, first, y);
            for (i32 x = first; x < last; ++x, target += 4)
                blend(target, sampler.at(x + 0.5, y + 0.5), coverage);
        });
        return;
    }
    shadeRows(shape, clip, [&](i32 y, i32 first, i32 last, u8 coverage) {
        const u8* const row = sampler.alignedRow(y);
        sampler.limitColumns(first, last);
        if (!row || first >= last)
            return;
        const u32 width = paint.pattern->image.width;
        u32 column = static_cast<u32>(sampler.alignedColumn(first));
        u8* target = pixelAt(surface, first, y);
        for (i32 x = first; x < last; ++x, target += 4) {
            const u32 packed = loadPixel(row + static_cast<usize>(column) * 4);
            if (covers && coverage == kFullCoverage && packed >> 24 == 255)
                storePixel(target, packed);
            else
                blend(target, PatternSampler::unpacked(packed), coverage);
            if (++column == width)
                column = 0;
        }
    });
}

template <typename Shape> void paintSolid(const CanvasSurface& surface, const CanvasPaint& paint, Shape& shape, ClipRegion& clip, BackdropTable* table)
{
    const Pixel solid = solidPixel(paint.color, paint.opacity);
    const bool under = paint.operation == CanvasOperation::DestinationOver, covers = !under && solid.alpha >= 1;
    SolidBlender blender(solid, under, surface.opaque, table);
    shadeRows(shape, clip, [&](i32 y, i32 first, i32 last, u8 coverage) __attribute__((always_inline)) {
        u8* const target = pixelAt(surface, first, y);
        if (coverage != kFullCoverage)
            blender.paintPartly(target, last - first, coverage);
        else if (covers)
            fillPixels(reinterpret_cast<u32*>(target), blender.packed(), last - first);
        else
            blender.paint(target, last - first);
    });
}

template <typename Shape> void paintCovered(const CanvasSurface& surface, const CanvasPaint& paint, const Gradient& gradient, Shape& shape, ClipRegion& clip, BackdropTable* table)
{
    if (paint.operation == CanvasOperation::Clear) {
        eraseCovered(surface, shape, clip);
    } else if (paint.operation == CanvasOperation::Opaque) {
        shadeRows(shape, clip, [&](i32 y, i32 first, i32 last, u8) {
            for (u8 *target = pixelAt(surface, first, y), *const end = pixelAt(surface, last, y); target < end; target += 4)
                target[3] = 255;
        });
    } else if (gradient.isActive()) {
        paintGradient(surface, paint, gradient, shape, clip);
    } else if (paint.pattern) {
        paintPattern(surface, paint, shape, clip);
    } else {
        paintSolid(surface, paint, shape, clip, table);
    }
}

template <typename Shade>
void paintMask(const CanvasSurface& surface, const CanvasPaint& paint, const CanvasBitmap& mask, const CanvasPlacement& placement, const Mapping& mapping,
    const PixelRange& range, ClipRegion& clip, Shade&& shade)
{
    const bool under = paint.operation == CanvasOperation::DestinationOver;
    const auto draw = [&](u8* target, i32 x, i32 y, u8 coverage) {
        Pixel pixel = shade(x, y);
        pixel.alpha *= coverage * kByteScale;
        composite(target, under, surface.opaque, pixel);
    };
    if (placement.matrix[1] != 0 || placement.matrix[2] != 0) {
        paintMapped(surface, mapping, clip, [&](u8* target, i32 x, i32 y, double u, double v, u8 clipped) {
            const u32 column = min(static_cast<u32>(u * mask.width), mask.width - 1);
            const u32 row = min(static_cast<u32>(v * mask.height), mask.height - 1);
            if (const u8 coverage = mask.pixels[static_cast<usize>(row) * mask.width + column])
                draw(target, x, y, scaledCoverage(coverage, clipped));
        });
        return;
    }
    Vector<u32, Pool::Raster> columns;
    columns.reserve(static_cast<usize>(range.right - range.left));
    i32 start = range.right, end = range.left;
    for (i32 x = range.left; x < range.right; ++x) {
        const double u = mapping.horizontal.at(x + 0.5, 0);
        if (!(u >= 0 && u < 1))
            continue;
        start = min(start, x);
        end = x + 1;
        columns.push(min(static_cast<u32>(u * mask.width), mask.width - 1));
    }
    ScanShape area(range);
    shadeRows(area, clip, [&](i32 y, i32 first, i32 last, u8 clipped) {
        const double v = mapping.vertical.at(0, y + 0.5);
        if (!(v >= 0 && v < 1))
            return;
        const u8* row = mask.pixels + static_cast<usize>(min(static_cast<u32>(v * mask.height), mask.height - 1)) * mask.width;
        first = max(first, start);
        last = min(last, end);
        u8* target = surface.pixels + (static_cast<usize>(y) * surface.width + static_cast<usize>(first)) * 4;
        for (i32 x = first; x < last; ++x, target += 4) {
            if (const u8 coverage = row[columns[static_cast<usize>(x - start)]])
                draw(target, x, y, scaledCoverage(coverage, clipped));
        }
    });
}

}

bool paintCanvasShape(const CanvasSurface& surface, const CanvasPaint& paint, Span<const double> values)
{
    ScanShape shape;
    const ScanBufferLease lease(shape.buffers());
    ClipRegion clip(surface);
    Gradient gradient;
    usize offset = 0;
    if (!clip.read(paint.clips) || !gradient.read(paint.gradient) || clip.range.isEmpty() || !shape.read(values, offset, clip.range) || shape.bounds().isEmpty())
        return false;
    paintCovered(surface, paint, gradient, shape, clip, lease.backdropTable());
    return true;
}

bool paintCanvasDisc(const CanvasSurface& surface, const CanvasPaint& paint, const CanvasDisc& disc)
{
    ScanBuffers buffers;
    const ScanBufferLease lease(buffers);
    ClipRegion clip(surface);
    Gradient gradient;
    if (!clip.read(paint.clips) || !gradient.read(paint.gradient) || clip.range.isEmpty())
        return false;
    DiscShape shape(disc, clip.range);
    if (shape.bounds().isEmpty())
        return false;
    paintCovered(surface, paint, gradient, shape, clip, lease.backdropTable());
    return true;
}

bool paintCanvasImage(const CanvasSurface& surface, const CanvasPaint& paint, const CanvasBitmap& image, bool smooth, const CanvasPlacement& placement)
{
    Mapping mapping;
    ClipRegion clip(surface);
    if (!mapping.initialize(placement) || !clip.read(paint.clips))
        return false;
    const BitmapSampler sampler(image, smooth);
    const bool under = paint.operation == CanvasOperation::DestinationOver;
    const bool covers = !under && paint.opacity >= 1;
    auto draw = [&](u8* target, const Texel& column, const Texel& row, u8 clipped) {
        u32 packed = 0;
        Pixel pixel {};
        if (sampler.sample(column, row, packed, pixel)) {
            if (covers && clipped == kFullCoverage) {
                storePixel(target, packed);
                return;
            }
            pixel = { static_cast<float>(packed & 0xff), static_cast<float>((packed >> 8) & 0xff), static_cast<float>((packed >> 16) & 0xff), 1 };
        }
        pixel.alpha *= paint.opacity * clipped * kByteScale;
        composite(target, under, surface.opaque, pixel);
    };
    if (placement.matrix[1] != 0 || placement.matrix[2] != 0) {
        paintMapped(surface, mapping, clip, [&](u8* target, i32, i32, double u, double v, u8 clipped) {
            const double x = placement.sourceX + u * placement.sourceWidth, y = placement.sourceY + v * placement.sourceHeight;
            if (x >= 0 && y >= 0 && x < image.width && y < image.height)
                draw(target, sampler.column(x), sampler.row(y), clipped);
        });
        return true;
    }
    const PixelRange range = pixelRange(mapping.bounds, surfaceRange(surface));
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
    ScanShape area(range);
    shadeRows(area, clip, [&](i32 y, i32 first, i32 last, u8 clipped) {
        const double v = mapping.vertical.at(0, y + 0.5), position = placement.sourceY + v * placement.sourceHeight;
        if (!(v >= 0 && v < 1 && position >= 0 && position < image.height))
            return;
        const Texel row = sampler.row(position);
        first = max(first, start);
        last = min(last, end);
        u8* target = surface.pixels + (static_cast<usize>(y) * surface.width + static_cast<usize>(first)) * 4;
        for (i32 x = first; x < last; ++x, target += 4)
            draw(target, columns[static_cast<usize>(x - start)], row, clipped);
    });
    return true;
}

bool paintCanvasMask(const CanvasSurface& surface, const CanvasPaint& paint, const CanvasBitmap& mask, const CanvasPlacement& placement)
{
    Mapping mapping;
    ClipRegion clip(surface);
    Gradient gradient;
    if (!mapping.initialize(placement) || !clip.read(paint.clips) || !gradient.read(paint.gradient))
        return false;
    mapping.settleTies(mask.width, mask.height);
    const PixelRange range = pixelRange(mapping.bounds, surfaceRange(surface));
    if (range.isEmpty())
        return false;
    const auto paintWith = [&](auto&& shade) { paintMask(surface, paint, mask, placement, mapping, range, clip, shade); };
    const auto translucent = [&](Pixel pixel) {
        pixel.alpha *= paint.opacity;
        return pixel;
    };
    if (gradient.isActive()) {
        paintWith([&](i32 x, i32 y) { return translucent(gradient.at(x + 0.5, y + 0.5)); });
    } else if (paint.pattern) {
        const PatternSampler sampler(*paint.pattern);
        paintWith([&](i32 x, i32 y) { return translucent(sampler.at(x + 0.5, y + 0.5)); });
    } else {
        const Pixel solid = solidPixel(paint.color, paint.opacity);
        paintWith([solid](i32, i32) { return solid; });
    }
    return true;
}

bool paintCanvasCoverage(const CanvasSurface& surface, const CanvasPaint& paint, const u8* coverage, const CanvasClip& area)
{
    ClipRegion clip(surface);
    if (!clip.read(paint.clips))
        return false;
    ScanShape shape(PixelRange { area.left, area.top, area.right, area.bottom });
    const SolidBlender blender(solidPixel(paint.color, paint.opacity), paint.operation == CanvasOperation::DestinationOver, surface.opaque, nullptr);
    const usize width = static_cast<usize>(area.right - area.left);
    shadeRows(shape, clip, [&](i32 y, i32 first, i32 last, u8 clipped) {
        const u8* const row = coverage + static_cast<usize>(y - area.top) * width;
        u8* target = pixelAt(surface, first, y);
        for (i32 x = first; x < last; ++x, target += 4) {
            if (const u8 covered = row[x - area.left])
                blender.paintPartly(target, 1, scaledCoverage(covered, clipped));
        }
    });
    return true;
}

bool scanCanvasClip(const CanvasSurface& surface, Span<const double> clips, const CanvasClip& area, void* context, CanvasSpanVisitor visit)
{
    ClipRegion clip(surface);
    if (!clip.read(clips))
        return false;
    ScanShape shape(PixelRange { area.left, area.top, area.right, area.bottom });
    shadeRows(shape, clip, [&](i32 y, i32 first, i32 last, u8 coverage) { visit(context, y, first, last, coverage); });
    return true;
}

bool readRectangularClips(u32 width, u32 height, Span<const double> clips, CanvasClip& output)
{
    ClipRegion clip({ nullptr, width, height, false });
    if (!clip.read(clips) || !clip.shapes.isEmpty())
        return false;
    output = { clip.range.left, clip.range.top, clip.range.right, clip.range.bottom };
    return true;
}

bool readClipBounds(u32 width, u32 height, Span<const double> clips, CanvasClip& output)
{
    ClipRegion clip({ nullptr, width, height, false });
    if (!clip.read(clips))
        return false;
    output = { clip.range.left, clip.range.top, clip.range.right, clip.range.bottom };
    return true;
}

void scaleInverseMatrix(double* inverse, const CanvasScaling& scaling)
{
    for (usize index = 0; index < 4; ++index)
        inverse[index] /= scaling.scale;
    inverse[4] -= inverse[0] * scaling.x + inverse[2] * scaling.y;
    inverse[5] -= inverse[1] * scaling.x + inverse[3] * scaling.y;
}

void scaleCanvasGradient(double* gradient, const CanvasScaling& scaling)
{
    double* const axis = gradient + 1;
    if (gradient[0] != static_cast<double>(CanvasGradientKind::Linear)) {
        scaleInverseMatrix(axis, scaling);
        return;
    }
    axis[0] /= scaling.scale;
    axis[1] /= scaling.scale;
    axis[2] = axis[2] * scaling.scale + scaling.x;
    axis[3] = axis[3] * scaling.scale + scaling.y;
}

void alignMaskToPixels(CanvasPlacement& placement)
{
    double* m = placement.matrix;
    const double left = m[0] * placement.x + m[4], top = m[3] * placement.y + m[5];
    if (m[1] != 0 || m[2] != 0 || !(m[0] > 0) || !(m[3] > 0) || !isfinite(left) || !isfinite(top))
        return;
    m[4] = ceil(left - 0.5);
    m[5] = ceil(top - 0.5);
    placement.x = placement.y = 0;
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
