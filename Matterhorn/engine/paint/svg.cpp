#include "paint/svg.h"
#include "paint/style_values.h"
#include "paint/svg_document.h"

#include "image/svg_image.h"
#include "layout/box_model.h"
#include "layout/layout_context.h"
#include "paint/svg_text.h"
#include "platform/clock.h"
#include "platform/trace.h"
#include "style/computed_value.h"
#include "style/style_resolver.h"
#include "text/glyph_cache.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

namespace {

using mh::usize;

double svgPowerOfTen(double base, double exponent)
{
    static constexpr double powers[] = { 1, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15, 1e16, 1e17, 1e18, 1e19, 1e20, 1e21, 1e22 };
    if (base == 10 && exponent >= 0 && exponent <= 22) {
        const int index = static_cast<int>(exponent);
        if (index == exponent)
            return powers[index];
    }
    return pow(base, exponent);
}

long long svgWholeNumber(const char* text, char** end, int base)
{
    constexpr int exactDigits = 9;
    unsigned value = 0;
    const char* cursor = text;
    for (; cursor - text < exactDigits && *cursor >= '0' && *cursor <= '9'; ++cursor)
        value = value * 10 + static_cast<unsigned>(*cursor - '0');
    if (cursor == text)
        return strtoll(text, end, base);
    long long whole = value;
    for (; cursor - text < exactDigits * 2 && *cursor >= '0' && *cursor <= '9'; ++cursor)
        whole = whole * 10 + (*cursor - '0');
    if (*cursor >= '0' && *cursor <= '9')
        return strtoll(text, end, base);
    *end = const_cast<char*>(cursor);
    return whole;
}

int svgHexDigit(char value)
{
    return value >= '0' && value <= '9' ? value - '0' : value >= 'a' && value <= 'f' ? value - 'a' + 10
        : value >= 'A' && value <= 'F' ? value - 'A' + 10 : -1;
}

template <typename... Channels> int svgScan(const char* text, const char* format, Channels... channels)
{
    if (text[0] == '#' && !strcmp(format, "#%2x%2x%2x")) {
        unsigned* const outputs[] = { channels... };
        int digits[6];
        usize count = 0;
        while (count < 6 && (digits[count] = svgHexDigit(text[count + 1])) >= 0)
            ++count;
        if (count == 6) {
            for (usize index = 0; index < 3; ++index)
                *outputs[index] = static_cast<unsigned>(digits[index * 2] * 16 + digits[index * 2 + 1]);
            return 3;
        }
    }
    return sscanf(text, format, channels...);
}

}

#define sscanf svgScan
#define strtoll svgWholeNumber
#define pow svgPowerOfTen
#define NANOSVG_ALL_COLOR_KEYWORDS
#define NANOSVG_IMPLEMENTATION
#define NANOSVGRAST_IMPLEMENTATION
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wsign-compare"
#include "nanosvg/nanosvg.h"
#include "nanosvg/nanosvgrast.h"
#pragma clang diagnostic pop
#undef sscanf
#undef strtoll
#undef pow

namespace mh::paint {

constexpr float kMaximumRasterCoordinate = 32768;
constexpr usize kMaximumRasterPoints = 256u << 10;

static bool hasSvgRasterBounds(const NSVGimage& scene)
{
    usize points = 0;
    for (const NSVGshape* shape = scene.shapes; shape; shape = shape->next) {
        if (!isfinite(shape->strokeWidth) || fabsf(shape->strokeWidth) > kMaximumRasterCoordinate)
            return false;
        for (const NSVGpath* path = shape->paths; path; path = path->next) {
            if (path->npts < 0 || static_cast<usize>(path->npts) > kMaximumRasterPoints - points)
                return false;
            points += static_cast<usize>(path->npts);
            for (int index = 0; index < path->npts * 2; ++index) {
                if (!isfinite(path->pts[index]) || fabsf(path->pts[index]) > kMaximumRasterCoordinate)
                    return false;
            }
        }
    }
    return points != 0;
}

struct SvgDrawing {
    AtomicRefCount refCount { 1 };
    NSVGimage* image;

    explicit SvgDrawing(NSVGimage* scene) : image(scene) {}

    static Ref<SvgDrawing> create(NSVGimage* scene)
    {
        return Ref<SvgDrawing>::adopt(constructAt<SvgDrawing>(memory::allocate(Pool::Image, sizeof(SvgDrawing)), scene));
    }

    static void destroy(SvgDrawing* drawing)
    {
        nsvgDelete(drawing->image);
        destroyAt(drawing);
        memory::deallocate(Pool::Image, drawing, sizeof(SvgDrawing));
    }
};

struct SvgRasterJob {
    Ref<SvgDrawing> drawing;
    Vector<NSVGshape, Pool::Image> shapes;
    float left;
    float top;
    float scale;
    i32 column;
    i32 row;

    static bool paint(void* context, image::Bitmap& bitmap)
    {
        SvgRasterJob& job = *static_cast<SvgRasterJob*>(context);
        for (usize index = 0; index < job.shapes.size(); ++index)
            job.shapes[index].next = index + 1 < job.shapes.size() ? &job.shapes[index + 1] : nullptr;
        NSVGrasterizer* rasterizer = nsvgCreateRasterizer();
        if (!rasterizer)
            return false;
        NSVGimage scene { job.drawing->image->width, job.drawing->image->height, job.shapes.data() };
        auto* bytes = reinterpret_cast<u8*>(bitmap.pixels);
        const int width = static_cast<int>(bitmap.width), height = static_cast<int>(bitmap.height);
        nsvgRasterizePart(rasterizer, &scene, -job.left * job.scale, -job.top * job.scale, job.scale, job.column, job.row, bytes, width, height, width * 4);
        nsvgDeleteRasterizer(rasterizer);
        image::premultiplyRgba(bytes, bitmap.pixels, static_cast<usize>(bitmap.width) * bitmap.height);
        return true;
    }

    static void release(void* context)
    {
        auto* job = static_cast<SvgRasterJob*>(context);
        destroyAt(job);
        memory::deallocate(Pool::Image, job, sizeof(SvgRasterJob));
    }
};

enum class SvgMaskKind : u8 { None, Luminance, Alpha, Clip };

struct SvgMaskLayer {
    Vector<NSVGshape, Pool::Image> shapes;
    SvgMaskKind kind { SvgMaskKind::None };
};

struct SvgMaskedJob {
    Ref<SvgDrawing> drawing;
    Vector<NSVGshape, Pool::Image> shapes;
    Vector<SvgMaskLayer, Pool::Image> masks;
    float left;
    float top;
    float scale;

    bool rasterize(Vector<NSVGshape, Pool::Image>& list, u8* bytes, const image::Bitmap& bitmap) const
    {
        for (usize index = 0; index < list.size(); ++index)
            list[index].next = index + 1 < list.size() ? &list[index + 1] : nullptr;
        NSVGrasterizer* rasterizer = nsvgCreateRasterizer();
        if (!rasterizer)
            return false;
        NSVGimage scene { drawing->image->width, drawing->image->height, list.size() ? list.data() : nullptr };
        const int width = static_cast<int>(bitmap.width), height = static_cast<int>(bitmap.height);
        nsvgRasterize(rasterizer, &scene, -left * scale, -top * scale, scale, bytes, width, height, width * 4);
        nsvgDeleteRasterizer(rasterizer);
        return true;
    }

    static bool paint(void* context, image::Bitmap& bitmap)
    {
        SvgMaskedJob& job = *static_cast<SvgMaskedJob*>(context);
        auto* bytes = reinterpret_cast<u8*>(bitmap.pixels);
        const usize count = static_cast<usize>(bitmap.width) * bitmap.height;
        if (!job.rasterize(job.shapes, bytes, bitmap))
            return false;
        Vector<u8, Pool::Image> coverage;
        for (SvgMaskLayer& mask : job.masks) {
            coverage.clear();
            coverage.resize(count * 4);
            if (!job.rasterize(mask.shapes, coverage.data(), bitmap))
                return false;
            for (usize pixel = 0; pixel < count; ++pixel) {
                const u8* color = coverage.data() + pixel * 4;
                u32 weight = color[3];
                if (mask.kind == SvgMaskKind::Luminance)
                    weight = weight * (color[0] * 54 + color[1] * 183 + color[2] * 19) / (255 * 256);
                u8& alpha = bytes[pixel * 4 + 3];
                alpha = static_cast<u8>((alpha * weight + 127) / 255);
            }
        }
        image::premultiplyRgba(bytes, bitmap.pixels, count);
        return true;
    }

    static void release(void* context)
    {
        auto* job = static_cast<SvgMaskedJob*>(context);
        destroyAt(job);
        memory::deallocate(Pool::Image, job, sizeof(SvgMaskedJob));
    }
};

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
    Ref<SvgDrawing> drawing;
    bool validBounds { false };
    usize bytes { 0 };
    u32 hash { 0 };

