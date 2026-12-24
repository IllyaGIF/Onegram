#pragma once

#include "base/hash_map.h"
#include "text/font_cascade.h"

struct hb_buffer_t;

namespace mh::text {

enum class TextOrientation : u8 { Sideways, Mixed, Upright };

struct ShapedGlyph {
    u32 glyph;
    u32 cluster;
    i32 advance;
    i32 offsetX;
    i32 offsetY;
};

struct ShapedRun {
    Ref<Font> font;
    u32 start;
    u32 end;
    u32 glyphStart;
    u32 glyphCount;
    Script script;
    bool rightToLeft;
    bool upright;
};

class ShapeResult {
public:
    void clear();

    Vector<ShapedGlyph, Pool::Layout> glyphs;
    Vector<ShapedRun, Pool::Layout> runs;
    i32 width { 0 };
};

class Shaper {
public:
    Shaper();
    ~Shaper();

    Shaper(const Shaper&) = delete;
    Shaper& operator=(const Shaper&) = delete;

    void shape(const u16* text, usize length, u32 start, u32 end, FontCascade& cascade, bool rightToLeft, ShapeResult& result, TextOrientation orientation = TextOrientation::Sideways);
    void clearCache();
    usize cacheBytes() const;

private:
    struct Segment {
        Font* font;
        u32 start;
        u32 end;
        Script script;
        bool upright;
    };

    struct WordEntry {
        u32 hash;
        u32 font;
        u32 description;
        u32 textOffset;
        u32 glyphOffset;
        u16 textLength;
        u16 glyphCount;
        u8 flags;
        u32 next;
    };

    void itemize(const u16* text, u32 start, u32 end, FontCascade& cascade, Vector<Segment, Pool::Layout>& segments, TextOrientation orientation);
    void shapeSegment(const u16* text, usize length, const Segment& segment, FontCascade& cascade, bool rightToLeft, ShapeResult& result);
    void shapeRange(const u16* text, usize length, u32 start, u32 end, Font& font, Script script, FontCascade& cascade, bool rightToLeft, Vector<ShapedGlyph, Pool::Layout>& glyphs, bool upright = false);
    void appendWord(const u16* text, usize length, u32 start, u32 end, Font& font, Script script, FontCascade& cascade, bool rightToLeft, Vector<ShapedGlyph, Pool::Layout>& glyphs);

    hb_buffer_t* m_buffer;
    HashMap<u32, u32, DefaultHash<u32>, Pool::Font> m_wordIndex;
    Vector<WordEntry, Pool::Font> m_words;
    Vector<u16, Pool::Font> m_wordText;
    Vector<ShapedGlyph, Pool::Font> m_wordGlyphs;
    Vector<ShapedGlyph, Pool::Layout> m_scratch;
    Vector<Segment, Pool::Layout> m_segments;
    Vector<u32, Pool::Layout> m_boundaries;
};

inline constexpr usize kWordCacheBudget = 512 * 1024;
inline constexpr u32 kMaxCachedWordLength = 64;

}
