#include "text/shaper.h"

#include "base/hash.h"
#include "text/segmentation.h"
#include "text/utf16.h"
#include "text/vertical_orientation.h"

#include <hb.h>
#include <string.h>

namespace mh::text {

namespace {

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
    m_wordIndex.clear();
    m_words.clear();
    m_wordText.clear();
    m_wordGlyphs.clear();
}

usize Shaper::cacheBytes() const
{
    return m_words.size() * sizeof(WordEntry) + m_wordText.size() * sizeof(u16) + m_wordGlyphs.size() * sizeof(ShapedGlyph);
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
            current = resolved;
            for (u32 entry = 0; entry < depth; ++entry) {
                if (brackets[entry].script == Script::Zyyy)
                    brackets[entry].script = resolved;
            }
        }
        const bool upright = orientation == TextOrientation::Upright || (orientation == TextOrientation::Mixed && verticalUpright(base));
        Font* font = cascade.fontForCluster(codes, count, isEmojiCluster(codes, count, base));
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
    u32 position = start;
    while (position < end) {
        usize next;
        u32 code = codePointAt(text, end, position, next);
        if (breaker.boundaryBefore(code) && position > start) {
            finish(position);
            clusterStart = position;
            count = 0;
        }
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

void Shaper::appendWord(const u16* text, usize length, u32 start, u32 end, Font& font, Script script, FontCascade& cascade, bool rightToLeft, Vector<ShapedGlyph, Pool::Layout>& glyphs)
{
    u32 wordLength = end - start;
    u32 description = cascade.description().hash();
    u8 flags = static_cast<u8>((static_cast<u32>(script) << 1) | (rightToLeft ? 1 : 0));
    u32 hash = hashBytes(text + start, wordLength * sizeof(u16), combineHash(combineHash(font.id(), description), flags));
    u32* first = m_wordIndex.find(hash);
    if (first) {
        for (u32 entry = *first; entry != ~0u; entry = m_words[entry].next) {
            const WordEntry& word = m_words[entry];
            if (word.hash != hash || word.font != font.id() || word.description != description || word.flags != flags || word.textLength != wordLength || memcmp(m_wordText.data() + word.textOffset, text + start, wordLength * sizeof(u16)))
                continue;
            ShapedGlyph* destination = glyphs.appendUninitialized(word.glyphCount);
            const ShapedGlyph* source = m_wordGlyphs.data() + word.glyphOffset;
            for (u32 index = 0; index < word.glyphCount; ++index) {
                destination[index] = source[index];
                destination[index].cluster += start;
            }
            return;
        }
    }
    m_scratch.clear();
    shapeRange(text + start, wordLength, 0, wordLength, font, script, cascade, rightToLeft, m_scratch);
    ShapedGlyph* destination = glyphs.appendUninitialized(m_scratch.size());
    for (usize index = 0; index < m_scratch.size(); ++index) {
        destination[index] = m_scratch[index];
        destination[index].cluster += start;
    }
    if (m_scratch.size() > 0xffff)
        return;
    if (cacheBytes() + m_scratch.size() * sizeof(ShapedGlyph) + wordLength * sizeof(u16) + sizeof(WordEntry) > kWordCacheBudget) {
        clearCache();
        first = nullptr;
    }
    u32 index = static_cast<u32>(m_words.size());
    WordEntry& word = m_words.emplace();
    word.hash = hash;
    word.font = font.id();
    word.description = description;
    word.textOffset = static_cast<u32>(m_wordText.size());
    word.glyphOffset = static_cast<u32>(m_wordGlyphs.size());
    word.textLength = static_cast<u16>(wordLength);
    word.glyphCount = static_cast<u16>(m_scratch.size());
    word.flags = flags;
    word.next = first ? *first : ~0u;
    m_wordText.append(text + start, wordLength);
    m_wordGlyphs.append(m_scratch.data(), m_scratch.size());
    m_wordIndex.set(hash, index);
}

void Shaper::shapeSegment(const u16* text, usize length, const Segment& segment, FontCascade& cascade, bool rightToLeft, ShapeResult& result)
{
    Font& font = *segment.font;
    u32 glyphStart = static_cast<u32>(result.glyphs.size());
    if (segment.upright || font.face().spaceSensitive()) {
        shapeRange(text, length, segment.start, segment.end, font, segment.script, cascade, rightToLeft, result.glyphs, segment.upright);
        if (segment.upright && rightToLeft) {
            u32 end = result.glyphs.size();
            for (u32 a = glyphStart, b = end; a < b && a < --b; ++a)
                swap(result.glyphs[a], result.glyphs[b]);
            for (u32 begin = glyphStart; begin < end;) {
                u32 finish = begin + 1;
                while (finish < end && result.glyphs[begin].cluster == result.glyphs[finish].cluster)
                    ++finish;
                for (u32 a = begin, b = finish; a < b && a < --b; ++a)
                    swap(result.glyphs[a], result.glyphs[b]);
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
                shapeRange(text, length, pieceStart, pieceEnd, font, segment.script, cascade, rightToLeft, result.glyphs);
            else
                appendWord(text, length, pieceStart, pieceEnd, font, segment.script, cascade, rightToLeft, result.glyphs);
        }
    }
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
    itemize(text, start, end, cascade, m_segments, orientation);
    usize count = m_segments.size();
    for (usize step = 0; step < count; ++step) {
        const Segment& segment = m_segments[rightToLeft ? count - 1 - step : step];
        if (segment.font)
            shapeSegment(text, length, segment, cascade, rightToLeft, result);
    }
}

}