    static void destroy(Entry* entry)
    {
        destroyAt(entry);
        memory::deallocate(Pool::Image, entry, sizeof(Entry));
    }
};

struct SvgPieces::Piece {
    Ref<SvgDrawing> drawing;
    Vector<const NSVGshape*, Pool::Image> shapes;
    PixelRect area;
    float left;
    float top;
    float scale;
    Ref<image::Image> image;

    static void destroy(Piece* piece)
    {
        destroyAt(piece);
        memory::deallocate(Pool::Image, piece, sizeof(Piece));
    }
};

SvgPieces& SvgPieces::operator=(SvgPieces&& other)
{
    if (this != &other) {
        clear();
        m_pieces = move(other.m_pieces);
    }
    return *this;
}

void SvgPieces::clear()
{
    for (auto* piece : m_pieces)
        Piece::destroy(piece);
    m_pieces.clear();
}

static bool samePaint(const NSVGpaint& first, const NSVGpaint& second)
{
    if (first.type != second.type)
        return false;
    if (first.type != NSVG_PAINT_LINEAR_GRADIENT && first.type != NSVG_PAINT_RADIAL_GRADIENT)
        return first.type == NSVG_PAINT_NONE || first.color == second.color;
    const auto& from = *first.gradient;
    const auto& to = *second.gradient;
    if (from.nstops != to.nstops || from.spread != to.spread
        || (first.type == NSVG_PAINT_RADIAL_GRADIENT && (from.fx != to.fx || from.fy != to.fy)) || memcmp(from.xform, to.xform, sizeof(from.xform)))
        return false;
    for (int index = 0; index < from.nstops; ++index) {
        if (from.stops[index].color != to.stops[index].color || from.stops[index].offset != to.stops[index].offset)
            return false;
    }
    return true;
}

static bool sameShape(const NSVGshape& first, const NSVGshape& second)
{
    if (first.opacity != second.opacity || first.strokeWidth != second.strokeWidth || first.strokeDashOffset != second.strokeDashOffset
        || first.strokeDashCount != second.strokeDashCount || first.strokeLineJoin != second.strokeLineJoin
        || first.strokeLineCap != second.strokeLineCap || first.miterLimit != second.miterLimit || first.fillRule != second.fillRule
        || first.paintOrder != second.paintOrder || first.flags != second.flags
        || memcmp(first.bounds, second.bounds, sizeof(first.bounds)) || memcmp(first.xform, second.xform, sizeof(first.xform))
        || !samePaint(first.fill, second.fill) || !samePaint(first.stroke, second.stroke))
        return false;
    if ((first.flags & NSVG_FLAGS_CLIPPED) && memcmp(first.clip, second.clip, sizeof(first.clip)))
        return false;
    for (int index = 0; index < first.strokeDashCount; ++index) {
        if (first.strokeDashArray[index] != second.strokeDashArray[index])
            return false;
    }
    const auto* from = first.paths;
    const auto* to = second.paths;
    for (; from && to; from = from->next, to = to->next) {
        if (from->npts != to->npts || from->closed != to->closed
            || memcmp(from->pts, to->pts, static_cast<usize>(from->npts) * 2 * sizeof(float)))
            return false;
    }
    return !from && !to;
}

static float strokeReach(const NSVGshape& shape)
{
    return shape.stroke.type == NSVG_PAINT_NONE ? 0 : shape.strokeWidth * fmaxf(1.5f, shape.miterLimit) / 2;
}

SvgCache::~SvgCache()
{
    clear();
}

text::GlyphCache& SvgCache::glyphs()
{
    if (!m_glyphs)
        m_glyphs = constructAt<text::GlyphCache>(memory::allocate(Pool::Font, sizeof(text::GlyphCache)));
    return *m_glyphs;
}

void SvgCache::clear()
{
    for (auto* entry : m_entries)
        Entry::destroy(entry);
    m_entries.clear();
    m_bytes = 0;
    if (m_glyphs) {
        destroyAt(m_glyphs);
        memory::deallocate(Pool::Font, m_glyphs, sizeof(text::GlyphCache));
        m_glyphs = nullptr;
    }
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
        if (!m_entry)
            return;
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
                m_drawing = entry->drawing;
                return m_drawing->image;
            }
            ++m_cache->m_parsed;
        }
        Vector<char> source;
        if (m_cache)
            source.append(markup.data(), markup.size());
        NSVGimage* scene = nsvgParse(markup.data(), "px", 96);
        if (!scene)
            return nullptr;
        m_drawing = SvgDrawing::create(scene);
        if (!m_cache)
            return scene;
        usize bytes = sizeof(Entry) + source.capacity() + sizeof(NSVGimage);
        for (const auto* shape = scene->shapes; shape; shape = shape->next) {
            bytes += sizeof(NSVGshape);
            for (const auto* path = shape->paths; path; path = path->next)
                bytes += sizeof(NSVGpath) + static_cast<usize>(path->npts) * 2 * sizeof(float);
            const NSVGpaint* paints[] { &shape->fill, &shape->stroke };
            for (const NSVGpaint* paint : paints) {
                if (paint->type == NSVG_PAINT_LINEAR_GRADIENT || paint->type == NSVG_PAINT_RADIAL_GRADIENT)
                    bytes += sizeof(NSVGgradient) + paint->gradient->nstops * sizeof(NSVGgradientStop);
            }
            if (bytes > kBudget)
                return scene;
        }
        if (bytes > kBudget)
            return scene;
        m_entry = constructAt<Entry>(memory::allocate(Pool::Image, sizeof(Entry)));
        m_entry->hash = hash;
        m_entry->markup = move(source);
        m_entry->bytes = bytes;
        m_entry->drawing = m_drawing;
        m_entry->validBounds = hasSvgRasterBounds(*scene);
        return scene;
    }

    bool validBounds() const
    {
        return m_entry ? m_entry->validBounds : m_drawing && hasSvgRasterBounds(*m_drawing->image);
    }

    Ref<image::Image> raster(const NSVGshape* first, const NSVGshape* last, float left, float top,
        float scale, u32 width, u32 height, Vector<SvgMaskLayer, Pool::Image>* masks = nullptr)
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
        if (m_cache)
            ++m_cache->m_rasterized;
        const usize size = static_cast<usize>(width) * height * 4;
        if (masks) {
            auto* masked = constructAt<SvgMaskedJob>(memory::allocate(Pool::Image, sizeof(SvgMaskedJob)));
            masked->drawing = m_drawing;
            masked->masks = move(*masks);
            masked->left = left;
            masked->top = top;
            masked->scale = scale;
            for (const auto* shape = first;; shape = shape->next) {
                masked->shapes.push(*shape);
                if (shape == last)
                    break;
            }
            return keep(image::Image::createFromRecipe(width, height, { &SvgMaskedJob::paint, &SvgMaskedJob::release, masked }), size,
                { first, last, left, top, scale, width, height, {} });
        }
        Vector<NSVGshape, Pool::Image> shapes;
        for (const auto* shape = first;; shape = shape->next) {
            shapes.push(*shape);
            if (shape == last)
                break;
        }
        return keep(record(move(shapes), left, top, scale, 0, 0, width, height), size,
            { first, last, left, top, scale, width, height, {} });
    }

    void gatherPieces(SvgPieces& pieces) { m_retired = move(pieces); }

    template<typename Draw>
    void rasterPieces(SvgPieces& pieces, const NSVGshape* first, const NSVGshape* last, float left, float top, float scale,
        const PixelRect& region, const Draw& draw)
    {
        m_verdicts.clear();
        for (i32 y = region.y0; y < region.y1; y = (y / kPieceExtent + 1) * kPieceExtent) {
            for (i32 x = region.x0; x < region.x1; x = (x / kPieceExtent + 1) * kPieceExtent) {
                const PixelRect inner { x, y, min((x / kPieceExtent + 1) * kPieceExtent, region.x1), min((y / kPieceExtent + 1) * kPieceExtent, region.y1) };
                const PixelRect area { max(inner.x0 - kPieceMargin, region.x0), max(inner.y0 - kPieceMargin, region.y0),
                    min(inner.x1 + kPieceMargin, region.x1), min(inner.y1 + kPieceMargin, region.y1) };
                auto* piece = constructAt<SvgPieces::Piece>(memory::allocate(Pool::Image, sizeof(SvgPieces::Piece)));
                piece->drawing = m_drawing;
                piece->area = area;
                piece->left = left;
                piece->top = top;
                piece->scale = scale;
                m_order.clear();
                u32 order = 0;
                for (const auto* shape = first;; shape = shape->next, ++order) {
                    const float reach = strokeReach(*shape);
                    if ((shape->bounds[0] - reach - left) * scale - 1 < area.x1 && (shape->bounds[2] + reach - left) * scale + 2 > area.x0
                        && (shape->bounds[1] - reach - top) * scale - 1 < area.y1 && (shape->bounds[3] + reach - top) * scale + 2 > area.y0) {
                        piece->shapes.push(shape);
                        m_order.push(order);
                    }
                    if (shape == last)
                        break;
                }
                if (piece->shapes.isEmpty()) {
                    SvgPieces::Piece::destroy(piece);
                    continue;
                }
                pieces.m_pieces.push(piece);
                reuse(*piece);
                if (!piece->image) {
                    ++m_cache->m_rasterized;
                    Vector<NSVGshape, Pool::Image> shapes;
                    for (const auto* shape : piece->shapes)
                        shapes.push(*shape);
                    piece->image = record(move(shapes), left, top, scale, area.x0, area.y0,
                        static_cast<u32>(area.x1 - area.x0), static_cast<u32>(area.y1 - area.y0));
                }
                draw(*piece->image, area, inner);
            }
        }
    }

