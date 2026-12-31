#include "paint/painter.h"

#include "paint/box_clip.h"
#include "paint/filter.h"
#include "paint/gauge.h"
#include "paint/style_values.h"
#include "css/color.h"
#include "dom/form_control.h"
#include "base/utf8.h"

#include "layout/inline_items.h"
#include "paint/paint_order.h"
#include "layout/box_model.h"
#include "layout/layout_engine.h"
#include "paint/svg.h"
#include "paint/svg_document.h"
#include "platform/clock.h"
#include "platform/trace.h"

#include <math.h>

namespace mh::paint {

using layout::Box;
using layout::BoxKind;
using layout::FragmentItem;
using layout::FragmentType;
using layout::InlineContent;
using layout::InlineItem;
using layout::LayoutUnit;
using style::Keyword;

namespace {

u32 shade(u32 rgba, float factor)
{
    u32 r = (rgba >> 24) & 0xff;
    u32 g = (rgba >> 16) & 0xff;
    u32 b = (rgba >> 8) & 0xff;
    auto apply = [factor](u32 channel) {
        float value = channel * factor;
        return static_cast<u32>(value > 255 ? 255 : value);
    };
    if (factor > 1 && r == 0 && g == 0 && b == 0) {
        r = g = b = 0x80;
        return (r << 24) | (g << 16) | (b << 8) | (rgba & 0xff);
    }
    return (apply(r) << 24) | (apply(g) << 16) | (apply(b) << 8) | (rgba & 0xff);
}

u32 blendCanvas(u32 rgba, u32 baseCanvas)
{
    u32 alpha = rgba & 0xff;
    auto channel = [alpha](u32 value, u32 base) { return (value * alpha + base * (255 - alpha) + 127) / 255; };
    return (channel(rgba >> 24, baseCanvas >> 24) << 24)
        | (channel((rgba >> 16) & 0xff, (baseCanvas >> 16) & 0xff) << 16)
        | (channel((rgba >> 8) & 0xff, (baseCanvas >> 8) & 0xff) << 8)
        | 0xff;
}

constexpr float kMotionStep = 1000.0f / 30;
constexpr float kMotionGrid = 100;
constexpr float kMotionReach = 0.35f;
constexpr float kMotionFade = 0.01f;
constexpr double kLastMotionFraction = 0.9999;
constexpr usize kMaximumMotionPoints = 121;
constexpr u64 kMotionTimePerPaint = 24000;

MotionPoint between(const MotionPoint& from, const MotionPoint& to, float fraction)
{
    const auto mix = [fraction](float a, float b) { return a + (b - a) * fraction; };
    MotionPoint point;
    point.time = mix(from.time, to.time);
    point.opacity = mix(from.opacity, to.opacity);
    point.transform = { mix(from.transform.a, to.transform.a), mix(from.transform.b, to.transform.b), mix(from.transform.c, to.transform.c),
        mix(from.transform.d, to.transform.d), mix(from.transform.e, to.transform.e), mix(from.transform.f, to.transform.f) };
    return point;
}

bool nearMotion(const MotionPoint& first, const MotionPoint& second, float linear, float distance, float fade)
{
    const auto close = [](float a, float b, float tolerance) { return fabsf(a - b) <= tolerance; };
    const auto& a = first.transform;
    const auto& b = second.transform;
    return close(first.opacity, second.opacity, fade) && close(a.a, b.a, linear) && close(a.b, b.b, linear) && close(a.c, b.c, linear)
        && close(a.d, b.d, linear) && close(a.e, b.e, distance) && close(a.f, b.f, distance);
}

SurfaceTimeline surfaceTimeline(const style::VisualTimeline& timeline)
{
    return { timeline.start, timeline.duration, timeline.iterations, timeline.end,
        timeline.direction == Keyword::Alternate || timeline.direction == Keyword::AlternateReverse };
}

bool sameTimeline(const SurfaceTimeline& first, const SurfaceTimeline& second)
{
    return fabs(first.start - second.start) < 0.5 && first.duration == second.duration && first.iterations == second.iterations
        && first.alternates == second.alternates;
}

bool motionAt(const Vector<MotionPoint, Pool::Raster>& points, const SurfaceTimeline& timeline, double time, MotionPoint& result)
{
    const double elapsed = time - timeline.start;
    if (elapsed < 0 || time >= timeline.end)
        return false;
    const double iteration = floor(elapsed / timeline.duration);
    double fraction = elapsed / timeline.duration - iteration;
    if (timeline.alternates && fmod(iteration, 2) >= 1)
        fraction = 1 - fraction;
    usize index = 0;
    while (index + 2 < points.size() && points[index + 1].time <= fraction)
        ++index;
    const auto& from = points[index];
    const auto& to = points[index + 1];
    result = between(from, to, clamp((static_cast<float>(fraction) - from.time) / (to.time - from.time), 0.0f, 1.0f));
    return true;
}

u64 surfaceIdentity(const Box& box)
{
    return static_cast<u64>(reinterpret_cast<uptr>(box.node)) | (box.has(layout::kBoxGenerated) ? 1 : 0);
}

u64 anchorIdentity(const Box& box)
{
    return surfaceIdentity(box) | static_cast<u64>(1) << 63;
}

bool containsFixed(const Box& root)
{
    for (const Box* box = root.firstChild; box;) {
        if (box->has(layout::kBoxFixed) && layout::isViewportFixed(*box))
            return true;
        if (box->firstChild) {
            box = box->firstChild;
            continue;
        }
        while (box != &root && !box->next)
            box = box->parent;
        if (box == &root)
            break;
        box = box->next;
    }
    return false;
}

Rect toRect(float x, float y, LayoutUnit width, LayoutUnit height)
{
    return { x, y, width.toFloat(), height.toFloat() };
}

}

bool PaintCache::animatesIndependently(const dom::Element* element) const
{
    const Motion* motion = m_motions.find(static_cast<u64>(reinterpret_cast<uptr>(element)));
    return motion && motion->delegated && motion->animation->composited;
}

bool PaintCache::delegatesAnimation(const dom::Element* element) const
{
    const Motion* motion = m_motions.find(static_cast<u64>(reinterpret_cast<uptr>(element)));
    return motion && motion->delegated;
}

StickyRange stickyRange(const layout::StickyAxis& axis)
{
    return { axis.start.toFloat(), axis.end.toFloat(), axis.minimum.toFloat(), axis.maximum.toFloat(), axis.hasStart, axis.hasEnd };
}

u64 scrollerIdentity(const dom::Element* element)
{
    return static_cast<u64>(reinterpret_cast<uptr>(element)) | 2;
}

Painter::Painter(DisplayList& list, layout::LayoutContext& context, style::StyleResolver& resolver, float scrollX, float scrollY, float deviceScale, const dom::Element* nativeEditor, bool dynamicFixed, const TextSelection& selection)
    : m_list(list)
    , m_resolver(resolver)
    , m_context(context)
    , m_scrollX(scrollX)
    , m_deviceScale(deviceScale)
    , m_scrollY(scrollY)
    , m_nativeEditor(nativeEditor)
    , m_dynamicFixed(dynamicFixed)
    , m_selectedText(selectedText(selection))
    , m_marksFoundText(selection.found)
{
}

constexpr u32 kBorderArcSteps = 24;

struct BorderOutline {
    PolygonPoint points[12 * (kBorderArcSteps + 1)];
    u32 count { 0 };
};

static void appendBorderCorner(BorderOutline& outline, const Rect& rect, const Radii& radii, const float (&widths)[4],
    u32 corner, u32 side, float depth, float deviceScale, bool towardsEdge)
{
    const float* radius = &radii.topLeftX + corner * 2;
    const bool right = corner == 1 || corner == 2, bottom = corner >= 2;
    const float across = widths[right ? 1 : 3], along = widths[bottom ? 2 : 0];
    const float radiusX = fmaxf(0, radius[0] - across * depth), radiusY = fmaxf(0, radius[1] - along * depth);
    const auto append = [&](float x, float y) {
        x += across * depth;
        y += along * depth;
        outline.points[outline.count++] = { right ? rect.right() - x : rect.x + x, bottom ? rect.bottom() - y : rect.y + y };
    };
    if (!(radiusX > 0 && radiusY > 0)) {
        append(0, 0);
        return;
    }
    const float slopeX = across / radiusX, slopeY = along / radiusY;
    const float distance = (slopeX + slopeY - sqrtf(2 * slopeX * slopeY)) / (slopeX * slopeX + slopeY * slopeY);
    const float join = atan2f(fmaxf(0, 1 - distance * slopeY), fmaxf(0, 1 - distance * slopeX));
    const float edge = side % 2 ? 0 : static_cast<float>(M_PI_2);
    const float start = towardsEdge ? join : edge, end = towardsEdge ? edge : join;
    const float step = sqrtf(0.8f / fmaxf(1, fmaxf(radiusX, radiusY) * deviceScale));
    const u32 steps = static_cast<u32>(fminf(kBorderArcSteps, fmaxf(1, ceilf(fabsf(end - start) / step))));
    for (u32 index = 0; index <= steps; ++index) {
        const float angle = start + (end - start) * index / steps;
        append(radiusX * (1 - cosf(angle)), radiusY * (1 - sinf(angle)));
    }
}

static void appendBorderEdge(BorderOutline& outline, const Rect& rect, const Radii& radii, const float (&widths)[4],
    u32 side, float depth, float deviceScale, bool reversed)
{
    const u32 next = (side + 1) % 4;
    appendBorderCorner(outline, rect, radii, widths, reversed ? next : side, side, depth, deviceScale, true);
    appendBorderCorner(outline, rect, radii, widths, reversed ? side : next, side, depth, deviceScale, false);
}

namespace {

constexpr u32 kMaximumPathPoints = 512;
constexpr float kMaximumDashes = 8192;

float patternGap(float length, float dash, float gap, bool closed)
{
    const float available = closed ? length : length + gap;
    const float fewer = floorf(available / (dash + gap));
    const float more = fewer + 1;
    const float fewerGaps = closed ? fewer : fewer - 1;
    const float moreGaps = closed ? more : more - 1;
    const float wide = fewerGaps > 0 ? (length - fewer * dash) / fewerGaps : 0;
    const float narrow = moreGaps > 0 ? (length - more * dash) / moreGaps : 0;
    return narrow <= 0 || fabsf(wide - gap) < fabsf(narrow - gap) ? wide : narrow;
}

}

void Painter::strokePattern(const PolygonPoint* points, u32 count, float thickness, u32 color, bool dotted, bool closed)
{
    float length = 0;
    for (u32 index = 1; index < count; ++index)
        length += hypotf(points[index].x - points[index - 1].x, points[index].y - points[index - 1].y);
    if (!(length > 0) || !(thickness > 0))
        return;
    const float devicePixels = thickness * m_deviceScale;
    const bool round = dotted && devicePixels > 3;
    float dash = thickness * (dotted ? 1 : devicePixels >= 3 ? 2 : 3);
    float gap = thickness * (dotted || devicePixels >= 3 ? 1 : 2);
    if (length / (dash + gap) > kMaximumDashes) {
        const float widening = length / (dash + gap) / kMaximumDashes;
        dash *= widening;
        gap *= widening;
    }
    gap = patternGap(length, dash, gap, closed);
    if (!(gap > 0))
        dash = length;
    const float period = dash + fmaxf(gap, 0);
    const float tolerance = dash / 4;
    u32 segment = 1;
    float passed = 0;
    const auto segmentLength = [&] { return hypotf(points[segment].x - points[segment - 1].x, points[segment].y - points[segment - 1].y); };
    const auto locate = [&](float distance, PolygonPoint& direction) -> PolygonPoint {
        while (segment + 1 < count && passed + segmentLength() < distance)
            passed += segmentLength(), ++segment;
        const PolygonPoint& from = points[segment - 1];
        const PolygonPoint& to = points[segment];
        const float span = segmentLength();
        direction = span > 0 ? PolygonPoint { (to.x - from.x) / span, (to.y - from.y) / span } : PolygonPoint { 1, 0 };
        return { from.x + direction.x * (distance - passed), from.y + direction.y * (distance - passed) };
    };
    const float half = thickness / 2;
    for (float start = 0; start + tolerance < length; start += period) {
        PolygonPoint direction;
        if (round) {
            const PolygonPoint center = locate(start + dash / 2, direction);
            m_list.fillRoundedRect({ center.x - half, center.y - half, thickness, thickness }, { half, half, half, half, half, half, half, half }, color);
            continue;
        }
        PolygonPoint outline[2 * kMaximumPathPoints];
        u32 written = 0;
        const auto add = [&](const PolygonPoint& point) { outline[written++] = { point.x - direction.y * half, point.y + direction.x * half }; };
        const auto addOpposite = [&](const PolygonPoint& point) { outline[kMaximumPathPoints + written - 1] = { point.x + direction.y * half, point.y - direction.x * half }; };
        PolygonPoint point = locate(start, direction);
        const u32 first = segment;
        add(point);
        addOpposite(point);
        point = locate(fminf(start + dash, length), direction);
        const PolygonPoint finalDirection = direction;
        if (first == segment && (direction.x == 0 || direction.y == 0)) {
            const PolygonPoint& near = outline[0];
            const PolygonPoint far { point.x + direction.y * half, point.y - direction.x * half };
            m_list.fillRect(snapped({ fminf(near.x, far.x), fminf(near.y, far.y), fabsf(near.x - far.x), fabsf(near.y - far.y) }), color);
            continue;
        }
        for (u32 corner = first; corner < segment; ++corner) {
            const float x = points[corner + 1].x - points[corner - 1].x, y = points[corner + 1].y - points[corner - 1].y;
            const float span = hypotf(x, y);
            if (!(span > 0))
                continue;
            direction = { x / span, y / span };
            add(points[corner]);
            addOpposite(points[corner]);
        }
        direction = finalDirection;
        add(point);
        addOpposite(point);
        for (u32 index = 0; index < written; ++index)
            outline[written + index] = outline[kMaximumPathPoints + written - 1 - index];
        m_list.fillPolygon(outline, written * 2, color);
    }
}

void Painter::paintBorder(const ComputedStyle& style, const BoxFrame& frame)
{
    const style::StyleBorderData& border = style.border();
    const u32 current = style.color();
    const BorderStroke stroke { { frame.border.top, frame.border.right, frame.border.bottom, frame.border.left },
        { border.borderTopColor.resolve(current), border.borderRightColor.resolve(current), border.borderBottomColor.resolve(current), border.borderLeftColor.resolve(current) },
        { border.borderTopStyle, border.borderRightStyle, border.borderBottomStyle, border.borderLeftStyle } };
    strokeFrame(frame.rect, frame.radii, stroke);
}

void Painter::paintOutline(const ComputedStyle& style, const Rect& rect, const Radii& radii)
{
    const style::StyleBorderData& border = style.border();
    Keyword outlineStyle = border.outlineStyle;
    if (outlineStyle == Keyword::None || outlineStyle == Keyword::Hidden || outlineStyle == Keyword::Invalid
        || (style.text().visibility != Keyword::Visible && style.text().visibility != Keyword::Invalid))
        return;
    float width = snappedBorder(border.outlineWidth.value());
    if (!(width > 0))
        return;
    if (outlineStyle == Keyword::Auto) {
        outlineStyle = Keyword::Solid;
        width = fmaxf(width, 2);
    }
    const float reach = border.outlineOffset.value() + width;
    const Rect outer = snapped(outset(rect, reach, reach));
    if (outer.width < width * 2 || outer.height < width * 2)
        return;
    Radii corners = radii;
    float* values = &corners.topLeftX;
    for (u32 index = 0; index < 8; ++index)
        values[index] = values[index] > 0 ? fmaxf(0, values[index] + reach) : 0;
    const u32 color = border.outlineColor.resolve(style.color());
    strokeFrame(outer, corners.constrained(outer.width, outer.height), { { width, width, width, width }, { color, color, color, color },
        { outlineStyle, outlineStyle, outlineStyle, outlineStyle } });
}

void Painter::strokeFrame(const Rect& rect, const Radii& radii, const BorderStroke& stroke)
{
    const auto& sides = stroke.widths;
    const auto& colors = stroke.colors;
    const auto& styles = stroke.styles;
    const float top = sides[0], right = sides[1], bottom = sides[2], left = sides[3];
    if (!(top > 0 || right > 0 || bottom > 0 || left > 0))
        return;
    bool uniform = true;
    for (u32 side = 1; side < 4; ++side) {
        if (colors[side] != colors[0] || styles[side] != styles[0])
            uniform = false;
    }
    Rect inner { rect.x + left, rect.y + top, rect.width - left - right, rect.height - top - bottom };
    const auto patterned = [&](u32 side) { return styles[side] == Keyword::Dashed || styles[side] == Keyword::Dotted; };
    if (uniform && patterned(0) && !radii.isZero() && top == right && top == bottom && top == left) {
        BorderOutline path;
        for (u32 side = 0; side < 4; ++side)
            appendBorderEdge(path, rect, radii, sides, side, 0.5f, m_deviceScale, false);
        path.points[path.count] = path.points[0];
        strokePattern(path.points, path.count + 1, top, colors[0], styles[0] == Keyword::Dotted, true);
        return;
    }
    if (uniform && (styles[0] == Keyword::Solid || (!radii.isZero() && !patterned(0))) && styles[0] != Keyword::Double) {
        Radii innerRadii { radii.topLeftX - left, radii.topLeftY - top, radii.topRightX - right, radii.topRightY - top, radii.bottomRightX - right, radii.bottomRightY - bottom, radii.bottomLeftX - left, radii.bottomLeftY - bottom };
        float* values = &innerRadii.topLeftX;
        for (u32 index = 0; index < 8; ++index) {
            if (values[index] < 0)
                values[index] = 0;
        }
        m_list.fillRing(rect, radii, inner, innerRadii, colors[0]);
        return;
    }
    const auto joins = [&](u32 first, u32 second) {
        return sides[first] > 0 && sides[second] > 0 && styles[first] == Keyword::Solid && styles[second] == Keyword::Solid && colors[first] == colors[second];
    };
    const auto fillBand = [&](u32 side, u32 length, float from, float to, u32 color) {
        BorderOutline outline;
        for (u32 index = 0; index < length; ++index)
            appendBorderEdge(outline, rect, radii, sides, (side + index) % 4, from, m_deviceScale, false);
        for (u32 index = length; index > 0; --index)
            appendBorderEdge(outline, rect, radii, sides, (side + index - 1) % 4, to, m_deviceScale, true);
        m_list.fillPolygon(outline.points, outline.count, color);
    };
    for (u32 side = 0; side < 4; ++side) {
        if (!(sides[side] > 0) || styles[side] == Keyword::None || styles[side] == Keyword::Hidden)
            continue;
        u32 color = colors[side];
        Keyword sideStyle = styles[side];
        bool darkSide = side == 0 || side == 3;
        if (sideStyle == Keyword::Inset)
            color = darkSide ? shade(color, 0.6f) : color;
        else if (sideStyle == Keyword::Outset)
            color = darkSide ? color : shade(color, 0.6f);
        if (patterned(side)) {
            BorderOutline path;
            if (radii.isZero()) {
                const float half = sides[side] / 2;
                const float near = side == 0 ? rect.y + half : side == 1 ? rect.right() - half : side == 2 ? rect.bottom() - half : rect.x + half;
                path.points[0] = side % 2 ? PolygonPoint { near, rect.y } : PolygonPoint { rect.x, near };
                path.points[1] = side % 2 ? PolygonPoint { near, rect.bottom() } : PolygonPoint { rect.right(), near };
                path.count = 2;
            } else {
                appendBorderEdge(path, rect, radii, sides, side, 0.5f, m_deviceScale, false);
            }
            strokePattern(path.points, path.count, sides[side], color, sideStyle == Keyword::Dotted, false);
            continue;
        }
        if (sideStyle == Keyword::Double && sides[side] >= 3) {
            fillBand(side, 1, 0, 1.0f / 3, color);
            fillBand(side, 1, 2.0f / 3, 1, color);
        } else if (sideStyle == Keyword::Groove || sideStyle == Keyword::Ridge) {
            const bool darkOuter = (sideStyle == Keyword::Groove) == darkSide;
            fillBand(side, 1, 0, 0.5f, darkOuter ? shade(color, 0.6f) : color);
            fillBand(side, 1, 0.5f, 1, darkOuter ? color : shade(color, 0.6f));
        } else {
            if (joins((side + 3) % 4, side))
                continue;
            u32 length = 1;
            while (length < 3 && joins((side + length - 1) % 4, (side + length) % 4))
                ++length;
            fillBand(side, length, 0, 1, color);
        }
    }
}

void Painter::paintCollapsedBorders(const layout::TableBox& table, float x, float y)
{
    for (const auto& edge : table.collapsedBorders) {
        auto bounds = snapped(toRect(x + edge.x.toFloat(), y + edge.y.toFloat(), edge.width, edge.height));
        const auto thickness = snappedBorder(edge.thickness.toFloat());
        (edge.horizontal ? bounds.height : bounds.width) = thickness;
        const auto length = edge.horizontal ? bounds.width : bounds.height;
        const auto left = bounds.x;
        const auto top = bounds.y;
        auto strip = [&](float along, float across, float span, float breadth) {
            return edge.horizontal ? Rect { left + along, top + across, span, breadth }
                : Rect { left + across, top + along, breadth, span };
        };
        auto style = edge.style;
        if (style == Keyword::Inset)
            style = Keyword::Ridge;
        else if (style == Keyword::Outset)
            style = Keyword::Groove;
        switch (style) {
        case Keyword::Dashed:
        case Keyword::Dotted: {
            const float middle = thickness / 2;
            const PolygonPoint path[2] = { edge.horizontal ? PolygonPoint { left, top + middle } : PolygonPoint { left + middle, top },
                edge.horizontal ? PolygonPoint { left + length, top + middle } : PolygonPoint { left + middle, top + length } };
            strokePattern(path, 2, thickness, edge.color, style == Keyword::Dotted, false);
            break;
        }
        case Keyword::Double:
            if (thickness >= 3) {
                const auto third = thickness / 3;
                m_list.fillRect(strip(0, 0, length, third), edge.color);
                m_list.fillRect(strip(0, thickness - third, length, third), edge.color);
            } else {
                m_list.fillRect(strip(0, 0, length, thickness), edge.color);
            }
            break;
        case Keyword::Ridge:
        case Keyword::Groove: {
            const auto half = thickness / 2;
            const auto dark = shade(edge.color, .6f);
            const bool raised = style == Keyword::Ridge;
            m_list.fillRect(strip(0, 0, length, half), raised ? edge.color : dark);
            m_list.fillRect(strip(0, half, length, thickness - half), raised ? dark : edge.color);
            break;
        }
        default:
            m_list.fillRect(strip(0, 0, length, thickness), edge.color);
            break;
        }
    }
}

BoxFrame Painter::frameFor(const Box& box, float x, float y) const
{
    const Rect rect = toRect(x, y, box.width, box.height);
    const auto edges = [](const layout::BoxStrut& strut) {
        return BoxEdges { strut.top.toFloat(), strut.right.toFloat(), strut.bottom.toFloat(), strut.left.toFloat() };
    };
    const float canvasWidth = fmaxf(rect.right(), m_context.viewportWidth().toFloat());
    const float canvasHeight = fmaxf(rect.bottom(), m_context.viewportHeight().toFloat());
    return { rect, { 0, 0, canvasWidth, canvasHeight }, radiiFor(box.computed(), rect.width, rect.height).constrained(rect.width, rect.height),
        edges(box.border), edges(box.padding), edges(box.margin), &box == m_canvasSource,
        box.has(layout::kBoxClipsOverflow) && box.computed().box().overflowX != Keyword::Clip };
}

Rect Painter::snapped(const Rect& rect) const
{
    const auto edge = [this](float value) { return floorf(value * m_deviceScale + 0.5f) / m_deviceScale; };
    const float left = edge(rect.x), top = edge(rect.y);
    return { left, top, edge(rect.right()) - left, edge(rect.bottom()) - top };
}

float Painter::snappedBorder(float width) const
{
    return width > 0 ? fmaxf(1, floorf(width * m_deviceScale)) / m_deviceScale : 0;
}

BoxEdges Painter::snappedBorders(const BoxEdges& border) const
{
    return { snappedBorder(border.top), snappedBorder(border.right), snappedBorder(border.bottom), snappedBorder(border.left) };
}

BoxFrame Painter::snappedFrame(const Box& box, float x, float y) const
{
    BoxFrame frame = frameFor(box, x, y);
    frame.rect = snapped(frame.rect);
    frame.radii = frame.radii.constrained(frame.rect.width, frame.rect.height);
    frame.border = snappedBorders(frame.border);
    return frame;
}

BoxImageSources Painter::imageSources(BoxImageCache& transient)
{
    return { m_documentCache ? m_documentCache->boxImages : transient, m_context.replacedContent(), m_deviceScale, m_context.scratch(), m_awaitedImages };
}

template <class PaintText> void Painter::paintFrameDecorations(const ComputedStyle& style, const BoxFrame& frame, bool collapsed, PaintText paintText)
{
    BoxImageCache transient;
    const BoxImageSources sources = imageSources(transient);
    paintBoxShadows(m_list, sources.cache, style, frame, false, m_deviceScale, m_context.scratch());
    if (frame.rect.isEmpty())
        return;
    paintBackground(m_list, sources, style, frame, false);
    if (clipsBackgroundToText(style)) {
        m_list.pushClip(frame.rect);
        m_list.beginLayer(1);
        paintBackground(m_list, sources, style, frame, true);
        m_list.beginLayer(1, LayerBlend::DestinationIn);
        paintText();
        m_list.endLayer();
        m_list.endLayer();
        m_list.popClip();
    }
    paintBoxShadows(m_list, sources.cache, style, frame, true, m_deviceScale, m_context.scratch());
    if (!paintBorderImage(m_list, sources, style, frame) && !collapsed)
        paintBorder(style, frame);
}

void Painter::paintTextSilhouette(Box& box, float x, float y)
{
    if (layout::hasBlockContainerStorage(box.kind) && box.childrenInline()) {
        layout::BlockBox& block = *layout::asBlock(&box);
        if (!block.inlineContent)
            return;
        for (const FragmentItem& fragment : block.inlineContent->fragments) {
            if (fragment.type == FragmentType::Text)
                paintText(block, fragment, x, y, { TextPass::Silhouette, 0x000000ff });
            else if (fragment.type == FragmentType::Atomic && !(fragment.flags & layout::kFragmentEllipsized) && !paintsAsPositioned(*fragment.box))
                paintTextSilhouette(*fragment.box, x + fragment.box->x.toFloat(), y + fragment.box->y.toFloat());
        }
        return;
    }
    for (Box* child = box.firstChild; child; child = child->next) {
        if (child->kind != BoxKind::Text && child->kind != BoxKind::LineBreak && !paintsAsPositioned(*child))
            paintTextSilhouette(*child, x + child->x.toFloat(), y + child->y.toFloat());
    }
}

void Painter::paintInlineDecorations(layout::BlockBox& block, const FragmentItem& fragment, float x, float y)
{
    const InlineContent& content = *block.inlineContent;
    Box& box = *fragment.box;
    const ComputedStyle& style = box.computed();
    if (style.text().visibility != Keyword::Visible && style.text().visibility != Keyword::Invalid)
        return;
    const style::StyleBackgroundData& background = style.background();
    const auto drawn = [](const style::TreeRef& tree) { return tree.get() && !tree.get()->isKeyword(); };
    const bool pictured = drawn(background.backgroundImage) || drawn(background.boxShadow);
    const bool bordered = box.border.horizontal() != LayoutUnit() || box.border.vertical() != LayoutUnit();
    if (!pictured && !bordered && !(background.backgroundColor.resolve(style.color()) & 0xff))
        return;
    const bool reversed = content.vertical ? style.rightToLeft() != content.sidewaysLeft : style.rightToLeft();
    const bool cloned = style.box().boxDecorationBreak == Keyword::Clone;
    const bool leading = cloned || (fragment.flags & (reversed ? layout::kFragmentEndEdge : layout::kFragmentStartEdge));
    const bool trailing = cloned || (fragment.flags & (reversed ? layout::kFragmentStartEdge : layout::kFragmentEndEdge));
    const Rect piece = snapped(toRect(x + fragment.x.toFloat(), y + fragment.y.toFloat(), fragment.width, fragment.height));
    Rect whole = piece;
    float before = 0, after = 0;
    if (!leading || !trailing) {
        bool passed = false;
        for (const FragmentItem& other : content.fragments) {
            if (&other == &fragment)
                passed = true;
            else if (other.type == FragmentType::InlineBox && other.box == &box)
                (passed != reversed ? after : before) += (content.vertical ? other.height : other.width).toFloat();
        }
        (content.vertical ? whole.y : whole.x) -= before;
        (content.vertical ? whole.height : whole.width) += before + after;
        whole = snapped(whole);
    }
    const auto edges = [](const layout::BoxStrut& strut) {
        return BoxEdges { strut.top.toFloat(), strut.right.toFloat(), strut.bottom.toFloat(), strut.left.toFloat() };
    };
    BoxFrame frame { whole, whole, radiiFor(style, whole.width, whole.height).constrained(whole.width, whole.height), edges(box.border), edges(box.padding), edges(box.margin), false, false };
    frame.border = snappedBorders(frame.border);
    const bool sliced = !leading || !trailing;
    if (sliced) {
        constexpr float reach = 4096;
        const float start = leading ? reach : 0, end = trailing ? reach : 0;
        m_list.pushClip(content.vertical ? Rect { piece.x - reach, piece.y - start, piece.width + 2 * reach, piece.height + start + end }
            : Rect { piece.x - start, piece.y - reach, piece.width + start + end, piece.height + 2 * reach });
    }
    paintFrameDecorations(style, frame, false, [&] {
        for (const FragmentItem& text : content.fragments) {
            if (text.type != FragmentType::Text)
                continue;
            for (const Box* owner = content.items[text.item].box; owner && owner != &block; owner = owner->parent) {
                if (owner == &box) {
                    paintText(block, text, x, y, { TextPass::Silhouette, 0x000000ff });
                    break;
                }
            }
        }
    });
    if (sliced)
        m_list.popClip();
}

void Painter::paintBoxDecorations(Box& box, float x, float y)
{
    const ComputedStyle& style = box.computed();
    if (style.text().visibility != Keyword::Visible && style.text().visibility != Keyword::Invalid)
        return;
    const BoxFrame frame = snappedFrame(box, x, y);
    paintFrameDecorations(style, frame, box.has(layout::kBoxCollapsedBorder), [&] { paintTextSilhouette(box, x, y); });
    if (box.kind == BoxKind::Replaced)
        paintReplaced(box, toRect(x, y, box.width, box.height));
}

void Painter::paintReplaced(Box& box, const Rect& borderBox)
{
    if (static_cast<const layout::ReplacedBox&>(box).generatedImage) {
        const Rect target = snapped(borderBox);
        BoxImageCache transient;
        if (!target.isEmpty())
            paintGeneratedImage(m_list, imageSources(transient), static_cast<const layout::ReplacedBox&>(box), target);
        return;
    }
    const layout::ReplacedContent* replaced = m_context.replacedContent();
    PaintCache::ReplacedState* state = nullptr;
    if (m_documentCache) {
        state = m_documentCache->m_replaced.add(&box).value;
        *state = {};
        state->restorable = PaintCache::describeReplaced(box, replaced, state->content, &state->styles);
    }
    const auto contentBox = [&]() -> Rect {
        return { borderBox.x + (box.border.left + box.padding.left).toFloat(), borderBox.y + (box.border.top + box.padding.top).toFloat(),
            borderBox.width - (box.border.horizontal() + box.padding.horizontal()).toFloat(), borderBox.height - (box.border.vertical() + box.padding.vertical()).toFloat() };
    };
    if (box.node && dom::isElement(box.node) && isGauge(dom::asElement(box.node))) {
        paintGauge(m_list, dom::asElement(box.node), box.computed(), snapped(contentBox()), m_deviceScale);
        return;
    }
    if (box.node && dom::isElement(box.node) && dom::isFormControl(dom::asElement(box.node)) && paintFormControl(box, borderBox))
        return;
    if (!replaced || !box.node || !dom::isElement(box.node))
        return;
    dom::Element* element = dom::asElement(box.node);
    const Rect content = contentBox();
    if (content.isEmpty())
        return;
    if (element->node.ns == LXB_NS_SVG && dom::tagId(element) == LXB_TAG_SVG) {
        SvgDependencies* dependencies = nullptr;
        if (m_documentCache) {
            dependencies = m_documentCache->m_svgDependencies.add(&box).value;
            dependencies->styles.clear();
            dependencies->instances = false;
            dependencies->selfContained = true;
            dependencies->awaitsFile = false;
        }
        paintInlineSvg(element, content, m_list, m_deviceScale, m_resolver, m_context,
            m_documentCache ? &m_documentCache->svg : nullptr, dependencies, replaced);
        if (dependencies)
            m_awaitedImages += dependencies->awaitsFile;
        if (state)
            state->restorable = state->restorable && dependencies->selfContained;
        return;
    }
    if (dom::isHtml(element) && dom::tagId(element) == LXB_TAG_IFRAME) {
        replaced->paintFrame(element, m_list, snapped(content));
        return;
    }
    image::Image* picture = replaced->imageFor(element);
    if (!picture || !picture->isDecodable())
        return;
    const float density = replaced->imageDensity(element);
    float naturalWidth = static_cast<float>(picture->info().width) / density;
    float naturalHeight = static_cast<float>(picture->info().height) / density;
    Rect destination = content;
    const dom::ElementData* data = dom::data(element);
    const bool fillsScreen = data && (data->state & dom::kStateFullscreen) && dom::isHtml(element) && dom::tagId(element) == LXB_TAG_VIDEO;
    Keyword fit = fillsScreen ? Keyword::Contain : box.computed().box().objectFit;
    if (fit == Keyword::Contain || fit == Keyword::Cover || fit == Keyword::None || fit == Keyword::ScaleDown) {
        float scaleX = content.width / naturalWidth;
        float scaleY = content.height / naturalHeight;
        float scale = 1;
        if (fit == Keyword::Contain)
            scale = scaleX < scaleY ? scaleX : scaleY;
        else if (fit == Keyword::Cover)
            scale = scaleX > scaleY ? scaleX : scaleY;
        else if (fit == Keyword::ScaleDown)
            scale = scaleX < scaleY ? (scaleX < 1 ? scaleX : 1) : (scaleY < 1 ? scaleY : 1);
        destination.width = naturalWidth * scale;
        destination.height = naturalHeight * scale;
    }
    const style::Value* position = fillsScreen ? nullptr : box.computed().box().objectPosition.get();
    const bool positioned = position && position->kind == css::ValueKind::List && position->count == 2;
    destination.x += positioned ? lengthOf(position->items()[0], content.width - destination.width) : (content.width - destination.width) / 2;
    destination.y += positioned ? lengthOf(position->items()[1], content.height - destination.height) : (content.height - destination.height) / 2;
    const Radii radii = contentClip(box, borderBox).radii;
    const bool rounded = !radii.isZero();
    if (rounded)
        m_list.pushRoundedClip(snapped(content), radii);
    if (picture->info().format == image::ImageFormat::Svg)
        replaced->svgImages()->paint(*picture, snapped(destination), snapped(content), m_list, m_deviceScale);
    else
        m_list.drawImage(*picture, snapped(destination), snapped(content));
    if (rounded)
        m_list.popClip();
}

static u32 withOpacity(u32 color, float opacity)
{
    return (color & 0xffffff00u) | static_cast<u32>(lroundf((color & 0xff) * fminf(fmaxf(opacity, 0), 1)));
}

bool Painter::paintFormControl(Box& box, const Rect& borderBox)
{
    dom::Element* element = dom::asElement(box.node);
    u32 tag = dom::tagId(element);
    StringView type = dom::attribute(element, "type");
    if (type.equalsIgnoringAsciiCase("image"))
        return false;
    if (element == m_nativeEditor || tag == LXB_TAG_TEXTAREA)
        return true;
    bool disabled = dom::formControlDisabled(element);
    u32 color = disabled ? 0x888888ffu : box.computed().color();
    bool radio = type.equalsIgnoringAsciiCase("radio");
    if (radio || type.equalsIgnoringAsciiCase("checkbox")) {
        if (box.computed().rare().appearance == Keyword::None)
            return true;
        const Rect mark = snapped(borderBox);
        float radius = radio ? mark.width * 0.5f : 2;
        Radii outer { radius, radius, radius, radius, radius, radius, radius, radius };
        Rect inner { mark.x + 1, mark.y + 1, mark.width - 2, mark.height - 2 };
        float inside = radius > 1 ? radius - 1 : 0;
        Radii innerRadii { inside, inside, inside, inside, inside, inside, inside, inside };
        m_list.fillRoundedRect(mark, outer, disabled ? 0xeeeeeeffu : 0xffffffffu);
        m_list.fillRing(mark, outer, inner, innerRadii, color);
        if (dom::formControlChecked(element)) {
            if (radio) {
                Rect dot { mark.x + mark.width * 0.25f, mark.y + mark.height * 0.25f, mark.width * 0.5f, mark.height * 0.5f };
                float r = dot.width * 0.5f;
                m_list.fillRoundedRect(dot, { r, r, r, r, r, r, r, r }, color);
            } else {
                PolygonPoint points[6] = { { 0.16f, 0.5f }, { 0.3f, 0.38f }, { 0.44f, 0.58f }, { 0.77f, 0.18f }, { 0.91f, 0.3f }, { 0.44f, 0.85f } };
                for (PolygonPoint& point : points) {
                    point.x = mark.x + point.x * mark.width;
                    point.y = mark.y + point.y * mark.height;
                }
                m_list.fillPolygon(points, 6, color);
            }
        }
        return true;
    }
    Rect content { borderBox.x + (box.border.left + box.padding.left).toFloat(), borderBox.y + (box.border.top + box.padding.top).toFloat(), borderBox.width - (box.border.horizontal() + box.padding.horizontal()).toFloat(), borderBox.height - (box.border.vertical() + box.padding.vertical()).toFloat() };
    if (content.isEmpty())
        return true;
    Vector<char> value;
    dom::formControlValue(element, value);
    bool button = type.equalsIgnoringAsciiCase("submit") || type.equalsIgnoringAsciiCase("reset") || type.equalsIgnoringAsciiCase("button");
    if (value.isEmpty() && button && !dom::hasAttribute(element, "value")) {
        const StringView label = dom::buttonLabel(element);
        value.append(label.data(), label.length());
    }
    bool placeholder = value.isEmpty() && dom::hasAttribute(element, "placeholder");
    style::StyleRef placeholderStyle;
    u32 background = 0;
    if (placeholder) {
        StringView label = dom::attribute(element, "placeholder");
        value.append(label.data(), label.length());
        if (m_resolver.rules().hasAuthorPseudoRules(css::PseudoElement::Placeholder))
            placeholderStyle = m_resolver.resolvePseudoElement(element, css::PseudoElement::Placeholder, box.computed());
        if (placeholderStyle) {
            if (placeholderStyle->display() == Keyword::None || placeholderStyle->text().visibility != Keyword::Visible)
                return true;
            const float opacity = placeholderStyle->visual().opacity;
            color = withOpacity(placeholderStyle->text().webkitTextFillColor.resolve(placeholderStyle->color()), opacity);
            background = withOpacity(placeholderStyle->background().backgroundColor.resolve(placeholderStyle->color()), opacity);
        } else if (!disabled) {
            color = 0x757575ffu;
        }
    }
    const ComputedStyle& textStyle = placeholderStyle ? *placeholderStyle : box.computed();
    text::FontCascade& fonts = m_context.fontsFor(textStyle);
    text::Font* primary = fonts.primaryFont();
    if (!primary)
        return true;
    Vector<u16> units;
    if (placeholder || button)
        decodeUtf8ToUtf16(reinterpret_cast<const u8*>(value.data()), value.size(), units);
    else
        layout::fieldText(element, units);
    m_list.pushClip(content);
    if (tag == LXB_TAG_SELECT && box.computed().rare().appearance != Keyword::None) {
        float em = primary->size();
        float x = content.right() - em * 0.7f;
        float y = content.y + content.height * 0.5f;
        PolygonPoint points[] = { { x - em * 0.25f, y - em * 0.1f }, { x + em * 0.25f, y - em * 0.1f }, { x, y + em * 0.2f } };
        m_list.fillPolygon(points, 3, color);
        content.width -= em * 1.5f;
    }
    const css::Value* overflow = box.computed().box().textOverflow.get();
    const bool rtl = layout::readsRightToLeft(box, units, m_context);
    const bool elides = tag == LXB_TAG_INPUT && !button && !rtl && overflow && overflow->isKeyword(Keyword::Ellipsis);
    static constexpr u16 mark[] = { 0x2026 };
    float lineHeight = static_cast<float>(primary->metrics().lineSpacing);
    if (!(lineHeight > 0))
        lineHeight = primary->size() * 1.2f;
    float baseline = content.y + primary->metrics().ascent;
    if (tag != LXB_TAG_TEXTAREA)
        baseline += (content.height - primary->metrics().ascent - primary->metrics().descent) * 0.5f;
    u32 begin = 0;
    while (begin < units.size() && baseline - primary->metrics().ascent < content.bottom()) {
        u32 end = begin;
        while (end < units.size() && units[end] != '\n')
            ++end;
        Vector<text::ShapeResult> shaped;
        const float width = layout::shapeFieldLine(units, begin, end, rtl, fonts, m_context, shaped);
        const bool overflows = !placeholder && width > content.width && layout::isTextField(box);
        const float scrolled = overflows && rtl == box.has(layout::kBoxRtl) ? layout::fieldScroll(box, rtl ? content.width - width : width - content.width) : 0;
        text::ShapeResult marker;
        if (elides && !scrolled && width > content.width)
            m_context.shaper().shape(mark, 1, 0, 1, fonts, false, marker);
        const bool elided = marker.width > 0;
        const float limit = content.right() - marker.width / 64.0f;
        const Keyword align = button ? Keyword::Center : textStyle.text().textAlign;
        float pen = content.x - scrolled;
        if (!elided)
            pen += layout::fieldLineStart(box, align, content.width, width, rtl);
        if (background & 0xff)
            m_list.fillRect({ content.x, baseline - primary->metrics().ascent, content.width, lineHeight }, background);
        const auto paintGlyphs = [&](const text::ShapeResult& shape, float end) -> bool {
            for (const text::ShapedRun& run : shape.runs) {
                u32 count = 0;
                for (float next = pen; count < run.glyphCount; ++count) {
                    next += shape.glyphs[run.glyphStart + count].advance / 64.0f;
                    if (next > end)
                        break;
                }
                if (count) {
                    GlyphPosition* positions = m_list.glyphs(run.font->rasterFont(), color, count, content);
                    for (u32 index = 0; index < count; ++index) {
                        const text::ShapedGlyph& glyph = shape.glyphs[run.glyphStart + index];
                        positions[index] = { glyph.glyph, pen + glyph.offsetX / 64.0f, baseline - glyph.offsetY / 64.0f };
                        pen += glyph.advance / 64.0f;
                    }
                }
                if (count < run.glyphCount)
                    return false;
            }
            return true;
        };
        for (const text::ShapeResult& run : shaped) {
            if (!paintGlyphs(run, elided ? limit : HUGE_VALF))
                break;
        }
        if (elided)
            paintGlyphs(marker, HUGE_VALF);
        if (tag != LXB_TAG_TEXTAREA)
            break;
        begin = end + 1;
        baseline += lineHeight;
    }
    m_list.popClip();
    return true;
}

struct GlyphRange {
    u32 first;
    u32 last;
};

static GlyphRange glyphsBetween(const text::ShapeResult& shape, const text::ShapedRun& run, u32 start, u32 end)
{
    const u32 runEnd = run.glyphStart + run.glyphCount;
    if (!run.glyphCount)
        return { runEnd, runEnd };
    const auto* glyphs = shape.glyphs.data();
    const bool ascending = glyphs[run.glyphStart].cluster <= glyphs[runEnd - 1].cluster;
    const auto firstPast = [&](u32 from, u32 limit) {
        u32 low = from;
        u32 high = runEnd;
        while (low < high) {
            const u32 middle = low + (high - low) / 2;
            if (ascending ? glyphs[middle].cluster >= limit : glyphs[middle].cluster < limit)
                high = middle;
            else
                low = middle + 1;
        }
        return low;
    };
    const u32 first = firstPast(run.glyphStart, ascending ? start : end);
    return { first, firstPast(first, ascending ? end : start) };
}

void Painter::paintText(layout::BlockBox& block, const FragmentItem& fragment, float x, float y, const TextPaint& paint)
{
    InlineContent& content = *block.inlineContent;
    const InlineItem& item = content.items[fragment.item];
    const ComputedStyle& style = item.box->computed();
    if (style.text().visibility != Keyword::Visible && style.text().visibility != Keyword::Invalid)
        return;
    const text::ShapeResult* shape = fragment.shape;
    if (!shape || fragment.visibleStart >= fragment.visibleEnd)
        return;
    const bool plain = paint.pass == TextPass::Content;
    u32 color = plain ? style.text().webkitTextFillColor.resolve(style.color()) : paint.color;
    const bool vertical = content.vertical;
    const float left = x + fragment.x.toFloat(), top = y + fragment.y.toFloat();
    const float inlineSize = (vertical ? fragment.height : fragment.width).toFloat();
    const float blockSize = fragment.width.toFloat();
    const float baseline = vertical ? fragment.baseline.toFloat() : top + fragment.baseline.toFloat();
    Rect selectionBounds {};
    u32 selectionForeground = 0;
    if (plain && fragment.box && !m_selectedText.isEmpty()) {
        const auto* selection = m_selectedText.find(fragment.box->node);
        if (selection) {
            const auto& text = *layout::asText(fragment.box);
            const auto first = layout::renderedTextOffset(content, text, selection->start, false);
            const auto last = layout::renderedTextOffset(content, text, selection->end, true);
            if (first < fragment.end && last > fragment.start && first < last) {
                const auto region = layout::textFragmentRegion(content, fragment, first, last, false);
                selectionBounds = toRect(x + region.x.toFloat(), y + region.y.toFloat(), region.width, region.height);
                u32 background = 0x3875d7ff;
                selectionForeground = 0xffffffff;
                auto* parent = fragment.box->node ? fragment.box->node->parent : nullptr;
                if (m_marksFoundText) {
                    background = 0xb0b0b0ff;
                    selectionForeground = 0x000000ff;
                } else if (dom::isElement(parent)) {
                    auto pseudo = m_resolver.resolvePseudoElement(dom::asElement(parent), css::PseudoElement::Selection, style);
                    if (pseudo) {
                        const auto color = pseudo->background().backgroundColor.resolve(pseudo->color());
                        if (color & 0xff)
                            background = color;
                        selectionForeground = pseudo->color();
                    }
                }
                if (!selectionBounds.isEmpty())
                    m_list.fillRect(selectionBounds, background);
            }
        }
    }
    const float penStart = vertical ? 0 : left;
    const PlaneTransform sideways = content.sidewaysLeft ?
        PlaneTransform { 0, -1, 1, 0, left, top + inlineSize } :
        PlaneTransform { 0, 1, -1, 0, left + blockSize, top };
    Arena& scratch = m_context.scratch();
    Arena::Marker marker = scratch.mark();
    u32 length = fragment.end - fragment.start;
    u32* clusterEnds = static_cast<u32*>(scratch.allocate((length + 1) * sizeof(u32), alignof(u32)));
    u8* starts = static_cast<u8*>(scratch.allocate(length + 1, 1));
    for (u32 offset = 0; offset < length; ++offset)
        starts[offset] = 0;
    for (const text::ShapedRun& run : shape->runs) {
        const auto range = glyphsBetween(*shape, run, fragment.start, fragment.end);
        for (u32 index = range.first; index < range.last; ++index)
            starts[shape->glyphs[index].cluster - fragment.start] = 1;
    }
    u32 next = fragment.end;
    for (u32 offset = length; offset > 0; --offset) {
        clusterEnds[offset - 1] = next;
        if (starts[offset - 1])
            next = fragment.start + offset - 1;
    }
    float pen = penStart;
    float expansion = fragment.expansion.toFloat();
    const bool truncated = fragment.visibleStart > fragment.start || fragment.visibleEnd < fragment.end;
    float visibleFrom = penStart + inlineSize;
    float visibleTo = penStart;
    for (const text::ShapedRun& run : shape->runs) {
        const auto range = glyphsBetween(*shape, run, fragment.start, fragment.end);
        if (range.first == range.last)
            continue;
        u32 count = 0;
        for (u32 index = range.first; index < range.last; ++index) {
            const u32 cluster = shape->glyphs[index].cluster;
            if (cluster >= fragment.visibleStart && cluster < fragment.visibleEnd)
                ++count;
        }
        float size = run.font->size();
        const bool rotate = count && vertical && !run.upright;
        if (rotate)
            m_list.pushTransform(sideways);
        Rect bounds = vertical && run.upright ?
            Rect { left - size, top - size, blockSize + size * 2, inlineSize + size * 2 } :
            Rect { penStart - size, baseline - size * 2, inlineSize + size * 2, size * 3 };
        GlyphPosition* positions = count && (color & 0xff) ? m_list.glyphs(run.font->rasterFont(), color, count, bounds) : nullptr;
        u32 written = 0;
        u32 index = range.first;
        const u32 end = range.last;
        while (index < end) {
            u32 cluster = shape->glyphs[index].cluster;
            u32 clusterEnd = index + 1;
            while (clusterEnd < end && shape->glyphs[clusterEnd].cluster == cluster)
                ++clusterEnd;
            float glyphPen = pen;
            const bool visible = cluster >= fragment.visibleStart && cluster < fragment.visibleEnd;
            for (u32 glyph = index; visible && positions && glyph < clusterEnd; ++glyph) {
                const text::ShapedGlyph& shaped = shape->glyphs[glyph];
                if (vertical && run.upright) {
                    positions[written++] = { shaped.glyph, left + blockSize / 2 + shaped.offsetX / 64.0f,
                        top + glyphPen - shaped.offsetY / 64.0f };
                } else {
                    positions[written++] = { shaped.glyph, glyphPen + shaped.offsetX / 64.0f, baseline - shaped.offsetY / 64.0f };
                }
                glyphPen += shaped.advance / 64.0f;
            }
            u32 logicalEnd = clusterEnds[cluster - fragment.start];
            float width = layout::itemWidth(item, cluster, logicalEnd).toFloat();
            for (u32 position = cluster; position < logicalEnd; ++position) {
                if (content.text[position] == ' ')
                    width += expansion;
            }
            if (visible) {
                visibleFrom = fminf(visibleFrom, pen);
                visibleTo = fmaxf(visibleTo, pen + width);
            }
            pen += width;
            index = clusterEnd;
        }
        if (rotate)
            m_list.popTransform();
    }
    scratch.rewind(marker);
    if (paint.pass == TextPass::Selected)
        return;
    if (!selectionBounds.isEmpty()) {
        m_list.pushClip(selectionBounds);
        paintText(block, fragment, x, y, { TextPass::Selected, selectionForeground });
        m_list.popClip();
    }

    const Box* owner = decoratedBox(block, item.box->parent);
    if (!owner)
        return;
    if (vertical)
        m_list.pushTransform(sideways);
    const float lineStart = truncated ? visibleFrom : penStart;
    const float lineSize = truncated ? visibleTo - visibleFrom : inlineSize;
    for (; owner; owner = decoratedBox(block, owner->parent))
        paintDecorationLines(block, *owner, lineStart, vertical ? baseline : y + decorationBaseline(content, fragment, *owner), lineSize, plain ? nullptr : &paint.color);
    if (vertical)
        m_list.popTransform();
}

const Box* Painter::decoratedBox(const layout::BlockBox& block, const Box* box)
{
    const auto decorates = [](const Box& candidate) {
        const style::Value* line = candidate.computed().box().textDecorationLine.get();
        return line && !line->isKeyword(Keyword::None);
    };
    for (; box && box != &block && box->kind == BoxKind::Inline; box = box->parent) {
        if (decorates(*box))
            return box;
    }
    const auto search = [&](const Box* candidate) -> const Box* {
        for (; candidate && candidate->kind != BoxKind::Viewport; candidate = candidate->parent) {
            if (decorates(*candidate))
                return candidate;
            if (candidate->isOutOfFlow() || candidate->isFloating() || candidate->isAtomicInline())
                break;
        }
        return nullptr;
    };
    if (box != &block)
        return box && (box->isOutOfFlow() || box->isFloating() || box->isAtomicInline()) ? nullptr : search(box);
    if (m_decorationBlock != &block) {
        m_decorationBlock = &block;
        m_decorationOwner = search(&block);
    }
    return m_decorationOwner;
}

float Painter::decorationBaseline(const InlineContent& content, const FragmentItem& fragment, const Box& owner)
{
    const FragmentItem* first = content.fragments.data();
    for (const FragmentItem* item = &fragment; item > first;) {
        --item;
        if (item->type == FragmentType::Line) {
            if (owner.kind != BoxKind::Inline)
                return (item->y + item->baseline).toFloat();
            break;
        }
        if (item->type == FragmentType::InlineBox && item->box == &owner)
            return (item->y + item->baseline).toFloat();
    }
    return (fragment.y + fragment.baseline).toFloat();
}

void Painter::paintDecorationLines(const layout::BlockBox& block, const Box& owner, float start, float baseline, float length, const u32* silhouette)
{
    const ComputedStyle& style = owner.computed();
    text::Font* font = m_context.fontsFor(owner.kind == BoxKind::Inline ? style : block.computed()).primaryFont();
    if (!font || !(length > 0))
        return;
    const text::FontMetrics& metrics = font->metrics();
    const style::Length& requested = style.box().textDecorationThickness;
    const float natural = requested.isKeyword(Keyword::FromFont) ? metrics.underlineThickness : requested.isKeyword() ? font->size() / 10 : requested.resolve(font->size());
    const float thickness = snappedBorder(fmaxf(1, natural));
    const style::Length& offset = style.text().textUnderlineOffset;
    const style::Value* position = style.text().textUnderlinePosition.get();
    const bool measured = offset.isKeyword() || (position && position->isKeyword(Keyword::FromFont));
    const float underline = (measured ? metrics.underlinePosition : 0) + (offset.isKeyword() ? 0 : offset.resolve(font->size()));
    const u32 color = silhouette ? *silhouette : style.box().textDecorationColor.resolve(style.text().webkitTextFillColor.resolve(style.color()));
    const Keyword pattern = style.box().textDecorationStyle;
    const auto draw = [&](float top, float away) {
        const float middle = top + thickness / 2;
        switch (pattern) {
        case Keyword::Double:
            m_list.fillRect({ start, top, length, thickness }, color);
            m_list.fillRect({ start, top + away * (thickness + 1), length, thickness }, color);
            break;
        case Keyword::Dotted:
        case Keyword::Dashed: {
            const PolygonPoint path[2] = { { start, middle }, { start + length, middle } };
            strokePattern(path, 2, thickness, color, pattern == Keyword::Dotted, false);
            break;
        }
        case Keyword::Wavy:
            strokeWave(start, middle + (away > 0 ? thickness : 0), length, thickness, color);
            break;
        default:
            m_list.fillRect({ start, top, length, thickness }, color);
            break;
        }
    };
    const style::Value* root = style.box().textDecorationLine.get();
    const style::Value* values = root->kind == css::ValueKind::List ? root->items() : root;
    const u32 count = root->kind == css::ValueKind::List ? root->count : 1;
    for (u32 index = 0; index < count; ++index) {
        if (values[index].isKeyword(Keyword::Underline))
            draw(roundf(baseline + underline), 1);
        else if (values[index].isKeyword(Keyword::Overline))
            draw(roundf(baseline - metrics.roundedAscent), -1);
        else if (values[index].isKeyword(Keyword::LineThrough))
            draw(roundf(baseline - metrics.strikeoutPosition), 1);
    }
}

void Painter::strokeWave(float start, float middle, float length, float thickness, u32 color)
{
    constexpr u32 stepsPerWave = 8, maximumSteps = 128;
    const float wave = 1 + 2 * roundf(2 * thickness + 0.5f), height = (0.5f + roundf(3 * thickness + 0.5f)) * 0.2887f, half = thickness / 2;
    const u32 total = static_cast<u32>(fminf(ceilf(length / wave * stepsPerWave), 1 << 16));
    const float step = length / total;
    for (u32 first = 0; first < total; first += maximumSteps) {
        const u32 count = min(maximumSteps, total - first);
        PolygonPoint outline[2 * (maximumSteps + 1)];
        for (u32 index = 0; index <= count; ++index) {
            const float along = (first + index) * step, angle = along / wave * 2 * kPi;
            const float slope = height * 2 * kPi / wave * cosf(angle), scale = half / sqrtf(1 + slope * slope);
            const float x = start + along, y = middle + height * sinf(angle);
            outline[index] = { x + slope * scale, y - scale };
            outline[2 * count + 1 - index] = { x - slope * scale, y + scale };
        }
        m_list.fillPolygon(outline, 2 * (count + 1), color);
    }
}

void Painter::paintTextShadows(layout::BlockBox& block, const FragmentItem& fragment, float x, float y)
{
    const InlineItem& item = block.inlineContent->items[fragment.item];
    const style::TreeRef& tree = item.box->computed().text().textShadow;
    if (!tree.get() || tree.get()->isKeyword())
        return;
    Vector<TextShadow, Pool::Raster> shadows;
    collectTextShadows(item.box->computed(), m_context.scratch(), shadows);
    text::Font* font = item.fonts ? item.fonts->primaryFont() : nullptr;
    const float margin = font ? font->size() : 0;
    for (const TextShadow& shadow : shadows) {
        const float left = x + shadow.x, top = y + shadow.y;
        if (!(shadow.sigma > 0)) {
            paintText(block, fragment, left, top, { TextPass::Silhouette, shadow.color });
            continue;
        }
        const FilterStep step { FilterKind::Shadow, shadow.color, { shadow.sigma } };
        const Rect bounds = outset(toRect(left + fragment.x.toFloat(), top + fragment.y.toFloat(), fragment.width, fragment.height), margin, margin);
        m_list.beginFilter(&step, 1, &bounds);
        paintText(block, fragment, left, top, { TextPass::Silhouette, 0x000000ff });
        m_list.endFilter();
    }
}

void Painter::enterClips(const PaintClips& clips, i32 index, EntryClips& entered)
{
    if (index < 0)
        return;
    const PaintClip& clip = clips[static_cast<usize>(index)];
    enterClips(clips, clip.parent, entered);
    const RoundedClip shape = clipOf(clip, entered.scrollX, entered.scrollY);
    if (shape.radii.isZero())
        m_list.pushClip(snapped(shape.rect));
    else
        m_list.pushRoundedClip(snapped(shape.rect), shape.radii);
    entered = { index, entered.count + 1, entered.scrollX, entered.scrollY };
}

void Painter::paintEntry(const PaintEntry& entry, float scrollX, float scrollY)
{
    if (entry.box->kind == BoxKind::Inline)
        paintInlineContent(*layout::asBlock(&inlineLayerContainer(*entry.box)), entry.x - scrollX, entry.y - scrollY, entry.box);
    else
        paintStackingContext(*entry.box, entry.x - scrollX, entry.y - scrollY);
}

void Painter::paintDepthEntry(const PaintEntry& entry, const PaintClips& clips, const PlaneTransform& transform, const DepthClip* depthClips)
{
    Vector<const PaintClip*, Pool::Raster> chain;
    for (i32 index = entry.clip; index >= 0; index = clips[static_cast<usize>(index)].parent)
        chain.push(&clips[static_cast<usize>(index)]);
    Vector<DepthClip, Pool::Raster> entered;
    entered.reserve(chain.size());
    float shiftX = 0, shiftY = 0;
    while (!chain.isEmpty()) {
        const PaintClip& clip = *chain.takeLast();
        const RoundedClip shape = clipOf(clip, shiftX, shiftY);
        entered.push({ depthClips, transform, snapped(shape.rect), shape.radii });
        depthClips = &entered.last();
    }
    paintStackingContext(*entry.box, entry.x - shiftX, entry.y - shiftY, true, depthClips);
}

void Painter::paintInlineContent(layout::BlockBox& block, float x, float y, const Box* layer)
{
    InlineContent* content = block.inlineContent;
    if (!content || (m_nativeEditor && block.has(layout::kBoxGenerated) && block.node == &m_nativeEditor->node))
        return;
    const auto paintRun = [&](const FragmentItem& fragment, float left, float top) {
        float opacity = 1;
        for (const Box* owner = content->items[fragment.item].box->parent; owner && owner->kind == BoxKind::Inline; owner = owner->parent)
            opacity *= owner->computed().visual().opacity;
        if (opacity <= 0)
            return;
        if (opacity < 1)
            m_list.beginLayer(opacity);
        paintTextShadows(block, fragment, left, top);
        paintText(block, fragment, left, top, { TextPass::Content, 0 });
        if (opacity < 1)
            m_list.endLayer();
    };
    bool outlined = false;
    for (const FragmentItem& fragment : content->fragments) {
        const Box* ancestor = fragment.type == FragmentType::InlineBox ? fragment.box : fragment.box ? fragment.box->parent : nullptr;
        if (inlineLayerOf(fragment.type == FragmentType::Text ? content->items[fragment.item].box->parent : ancestor) != layer)
            continue;
        LayoutUnit offsetX, offsetY;
        layout::LayoutEngine::inlineStickyOffset(ancestor, m_scrollX, m_scrollY, offsetX, offsetY);
        for (const Box* container = ancestor; container && container->kind == BoxKind::Inline; container = container->parent) {
            if (container->has(layout::kBoxSticky))
                m_list.noteAttachedSticky();
        }
        const float fragmentX = x + offsetX.toFloat();
        const float fragmentY = y + offsetY.toFloat();
        switch (fragment.type) {
        case FragmentType::InlineBox:
            paintInlineDecorations(block, fragment, fragmentX, fragmentY);
            outlined = outlined || fragment.box->computed().border().outlineStyle != Keyword::None;
            break;
        case FragmentType::Text:
            paintRun(fragment, fragmentX, fragmentY);
            break;
        case FragmentType::Atomic:
            if (!(fragment.flags & layout::kFragmentEllipsized) && !paintsAsPositioned(*fragment.box))
                paintStackingContext(*fragment.box, fragmentX + fragment.box->x.toFloat(), fragmentY + fragment.box->y.toFloat());
            break;
        case FragmentType::Line:
            break;
        }
    }
    for (const FragmentItem& fragment : content->fragments) {
        if (!outlined || fragment.type != FragmentType::InlineBox || inlineLayerOf(fragment.box) != layer)
            continue;
        LayoutUnit offsetX, offsetY;
        layout::LayoutEngine::inlineStickyOffset(fragment.box, m_scrollX, m_scrollY, offsetX, offsetY);
        const Rect rect = toRect(x + (offsetX + fragment.x).toFloat(), y + (offsetY + fragment.y).toFloat(), fragment.width, fragment.height);
        paintOutline(fragment.box->computed(), snapped(rect), radiiFor(fragment.box->computed(), rect.width, rect.height).constrained(rect.width, rect.height));
    }
    if (layer)
        return;
    for (const FragmentItem& ellipsis : content->ellipses)
        paintRun(ellipsis, x, y);
}

void Painter::pushDepthClips(const DepthClip* clip)
{
    if (!clip)
        return;
    pushDepthClips(clip->parent);
    m_list.pushWorldTransform(clip->transform);
    if (clip->radii.isZero())
        m_list.pushClip(clip->rect);
    else
        m_list.pushRoundedClip(clip->rect, clip->radii);
    m_list.popTransform();
}

void Painter::popDepthClips(const DepthClip* clip)
{
    for (; clip; clip = clip->parent)
        m_list.popClip();
}

template <class Draw> void Painter::paintPart(Box& box, float x, float y, PaintCache::Part part, Draw draw)
{
    if (!m_cache || !box.supportsPaintRecords() || box.has(layout::kBoxNeedsLayout | layout::kBoxChildNeedsLayout)) {
        draw();
        return;
    }
    auto& recorded = static_cast<layout::PaintRecordBox&>(box);
    auto recordSlot = [](layout::PaintRecordBox& owner, PaintCache::Part phase) -> u32& {
        return phase == PaintCache::Part::Decorations ? owner.decorationRecord : owner.contentRecord;
    };
    u32& slot = recordSlot(recorded, part);
    auto& records = m_cache->m_records;
    const usize start = m_list.size();
    const u32 first = static_cast<u32>(records.size());
    if (m_previous && m_cache->m_valid && slot && slot <= m_previousRecords.size()) {
        const u32 index = slot - 1;
        const auto& saved = m_previousRecords[index];
        if (saved.box == &box && saved.part == part && saved.x == x && saved.y == y && !(saved.awaitsImages && m_styleImagesArrived)) {
            if (saved.start != saved.end)
                m_list.appendRange(*m_previous, saved.start, saved.end);
            m_awaitedImages += saved.awaitsImages;
            records.append(m_previousRecords.data() + index, saved.next - index);
            for (usize i = first; i < records.size(); ++i) {
                auto& record = records[i];
                recordSlot(*record.box, record.part) = static_cast<u32>(i + 1);
                record.start = start + (record.start - saved.start);
                record.end = start + (record.end - saved.start);
                record.next = first + (record.next - index);
            }
            m_reusedBytes += saved.end - saved.start;
            ++m_reusedParts;
            if (part == PaintCache::Part::Layer)
                ++m_reusedLayers;
            return;
        }
    }
    slot = first + 1;
    const u32 awaited = m_awaitedImages;
    records.push({ &recorded, x, y, start, start, 0, part, false });
    draw();
    const bool context = part == PaintCache::Part::Context || part == PaintCache::Part::Layer;
    if (start == m_list.size()) {
        for (usize i = first + context; i < records.size(); ++i)
            recordSlot(*records[i].box, records[i].part) = 0;
        records.resize(first + context);
        if (!context)
            return;
    }
    records[first].end = m_list.size();
    records[first].next = static_cast<u32>(records.size());
    records[first].awaitsImages = m_awaitedImages != awaited;
}

void Painter::paintStackingContext(Box& box, float x, float y, bool inDepthGroup, const DepthClip* depthClips)
{
    if (layout::hasBoxTransform(box) || box.has(layout::kBoxFixed)) {
        paintContextContents(box, x, y, inDepthGroup, depthClips, true);
        return;
    }
    paintPart(box, x, y, PaintCache::Part::Context, [&] {
        paintContextContents(box, x, y, inDepthGroup, depthClips, false);
    });
}

bool Painter::detachSticky(const Box& box, bool inDepthGroup, StickySurface& sticky, float& scrollX, float& scrollY)
{
    layout::StickyConstraint constraint;
    if (!layout::LayoutEngine::stickyConstraint(box, m_scrollX, m_scrollY, constraint)) {
        m_list.noteAttachedSticky();
        return false;
    }
    sticky = { anchorIdentity(box), 0, stickyRange(constraint.horizontal), stickyRange(constraint.vertical) };
    if (!sticky.horizontal.moves() && !sticky.vertical.moves())
        return false;
    const bool nested = constraint.port->kind != BoxKind::Viewport;
    if (!m_dynamicFixed || inDepthGroup || !box.node || !m_worldTransform.isIdentity() || containsFixed(box)
        || (nested && !dom::isElement(constraint.port->node))) {
        m_list.noteAttachedSticky();
        return false;
    }
    if (nested) {
        sticky.port = scrollerIdentity(dom::asElement(constraint.port->node));
        layout::LayoutEngine::scrollOffset(*constraint.port, scrollX, scrollY);
    }
    return true;
}

void Painter::paintContextContents(Box& box, float x, float y, bool inDepthGroup, const DepthClip* depthClips, bool layerContent)
{
    layout::LayoutUnit translateX, translateY;
    layout::LayoutEngine::stickyOffset(box, m_scrollX, m_scrollY, translateX, translateY);
    x += translateX.toFloat();
    y += translateY.toFloat();
    const ComputedStyle& style = box.computed();
    float opacity = style.visual().opacity;
    style::VisualMotion motion {};
    const bool animated = m_documentCache && box.node && !box.has(layout::kBoxGenerated) && dom::isElement(box.node)
        && m_resolver.visualMotion(dom::asElement(box.node), css::PseudoElement::None, motion);
    if (opacity <= 0 && !animated) {
        if (box.node && !inDepthGroup && !depthClips) {
            m_list.beginSurface(surfaceIdentity(box), m_worldTransform, 0, false);
            m_list.endSurface();
        }
        return;
    }
    const auto* ancestor = m_spatialContext;
    auto context = layout::LayoutEngine::spatialContext(box, m_scrollX, m_scrollY, ancestor);
    StickySurface sticky {};
    float portX = m_scrollX, portY = m_scrollY;
    const bool detached = box.has(layout::kBoxSticky) && detachSticky(box, inDepthGroup || depthClips, sticky, portX, portY);
    if (detached) {
        x -= translateX.toFloat();
        y -= translateY.toFloat();
        context.transform = SpatialTransform::translation(-translateX.toFloat(), -translateY.toFloat()) * context.transform;
    }
    const auto spatial = m_dynamicFixed ? context.transform : context.viewportTransform(m_scrollX, m_scrollY);
    const bool hiddenBack = style.visual().backfaceVisibility == Keyword::Hidden && spatial.backFacing();
    const bool preserve = layout::preserves3D(box);
    if (hiddenBack && !preserve)
        return;
    const bool depthDependent = preserve || inDepthGroup || depthClips || layout::hasPerspective(box);
    const auto projected = spatial.project();
    const bool local = layerContent && m_cache && !depthDependent && projected.affine();
    if (local) {
        x = 0;
        y = 0;
        context.transform = SpatialTransform {};
        context.fixed = false;
        context.localOrigin = &box;
    }
    const PlaneTransform transform = local ? projected : projected * PlaneTransform::translation(-x, -y);
    PlaneTransform inverse;
    if (!transform.inverse(inverse) && !preserve
        && !(animated && local && m_documentCache->delegatesAnimation(dom::asElement(box.node))))
        return;
    if (detached)
        m_list.beginSticky(sticky, portX, portY);
    m_spatialContext = &context;
    const auto previousTransform = m_worldTransform;
    const bool transformed = transform != previousTransform;
    bool fixed = m_dynamicFixed && !m_inFixedContext && layout::isViewportFixed(box);
    if (fixed) {
        m_inFixedContext = true;
        const auto& surround = box.computed().surround();
        m_list.beginFixed(anchorIdentity(box), surround.top.isAuto() && !surround.bottom.isAuto());
    }
    if (preserve && !inDepthGroup)
        m_list.beginDepthGroup();
    if (preserve || inDepthGroup)
        m_list.depthSurface(spatial.depthPlane());
    pushDepthClips(depthClips);
    const bool layer = opacity < 1;
    const bool surface = box.node && !depthDependent && (transformed || local || layer || animated);
    if (surface) {
        m_list.beginSurface(surfaceIdentity(box), transform, opacity, local);
        if (animated)
            animateSurface(box, motion, transform, opacity, local);
    } else if (transformed) {
        m_list.pushWorldTransform(transform);
    }
    m_worldTransform = transform;
    PaintCache* parentCache = m_cache;
    if (local) {
        if (!surface)
            m_list.append(Op::BeginTransformSpace, 0);
        m_worldTransform = PlaneTransform {};
    } else if (transformed || depthDependent || fixed) {
        m_cache = nullptr;
    }
    if (layer && !surface)
        m_list.beginLayer(opacity);
    DepthClip ownClip { depthClips, transform, {}, {} };
    PaintLists localOrder;
    PaintLists& lists = m_cache && box.kind == BoxKind::Viewport ? m_cache->m_viewportOrder : localOrder;
    const bool masked = !preserve && box.kind != BoxKind::Viewport && hasMask(style);
    const bool shaped = !preserve && box.kind != BoxKind::Viewport && hasClipPath(style);
    FilterSteps steps;
    if (!preserve && box.kind != BoxKind::Viewport)
        collectFilterSteps(style, m_context.scratch(), steps);
    auto draw = [&] {
        const auto paintBody = [&] {
            if (!steps.isEmpty())
                m_list.beginFilter(steps.data(), static_cast<u32>(steps.size()));
            paintContextBody(box, x, y, hiddenBack, preserve, !depthDependent, ownClip, lists);
            if (!steps.isEmpty())
                m_list.endFilter();
        };
        if (!masked && !shaped) {
            paintBody();
            return;
        }
        BoxFrame frame = frameFor(box, x, y);
        frame.coversCanvas = false;
        ClipShape shape;
        if (shaped)
            beginClipPath(m_list, style, frame, shape);
        if (masked)
            beginMask(m_list, frame);
        paintBody();
        if (masked) {
            BoxImageCache transient;
            endMask(m_list, imageSources(transient), style, frame);
        }
        if (shaped)
            endClipPath(m_list, shape);
    };
    if (local)
        paintPart(box, x, y, PaintCache::Part::Layer, draw);
    else
        draw();
    if (surface) {
        m_list.endSurface();
    } else {
        if (layer)
            m_list.endLayer();
        if (local)
            m_list.append(Op::EndTransformSpace, 0);
        if (transformed)
            m_list.popTransform();
    }
    m_worldTransform = previousTransform;
    popDepthClips(depthClips);
    if (preserve) {
        const bool clips = box.has(layout::kBoxClipsOverflow | layout::kBoxClippedTableSpan) && box.kind != BoxKind::Viewport;
        for (const PaintEntry& entry : lists.positioned)
            paintDepthEntry(entry, lists.clips, transform, clips ? &ownClip : depthClips);
        if (!inDepthGroup)
            m_list.endDepthGroup();
    }
    if (fixed) {
        m_list.endFixed();
        m_inFixedContext = false;
    }
    if (detached)
        m_list.endSurface();
    m_cache = parentCache;
    m_spatialContext = ancestor;
}

bool Painter::sampleMotion(Box& box, PaintCache::Motion& motion, const style::VisualTimeline& timeline, style::VisualPart part, bool local)
{
    auto* element = dom::asElement(box.node);
    auto& points = part == style::VisualPart::Shift ? motion.shift : motion.shape;
    const auto sample = [&](MotionPoint& point) {
        const u64 started = platform::monotonicMicroseconds();
        const auto style = m_resolver.visualStyleAt(element, css::PseudoElement::None,
            timeline.start + timeline.duration * fmin(point.time, kLastMotionFraction), part);
        m_documentCache->m_motionTime += platform::monotonicMicroseconds() - started;
        if (!style)
            return false;
        const auto spatial = layout::styleSpatialTransform(style->visual(), motion.reference);
        point.transform = spatial.project();
        if (!point.transform.affine() || (box.computed().visual().backfaceVisibility == Keyword::Hidden && spatial.backFacing())
            || (!local && !point.transform.isIdentity())) {
            motion.unsupported = true;
            return false;
        }
        point.opacity = clamp(style->visual().opacity, 0.0f, 1.0f);
        point.sampled = true;
        return true;
    };
    const auto exhausted = [&] { return m_documentCache->m_motionTime >= kMotionTimePerPaint; };
    if (points.isEmpty()) {
        Vector<float, Pool::Style> stops;
        if (timeline.uniform) {
            m_resolver.visualStops(element, css::PseudoElement::None, part, stops);
        } else {
            const u32 count = static_cast<u32>(clamp(ceil(timeline.duration / kMotionGrid), 1.0, static_cast<double>(kMaximumMotionPoints - 1)));
            for (u32 index = 1; index < count; ++index)
                stops.push(static_cast<float>(index) / count);
        }
        const bool reversed = timeline.direction == Keyword::Reverse || timeline.direction == Keyword::AlternateReverse;
        points.emplace();
        points.emplace().time = 1;
        for (const float stop : stops) {
            const float time = reversed ? 1 - stop : stop;
            usize index = 0;
            while (index < points.size() && points[index].time < time)
                ++index;
            if (index == points.size() || points[index].time == time)
                continue;
            MotionPoint point;
            point.time = time;
            points.insert(index, point);
        }
    }
    for (auto& point : points) {
        if (!point.sampled && (exhausted() || !sample(point)))
            return false;
    }
    const float linear = kMotionReach / fmaxf(1, fmaxf(motion.reference.width, motion.reference.height));
    for (usize index = 0; index + 1 < points.size();) {
        const float gap = points[index + 1].time - points[index].time;
        if (points[index].settled || points.size() >= kMaximumMotionPoints || gap * timeline.duration < 2 * kMotionStep) {
            ++index;
            continue;
        }
        if (exhausted())
            return false;
        const auto straight = [&](float fraction, MotionPoint& point, bool& result) {
            const auto expected = between(points[index], points[index + 1], fraction);
            point.time = expected.time;
            if (!sample(point))
                return false;
            result = nearMotion(expected, point, linear, kMotionReach, kMotionFade);
            return true;
        };
        MotionPoint middle, aside;
        bool settled = false;
        if (!straight(0.5f, middle, settled) || (settled && !straight(0.27f, aside, settled)))
            return false;
        if (settled)
            points[index++].settled = true;
        else
            points.insert(index + 1, middle);
    }
    return true;
}

void Painter::animateSurface(Box& box, const style::VisualMotion& visualMotion, const PlaneTransform& transform, float opacity, bool local)
{
    const auto& visual = box.computed().visual();
    if (visual.transformBox == Keyword::ContentBox || visual.transformBox == Keyword::FillBox || local != layout::hasBoxTransform(box))
        return;
    auto& motion = *m_documentCache->m_motions.add(surfaceIdentity(box)).value;
    const bool delegated = motion.delegated;
    motion.delegated = false;
    motion.pass = m_documentCache->m_motionPass;
    const PlaneRect reference { 0, 0, box.width.toFloat(), box.height.toFloat() };
    const SurfaceTimeline shape = surfaceTimeline(visualMotion.shape);
    const SurfaceTimeline shift = visualMotion.split ? surfaceTimeline(visualMotion.shift) : SurfaceTimeline {};
    if (!motion.animation || !sameTimeline(motion.animation->shape, shape) || !sameTimeline(motion.animation->shift, shift)
        || motion.reference.width != reference.width || motion.reference.height != reference.height) {
        motion.animation = SurfaceAnimation::create();
        motion.animation->shape = shape;
        motion.animation->shift = shift;
        motion.reference = reference;
        motion.shape.clear();
        motion.shift.clear();
        motion.unsupported = false;
    }
    if (motion.unsupported)
        return;
    auto& animation = *motion.animation;
    const auto part = visualMotion.split ? style::VisualPart::Shape : style::VisualPart::All;
    if (animation.times.isEmpty()) {
        if (!sampleMotion(box, motion, visualMotion.shape, part, local)
            || (visualMotion.split && !sampleMotion(box, motion, visualMotion.shift, style::VisualPart::Shift, local)))
            return;
        if (visualMotion.split) {
            const auto rest = m_resolver.visualStyleAt(dom::asElement(box.node), css::PseudoElement::None, shift.start, style::VisualPart::Base);
            if (!rest)
                return;
            const PlaneTransform base = layout::styleSpatialTransform(rest->visual(), reference).project();
            float left = 0, top = 0, right = 0, bottom = 0;
            for (auto& point : motion.shift) {
                const float x = point.transform.e - base.e, y = point.transform.f - base.f;
                point.transform = PlaneTransform::translation(x, y);
                point.opacity = 1;
                animation.shiftTimes.push(point.time);
                animation.shifts.push({ x, y });
                left = fminf(left, x);
                top = fminf(top, y);
                right = fmaxf(right, x);
                bottom = fmaxf(bottom, y);
            }
            animation.shiftReach = { left, top, right - left, bottom - top };
        }
        for (const auto& point : motion.shape) {
            animation.times.push(point.time);
            animation.transforms.push(point.transform);
            animation.opacities.push(point.opacity);
        }
    }
    const PlaneTransform current = local ? layout::boxTransform(box) : PlaneTransform {};
    PlaneTransform inverse;
    if (!current.affine() || !transform.affine())
        return;
    if (current.inverse(inverse)) {
        const PlaneTransform outer = transform * inverse;
        const auto close = [](float a, float b, float tolerance) { return fabsf(a - b) <= tolerance; };
        if (!delegated || !close(outer.a, motion.outer.a, 0.001f) || !close(outer.b, motion.outer.b, 0.001f)
            || !close(outer.c, motion.outer.c, 0.001f) || !close(outer.d, motion.outer.d, 0.001f)
            || !close(outer.e, motion.outer.e, 0.1f) || !close(outer.f, motion.outer.f, 0.1f))
            motion.outer = outer;
    } else if (!delegated) {
        return;
    }
    const double sampled = m_resolver.animationSampleTime(dom::asElement(box.node));
    MotionPoint expected, offset;
    if (motionAt(motion.shape, shape, sampled, expected) && (!visualMotion.split || motionAt(motion.shift, shift, sampled, offset))) {
        expected.transform = offset.transform * expected.transform;
        MotionPoint shown;
        shown.transform = current;
        shown.opacity = opacity;
        if (!nearMotion(expected, shown, 0.05f, 2, 0.05f)) {
            motion.animation.reset();
            return;
        }
    }
    motion.delegated = true;
    m_list.animateSurface(surfaceIdentity(box), motion.outer, motion.animation);
}

void Painter::paintContextBody(Box& box, float x, float y, bool hiddenBack, bool preserve, bool flat, DepthClip& ownClip, PaintLists& lists)
{
    const float boxX = x, boxY = y;
    if (!hiddenBack && box.kind != BoxKind::Viewport)
        paintBoxDecorations(box, x, y);
    bool clips = box.has(layout::kBoxClipsOverflow | layout::kBoxClippedTableSpan) && box.kind != BoxKind::Viewport;
    RoundedClip clip {};
    if (clips) {
        clip = overflowClip(box, x, y);
        clip.rect = snapped(clip.rect);
        ownClip.rect = clip.rect;
        ownClip.radii = clip.radii;
    }
    const auto pushOverflowClip = [&] {
        if (clip.radii.isZero())
            m_list.pushClip(clip.rect);
        else
            m_list.pushRoundedClip(clip.rect, clip.radii);
    };
    float scrollX, scrollY;
    layout::LayoutEngine::scrollOffset(box, scrollX, scrollY);
    const auto* ancestor = m_spatialContext;
    const auto previousTransform = m_worldTransform;
    const bool scrollable = scrollsContent(box);
    const bool eligible = !box.has(layout::kBoxPaintsScrollerApart) && clips && flat && !hiddenBack && box.has(layout::kBoxClipsOverflow) && box.node && dom::isElement(box.node)
        && (scrollable || scrollX || scrollY);
    const bool holdsFixed = eligible && containsFixed(box);
    const bool scroller = eligible && (!holdsFixed || (m_dynamicFixed && !m_inFixedContext && !m_inFixedScroller && m_worldTransform.isIdentity()
        && !(ancestor && ancestor->localOrigin)));
    const layout::SpatialContext scrolled { &box, SpatialTransform::translation(x + scrollX, y + scrollY, 0), false, holdsFixed ? nullptr : &box };
    if (!scroller) {
        x -= scrollX;
        y -= scrollY;
    }
    const bool viewportOrder = m_cache && box.kind == BoxKind::Viewport;
    if (!viewportOrder || !m_previous || m_cache->m_orderRevision != m_context.paintOrderRevision || !lists.matchesScrolling()) {
        if (viewportOrder) {
            lists.clear();
            m_cache->m_orderRevision = m_context.paintOrderRevision;
        }
        collectPaintOrder(box, x, y, lists, m_dynamicFixed ? 0 : m_scrollX, m_dynamicFixed ? 0 : m_scrollY);
    }
    const PaintEntries& blocks = lists.blocks;
    const PaintEntries& positioned = lists.positioned;
    const auto paintPositioned = [&](bool below, bool outside) {
        if (hiddenBack || preserve)
            return;
        EntryClips entered;
        const auto leave = [&] {
            for (; entered.count; --entered.count)
                m_list.popClip();
            entered = {};
        };
        for (const PaintEntry& entry : positioned) {
            if ((entry.z < 0) != below || (scroller && entry.escapesClip != outside))
                continue;
            const bool unclipped = entry.escapesClip && !scroller;
            if (unclipped || entered.clip != entry.clip)
                leave();
            if (unclipped)
                m_list.popClip();
            if (entered.clip != entry.clip)
                enterClips(lists.clips, entry.clip, entered);
            paintEntry(entry, entered.scrollX, entered.scrollY);
            if (unclipped) {
                leave();
                pushOverflowClip();
            }
        }
        leave();
    };
    if (scroller)
        paintPositioned(true, true);
    if (clips)
        pushOverflowClip();
    if (scroller) {
        m_list.beginScroller(scrollerIdentity(dom::asElement(box.node)), m_worldTransform, scrollX, scrollY, scrollable);
        m_worldTransform = PlaneTransform {};
        m_spatialContext = &scrolled;
        m_inFixedScroller |= holdsFixed;
    }
    paintPositioned(true, false);
    if (!hiddenBack) {
        for (const PaintEntry& entry : blocks) {
            if (clipsBackgroundToText(entry.box->computed())) {
                paintBoxDecorations(*entry.box, entry.x, entry.y);
                continue;
            }
            paintPart(*entry.box, entry.x, entry.y, PaintCache::Part::Decorations, [&] {
                paintBoxDecorations(*entry.box, entry.x, entry.y);
            });
        }
        if (box.kind == BoxKind::Table && box.has(layout::kBoxCollapsedBorder))
            paintCollapsedBorders(static_cast<const layout::TableBox&>(box), x, y);
        for (const PaintEntry& entry : blocks) {
            if (entry.box->kind == BoxKind::Table && entry.box->has(layout::kBoxCollapsedBorder))
                paintCollapsedBorders(static_cast<const layout::TableBox&>(*entry.box), entry.x, entry.y);
        }
        for (const PaintEntry& entry : lists.floats)
            paintStackingContext(*entry.box, entry.x, entry.y);
        if (layout::hasBlockContainerStorage(box.kind) && box.childrenInline())
            paintInlineContent(*layout::asBlock(&box), x, y);
        for (const PaintEntry& entry : blocks) {
            if (layout::hasBlockContainerStorage(entry.box->kind) && entry.box->childrenInline()) {
                paintPart(*entry.box, entry.x, entry.y, PaintCache::Part::Inline, [&] {
                    paintInlineContent(*layout::asBlock(entry.box), entry.x, entry.y);
                });
            }
            if (entry.box->has(layout::kBoxListItem)) {
                for (Box* child = entry.box->firstChild; child; child = child->next) {
                    if (child->has(layout::kBoxOutsideMarker) && !entry.box->childrenInline())
                        paintStackingContext(*child, entry.x + child->x.toFloat(), entry.y + child->y.toFloat());
                }
            }
        }
        if (box.has(layout::kBoxListItem) && !box.childrenInline()) {
            for (Box* child = box.firstChild; child; child = child->next) {
                if (child->has(layout::kBoxOutsideMarker))
                    paintStackingContext(*child, x + child->x.toFloat(), y + child->y.toFloat());
            }
        }
        for (const PaintEntry& entry : lists.clipped)
            paintStackingContext(*entry.box, entry.x, entry.y);
        for (const PaintEntry& entry : blocks)
            paintBoxOutline(*entry.box, entry.x, entry.y);
    }
    paintPositioned(false, false);
    if (scroller) {
        m_list.endSurface();
        m_worldTransform = previousTransform;
        m_spatialContext = ancestor;
        if (holdsFixed)
            m_inFixedScroller = false;
    }
    if (clips)
        m_list.popClip();
    if (scroller)
        paintPositioned(false, true);
    if (!hiddenBack && box.kind != BoxKind::Viewport)
        paintBoxOutline(box, boxX, boxY);
}

void Painter::paintBoxOutline(const Box& box, float x, float y)
{
    if (box.computed().border().outlineStyle == Keyword::None)
        return;
    const BoxFrame frame = snappedFrame(box, x, y);
    paintOutline(box.computed(), frame.rect, frame.radii);
}

bool PaintCache::describeReplaced(const Box& box, const layout::ReplacedContent* content, PaintFingerprint& state, Vector<style::StyleRef, Pool::Raster>* styles)
{
    if (!content || !box.node || !dom::isElement(box.node))
        return false;
    auto* element = dom::asElement(box.node);
    if (element->node.ns == LXB_NS_SVG && dom::tagId(element) == LXB_TAG_SVG) {
        for (auto* node = box.node; node; node = dom::nextInTree(box.node, node)) {
            state.add(node);
            const auto* data = dom::isElement(node) ? dom::data(dom::asElement(node)) : nullptr;
            const auto* style = data ? static_cast<const ComputedStyle*>(data->style) : nullptr;
            state.add(style);
            if (style && styles)
                styles->push(style::StyleRef::retain(const_cast<ComputedStyle*>(style)));
        }
        return true;
    }
    if (!dom::isHtml(element))
        return false;
    if (dom::tagId(element) == LXB_TAG_INPUT) {
        const auto type = dom::attribute(element, "type");
        const bool radio = type.equalsIgnoringAsciiCase("radio");
        state.add(radio);
        state.add(dom::formControlDisabled(element));
        state.add(dom::formControlChecked(element));
        return radio || type.equalsIgnoringAsciiCase("checkbox");
    }
    if (dom::tagId(element) != LXB_TAG_IMG)
        return false;
    const auto* picture = content->imageFor(element);
    state.add(picture);
    state.add(content->imageDensity(element));
    state.add(picture && picture->isDecodable());
    return true;
}

void PaintCache::Rebuild::capture(PaintCache& cache, Box* root)
{
    cache.m_replaced.forEach([&](Box* const& box, ReplacedState& state) {
        if (auto* dependencies = cache.m_svgDependencies.find(box))
            m_svgDependencies.set(box->node, move(*dependencies));
        m_replaced.set(box->node, move(state));
    });
    cache.m_replaced.clear();
    cache.m_svgDependencies.clear();
    cache.m_viewportOrder = {};
    cache.m_orderRevision = 0;
    if (!root || cache.isEmpty()) {
        cache.clear();
        return;
    }
    const usize records = cache.m_records.size();
    m_roots.reserve(static_cast<u32>(records));
    m_nodes.reserve(records * 2);
    m_styles.reserve(records * 2);
    visit(cache, root, nullptr, false);
    for (auto& record : cache.m_records)
        record.box = nullptr;
}

void PaintCache::Rebuild::restore(PaintCache& cache, Box* root, const layout::ReplacedContent* content)
{
    if (!root || cache.isEmpty() || m_roots.isEmpty()) {
        cache.clear();
        return;
    }
    visit(cache, root, content, true);
    usize missing = cache.m_records.size();
    for (usize i = missing; i; --i) {
        auto& record = cache.m_records[i - 1];
        if (!record.box || record.next > missing) {
            record.box = nullptr;
            missing = i - 1;
        }
    }
}

void PaintCache::Rebuild::visit(PaintCache& cache, Box* root, const layout::ReplacedContent* replacedContent, bool restoring)
{
    struct Frame {
        Box* box;
        u32 index;
        u32 child;
        bool matches;
    };
    Vector<Frame, Pool::Raster> stack;
    PaintFingerprint inputs;
    const auto write = [&](const auto& value) { inputs.add(value); };
    const auto array = [&](const auto* data, usize count) { inputs.addArray(data, count); };
    auto saveInline = [&](const InlineContent& content) {
        write(content.vertical);
        write(content.sidewaysLeft);
        array(content.text.data(), content.text.size());
        write(content.items.size());
        for (const auto& item : content.items) {
            write(item.type);
            write(item.start);
            write(item.end);
            write(item.box ? item.box->node : nullptr);
            write(item.box ? item.box->style.get() : nullptr);
            array(item.advances, item.advances ? item.end - item.start + 1 : 0);
            write(item.fonts);
        }
        write(content.fragments.size());
        const text::ShapeResult* last = nullptr;
        for (const auto& fragment : content.fragments) {
            write(static_cast<u32>(fragment.type) | static_cast<u32>(fragment.bidiLevel) << 8 | static_cast<u32>(fragment.flags) << 16);
            write(fragment.descendants);
            write(fragment.x);
            write(fragment.y);
            write(fragment.width);
            write(fragment.height);
            write(fragment.baseline);
            write(fragment.start);
            write(fragment.end);
            write(fragment.item);
            write(fragment.expansion);
            write(fragment.box ? fragment.box->node : nullptr);
            write(fragment.box ? fragment.box->style.get() : nullptr);
            const auto* shape = fragment.shape;
            write(shape != nullptr);
            if (!shape)
                continue;
            write(shape == last);
            if (shape == last)
                continue;
            last = shape;
            array(shape->glyphs.data(), shape->glyphs.size());
            write(shape->runs.size());
            for (const auto& run : shape->runs) {
                write(run.font.get());
                write(run.glyphStart);
                write(run.glyphCount);
                write(run.upright);
                if (!restoring && (m_fonts.isEmpty() || m_fonts.last().get() != run.font.get()))
                    m_fonts.push(run.font);
            }
        }
    };
    const auto liveRecord = [&](const layout::PaintRecordBox* owner, bool decoration) -> u32 {
        const u32 id = !owner ? 0 : decoration ? owner->decorationRecord : owner->contentRecord;
        if (!id || id > cache.m_records.size())
            return 0;
        const auto& record = cache.m_records[id - 1];
        return record.box == owner && (record.part == Part::Decorations) == decoration ? id : 0;
    };
    bool restored = false;
    Box* box = root;
    while (box) {
        auto* recorded = box->supportsPaintRecords() ? static_cast<layout::PaintRecordBox*>(box) : nullptr;
        const bool anchor = recorded && box->node && !box->has(layout::kBoxAnonymous | layout::kBoxGenerated);
        u32 index = static_cast<u32>(m_nodes.size());
        const bool nested = !stack.isEmpty() && stack.last().matches;
        if (restoring) {
            if (nested && stack.last().child < m_nodes[stack.last().index].limit)
                index = stack.last().child;
            if (anchor) {
                if (const auto* found = m_roots.find(box->node))
                    index = *found;
            }
        }
        const u32 content = restoring ? 0 : liveRecord(recorded, false);
        const u32 decoration = restoring ? 0 : liveRecord(recorded, true);
        const bool candidate = restoring ? index < m_nodes.size() : nested || (anchor && (content || decoration));
        const bool supported = !box->has(layout::kBoxSticky | layout::kBoxGenerated | layout::kBoxTopLayer)
            && (box->hasFlowStorage() || box->kind == BoxKind::Text || box->kind == BoxKind::Inline
                || box->kind == BoxKind::LineBreak || box->kind == BoxKind::Replaced);
        const bool contentCandidate = restoring ? candidate && m_nodes[index].content : content != 0;
        bool matches = candidate && supported && (nested || contentCandidate);
        bool described = true;
        PaintFingerprint decorations;
        inputs = {};
        if (candidate) {
            write(box->node);
            write(box->kind);
            write(box->style.get());
            write(box->flags & ~(layout::kBoxOverflowValid | layout::kBoxNeedsLayout | layout::kBoxChildNeedsLayout | kScrollerPainting));
            write(box->width);
            write(box->height);
            write(box->border);
            if (box->kind == BoxKind::Replaced) {
                const auto* state = m_replaced.find(box->node);
                PaintFingerprint current;
                described = state && state->restorable && (!restoring || describeReplaced(*box, replacedContent, current, nullptr));
                matches = matches && described;
                write(described);
                if (described)
                    write(restoring ? current : state->content);
                write(box->padding);
            }
            decorations = inputs;
            if (restoring)
                matches = matches && m_nodes[index].decorations == decorations;
            write(box->x);
            write(box->y);
            write(box->padding);
            write(box->baseline);
            if (box->has(layout::kBoxClipsOverflow) && box->node) {
                float scrollX, scrollY;
                layout::LayoutEngine::scrollOffset(*box, scrollX, scrollY);
                write(scrollX);
                write(scrollY);
            }
            if (matches && box->kind == BoxKind::Block) {
                const auto* content = layout::asBlock(box)->inlineContent;
                write(content != nullptr);
                if (content)
                    saveInline(*content);
            }
        }
        if (!restoring && m_nodes.size() >= 16384) {
            cache.clear();
            return;
        }
        if (!restoring) {
            if (candidate)
                m_styles.push(box->style);
            if (anchor && (content || decoration)) {
                auto result = m_roots.add(box->node, index);
                if (!result.isNew)
                    *result.value = ~0u;
            }
            m_nodes.push({ decorations, inputs, 0, content, decoration, box->flags & kScrollerPainting });
        } else if (candidate) {
            const auto& saved = m_nodes[index];
            const bool same = described && saved.decorations == decorations;
            if (same && recorded && saved.decoration) {
                recorded->decorationRecord = saved.decoration;
                cache.m_records[saved.decoration - 1].box = recorded;
                restored = true;
            }
            if (same && box->kind == BoxKind::Replaced) {
                cache.m_replaced.set(box, move(*m_replaced.find(box->node)));
                if (auto* dependencies = m_svgDependencies.find(box->node))
                    cache.m_svgDependencies.set(box, move(*dependencies));
            }
            matches = matches && same && saved.complete == inputs;
        }
        stack.push({ box, index, index + 1, matches });
        if (box->firstChild) {
            box = box->firstChild;
            continue;
        }
        do {
            auto frame = stack.takeLast();
            box = frame.box;
            if (!restoring) {
                m_nodes[frame.index].limit = static_cast<u32>(m_nodes.size());
            } else {
                frame.matches = frame.matches && frame.child == m_nodes[frame.index].limit;
                if (frame.matches && m_nodes[frame.index].content) {
                    auto* owner = static_cast<layout::PaintRecordBox*>(box);
                    owner->contentRecord = m_nodes[frame.index].content;
                    owner->flags |= m_nodes[frame.index].scrollerPainting;
                    cache.m_records[owner->contentRecord - 1].box = owner;
                    restored = true;
                }
                if (!stack.isEmpty()) {
                    auto& parent = stack.last();
                    parent.matches = parent.matches && frame.matches && frame.index == parent.child;
                    if (parent.matches)
                        parent.child = frame.child;
                }
            }
            if (box == root)
                break;
        } while (!box->next);
        box = box == root ? nullptr : box->next;
    }
    if (restoring) {
        if (!restored)
            cache.clear();
        else
            cache.m_rebuilt = true;
    }
}

void PaintCache::Rebuild::forgetNodes(const dom::DetachedTree& tree)
{
    m_svgDependencies.forEach([&](dom::Node* const&, SvgDependencies& dependencies) {
        dependencies.forgetNodes(tree);
    });
    if (m_roots.isEmpty() && m_replaced.isEmpty())
        return;
    for (dom::Node* node : tree.nodes()) {
        m_roots.remove(node);
        m_replaced.remove(node);
        m_svgDependencies.remove(node);
    }
}

void PaintCache::forgetNodes(const dom::DetachedTree& tree)
{
    if (tree.contains(m_canvasSource) || tree.contains(m_editor)) {
        m_canvasSource = nullptr;
        m_editor = nullptr;
        m_valid = false;
    }
    m_svgDependencies.forEach([&](layout::Box* const&, SvgDependencies& dependencies) {
        dependencies.forgetNodes(tree);
    });
}

bool PaintCache::invalidateSvg(const style::StyleResolver& resolver)
{
    const auto& changed = resolver.restyledElements();
    const bool mutation = m_svgMutation;
    m_svgMutation = false;
    if (m_svgDependencies.isEmpty() || (!mutation && changed.isEmpty()))
        return false;
    const bool instances = mutation || m_matchingVersion != resolver.matchingVersion();
    m_matchingVersion = resolver.matchingVersion();
    bool invalidated = false;
    m_svgDependencies.forEach([&](layout::Box* const& box, SvgDependencies& dependencies) {
        if (instances && dependencies.instances) {
            box->invalidatePaint();
            invalidated = true;
            return;
        }
        for (const auto* dependency : dependencies.styles) {
            if (changed.contains(dependency)) {
                dependencies.restyled = true;
                box->invalidatePaint();
                invalidated = true;
                break;
            }
        }
    });
    return invalidated;
}

void Painter::paint(Box& viewport, PaintCache* cache, const DisplayList* previous)
{
    m_previous = nullptr;
    m_reusedParts = 0;
    m_reusedLayers = 0;
    m_reusedBytes = 0;
    m_canvasSource = nullptr;
    Box* root = viewport.firstChild;
    bool darkCanvas = root && root->computed().has(style::kStyleUsedDarkScheme);
    m_canvasColor = css::systemColor(css::Keyword::Canvas, darkCanvas);
    if (root) {
        u32 color = root->computed().background().backgroundColor.resolve(root->computed().color());
        m_canvasSource = root;
        if (!(color & 0xff) && !hasBackgroundImage(root->computed())) {
            for (Box* child = root->firstChild; child; child = child->next) {
                if (child->node && dom::isElement(child->node) && dom::tagId(dom::asElement(child->node)) == LXB_TAG_BODY) {
                    color = child->computed().background().backgroundColor.resolve(child->computed().color());
                    m_canvasSource = child;
                    break;
                }
            }
        }
        if (color & 0xff) {
            m_canvasColor = blendCanvas(color, m_canvasColor);
            m_canvasBackground = color;
        }
    }
    m_documentCache = cache;
    m_cache = cache;
    if (cache) {
        if (previous && cache->m_valid && cache->m_canvasSource == (m_canvasSource ? m_canvasSource->node : nullptr) && cache->m_editor == m_nativeEditor && cache->m_deviceScale == m_deviceScale) {
            m_previous = previous;
            m_previousRecords = move(cache->m_records);
            cache->m_records.reserve(m_previousRecords.size());
            m_list.m_bytes.reserve(previous->size());
        } else {
            cache->m_records.clear();
        }
        cache->m_valid = true;
        cache->m_canvasSource = m_canvasSource ? m_canvasSource->node : nullptr;
        cache->m_editor = m_nativeEditor;
        cache->m_deviceScale = m_deviceScale;
        m_styleImagesArrived = cache->m_styleImagesArrived;
        cache->m_styleImagesArrived = false;
    }
    if (cache) {
        ++cache->m_motionPass;
        cache->m_motionTime = 0;
    }
    paintStackingContext(viewport, 0, 0);
    for (Box* child = viewport.firstChild; child; child = child->next) {
        if (child->has(layout::kBoxTopLayer))
            paintStackingContext(*child, child->x.toFloat() + (!m_dynamicFixed && child->has(layout::kBoxFixed) ? m_scrollX : 0), child->y.toFloat() + (!m_dynamicFixed && child->has(layout::kBoxFixed) ? m_scrollY : 0));
    }
    if (cache && m_reusedParts) {
        const u64 now = platform::monotonicMilliseconds();
        if (cache->m_rebuilt && now >= cache->m_nextRebuildReport) {
            cache->m_nextRebuildReport = now + 1000;
            platform::trace::event("paint.rebuild", platform::trace::navigation(),
                "parts=%u reused_bytes=%zu total_bytes=%zu", m_reusedParts, m_reusedBytes, m_list.size());
        }
        if (now >= cache->m_nextReport) {
            cache->m_nextReport = now + 1000;
            platform::trace::event("paint.reuse", platform::trace::navigation(),
                "parts=%u reused_bytes=%zu total_bytes=%zu layers=%u", m_reusedParts, m_reusedBytes, m_list.size(), m_reusedLayers);
        }
    }
    if (cache) {
        cache->m_rebuilt = false;
        Vector<u64, Pool::Raster> finished;
        cache->m_motions.forEach([&](u64 identity, const PaintCache::Motion& motion) {
            if (motion.pass != cache->m_motionPass && !m_list.animatedSurface(identity))
                finished.push(identity);
        });
        for (const u64 identity : finished)
            cache->m_motions.remove(identity);
    }
}

}
