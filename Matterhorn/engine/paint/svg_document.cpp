#include "paint/svg_document.h"

#include "image/svg_image.h"
#include "net/data_url.h"
#include "paint/rasterizer.h"

#include <lexbor/dom/interfaces/character_data.h>

#include <math.h>
#include <stdio.h>

namespace mh::paint {

namespace {

dom::Element* nextElement(dom::Element* element, dom::Element* root)
{
    if (auto* child = dom::firstElementChild(dom::asNode(element)))
        return child;
    for (; element && element != root; element = dom::parentElement(element)) {
        if (auto* sibling = dom::nextElementSibling(element))
            return sibling;
    }
    return nullptr;
}

bool isSvgRoot(dom::Element* element)
{
    return element && element->node.ns == LXB_NS_SVG && dom::tagId(element) == LXB_TAG_SVG;
}

void setAttribute(dom::Element* element, StringView name, StringView value)
{
    lxb_dom_element_set_attribute(element, reinterpret_cast<const lxb_char_t*>(name.data()), name.length(),
        reinterpret_cast<const lxb_char_t*>(value.data()), value.length());
}

struct SvgListJob {
    static constexpr usize kImageBudget = 4u << 20;

    Ref<DisplayList> list;

    static bool paint(void* context, image::Bitmap& bitmap)
    {
        const auto& job = *static_cast<SvgListJob*>(context);
        Surface surface { bitmap.pixels, static_cast<i32>(bitmap.width), static_cast<i32>(bitmap.height), static_cast<i32>(bitmap.width) };
        text::GlyphCache glyphs;
        image::ImageCache images(kImageBudget);
        RasterBuffers buffers;
        Rasterizer rasterizer(surface, glyphs, images, buffers);
        rasterizer.clear(0);
        rasterizer.draw(*job.list, { 1, 0, 0 }, 0, 0);
        return true;
    }

    static void release(void* context)
    {
        auto* job = static_cast<SvgListJob*>(context);
        destroyAt(job);
        memory::deallocate(Pool::Image, job, sizeof(SvgListJob));
    }
};

}

SvgDocument::SvgDocument(css::SheetStore& sheets, style::StyleResolver& shared)
    : m_store(sheets)
    , m_shared(shared)
    , m_document(sheets.atoms())
{
}

SvgDocument::~SvgDocument()
{
    if (m_own) {
        destroyAt(m_own);
        memory::deallocate(Pool::Style, m_own, sizeof(style::StyleResolver));
    }
    for (const auto& entry : m_sheets)
        m_store.release(entry.sheet);
}

bool SvgDocument::finish(StringView baseUrl)
{
    if (!m_document.finish())
        return false;
    auto* top = root();
    for (auto* element = top; element; element = nextElement(element, top)) {
        const StringView id = dom::attribute(element, "id");
        if (!id.isEmpty())
            m_elements.add(hashBytes(id.data(), id.length()), element);
        if (element->node.ns != LXB_NS_SVG || dom::tagId(element) != LXB_TAG_STYLE)
            continue;
        Vector<char, Pool::Dom> text;
        for (const auto* child = dom::asNode(element)->first_child; child; child = child->next) {
            if (child->type != LXB_DOM_NODE_TYPE_TEXT && child->type != LXB_DOM_NODE_TYPE_CDATA_SECTION)
                continue;
            const auto& data = reinterpret_cast<const lxb_dom_character_data_t*>(child)->data;
            text.append(reinterpret_cast<const char*>(data.data), data.length);
        }
        m_sheets.push({ m_store.acquire({ { text.data(), text.size() }, baseUrl }), nullptr, style::CascadeOrigin::Author, Atom() });
    }
    if (!m_sheets.isEmpty()) {
        m_own = constructAt<style::StyleResolver>(memory::allocate(Pool::Style, sizeof(style::StyleResolver)), m_store);
        m_own->setAnimationsEnabled(false);
        m_own->setAuthorSheets(m_sheets.data(), static_cast<u32>(m_sheets.size()));
    }
    return true;
}

void SvgDocument::setEnvironment(const css::MediaEnvironment& environment)
{
    if (m_own)
        m_own->setEnvironment(environment);
}

void SvgDocument::resolveStyles(const css::MediaEnvironment& environment)
{
    if (m_resolved && (!m_own || m_environment == environment))
        return;
    m_resolved = true;
    m_environment = environment;
    setEnvironment(environment);
    resolver().invalidateAll("svg");
    resolver().resolveDocument(m_document);
}

dom::Element* SvgDocument::find(StringView id)
{
    dom::Element* const* first = m_elements.find(hashBytes(id.data(), id.length()));
    auto* element = first ? *first : nullptr;
    while (element && (element->node.ns != LXB_NS_SVG || dom::attribute(element, "id") != id))
        element = nextElement(element, root());
    return element;
}

class SvgImages::File final : public layout::ReplacedContent {
public:
    File(SvgImages& owner, const image::Image& picture)
        : document(owner.m_sheets, owner.resolver())
        , picture(picture.id())
        , bytes(picture.size())
        , m_owner(owner)
    {
    }