private:
    Ref<image::Image> keep(Ref<image::Image>&& bitmap, usize size, Entry::Raster&& raster)
    {
        const usize cost = size + sizeof(image::Image) + 2 * sizeof(Entry::Raster);
        if (bitmap && m_entry && m_entry->bytes + cost <= kBudget) {
            raster.image = bitmap;
            m_entry->rasters.push(move(raster));
            m_entry->bytes += cost;
        }
        return move(bitmap);
    }

    static constexpr i32 kPieceExtent = 128;
    static constexpr i32 kPieceMargin = 4;

    Ref<image::Image> record(Vector<NSVGshape, Pool::Image>&& shapes, float left, float top, float scale, i32 column, i32 row, u32 width, u32 height)
    {
        auto* job = constructAt<SvgRasterJob>(memory::allocate(Pool::Image, sizeof(SvgRasterJob)));
        job->drawing = m_drawing;
        job->shapes = move(shapes);
        job->left = left;
        job->top = top;
        job->scale = scale;
        job->column = column;
        job->row = row;
        return image::Image::createFromRecipe(width, height, { &SvgRasterJob::paint, &SvgRasterJob::release, job });
    }

    bool unchanged(u32 order, const NSVGshape& known, const NSVGshape& shape)
    {
        while (m_verdicts.size() <= order)
            m_verdicts.push({ nullptr, false });
        auto& verdict = m_verdicts[order];
        if (verdict.known != &known)
            verdict = { &known, sameShape(known, shape) };
        return verdict.same;
    }

    void reuse(SvgPieces::Piece& piece)
    {
        auto& retired = m_retired.m_pieces;
        for (usize index = 0; index < retired.size(); ++index) {
            auto& known = *retired[index];
            if (known.area.x0 != piece.area.x0 || known.area.y0 != piece.area.y0 || known.area.x1 != piece.area.x1 || known.area.y1 != piece.area.y1
                || known.left != piece.left || known.top != piece.top || known.scale != piece.scale || known.shapes.size() != piece.shapes.size())
                continue;
            bool same = true;
            for (usize shape = 0; same && shape < known.shapes.size(); ++shape)
                same = unchanged(m_order[shape], *known.shapes[shape], *piece.shapes[shape]);
            if (!same)
                continue;
            piece.image = move(known.image);
            SvgPieces::Piece::destroy(&known);
            retired.remove(index);
            return;
        }
    }

    struct Verdict {
        const NSVGshape* known;
        bool same;
    };

    SvgPieces m_retired;
    Vector<Verdict, Pool::Image> m_verdicts;
    Vector<u32, Pool::Image> m_order;
    SvgCache* m_cache;
    Entry* m_entry { nullptr };
    Ref<SvgDrawing> m_drawing;
};

static bool isPreferredLanguage(StringView tag)
{
    const StringView preferred("en");
    return tag.substring(0, preferred.length()).equalsIgnoringAsciiCase(preferred) && (tag.length() == preferred.length() || tag[preferred.length()] == '-');
}

static bool meetsSvgConditions(dom::Element* element)
{
    if (dom::attributeNamed(element, "requiredExtensions"))
        return false;
    if (!dom::attributeNamed(element, "systemLanguage"))
        return true;
    StringView languages = dom::attribute(element, "systemLanguage");
    while (true) {
        const usize comma = languages.find(',');
        if (isPreferredLanguage(languages.substring(0, comma).trimmedAsciiWhitespace()))
            return true;
        if (comma == StringView::kNotFound)
            return false;
        languages = languages.substring(comma + 1);
    }
}

bool isSvgElementSelected(dom::Element* element)
{
    if (!meetsSvgConditions(element))
        return false;
    dom::Element* parent = dom::parentElement(element);
    if (!parent || parent->node.ns != LXB_NS_SVG || dom::localName(parent) != "switch")
        return true;
    for (auto* sibling = dom::previousElementSibling(element); sibling; sibling = dom::previousElementSibling(sibling)) {
        if (sibling->node.ns == LXB_NS_SVG && meetsSvgConditions(sibling))
            return false;
    }
    return true;
}

