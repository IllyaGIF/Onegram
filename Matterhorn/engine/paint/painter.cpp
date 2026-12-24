#include "paint/painter.h"

#include "paint/box_clip.h"
#include "css/color.h"
#include "dom/form_control.h"
#include "base/utf8.h"

#include "layout/inline_items.h"
#include "paint/paint_order.h"
#include "layout/box_model.h"
#include "layout/layout_engine.h"
#include "paint/svg.h"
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

bool scrollsContent(const Box& box)
{
    if (!box.has(layout::kBoxClipsOverflow))
        return false;
    const auto scrolls = [](Keyword value) { return value == Keyword::Scroll || value == Keyword::Auto || value == Keyword::Overlay; };
    return scrolls(box.computed().box().overflowX) || scrolls(box.computed().box().overflowY);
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
{
}

void Painter::paintBorder(const ComputedStyle& style, const Rect& rect, const Radii& radii, const layout::BoxStrut& widths, bool startEdge, bool endEdge)
{
    const style::StyleBorderData& border = style.border();
    u32 current = style.color();
    float top = widths.top.toFloat();
    float right = endEdge ? widths.right.toFloat() : 0;
    float bottom = widths.bottom.toFloat();
    float left = startEdge ? widths.left.toFloat() : 0;
    if (!(top > 0 || right > 0 || bottom > 0 || left > 0))
        return;
    u32 colors[4] = { border.borderTopColor.resolve(current), border.borderRightColor.resolve(current), border.borderBottomColor.resolve(current), border.borderLeftColor.resolve(current) };
    Keyword styles[4] = { border.borderTopStyle, border.borderRightStyle, border.borderBottomStyle, border.borderLeftStyle };
    float sides[4] = { top, right, bottom, left };
    bool uniform = true;
    for (u32 side = 1; side < 4; ++side) {
        if (colors[side] != colors[0] || styles[side] != styles[0])
            uniform = false;
    }
    Rect inner { rect.x + left, rect.y + top, rect.width - left - right, rect.height - top - bottom };
    if (uniform && (styles[0] == Keyword::Solid || !radii.isZero()) && styles[0] != Keyword::Double) {
        Radii innerRadii { radii.topLeftX - left, radii.topLeftY - top, radii.topRightX - right, radii.topRightY - top, radii.bottomRightX - right, radii.bottomRightY - bottom, radii.bottomLeftX - left, radii.bottomLeftY - bottom };
        float* values = &innerRadii.topLeftX;
        for (u32 index = 0; index < 8; ++index) {
            if (values[index] < 0)
                values[index] = 0;
        }
        m_list.fillRing(rect, radii, inner, innerRadii, colors[0]);
        return;
    }
    PolygonPoint outerCorners[4] = { { rect.x, rect.y }, { rect.right(), rect.y }, { rect.right(), rect.bottom() }, { rect.x, rect.bottom() } };
    PolygonPoint innerCorners[4] = { { inner.x, inner.y }, { inner.right(), inner.y }, { inner.right(), inner.bottom() }, { inner.x, inner.bottom() } };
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
        PolygonPoint quad[4] = { outerCorners[side], outerCorners[(side + 1) % 4], innerCorners[(side + 1) % 4], innerCorners[side] };
        if (sideStyle == Keyword::Dashed || sideStyle == Keyword::Dotted) {
            bool horizontal = side == 0 || side == 2;
            float thickness = sides[side];
            float length = horizontal ? rect.width : rect.height;
            float dash = sideStyle == Keyword::Dotted ? thickness : thickness * 3;
            u32 count = static_cast<u32>(length / (dash * 2));
            if (count < 1)
                count = 1;
            float step = length / (count * 2 - 1 > 0 ? count * 2 - 1 : 1);
            for (u32 index = 0; index < count * 2 - 1; index += 2) {
                float offset = index * step;
                Rect segment = horizontal ? Rect { rect.x + offset, side == 0 ? rect.y : rect.bottom() - thickness, step, thickness } : Rect { side == 3 ? rect.x : rect.right() - thickness, rect.y + offset, thickness, step };
                if (sideStyle == Keyword::Dotted) {
                    float half = thickness / 2;
                    m_list.fillRoundedRect(segment, { half, half, half, half, half, half, half, half }, color);
                } else {
                    m_list.fillRect(segment, color);
                }
            }
            continue;
        }
        if (sideStyle == Keyword::Double && sides[side] >= 3) {
            PolygonPoint middleOuter[2];
            PolygonPoint middleInner[2];
            for (u32 corner = 0; corner < 2; ++corner) {
                PolygonPoint outer = outerCorners[(side + corner) % 4];
                PolygonPoint innerPoint = innerCorners[(side + corner) % 4];
                middleOuter[corner] = { outer.x + (innerPoint.x - outer.x) / 3, outer.y + (innerPoint.y - outer.y) / 3 };
                middleInner[corner] = { outer.x + (innerPoint.x - outer.x) * 2 / 3, outer.y + (innerPoint.y - outer.y) * 2 / 3 };
            }
            PolygonPoint first[4] = { quad[0], quad[1], middleOuter[1], middleOuter[0] };
            PolygonPoint second[4] = { middleInner[0], middleInner[1], quad[2], quad[3] };
            m_list.fillPolygon(first, 4, color);
            m_list.fillPolygon(second, 4, color);
            continue;
        }
        if (sideStyle == Keyword::Groove || sideStyle == Keyword::Ridge) {
            PolygonPoint middle[2];
            for (u32 corner = 0; corner < 2; ++corner) {
                PolygonPoint outer = outerCorners[(side + corner) % 4];
                PolygonPoint innerPoint = innerCorners[(side + corner) % 4];
                middle[corner] = { (outer.x + innerPoint.x) / 2, (outer.y + innerPoint.y) / 2 };
            }
            bool groove = sideStyle == Keyword::Groove;
            u32 outerColor = (groove == darkSide) ? shade(color, 0.6f) : color;
            u32 innerColor = (groove == darkSide) ? color : shade(color, 0.6f);
            PolygonPoint first[4] = { quad[0], quad[1], middle[1], middle[0] };
            PolygonPoint second[4] = { middle[0], middle[1], quad[2], quad[3] };
            m_list.fillPolygon(first, 4, outerColor);
            m_list.fillPolygon(second, 4, innerColor);
            continue;
        }
        m_list.fillPolygon(quad, 4, color);
    }
}

