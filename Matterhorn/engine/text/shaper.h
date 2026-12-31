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
    static constexpr u32 kNoWord = ~0u;
    static constexpr i16 kUnknownKerning = -0x8000;

    struct Segment {
        Font* font;
        u32 start;
        u32 end;
        Script script;
        bool upright;
    };

    enum class WordStorage : u8 {
        Sequential,
        Clustered,
        Full,
    };

    struct WordStyle {
        u32 font;
        u32 description;
        u8 flags;
    };

    struct WordEntry {
        u32 hash;
        u32 textOffset;
        u32 glyphOffset;
        u32 next;
        u16 textLength;
        u16 glyphCount;
        u16 style;
        i16 kerningBeforeSpace;
        i16 kerningAfterSpace;
        WordStorage storage;
        bool narrow;
    };

    struct SequentialGlyph {
        u16 glyph;
        i16 advance;
    };

    struct ClusteredGlyph {
        u16 glyph;
        u16 cluster;
        i16 advance;
    };

    struct WordKey {
        u32 hash;
        WordStyle style;
    };

    struct Word {
        u32 start;
        u32 end;
        u32 entry;
        WordKey key;
    };

    struct SpaceKerning {
        u32 font;
        u32 description;
        Script script;
        bool usable;
        ShapedGlyph space;
        HashMap<u32, i32, DefaultHash<u32>, Pool::Font> before;
        HashMap<u32, i32, DefaultHash<u32>, Pool::Font> after;
    };

    void itemize(const u16* text, u32 start, u32 end, FontCascade& cascade, Vector<Segment, Pool::Layout>& segments, TextOrientation orientation);
    void shapeSegment(const u16* text, usize length, const Segment& segment, FontCascade& cascade, bool rightToLeft, ShapeResult& result);
    void shapeRange(const u16* text, usize length, u32 start, u32 end, Font& font, Script script, FontCascade& cascade, bool rightToLeft, Vector<ShapedGlyph, Pool::Layout>& glyphs, bool upright = false);
    void appendWord(const u16* text, u32 start, u32 end, Font& font, Script script, FontCascade& cascade, u32 description, bool rightToLeft, Vector<ShapedGlyph, Pool::Layout>& glyphs);
    static WordKey wordKey(const u16* text, u32 length, u32 font, u32 description, Script script, bool rightToLeft);
    bool matchesWord(const WordEntry& word, const u16* text, u32 length, const WordKey& key) const;
    u32 findWord(const u16* text, u32 length, const WordKey& key) const;
    usize wordStyle(const WordStyle& style) const;
    u32 addWord(const u16* text, u32 length, const WordKey& key, const ShapedGlyph* glyphs, usize count);
    void appendCachedWord(u32 entry, u32 start, Vector<ShapedGlyph, Pool::Layout>& glyphs) const;
    SpaceKerning& spaceKerning(Font& font, Script script, FontCascade& cascade, u32 description);
    const i32* kerningBeforeSpace(SpaceKerning& kerning, const Segment& segment, FontCascade& cascade, const u16* text, u32 length, u32 glyph, i32 advance);
    const i32* kerningAfterSpace(SpaceKerning& kerning, const Segment& segment, FontCascade& cascade, const u16* text, u32 length, u32 glyph);
    bool shapeMissingWords(const u16* text, const Segment& segment, FontCascade& cascade, SpaceKerning& kerning);
    bool appendKernedWords(const u16* text, usize length, const Segment& segment, FontCascade& cascade, u32 description, Vector<ShapedGlyph, Pool::Layout>& glyphs);
    void appendSegment(const u16* text, usize length, const Segment& segment, FontCascade& cascade, u32 description, SpaceEffect spaceEffect, bool rightToLeft, Vector<ShapedGlyph, Pool::Layout>& glyphs);
    bool exceedsWordBudget(usize words, usize units) const;
    void clearWords();

    hb_buffer_t* m_buffer;
    HashMap<u32, u32, DefaultHash<u32>, Pool::Font> m_wordIndex;
    Vector<WordEntry, Pool::Font> m_words;
    u32 m_wordGeneration { 0 };
    Vector<WordStyle, Pool::Font> m_wordStyles;
    Vector<u8, Pool::Font> m_narrowText;
    Vector<u16, Pool::Font> m_wideText;
    Vector<ShapedGlyph, Pool::Font> m_wordGlyphs;
    Vector<SequentialGlyph, Pool::Font> m_sequentialGlyphs;
    Vector<ClusteredGlyph, Pool::Font> m_clusteredGlyphs;
    Vector<SpaceKerning, Pool::Font> m_spaceKerning;
    usize m_kerningPairs { 0 };
    Vector<Word, Pool::Layout> m_segmentWords;
    Vector<u32, Pool::Layout> m_missing;
    Vector<u16, Pool::Layout> m_batchText;
    Vector<u16, Pool::Layout> m_pairText;
    Vector<ShapedGlyph, Pool::Layout> m_pair;
    Vector<ShapedGlyph, Pool::Layout> m_scratch;
    Vector<Segment, Pool::Layout> m_segments;
    Vector<u32, Pool::Layout> m_boundaries;
};

inline constexpr usize kWordCacheBudget = 2 * 1024 * 1024;
inline constexpr usize kMaxSpaceKernings = 32;
inline constexpr usize kMaxSpaceKerningPairs = 4096;
inline constexpr u32 kMaxCachedWordLength = 64;
inline constexpr u32 kMaxCachedSegmentLength = 4096;
inline constexpr u32 kMaxKernedSegmentLength = 16384;

}