namespace {

constexpr usize kMaximumMarkup = 1u << 20;
constexpr i32 kMinimumDividedPixels = 2 * 128 * 128;
constexpr u32 kMaximumDepth = 24;
constexpr u32 kMaximumElements = 16u << 10;
constexpr float kMaximumCoordinate = 32768;

void append(Vector<char>& output, StringView value)
{
    output.append(value.data(), value.length());
}

void unsignedNumber(Vector<char>& output, u32 value)
{
    char digits[10];
    usize start = sizeof(digits);
    do {
        digits[--start] = static_cast<char>('0' + value % 10);
        value /= 10;
    } while (value);
    output.append(digits + start, sizeof(digits) - start);
}

void number(Vector<char>& output, float value)
{
    constexpr u32 significantDigits = 8;
    constexpr double leastNumber = 1e-3, wholeLimit = 1e8;
    const double magnitude = fabs(static_cast<double>(value));
    if (magnitude == 0) {
        output.push('0');
        return;
    }
    if (magnitude >= leastNumber && magnitude < wholeLimit - 1) {
        static constexpr double powers[] = { 1, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10 };
        u32 decimals = significantDigits + 2;
        while (decimals && magnitude * powers[decimals] >= wholeLimit - 0.5)
            --decimals;
        u32 scaled = static_cast<u32>(magnitude * powers[decimals] + 0.5);
        for (; decimals && scaled % 10 == 0; --decimals)
            scaled /= 10;
        if (value < 0)
            output.push('-');
        const u32 unit = static_cast<u32>(powers[decimals < 9 ? decimals : 9]);
        const u32 whole = decimals < 10 ? scaled / unit : 0;
        unsignedNumber(output, whole);
        if (!decimals)
            return;
        output.push('.');
        char fraction[10];
        u32 rest = decimals < 10 ? scaled % unit : scaled;
        for (u32 index = decimals; index; --index, rest /= 10)
            fraction[index - 1] = static_cast<char>('0' + rest % 10);
        output.append(fraction, decimals);
        return;
    }
    char buffer[32];
    int length = snprintf(buffer, sizeof(buffer), "%.8g", static_cast<double>(value));
    if (length > 0 && static_cast<usize>(length) < sizeof(buffer))
        output.append(buffer, static_cast<usize>(length));
}

void attribute(Vector<char>& output, StringView name, StringView value)
{
    if (value.isEmpty() || output.size() + value.length() + name.length() + 4 > kMaximumMarkup)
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

dom::Element* localReference(dom::Element* scope, StringView href, SvgCache* cache)
{
    href = href.trimmedAsciiWhitespace();
    if (href.length() < 2 || href[0] != '#')
        return nullptr;
    dom::IdentifiedElements uncached;
    auto* target = (cache ? cache->identified() : uncached).find(dom::treeRoot(dom::asNode(scope)), href.substring(1));
    return target && target->node.ns == LXB_NS_SVG ? target : nullptr;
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
    u32 text { 0 };
    u32 mask { 0 };
    u32 maskOwner { 0 };
    SvgMaskKind maskKind { SvgMaskKind::None };
};

struct SvgGeometryAncestor {
    const SvgGeometryAncestor* parent;
    const dom::Element* element;
};

struct SvgGradient {
    dom::Element* element;
    style::StyleResolver* resolver;
    float width;
    float height;
    float opacity;
};

struct SvgViewport {
    float width;
    float height;
    u32 currentColor;
    style::StyleResolver* resolver;
    layout::LayoutContext& context;
    Vector<SvgShape>* shapes { nullptr };
    dom::Element* instanceOwner { nullptr };
    const dom::Element* instanceRoot { nullptr };
    bool includeInvisible { false };
    u32 clip { 0 };
    u32 mask { 0 };
    bool insideMask { false };
    const SvgGeometryAncestor* geometryAncestors { nullptr };
    const style::ComputedStyle* instanceParent { nullptr };
    dom::Element* untransformed { nullptr };
    SvgCache* cache { nullptr };
    SvgDependencies* dependencies { nullptr };
    Vector<SvgGradient>* gradients { nullptr };
    const layout::ReplacedContent* content { nullptr };
    SvgTextLayout* texts { nullptr };
    const dom::Element* textScope { nullptr };
    dom::Element* onlyShapesOf { nullptr };
    bool external { false };
};

bool isAncestorElement(dom::Element* ancestor, dom::Element* element)
{
    auto* node = dom::asNode(element)->parent;
    while (node && node != dom::asNode(ancestor))
        node = node->parent;
    return node;
}

dom::Element* gradientReference(dom::Element* scope, StringView href, SvgCache* cache)
{
    auto* target = localReference(scope, href, cache);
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
    gradients.push({ element, viewport.resolver, viewport.width, viewport.height, opacity });
    return gradients.size() - 1;
}

struct HexColor {
    char text[7];

    explicit HexColor(u32 rgba)
    {
        static constexpr char digits[] = "0123456789abcdef";
        text[0] = '#';
        for (u32 index = 1, shift = 28; index < sizeof(text); ++index, shift -= 4)
            text[index] = digits[(rgba >> shift) & 15];
    }

    StringView view() const { return StringView(text, sizeof(text)); }
};

void numberAttribute(Vector<char>& output, StringView name, float value)
{
    output.push(' ');
    append(output, name);
    append(output, "=\"");
    number(output, value);
    output.push('"');
}

void colorAttribute(Vector<char>& output, StringView name, StringView opacityName, u32 rgba, float opacity)
{
    attribute(output, name, HexColor(rgba).view());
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
            if (viewport.dependencies)
                viewport.dependencies->selfContained = false;
            if (auto* gradient = gradientReference(element, server->text(), viewport.cache)) {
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

float outlineLength(dom::Element* element, const style::ComputedStyle& style, const SvgViewport& viewport);

void strokeDashes(Vector<char>& output, dom::Element* element, const style::ComputedStyle& style, const SvgViewport& viewport)
{
    const auto& inherited = style.svgInherited();
    const auto* dashes = inherited.strokeDasharray.get();
    if (!dashes || dashes->isKeyword())
        return;
    const float declared = svgLength(element, "pathLength", 0, -1);
    if (declared == 0)
        return;
    const float length = declared > 0 ? outlineLength(element, style, viewport) : 0;
    const float unit = length > 0 ? length / declared : 1;
    const float basis = hypotf(viewport.width, viewport.height) * 0.70710678118f;
    const bool list = dashes->kind == css::ValueKind::List;
    Vector<char> value;
    for (u32 index = 0; index < (list ? dashes->count : 1); ++index) {
        const auto& dash = list ? dashes->items()[index] : *dashes;
        number(value, lengthOf(dash, basis) * unit);
        value.push(' ');
    }
    attribute(output, "stroke-dasharray", StringView(value.data(), value.size()));
    numberAttribute(output, "stroke-dashoffset", inherited.strokeDashoffset.resolve(basis) * unit);
}

void appearance(Vector<char>& output, dom::Element* element, const style::ComputedStyle& style, bool root, u32 currentColor,
    const SvgViewport& viewport)
{
    using css::PropertyId;
    const auto& inherited = style.svgInherited();
    numberAttribute(output, "fill-opacity", inherited.fillOpacity);
    numberAttribute(output, "stroke-opacity", inherited.strokeOpacity);
    paintProperty(output, element, style, PropertyId::Fill, "fill", currentColor, viewport);
    paintProperty(output, element, style, PropertyId::Stroke, "stroke", currentColor, viewport);
    attribute(output, "fill-rule", css::keywordName(inherited.fillRule));
    if (inherited.strokeWidth.isFixed())
        numberAttribute(output, "stroke-width", inherited.strokeWidth.resolve(0));
    else
        paintProperty(output, element, style, PropertyId::StrokeWidth, "stroke-width", currentColor, viewport);
    attribute(output, "stroke-linecap", css::keywordName(inherited.strokeLinecap));
    attribute(output, "stroke-linejoin", css::keywordName(inherited.strokeLinejoin));
    numberAttribute(output, "stroke-miterlimit", inherited.strokeMiterlimit);
    strokeDashes(output, element, style, viewport);
    if (!root && style.visual().opacity < 1)
        numberAttribute(output, "opacity", style.visual().opacity);
}

void writeGradientStops(Vector<char>& output, const Vector<dom::Element*>& templates, style::StyleResolver& resolver, float opacity, const SvgViewport& viewport)
{
    for (auto* source : templates) {
        float previous = 0;
        bool found = false;
        for (auto* stop = dom::firstElementChild(dom::asNode(source)); stop; stop = dom::nextElementSibling(stop)) {
            if (stop->node.ns != LXB_NS_SVG || dom::localName(stop) != "stop")
                continue;
            found = true;
            const auto style = resolvedStyle(stop, resolver);
            if (viewport.dependencies) {
                for (auto* scope = stop; scope; scope = computed(scope) ? nullptr : dom::parentElement(scope)) {
                    if (const auto* owner = dom::data(scope))
                        viewport.dependencies->styles.push(owner);
                }
            }
            const u32 rgba = style->svg().stopColor.resolve(style->color());
            previous = fminf(1, fmaxf(previous, svgLength(stop, "offset", 1, 0)));
            append(output, "<stop offset=\"");
            number(output, previous);
            append(output, "\" stop-color=\"");
            append(output, HexColor(rgba).view());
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
        for (auto* source = gradient.element; source && templates.size() < kMaximumDepth; source = gradientReference(source, hyperlink(source), viewport.cache)) {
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
        writeGradientStops(output, templates, *gradient.resolver, gradient.opacity, viewport);
        append(output, "</");
        append(output, tag);
        output.push('>');
    }
}

void serializeShape(dom::Element* element, Vector<char>& output, SvgViewport viewport, u32 depth, u32& remaining);

bool isSvgGroup(StringView tag)
{
    return tag == "g" || tag == "a" || tag == "switch";
}

void geometryAttributes(Vector<char>& output, dom::Element* element, const style::ComputedStyle* style, const SvgViewport& viewport)
{
    const auto tag = dom::localName(element);
    const auto raw = [&](StringView name) {
        attribute(output, name, dom::attribute(element, name));
    };
    const auto metric = [&](StringView name, const style::Length& length, float basis) {
        if (length.isKeyword())
            return;
        numberAttribute(output, name, length.resolve(basis));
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
            const auto& horizontal = style->svg().rx;
            const auto& vertical = style->svg().ry;
            metric("rx", horizontal.isKeyword() ? vertical : horizontal, horizontal.isKeyword() ? viewport.height : viewport.width);
            metric("ry", vertical.isKeyword() ? horizontal : vertical, vertical.isKeyword() ? viewport.width : viewport.height);
        }
    } else {
        const StringView names[] { "d", "points", "x1", "x2", "y1", "y2" };
        for (auto name : names)
            raw(name);
    }
}

float outlineLength(dom::Element* element, const style::ComputedStyle& style, const SvgViewport& viewport)
{
    Vector<char> markup;
    append(markup, "<svg width=\"");
    number(markup, viewport.width);
    append(markup, "\" height=\"");
    number(markup, viewport.height);
    append(markup, "\"><");
    append(markup, dom::localName(element));
    geometryAttributes(markup, element, &style, viewport);
    append(markup, "/></svg>");
    markup.push(0);
    SvgScene geometry(viewport.cache);
    const auto* image = geometry.parse(markup);
    float length = 0;
    for (const auto* shape = image ? image->shapes : nullptr; shape; shape = shape->next) {
        for (const auto* path = shape->paths; path; path = path->next) {
            for (int point = 0; point + 3 < path->npts; point += 3) {
                const float* curve = path->pts + point * 2;
                constexpr u32 kSteps = 16;
                float x = curve[0], y = curve[1];
                for (u32 step = 1; step <= kSteps; ++step) {
                    const float t = static_cast<float>(step) / kSteps, rest = 1 - t;
                    const float first = rest * rest * rest, second = 3 * rest * rest * t, third = 3 * rest * t * t, last = t * t * t;
                    const float nextX = first * curve[0] + second * curve[2] + third * curve[4] + last * curve[6];
                    const float nextY = first * curve[1] + second * curve[3] + third * curve[5] + last * curve[7];
                    length += hypotf(nextX - x, nextY - y);
                    x = nextX;
                    y = nextY;
                }
            }
        }
    }
    return length;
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
    if (const auto tag = dom::localName(element); tag == "use" || tag == "image" || tag == "text") {
        auto inner = shapeViewport;
        inner.texts = nullptr;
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
            childrenViewport.texts = nullptr;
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
    const bool group = isSvgGroup(tag) || tag == "symbol";
    if ((shape || group || tag == "use" || tag == "text") &&
        (type == css::Keyword::FillBox || type == css::Keyword::ContentBox || type == css::Keyword::StrokeBox || type == css::Keyword::BorderBox))
        return shapeReference(element, viewport, &style, type == css::Keyword::StrokeBox || type == css::Keyword::BorderBox, group);
    return { 0, 0, viewport.width, viewport.height };
}

PlaneTransform svgLocalTransform(dom::Element* element, const style::ComputedStyle& style, const SvgViewport& viewport, bool shape)
{
    const auto& visual = style.visual();
    const auto active = [](const style::Value* value) { return value && !value->isKeyword(css::Keyword::None); };
    if (!active(visual.transform.get()) && !active(visual.translate.get()) && !active(visual.rotate.get()) && !active(visual.scale.get()))
        return {};
    return layout::styleSpatialTransform(visual, svgTransformReference(element, style, viewport, shape)).project();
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
    const auto matrix = svgLocalTransform(element, *style, viewport, shape);
    if (!matrix.isIdentity())
        writeSvgMatrix(output, matrix);
}

bool isSvgBasicShape(StringView tag)
{
    return tag == "path" || tag == "rect" || tag == "circle" || tag == "ellipse" ||
        tag == "line" || tag == "polygon" || tag == "polyline";
}

float svgMetric(const style::Length* length, float basis, float fallback)
{
    return length && !length->isKeyword() ? length->resolve(basis) : fallback;
}

PlanePoint svgPosition(dom::Element* element, const style::ComputedStyle* style, const SvgViewport& viewport)
{
    return { svgMetric(style ? &style->svg().x : nullptr, viewport.width, svgLength(element, "x", viewport.width, 0)),
        svgMetric(style ? &style->svg().y : nullptr, viewport.height, svgLength(element, "y", viewport.height, 0)) };
}

struct SvgNestedViewport {
    float width;
    float height;
    float box[4];
};

bool resolveNestedViewport(dom::Element* element, const style::ComputedStyle* style, const SvgViewport& viewport, SvgNestedViewport& result)
{
    result.width = svgMetric(style ? &style->box().width : nullptr, viewport.width, svgLength(element, "width", viewport.width, viewport.width));
    result.height = svgMetric(style ? &style->box().height : nullptr, viewport.height, svgLength(element, "height", viewport.height, viewport.height));
    if (!(result.width > 0 && result.height > 0))
        return false;
    if (!viewBox(element, result.box)) {
        result.box[0] = result.box[1] = 0;
        result.box[2] = result.width;
        result.box[3] = result.height;
    }
    return result.box[2] > 0 && result.box[3] > 0;
}

dom::Element* enclosingSvgText(dom::Element* element)
{
    for (; element && element->node.ns == LXB_NS_SVG; element = dom::parentElement(element)) {
        const auto tag = dom::localName(element);
        if (tag == "text")
            return element;
        if (tag != "tspan" && tag != "a")
            return nullptr;
    }
    return nullptr;
}

bool isSvgPaintActive(const style::Value* paint)
{
    return paint && !paint->isKeyword(css::Keyword::None);
}

bool usesSvgPaintServer(const style::Value* paint)
{
    const auto* server = paint && paint->kind == css::ValueKind::List && paint->count ? &paint->items()[0] : paint;
    return server && server->kind == css::ValueKind::Url;
}

void serializeTextRun(const SvgTextRun& run, u32 index, const SvgTextLayout& layout, Vector<char>& output, const SvgViewport& viewport)
{
    const auto& style = *run.style;
    const auto& inherited = style.svgInherited();
    const bool stroked = isSvgPaintActive(inherited.stroke.get()) && svgMetric(&inherited.strokeWidth, viewport.width, 1) > 0;
    const bool painting = viewport.shapes && !viewport.includeInvisible;
    const bool outlined = painting && (stroked || viewport.insideMask || usesSvgPaintServer(inherited.fill.get()));
    if (outlined) {
        append(output, "<path d=\"");
        if (viewport.cache) {
            appendSvgTextOutline(output, viewport.cache->glyphs(), layout, run);
        } else {
            text::GlyphCache glyphs;
            appendSvgTextOutline(output, glyphs, layout, run);
        }
        output.push('"');
        appearance(output, run.element, style, true, style.color(), viewport);
    } else {
        const auto& metrics = run.font->metrics();
        append(output, "<rect stroke=\"none\" fill=\"");
        append(output, stroked || isSvgPaintActive(inherited.fill.get()) ? StringView("#000000") : StringView("none"));
        append(output, "\" y=\"");
        number(output, -metrics.ascent);
        append(output, "\" width=\"");
        number(output, run.width);
        append(output, "\" height=\"");
        number(output, metrics.ascent + metrics.descent);
        output.push('"');
    }
    writeSvgMatrix(output, run.transform);
    if (viewport.shapes) {
        SvgShape shape { viewport.instanceOwner ? viewport.instanceOwner : run.element, viewport.clip, {}, {},
            style.text().pointerEvents, style.text().visibility == css::Keyword::Visible, !outlined };
        if (!outlined)
            shape.text = index + 1;
        viewport.shapes->push(shape);
        append(output, " id=\"");
        number(output, viewport.shapes->size());
        output.push('"');
    }
    append(output, "/>");
}

void serializeText(dom::Element* element, const style::ComputedStyle& style, Vector<char>& output, const SvgViewport& viewport)
{
    SvgTextLayout measured;
    auto& layout = viewport.texts ? *viewport.texts : measured;
    const usize first = layout.runs.size();
    layoutSvgText(element, style, { viewport.width, viewport.height, *viewport.resolver, viewport.context, viewport.instanceParent != nullptr,
        viewport.dependencies ? &viewport.dependencies->styles : nullptr }, layout);
    append(output, "<g");
    if (style.visual().opacity < 1) {
        append(output, " opacity=\"");
        number(output, style.visual().opacity);
        output.push('"');
    }
    svgTransform(output, element, &style, viewport, false);
    output.push('>');
    for (usize index = first; index < layout.runs.size() && output.size() < kMaximumMarkup; ++index) {
        const auto& run = layout.runs[index];
        if (!run.font || (!viewport.includeInvisible && run.style->text().visibility != css::Keyword::Visible))
            continue;
        if (viewport.textScope) {
            auto* ancestor = run.element;
            while (ancestor != viewport.textScope && ancestor != element)
                ancestor = dom::parentElement(ancestor);
            if (ancestor != viewport.textScope)
                continue;
        }
        serializeTextRun(run, static_cast<u32>(index), layout, output, viewport);
    }
    append(output, "</g>");
}

void serializeShape(dom::Element* element, Vector<char>& output, SvgViewport viewport, u32 depth, u32& remaining);

dom::Element* svgMaskReference(dom::Element* element, const css::Value* value, StringView tag, SvgCache* cache)
{
    while (value && value->kind == css::ValueKind::List && value->count)
        value = &value->items()[0];
    if (!value || value->kind != css::ValueKind::Url)
        return nullptr;
    auto* target = localReference(element, value->text(), cache);
    return target && dom::localName(target).equalsIgnoringAsciiCase(tag) ? target : nullptr;
}

bool clipToSvgRect(dom::Element* element, const style::ComputedStyle& style, dom::Element* source, const style::ComputedStyle& sourceStyle,
    Vector<char>& output, SvgViewport& viewport)
{
    auto* shape = dom::firstElementChild(dom::asNode(source));
    if (viewport.insideMask || !shape || dom::nextElementSibling(shape) || dom::localName(shape) != "rect"
        || !svgLocalTransform(source, sourceStyle, viewport, false).isIdentity())
        return false;
    const auto shapeStyle = viewport.resolver->resolveElement(shape, &sourceStyle, false);
    const auto& corners = shapeStyle->svg();
    const auto plain = [&](const css::Value* value) { return !value || value->isKeyword(css::Keyword::None); };
    if (shapeStyle->display() == css::Keyword::None || shapeStyle->text().visibility != css::Keyword::Visible
        || !plain(shapeStyle->visual().clipPath.get())
        || svgMetric(&corners.rx, viewport.width, 0) > 0 || svgMetric(&corners.ry, viewport.height, 0) > 0
        || !svgLocalTransform(shape, *shapeStyle, viewport, true).isIdentity())
        return false;
    const float width = svgMetric(&shapeStyle->box().width, viewport.width, 0), height = svgMetric(&shapeStyle->box().height, viewport.height, 0);
    if (!(width > 0 && height > 0))
        return false;
    const auto position = svgPosition(shape, shapeStyle.get(), viewport);
    viewport.shapes->push({ nullptr, viewport.clip, { 0, 0, width, height }, {} });
    viewport.clip = static_cast<u32>(viewport.shapes->size());
    append(output, "<g");
    svgTransform(output, element, &style, viewport, isSvgBasicShape(dom::localName(element)));
    append(output, "><g");
    writeSvgMatrix(output, PlaneTransform::translation(position.x, position.y));
    append(output, "><rect fill=\"#000000\" opacity=\"0\" id=\"");
    number(output, viewport.clip);
    append(output, "\" width=\"");
    number(output, width);
    append(output, "\" height=\"");
    number(output, height);
    append(output, "\"/></g></g>");
    return true;
}

void openSvgMask(dom::Element* element, const style::ComputedStyle& style, dom::Element* source, SvgMaskKind kind, Vector<char>& output,
    SvgViewport& viewport, u32 depth, u32& remaining)
{
    const auto units = dom::attribute(source, kind == SvgMaskKind::Clip ? StringView("clipPathUnits") : StringView("maskContentUnits")).trimmedAsciiWhitespace();
    if (units == "objectBoundingBox")
        return;
    if (viewport.dependencies) {
        viewport.dependencies->selfContained = false;
        viewport.dependencies->instances = true;
    }
    auto& shapes = *viewport.shapes;
    const auto sourceStyle = viewport.resolver->resolveElement(source, &style, false);
    if (kind == SvgMaskKind::Clip && clipToSvgRect(element, style, source, *sourceStyle, output, viewport))
        return;
    if (kind == SvgMaskKind::Luminance && sourceStyle->svg().maskType == css::Keyword::Alpha)
        kind = SvgMaskKind::Alpha;
    SvgShape entry { nullptr, 0, {}, {} };
    entry.mask = viewport.mask;
    entry.maskKind = kind;
    shapes.push(entry);
    const u32 index = static_cast<u32>(shapes.size());
    auto content = viewport;
    content.mask = 0;
    content.insideMask = true;
    content.clip = 0;
    content.instanceParent = sourceStyle.get();
    content.currentColor = sourceStyle->color();
    append(output, "<g data-mask=\"");
    number(output, index);
    output.push(' ');
    number(output, viewport.mask);
    output.push(' ');
    number(output, static_cast<float>(kind));
    output.push('"');
    svgTransform(output, element, &style, viewport, false);
    append(output, "><rect fill=\"#000000\" width=\"1\" height=\"1\" id=\"");
    number(output, index);
    append(output, "\"/><g");
    if (kind != SvgMaskKind::Clip)
        appearance(output, source, *sourceStyle, false, content.currentColor, content);
    svgTransform(output, source, sourceStyle.get(), content, false);
    output.push('>');
    for (auto* child = dom::firstElementChild(dom::asNode(source)); child && remaining; child = dom::nextElementSibling(child))
        serializeShape(child, output, content, depth + 1, remaining);
    append(output, "</g></g>");
    for (usize position = index; position < shapes.size(); ++position) {
        if (shapes[position].owner)
            shapes[position].maskOwner = index;
        shapes[position].owner = nullptr;
    }
    viewport.mask = index;
}

void openSvgMasks(dom::Element* element, const style::ComputedStyle& style, Vector<char>& output, SvgViewport& viewport, u32 depth, u32& remaining)
{
    if (!viewport.shapes || viewport.includeInvisible || viewport.onlyShapesOf || depth + 2 >= kMaximumDepth)
        return;
    constexpr u32 kMaximumClips = 4;
    auto* source = svgMaskReference(element, style.visual().clipPath.get(), "clipPath", viewport.cache);
    for (u32 count = 0; source && count < kMaximumClips; ++count) {
        openSvgMask(element, style, source, SvgMaskKind::Clip, output, viewport, depth, remaining);
        const auto sourceStyle = viewport.resolver->resolveElement(source, &style, false);
        source = svgMaskReference(source, sourceStyle->visual().clipPath.get(), "clipPath", viewport.cache);
    }
    if (auto* mask = svgMaskReference(element, style.visual().maskImage.get(), "mask", viewport.cache))
        openSvgMask(element, style, mask, SvgMaskKind::Luminance, output, viewport, depth, remaining);
}

void serializeShape(dom::Element* element, Vector<char>& output, SvgViewport viewport, u32 depth, u32& remaining)
{
    if (element->node.ns != LXB_NS_SVG || depth >= kMaximumDepth || !remaining || output.size() >= kMaximumMarkup)
        return;
    if (!(element == viewport.instanceRoot ? meetsSvgConditions(element) : isSvgElementSelected(element)))
        return;
    if (element == viewport.onlyShapesOf)
        viewport.onlyShapesOf = nullptr;
    else if (viewport.onlyShapesOf && !viewport.instanceOwner && !isAncestorElement(element, viewport.onlyShapesOf))
        return;
    --remaining;
    if (viewport.dependencies) {
        if (const auto* owner = dom::data(element))
            viewport.dependencies->styles.push(owner);
    }
    auto tag = dom::localName(element);
    style::StyleRef instanceStyle;
    if (viewport.instanceParent)
        instanceStyle = viewport.resolver->resolveElement(element, viewport.instanceParent, false);
    const auto* style = instanceStyle ? instanceStyle.get() : computed(element);
    if (style && style->display() == css::Keyword::None)
        return;
    const u32 currentColor = style ? style->color() : viewport.currentColor;
    if (style)
        openSvgMasks(element, *style, output, viewport, depth, remaining);
    if (viewport.instanceParent)
        viewport.instanceParent = style;
    if (tag == "svg") {
        SvgNestedViewport nested;
        if (!resolveNestedViewport(element, style, viewport, nested))
            return;
        const auto& [width, height, box] = nested;
        append(output, "<g");
        if (style)
            appearance(output, element, *style, false, currentColor, viewport);
        svgTransform(output, element, style, viewport, false);
        append(output, "><g");
        const auto position = svgPosition(element, style, viewport);
        writeSvgMatrix(output, PlaneTransform::translation(position.x, position.y));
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
        if (viewport.dependencies) {
            viewport.dependencies->instances = true;
            viewport.dependencies->selfContained = false;
        }
        const auto href = hyperlink(element);
        auto* target = localReference(element, href, viewport.cache);
        auto* resolver = viewport.resolver;
        const auto* files = viewport.context.replacedContent();
        const bool external = !target && !viewport.external && files && !href.trimmedAsciiWhitespace().startsWith("#");
        if (external) {
            const auto found = files->svgReference(href);
            if (viewport.dependencies)
                viewport.dependencies->awaitsFile |= found.pending;
            target = found.element;
            resolver = found.resolver;
        }
        if (!target || target == element || !style)
            return;
        const auto targetTag = dom::localName(target);
        const bool hasViewport = targetTag == "symbol" || targetTag == "svg";
        float box[4];
        const float width = svgMetric(&style->box().width, viewport.width, svgLength(element, "width", viewport.width, viewport.width));
        const float height = svgMetric(&style->box().height, viewport.height, svgLength(element, "height", viewport.height, viewport.height));
        const bool scaled = hasViewport && viewBox(target, box);
        if (hasViewport && (!(width > 0 && height > 0) || (scaled && !(box[2] > 0 && box[3] > 0))))
            return;
        append(output, "<g");
        appearance(output, element, *style, false, currentColor, viewport);
        svgTransform(output, element, style, viewport, false);
        const auto position = svgPosition(element, style, viewport);
        const auto offset = element == viewport.untransformed ? PlaneTransform {} : PlaneTransform::translation(position.x, position.y);
        append(output, "><g");
        writeSvgMatrix(output, offset);
        output.push('>');
        auto instance = viewport;
        instance.currentColor = currentColor;
        instance.instanceParent = style;
        instance.resolver = resolver;
        instance.external |= external;
        if (!instance.instanceOwner)
            instance.instanceOwner = element;
        if (hasViewport) {
            auto targetStyle = resolver->resolveElement(target, style, false);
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
            instance.instanceRoot = target;
            serializeShape(target, output, instance, depth + 1, remaining);
        }
        append(output, "</g></g>");
        return;
    }
    if (viewport.dependencies && (tag == "image" || tag == "text"))
        viewport.dependencies->selfContained = false;
    if (tag == "image") {
        if (!style || (!viewport.includeInvisible && style->text().visibility != css::Keyword::Visible))
            return;
        image::Image* picture = viewport.content ? viewport.content->imageFor(element) : nullptr;
        if (!viewport.includeInvisible && viewport.content && (!picture || !picture->isDecodable()))
            return;
        const float naturalWidth = picture ? static_cast<float>(picture->info().width) : 0;
        const float naturalHeight = picture ? static_cast<float>(picture->info().height) : 0;
        float width = svgMetric(&style->box().width, viewport.width, svgLength(element, "width", viewport.width, -1));
        float height = svgMetric(&style->box().height, viewport.height, svgLength(element, "height", viewport.height, -1));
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
        const auto position = svgPosition(element, style, viewport);
        const Rect bounds { position.x, position.y, width, height };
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
            shape.mask = viewport.mask;
            if (picture) {
                image::SvgSize size;
                const bool filling = picture->info().format == image::ImageFormat::Svg
                    && image::readSvgSize(picture->data(), picture->size(), size) && !size.proportional;
                const float box[4] { 0, 0, filling ? width : naturalWidth, filling ? height : naturalHeight };
                const auto fit = viewTransform(element, box, width, height);
                shape.pictureBounds = { bounds.x + fit.e, bounds.y + fit.f, box[2] * fit.a, box[3] * fit.d };
            }
            viewport.shapes->push(shape);
            append(output, " id=\"");
            number(output, viewport.shapes->size());
            output.push('"');
        }
        append(output, "/>");
        return;
    }
    if (tag == "text") {
        if (style)
            serializeText(element, *style, output, viewport);
        return;
    }
    const bool group = isSvgGroup(tag);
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
            viewport.shapes->last().mask = viewport.mask;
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

bool resolveSvgUserSpace(dom::Element* root, dom::Element* element, float width, float height, SvgViewport& viewport, PlaneTransform& transform)
{
    float values[4];
    if (!svgViewBox(root, width, height, values))
        return false;
    Vector<dom::Element*> path;
    auto* ancestor = element;
    for (; ancestor && ancestor != root; ancestor = dom::parentElement(ancestor))
        path.push(ancestor);
    if (!ancestor)
        return false;
    transform = viewTransform(root, values, width, height);
    viewport.width = values[2];
    viewport.height = values[3];
    for (usize index = path.size(); index; --index) {
        auto* current = path[index - 1];
        const auto* style = computed(current);
        if (!style || style->display() == css::Keyword::None || !isSvgElementSelected(current))
            return false;
        const auto tag = dom::localName(current);
        if (tag != "text" && enclosingSvgText(current))
            continue;
        transform = transform * svgLocalTransform(current, *style, viewport, isSvgBasicShape(tag));
        if (tag != "svg")
            continue;
        SvgNestedViewport nested;
        if (!resolveNestedViewport(current, style, viewport, nested))
            return false;
        const auto position = svgPosition(current, style, viewport);
        transform = transform * PlaneTransform::translation(position.x, position.y)
            * viewTransform(current, nested.box, nested.width, nested.height);
        viewport.width = nested.box[2];
        viewport.height = nested.box[3];
    }
    return true;
}

NSVGimage* buildSvg(dom::Element* element, float width, float height, const float (&values)[4], Vector<SvgShape>* shapes,
    style::StyleResolver& resolver, layout::LayoutContext& layoutContext, SvgScene& scene, SvgCache* cache, bool includeInvisible,
    SvgTextLayout* texts = nullptr, SvgDependencies* dependencies = nullptr, const layout::ReplacedContent* content = nullptr, dom::Element* onlyShapesOf = nullptr)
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
    SvgViewport context { values[2], values[3], currentColor, &resolver, layoutContext, shapes };
    context.includeInvisible = includeInvisible;
    context.cache = cache;
    context.dependencies = dependencies;
    context.gradients = &gradients;
    context.content = content;
    context.texts = texts;
    context.onlyShapesOf = onlyShapesOf == element ? nullptr : onlyShapesOf;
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

bool collectSvgMasks(const NSVGimage& image, const Vector<SvgShape>& shapes, u32 mask, Vector<SvgMaskLayer, Pool::Image>& layers)
{
    for (; mask; mask = shapes[mask - 1].mask) {
        SvgMaskLayer layer;
        layer.kind = shapes[mask - 1].maskKind;
        float inherited = 1;
        for (const auto* shape = image.shapes; shape; shape = shape->next) {
            const u32 index = svgShapeIndex(*shape, shapes);
            if (index == mask)
                inherited = shape->opacity;
            if (!index || shapes[index - 1].maskOwner != mask || shapes[index - 1].maskKind != SvgMaskKind::None || shapes[index - 1].replaced)
                continue;
            NSVGshape part = *shape;
            if (layer.kind == SvgMaskKind::Clip) {
                part.opacity = 1;
                part.fill.type = NSVG_PAINT_COLOR;
                part.fill.color = 0xffffffff;
                part.stroke.type = NSVG_PAINT_NONE;
            } else if (inherited > 0)
                part.opacity = fminf(1, part.opacity / inherited);
            layer.shapes.push(part);
        }
        layers.push(move(layer));
    }
    return !layers.isEmpty();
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

PixelRect svgRasterRegion(const NSVGshape* first, const NSVGshape* last, float left, float top, float scale, u32 width, u32 height)
{
    float x0 = INFINITY, y0 = INFINITY, x1 = -INFINITY, y1 = -INFINITY;
    for (const auto* shape = first;; shape = shape->next) {
        const float stroke = strokeReach(*shape);
        x0 = fminf(x0, shape->bounds[0] - stroke);
        y0 = fminf(y0, shape->bounds[1] - stroke);
        x1 = fmaxf(x1, shape->bounds[2] + stroke);
        y1 = fmaxf(y1, shape->bounds[3] + stroke);
        if (shape == last)
            break;
    }
    const auto pixel = [](float value, u32 limit) {
        return static_cast<i32>(fminf(fmaxf(value, 0), static_cast<float>(limit)));
    };
    return { pixel((x0 - left) * scale - 1, width), pixel((y0 - top) * scale - 1, height),
        pixel((x1 - left) * scale + 2, width), pixel((y1 - top) * scale + 2, height) };
}

void paintSvgText(DisplayList& list, const Vector<SvgShape>& shapes, const SvgShape& shape, const SvgTextLayout& layout, const Rect& viewport, float opacity)
{
    const auto& run = layout.runs[shape.text - 1];
    const auto& inherited = run.style->svgInherited();
    const auto* fill = inherited.fill.get();
    if (!isSvgPaintActive(fill))
        return;
    const u32 color = fill->kind == css::ValueKind::Color ? fill->rgba() : run.style->color();
    const u32 alpha = static_cast<u32>(lroundf((color & 255) * fminf(1, fmaxf(0, inherited.fillOpacity * opacity))));
    if (!alpha)
        return;
    list.pushClip(viewport);
    pushSvgClips(list, shapes, shape.clip);
    list.pushTransform(shape.clipTransform);
    drawSvgText(list, layout, run, (color & ~255u) | alpha);
    list.popTransform();
    for (u32 clip = shape.clip; clip; clip = shapes[clip - 1].clip)
        list.popClip();
    list.popClip();
}

void paintSvgPicture(DisplayList& list, const Vector<SvgShape>& shapes, const SvgShape& shape, const Rect& viewport, float opacity, float scale, SvgImages* images,
    image::Image* coverage, const Rect& covered)
{
    const Rect& bounds = shape.pictureBounds;
    const auto& transform = shape.clipTransform;
    Ref<image::Image> image = shape.picture->info().format == image::ImageFormat::Svg
        ? images->rasterize(*shape.picture, bounds.width, bounds.height, scale * sqrtf(fabsf(transform.a * transform.d - transform.b * transform.c)))
        : Ref<image::Image>::retain(shape.picture);
    if (!image || !(opacity > 0))
        return;
    list.pushClip(viewport);
    pushSvgClips(list, shapes, shape.clip);
    if (coverage || opacity < 1)
        list.beginLayer(coverage ? 1 : opacity);
    list.pushTransform(transform);
    list.drawImage(*image, bounds, shape.clipBounds);
    list.popTransform();
    if (coverage) {
        list.beginLayer(1, LayerBlend::DestinationIn);
        list.drawImage(*coverage, covered, covered);
        list.endLayer();
    }
    if (coverage || opacity < 1)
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

void paintInlineSvg(dom::Element* element, const Rect& viewport, DisplayList& list, float scale, style::StyleResolver& resolver, layout::LayoutContext& context,
    SvgCache* cache, SvgDependencies* dependencies, const layout::ReplacedContent* content, const SvgRasterLimits& limits)
{
    if (viewport.isEmpty())
        return;
    float values[4];
    if (!svgViewBox(element, viewport.width, viewport.height, values))
        return;
    const float density = fminf(fmaxf(1, scale), limits.extent / fmaxf(viewport.width, viewport.height));
    const float viewportWidth = fmaxf(1, ceilf(viewport.width * density));
    const float viewportHeight = fmaxf(1, ceilf(viewport.height * density));
    Vector<SvgShape> elements;
    SvgTextLayout texts;
    SvgScene scene(cache);
    NSVGimage* svg = buildSvg(element, viewportWidth, viewportHeight, values, &elements, resolver, context, scene, cache, false, &texts, dependencies, content);
    if (dependencies)
        scene.gatherPieces(dependencies->pieces);
    if (!svg)
        return;
    if (scene.validBounds()) {
        const auto* style = computed(element);
        const bool nested = dom::parentElement(element);
        const bool visibleX = nested && style && style->box().overflowX == css::Keyword::Visible;
        const bool visibleY = nested && style && style->box().overflowY == css::Keyword::Visible;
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
        const float rasterScale = fminf(1, fminf(limits.extent / fmaxf(imageWidth, imageHeight), sqrtf(limits.area / (imageWidth * imageHeight))));
        const u32 width = static_cast<u32>(fmaxf(1, floorf(imageWidth * rasterScale)));
        const u32 height = static_cast<u32>(fmaxf(1, floorf(imageHeight * rasterScale)));
        const Rect destination { viewport.x + left * viewport.width / viewportWidth,
            viewport.y + top * viewport.height / viewportHeight,
            width / rasterScale * viewport.width / viewportWidth, height / rasterScale * viewport.height / viewportHeight };
        resolveSvgClips(*svg, elements, PlaneTransform::translation(viewport.x, viewport.y)
            * viewTransform(element, values, viewport.width, viewport.height));
        const float unitX = destination.width / width, unitY = destination.height / height;
        const auto place = [&](const PixelRect& pixels) {
            const float x = destination.x + pixels.x0 * unitX, y = destination.y + pixels.y0 * unitY;
            return Rect { x, y, destination.x + pixels.x1 * unitX - x, destination.y + pixels.y1 * unitY - y };
        };
        const auto raster = [&](const NSVGshape* first, const NSVGshape* last, const PixelRect& region, Vector<SvgMaskLayer, Pool::Image>* masks) {
            return scene.raster(first, last, left + region.x0 / rasterScale, top + region.y0 / rasterScale, rasterScale,
                static_cast<u32>(region.x1 - region.x0), static_cast<u32>(region.y1 - region.y0), masks);
        };
        for (auto* first = svg->shapes; first;) {
            const u32 index = svgShapeIndex(*first, elements);
            if (!index || !elements[index - 1].owner) {
                first = first->next;
                continue;
            }
            if (elements[index - 1].replaced) {
                if (elements[index - 1].text)
                    paintSvgText(list, elements, elements[index - 1], texts, destination, first->opacity);
                else if (elements[index - 1].picture) {
                    Vector<SvgMaskLayer, Pool::Image> masks;
                    Ref<image::Image> coverage;
                    Rect covered {};
                    if (collectSvgMasks(*svg, elements, elements[index - 1].mask, masks)) {
                        const auto region = svgRasterRegion(first, first, left, top, rasterScale, width, height);
                        if (!region.isEmpty())
                            coverage = raster(first, first, region, &masks);
                        if (!coverage) {
                            first = first->next;
                            continue;
                        }
                        covered = place(region);
                    }
                    paintSvgPicture(list, elements, elements[index - 1], destination, first->opacity, scale, content->svgImages(), coverage.get(), covered);
                }
                first = first->next;
                continue;
            }
            const u32 clip = elements[index - 1].clip, mask = elements[index - 1].mask;
            auto* last = first;
            while (last->next) {
                const u32 next = svgShapeIndex(*last->next, elements);
                if (!next || !elements[next - 1].owner || elements[next - 1].replaced || elements[next - 1].clip != clip
                    || elements[next - 1].mask != mask)
                    break;
                last = last->next;
            }
            const bool complete = limits.complete && first == svg->shapes && !last->next && !clip && !mask
                && static_cast<float>(width) == viewport.width && static_cast<float>(height) == viewport.height;
            if (complete) {
                *limits.complete = raster(first, last, { 0, 0, static_cast<i32>(width), static_cast<i32>(height) }, nullptr);
                return;
            }
            const auto region = svgRasterRegion(first, last, left, top, rasterScale, width, height);
            if (region.isEmpty()) {
                first = last->next;
                continue;
            }
            Vector<SvgMaskLayer, Pool::Image> masks;
            const bool masked = collectSvgMasks(*svg, elements, mask, masks);
            if (!masked && cache && dependencies && dependencies->restyled
                && (region.x1 - region.x0) * (region.y1 - region.y0) > kMinimumDividedPixels) {
                pushSvgClips(list, elements, clip);
                scene.rasterPieces(dependencies->pieces, first, last, left, top, rasterScale, region,
                    [&](image::Image& image, const PixelRect& area, const PixelRect& inner) { list.drawImage(image, place(area), place(inner), true); });
                for (u32 current = clip; current; current = elements[current - 1].clip)
                    list.popClip();
                first = last->next;
                continue;
            }
            if (auto image = raster(first, last, region, masked ? &masks : nullptr)) {
                const Rect area { destination.x + region.x0 * unitX, destination.y + region.y0 * unitY,
                    (region.x1 - region.x0) * unitX, (region.y1 - region.y0) * unitY };
                pushSvgClips(list, elements, clip);
                list.drawImage(*image, area, area);
                for (u32 current = clip; current; current = elements[current - 1].clip)
                    list.popClip();
            }
            first = last->next;
        }
    }
}

void paintSvgRoot(dom::Element* root, const Rect& viewport, DisplayList& list, style::StyleResolver& resolver, layout::LayoutContext& context,
    const layout::ReplacedContent& content, SvgRasterLimits limits)
{
    const auto* style = computed(root);
    if (!style || style->display() == css::Keyword::None || !(style->visual().opacity > 0))
        return;
    const u32 color = style->background().backgroundColor.resolve(style->color());
    if (color & 255)
        list.fillRect(viewport, color);
    SvgCache cache;
    const bool translucent = style->visual().opacity < 1;
    if (color & 255 || translucent)
        limits.complete = nullptr;
    if (translucent)
        list.beginLayer(style->visual().opacity);
    list.pushClip(viewport);
    paintInlineSvg(root, viewport, list, 1, resolver, context, &cache, nullptr, &content, limits);
    list.popClip();
    if (translucent)
        list.endLayer();
}

dom::Element* inlineSvgHit(dom::Element* root, float width, float height, float x, float y, style::StyleResolver& resolver, layout::LayoutContext& context, SvgCache* cache)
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
    NSVGimage* scene = buildSvg(root, width, height, values, &elements, resolver, context, parsed, cache, true);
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
    const PlaneTransform& coordinates, PlaneRect& result, style::StyleResolver& resolver, layout::LayoutContext& context, SvgCache* cache)
{
    float values[4];
    if (!svgViewBox(root, width, height, values))
        return false;
    Vector<SvgShape> elements;
    SvgScene parsed(cache);
    NSVGimage* scene = buildSvg(root, width, height, values, &elements, resolver, context, parsed, cache, true, nullptr, nullptr, nullptr, element);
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

bool inlineSvgComputedTransform(dom::Element* root, dom::Element* element, float width, float height, Vector<char>& output, style::StyleResolver& resolver, layout::LayoutContext& context, SvgCache* cache)
{
    float values[4];
    const auto* style = computed(element);
    if (!style || !svgViewBox(root, width, height, values))
        return false;
    SvgViewport viewport { values[2], values[3], style->color(), &resolver, context };
    viewport.cache = cache;
    return layout::serializeStyleTransform(style->visual(),
        svgTransformReference(element, *style, viewport, isSvgBasicShape(dom::localName(element))), output);
}

bool inlineSvgUserTransform(dom::Element* root, dom::Element* element, float width, float height, PlaneTransform& result,
    style::StyleResolver& resolver, layout::LayoutContext& context, SvgCache* cache)
{
    const auto* style = computed(element);
    if (!style)
        return false;
    SvgViewport viewport { width, height, style->color(), &resolver, context };
    viewport.cache = cache;
    return resolveSvgUserSpace(root, element, width, height, viewport, result);
}

bool inlineSvgObjectBounds(dom::Element* root, dom::Element* element, float width, float height, PlaneRect& result,
    style::StyleResolver& resolver, layout::LayoutContext& context, SvgCache* cache, const layout::ReplacedContent* content)
{
    const auto* style = computed(element);
    if (!style)
        return false;
    SvgViewport viewport { width, height, style->color(), &resolver, context };
    viewport.cache = cache;
    viewport.content = content;
    PlaneTransform transform;
    if (!resolveSvgUserSpace(root, element, width, height, viewport, transform))
        return false;
    const auto tag = dom::localName(element);
    const bool group = isSvgGroup(tag) || tag == "svg";
    const bool instance = tag == "use";
    if (auto* text = enclosingSvgText(element)) {
        if (text != element)
            viewport.textScope = element;
        result = shapeReference(text, viewport, computed(text), false, false);
        return true;
    }
    if (!group && !instance && tag != "image" && !isSvgBasicShape(tag))
        return false;
    result = shapeReference(element, viewport, style, false, group);
    if (instance && (result.width > 0 || result.height > 0)) {
        const auto position = svgPosition(element, style, viewport);
        result.x += position.x;
        result.y += position.y;
    }
    return true;
}

}
