#pragma once

#include "base/hash_map.h"
#include "css/sheet_store.h"
#include "dom/document.h"
#include "image/image.h"
#include "layout/layout_context.h"
#include "layout/replaced_content.h"
#include "paint/display_list.h"
#include "paint/svg.h"
#include "style/style_resolver.h"

namespace mh::paint {

class SvgImages;

class SvgDocument {
public:
    SvgDocument(css::SheetStore& sheets, style::StyleResolver& shared);
    ~SvgDocument();

    SvgDocument(const SvgDocument&) = delete;
    SvgDocument& operator=(const SvgDocument&) = delete;

    bool begin(StringView charset) { return m_document.beginXml(charset); }
    bool append(const u8* data, usize length) { return m_document.append(data, length); }
    bool finish(StringView baseUrl);
    void resolveStyles(const css::MediaEnvironment& environment);
    void setEnvironment(const css::MediaEnvironment& environment);

    dom::Element* root() const { return m_document.documentElement(); }
    dom::Element* find(StringView id);
    style::StyleResolver& resolver() { return m_own ? *m_own : m_shared; }

private:
    css::SheetStore& m_store;
    style::StyleResolver& m_shared;
    dom::Document m_document;
    style::StyleResolver* m_own { nullptr };
    css::MediaEnvironment m_environment;
    bool m_resolved { false };
    Vector<style::SheetEntry, Pool::Style> m_sheets;
    HashMap<u32, dom::Element*, DefaultHash<u32>, Pool::Dom> m_elements;
};

class SvgImages {
public:
    SvgImages(css::SheetStore& sheets, text::FontContext& fonts);
    ~SvgImages();

    SvgImages(const SvgImages&) = delete;
    SvgImages& operator=(const SvgImages&) = delete;

    void setEnvironment(const css::MediaEnvironment& environment);
    void clear();
    Ref<image::Image> rasterize(const image::Image& picture, float width, float height, float scale);
    Ref<image::Image> pixels(const image::Image& picture, u32 width, u32 height);
    void paint(const image::Image& picture, const Rect& viewport, const Rect& clip, DisplayList& list, float scale);
    style::StyleResolver& resolver();

private:
    class File;
    struct Raster {
        u32 picture;
        u32 width;
        u32 height;
        Ref<image::Image> image;

        usize bytes() const { return static_cast<usize>(width) * height * sizeof(u32); }
    };

    static constexpr usize kMaximumRasterBytes = 4u << 20;
    static constexpr u64 kMaximumPixels = 16u << 20;
    static constexpr float kMaximumScriptArea = 2u << 20;
    static constexpr usize kMaximumRasters = 128;
    static constexpr usize kMaximumFiles = 64;
    static constexpr usize kMaximumFileBytes = 256u << 10;
    static constexpr u32 kMaximumDepth = 8;
    static constexpr u64 kMinimumNestedPixels = 4096;
    static constexpr u64 kMaximumNestedPixels = 4u << 20;

    File* take(const image::Image& picture);
    void keep(File* file);
    Ref<image::Image> render(const image::Image& picture, float width, float height, u32 columns, u32 rows, SvgRasterLimits limits);

    css::SheetStore& m_sheets;
    layout::LayoutContext m_context;
    css::MediaEnvironment m_environment;
    style::StyleResolver* m_resolver { nullptr };
    Vector<File*, Pool::Image> m_files;
    usize m_fileBytes { 0 };
    Vector<Raster, Pool::Image> m_rasters;
    usize m_rasterBytes { 0 };
    u32 m_depth { 0 };
    u64 m_nestedPixels { 0 };
};

}
