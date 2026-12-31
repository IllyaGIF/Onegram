#include "text/space_effect.h"

#include <hb-ot.h>
#include <hb.h>

namespace mh::text {

namespace {

constexpr u16 kIgnoreBaseOrLigatureGlyphs = 0x0002 | 0x0004;
constexpr u16 kIgnoreMarks = 0x0008;
constexpr u16 kPairAdjustment = 2;
constexpr u16 kPositioningExtension = 9;
constexpr u16 kAdvanceOnly = 0x0004;
constexpr u32 kEndOfTextClass = 0;
constexpr u32 kOutOfBoundsClass = 1;
constexpr u16 kDontAdvance = 0x4000;

class FontTable {
public:
    FontTable(hb_face_t* face, hb_tag_t tag)
        : m_blob(hb_face_reference_table(face, tag))
        , m_bytes(reinterpret_cast<const u8*>(hb_blob_get_data(m_blob, &m_size)))
    {
    }
    ~FontTable() { hb_blob_destroy(m_blob); }

    FontTable(const FontTable&) = delete;
    FontTable& operator=(const FontTable&) = delete;

    bool isEmpty() const { return !m_size; }
    bool isDamaged() const { return m_damaged; }

    u16 half(u64 offset)
    {
        if (offset + 2 > m_size) {
            m_damaged = true;
            return 0;
        }
        return static_cast<u16>(m_bytes[offset] << 8 | m_bytes[offset + 1]);
    }

    u32 word(u64 offset) { return static_cast<u32>(half(offset)) << 16 | half(offset + 2); }

private:
    hb_blob_t* m_blob;
    unsigned m_size { 0 };
    const u8* m_bytes;
    bool m_damaged { false };
};

bool lookupHasGlyph(hb_face_t* face, hb_tag_t table, unsigned lookup, u32 glyph)
{
    hb_set_t* sets[4];
    for (hb_set_t*& set : sets)
        set = hb_set_create();
    hb_ot_layout_lookup_collect_glyphs(face, table, lookup, sets[0], sets[1], sets[2], sets[3]);
    bool found = false;
    for (hb_set_t* set : sets) {
        found |= hb_set_has(set, glyph);
        hb_set_destroy(set);
    }
    return found;
}

bool adjustsFirstAdvanceOnly(FontTable& positioning, u64 lookup)
{
    const u16 type = positioning.half(lookup);
    const u16 count = positioning.half(lookup + 4);
    if ((positioning.half(lookup + 2) & ~kIgnoreMarks) || (type != kPairAdjustment && type != kPositioningExtension))
        return false;
    for (u32 index = 0; index < count; ++index) {
        u64 subtable = lookup + positioning.half(lookup + 6 + 2 * index);
        if (type == kPositioningExtension) {
            if (positioning.half(subtable + 2) != kPairAdjustment)
                return false;
            subtable += positioning.word(subtable + 4);
        }
        if (positioning.half(subtable + 4) != kAdvanceOnly || positioning.half(subtable + 6))
            return false;
    }
    return !positioning.isDamaged();
}

u32 glyphClass(FontTable& table, u64 lookup, u32 glyph, u32 glyphCount)
{
    const u16 format = table.half(lookup);
    if (format == 0)
        return glyph < glyphCount ? table.half(lookup + 2 + 2 * glyph) : kOutOfBoundsClass;
    if (format == 8) {
        const u32 first = table.half(lookup + 2);
        const u32 count = table.half(lookup + 4);
        return glyph >= first && glyph < first + count ? table.half(lookup + 6 + 2 * (glyph - first)) : kOutOfBoundsClass;
    }
    const u32 size = table.half(lookup + 2);
    const u32 count = table.half(lookup + 4);
    for (u32 index = 0; index < count && !table.isDamaged(); ++index) {
        const u64 unit = lookup + 12 + static_cast<u64>(index) * size;
        const u32 last = table.half(unit);
        if (format == 6) {
            if (last == glyph)
                return table.half(unit + 2);
            continue;
        }
        const u32 first = table.half(unit + 2);
        if (last == 0xffff || glyph < first || glyph > last)
            continue;
        return format == 2 ? table.half(unit + 4) : table.half(lookup + table.half(unit + 4) + 2 * (glyph - first));
    }
    return kOutOfBoundsClass;
}

class StateMachine {
public:
    StateMachine(FontTable& table, u64 start, u32 entrySize)
        : m_table(table)
        , m_start(start)
        , m_entrySize(entrySize)
        , m_classCount(table.word(start))
        , m_states(start + table.word(start + 8))
        , m_entries(start + table.word(start + 12))
    {
    }

