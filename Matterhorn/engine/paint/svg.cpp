#include "paint/svg.h"

#include "image/svg_image.h"
#include "layout/box_model.h"
#include "platform/clock.h"
#include "platform/trace.h"
#include "style/computed_value.h"
#include "style/style_resolver.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define NANOSVG_IMPLEMENTATION
#define NANOSVGRAST_IMPLEMENTATION
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wsign-compare"
#include "nanosvg/nanosvg.h"
#include "nanosvg/nanosvgrast.h"
#pragma clang diagnostic pop

namespace mh::paint {

struct SvgCache::Entry {
    struct Raster {
        const NSVGshape* first;
        const NSVGshape* last;
        float left;
        float top;
        float scale;
        u32 width;
        u32 height;
        Ref<image::Image> image;
    };

    Vector<char> markup;
    Vector<Raster, Pool::Image> rasters;
    NSVGimage* scene { nullptr };
    bool validBounds { false };
    usize bytes { 0 };
    u32 hash { 0 };

    static void destroy(Entry* entry)
    {
        nsvgDelete(entry->scene);
        destroyAt(entry);
        memory::deallocate(Pool::Image, entry, sizeof(Entry));
    }
};

SvgCache::~SvgCache()
{
    clear();
}

void SvgCache::clear()
{
    for (auto* entry : m_entries)
        Entry::destroy(entry);
    m_entries.clear();
    m_bytes = 0;
}

class SvgScene {
    using Entry = SvgCache::Entry;
    static constexpr usize kBudget = 4u << 20;
    static constexpr usize kMaxEntries = 128;

public:
    explicit SvgScene(SvgCache* cache) : m_cache(cache) {}
    SvgScene(const SvgScene&) = delete;
    SvgScene& operator=(const SvgScene&) = delete;

    ~SvgScene()
    {
        if (m_rasterizer)
            nsvgDeleteRasterizer(m_rasterizer);
        if (!m_entry) {
            if (m_scene)
                nsvgDelete(m_scene);
            return;
        }
        auto& cache = *m_cache;
        while (cache.m_entries.size() >= kMaxEntries || cache.m_bytes + m_entry->bytes > kBudget) {
            auto* oldest = cache.m_entries[0];
            cache.m_entries.remove(0);
            cache.m_bytes -= oldest->bytes;
            Entry::destroy(oldest);
        }
        cache.m_entries.push(m_entry);
        cache.m_bytes += m_entry->bytes;
        const u64 now = platform::monotonicMilliseconds();
        if (now >= cache.m_nextReport) {
            cache.m_nextReport = now + 1000;
            platform::trace::event("svg.cache", platform::trace::navigation(),
                "parsed=%u reused=%u rasterized=%u hits=%u bytes=%zu", cache.m_parsed, cache.m_reused,
                cache.m_rasterized, cache.m_hits, cache.m_bytes);
        }
    }

    NSVGimage* parse(Vector<char>& markup)
    {
        const u32 hash = m_cache ? hashBytes(markup.data(), markup.size()) : 0;
        if (m_cache) {
            auto& entries = m_cache->m_entries;
            for (usize i = entries.size(); i; --i) {
                auto* entry = entries[i - 1];
                if (entry->hash != hash || entry->markup.size() != markup.size()
                    || memcmp(entry->markup.data(), markup.data(), markup.size()))
                    continue;
                entries.remove(i - 1);
                m_cache->m_bytes -= entry->bytes;
                ++m_cache->m_reused;
                m_entry = entry;
                return entry->scene;
            }
            ++m_cache->m_parsed;
        }
        Vector<char> source;
        if (m_cache)
            source.append(markup.data(), markup.size());
        m_scene = nsvgParse(markup.data(), "px", 96);
        if (!m_scene || !m_cache)
            return m_scene;
        usize bytes = sizeof(Entry) + source.capacity() + sizeof(NSVGimage);
        for (const auto* shape = m_scene->shapes; shape; shape = shape->next) {
            bytes += sizeof(NSVGshape);
            for (const auto* path = shape->paths; path; path = path->next)
                bytes += sizeof(NSVGpath) + static_cast<usize>(path->npts) * 2 * sizeof(float);
            const NSVGpaint* paints[] { &shape->fill, &shape->stroke };
            for (const NSVGpaint* paint : paints) {
                if (paint->type == NSVG_PAINT_LINEAR_GRADIENT || paint->type == NSVG_PAINT_RADIAL_GRADIENT)
                    bytes += sizeof(NSVGgradient) + paint->gradient->nstops * sizeof(NSVGgradientStop);
            }
            if (bytes > kBudget)
                return m_scene;
        }
        if (bytes > kBudget)
            return m_scene;
        m_entry = constructAt<Entry>(memory::allocate(Pool::Image, sizeof(Entry)));
        m_entry->hash = hash;
        m_entry->markup = move(source);
        m_entry->bytes = bytes;
        m_entry->scene = m_scene;
        m_entry->validBounds = image::hasSvgRasterBounds(*m_scene);
        return m_scene;
    }

    bool validBounds() const
    {
        return m_entry ? m_entry->validBounds : m_scene && image::hasSvgRasterBounds(*m_scene);
    }