void Painter::paintCollapsedBorders(const layout::TableBox& table, float x, float y)
{
    for (const auto& edge : table.collapsedBorders) {
        const auto width = edge.width.toFloat();
        const auto height = edge.height.toFloat();
        const auto thickness = edge.thickness.toFloat();
        const auto length = edge.horizontal ? width : height;
        const auto left = x + edge.x.toFloat();
        const auto top = y + edge.y.toFloat();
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
            const auto dash = style == Keyword::Dotted ? thickness : thickness * 3;
            const auto count = fmaxf(1, floorf(length / (dash * 2) + .5f));
            const auto step = length / (count * 2 - 1);
            for (float offset = 0; offset < length; offset += step * 2) {
                auto bounds = strip(offset, 0, fminf(step, length - offset), thickness);
                if (style == Keyword::Dotted) {
                    const auto r = thickness / 2;
                    m_list.fillRoundedRect(bounds, { r, r, r, r, r, r, r, r }, edge.color);
                } else {
                    m_list.fillRect(bounds, edge.color);
                }
            }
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
        edges(box.border), edges(box.padding), edges(box.margin), &box == m_canvasSource };
}

BoxImageSources Painter::imageSources(BoxImageCache& transient)
{
    return { m_documentCache ? m_documentCache->boxImages : transient, m_documentCache ? &m_documentCache->svg : nullptr,
        m_context.replacedContent(), m_deviceScale, m_context.scratch() };
}

void Painter::paintBoxDecorations(Box& box, float x, float y)
{
    const ComputedStyle& style = box.computed();
    if (style.text().visibility != Keyword::Visible && style.text().visibility != Keyword::Invalid)
        return;
    Rect rect = toRect(x, y, box.width, box.height);
    Radii radii = radiiFor(style, rect.width, rect.height);
    const BoxFrame frame = frameFor(box, x, y);
    BoxImageCache transient;
    const BoxImageSources sources = imageSources(transient);
    BoxImageCache& images = sources.cache;
    paintBoxShadows(m_list, images, style, frame, false, m_deviceScale, m_context.scratch());
    if (rect.isEmpty())
        return;
    u32 background = style.background().backgroundColor.resolve(style.color());
    if ((background & 0xff) && &box != m_canvasSource)
        m_list.fillRoundedRect(rect, radii, background);
    paintBackgroundImages(m_list, sources, style, frame);
    paintBoxShadows(m_list, images, style, frame, true, m_deviceScale, m_context.scratch());
    if (!box.has(layout::kBoxCollapsedBorder))
        paintBorder(style, rect, radii, box.border, true, true);
    if (box.kind == BoxKind::Replaced)
        paintReplaced(box, rect);
}

