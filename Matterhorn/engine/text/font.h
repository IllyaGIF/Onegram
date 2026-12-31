#pragma once

#include "base/ref.h"
#include "base/vector.h"
#include "platform/file.h"
#include "text/sfnt.h"
#include "text/space_effect.h"

struct hb_face_t;
struct hb_font_t;

namespace mh::text {

struct FontData {
    AtomicRefCount refCount { 1 };
    const u8* bytes { nullptr };
    usize size { 0 };
    platform::MappedFile mapping;
    Vector<u8, Pool::Font> storage;

    static Ref<FontData> mapFile(const char* path);
    static Ref<FontData> fromWeb(Vector<u8, Pool::Font>& bytes);
    static Ref<FontData> adopt(Vector<u8, Pool::Font>& bytes);
    static void destroy(FontData* data);
};

enum class FontSlope : u8 {
    Normal,
    Italic,
    Oblique,
};

struct FontTraits {
    float weightMin;
    float weightMax;
    float weightDefault;
    float stretchMin;
    float stretchMax;
    float stretchDefault;
    float slopeMin;
    float slopeMax;
    u8 flags;
};

struct FontRequest {
    float weight { 400 };
    float stretch { 100 };
    FontSlope slope { FontSlope::Normal };
    float obliqueAngle { 14 };
};

struct FontVariation {
    u32 tag;
    float value;
};

class FontFace {
public:
    static Ref<FontFace> create(Ref<FontData> data, u32 index);
    static void destroy(FontFace* face);

    u32 refCount { 1 };

    const FontTraits& traits() const { return m_traits; }
    const FaceMetrics& metrics() const { return m_metrics; }
    const FontData& data() const { return *m_data; }
    u32 index() const { return m_index; }
    hb_face_t* harfBuzzFace() const { return m_face; }
    u32 glyphFor(u32 code) const;
    bool covers(u32 code) const { return glyphFor(code) != 0; }
    SpaceEffect spaceEffect() const;
    bool coversAscii(u32 code) const
    {
        if (!m_asciiCoverageKnown)
            loadAsciiCoverage();
        return m_asciiCoverage[code >> 5] & (1u << (code & 31));
    }

    bool coversAsciiLetters() const
    {
        constexpr u32 kLetters = 0x07fffffe;
        if (!m_asciiCoverageKnown)
            loadAsciiCoverage();
        return (m_asciiCoverage[2] & m_asciiCoverage[3] & kLetters) == kLetters;
    }

    FontFace() = default;
    ~FontFace();

private:
    void loadAsciiCoverage() const;
    friend class Font;
    Ref<FontData> m_data;
    u32 m_index { 0 };
    FontTraits m_traits {};
    FaceMetrics m_metrics {};
    hb_face_t* m_face { nullptr };
    hb_font_t* m_coverage { nullptr };
    mutable SpaceEffect m_spaceEffect { SpaceEffect::None };
    mutable bool m_spaceEffectKnown { false };
    mutable u32 m_asciiCoverage[4] {};
    mutable bool m_asciiCoverageKnown { false };
};

struct FontMetrics {
    i32 roundedAscent;
    i32 roundedDescent;
    i32 lineSpacing;
    float ascent;
    float descent;
    float lineGap;
    float xHeight;
    float capHeight;
    float zeroAdvance;
    float averageAdvance;
    float maximumAdvance;
    float ideographicAdvance;
    float spaceAdvance;
    float underlinePosition;
    float underlineThickness;
    float strikeoutPosition;
    float strikeoutThickness;
};

constexpr u8 kSyntheticBold = 1;
constexpr u8 kSyntheticOblique = 2;

struct RasterFont {
    AtomicRefCount refCount { 1 };
    Ref<FontData> data;
    u32 faceIndex;
    u32 id;
    float size;
    u8 synthesis;
    bool variable;
    u32 coordinateCount;
    i32 coordinates[16];

    static void destroy(RasterFont* font);
};

class Font {
public:
    static Ref<Font> create(Ref<FontFace> face, float size, const FontRequest& request, u8 synthesis, const FontVariation* variations, u32 variationCount);
    static void destroy(Font* font);

    u32 refCount { 1 };

    u32 id() const { return m_id; }
    FontFace& face() const { return *m_face; }
    float size() const { return m_size; }
    u8 synthesis() const { return m_synthesis; }
    const FontMetrics& metrics() const { return m_metrics; }
    hb_font_t* harfBuzzFont() const { return m_font; }
    u32 glyphFor(u32 code) const { return m_face->glyphFor(code); }
    float glyphAdvance(u32 glyph) const;
    RasterFont& rasterFont() const;

    Font() = default;
    ~Font();

private:
    void computeMetrics();

    Ref<FontFace> m_face;
    mutable Ref<RasterFont> m_rasterFont;
    hb_font_t* m_font { nullptr };
    u32 m_id { 0 };
    float m_size { 0 };
    u8 m_synthesis { 0 };
    FontMetrics m_metrics {};
};

inline constexpr i32 kFontScale = 64;

}