    bool parse(const image::Image& source)
    {
        if (!document.begin({}) || !document.append(source.data(), source.size()) || !document.finish({}))
            return false;
        auto* root = document.root();
        if (!isSvgRoot(root))
            return false;
        m_boxed = svgAspectRatio(root) > 0;
        return m_boxed || image::readSvgSize(source.data(), source.size(), m_size);
    }

    void fit(float width, float height)
    {
        if (m_boxed)
            return;
        char box[64];
        const int length = snprintf(box, sizeof(box), "0 0 %.8g %.8g",
            static_cast<double>(m_size.fixed ? m_size.width : width), static_cast<double>(m_size.fixed ? m_size.height : height));
        setAttribute(document.root(), "viewBox", { box, static_cast<usize>(length) });
        setAttribute(document.root(), "preserveAspectRatio", "none");
    }

    image::Image* imageFor(dom::Element* element) const override
    {
        if (const auto* known = m_images.find(element))
            return known->get();
        Ref<image::Image> image;
        const auto name = dom::hasAttribute(element, "href") ? StringView("href") : StringView("xlink:href");
        const auto address = dom::attribute(element, name).trimmedAsciiWhitespace();
        net::Url url;
        net::DataUrlResult content;
        if (address.length() > 5 && address.substring(0, 5).equalsIgnoringAsciiCase("data:")
            && net::Url::parse(address, nullptr, url) && net::processDataUrl(url, content)) {
            image = image::Image::create();
            image->finish(image->append(content.body.data(), content.body.size()));
        }
        m_images.set(element, image);
        return image.get();
    }

    float imageDensity(dom::Element*) const override { return 1; }
    image::Image* styleImage(StringView, bool) const override { return nullptr; }
    layout::GeneratedImage generatedImage(dom::Element*, const css::Value&) const override { return {}; }
    layout::SvgReference svgReference(StringView) const override { return {}; }
    SvgImages* svgImages() const override { return &m_owner; }
    void paintFrame(dom::Element*, DisplayList&, const Rect&) const override { }

    static void destroy(File* file)
    {
        destroyAt(file);
        memory::deallocate(Pool::Image, file, sizeof(File));
    }