void Painter::paintReplaced(Box& box, const Rect& borderBox)
{
    if (box.node && dom::isElement(box.node) && dom::isFormControl(dom::asElement(box.node)) && paintFormControl(box, borderBox))
        return;
    const layout::ReplacedContent* replaced = m_context.replacedContent();
    if (!replaced || !box.node || !dom::isElement(box.node))
        return;
    dom::Element* element = dom::asElement(box.node);
    Rect content { borderBox.x + (box.border.left + box.padding.left).toFloat(), borderBox.y + (box.border.top + box.padding.top).toFloat(), borderBox.width - (box.border.horizontal() + box.padding.horizontal()).toFloat(), borderBox.height - (box.border.vertical() + box.padding.vertical()).toFloat() };
    if (content.isEmpty())
        return;
    if (element->node.ns == LXB_NS_SVG && dom::tagId(element) == LXB_TAG_SVG) {
        SvgDependencies* dependencies = nullptr;
        if (m_documentCache) {
            dependencies = m_documentCache->m_svgDependencies.add(&box).value;
            dependencies->styles.clear();
            dependencies->instances = false;
        }
        paintInlineSvg(element, content, m_list, m_deviceScale, m_resolver,
            m_documentCache ? &m_documentCache->svg : nullptr, dependencies, replaced);
        return;
    }
    if (dom::isHtml(element) && dom::tagId(element) == LXB_TAG_IFRAME) {
        replaced->paintFrame(element, m_list, content);
        return;
    }
    image::Image* picture = replaced->imageFor(element);
    if (!picture || !picture->isDecodable())
        return;
    float naturalWidth = static_cast<float>(picture->info().width);
    float naturalHeight = static_cast<float>(picture->info().height);
    Rect destination = content;
    Keyword fit = box.computed().box().objectFit;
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
        destination.x = content.x + (content.width - destination.width) / 2;
        destination.y = content.y + (content.height - destination.height) / 2;
    }
    if (picture->info().format == image::ImageFormat::Svg) {
        paintSvgImage(*picture, destination, content, m_list, m_deviceScale, m_documentCache ? &m_documentCache->svg : nullptr);
        return;
    }
    m_list.drawImage(*picture, destination, content);
}

