#include "text/shaper.h"

#include "base/hash.h"
#include "text/segmentation.h"
#include "text/utf16.h"
#include "text/vertical_orientation.h"

#include <hb-ot.h>
#include <hb.h>
#include <string.h>

namespace mh::text {

namespace {

constexpr hb_codepoint_t kInvisibleGlyph = 0xffff;
constexpr u32 kMaxClusterCodes = 32;
constexpr u32 kMaxBracketDepth = 32;

hb_script_t harfBuzzScript(Script script)
{
    const char* tag = scriptTag(script);
    return hb_script_from_string(tag, 4);
}

bool hasCodePoint(const u32* codes, u32 count, u32 value)
{
    for (u32 index = 0; index < count; ++index) {
        if (codes[index] == value)
            return true;
    }
    return false;
}

bool isEmojiCluster(const u32* codes, u32 count, u32 base)
{
    if (hasCodePoint(codes, count, 0xfe0e))
        return false;
    if (hasCodePoint(codes, count, 0xfe0f))
        return isEmoji(base);
    if (isEmojiPresentation(base))
        return true;
    return count > 1 && isExtendedPictographic(base) && (hasCodePoint(codes, count, 0x200d) || (codes[1] >= 0x1f3fb && codes[1] <= 0x1f3ff));
}

MH_ALWAYS_INLINE bool isPlainAscii(u16 unit)
{
    return unit >= ' ' && unit < 0x7f;
}

bool shapesWithoutContext(const u16* text, u32 start, u32 end, Script script)
{
    return end - start <= kMaxCachedSegmentLength && isPlainAscii(text[start])
        && (script == Script::Zyyy || script == Script::Latn || script == Script::Grek || script == Script::Cyrl);
}

bool standsAlone(u16 unit)
{
    return isPlainAscii(unit) || (unit >= 0xa0 && unit < 0x300 && unit != 0xad) || (unit >= 0x370 && unit < 0x483) || (unit >= 0x48a && unit < 0x530)
        || (unit >= 0x2010 && unit < 0x2028) || (unit >= 0x2030 && unit < 0x205f) || (unit >= 0x20a0 && unit < 0x20c0) || unit == 0x2122;
}

bool separatesAtSpaces(const u16* text, u32 start, u32 end, Script script)
{
    if (script != Script::Zyyy && script != Script::Latn && script != Script::Grek && script != Script::Cyrl)
        return false;
    for (u32 position = start; position < end; ++position) {
        if (!standsAlone(text[position]))
            return false;
    }
    return true;
}

MH_ALWAYS_INLINE bool isAsciiLetter(u32 code)
{
    return (code | 0x20) - 'a' < 26;
}

u32 asciiLettersEnd(const u16* text, u32 start, u32 end)
{
    u32 position = start;
    while (position < end && isAsciiLetter(text[position]))
        ++position;
    return position < end && position > start && !isPlainAscii(text[position]) ? position - 1 : position;
}

bool isMarkGlyph(const Font& font, u32 glyph)
{
    return hb_ot_layout_get_glyph_class(font.face().harfBuzzFace(), glyph) == HB_OT_LAYOUT_GLYPH_CLASS_MARK;
}

MH_ALWAYS_INLINE bool isAsciiBracket(u32 code)
{
    return code == '(' || code == ')' || code == '[' || code == ']' || code == '{' || code == '}';
}

u32 canonicalBracket(u32 code)
{
    if (code == 0x2329)
        return 0x3008;
    if (code == 0x232a)
        return 0x3009;
    return code;
}

}

void ShapeResult::clear()
{
    glyphs.clear();
    runs.clear();
    width = 0;
}

Shaper::Shaper()
    : m_buffer(hb_buffer_create())
{
}

Shaper::~Shaper()
{
    hb_buffer_destroy(m_buffer);
}

void Shaper::clearCache()
{
    clearWords();
    m_spaceKerning.clear();
    m_kerningPairs = 0;
}

void Shaper::clearWords()
{
    m_wordIndex.clear();
    m_words.clear();
    m_wordStyles.clear();
    m_narrowText.clear();
    m_wideText.clear();
    m_wordGlyphs.clear();
    m_sequentialGlyphs.clear();
    m_clusteredGlyphs.clear();
    ++m_wordGeneration;
}

bool Shaper::exceedsWordBudget(usize words, usize units) const
{
    return cacheBytes() + words * sizeof(WordEntry) + units * (sizeof(ClusteredGlyph) + sizeof(u16)) > kWordCacheBudget;
}

usize Shaper::cacheBytes() const
{
    return m_words.size() * sizeof(WordEntry) + m_wordStyles.size() * sizeof(WordStyle) + m_narrowText.size() + m_wideText.size() * sizeof(u16)
        + m_wordGlyphs.size() * sizeof(ShapedGlyph) + m_sequentialGlyphs.size() * sizeof(SequentialGlyph)
        + m_clusteredGlyphs.size() * sizeof(ClusteredGlyph) + m_spaceKerning.size() * sizeof(SpaceKerning) + m_kerningPairs * (sizeof(u32) + sizeof(i32));
}

void Shaper::itemize(const u16* text, u32 start, u32 end, FontCascade& cascade, Vector<Segment, Pool::Layout>& segments, TextOrientation orientation)
{
    segments.clear();
    GraphemeBreaker breaker;
    u32 codes[kMaxClusterCodes];
    u32 count = 0;
    u32 clusterStart = start;
    Script current = Script::Zyyy;
    struct Bracket {
        u32 closing;
        Script script;
    };
    Bracket brackets[kMaxBracketDepth];
    u32 depth = 0;
    const auto append = [&](Font* font, Script resolved, bool upright, u32 clusterEnd) {
        if (!segments.isEmpty()) {
            Segment& last = segments[segments.size() - 1];
            if (last.upright == upright && last.font == font && (last.script == resolved || resolved == Script::Zyyy || last.script == Script::Zyyy)) {
                last.end = clusterEnd;
                if (last.script == Script::Zyyy)
                    last.script = resolved;
                return;
            }
        }
        segments.push({ font, clusterStart, clusterEnd, resolved, upright });
    };
    const auto enterScript = [&](Script resolved) {
        current = resolved;
        for (u32 entry = 0; entry < depth; ++entry) {
            if (brackets[entry].script == Script::Zyyy)
                brackets[entry].script = resolved;
        }
    };
    auto finish = [&](u32 clusterEnd) {
        u32 base = codes[0];
        for (u32 index = 0; index < count; ++index) {
            if (!isDefaultIgnorable(codes[index])) {
                base = codes[index];
                break;
            }
        }
        Script resolved = script(base);
        if (resolved == Script::Zyyy || resolved == Script::Zinh) {
            resolved = current;
            BracketType type = bracketType(base);
            if (type == BracketType::Open) {
                if (depth < kMaxBracketDepth)
                    brackets[depth++] = { canonicalBracket(pairedBracket(base)), current };
            } else if (type == BracketType::Close) {
                u32 closing = canonicalBracket(base);
                for (u32 entry = depth; entry > 0; --entry) {
                    if (brackets[entry - 1].closing == closing) {
                        if (brackets[entry - 1].script != Script::Zyyy)
                            resolved = brackets[entry - 1].script;
                        depth = entry - 1;
                        break;
                    }
                }
            }
        } else {
            enterScript(resolved);
        }
        const bool upright = orientation == TextOrientation::Upright || (orientation == TextOrientation::Mixed && verticalUpright(base));
        Font* font = cascade.fontForCluster(codes, count, isEmojiCluster(codes, count, base));
        append(font, resolved, upright, clusterEnd);
    };
    Font* const leading = orientation == TextOrientation::Sideways ? cascade.leadingFont() : nullptr;
    u32 position = start;
    while (position < end) {
        if (leading && isPlainAscii(text[position]) && (position + 1 == end || isPlainAscii(text[position + 1]))
            && (!count || isPlainAscii(text[position - 1]))) {
            if (count)
                finish(position);
            clusterStart = position;
            const u32 lettersEnd = asciiLettersEnd(text, position, end);
            if (lettersEnd > position && leading->face().coversAsciiLetters()) {
                enterScript(Script::Latn);
                position = lettersEnd;
                append(leading, Script::Latn, false, position);
                count = 0;
                breaker.reset();
                continue;
            }
            codes[0] = text[position++];
            if (isAsciiBracket(codes[0]) || !leading->face().coversAscii(codes[0])) {
                count = 1;
                finish(position);
            } else {
                if (isAsciiLetter(codes[0]))
                    enterScript(Script::Latn);
                append(leading, current, false, position);
            }
            count = 0;
            breaker.reset();
            continue;
        }
        usize next;
        u32 code = codePointAt(text, end, position, next);
        if (breaker.boundaryBefore(code) && count) {
            finish(position);
            count = 0;
        }
        if (!count)
            clusterStart = position;
        if (count < kMaxClusterCodes)
            codes[count++] = code;
        position = static_cast<u32>(next);
    }
    if (count)
        finish(end);
}

void Shaper::shapeRange(const u16* text, usize length, u32 start, u32 end, Font& font, Script script, FontCascade& cascade, bool rightToLeft, Vector<ShapedGlyph, Pool::Layout>& glyphs, bool upright)
{
    hb_buffer_clear_contents(m_buffer);
    hb_buffer_add_utf16(m_buffer, text, static_cast<int>(length), start, static_cast<int>(end - start));
    hb_buffer_set_direction(m_buffer, upright ? HB_DIRECTION_TTB : rightToLeft ? HB_DIRECTION_RTL : HB_DIRECTION_LTR);
    hb_buffer_set_script(m_buffer, harfBuzzScript(script));
    const FontDescription& description = cascade.description();
    if (description.language[0])
        hb_buffer_set_language(m_buffer, hb_language_from_string(description.language, -1));
    unsigned flags = HB_BUFFER_FLAG_DEFAULT;
    if (start == 0)
        flags |= HB_BUFFER_FLAG_BOT;
    if (end == length)
        flags |= HB_BUFFER_FLAG_EOT;
    hb_buffer_set_flags(m_buffer, static_cast<hb_buffer_flags_t>(flags));
    hb_buffer_set_invisible_glyph(m_buffer, kInvisibleGlyph);
    hb_feature_t features[kMaxFeatures];
    for (u32 index = 0; index < description.featureCount; ++index)
        features[index] = { description.features[index].tag, description.features[index].value, HB_FEATURE_GLOBAL_START, HB_FEATURE_GLOBAL_END };
    hb_shape(font.harfBuzzFont(), m_buffer, features, description.featureCount);
    unsigned count = 0;
    const hb_glyph_info_t* infos = hb_buffer_get_glyph_infos(m_buffer, &count);
    const hb_glyph_position_t* positions = hb_buffer_get_glyph_positions(m_buffer, &count);
    ShapedGlyph* destination = glyphs.appendUninitialized(count);
    for (unsigned index = 0; index < count; ++index)
        destination[index] = { infos[index].codepoint, infos[index].cluster, upright ? -positions[index].y_advance : positions[index].x_advance,
            positions[index].x_offset, positions[index].y_offset };
}

bool Shaper::matchesWord(const WordEntry& word, const u16* text, u32 length, const WordKey& key) const
{
    if (word.hash != key.hash || word.textLength != length)
        return false;
    const WordStyle& style = m_wordStyles[word.style];
    if (style.font != key.style.font || style.description != key.style.description || style.flags != key.style.flags)
        return false;
    if (!word.narrow)
        return !memcmp(m_wideText.data() + word.textOffset, text, length * sizeof(u16));
    const u8* stored = m_narrowText.data() + word.textOffset;
    for (u32 index = 0; index < length; ++index) {
        if (stored[index] != text[index])
            return false;
    }
    return true;
}

usize Shaper::wordStyle(const WordStyle& style) const
{
    usize index = m_wordStyles.size();
    while (index && (m_wordStyles[index - 1].font != style.font || m_wordStyles[index - 1].description != style.description || m_wordStyles[index - 1].flags != style.flags))
        --index;
    return index ? index - 1 : m_wordStyles.size();
}

u32 Shaper::findWord(const u16* text, u32 length, const WordKey& key) const
{
    const u32* first = m_wordIndex.find(key.hash);
    for (u32 entry = first ? *first : kNoWord; entry != kNoWord; entry = m_words[entry].next) {
        if (matchesWord(m_words[entry], text, length, key))
            return entry;
    }
    return kNoWord;
}

u32 Shaper::addWord(const u16* text, u32 length, const WordKey& key, const ShapedGlyph* glyphs, usize count)
{
    if (count > 0xffff || length > 0xffff)
        return kNoWord;
    WordStorage storage = count == length ? WordStorage::Sequential : WordStorage::Clustered;
    for (usize index = 0; index < count && storage != WordStorage::Full; ++index) {
        const ShapedGlyph& glyph = glyphs[index];
        if (glyph.glyph > 0xffff || glyph.advance < -0x8000 || glyph.advance > 0x7fff || glyph.offsetX || glyph.offsetY)
            storage = WordStorage::Full;
        else if (glyph.cluster != index)
            storage = WordStorage::Clustered;
    }
    bool narrow = true;
    for (u32 index = 0; index < length && narrow; ++index)
        narrow = text[index] <= 0xff;
    const usize glyphBytes = count * (storage == WordStorage::Sequential ? sizeof(SequentialGlyph) : storage == WordStorage::Clustered ? sizeof(ClusteredGlyph) : sizeof(ShapedGlyph));
    if (cacheBytes() + glyphBytes + length * (narrow ? sizeof(u8) : sizeof(u16)) + sizeof(WordEntry) + sizeof(WordStyle) > kWordCacheBudget)
        clearWords();
    usize style = wordStyle(key.style);
    if (style > 0xffff) {
        clearWords();
        style = 0;
    }
    if (style == m_wordStyles.size())
        m_wordStyles.push(key.style);
    const u32* first = m_wordIndex.find(key.hash);
    const u32 index = static_cast<u32>(m_words.size());
    WordEntry& word = m_words.emplace();
    word.hash = key.hash;
    word.textOffset = static_cast<u32>(narrow ? m_narrowText.size() : m_wideText.size());
    word.textLength = static_cast<u16>(length);
    word.glyphCount = static_cast<u16>(count);
    word.style = static_cast<u16>(style);
    word.kerningBeforeSpace = kUnknownKerning;
    word.kerningAfterSpace = kUnknownKerning;
    word.storage = storage;
    word.narrow = narrow;
    word.next = first ? *first : kNoWord;
    if (narrow) {
        u8* destination = m_narrowText.appendUninitialized(length);
        for (u32 position = 0; position < length; ++position)
            destination[position] = static_cast<u8>(text[position]);
    } else {
        m_wideText.append(text, length);
    }
    switch (storage) {
    case WordStorage::Sequential: {
        word.glyphOffset = static_cast<u32>(m_sequentialGlyphs.size());
        SequentialGlyph* destination = m_sequentialGlyphs.appendUninitialized(count);
        for (usize position = 0; position < count; ++position)
            destination[position] = { static_cast<u16>(glyphs[position].glyph), static_cast<i16>(glyphs[position].advance) };
        break;
    }
    case WordStorage::Clustered: {
        word.glyphOffset = static_cast<u32>(m_clusteredGlyphs.size());
        ClusteredGlyph* destination = m_clusteredGlyphs.appendUninitialized(count);
        for (usize position = 0; position < count; ++position)
            destination[position] = { static_cast<u16>(glyphs[position].glyph), static_cast<u16>(glyphs[position].cluster), static_cast<i16>(glyphs[position].advance) };
        break;
    }
    case WordStorage::Full:
        word.glyphOffset = static_cast<u32>(m_wordGlyphs.size());
        m_wordGlyphs.append(glyphs, count);
        break;
    }
    m_wordIndex.set(key.hash, index);
    return index;
}

void Shaper::appendCachedWord(u32 entry, u32 start, Vector<ShapedGlyph, Pool::Layout>& glyphs) const
{
    const WordEntry& word = m_words[entry];
    ShapedGlyph* destination = glyphs.appendUninitialized(word.glyphCount);
    if (word.storage == WordStorage::Sequential) {
        const SequentialGlyph* source = m_sequentialGlyphs.data() + word.glyphOffset;
        for (u32 index = 0; index < word.glyphCount; ++index)
            destination[index] = { source[index].glyph, start + index, source[index].advance, 0, 0 };
        return;
    }
    if (word.storage == WordStorage::Clustered) {
        const ClusteredGlyph* source = m_clusteredGlyphs.data() + word.glyphOffset;
        for (u32 index = 0; index < word.glyphCount; ++index)
            destination[index] = { source[index].glyph, source[index].cluster + start, source[index].advance, 0, 0 };
        return;
    }
    const ShapedGlyph* source = m_wordGlyphs.data() + word.glyphOffset;
    for (u32 index = 0; index < word.glyphCount; ++index) {
        destination[index] = source[index];
        destination[index].cluster += start;
    }
}

Shaper::WordKey Shaper::wordKey(const u16* text, u32 length, u32 font, u32 description, Script script, bool rightToLeft)
{
    const u8 flags = static_cast<u8>((static_cast<u32>(script) << 1) | (rightToLeft ? 1 : 0));
    return { hashBytes(text, length * sizeof(u16), combineHash(combineHash(font, description), flags)), { font, description, flags } };
}

void Shaper::appendWord(const u16* text, u32 start, u32 end, Font& font, Script script, FontCascade& cascade, u32 description, bool rightToLeft, Vector<ShapedGlyph, Pool::Layout>& glyphs)
{
    const u32 length = end - start;
    const WordKey key = wordKey(text + start, length, font.id(), description, script, rightToLeft);
    const u32 known = findWord(text + start, length, key);
    if (known != kNoWord) {
        appendCachedWord(known, start, glyphs);
        return;
    }
    m_scratch.clear();
    shapeRange(text + start, length, 0, length, font, script, cascade, rightToLeft, m_scratch);
    ShapedGlyph* destination = glyphs.appendUninitialized(m_scratch.size());
    for (usize index = 0; index < m_scratch.size(); ++index) {
        destination[index] = m_scratch[index];
        destination[index].cluster += start;
    }
    addWord(text + start, length, key, m_scratch.data(), m_scratch.size());
}

Shaper::SpaceKerning& Shaper::spaceKerning(Font& font, Script script, FontCascade& cascade, u32 description)
{
    if (m_kerningPairs >= kMaxSpaceKerningPairs) {
        m_spaceKerning.clear();
        m_kerningPairs = 0;
    }
    for (SpaceKerning& known : m_spaceKerning) {
        if (known.font == font.id() && known.description == description && known.script == script)
            return known;
    }
    if (m_spaceKerning.size() >= kMaxSpaceKernings) {
        m_spaceKerning.clear();
        m_kerningPairs = 0;
    }
    const u16 space = ' ';
    m_scratch.clear();
    shapeRange(&space, 1, 0, 1, font, script, cascade, false, m_scratch);
    SpaceKerning& added = m_spaceKerning.emplace();
    added.font = font.id();
    added.description = description;
    added.script = script;
    added.usable = m_scratch.size() == 1;
    if (added.usable)
        added.space = m_scratch[0];
    return added;
}

const i32* Shaper::kerningBeforeSpace(SpaceKerning& kerning, const Segment& segment, FontCascade& cascade, const u16* text, u32 length, u32 glyph, i32 advance)
{
    if (const i32* known = kerning.before.find(glyph))
        return known;
    Font& font = *segment.font;
    if (isMarkGlyph(font, glyph))
        return nullptr;
    m_pairText.clear();
    m_pairText.append(text, length);
    m_pairText.push(' ');
    m_pair.clear();
    shapeRange(m_pairText.data(), length + 1, 0, length + 1, font, segment.script, cascade, false, m_pair);
    kerning.before.set(glyph, m_pair.size() > 1 ? m_pair[m_pair.size() - 2].advance - advance : 0);
    ++m_kerningPairs;
    return kerning.before.find(glyph);
}

const i32* Shaper::kerningAfterSpace(SpaceKerning& kerning, const Segment& segment, FontCascade& cascade, const u16* text, u32 length, u32 glyph)
{
    if (const i32* known = kerning.after.find(glyph))
        return known;
    Font& font = *segment.font;
    if (isMarkGlyph(font, glyph))
        return nullptr;
    m_pairText.clear();
    m_pairText.push(' ');
    m_pairText.append(text, length);
    m_pair.clear();
    shapeRange(m_pairText.data(), length + 1, 0, length + 1, font, segment.script, cascade, false, m_pair);
    kerning.after.set(glyph, m_pair.isEmpty() ? 0 : m_pair[0].advance - kerning.space.advance);
    ++m_kerningPairs;
    return kerning.after.find(glyph);
}

bool Shaper::shapeMissingWords(const u16* text, const Segment& segment, FontCascade& cascade, SpaceKerning& kerning)
{
    if (m_missing.isEmpty())
        return true;
    Font& font = *segment.font;
    m_batchText.clear();
    for (u32 missing : m_missing) {
        const Word& word = m_segmentWords[missing];
        if (!m_batchText.isEmpty())
            m_batchText.push(' ');
        m_batchText.append(text + word.start, word.end - word.start);
    }
    const u32 length = static_cast<u32>(m_batchText.size());
    m_scratch.clear();
    shapeRange(m_batchText.data(), length, 0, length, font, segment.script, cascade, false, m_scratch);
    u32 wordStart = 0;
    usize glyph = 0;
    for (u32 missing : m_missing) {
        Word& word = m_segmentWords[missing];
        const u32 wordLength = word.end - word.start;
        const usize firstGlyph = glyph;
        for (; glyph < m_scratch.size() && m_scratch[glyph].cluster < wordStart + wordLength; ++glyph)
            m_scratch[glyph].cluster -= wordStart;
        const u16* characters = m_batchText.data() + wordStart;
        word.entry = findWord(characters, wordLength, word.key);
        if (word.entry == kNoWord) {
            if (wordStart + wordLength < length && glyph > firstGlyph) {
                ShapedGlyph& last = m_scratch[glyph - 1];
                const i32* known = kerning.before.find(last.glyph);
                if (!known) {
                    m_pair.clear();
                    shapeRange(characters, wordLength, 0, wordLength, font, segment.script, cascade, false, m_pair);
                    if (m_pair.isEmpty())
                        return false;
                    known = kerningBeforeSpace(kerning, segment, cascade, characters, wordLength, last.glyph, m_pair.last().advance);
                }
                if (!known)
                    return false;
                last.advance -= *known;
            }
            word.entry = addWord(characters, wordLength, word.key, m_scratch.data() + firstGlyph, glyph - firstGlyph);
            if (word.entry == kNoWord)
                return false;
        }
        wordStart += wordLength + 1;
        ++glyph;
    }
    return true;
}

bool Shaper::appendKernedWords(const u16* text, usize length, const Segment& segment, FontCascade& cascade, u32 description, Vector<ShapedGlyph, Pool::Layout>& glyphs)
{
    const u32 units = segment.end - segment.start;
    if (units > kMaxKernedSegmentLength)
        return false;
    Font& font = *segment.font;
    SpaceKerning& kerning = spaceKerning(font, segment.script, cascade, description);
    if (!kerning.usable)
        return false;
    m_segmentWords.clear();
    m_missing.clear();
    usize missingUnits = 0;
    for (u32 position = segment.start; position < segment.end;) {
        if (text[position] == ' ') {
            ++position;
            continue;
        }
        Word word { position, position + 1, kNoWord, {} };
        while (word.end < segment.end && text[word.end] != ' ')
            ++word.end;
        position = word.end;
        const u32 wordLength = word.end - word.start;
        if (wordLength <= kMaxCachedWordLength) {
            word.key = wordKey(text + word.start, wordLength, font.id(), description, segment.script, false);
            word.entry = findWord(text + word.start, wordLength, word.key);
            if (word.entry == kNoWord) {
                m_missing.push(static_cast<u32>(m_segmentWords.size()));
                missingUnits += wordLength;
            }
        }
        m_segmentWords.push(word);
    }
    if (!m_missing.isEmpty() && exceedsWordBudget(m_missing.size(), missingUnits)) {
        clearWords();
        m_missing.clear();
        for (usize index = 0; index < m_segmentWords.size(); ++index) {
            Word& word = m_segmentWords[index];
            word.entry = kNoWord;
            if (word.end - word.start <= kMaxCachedWordLength)
                m_missing.push(static_cast<u32>(index));
        }
    }
    const u32 generation = m_wordGeneration;
    if (!shapeMissingWords(text, segment, cascade, kerning) || generation != m_wordGeneration)
        return false;
    const usize firstGlyph = glyphs.size();
    const auto abandon = [&] {
        glyphs.resize(firstGlyph);
        return false;
    };
    const auto remember = [](i16& kerning, i32 value) {
        if (value > kUnknownKerning && value <= 0x7fff)
            kerning = static_cast<i16>(value);
    };
    u32 pieceStart = segment.start;
    u32 pieceEntry = kNoWord;
    usize nextWord = 0;
    for (u32 position = segment.start; position < segment.end;) {
        const bool followsPiece = glyphs.size() > firstGlyph;
        if (text[position] == ' ') {
            if (followsPiece) {
                ShapedGlyph& previous = glyphs.last();
                if (pieceEntry != kNoWord && m_words[pieceEntry].kerningBeforeSpace != kUnknownKerning) {
                    previous.advance += m_words[pieceEntry].kerningBeforeSpace;
                } else {
                    const i32* known = kerningBeforeSpace(kerning, segment, cascade, text + pieceStart, position - pieceStart, previous.glyph, previous.advance);
                    if (!known)
                        return abandon();
                    previous.advance += *known;
                    if (pieceEntry != kNoWord)
                        remember(m_words[pieceEntry].kerningBeforeSpace, *known);
                }
            }
            ShapedGlyph space = kerning.space;
            space.cluster = position;
            glyphs.push(space);
            pieceStart = position++;
            pieceEntry = kNoWord;
            continue;
        }
        const Word& word = m_segmentWords[nextWord++];
        const usize wordGlyph = glyphs.size();
        if (word.entry == kNoWord)
            shapeRange(text, length, word.start, word.end, font, segment.script, cascade, false, glyphs);
        else
            appendCachedWord(word.entry, word.start, glyphs);
        if (followsPiece && glyphs.size() > wordGlyph) {
            if (word.entry != kNoWord && m_words[word.entry].kerningAfterSpace != kUnknownKerning) {
                glyphs[wordGlyph - 1].advance += m_words[word.entry].kerningAfterSpace;
            } else {
                const i32* known = kerningAfterSpace(kerning, segment, cascade, text + word.start, word.end - word.start, glyphs[wordGlyph].glyph);
                if (!known)
                    return abandon();
                glyphs[wordGlyph - 1].advance += *known;
                if (word.entry != kNoWord)
                    remember(m_words[word.entry].kerningAfterSpace, *known);
            }
        }
        pieceStart = word.start;
        pieceEntry = word.entry;
        position = word.end;
    }
    return true;
}

void Shaper::appendSegment(const u16* text, usize length, const Segment& segment, FontCascade& cascade, u32 description, SpaceEffect spaceEffect, bool rightToLeft, Vector<ShapedGlyph, Pool::Layout>& glyphs)
{
    Font& font = *segment.font;
    const u32 glyphStart = static_cast<u32>(glyphs.size());
    if (!segment.upright && spaceEffect != SpaceEffect::None && shapesWithoutContext(text, segment.start, segment.end, segment.script)) {
        appendWord(text, segment.start, segment.end, font, segment.script, cascade, description, rightToLeft, glyphs);
    } else if (spaceEffect != SpaceEffect::None) {
        shapeRange(text, length, segment.start, segment.end, font, segment.script, cascade, rightToLeft, glyphs, segment.upright);
        if (segment.upright && rightToLeft) {
            u32 end = glyphs.size();
            for (u32 a = glyphStart, b = end; a < b && a < --b; ++a)
                swap(glyphs[a], glyphs[b]);
            for (u32 begin = glyphStart; begin < end;) {
                u32 finish = begin + 1;
                while (finish < end && glyphs[begin].cluster == glyphs[finish].cluster)
                    ++finish;
                for (u32 a = begin, b = finish; a < b && a < --b; ++a)
                    swap(glyphs[a], glyphs[b]);
                begin = finish;
            }
        }
    } else {
        m_boundaries.clear();
        m_boundaries.push(segment.start);
        for (u32 position = segment.start + 1; position < segment.end; ++position) {
            if (text[position] == ' ' || text[position - 1] == ' ')
                m_boundaries.push(position);
        }
        m_boundaries.push(segment.end);
        u32 pieces = static_cast<u32>(m_boundaries.size()) - 1;
        for (u32 step = 0; step < pieces; ++step) {
            u32 piece = rightToLeft ? pieces - 1 - step : step;
            u32 pieceStart = m_boundaries[piece];
            u32 pieceEnd = m_boundaries[piece + 1];
            if (pieceEnd - pieceStart > kMaxCachedWordLength)
                shapeRange(text, length, pieceStart, pieceEnd, font, segment.script, cascade, rightToLeft, glyphs);
            else
                appendWord(text, pieceStart, pieceEnd, font, segment.script, cascade, description, rightToLeft, glyphs);
        }
    }
}

void Shaper::shapeSegment(const u16* text, usize length, const Segment& segment, FontCascade& cascade, bool rightToLeft, ShapeResult& result)
{
    Font& font = *segment.font;
    u32 glyphStart = static_cast<u32>(result.glyphs.size());
    const u32 description = cascade.description().hash();
    const SpaceEffect spaceEffect = segment.upright ? SpaceEffect::Shaping : font.face().spaceEffect();
    const bool kerned = spaceEffect == SpaceEffect::Kerning && !rightToLeft && separatesAtSpaces(text, segment.start, segment.end, segment.script)
        && appendKernedWords(text, length, segment, cascade, description, result.glyphs);
    if (!kerned)
        appendSegment(text, length, segment, cascade, description, spaceEffect, rightToLeft, result.glyphs);
    u32 glyphCount = static_cast<u32>(result.glyphs.size()) - glyphStart;
    for (u32 index = glyphStart; index < glyphStart + glyphCount; ++index)
        result.width += result.glyphs[index].advance;
    result.runs.push({ Ref<Font>::retain(&font), segment.start, segment.end, glyphStart, glyphCount, segment.script, rightToLeft, segment.upright });
}

void Shaper::shape(const u16* text, usize length, u32 start, u32 end, FontCascade& cascade, bool rightToLeft, ShapeResult& result, TextOrientation orientation)
{
    result.clear();
    if (start >= end)
        return;
    result.glyphs.reserve(end - start);
    itemize(text, start, end, cascade, m_segments, orientation);
    usize count = m_segments.size();
    for (usize step = 0; step < count; ++step) {
        const Segment& segment = m_segments[rightToLeft ? count - 1 - step : step];
        if (segment.font)
            shapeSegment(text, length, segment, cascade, rightToLeft, result);
    }
}

}