    SvgDocument document;
    const u32 picture;
    const usize bytes;

private:
    SvgImages& m_owner;
    image::SvgSize m_size;
    bool m_boxed { false };
    mutable HashMap<dom::Element*, Ref<image::Image>, DefaultHash<dom::Element*>, Pool::Image> m_images;
};

SvgImages::SvgImages(css::SheetStore& sheets, text::FontContext& fonts)
    : m_sheets(sheets)
    , m_context(fonts)
{
}

SvgImages::~SvgImages()
{
    clear();
    if (m_resolver) {
        destroyAt(m_resolver);
        memory::deallocate(Pool::Style, m_resolver, sizeof(style::StyleResolver));
    }
}

void SvgImages::clear()
{
    for (auto* file : m_files)
        File::destroy(file);
    m_files.clear();
    m_fileBytes = 0;
    m_rasters.clear();
    m_rasterBytes = 0;
}

void SvgImages::setEnvironment(const css::MediaEnvironment& environment)
{
    if (m_environment == environment)
        return;
    m_environment = environment;
    clear();
}

style::StyleResolver& SvgImages::resolver()
{
    if (!m_resolver) {
        m_resolver = constructAt<style::StyleResolver>(memory::allocate(Pool::Style, sizeof(style::StyleResolver)), m_sheets);
        m_resolver->setAnimationsEnabled(false);
    }
    return *m_resolver;
}

SvgImages::File* SvgImages::take(const image::Image& picture)
{
    for (usize index = 0; index < m_files.size(); ++index) {
        auto* file = m_files[index];
        if (file->picture == picture.id()) {
            m_files.remove(index);
            m_fileBytes -= file->bytes;
            return file;
        }
    }
    auto* file = constructAt<File>(memory::allocate(Pool::Image, sizeof(File)), *this, picture);
    if (file->parse(picture))
        return file;
    File::destroy(file);
    return nullptr;
}

void SvgImages::keep(File* file)
{
    bool resized = false;
    for (const auto& raster : m_rasters)
        resized |= raster.picture == file->picture;
    if (!resized || file->bytes > kMaximumFileBytes) {
        File::destroy(file);
        return;
    }
    while (m_files.size() >= kMaximumFiles || m_fileBytes + file->bytes > kMaximumFileBytes) {
        m_fileBytes -= m_files[0]->bytes;
        File::destroy(m_files[0]);
        m_files.remove(0);
    }
    m_fileBytes += file->bytes;
    m_files.push(file);
}

Ref<image::Image> SvgImages::render(const image::Image& picture, float width, float height, u32 columns, u32 rows, SvgRasterLimits limits)
{
    auto* file = take(picture);
    if (!file)
        return {};
    auto environment = m_environment;
    environment.viewportWidth = width;
    environment.viewportHeight = height;
    const auto* content = m_context.replacedContent();
    m_context.setReplacedContent(file);
    file->document.resolver().setFontUnitSource(&m_context);
    file->fit(width, height);
    file->document.resolveStyles(environment);
    auto list = DisplayList::create();
    Ref<image::Image> complete;
    limits.complete = &complete;
    paintSvgRoot(file->document.root(), { 0, 0, static_cast<float>(columns), static_cast<float>(rows) }, *list, file->document.resolver(), m_context, *file, limits);
    m_context.setReplacedContent(content);
    keep(file);
    if (complete)
        return complete;
    auto* job = constructAt<SvgListJob>(memory::allocate(Pool::Image, sizeof(SvgListJob)));
    job->list = move(list);
    return image::Image::createFromRecipe(columns, rows, { &SvgListJob::paint, &SvgListJob::release, job });
}

Ref<image::Image> SvgImages::rasterize(const image::Image& picture, float width, float height, float scale)
{
    if (!(width > 0 && height > 0))
        return {};
    const float density = fminf(fminf(fmaxf(1, scale), 1024 / fmaxf(width, height)), sqrtf((512u << 10) / (width * height)));
    const u32 columns = static_cast<u32>(fmaxf(1, ceilf(width * density)));
    const u32 rows = static_cast<u32>(fmaxf(1, ceilf(height * density)));
    for (usize index = m_rasters.size(); index-- > 0;) {
        if (m_rasters[index].picture != picture.id() || m_rasters[index].width != columns || m_rasters[index].height != rows)
            continue;
        auto known = move(m_rasters[index]);
        m_rasters.remove(index);
        auto image = known.image;
        m_rasters.push(move(known));
        return image;
    }
    if (!m_depth)
        m_nestedPixels = 0;
    else
        m_nestedPixels += max(static_cast<u64>(columns) * rows, kMinimumNestedPixels);
    if (m_depth >= kMaximumDepth || m_nestedPixels > kMaximumNestedPixels)
        return {};
    ++m_depth;
    Raster raster { picture.id(), columns, rows, render(picture, width, height, columns, rows, {}) };
    --m_depth;
    auto image = raster.image;
    const usize bytes = raster.bytes();
    if (bytes > kMaximumRasterBytes)
        return image;
    while (!m_rasters.isEmpty() && (m_rasters.size() >= kMaximumRasters || m_rasterBytes + bytes > kMaximumRasterBytes)) {
        m_rasterBytes -= m_rasters[0].bytes();
        m_rasters.remove(0);
    }
    m_rasterBytes += bytes;
    m_rasters.push(move(raster));
    return image;
}

Ref<image::Image> SvgImages::pixels(const image::Image& picture, u32 width, u32 height)
{
    if (!width || !height || static_cast<u64>(width) * height > kMaximumPixels)
        return {};
    m_nestedPixels = 0;
    ++m_depth;
    auto image = render(picture, static_cast<float>(picture.info().width), static_cast<float>(picture.info().height), width, height,
        { static_cast<float>(max(width, height)), kMaximumScriptArea });
    --m_depth;
    return image;
}

void SvgImages::paint(const image::Image& picture, const Rect& viewport, const Rect& clip, DisplayList& list, float scale)
{
    if (viewport.isEmpty() || clip.isEmpty())
        return;
    if (auto image = rasterize(picture, viewport.width, viewport.height, scale))
        list.drawImage(*image, viewport, clip);
}

}