bool Painter::paintFormControl(Box& box, const Rect& borderBox)
{
    dom::Element* element = dom::asElement(box.node);
    u32 tag = dom::tagId(element);
    StringView type = dom::attribute(element, "type");
    if (type.equalsIgnoringAsciiCase("image"))
        return false;
    if (element == m_nativeEditor)
        return true;
    bool disabled = dom::formControlDisabled(element);
    u32 color = disabled ? 0x888888ffu : box.computed().color();
    bool radio = type.equalsIgnoringAsciiCase("radio");
    if (radio || type.equalsIgnoringAsciiCase("checkbox")) {
        if (box.computed().rare().appearance == Keyword::None)
            return true;
        float radius = radio ? borderBox.width * 0.5f : 2;
        Radii outer { radius, radius, radius, radius, radius, radius, radius, radius };
        Rect inner { borderBox.x + 1, borderBox.y + 1, borderBox.width - 2, borderBox.height - 2 };
        float inside = radius > 1 ? radius - 1 : 0;
        Radii innerRadii { inside, inside, inside, inside, inside, inside, inside, inside };
        m_list.fillRoundedRect(borderBox, outer, disabled ? 0xeeeeeeffu : 0xffffffffu);
        m_list.fillRing(borderBox, outer, inner, innerRadii, color);
        if (dom::formControlChecked(element)) {
            if (radio) {
                Rect mark { borderBox.x + borderBox.width * 0.25f, borderBox.y + borderBox.height * 0.25f, borderBox.width * 0.5f, borderBox.height * 0.5f };
                float r = mark.width * 0.5f;
                m_list.fillRoundedRect(mark, { r, r, r, r, r, r, r, r }, color);
            } else {
                PolygonPoint points[6] = { { 0.16f, 0.5f }, { 0.3f, 0.38f }, { 0.44f, 0.58f }, { 0.77f, 0.18f }, { 0.91f, 0.3f }, { 0.44f, 0.85f } };
                for (PolygonPoint& point : points) {
                    point.x = borderBox.x + point.x * borderBox.width;
                    point.y = borderBox.y + point.y * borderBox.height;
                }
                m_list.fillPolygon(points, 6, color);
            }
        }
        return true;
    }
    Rect content { borderBox.x + (box.border.left + box.padding.left).toFloat(), borderBox.y + (box.border.top + box.padding.top).toFloat(), borderBox.width - (box.border.horizontal() + box.padding.horizontal()).toFloat(), borderBox.height - (box.border.vertical() + box.padding.vertical()).toFloat() };
    if (content.isEmpty())
        return true;
    text::FontCascade& fonts = m_context.fontsFor(box.computed());
    text::Font* primary = fonts.primaryFont();
    if (!primary)
        return true;
    Vector<char> value;
    dom::formControlValue(element, value);
    bool button = type.equalsIgnoringAsciiCase("submit") || type.equalsIgnoringAsciiCase("reset") || type.equalsIgnoringAsciiCase("button");
    if (value.isEmpty() && button && !dom::hasAttribute(element, "value")) {
        StringView label = type.equalsIgnoringAsciiCase("submit") ? StringView("Submit") : type.equalsIgnoringAsciiCase("reset") ? StringView("Reset") : StringView();
        value.append(label.data(), label.length());
    }
    bool placeholder = value.isEmpty() && dom::hasAttribute(element, "placeholder");
    if (placeholder) {
        StringView label = dom::attribute(element, "placeholder");
        value.append(label.data(), label.length());
        if (!disabled)
            color = 0x757575ffu;
    }
    Vector<u16> units;
    decodeUtf8ToUtf16(reinterpret_cast<const u8*>(value.data()), value.size(), units);
    if (!placeholder && type.equalsIgnoringAsciiCase("password")) {
        Vector<u16> masked;
        for (usize index = 0; index < units.size(); ++index) {
            if (units[index] >= 0xd800 && units[index] <= 0xdbff && index + 1 < units.size() && units[index + 1] >= 0xdc00 && units[index + 1] <= 0xdfff)
                ++index;
            masked.push(0x2022);
        }
        units = move(masked);
    }
    m_list.pushClip(content);
    if (tag == LXB_TAG_SELECT) {
        float em = primary->size();
        float x = content.right() - em * 0.7f;
        float y = content.y + content.height * 0.5f;
        PolygonPoint points[] = { { x - em * 0.25f, y - em * 0.1f }, { x + em * 0.25f, y - em * 0.1f }, { x, y + em * 0.2f } };
        m_list.fillPolygon(points, 3, color);
        content.width -= em * 1.5f;
    }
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
        text::ShapeResult shaped;
        m_context.shaper().shape(units.data(), units.size(), begin, end, fonts, box.has(layout::kBoxRtl), shaped);
        float width = shaped.width / 64.0f;
        float pen = content.x;
        Keyword align = box.computed().text().textAlign;
        if (button || align == Keyword::Center)
            pen += (content.width - width) * 0.5f;
        else if (align == Keyword::Right || (align == Keyword::Start && box.has(layout::kBoxRtl)) || (align == Keyword::End && !box.has(layout::kBoxRtl)))
            pen += content.width - width;
        for (const text::ShapedRun& run : shaped.runs) {
            if (!run.glyphCount)
                continue;
            GlyphPosition* positions = m_list.glyphs(run.font->rasterFont(), color, run.glyphCount, content);
            for (u32 index = 0; index < run.glyphCount; ++index) {
                const text::ShapedGlyph& glyph = shaped.glyphs[run.glyphStart + index];
                positions[index] = { glyph.glyph, pen + glyph.offsetX / 64.0f, baseline - glyph.offsetY / 64.0f };
                pen += glyph.advance / 64.0f;
            }
        }
        if (tag != LXB_TAG_TEXTAREA)
            break;
        begin = end + 1;
        baseline += lineHeight;
    }
    m_list.popClip();
    return true;
}

