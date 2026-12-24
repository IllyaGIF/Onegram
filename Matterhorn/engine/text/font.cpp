#include <ft2build.h>
#include FT_FREETYPE_H
#include FT_TRUETYPE_TABLES_H
#include "text/font.h"

#include "base/memory.h"

#include <math.h>

#include <hb-ot.h>
#include <hb.h>

namespace mh::text {

namespace {

void releaseFontData(void* data)
{
    FontData* font = static_cast<FontData*>(data);
    if (--font->refCount == 0)
        FontData::destroy(font);
}

u32 g_nextFontId = 1;

float clampTo(float value, float minimum, float maximum)
{
    return value < minimum ? minimum : value > maximum ? maximum : value;
}

}

Ref<FontData> FontData::mapFile(const char* path)
{
    FontData* data = constructAt<FontData>(memory::allocate(Pool::Font, sizeof(FontData)));
    if (!data->mapping.map(path, 256u << 20)) {
        destroy(data);
        return {};
    }
    data->bytes = data->mapping.data();
    data->size = data->mapping.size();
    return Ref<FontData>::adopt(data);
}

Ref<FontData> FontData::fromWeb(Vector<u8, Pool::Font>& bytes)
{
    if (bytes.size() < 4)
        return {};
    if (memcmp(bytes.data(), "wOFF", 4) != 0 && memcmp(bytes.data(), "wOF2", 4) != 0)
        return adopt(bytes);
    if (bytes.size() < 20)
        return {};
    usize declared = 0;
    for (usize index = 16; index < 20; ++index)
        declared = (declared << 8) | bytes[index];
    if (declared < 12 || declared > (16u << 20))
        return {};
    FT_Library library = nullptr;
    if (FT_Init_FreeType(&library))
        return {};
    FT_Face face = nullptr;
    Vector<u8, Pool::Font> unpacked;
    if (!FT_New_Memory_Face(library, bytes.data(), static_cast<FT_Long>(bytes.size()), 0, &face)) {
        FT_ULong size = 0;
        if (!FT_Load_Sfnt_Table(face, 0, 0, nullptr, &size) && size >= 12 && size <= (16u << 20)) {
            unpacked.resize(static_cast<usize>(size));
            if (FT_Load_Sfnt_Table(face, 0, 0, unpacked.data(), &size) || size != unpacked.size())
                unpacked.clear();
        }
        FT_Done_Face(face);
    }
    FT_Done_FreeType(library);
    return unpacked.isEmpty() ? Ref<FontData>() : adopt(unpacked);
}

Ref<FontData> FontData::adopt(Vector<u8, Pool::Font>& bytes)
{
    FontData* data = constructAt<FontData>(memory::allocate(Pool::Font, sizeof(FontData)));
    bytes.shrinkToFit();
    data->storage = move(bytes);
    data->bytes = data->storage.data();
    data->size = data->storage.size();
    return Ref<FontData>::adopt(data);
}

void FontData::destroy(FontData* data)
{
    destroyAt(data);
    memory::deallocate(Pool::Font, data, sizeof(FontData));
}

Ref<FontFace> FontFace::create(Ref<FontData> data, u32 index)
{
    if (!data)
        return {};
    SfntFont font;
    if (!font.open(data->bytes, data->size, index))
        return {};
    FaceDescription description;
    if (!describeFace(font, description))
        return {};
    FontFace* face = constructAt<FontFace>(memory::allocate(Pool::Font, sizeof(FontFace)));
    face->m_index = index;
    face->m_traits = { description.weightMin, description.weightMax, description.weightDefault, description.stretchMin, description.stretchMax, description.stretchDefault, description.slopeMin, description.slopeMax, description.flags };
    face->m_metrics = description.metrics;
    ++data->refCount;
    hb_blob_t* blob = hb_blob_create(reinterpret_cast<const char*>(data->bytes), static_cast<unsigned>(data->size), HB_MEMORY_MODE_READONLY, data.get(), &releaseFontData);
    face->m_face = hb_face_create(blob, index);
    hb_blob_destroy(blob);
    face->m_data = move(data);
    face->m_coverage = hb_font_create(face->m_face);
    if (hb_face_get_glyph_count(face->m_face) == 0) {
        destroy(face);
        return {};
    }
    return Ref<FontFace>::adopt(face);
}

FontFace::~FontFace()
{
    hb_font_destroy(m_coverage);
    hb_face_destroy(m_face);
}

void FontFace::destroy(FontFace* face)
{
    destroyAt(face);
    memory::deallocate(Pool::Font, face, sizeof(FontFace));
}

u32 FontFace::glyphFor(u32 code) const
{
    hb_codepoint_t glyph = 0;
    if (!hb_font_get_nominal_glyph(m_coverage, code, &glyph))
        return 0;
    return glyph;
}

bool FontFace::spaceSensitive() const
{
    if (m_spaceSensitive >= 0)
        return m_spaceSensitive;
    m_spaceSensitive = 0;
    hb_codepoint_t space;
    if (!hb_font_get_nominal_glyph(m_coverage, ' ', &space))
        return false;
    hb_set_t* before = hb_set_create();
    hb_set_t* input = hb_set_create();
    hb_set_t* after = hb_set_create();
    hb_set_t* output = hb_set_create();
    const hb_tag_t tables[2] = { HB_OT_TAG_GSUB, HB_OT_TAG_GPOS };
    for (hb_tag_t table : tables) {
        unsigned count = hb_ot_layout_table_get_lookup_count(m_face, table);
        for (unsigned lookup = 0; lookup < count && !m_spaceSensitive; ++lookup) {
            hb_set_clear(before);
            hb_set_clear(input);
            hb_set_clear(after);
            hb_set_clear(output);
            hb_ot_layout_lookup_collect_glyphs(m_face, table, lookup, before, input, after, output);
            if (hb_set_has(before, space) || hb_set_has(input, space) || hb_set_has(after, space) || hb_set_has(output, space))
                m_spaceSensitive = 1;
        }
    }
    hb_set_destroy(before);
    hb_set_destroy(input);
    hb_set_destroy(after);
    hb_set_destroy(output);
    return m_spaceSensitive;
}

Ref<Font> Font::create(Ref<FontFace> face, float size, const FontRequest& request, u8 synthesis, const FontVariation* variations, u32 variationCount)
{
    if (!face || !(size >= 0))
        return {};
    Font* font = constructAt<Font>(memory::allocate(Pool::Font, sizeof(Font)));
    font->m_id = g_nextFontId++;
    font->m_size = size;
    font->m_synthesis = synthesis;
    font->m_font = hb_font_create(face->harfBuzzFace());
    i32 scale = static_cast<i32>(size * kFontScale + 0.5f);
    hb_font_set_scale(font->m_font, scale, scale);
    const FontTraits& traits = face->traits();
    if (traits.flags & kFaceVariable) {
        hb_variation_t settings[16];
        u32 count = 0;
        settings[count++] = { HB_TAG('w', 'g', 'h', 't'), clampTo(request.weight, traits.weightMin, traits.weightMax) };
        settings[count++] = { HB_TAG('w', 'd', 't', 'h'), clampTo(request.stretch, traits.stretchMin, traits.stretchMax) };
        if (request.slope == FontSlope::Italic && (traits.flags & kFaceItalicAxis))
            settings[count++] = { HB_TAG('i', 't', 'a', 'l'), 1 };
        else if (request.slope != FontSlope::Normal && traits.slopeMax > traits.slopeMin)
            settings[count++] = { HB_TAG('s', 'l', 'n', 't'), -clampTo(request.slope == FontSlope::Italic ? 14 : request.obliqueAngle, traits.slopeMin, traits.slopeMax) };
        for (u32 index = 0; index < variationCount && count < 16; ++index)
            settings[count++] = { variations[index].tag, variations[index].value };
        hb_font_set_variations(font->m_font, settings, count);
    } else if (variationCount) {
        hb_variation_t settings[16];
        u32 count = variationCount < 16 ? variationCount : 16;
        for (u32 index = 0; index < count; ++index)
            settings[index] = { variations[index].tag, variations[index].value };
        hb_font_set_variations(font->m_font, settings, count);
    }
    if (synthesis & kSyntheticBold)
        hb_font_set_synthetic_bold(font->m_font, 1.0f / 24, 1.0f / 24, true);
    if (synthesis & kSyntheticOblique)
        hb_font_set_synthetic_slant(font->m_font, 0.25f);
    font->m_face = move(face);
    font->computeMetrics();
    return Ref<Font>::adopt(font);
}

Font::~Font()
{
    hb_font_destroy(m_font);
}

void Font::destroy(Font* font)
{
    destroyAt(font);
    memory::deallocate(Pool::Font, font, sizeof(Font));
}

float Font::glyphAdvance(u32 glyph) const
{
    return static_cast<float>(hb_font_get_glyph_h_advance(m_font, glyph)) / kFontScale;
}

RasterFont& Font::rasterFont() const
{
    if (!m_rasterFont) {
        auto* raster = constructAt<RasterFont>(memory::allocate(Pool::Font, sizeof(RasterFont)));
        raster->data = m_face->m_data;
        raster->faceIndex = m_face->index();
        raster->id = m_id;
        raster->size = m_size;
        raster->synthesis = m_synthesis;
        raster->variable = m_face->traits().flags & kFaceVariable;
        raster->coordinateCount = 0;
        if (raster->variable) {
            unsigned length = 0;
            const int* coordinates = hb_font_get_var_coords_normalized(m_font, &length);
            raster->coordinateCount = min(length, 16u);
            for (u32 index = 0; index < raster->coordinateCount; ++index)
                raster->coordinates[index] = coordinates[index];
        }
        m_rasterFont = Ref<RasterFont>::adopt(raster);
    }
    return *m_rasterFont;
}

void RasterFont::destroy(RasterFont* font)
{
    destroyAt(font);
    memory::deallocate(Pool::Font, font, sizeof(RasterFont));
}

void Font::computeMetrics()
{
    const FaceMetrics& face = m_face->metrics();
    float scale = m_size / face.unitsPerEm;
    auto toPixels = [](hb_position_t value) { return static_cast<float>(value) / kFontScale; };
    hb_font_extents_t extents;
    if (hb_font_get_h_extents(m_font, &extents) && (extents.ascender || extents.descender)) {
        m_metrics.ascent = toPixels(extents.ascender);
        m_metrics.descent = toPixels(-extents.descender);
        m_metrics.lineGap = toPixels(extents.line_gap);
    } else {
        m_metrics.ascent = face.ascent * scale;
        m_metrics.descent = -face.descent * scale;
        m_metrics.lineGap = face.lineGap * scale;
    }
    m_metrics.roundedAscent = static_cast<i32>(lroundf(m_metrics.ascent));
    m_metrics.roundedDescent = static_cast<i32>(lroundf(m_metrics.descent));
    if (m_metrics.roundedDescent < m_metrics.descent && m_metrics.roundedAscent >= 1) {
        ++m_metrics.roundedDescent;
        --m_metrics.roundedAscent;
    }
    m_metrics.lineSpacing = static_cast<i32>(lroundf(m_metrics.ascent) + lroundf(m_metrics.descent) + lroundf(m_metrics.lineGap));
    auto glyphTop = [this, &toPixels](u32 code, float& value) {
        hb_codepoint_t glyph;
        hb_glyph_extents_t glyphExtents;
        if (!hb_font_get_nominal_glyph(m_font, code, &glyph) || !hb_font_get_glyph_extents(m_font, glyph, &glyphExtents) || glyphExtents.y_bearing <= 0)
            return false;
        value = toPixels(glyphExtents.y_bearing);
        return true;
    };
    hb_position_t position;
    if (hb_ot_metrics_get_position(m_font, HB_OT_METRICS_TAG_X_HEIGHT, &position) && position > 0)
        m_metrics.xHeight = toPixels(position);
    else if (!glyphTop('x', m_metrics.xHeight))
        m_metrics.xHeight = m_size * 0.5f;
    if (hb_ot_metrics_get_position(m_font, HB_OT_METRICS_TAG_CAP_HEIGHT, &position) && position > 0)
        m_metrics.capHeight = toPixels(position);
    else if (!glyphTop('H', m_metrics.capHeight))
        m_metrics.capHeight = m_size * 0.7f;
    auto advanceOf = [this, &toPixels](u32 code, float fallback) {
        hb_codepoint_t glyph;
        if (!hb_font_get_nominal_glyph(m_font, code, &glyph))
            return fallback;
        return toPixels(hb_font_get_glyph_h_advance(m_font, glyph));
    };
    m_metrics.zeroAdvance = advanceOf('0', m_size * 0.5f);
    m_metrics.ideographicAdvance = advanceOf(0x6c34, m_size);
    m_metrics.spaceAdvance = advanceOf(' ', m_size * 0.25f);
    if (hb_ot_metrics_get_position(m_font, HB_OT_METRICS_TAG_UNDERLINE_SIZE, &position) && position > 0)
        m_metrics.underlineThickness = toPixels(position);
    else
        m_metrics.underlineThickness = m_size / 14;
    if (hb_ot_metrics_get_position(m_font, HB_OT_METRICS_TAG_UNDERLINE_OFFSET, &position) && position)
        m_metrics.underlinePosition = toPixels(-position);
    else
        m_metrics.underlinePosition = m_size / 9;
    if (hb_ot_metrics_get_position(m_font, HB_OT_METRICS_TAG_STRIKEOUT_SIZE, &position) && position > 0)
        m_metrics.strikeoutThickness = toPixels(position);
    else
        m_metrics.strikeoutThickness = m_metrics.underlineThickness;
    if (hb_ot_metrics_get_position(m_font, HB_OT_METRICS_TAG_STRIKEOUT_OFFSET, &position) && position > 0)
        m_metrics.strikeoutPosition = toPixels(position);
    else
        m_metrics.strikeoutPosition = m_metrics.xHeight / 2;
}

}
