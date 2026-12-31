#include "text/glyph_cache.h"

#include "base/memory.h"
#include "text/color_glyph.h"

#include <ft2build.h>
#include FT_FREETYPE_H
#include FT_MODULE_H
#include FT_MULTIPLE_MASTERS_H
#include FT_OUTLINE_H
#include FT_STROKER_H
#include <math.h>
#include <string.h>

namespace mh::text {

namespace {

void* allocateBlock(FT_Memory, long size)
{
    return memory::tryAllocateSized(Pool::Font, static_cast<usize>(size));
}

void freeBlock(FT_Memory, void* block)
{
    memory::deallocateSized(Pool::Font, block);
}

void* reallocateBlock(FT_Memory, long, long size, void* block)
{
    return memory::tryReallocateSized(Pool::Font, block, static_cast<usize>(size));
}

FT_MemoryRec_ g_memory { nullptr, &allocateBlock, &freeBlock, &reallocateBlock };

}

GlyphCache::GlyphCache()
{
    FT_Library library = nullptr;
    if (FT_New_Library(&g_memory, &library) == 0) {
        FT_Add_Default_Modules(library);
        m_library = library;
    }
}

GlyphCache::~GlyphCache()
{
    clear();
    for (Face& face : m_faces)
        FT_Done_Face(face.ft);
    m_faces.clear();
    if (m_library)
        FT_Done_Library(m_library);
}

void GlyphCache::clear()
{
    m_glyphs.forEach([](const Key&, GlyphBitmap& bitmap) {
        if (bitmap.pixels)
            memory::deallocateSized(Pool::Font, const_cast<u8*>(bitmap.pixels));
    });
    m_glyphs.clear();
    m_bytes = 0;
}

GlyphCache::Face* GlyphCache::faceEntry(const RasterFont& font)
{
    for (Face& entry : m_faces) {
        if (entry.data.get() == font.data.get() && entry.index == font.faceIndex)
            return &entry;
    }
    if (!m_library)
        return nullptr;
    FT_Face created = nullptr;
    if (FT_New_Memory_Face(m_library, font.data->bytes, static_cast<FT_Long>(font.data->size), static_cast<FT_Long>(font.faceIndex), &created) != 0)
        return nullptr;
    SfntFont tables;
    const bool colored = tables.open(font.data->bytes, font.data->size, font.faceIndex) && tables.hasTable(makeTag('s', 'b', 'i', 'x'));
    m_faces.push({ font.data, font.faceIndex, created, tables, colored });
    return &m_faces.last();
}

FT_FaceRec_* GlyphCache::faceFor(const RasterFont& font)
{
    const Face* entry = faceEntry(font);
    return entry ? entry->ft : nullptr;
}

bool GlyphCache::hasColors(const RasterFont& font)
{
    const Face* entry = faceEntry(font);
    return entry && entry->colored;
}

u8* GlyphCache::reservePixels(usize size)
{
    if (!size || size > kGlyphCacheBudget)
        return nullptr;
    if (m_bytes + size > kGlyphCacheBudget)
        clear();
    auto* pixels = static_cast<u8*>(memory::tryAllocateSized(Pool::Font, size));
    if (pixels)
        m_bytes += size;
    return pixels;
}

bool GlyphCache::renderColor(const RasterFont& font, const Face& face, u32 glyph, float scale, GlyphBitmap& bitmap)
{
    ColorGlyph image;
    if (!face.colored || !loadColorGlyph(face.tables, glyph, font.size * scale, image))
        return false;
    const usize bytes = image.pixels.size() * sizeof(u32);
    if (u8* pixels = reservePixels(bytes)) {
        memcpy(pixels, image.pixels.data(), bytes);
        bitmap = { static_cast<i16>(lroundf(image.left)), static_cast<i16>(lroundf(image.bottom + image.height)),
            static_cast<u16>(image.width), static_cast<u16>(image.height), kGlyphColor, pixels };
    }
    return true;
}

bool GlyphCache::prepare(const RasterFont& font, FT_FaceRec_* face, float scale)
{
    if (m_preparedFont == font.id && m_preparedScale == scale)
        return true;
    if (FT_Set_Char_Size(face, 0, static_cast<FT_F26Dot6>(font.size * scale * 64 + 0.5f), 72, 72) != 0)
        return false;
    if (font.variable) {
        FT_Fixed blend[16];
        for (u32 index = 0; index < font.coordinateCount; ++index)
            blend[index] = static_cast<FT_Fixed>(font.coordinates[index]) * 4;
        FT_Set_Var_Blend_Coordinates(face, font.coordinateCount, font.coordinateCount ? blend : nullptr);
    }
    m_preparedFont = font.id;
    m_preparedScale = scale;
    return true;
}

FT_Outline_* GlyphCache::outline(const RasterFont& font, u32 glyph)
{
    FT_Face face = faceFor(font);
    if (!face || !prepare(font, face, 1))
        return nullptr;
    FT_Matrix shear { 0x10000, static_cast<FT_Fixed>(0.25 * 0x10000), 0, 0x10000 };
    FT_Set_Transform(face, (font.synthesis & kSyntheticOblique) ? &shear : nullptr, nullptr);
    const auto error = FT_Load_Glyph(face, glyph, FT_LOAD_NO_HINTING | FT_LOAD_NO_BITMAP);
    FT_Set_Transform(face, nullptr, nullptr);
    if (error || face->glyph->format != FT_GLYPH_FORMAT_OUTLINE)
        return nullptr;
    if (font.synthesis & kSyntheticBold) {
        FT_Pos strength = static_cast<FT_Pos>(font.size * 64 / 24);
        FT_Outline_EmboldenXY(&face->glyph->outline, strength, strength);
    }
    return &face->glyph->outline;
}

const GlyphBitmap* GlyphCache::glyph(const RasterFont& font, u32 glyph, u32 subpixel, float scale, u32 strokeRadius)
{
    u32 scaleBits;
    memcpy(&scaleBits, &scale, sizeof(scaleBits));
    Key key { font.id, glyph | (subpixel << 24), scaleBits, strokeRadius };
    if (const GlyphBitmap* cached = m_glyphs.find(key))
        return cached;
    const Face* entry = faceEntry(font);
    if (!entry)
        return nullptr;
    GlyphBitmap bitmap {};
    if (!strokeRadius && renderColor(font, *entry, glyph, scale, bitmap))
        return m_glyphs.add(key, bitmap).value;
    FT_Face face = entry->ft;
    if (!prepare(font, face, scale))
        return nullptr;
    FT_Matrix shear { 0x10000, static_cast<FT_Fixed>(0.25 * 0x10000), 0, 0x10000 };
    FT_Vector delta { static_cast<FT_Pos>(subpixel * 64 / kSubpixelSteps), 0 };
    FT_Set_Transform(face, (font.synthesis & kSyntheticOblique) ? &shear : nullptr, &delta);
    if (FT_Load_Glyph(face, glyph, FT_LOAD_NO_HINTING | FT_LOAD_NO_BITMAP) == 0 && face->glyph->format == FT_GLYPH_FORMAT_OUTLINE) {
        if (font.synthesis & kSyntheticBold) {
            FT_Pos strength = static_cast<FT_Pos>(font.size * scale * 64 / 24);
            FT_Outline_EmboldenXY(&face->glyph->outline, strength, strength);
        }
        auto copyBitmap = [&](const FT_Bitmap& source, int left, int top) {
            usize size = static_cast<usize>(source.width) * source.rows;
            auto* pixels = source.width > 65535 || source.rows > 65535 ? nullptr : reservePixels(size);
            if (!pixels)
                return;
            for (u32 row = 0; row < source.rows; ++row)
                memcpy(pixels + row * source.width, source.buffer + static_cast<isize>(row) * source.pitch, source.width);
            bitmap = { static_cast<i16>(left), static_cast<i16>(top), static_cast<u16>(source.width), static_cast<u16>(source.rows), kGlyphAlpha, pixels };
        };
        if (strokeRadius) {
            FT_Stroker stroker = nullptr;
            FT_Glyph outline = nullptr;
            if (FT_Stroker_New(m_library, &stroker) == 0) {
                FT_Stroker_Set(stroker, static_cast<FT_Fixed>(strokeRadius), FT_STROKER_LINECAP_BUTT, FT_STROKER_LINEJOIN_MITER_FIXED, 10 * 65536);
                if (FT_Get_Glyph(face->glyph, &outline) == 0 && FT_Glyph_Stroke(&outline, stroker, true) == 0
                    && FT_Glyph_To_Bitmap(&outline, FT_RENDER_MODE_NORMAL, nullptr, true) == 0) {
                    auto* image = reinterpret_cast<FT_BitmapGlyph>(outline);
                    copyBitmap(image->bitmap, image->left, image->top);
                }
                if (outline)
                    FT_Done_Glyph(outline);
                FT_Stroker_Done(stroker);
            }
        } else if (FT_Render_Glyph(face->glyph, FT_RENDER_MODE_NORMAL) == 0) {
            copyBitmap(face->glyph->bitmap, face->glyph->bitmap_left, face->glyph->bitmap_top);
        }
    }
    FT_Set_Transform(face, nullptr, nullptr);
    return m_glyphs.add(key, bitmap).value;
}

}