    bool endsAtGlyph(u32 glyph, u32 glyphCount)
    {
        const u32 glyphClassValue = glyphClass(m_table, m_start + m_table.word(m_start + 4), glyph, glyphCount);
        if (m_classCount <= glyphClassValue || m_entries <= m_states)
            return false;
        for (u32 value = 0; value < m_classCount && !m_table.isDamaged(); ++value) {
            if (!sameEntry(entry(0, value), entry(1, value), 0))
                return false;
        }
        if (m_table.half(entry(0, glyphClassValue)) > 1 || m_table.half(entry(0, glyphClassValue) + 2))
            return false;
        const u64 stateCount = (m_entries - m_states) / (2 * static_cast<u64>(m_classCount));
        for (u64 state = 0; state < stateCount && !m_table.isDamaged(); ++state) {
            const u64 atGlyph = entry(state, glyphClassValue);
            if (m_table.half(atGlyph) > 1 || !sameEntry(atGlyph, entry(state, kEndOfTextClass), kDontAdvance))
                return false;
        }
        return !m_table.isDamaged();
    }

private:
    u64 entry(u64 state, u32 value)
    {
        return m_entries + static_cast<u64>(m_entrySize) * m_table.half(m_states + 2 * (state * m_classCount + value));
    }

    bool sameEntry(u64 first, u64 second, u16 ignoredFlags)
    {
        if (first == second)
            return true;
        if (!ignoredFlags && m_table.half(first) != m_table.half(second))
            return false;
        if ((m_table.half(first + 2) ^ m_table.half(second + 2)) & static_cast<u16>(~ignoredFlags))
            return false;
        for (u32 offset = 4; offset < m_entrySize; offset += 2) {
            if (m_table.half(first + offset) != m_table.half(second + offset))
                return false;
        }
        return true;
    }

    FontTable& m_table;
    u64 m_start;
    u32 m_entrySize;
    u32 m_classCount;
    u64 m_states;
    u64 m_entries;
};

bool extendedMorphingEndsAtGlyph(hb_face_t* face, u32 glyph)
{
    constexpr u32 kEntrySizes[] = { 4, 8, 6, 0, 0, 8 };
    constexpr u32 kNoncontextual = 4;
    constexpr u32 kChainHeader = 16;
    constexpr u32 kFeatureSize = 12;
    constexpr u32 kSubtableHeader = 12;
    FontTable table(face, HB_TAG('m', 'o', 'r', 'x'));
    if (table.isEmpty())
        return true;
    const u32 glyphCount = hb_face_get_glyph_count(face);
    const u32 chains = table.word(4);
    u64 chain = 8;
    for (u32 index = 0; index < chains; ++index) {
        u64 subtable = chain + kChainHeader + static_cast<u64>(kFeatureSize) * table.word(chain + 8);
        const u32 count = table.word(chain + 12);
        for (u32 step = 0; step < count; ++step) {
            const u32 type = table.half(subtable + 6) & 0xff;
            const u32 entrySize = type < 6 ? kEntrySizes[type] : 0;
            if (table.isDamaged() || (!entrySize && type != kNoncontextual))
                return false;
            if (entrySize && !StateMachine(table, subtable + kSubtableHeader, entrySize).endsAtGlyph(glyph, glyphCount))
                return false;
            const u32 length = table.word(subtable);
            if (length < kSubtableHeader)
                return false;
            subtable += length;
        }
        const u32 length = table.word(chain + 4);
        if (length < kChainHeader)
            return false;
        chain += length;
    }
    return !table.isDamaged();
}

bool hasTable(hb_face_t* face, hb_tag_t tag)
{
    return !FontTable(face, tag).isEmpty();
}

}

SpaceEffect spaceEffectOf(hb_face_t* face, u32 spaceGlyph)
{
    bool affected = false;
    bool substituted = false;
    bool separable = true;
    const hb_tag_t tables[] = { HB_OT_TAG_GSUB, HB_OT_TAG_GPOS };
    for (hb_tag_t table : tables) {
        const unsigned count = hb_ot_layout_table_get_lookup_count(face, table);
        FontTable layout(face, table);
        const u32 list = layout.isEmpty() ? 0 : layout.half(8);
        for (unsigned index = 0; index < count; ++index) {
            const u32 lookup = list + layout.half(list + 2 + 2 * index);
            if (layout.half(lookup + 2) & kIgnoreBaseOrLigatureGlyphs)
                separable = false;
            if (!lookupHasGlyph(face, table, index, spaceGlyph))
                continue;
            affected = true;
            if (table == HB_OT_TAG_GSUB)
                substituted = true;
            else if (separable)
                separable = adjustsFirstAdvanceOnly(layout, lookup);
        }
    }
    if (!affected)
        return SpaceEffect::None;
    if (substituted || !separable || hasTable(face, HB_TAG('m', 'o', 'r', 't')) || hasTable(face, HB_TAG('k', 'e', 'r', 'x'))
        || !extendedMorphingEndsAtGlyph(face, spaceGlyph))
        return SpaceEffect::Shaping;
    return SpaceEffect::Kerning;
}

}