    Ref<image::Image> raster(NSVGimage& svg, NSVGshape* first, NSVGshape* last, float left, float top,
        float scale, u32 width, u32 height)
    {
        if (m_entry) {
            for (const auto& raster : m_entry->rasters) {
                if (raster.first == first && raster.last == last && raster.left == left && raster.top == top
                    && raster.scale == scale && raster.width == width && raster.height == height) {
                    if (++m_cache->m_hits == 1)
                        m_cache->m_nextReport = 0;
                    return raster.image;
                }
            }
        }
        if (!m_rasterizer)
            m_rasterizer = nsvgCreateRasterizer();
        if (!m_rasterizer)
            return {};
        if (m_cache)
            ++m_cache->m_rasterized;
        const usize size = static_cast<usize>(width) * height * 4;
        m_rgba.resize(size);
        auto* suffix = last->next;
        last->next = nullptr;
        NSVGimage span { svg.width, svg.height, first };
        nsvgRasterize(m_rasterizer, &span, -left * scale, -top * scale, scale, m_rgba.data(), width, height, width * 4);
        last->next = suffix;
        auto bitmap = image::Image::createFromRgba(width, height, m_rgba.data());
        const usize cost = size + sizeof(image::Image) + 2 * sizeof(Entry::Raster);
        if (bitmap && m_entry && m_entry->bytes + cost <= kBudget) {
            m_entry->rasters.push({ first, last, left, top, scale, width, height, bitmap });
            m_entry->bytes += cost;
        }
        return bitmap;
    }

private:
    SvgCache* m_cache;
    Entry* m_entry { nullptr };
    NSVGimage* m_scene { nullptr };
    NSVGrasterizer* m_rasterizer { nullptr };
    Vector<u8, Pool::Image> m_rgba;
};

namespace {

constexpr usize kMaximumMarkup = 48u << 10;
constexpr u32 kMaximumDepth = 24;
constexpr u32 kMaximumElements = 256;
constexpr float kMaximumCoordinate = 32768;

void append(Vector<char>& output, StringView value)
{
    output.append(value.data(), value.length());
}

void number(Vector<char>& output, float value)
{
    char buffer[32];
    int length = snprintf(buffer, sizeof(buffer), "%.8g", static_cast<double>(value));
    if (length > 0 && static_cast<usize>(length) < sizeof(buffer))
        output.append(buffer, static_cast<usize>(length));
}

void attribute(Vector<char>& output, StringView name, StringView value)
{
    if (value.isEmpty() || value.length() > (24u << 10) || output.size() + value.length() + name.length() + 4 > kMaximumMarkup)
        return;
    for (char c : value) {
        if (c == '"' || c == '\'' || c == '<' || c == '>' || c == '&' || !c)
            return;
    }
    output.push(' ');
    append(output, name);
    append(output, "=\"");
    append(output, value);
    output.push('"');
}

bool viewBox(dom::Element* element, float (&values)[4])
{
    auto text = dom::attribute(element, "viewBox");
    if (text.isEmpty())
        text = dom::attribute(element, "viewbox");
    if (text.isEmpty() || text.length() >= 128)
        return false;
    char buffer[128];
    memcpy(buffer, text.data(), text.length());
    buffer[text.length()] = 0;
    char* cursor = buffer;
    for (float& value : values) {
        while (*cursor == ',' || *cursor == ' ' || *cursor == '\r' || *cursor == '\n' || *cursor == '\t')
            ++cursor;
        char* end = nullptr;
        double parsed = strtod(cursor, &end);
        if (end == cursor || !isfinite(parsed) || fabs(parsed) > kMaximumCoordinate)
            return false;
        value = static_cast<float>(parsed);
        cursor = end;
    }
    return StringView::fromCString(cursor).trimmedAsciiWhitespace().isEmpty() && values[2] >= 0 && values[3] >= 0;
}

const style::ComputedStyle* computed(dom::Element* element)
{
    const auto* data = dom::data(element);
    return data ? static_cast<const style::ComputedStyle*>(data->style) : nullptr;
}

style::StyleRef resolvedStyle(dom::Element* element, style::StyleResolver& resolver)
{
    if (const auto* style = computed(element))
        return style::StyleRef::retain(const_cast<style::ComputedStyle*>(style));
    auto* parent = dom::parentElement(element);
    const auto inherited = parent ? resolvedStyle(parent, resolver) : style::StyleRef();
    return resolver.resolveElement(element, inherited.get(), false);
}

StringView hyperlink(dom::Element* element)
{
    return dom::attribute(element, dom::hasAttribute(element, "href") ? StringView("href") : StringView("xlink:href"));
}

dom::Element* localReference(dom::Element* scope, StringView href)
{
    href = href.trimmedAsciiWhitespace();
    if (href.length() < 2 || href[0] != '#')
        return nullptr;
    StringView id(href.data() + 1, href.length() - 1);
    dom::Node* root = dom::treeRoot(dom::asNode(scope));
    for (dom::Node* node = root; node; node = dom::nextInTree(root, node)) {
        if (node->ns == LXB_NS_SVG && dom::isElement(node) && dom::attribute(dom::asElement(node), "id") == id)
            return dom::asElement(node);
    }
    return nullptr;
}

float svgLength(dom::Element* element, StringView name, float basis, float fallback)
{
    auto value = dom::attribute(element, name).trimmedAsciiWhitespace();
    if (value.isEmpty() || value.length() >= 48)
        return fallback;
    char buffer[48];
    memcpy(buffer, value.data(), value.length());
    buffer[value.length()] = 0;
    char* end = nullptr;
    double parsed = strtod(buffer, &end);
    if (end == buffer || !isfinite(parsed))
        return fallback;
    StringView suffix = StringView::fromCString(end);
    if (suffix == "%")
        parsed *= basis / 100.0;
    else if (!suffix.isEmpty() && suffix != "px")
        return fallback;
    return fabs(parsed) <= kMaximumCoordinate ? static_cast<float>(parsed) : fallback;
}

void writeSvgMatrix(Vector<char>& output, const PlaneTransform& matrix)
{
    append(output, " transform=\"matrix(");
    const float values[] { matrix.a, matrix.b, matrix.c, matrix.d, matrix.e, matrix.f };
    for (float value : values) {
        number(output, value);
        output.push(' ');
    }
    append(output, ")\"");
}

PlaneTransform viewTransform(dom::Element* symbol, const float (&box)[4], float width, float height, bool includePosition = false)
{
    float xScale = width / box[2];
    float yScale = height / box[3];
    auto align = dom::attribute(symbol, "preserveAspectRatio").trimmedAsciiWhitespace();
    float dx = 0, dy = 0;
    if (align != "none") {
        xScale = yScale = align.endsWith("slice") ? fmaxf(xScale, yScale) : fminf(xScale, yScale);
        if (!align.startsWith("xMin"))
            dx = (width - box[2] * xScale) * (align.startsWith("xMax") ? 1 : 0.5f);
        if (align.find("YMin") == StringView::kNotFound)
            dy = (height - box[3] * yScale) * (align.find("YMax") != StringView::kNotFound ? 1 : 0.5f);
    }
    dx -= box[0] * xScale;
    dy -= box[1] * yScale;
    if (includePosition) {
        dx += svgLength(symbol, "x", width, 0);
        dy += svgLength(symbol, "y", height, 0);
    }
    return { xScale, 0, 0, yScale, dx, dy };
}

struct SvgShape {
    dom::Element* owner;
    u32 clip;
    Rect clipBounds;
    PlaneTransform clipTransform;
    css::Keyword pointerEvents { css::Keyword::Auto };
    bool visible { true };
    bool replaced { false };
    image::Image* picture { nullptr };
    Rect pictureBounds {};
};

struct SvgGeometryAncestor {
    const SvgGeometryAncestor* parent;
    const dom::Element* element;
};

struct SvgGradient {
    dom::Element* element;
    float width;
    float height;
    float opacity;
};

struct SvgViewport {
    float width;
    float height;
    u32 currentColor;
    style::StyleResolver& resolver;
    Vector<SvgShape>* shapes { nullptr };
    dom::Element* instanceOwner { nullptr };
    bool includeInvisible { false };
    u32 clip { 0 };
    const SvgGeometryAncestor* geometryAncestors { nullptr };
    const style::ComputedStyle* instanceParent { nullptr };
    dom::Element* untransformed { nullptr };
    SvgCache* cache { nullptr };
    SvgDependencies* dependencies { nullptr };
    Vector<SvgGradient>* gradients { nullptr };
    const layout::ReplacedContent* content { nullptr };
};

dom::Element* gradientReference(dom::Element* scope, StringView href)
{
    auto* target = localReference(scope, href);
    if (!target)
        return nullptr;
    const auto tag = dom::localName(target);
    return tag.equalsIgnoringAsciiCase("linearGradient") || tag.equalsIgnoringAsciiCase("radialGradient") ? target : nullptr;
}

usize gradientIndex(const SvgViewport& viewport, dom::Element* element, float opacity)
{
    auto& gradients = *viewport.gradients;
    for (usize index = 0; index < gradients.size(); ++index) {
        const auto& gradient = gradients[index];
        if (gradient.element == element && gradient.width == viewport.width && gradient.height == viewport.height
            && gradient.opacity == opacity)
            return index;
    }
    gradients.push({ element, viewport.width, viewport.height, opacity });
    return gradients.size() - 1;
}

void colorAttribute(Vector<char>& output, StringView name, StringView opacityName, u32 rgba, float opacity)
{
    char color[8];
    snprintf(color, sizeof(color), "#%06x", rgba >> 8);
    attribute(output, name, StringView(color, 7));
    if ((rgba & 255) != 255) {
        Vector<char> alpha;
        number(alpha, opacity * (rgba & 255) / 255);
        attribute(output, opacityName, StringView(alpha.data(), alpha.size()));
    }
}

void paintProperty(Vector<char>& output, dom::Element* element, const style::ComputedStyle& style, css::PropertyId id,
    StringView name, u32 currentColor, const SvgViewport& viewport)
{
    const auto& inherited = style.svgInherited();
    const bool fill = id == css::PropertyId::Fill;
    if (fill || id == css::PropertyId::Stroke) {
        const auto* paint = fill ? inherited.fill.get() : inherited.stroke.get();
        const auto opacityName = fill ? StringView("fill-opacity") : StringView("stroke-opacity");
        const float opacity = fill ? inherited.fillOpacity : inherited.strokeOpacity;
        const bool list = paint && paint->kind == css::ValueKind::List && paint->count;
        const auto* server = list ? &paint->items()[0] : paint;
        if (server && server->kind == css::ValueKind::Url) {
            if (auto* gradient = gradientReference(element, server->text())) {
                Vector<char> reference;
                append(reference, "url(#g");
                number(reference, gradientIndex(viewport, gradient, opacity));
                reference.push(')');
                attribute(output, name, StringView(reference.data(), reference.size()));
                return;
            }
            const auto* fallback = list && paint->count > 1 ? &paint->items()[1] : nullptr;
            if (!fallback || fallback->isKeyword(css::Keyword::None))
                attribute(output, name, "none");
            else
                colorAttribute(output, name, opacityName, fallback->kind == css::ValueKind::Color ? fallback->rgba() : currentColor, opacity);
            return;
        }
        if (paint && (paint->kind == css::ValueKind::Color || paint->isKeyword(css::Keyword::Currentcolor))) {
            colorAttribute(output, name, opacityName, paint->kind == css::ValueKind::Color ? paint->rgba() : currentColor, opacity);
            return;
        }
    }
    Vector<char> value;
    if (style::serializeComputedValue(style, id, value))
        attribute(output, name, StringView(value.data(), value.size()));
}

void appearance(Vector<char>& output, dom::Element* element, const style::ComputedStyle& style, bool root, u32 currentColor,
    const SvgViewport& viewport)
{
    using css::PropertyId;
    const struct { PropertyId id; StringView name; } properties[] = {
        { PropertyId::FillOpacity, "fill-opacity" }, { PropertyId::StrokeOpacity, "stroke-opacity" },
        { PropertyId::Fill, "fill" }, { PropertyId::Stroke, "stroke" }, { PropertyId::FillRule, "fill-rule" },
        { PropertyId::StrokeWidth, "stroke-width" }, { PropertyId::StrokeLinecap, "stroke-linecap" },
        { PropertyId::StrokeLinejoin, "stroke-linejoin" }, { PropertyId::StrokeMiterlimit, "stroke-miterlimit" }
    };
    for (const auto& property : properties)
        paintProperty(output, element, style, property.id, property.name, currentColor, viewport);
    if (!root && style.visual().opacity < 1) {
        Vector<char> opacity;
        number(opacity, style.visual().opacity);
        attribute(output, "opacity", StringView(opacity.data(), opacity.size()));
    }
}

void writeGradientStops(Vector<char>& output, const Vector<dom::Element*>& templates, float opacity, const SvgViewport& viewport)
{
    for (auto* source : templates) {
        float previous = 0;
        bool found = false;
        for (auto* stop = dom::firstElementChild(dom::asNode(source)); stop; stop = dom::nextElementSibling(stop)) {
            if (stop->node.ns != LXB_NS_SVG || dom::localName(stop) != "stop")
                continue;
            found = true;
            const auto style = resolvedStyle(stop, viewport.resolver);
            if (viewport.dependencies) {
                if (const auto* owner = dom::data(stop))
                    viewport.dependencies->styles.push(owner);
            }
            const u32 rgba = style->svg().stopColor.resolve(style->color());
            previous = fminf(1, fmaxf(previous, svgLength(stop, "offset", 1, 0)));
            char color[8];
            snprintf(color, sizeof(color), "#%06x", rgba >> 8);
            append(output, "<stop offset=\"");
            number(output, previous);
            append(output, "\" stop-color=\"");
            append(output, StringView(color, 7));
            append(output, "\" stop-opacity=\"");
            number(output, style->svg().stopOpacity * opacity * (rgba & 255) / 255);
            append(output, "\"/>");
        }
        if (found)
            return;
    }
}

void writeGradients(Vector<char>& output, const SvgViewport& viewport)
{
    struct Coordinate {
        StringView name;
        float fallback;
    };
    static constexpr Coordinate kLinear[] = { { "x1", 0 }, { "y1", 0 }, { "x2", 1 }, { "y2", 0 } };
    static constexpr Coordinate kRadial[] = { { "cx", 0.5f }, { "cy", 0.5f }, { "r", 0.5f } };
    for (usize index = 0; index < viewport.gradients->size(); ++index) {
        const auto& gradient = (*viewport.gradients)[index];
        Vector<dom::Element*> templates;
        for (auto* source = gradient.element; source && templates.size() < kMaximumDepth; source = gradientReference(source, hyperlink(source))) {
            bool visited = false;
            for (auto* known : templates)
                visited |= known == source;
            if (visited)
                break;
            templates.push(source);
        }
        const auto provider = [&](StringView name) {
            for (auto* source : templates) {
                if (dom::hasAttribute(source, name))
                    return source;
            }
            return gradient.element;
        };
        const auto inherited = [&](StringView name) {
            return dom::attribute(provider(name), name).trimmedAsciiWhitespace();
        };
        const bool radial = dom::localName(gradient.element).equalsIgnoringAsciiCase("radialGradient");
        const auto tag = radial ? StringView("radialGradient") : StringView("linearGradient");
        const bool userSpace = inherited("gradientUnits") == "userSpaceOnUse";
        output.push('<');
        append(output, tag);
        append(output, " id=\"g");
        number(output, index);
        append(output, userSpace ? StringView("\" gradientUnits=\"userSpaceOnUse\"") : StringView("\" gradientUnits=\"objectBoundingBox\""));
        attribute(output, "gradientTransform", inherited("gradientTransform"));
        attribute(output, "spreadMethod", inherited("spreadMethod"));
        const auto* coordinates = radial ? kRadial : kLinear;
        const usize count = radial ? sizeof(kRadial) / sizeof(kRadial[0]) : sizeof(kLinear) / sizeof(kLinear[0]);
        for (usize position = 0; position < count; ++position) {
            const auto& coordinate = coordinates[position];
            const float basis = !userSpace ? 1
                : coordinate.name == "r" ? hypotf(gradient.width, gradient.height) * 0.70710678118f
                : coordinate.name.endsWith("x") || coordinate.name.startsWith("x") ? gradient.width : gradient.height;
            const float length = svgLength(provider(coordinate.name), coordinate.name, basis, coordinate.fallback * basis);
            Vector<char> value;
            number(value, userSpace ? length : length * 100);
            if (!userSpace)
                value.push('%');
            attribute(output, coordinate.name, StringView(value.data(), value.size()));
        }
        output.push('>');
        writeGradientStops(output, templates, gradient.opacity, viewport);
        append(output, "</");
        append(output, tag);
        output.push('>');
    }
}

void serializeShape(dom::Element* element, Vector<char>& output, SvgViewport viewport, u32 depth, u32& remaining);

void geometryAttributes(Vector<char>& output, dom::Element* element, const style::ComputedStyle* style, const SvgViewport& viewport)
{
    const auto tag = dom::localName(element);
    const auto raw = [&](StringView name) {
        attribute(output, name, dom::attribute(element, name));
    };
    const auto metric = [&](StringView name, const style::Length& length, float basis) {
        if (length.isKeyword())
            return;
        Vector<char> value;
        number(value, length.resolve(basis));
        attribute(output, name, StringView(value.data(), value.size()));
    };
    if (style && tag == "rect") {
        metric("x", style->svg().x, viewport.width);
        metric("y", style->svg().y, viewport.height);
        metric("width", style->box().width, viewport.width);
        metric("height", style->box().height, viewport.height);
        metric("rx", style->svg().rx, viewport.width);
        metric("ry", style->svg().ry, viewport.height);
    } else if (style && (tag == "circle" || tag == "ellipse")) {
        metric("cx", style->svg().cx, viewport.width);
        metric("cy", style->svg().cy, viewport.height);
        if (tag == "circle") {
            const float basis = hypotf(viewport.width, viewport.height) * 0.70710678118f;
            metric("r", style->svg().r, basis);
        } else {
            metric("rx", style->svg().rx, viewport.width);
            metric("ry", style->svg().ry, viewport.height);
        }
    } else {
        const StringView names[] { "d", "points", "x1", "x2", "y1", "y2" };
        for (auto name : names)
            raw(name);
    }
}

PlaneRect shapeReference(dom::Element* element, const SvgViewport& viewport, const style::ComputedStyle* style, bool stroke, bool group)
{
    for (auto* ancestor = viewport.geometryAncestors; ancestor; ancestor = ancestor->parent) {
        if (ancestor->element == element)
            return {};
    }
    Vector<SvgGradient> gradients;
    auto shapeViewport = viewport;
    shapeViewport.gradients = &gradients;
    Vector<char> markup;
    append(markup, "<svg width=\"");
    number(markup, viewport.width);
    append(markup, "\" height=\"");
    number(markup, viewport.height);
    append(markup, "\">");
    if (dom::localName(element) == "use") {
        auto inner = shapeViewport;
        const SvgGeometryAncestor ancestor { viewport.geometryAncestors, element };
        inner.geometryAncestors = &ancestor;
        inner.untransformed = element;
        inner.shapes = nullptr;
        inner.includeInvisible = true;
        u32 remaining = kMaximumElements;
        serializeShape(element, markup, inner, 0, remaining);
    } else {
        markup.push('<');
        append(markup, group ? StringView("g") : dom::localName(element));
        if (stroke && style)
            appearance(markup, element, *style, false, style->color(), shapeViewport);
        if (group) {
            markup.push('>');
            auto childrenViewport = shapeViewport;
            childrenViewport.shapes = nullptr;
            childrenViewport.includeInvisible = true;
            if (childrenViewport.instanceParent)
                childrenViewport.instanceParent = style;
            const SvgGeometryAncestor ancestor { viewport.geometryAncestors, element };
            childrenViewport.geometryAncestors = &ancestor;
            u32 remaining = kMaximumElements;
            for (auto* child = dom::firstElementChild(dom::asNode(element)); child && remaining; child = dom::nextElementSibling(child))
                serializeShape(child, markup, childrenViewport, 0, remaining);
            append(markup, "</g>");
        } else {
            geometryAttributes(markup, element, style, viewport);
            append(markup, "/>");
        }
    }
    writeGradients(markup, shapeViewport);
    append(markup, "</svg>");
    markup.push(0);
    SvgScene geometry(viewport.cache);
    NSVGimage* image = geometry.parse(markup);
    if (!image)
        return {};
    PlaneRect result {};
    if (geometry.validBounds()) {
        auto* rasterizer = stroke ? nsvgCreateRasterizer() : nullptr;
        float left = INFINITY, top = INFINITY, right = -INFINITY, bottom = -INFINITY;
        auto include = [&](float x, float y) {
            left = fminf(left, x);
            top = fminf(top, y);
            right = fmaxf(right, x);
            bottom = fmaxf(bottom, y);
        };
        for (const auto* shape = image->shapes; shape; shape = shape->next) {
            const auto* b = shape->bounds;
            include(b[0], b[1]);
            include(b[2], b[3]);
            if (rasterizer && shape->stroke.type != NSVG_PAINT_NONE && shape->strokeWidth > 0) {
                auto outline = *shape;
                outline.strokeDashCount = 0;
                rasterizer->nedges = 0;
                constexpr float scale = 8;
                nsvg__flattenShapeStroke(rasterizer, &outline, scale);
                for (int index = 0; index < rasterizer->nedges; ++index) {
                    const auto& edge = rasterizer->edges[index];
                    include(edge.x0 / scale, edge.y0 / scale);
                    include(edge.x1 / scale, edge.y1 / scale);
                }
            }
        }
        if (rasterizer)
            nsvgDeleteRasterizer(rasterizer);
        if (isfinite(left))
            result = { left, top, right - left, bottom - top };
    }
    return result;
}

PlaneRect svgTransformReference(dom::Element* element, const style::ComputedStyle& style, const SvgViewport& viewport, bool shape)
{
    const auto type = style.visual().transformBox;
    const auto tag = dom::localName(element);
    const bool group = tag == "g" || tag == "a" || tag == "symbol";
    if ((shape || group || tag == "use") &&
        (type == css::Keyword::FillBox || type == css::Keyword::ContentBox || type == css::Keyword::StrokeBox || type == css::Keyword::BorderBox))
        return shapeReference(element, viewport, &style, type == css::Keyword::StrokeBox || type == css::Keyword::BorderBox, group);
    return { 0, 0, viewport.width, viewport.height };
}

void svgTransform(Vector<char>& output, dom::Element* element, const style::ComputedStyle* style,
    const SvgViewport& viewport, bool shape)
{
    if (element == viewport.untransformed)
        return;
    if (!style) {
        attribute(output, "transform", dom::attribute(element, "transform"));
        return;
    }
    const auto& visual = style->visual();
    const auto active = [](const style::Value* value) { return value && !value->isKeyword(css::Keyword::None); };
    if (!active(visual.transform.get()) && !active(visual.translate.get()) && !active(visual.rotate.get()) && !active(visual.scale.get()))
        return;
    const auto reference = svgTransformReference(element, *style, viewport, shape);
    const auto matrix = layout::styleSpatialTransform(visual, reference).project();
    writeSvgMatrix(output, matrix);

}

void serializeShape(dom::Element* element, Vector<char>& output, SvgViewport viewport, u32 depth, u32& remaining)
{
    if (element->node.ns != LXB_NS_SVG || depth >= kMaximumDepth || !remaining || output.size() >= kMaximumMarkup)
        return;
    --remaining;
    if (viewport.dependencies) {
        if (const auto* owner = dom::data(element))
            viewport.dependencies->styles.push(owner);
    }
    auto tag = dom::localName(element);
    style::StyleRef instanceStyle;
    if (viewport.instanceParent)
        instanceStyle = viewport.resolver.resolveElement(element, viewport.instanceParent, false);
    const auto* style = instanceStyle ? instanceStyle.get() : computed(element);
    if (style && style->display() == css::Keyword::None)
        return;
    const u32 currentColor = style ? style->color() : viewport.currentColor;
    const auto metric = [](const style::Length* length, float basis, float fallback) {
        return length && !length->isKeyword() ? length->resolve(basis) : fallback;
    };
    if (viewport.instanceParent)
        viewport.instanceParent = style;
    if (tag == "svg") {
        const float width = metric(style ? &style->box().width : nullptr, viewport.width, svgLength(element, "width", viewport.width, viewport.width));
        const float height = metric(style ? &style->box().height : nullptr, viewport.height, svgLength(element, "height", viewport.height, viewport.height));
        if (!(width > 0 && height > 0))
            return;
        float box[4] { 0, 0, width, height };
        if (viewBox(element, box) && !(box[2] > 0 && box[3] > 0))
            return;
        append(output, "<g");
        if (style)
            appearance(output, element, *style, false, currentColor, viewport);
        svgTransform(output, element, style, viewport, false);
        append(output, "><g");
        writeSvgMatrix(output, PlaneTransform::translation(
            metric(style ? &style->svg().x : nullptr, viewport.width, svgLength(element, "x", viewport.width, 0)),
            metric(style ? &style->svg().y : nullptr, viewport.height, svgLength(element, "y", viewport.height, 0))));
        output.push('>');
        const bool clip = !style || style->box().overflowX != css::Keyword::Visible || style->box().overflowY != css::Keyword::Visible;
        if (clip && viewport.shapes) {
            viewport.shapes->push({ nullptr, viewport.clip, { 0, 0, width, height }, {} });
            viewport.clip = viewport.shapes->size();
            append(output, "<rect fill=\"#000000\" opacity=\"0\" id=\"");
            number(output, viewport.clip);
            append(output, "\" width=\"");
            number(output, width);
            append(output, "\" height=\"");
            number(output, height);
            append(output, "\"/>");
        }
        append(output, "<g");
        writeSvgMatrix(output, viewTransform(element, box, width, height));
        output.push('>');
        viewport.width = box[2];
        viewport.height = box[3];
        for (auto* child = dom::firstElementChild(dom::asNode(element)); child && remaining; child = dom::nextElementSibling(child))
            serializeShape(child, output, viewport, depth + 1, remaining);
        append(output, "</g></g></g>");
        return;
    }
    if (tag == "use") {
        if (viewport.dependencies)
            viewport.dependencies->instances = true;
        auto* target = localReference(element, hyperlink(element));
        if (!target || target == element || !style)
            return;
        const auto targetTag = dom::localName(target);
        const bool hasViewport = targetTag == "symbol" || targetTag == "svg";
        float box[4];
        const float width = metric(&style->box().width, viewport.width, svgLength(element, "width", viewport.width, viewport.width));
        const float height = metric(&style->box().height, viewport.height, svgLength(element, "height", viewport.height, viewport.height));
        const bool scaled = hasViewport && viewBox(target, box);
        if (hasViewport && (!(width > 0 && height > 0) || (scaled && !(box[2] > 0 && box[3] > 0))))
            return;
        append(output, "<g");
        appearance(output, element, *style, false, currentColor, viewport);
        svgTransform(output, element, style, viewport, false);
        const auto offset = element == viewport.untransformed ? PlaneTransform {} : PlaneTransform::translation(
            metric(&style->svg().x, viewport.width, svgLength(element, "x", viewport.width, 0)),
            metric(&style->svg().y, viewport.height, svgLength(element, "y", viewport.height, 0)));
        append(output, "><g");
        writeSvgMatrix(output, offset);
        output.push('>');
        auto instance = viewport;
        instance.currentColor = currentColor;
        instance.instanceParent = style;
        if (!instance.instanceOwner)
            instance.instanceOwner = element;
        if (hasViewport) {
            auto targetStyle = viewport.resolver.resolveElement(target, style, false);
            if (targetStyle->display() != css::Keyword::None) {
                append(output, "<g");
                appearance(output, target, *targetStyle, false, targetStyle->color(), instance);
                svgTransform(output, target, targetStyle.get(), instance, false);
                output.push('>');
                if ((targetStyle->box().overflowX != css::Keyword::Visible
                    || (targetTag == "symbol" && targetStyle->box().overflowY != css::Keyword::Visible)) && instance.shapes) {
                    instance.shapes->push({ nullptr, instance.clip, { 0, 0, width, height }, {} });
                    instance.clip = instance.shapes->size();
                    append(output, "<rect fill=\"#000000\" opacity=\"0\" id=\"");
                    number(output, instance.clip);
                    append(output, "\" width=\"");
                    number(output, width);
                    append(output, "\" height=\"");
                    number(output, height);
                    append(output, "\"/>");
                }
                if (scaled) {
                    append(output, "<g");
                    writeSvgMatrix(output, viewTransform(target, box, width, height, true));
                    output.push('>');
                }
                instance.width = scaled ? box[2] : width;
                instance.height = scaled ? box[3] : height;
                instance.instanceParent = targetStyle.get();
                for (auto* child = dom::firstElementChild(dom::asNode(target)); child && remaining; child = dom::nextElementSibling(child))
                    serializeShape(child, output, instance, depth + 1, remaining);
                if (scaled)
                    append(output, "</g>");
                append(output, "</g>");
            }
        } else {
            serializeShape(target, output, instance, depth + 1, remaining);
        }
        append(output, "</g></g>");
        return;
    }
    if (tag == "image") {
        if (!style || (!viewport.includeInvisible && style->text().visibility != css::Keyword::Visible))
            return;
        image::Image* picture = viewport.content ? viewport.content->imageFor(element) : nullptr;
        if (viewport.content && (!picture || !picture->isDecodable()))
            return;
        const float naturalWidth = picture ? static_cast<float>(picture->info().width) : 0;
        const float naturalHeight = picture ? static_cast<float>(picture->info().height) : 0;
        float width = metric(&style->box().width, viewport.width, svgLength(element, "width", viewport.width, -1));
        float height = metric(&style->box().height, viewport.height, svgLength(element, "height", viewport.height, -1));
        if (width < 0 && height < 0) {
            width = naturalWidth;
            height = naturalHeight;
        } else if (width < 0) {
            width = naturalHeight > 0 ? height * naturalWidth / naturalHeight : 0;
        } else if (height < 0) {
            height = naturalWidth > 0 ? width * naturalHeight / naturalWidth : 0;
        }
        if (!(width > 0 && height > 0))
            return;
        const Rect bounds { metric(&style->svg().x, viewport.width, svgLength(element, "x", viewport.width, 0)),
            metric(&style->svg().y, viewport.height, svgLength(element, "y", viewport.height, 0)), width, height };
        append(output, "<rect fill=\"#000000\" stroke=\"none\" opacity=\"");
        number(output, style->visual().opacity);
        const struct { StringView name; float value; } geometry[] = {
            { "\" x=\"", bounds.x }, { "\" y=\"", bounds.y }, { "\" width=\"", bounds.width }, { "\" height=\"", bounds.height }
        };
        for (const auto& entry : geometry) {
            append(output, entry.name);
            number(output, entry.value);
        }
        output.push('"');
        svgTransform(output, element, style, viewport, false);
        if (viewport.shapes) {
            SvgShape shape { viewport.instanceOwner ? viewport.instanceOwner : element, viewport.clip, bounds, {},
                style->text().pointerEvents, style->text().visibility == css::Keyword::Visible, true, picture };
            if (picture) {
                const float box[4] { 0, 0, naturalWidth, naturalHeight };
                const auto fit = viewTransform(element, box, width, height);
                shape.pictureBounds = { bounds.x + fit.e, bounds.y + fit.f, naturalWidth * fit.a, naturalHeight * fit.d };
            }
            viewport.shapes->push(shape);
            append(output, " id=\"");
            number(output, viewport.shapes->size());
            output.push('"');
        }
        append(output, "/>");
        return;
    }
    bool group = tag == "g" || tag == "a";
    if (!group && tag != "path" && tag != "rect" && tag != "circle" && tag != "ellipse"
        && tag != "line" && tag != "polygon" && tag != "polyline")
        return;
    if (!group && !viewport.includeInvisible && style && style->text().visibility != css::Keyword::Visible)
        return;
    if (!style)
        return;
    if (group)
        tag = "g";
    output.push('<');
    append(output, tag);
    appearance(output, element, *style, false, currentColor, viewport);
    geometryAttributes(output, element, style, viewport);
    svgTransform(output, element, style, viewport, !group);
    if (!group) {
        if (viewport.shapes) {
            viewport.shapes->push({ viewport.instanceOwner ? viewport.instanceOwner : element, viewport.clip, {}, {},
                style->text().pointerEvents, style->text().visibility == css::Keyword::Visible });
            append(output, " id=\"");
            number(output, viewport.shapes->size());
            output.push('"');
        }
        append(output, "/>");
        return;
    }
    output.push('>');
    for (auto* child = dom::firstElementChild(dom::asNode(element)); child && remaining; child = dom::nextElementSibling(child))
        serializeShape(child, output, viewport, depth + 1, remaining);
    append(output, "</g>");
}

bool svgViewBox(dom::Element* element, float width, float height, float (&values)[4])
{
    if (!viewBox(element, values)) {
        values[0] = values[1] = 0;
        values[2] = width;
        values[3] = height;
    }
    return values[2] > 0 && values[3] > 0;
}

NSVGimage* buildSvg(dom::Element* element, float width, float height, const float (&values)[4], Vector<SvgShape>* shapes,
    style::StyleResolver& resolver, SvgScene& scene, SvgCache* cache, bool includeInvisible, SvgDependencies* dependencies = nullptr,
    const layout::ReplacedContent* content = nullptr)
{
    Vector<char> markup;
    append(markup, "<svg width=\"");
    number(markup, width);
    append(markup, "\" height=\"");
    number(markup, height);
    append(markup, "\" viewBox=\"");
    for (float value : values) {
        number(markup, value);
        markup.push(' ');
    }
    markup.push('"');
    attribute(markup, "preserveAspectRatio", dom::attribute(element, "preserveAspectRatio"));
    const auto* style = computed(element);
    u32 currentColor = style ? style->color() : 0x000000ff;
    Vector<SvgGradient> gradients;
    SvgViewport context { values[2], values[3], currentColor, resolver, shapes };
    context.includeInvisible = includeInvisible;
    context.cache = cache;
    context.dependencies = dependencies;
    context.gradients = &gradients;
    context.content = content;
    if (style)
        appearance(markup, element, *style, true, currentColor, context);
    markup.push('>');
    u32 remaining = kMaximumElements;
    for (auto* child = dom::firstElementChild(dom::asNode(element)); child && remaining; child = dom::nextElementSibling(child))
        serializeShape(child, markup, context, 0, remaining);
    writeGradients(markup, context);
    append(markup, "</svg>");
    markup.push(0);
    return scene.parse(markup);
}

u32 svgShapeIndex(const NSVGshape& shape, const Vector<SvgShape>& shapes)
{
    const unsigned long index = strtoul(shape.id, nullptr, 10);
    return index && index <= shapes.size() ? static_cast<u32>(index) : 0;
}

void resolveSvgClips(NSVGimage& image, Vector<SvgShape>& shapes, const PlaneTransform& view)
{
    for (const auto* shape = image.shapes; shape; shape = shape->next) {
        const auto index = svgShapeIndex(*shape, shapes);
        if (!index || (shapes[index - 1].owner && !shapes[index - 1].replaced))
            continue;
        const auto* t = shape->xform;
        shapes[index - 1].clipTransform = view * PlaneTransform { t[0], t[1], t[2], t[3], t[4], t[5] };
    }
}

void pushSvgClips(DisplayList& list, const Vector<SvgShape>& shapes, u32 clip)
{
    for (; clip; clip = shapes[clip - 1].clip) {
        const auto& entry = shapes[clip - 1];
        list.pushTransform(entry.clipTransform);
        list.pushClip(entry.clipBounds);
        list.popTransform();
    }
}

void paintSvgPicture(DisplayList& list, const Vector<SvgShape>& shapes, const SvgShape& shape, const Rect& viewport, float opacity, float scale, SvgCache* cache)
{
    const Rect& bounds = shape.pictureBounds;
    const auto& transform = shape.clipTransform;
    Ref<image::Image> image = shape.picture->info().format == image::ImageFormat::Svg
        ? rasterizeSvgImage(*shape.picture, bounds.width, bounds.height, scale * sqrtf(fabsf(transform.a * transform.d - transform.b * transform.c)), cache)
        : Ref<image::Image>::retain(shape.picture);
    if (!image || !(opacity > 0))
        return;
    list.pushClip(viewport);
    pushSvgClips(list, shapes, shape.clip);
    if (opacity < 1)
        list.beginLayer(opacity);
    list.pushTransform(transform);
    list.drawImage(*image, bounds, shape.clipBounds);
    list.popTransform();
    if (opacity < 1)
        list.endLayer();
    for (u32 clip = shape.clip; clip; clip = shapes[clip - 1].clip)
        list.popClip();
    list.popClip();
}

}

float svgAspectRatio(dom::Element* element)
{
    float values[4];
    return viewBox(element, values) && values[2] > 0 && values[3] > 0 ? values[2] / values[3] : 0;
}

void paintInlineSvg(dom::Element* element, const Rect& viewport, DisplayList& list, float scale, style::StyleResolver& resolver,
    SvgCache* cache, SvgDependencies* dependencies, const layout::ReplacedContent* content)
{
    if (viewport.isEmpty())
        return;
    float values[4];
    if (!svgViewBox(element, viewport.width, viewport.height, values))
        return;
    const float density = fminf(fmaxf(1, scale), 1024 / fmaxf(viewport.width, viewport.height));
    const float viewportWidth = fmaxf(1, ceilf(viewport.width * density));
    const float viewportHeight = fmaxf(1, ceilf(viewport.height * density));
    Vector<SvgShape> elements;
    SvgScene scene(cache);
    NSVGimage* svg = buildSvg(element, viewportWidth, viewportHeight, values, &elements, resolver, scene, cache, false, dependencies, content);
    if (!svg)
        return;
    if (scene.validBounds()) {
        const auto* style = computed(element);
        const bool visibleX = style && style->box().overflowX == css::Keyword::Visible;
        const bool visibleY = style && style->box().overflowY == css::Keyword::Visible;
        float left = 0, top = 0, right = viewportWidth, bottom = viewportHeight;
        if (visibleX || visibleY) {
            for (const auto* shape = svg->shapes; shape; shape = shape->next) {
                const auto index = svgShapeIndex(*shape, elements);
                if (!index || !elements[index - 1].owner)
                    continue;
                const float stroke = shape->stroke.type == NSVG_PAINT_NONE ? 0
                    : shape->strokeWidth * fmaxf(1, shape->miterLimit) / 2;
                if (visibleX) {
                    left = fminf(left, floorf(shape->bounds[0] - stroke));
                    right = fmaxf(right, ceilf(shape->bounds[2] + stroke));
                }
                if (visibleY) {
                    top = fminf(top, floorf(shape->bounds[1] - stroke));
                    bottom = fmaxf(bottom, ceilf(shape->bounds[3] + stroke));
                }
            }
        }
        const float imageWidth = right - left;
        const float imageHeight = bottom - top;
        const float rasterScale = fminf(1, fminf(1024 / fmaxf(imageWidth, imageHeight), sqrtf((512u << 10) / (imageWidth * imageHeight))));
        const u32 width = static_cast<u32>(fmaxf(1, floorf(imageWidth * rasterScale)));
        const u32 height = static_cast<u32>(fmaxf(1, floorf(imageHeight * rasterScale)));
        const Rect destination { viewport.x + left * viewport.width / viewportWidth,
            viewport.y + top * viewport.height / viewportHeight,
            width / rasterScale * viewport.width / viewportWidth, height / rasterScale * viewport.height / viewportHeight };
        resolveSvgClips(*svg, elements, PlaneTransform::translation(viewport.x, viewport.y)
            * viewTransform(element, values, viewport.width, viewport.height));
        for (auto* first = svg->shapes; first;) {
            const u32 index = svgShapeIndex(*first, elements);
            if (!index || !elements[index - 1].owner) {
                first = first->next;
                continue;
            }
            if (elements[index - 1].replaced) {
                if (elements[index - 1].picture)
                    paintSvgPicture(list, elements, elements[index - 1], destination, first->opacity, scale, cache);
                first = first->next;
                continue;
            }
            const u32 clip = elements[index - 1].clip;
            auto* last = first;
            while (last->next) {
                const u32 next = svgShapeIndex(*last->next, elements);
                if (!next || !elements[next - 1].owner || elements[next - 1].replaced || elements[next - 1].clip != clip)
                    break;
                last = last->next;
            }
            if (auto image = scene.raster(*svg, first, last, left, top, rasterScale, width, height)) {
                pushSvgClips(list, elements, clip);
                list.drawImage(*image, destination, destination);
                for (u32 current = clip; current; current = elements[current - 1].clip)
                    list.popClip();
            }
            first = last->next;
        }
    }
}

Ref<image::Image> rasterizeSvgImage(const image::Image& picture, float width, float height, float scale, SvgCache* cache)
{
    const float longest = fmaxf(width, height);
    const float density = fminf(fminf(fmaxf(1, scale), 1024 / longest), sqrtf((512u << 10) / (width * height)));
    const u32 pixelWidth = static_cast<u32>(fmaxf(1, ceilf(width * density)));
    const u32 pixelHeight = static_cast<u32>(fmaxf(1, ceilf(height * density)));
    Vector<char> markup = image::svgMarkup(picture.data(), picture.size(), static_cast<float>(pixelWidth), static_cast<float>(pixelHeight));
    if (markup.isEmpty())
        return {};
    SvgScene scene(cache);
    NSVGimage* svg = scene.parse(markup);
    if (!svg || !scene.validBounds())
        return {};
    auto* last = svg->shapes;
    while (last->next)
        last = last->next;
    return scene.raster(*svg, svg->shapes, last, 0, 0, 1, pixelWidth, pixelHeight);
}

void paintSvgImage(const image::Image& picture, const Rect& viewport, const Rect& clip, DisplayList& list, float scale, SvgCache* cache)
{
    if (viewport.isEmpty() || clip.isEmpty())
        return;
    if (auto image = rasterizeSvgImage(picture, viewport.width, viewport.height, scale, cache))
        list.drawImage(*image, viewport, clip);
}

dom::Element* inlineSvgHit(dom::Element* root, float width, float height, float x, float y, style::StyleResolver& resolver, SvgCache* cache)
{
    if (!isfinite(x) || !isfinite(y))
        return nullptr;
    const auto* style = computed(root);
    if (((x < 0 || x >= width) && (!style || style->box().overflowX != css::Keyword::Visible))
        || ((y < 0 || y >= height) && (!style || style->box().overflowY != css::Keyword::Visible)))
        return nullptr;
    float values[4];
    if (!svgViewBox(root, width, height, values))
        return nullptr;
    Vector<SvgShape> elements;
    SvgScene parsed(cache);
    NSVGimage* scene = buildSvg(root, width, height, values, &elements, resolver, parsed, cache, true);
    if (!scene)
        return nullptr;
    dom::Element* hit = nullptr;
    if (parsed.validBounds()) {
        resolveSvgClips(*scene, elements, viewTransform(root, values, width, height));
        auto* rasterizer = nsvgCreateRasterizer();
        for (const NSVGshape* shape = scene->shapes; rasterizer && shape; shape = shape->next) {
            const u32 index = svgShapeIndex(*shape, elements);
            auto* owner = index ? elements[index - 1].owner : nullptr;
            if (!owner)
                continue;
            const auto& geometry = elements[index - 1];
            bool clipped = false;
            for (u32 clip = elements[index - 1].clip; clip; clip = elements[clip - 1].clip) {
                const auto& entry = elements[clip - 1];
                PlaneTransform inverse;
                if (!entry.clipTransform.inverse(inverse)) {
                    clipped = true;
                    break;
                }
                const auto point = inverse.map(x, y);
                if (!(point.x >= 0 && point.x < entry.clipBounds.width && point.y >= 0 && point.y < entry.clipBounds.height)) {
                    clipped = true;
                    break;
                }
            }
            if (clipped)
                continue;
            using css::Keyword;
            const auto type = geometry.pointerEvents;
            if (type == Keyword::None)
                continue;
            const bool requirePainted = type == Keyword::Auto || type == Keyword::Visiblepainted || type == Keyword::Painted;
            const bool allowFill = type != Keyword::Stroke && type != Keyword::Visiblestroke;
            const bool allowStroke = type != Keyword::Fill && type != Keyword::Visiblefill;
            if (!geometry.visible && (type == Keyword::Auto || type == Keyword::Visiblepainted ||
                type == Keyword::Visible || type == Keyword::Visiblestroke || type == Keyword::Visiblefill))
                continue;
            const auto* b = shape->bounds;
            if (type == Keyword::BoundingBox) {
                if (x >= b[0] && x <= b[2] && y >= b[1] && y <= b[3])
                    hit = owner;
                continue;
            }
            const float stroke = allowStroke ? shape->strokeWidth * fmaxf(1, shape->miterLimit) : 0;
            if (!(x >= b[0] - stroke && x <= b[2] + stroke && y >= b[1] - stroke && y <= b[3] + stroke))
                continue;
            NSVGshape mask = *shape;
            mask.next = nullptr;
            mask.opacity = 1;
            mask.fill.type = allowFill && (!requirePainted || shape->fill.type != NSVG_PAINT_NONE) ? NSVG_PAINT_COLOR : NSVG_PAINT_NONE;
            mask.stroke.type = allowStroke && (!requirePainted || shape->stroke.type != NSVG_PAINT_NONE) ? NSVG_PAINT_COLOR : NSVG_PAINT_NONE;
            mask.stroke.color = mask.fill.color = 0xffffffff;
            NSVGimage probe { width, height, &mask };
            u8 rgba[4] {};
            nsvgRasterize(rasterizer, &probe, .5f - 16 * x, .5f - 16 * y, 16, rgba, 1, 1, 4);
            if (rgba[3] >= 128)
                hit = owner;
        }
        if (rasterizer)
            nsvgDeleteRasterizer(rasterizer);
    }
    return hit;
}

bool inlineSvgBounds(dom::Element* root, dom::Element* element, float width, float height,
    const PlaneTransform& coordinates, PlaneRect& result, style::StyleResolver& resolver, SvgCache* cache)
{
    float values[4];
    if (!svgViewBox(root, width, height, values))
        return false;
    Vector<SvgShape> elements;
    SvgScene parsed(cache);
    NSVGimage* scene = buildSvg(root, width, height, values, &elements, resolver, parsed, cache, true);
    if (!scene)
        return false;
    const auto view = viewTransform(root, values, width, height);
    bool found = false;
    for (auto* shape = scene->shapes; shape; shape = shape->next) {
        const u32 index = svgShapeIndex(*shape, elements);
        auto* owner = index ? elements[index - 1].owner : nullptr;
        auto* ancestor = owner ? dom::asNode(owner) : nullptr;
        while (ancestor && ancestor != dom::asNode(element))
            ancestor = ancestor->parent;
        if (!ancestor)
            continue;
        const auto* t = shape->xform;
        const auto transform = view * PlaneTransform { t[0], t[1], t[2], t[3], t[4], t[5] };
        PlaneTransform inverse;
        PlaneRect bounds;
        if (transform.inverse(inverse)) {
            float unmap[] { inverse.a, inverse.b, inverse.c, inverse.d, inverse.e, inverse.f };
            float local[4] {};
            nsvg__getLocalBounds(local, shape, unmap);
            bounds = (coordinates * transform).bounds(local[0], local[1], local[2] - local[0], local[3] - local[1]);
        } else {
            const auto* b = shape->bounds;
            bounds = coordinates.bounds(b[0], b[1], b[2] - b[0], b[3] - b[1]);
        }
        if (!found) {
            result = bounds;
            found = true;
        } else {
            const float left = fminf(result.x, bounds.x), top = fminf(result.y, bounds.y);
            const float right = fmaxf(result.x + result.width, bounds.x + bounds.width);
            const float bottom = fmaxf(result.y + result.height, bounds.y + bounds.height);
            result = { left, top, right - left, bottom - top };
        }
    }
    return found;
}

bool inlineSvgComputedTransform(dom::Element* root, dom::Element* element, float width, float height, Vector<char>& output, style::StyleResolver& resolver, SvgCache* cache)
{
    float values[4];
    const auto* style = computed(element);
    if (!style || !svgViewBox(root, width, height, values))
        return false;
    const auto tag = dom::localName(element);
    const bool shape = tag == "path" || tag == "rect" || tag == "circle" || tag == "ellipse" ||
        tag == "line" || tag == "polygon" || tag == "polyline";
    SvgViewport viewport { values[2], values[3], style->color(), resolver };
    viewport.cache = cache;
    return layout::serializeStyleTransform(style->visual(), svgTransformReference(element, *style, viewport, shape), output);
}

}
