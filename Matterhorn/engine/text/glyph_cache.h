#pragma once

#include "base/hash_map.h"
#include "text/font.h"
#include "text/sfnt.h"

struct FT_LibraryRec_;
struct FT_FaceRec_;
struct FT_Outline_;

namespace mh::text {

struct GlyphBitmap {
    i16 left;
    i16 top;
    u16 width;
    u16 height;
    u8 format;
    const u8* pixels;
};

constexpr u8 kGlyphAlpha = 0;
constexpr u8 kGlyphColor = 1;
constexpr u32 kSubpixelSteps = 4;

class GlyphCache {
public:
    GlyphCache();
    ~GlyphCache();

    GlyphCache(const GlyphCache&) = delete;
    GlyphCache& operator=(const GlyphCache&) = delete;

    const GlyphBitmap* glyph(const RasterFont& font, u32 glyph, u32 subpixel, float scale, u32 strokeRadius = 0);
    const GlyphBitmap* glyph(const Font& font, u32 index, u32 subpixel, float scale, u32 strokeRadius = 0)
    {
        return glyph(font.rasterFont(), index, subpixel, scale, strokeRadius);
    }
    bool hasColors(const RasterFont& font);
    usize bytes() const { return m_bytes; }
    void clear();

    FT_LibraryRec_* library() const { return m_library; }
    FT_Outline_* outline(const RasterFont& font, u32 glyph);

private:
    struct Key {
        u32 font;
        u32 glyph;
        u32 scale;
        u32 strokeRadius;

        bool operator==(const Key& other) const { return font == other.font && glyph == other.glyph && scale == other.scale && strokeRadius == other.strokeRadius; }
    };

    struct KeyHash {
        static u32 hash(const Key& key) { return combineHash(combineHash(key.font, key.glyph), combineHash(key.scale, key.strokeRadius)); }
        static bool equal(const Key& a, const Key& b) { return a == b; }
    };

    struct Face {
        Ref<FontData> data;
        u32 index;
        FT_FaceRec_* ft;
        SfntFont tables;
        bool colored;
    };

    Face* faceEntry(const RasterFont& font);
    FT_FaceRec_* faceFor(const RasterFont& font);
    bool renderColor(const RasterFont& font, const Face& face, u32 glyph, float scale, GlyphBitmap& bitmap);
    u8* reservePixels(usize size);
    bool prepare(const RasterFont& font, FT_FaceRec_* face, float scale);

    FT_LibraryRec_* m_library { nullptr };
    HashMap<Key, GlyphBitmap, KeyHash, Pool::Font> m_glyphs;
    Vector<Face, Pool::Font> m_faces;
    usize m_bytes { 0 };
    u32 m_preparedFont { 0 };
    float m_preparedScale { 0 };
};

inline constexpr usize kGlyphCacheBudget = 2u << 20;

}