void Painter::paintText(layout::BlockBox& block, const FragmentItem& fragment, float x, float y, bool selectedPass, u32 selectedColor)
{
    InlineContent& content = *block.inlineContent;
    const InlineItem& item = content.items[fragment.item];
    const ComputedStyle& style = item.box->computed();
    if (style.text().visibility != Keyword::Visible && style.text().visibility != Keyword::Invalid)
        return;
    const text::ShapeResult* shape = fragment.shape;
    if (!shape || fragment.visibleStart >= fragment.visibleEnd)
        return;
    u32 color = style.text().webkitTextFillColor.kind == style::ColorKind::Absolute && (style.text().webkitTextFillColor.rgba & 0xff) ? style.text().webkitTextFillColor.rgba : style.color();
    const bool vertical = content.vertical;
    const float left = x + fragment.x.toFloat(), top = y + fragment.y.toFloat();
    const float inlineSize = (vertical ? fragment.height : fragment.width).toFloat();
    const float blockSize = fragment.width.toFloat();
    const float baseline = vertical ? fragment.baseline.toFloat() : top + fragment.baseline.toFloat();
    Rect selectionBounds {};
    u32 selectionForeground = 0;
    if (selectedPass) {
        color = selectedColor;
    } else if (fragment.box && !m_selectedText.isEmpty()) {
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
                if (dom::isElement(parent)) {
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
    for (const text::ShapedGlyph& glyph : shape->glyphs) {
        if (glyph.cluster >= fragment.start && glyph.cluster < fragment.end)
            starts[glyph.cluster - fragment.start] = 1;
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
        u32 count = 0;
        bool present = false;
        for (u32 index = run.glyphStart; index < run.glyphStart + run.glyphCount; ++index) {
            u32 cluster = shape->glyphs[index].cluster;
            if (cluster >= fragment.start && cluster < fragment.end)
                present = true;
            if (cluster >= fragment.visibleStart && cluster < fragment.visibleEnd)
                ++count;
        }
        if (!present)
            continue;
        float size = run.font->size();
        const bool rotate = count && vertical && !run.upright;
        if (rotate)
            m_list.pushTransform(sideways);
        Rect bounds = vertical && run.upright ?
            Rect { left - size, top - size, blockSize + size * 2, inlineSize + size * 2 } :
            Rect { penStart - size, baseline - size * 2, inlineSize + size * 2, size * 3 };
        GlyphPosition* positions = count ? m_list.glyphs(run.font->rasterFont(), color, count, bounds) : nullptr;
        u32 written = 0;
        u32 index = run.glyphStart;
        u32 end = run.glyphStart + run.glyphCount;
        while (index < end) {
            u32 cluster = shape->glyphs[index].cluster;
            u32 clusterEnd = index + 1;
            while (clusterEnd < end && shape->glyphs[clusterEnd].cluster == cluster)
                ++clusterEnd;
            if (cluster < fragment.start || cluster >= fragment.end) {
                index = clusterEnd;
                continue;
            }
            float glyphPen = pen;
            const bool visible = cluster >= fragment.visibleStart && cluster < fragment.visibleEnd;
            for (u32 glyph = index; visible && glyph < clusterEnd; ++glyph) {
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
    if (selectedPass)
        return;
    if (!selectionBounds.isEmpty()) {
        m_list.pushClip(selectionBounds);
        paintText(block, fragment, x, y, true, selectionForeground);
        m_list.popClip();
    }

    u32 lines = 0;
    for (const Box* owner = item.box; owner; owner = owner->parent) {
        const style::Value* decoration = owner->computed().box().textDecorationLine.get();
        if (decoration) {
            const style::Value* values = decoration->kind == css::ValueKind::List ? decoration->items() : decoration;
            u32 count = decoration->kind == css::ValueKind::List ? decoration->count : 1;
            for (u32 index = 0; index < count; ++index) {
                if (values[index].isKeyword(Keyword::Underline))
                    lines |= 1;
                else if (values[index].isKeyword(Keyword::Overline))
                    lines |= 2;
                else if (values[index].isKeyword(Keyword::LineThrough))
                    lines |= 4;
            }
        }
        if (owner == &block || owner->kind != BoxKind::Inline)
            break;
    }
    if (!lines || !item.fonts)
        return;
    text::Font* font = item.fonts->primaryFont();
    if (!font)
        return;
    const text::FontMetrics& metrics = font->metrics();
    float thickness = metrics.underlineThickness < 1 ? 1 : metrics.underlineThickness;
    if (vertical)
        m_list.pushTransform(sideways);
    u32 decorationColor = style.box().textDecorationColor.resolve(style.color());
    const float lineStart = truncated ? visibleFrom : penStart;
    const float lineSize = truncated ? visibleTo - visibleFrom : inlineSize;
    if (lines & 1)
        m_list.fillRect({ lineStart, roundf(baseline + metrics.underlinePosition), lineSize, roundf(thickness) }, decorationColor);
    if (lines & 2)
        m_list.fillRect({ lineStart, roundf(baseline - metrics.roundedAscent), lineSize, roundf(thickness) }, decorationColor);
    if (lines & 4)
        m_list.fillRect({ lineStart, roundf(baseline - metrics.strikeoutPosition), lineSize, roundf(thickness) }, decorationColor);
    if (vertical)
        m_list.popTransform();
}

void Painter::paintInlineContent(layout::BlockBox& block, float x, float y)
{
    InlineContent* content = block.inlineContent;
    if (!content)
        return;
    const auto paintRun = [&](const FragmentItem& fragment, float left, float top) {
        float opacity = 1;
        for (const Box* owner = content->items[fragment.item].box->parent; owner && owner->kind == BoxKind::Inline; owner = owner->parent)
            opacity *= owner->computed().visual().opacity;
        if (opacity <= 0)
            return;
        if (opacity < 1)
            m_list.beginLayer(opacity);
        paintText(block, fragment, left, top);
        if (opacity < 1)
            m_list.endLayer();
    };
    for (const FragmentItem& fragment : content->fragments) {
        const Box* ancestor = fragment.type == FragmentType::InlineBox ? fragment.box : fragment.box ? fragment.box->parent : nullptr;
        LayoutUnit offsetX, offsetY;
        layout::LayoutEngine::inlineStickyOffset(ancestor, m_scrollX, m_scrollY, offsetX, offsetY);
        for (const Box* container = ancestor; container && container->kind == BoxKind::Inline; container = container->parent) {
            if (container->has(layout::kBoxSticky))
                m_list.noteAttachedSticky();
        }
        const float fragmentX = x + offsetX.toFloat();
        const float fragmentY = y + offsetY.toFloat();
        switch (fragment.type) {
        case FragmentType::InlineBox: {
            Box& box = *fragment.box;
            const ComputedStyle& style = box.computed();
            Rect rect = toRect(fragmentX + fragment.x.toFloat(), fragmentY + fragment.y.toFloat(), fragment.width, fragment.height);
            bool rtl = style.rightToLeft();
            bool startEdge = fragment.flags & layout::kFragmentStartEdge;
            bool endEdge = fragment.flags & layout::kFragmentEndEdge;
            u32 background = style.background().backgroundColor.resolve(style.color());
            if (background & 0xff)
                m_list.fillRect(rect, background);
            if (content->vertical) {
                auto border = box.border;
                const bool reversed = rtl != content->sidewaysLeft;
                if (!(reversed ? endEdge : startEdge)) border.top = {};
                if (!(reversed ? startEdge : endEdge)) border.bottom = {};
                paintBorder(style, rect, {}, border, true, true);
            } else {
                paintBorder(style, rect, {}, box.border, rtl ? endEdge : startEdge, rtl ? startEdge : endEdge);
            }
            break;
        }
        case FragmentType::Text:
            paintRun(fragment, fragmentX, fragmentY);
            break;
        case FragmentType::Atomic:
            if (!(fragment.flags & layout::kFragmentEllipsized) && !createsStackingContext(*fragment.box))
                paintStackingContext(*fragment.box, fragmentX + fragment.box->x.toFloat(), fragmentY + fragment.box->y.toFloat());
            break;
        case FragmentType::Line:
            break;
        }
    }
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
    auto& flow = static_cast<layout::FlowBox&>(box);
    auto recordSlot = [](layout::FlowBox& owner, PaintCache::Part phase) -> u32& {
        return phase == PaintCache::Part::Decorations ? owner.decorationRecord : owner.contentRecord;
    };
    u32& slot = recordSlot(flow, part);
    auto& records = m_cache->m_records;
    const usize start = m_list.size();
    const u32 first = static_cast<u32>(records.size());
    if (m_previous && m_cache->m_valid && slot && slot <= m_previousRecords.size()) {
        const u32 index = slot - 1;
        const auto& saved = m_previousRecords[index];
        if (saved.box == &box && saved.part == part && saved.x == x && saved.y == y) {
            m_list.appendRange(*m_previous, saved.start, saved.end);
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
    records.push({ &flow, x, y, start, start, 0, part });
    draw();
    if (start == m_list.size()) {
        records.resize(first);
        slot = 0;
        return;
    }
    records[first].end = m_list.size();
    records[first].next = static_cast<u32>(records.size());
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
        m_list.beginFixed(anchorIdentity(box));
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
    auto draw = [&] {
        if (!masked && !shaped) {
            paintContextBody(box, x, y, hiddenBack, preserve, !depthDependent, ownClip, lists);
            return;
        }
        BoxFrame frame = frameFor(box, x, y);
        frame.coversCanvas = false;
        ClipShape shape;
        if (shaped)
            beginClipPath(m_list, style, frame, shape);
        if (masked)
            beginMask(m_list, frame);
        paintContextBody(box, x, y, hiddenBack, preserve, !depthDependent, ownClip, lists);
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
            paintStackingContext(*entry.box, entry.x, entry.y, true, clips ? &ownClip : depthClips);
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
    if (!hiddenBack && box.kind != BoxKind::Viewport)
        paintBoxDecorations(box, x, y);
    bool clips = box.has(layout::kBoxClipsOverflow | layout::kBoxClippedTableSpan) && box.kind != BoxKind::Viewport;
    if (clips) {
        const auto clip = overflowClip(box, x, y);
        ownClip.rect = clip.rect;
        ownClip.radii = clip.radii;
        if (clip.radii.isZero())
            m_list.pushClip(clip.rect);
        else
            m_list.pushRoundedClip(clip.rect, clip.radii);
    }
    float scrollX, scrollY;
    layout::LayoutEngine::scrollOffset(box, scrollX, scrollY);
    const auto* ancestor = m_spatialContext;
    const auto previousTransform = m_worldTransform;
    const bool scrollable = scrollsContent(box);
    const bool eligible = clips && flat && !hiddenBack && box.has(layout::kBoxClipsOverflow) && box.node && dom::isElement(box.node)
        && (scrollable || scrollX || scrollY);
    const bool holdsFixed = eligible && containsFixed(box);
    const bool scroller = eligible && (!holdsFixed || (m_dynamicFixed && !m_inFixedContext && !m_inFixedScroller && m_worldTransform.isIdentity()
        && !(ancestor && ancestor->localOrigin)));
    const layout::SpatialContext scrolled { &box, SpatialTransform::translation(x + scrollX, y + scrollY, 0), false, holdsFixed ? nullptr : &box };
    if (scroller) {
        m_list.beginScroller(scrollerIdentity(dom::asElement(box.node)), m_worldTransform, scrollX, scrollY, scrollable);
        m_worldTransform = PlaneTransform {};
        m_spatialContext = &scrolled;
        m_inFixedScroller |= holdsFixed;
    } else {
        x -= scrollX;
        y -= scrollY;
    }
    const bool viewportOrder = m_cache && box.kind == BoxKind::Viewport;
    if (!viewportOrder || !m_previous || m_cache->m_orderRevision != m_context.paintOrderRevision) {
        if (viewportOrder) {
            lists.blocks.clear();
            lists.floats.clear();
            lists.positioned.clear();
            m_cache->m_orderRevision = m_context.paintOrderRevision;
        }
        collectPaintOrder(box, x, y, lists, m_dynamicFixed ? 0 : m_scrollX, m_dynamicFixed ? 0 : m_scrollY);
    }
    const PaintEntries& blocks = lists.blocks;
    const PaintEntries& positioned = lists.positioned;
    if (!hiddenBack) {
        for (const PaintEntry& entry : positioned) {
            if (!preserve && entry.z < 0)
                paintStackingContext(*entry.box, entry.x, entry.y);
        }
        for (const PaintEntry& entry : blocks) {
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
        for (const PaintEntry& entry : positioned) {
            if (!preserve && entry.z >= 0)
                paintStackingContext(*entry.box, entry.x, entry.y);
        }
    }
    if (scroller) {
        m_list.endSurface();
        m_worldTransform = previousTransform;
        m_spatialContext = ancestor;
        if (holdsFixed)
            m_inFixedScroller = false;
    }
    if (clips)
        m_list.popClip();
}

void PaintCache::Rebuild::capture(PaintCache& cache, Box* root)
{
    cache.m_svgDependencies.clear();
    cache.m_viewportOrder = {};
    cache.m_orderRevision = 0;
    if (!root || cache.isEmpty()) {
        cache.clear();
        return;
    }
    visit(cache, root, false);
    for (auto& record : cache.m_records)
        record.box = nullptr;
}

void PaintCache::Rebuild::restore(PaintCache& cache, Box* root)
{
    if (!root || cache.isEmpty() || m_roots.isEmpty()) {
        cache.clear();
        return;
    }
    visit(cache, root, true);
    usize missing = cache.m_records.size();
    for (usize i = missing; i; --i) {
        auto& record = cache.m_records[i - 1];
        if (!record.box || record.next > missing) {
            record.box = nullptr;
            missing = i - 1;
        }
    }
}

void PaintCache::Rebuild::visit(PaintCache& cache, Box* root, bool restoring)
{
    constexpr usize budget = 2u << 20;
    struct Frame {
        Box* box;
        u32 index;
        u32 child;
        bool matches;
    };
    Vector<Frame, Pool::Raster> stack;
    Vector<u8, Pool::Raster> scratch;
    auto& bytes = restoring ? scratch : m_inputs;
    auto write = [&](const auto& value) {
        bytes.append(reinterpret_cast<const u8*>(&value), sizeof(value));
    };
    auto array = [&](const auto* data, usize count) {
        write(count);
        if (count && count <= budget / sizeof(*data) && bytes.size() <= budget - count * sizeof(*data))
            bytes.append(reinterpret_cast<const u8*>(data), count * sizeof(*data));
        else if (count)
            cache.clear();
    };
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
            if (!cache.m_valid || bytes.size() > budget)
                return;
        }
        write(content.fragments.size());
        const text::ShapeResult* last = nullptr;
        for (const auto& fragment : content.fragments) {
            if (bytes.size() > budget)
                return;
            write(fragment.type);
            write(fragment.bidiLevel);
            write(fragment.flags);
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
                if (bytes.size() > budget)
                    return;
                write(run.font.get());
                write(run.glyphStart);
                write(run.glyphCount);
                write(run.upright);
                if (!restoring)
                    m_fonts.push(run.font);
            }
            if (!cache.m_valid || bytes.size() > budget)
                return;
        }
    };
    bool restored = false;
    Box* box = root;
    while (box) {
        auto* flow = box->supportsPaintRecords() ? static_cast<layout::FlowBox*>(box) : nullptr;
        const bool anchor = flow && box->node && !box->has(layout::kBoxAnonymous | layout::kBoxGenerated);
        u32 index = static_cast<u32>(m_nodes.size());
        const bool nested = !stack.isEmpty() && stack.last().matches;
        if (restoring) {
            bytes.clear();
            if (nested && stack.last().child < m_nodes[stack.last().index].limit)
                index = stack.last().child;
            if (anchor) {
                if (const auto* found = m_roots.find(box->node))
                    index = *found;
            }
        }
        const bool candidate = restoring ? index < m_nodes.size()
            : nested || (anchor && (flow->contentRecord || flow->decorationRecord));
        const bool supported = !box->has(layout::kBoxSticky | layout::kBoxGenerated | layout::kBoxTopLayer)
            && (box->supportsPaintRecords() || box->kind == BoxKind::Text || box->kind == BoxKind::Inline
                || box->kind == BoxKind::LineBreak);
        const bool contentCandidate = restoring ? candidate && m_nodes[index].content : flow && flow->contentRecord;
        bool matches = candidate && supported && (nested || contentCandidate);
        const usize start = bytes.size();
        usize decorations = 0;
        if (candidate) {
            write(box->node);
            write(box->kind);
            write(box->style.get());
            write(box->flags & ~(layout::kBoxOverflowValid | layout::kBoxNeedsLayout | layout::kBoxChildNeedsLayout));
            write(box->width);
            write(box->height);
            write(box->border);
            decorations = bytes.size() - start;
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
        if (!cache.m_valid || bytes.size() > budget || (!restoring && m_nodes.size() >= 16384)) {
            cache.clear();
            return;
        }
        if (!restoring) {
            if (candidate)
                m_styles.push(box->style);
            auto slot = [&](u32 id, bool decoration) -> u32 {
                if (!id || id > cache.m_records.size())
                    return 0;
                const auto& record = cache.m_records[id - 1];
                return record.box == flow && (record.part == Part::Decorations) == decoration ? id : 0;
            };
            const u32 content = flow ? slot(flow->contentRecord, false) : 0;
            const u32 decoration = flow ? slot(flow->decorationRecord, true) : 0;
            if (anchor && (content || decoration)) {
                auto result = m_roots.add(box->node, index);
                if (!result.isNew)
                    *result.value = ~0u;
            }
            m_nodes.push({ start, decorations, bytes.size(), 0, content, decoration });
        } else if (candidate) {
            const auto& saved = m_nodes[index];
            const auto* input = m_inputs.data() + saved.start;
            const bool same = saved.decorations == decorations && !memcmp(input, bytes.data(), decorations);
            if (same && flow && saved.decoration) {
                flow->decorationRecord = saved.decoration;
                cache.m_records[saved.decoration - 1].box = flow;
                restored = true;
            }
            matches = matches && same && saved.end - saved.start == bytes.size()
                && !memcmp(input + decorations, bytes.data() + decorations, bytes.size() - decorations);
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
                    auto* owner = static_cast<layout::FlowBox*>(box);
                    owner->contentRecord = m_nodes[frame.index].content;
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

bool PaintCache::invalidateSvg(const style::StyleResolver& resolver)
{
    const auto& changed = resolver.restyledElements();
    const bool mutation = m_svgMutation;
    m_svgMutation = false;
    if (m_svgDependencies.isEmpty() || (!mutation && changed.isEmpty()))
        return false;
    bool invalidated = false;
    m_svgDependencies.forEach([&](layout::Box* const& box, const SvgDependencies& dependencies) {
        if (dependencies.instances) {
            box->invalidatePaint();
            invalidated = true;
            return;
        }
        for (const auto* dependency : dependencies.styles) {
            if (changed.contains(dependency)) {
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
        if (!(color & 0xff)) {
            for (Box* child = root->firstChild; child; child = child->next) {
                if (child->node && dom::isElement(child->node) && dom::tagId(dom::asElement(child->node)) == LXB_TAG_BODY) {
                    color = child->computed().background().backgroundColor.resolve(child->computed().color());
                    m_canvasSource = child;
                    break;
                }
            }
        }
        if (color & 0xff)
            m_canvasColor = blendCanvas(color, m_canvasColor);
    }
    m_documentCache = cache;
    m_cache = cache;
    if (cache) {
        if (previous && cache->m_valid && cache->m_canvasSource == (m_canvasSource ? m_canvasSource->node : nullptr) && cache->m_editor == m_nativeEditor) {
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
