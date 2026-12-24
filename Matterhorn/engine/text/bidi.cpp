#include "text/bidi.h"

#include "text/utf16.h"

namespace mh::text {

namespace {

using BC = BidiClass;

constexpr u32 kNoMatch = 0xffffffffu;
constexpr u32 kMaxBracketDepth = 63;

MH_ALWAYS_INLINE bool isIsolateInitiator(BC value)
{
    return value == BC::LRI || value == BC::RLI || value == BC::FSI;
}

MH_ALWAYS_INLINE bool isStrongForBrackets(BC value)
{
    return value == BC::L || value == BC::R || value == BC::EN || value == BC::AN;
}

MH_ALWAYS_INLINE BC strongDirection(BC value)
{
    return value == BC::L ? BC::L : BC::R;
}

MH_ALWAYS_INLINE bool isNeutralOrIsolate(BC value)
{
    return value == BC::B || value == BC::S || value == BC::WS || value == BC::ON || value == BC::LRI || value == BC::RLI || value == BC::FSI || value == BC::PDI;
}

MH_ALWAYS_INLINE u32 canonicalBracket(u32 code)
{
    if (code == 0x2329)
        return 0x3008;
    if (code == 0x232a)
        return 0x3009;
    return code;
}

struct StackEntry {
    u8 level;
    BC override;
    bool isolate;
};

struct BracketOpen {
    u32 closing;
    u32 position;
};

struct BracketPair {
    u32 open;
    u32 close;
};

class Resolver {
public:
    Resolver(const BC* classes, const u32* codes, usize count, Arena& scratch, u8* levels)
        : m_classes(classes)
        , m_codes(codes)
        , m_count(count)
        , m_levels(levels)
    {
        m_types = static_cast<BC*>(scratch.allocate(count * sizeof(BC), alignof(BC)));
        m_match = static_cast<u32*>(scratch.allocate(count * sizeof(u32), alignof(u32)));
        m_order = static_cast<u32*>(scratch.allocate(count * sizeof(u32), alignof(u32)));
        m_sequence = static_cast<u32*>(scratch.allocate(count * sizeof(u32), alignof(u32)));
        m_runStart = static_cast<u32*>(scratch.allocate((count + 1) * sizeof(u32), alignof(u32)));
        m_runOf = static_cast<u32*>(scratch.allocate(count * sizeof(u32), alignof(u32)));
        m_rank = static_cast<u32*>(scratch.allocate(count * sizeof(u32), alignof(u32)));
        m_pairs = static_cast<BracketPair*>(scratch.allocate((count / 2 + 1) * sizeof(BracketPair), alignof(BracketPair)));
        m_explicit = static_cast<u8*>(scratch.allocate(count, 1));
        for (usize index = 0; index < count; ++index)
            m_types[index] = classes[index];
    }

    u8 run(BidiDirection direction)
    {
        u8 first = 0;
        usize start = 0;
        bool haveFirst = false;
        while (start < m_count) {
            usize end = start;
            while (end < m_count && m_classes[end] != BC::B)
                ++end;
            if (end < m_count)
                ++end;
            u8 level = paragraph(start, end, direction);
            if (!haveFirst) {
                first = level;
                haveFirst = true;
            }
            start = end;
        }
        return first;
    }

private:
    u8 paragraph(usize start, usize end, BidiDirection direction)
    {
        matchIsolates(start, end);
        u8 level;
        if (direction == BidiDirection::Auto)
            level = firstStrong(start, end) == BC::R ? 1 : 0;
        else
            level = direction == BidiDirection::Rtl ? 1 : 0;
        explicitLevels(start, end, level);
        for (usize index = start; index < end; ++index)
            m_levels[index] = m_explicit[index];
        buildRuns(start, end);
        for (u32 run = 0; run < m_runCount; ++run) {
            u32 first = m_order[m_runStart[run]];
            if (m_classes[first] == BC::PDI && m_match[first] != kNoMatch)
                continue;
            u32 length = collectSequence(run);
            resolveSequence(length, level);
        }
        u8 previous = level;
        for (usize index = start; index < end; ++index) {
            if (isBidiRemovedClass(m_classes[index]))
                m_levels[index] = previous;
            else
                previous = m_levels[index];
        }
        return level;
    }

    void matchIsolates(usize start, usize end)
    {
        u32 depth = 0;
        for (usize index = start; index < end; ++index) {
            m_match[index] = kNoMatch;
            BC value = m_classes[index];
            if (isIsolateInitiator(value)) {
                m_sequence[depth++] = static_cast<u32>(index);
            } else if (value == BC::PDI && depth) {
                u32 opener = m_sequence[--depth];
                m_match[opener] = static_cast<u32>(index);
                m_match[index] = opener;
            }
        }
    }

    BC firstStrong(usize start, usize end) const
    {
        usize index = start;
        while (index < end) {
            BC value = m_classes[index];
            if (value == BC::L)
                return BC::L;
            if (value == BC::R || value == BC::AL)
                return BC::R;
            if (isIsolateInitiator(value)) {
                if (m_match[index] == kNoMatch)
                    return BC::ON;
                index = m_match[index];
            }
            ++index;
        }
        return BC::ON;
    }

    void explicitLevels(usize start, usize end, u8 paragraphLevel)
    {
        StackEntry stack[kBidiMaxDepth + 2];
        u32 depth = 0;
        stack[depth++] = { paragraphLevel, BC::ON, false };
        u32 overflowIsolates = 0;
        u32 overflowEmbeddings = 0;
        u32 validIsolates = 0;
        for (usize index = start; index < end; ++index) {
            BC value = m_classes[index];
            const StackEntry& top = stack[depth - 1];
            switch (value) {
            case BC::RLE:
            case BC::LRE:
            case BC::RLO:
            case BC::LRO: {
                bool rtl = value == BC::RLE || value == BC::RLO;
                u8 next = rtl ? static_cast<u8>((top.level + 1) | 1) : static_cast<u8>((top.level + 2) & ~1);
                m_explicit[index] = top.level;
                if (next <= kBidiMaxDepth && !overflowIsolates && !overflowEmbeddings) {
                    BC override = value == BC::RLO ? BC::R : value == BC::LRO ? BC::L : BC::ON;
                    stack[depth++] = { next, override, false };
                } else if (!overflowIsolates) {
                    ++overflowEmbeddings;
                }
                break;
            }
            case BC::RLI:
            case BC::LRI:
            case BC::FSI: {
                m_explicit[index] = top.level;
                if (top.override != BC::ON)
                    m_types[index] = top.override;
                bool rtl = value == BC::RLI;
                if (value == BC::FSI)
                    rtl = firstStrong(index + 1, m_match[index] == kNoMatch ? end : m_match[index]) == BC::R;
                u8 next = rtl ? static_cast<u8>((top.level + 1) | 1) : static_cast<u8>((top.level + 2) & ~1);
                if (next <= kBidiMaxDepth && !overflowIsolates && !overflowEmbeddings) {
                    ++validIsolates;
                    stack[depth++] = { next, BC::ON, true };
                } else {
                    ++overflowIsolates;
                }
                break;
            }
            case BC::PDI:
                if (overflowIsolates) {
                    --overflowIsolates;
                } else if (validIsolates) {
                    overflowEmbeddings = 0;
                    while (!stack[depth - 1].isolate)
                        --depth;
                    --depth;
                    --validIsolates;
                }
                m_explicit[index] = stack[depth - 1].level;
                if (stack[depth - 1].override != BC::ON)
                    m_types[index] = stack[depth - 1].override;
                break;
            case BC::PDF:
                m_explicit[index] = top.level;
                if (overflowIsolates) {
                } else if (overflowEmbeddings) {
                    --overflowEmbeddings;
                } else if (!top.isolate && depth >= 2) {
                    --depth;
                }
                break;
            case BC::B:
                m_explicit[index] = paragraphLevel;
                break;
            case BC::BN:
                m_explicit[index] = top.level;
                break;
            default:
                m_explicit[index] = top.level;
                if (top.override != BC::ON)
                    m_types[index] = top.override;
                break;
            }
        }
    }

    void buildRuns(usize start, usize end)
    {
        u32 kept = 0;
        m_runCount = 0;
        for (usize index = start; index < end; ++index) {
            if (isBidiRemovedClass(m_classes[index]))
                continue;
            if (!kept || m_explicit[index] != m_explicit[m_order[kept - 1]])
                m_runStart[m_runCount++] = kept;
            m_rank[index] = kept;
            m_runOf[index] = m_runCount - 1;
            m_order[kept++] = static_cast<u32>(index);
        }
        m_runStart[m_runCount] = kept;
        m_kept = kept;
    }

    u32 collectSequence(u32 run)
    {
        u32 length = 0;
        while (true) {
            for (u32 position = m_runStart[run]; position < m_runStart[run + 1]; ++position)
                m_sequence[length++] = m_order[position];
            u32 last = m_sequence[length - 1];
            if (!isIsolateInitiator(m_classes[last]) || m_match[last] == kNoMatch)
                break;
            run = m_runOf[m_match[last]];
        }
        return length;
    }

    void resolveSequence(u32 length, u8 paragraphLevel)
    {
        u32* sequence = m_sequence;
        u32 first = sequence[0];
        u32 last = sequence[length - 1];
        u8 level = m_explicit[first];
        u8 before = m_rank[first] > 0 ? m_explicit[m_order[m_rank[first] - 1]] : paragraphLevel;
        u8 after = paragraphLevel;
        if (!isIsolateInitiator(m_classes[last]) && m_rank[last] + 1 < m_kept)
            after = m_explicit[m_order[m_rank[last] + 1]];
        BC sos = ((level > before ? level : before) & 1) ? BC::R : BC::L;
        BC eos = ((level > after ? level : after) & 1) ? BC::R : BC::L;
        BC embedding = (level & 1) ? BC::R : BC::L;
        BC* types = m_types;

        BC previous = sos;
        for (u32 index = 0; index < length; ++index) {
            BC& value = types[sequence[index]];
            if (value == BC::NSM)
                value = isIsolateInitiator(previous) || previous == BC::PDI ? BC::ON : previous;
            previous = value;
        }

        BC strong = sos;
        for (u32 index = 0; index < length; ++index) {
            BC& value = types[sequence[index]];
            if (value == BC::L || value == BC::R || value == BC::AL)
                strong = value;
            else if (value == BC::EN && strong == BC::AL)
                value = BC::AN;
        }
        for (u32 index = 0; index < length; ++index) {
            if (types[sequence[index]] == BC::AL)
                types[sequence[index]] = BC::R;
        }

        for (u32 index = 1; index + 1 < length; ++index) {
            BC value = types[sequence[index]];
            BC left = types[sequence[index - 1]];
            BC right = types[sequence[index + 1]];
            if (value == BC::ES && left == BC::EN && right == BC::EN)
                types[sequence[index]] = BC::EN;
            else if (value == BC::CS && left == right && (left == BC::EN || left == BC::AN))
                types[sequence[index]] = left;
        }

        for (u32 index = 0; index < length;) {
            if (types[sequence[index]] != BC::ET) {
                ++index;
                continue;
            }
            u32 runEnd = index;
            while (runEnd < length && types[sequence[runEnd]] == BC::ET)
                ++runEnd;
            bool number = (index > 0 && types[sequence[index - 1]] == BC::EN) || (runEnd < length && types[sequence[runEnd]] == BC::EN);
            if (number) {
                for (u32 position = index; position < runEnd; ++position)
                    types[sequence[position]] = BC::EN;
            }
            index = runEnd;
        }

        for (u32 index = 0; index < length; ++index) {
            BC& value = types[sequence[index]];
            if (value == BC::ES || value == BC::ET || value == BC::CS)
                value = BC::ON;
        }

        strong = sos;
        for (u32 index = 0; index < length; ++index) {
            BC& value = types[sequence[index]];
            if (value == BC::L || value == BC::R)
                strong = value;
            else if (value == BC::EN && strong == BC::L)
                value = BC::L;
        }

        resolveBrackets(length, sos, embedding);

        for (u32 index = 0; index < length;) {
            if (!isNeutralOrIsolate(types[sequence[index]])) {
                ++index;
                continue;
            }
            u32 runEnd = index;
            while (runEnd < length && isNeutralOrIsolate(types[sequence[runEnd]]))
                ++runEnd;
            BC leading = index == 0 ? sos : strongDirection(types[sequence[index - 1]]);
            BC trailing = runEnd == length ? eos : strongDirection(types[sequence[runEnd]]);
            BC resolved = leading == trailing ? leading : embedding;
            for (u32 position = index; position < runEnd; ++position)
                types[sequence[position]] = resolved;
            index = runEnd;
        }

        for (u32 index = 0; index < length; ++index) {
            u32 character = sequence[index];
            BC value = types[character];
            u8& resolved = m_levels[character];
            if (!(resolved & 1)) {
                if (value == BC::R)
                    resolved = static_cast<u8>(resolved + 1);
                else if (value == BC::AN || value == BC::EN)
                    resolved = static_cast<u8>(resolved + 2);
            } else if (value == BC::L || value == BC::EN || value == BC::AN) {
                resolved = static_cast<u8>(resolved + 1);
            }
        }
    }

    void resolveBrackets(u32 length, BC sos, BC embedding)
    {
        if (!m_codes)
            return;
        u32* sequence = m_sequence;
        BC* types = m_types;
        BracketOpen stack[kMaxBracketDepth];
        u32 depth = 0;
        u32 pairCount = 0;
        for (u32 index = 0; index < length; ++index) {
            u32 character = sequence[index];
            if (types[character] != BC::ON)
                continue;
            u32 code = m_codes[character];
            BracketType type = bracketType(code);
            if (type == BracketType::Open) {
                if (depth == kMaxBracketDepth) {
                    pairCount = 0;
                    break;
                }
                stack[depth++] = { canonicalBracket(pairedBracket(code)), index };
            } else if (type == BracketType::Close) {
                u32 closing = canonicalBracket(code);
                for (u32 entry = depth; entry > 0; --entry) {
                    if (stack[entry - 1].closing == closing) {
                        m_pairs[pairCount++] = { stack[entry - 1].position, index };
                        depth = entry - 1;
                        break;
                    }
                }
            }
        }
        if (!pairCount)
            return;
        for (u32 index = 1; index < pairCount; ++index) {
            BracketPair pair = m_pairs[index];
            u32 position = index;
            while (position > 0 && m_pairs[position - 1].open > pair.open) {
                m_pairs[position] = m_pairs[position - 1];
                --position;
            }
            m_pairs[position] = pair;
        }
        BC opposite = embedding == BC::L ? BC::R : BC::L;
        for (u32 index = 0; index < pairCount; ++index) {
            BracketPair pair = m_pairs[index];
            bool foundEmbedding = false;
            bool foundOpposite = false;
            for (u32 position = pair.open + 1; position < pair.close; ++position) {
                BC value = types[sequence[position]];
                if (!isStrongForBrackets(value))
                    continue;
                if (strongDirection(value) == embedding) {
                    foundEmbedding = true;
                    break;
                }
                foundOpposite = true;
            }
            BC resolved;
            if (foundEmbedding) {
                resolved = embedding;
            } else if (foundOpposite) {
                BC context = sos;
                for (u32 position = pair.open; position > 0; --position) {
                    BC value = types[sequence[position - 1]];
                    if (isStrongForBrackets(value)) {
                        context = strongDirection(value);
                        break;
                    }
                }
                resolved = context == opposite ? opposite : embedding;
            } else {
                continue;
            }
            setBracket(pair.open, resolved, length);
            setBracket(pair.close, resolved, length);
        }
    }

    void setBracket(u32 position, BC resolved, u32 length)
    {
        m_types[m_sequence[position]] = resolved;
        for (u32 next = position + 1; next < length && m_classes[m_sequence[next]] == BC::NSM; ++next)
            m_types[m_sequence[next]] = resolved;
    }

    const BC* m_classes;
    const u32* m_codes;
    usize m_count;
    u8* m_levels;
    BC* m_types;
    u32* m_match;
    u32* m_order;
    u32* m_sequence;
    u32* m_runStart;
    u32* m_runOf;
    u32* m_rank;
    BracketPair* m_pairs;
    u8* m_explicit;
    u32 m_runCount { 0 };
    u32 m_kept { 0 };
};

MH_ALWAYS_INLINE bool isLineTrailingClass(BC value)
{
    return value == BC::WS || isIsolateInitiator(value) || value == BC::PDI || isBidiRemovedClass(value);
}

template <typename ClassAt> void lineRules(ClassAt classAt, usize start, usize end, u8 paragraphLevel, u8* levels)
{
    bool trailing = true;
    for (usize index = end; index > start; --index) {
        BC value = classAt(index - 1);
        if (value == BC::S || value == BC::B) {
            levels[index - 1] = paragraphLevel;
            trailing = true;
        } else if (trailing && isLineTrailingClass(value)) {
            levels[index - 1] = paragraphLevel;
        } else {
            trailing = false;
        }
    }
}

}

u8 resolveBidiClasses(const BidiClass* classes, const u32* codes, usize count, BidiDirection direction, Arena& scratch, u8* levels)
{
    if (!count)
        return direction == BidiDirection::Rtl ? 1 : 0;
    Arena::Marker marker = scratch.mark();
    u8 level;
    {
        Resolver resolver(classes, codes, count, scratch, levels);
        level = resolver.run(direction);
    }
    scratch.rewind(marker);
    return level;
}

u8 resolveBidiLevels(const u16* text, usize length, BidiDirection direction, Arena& scratch, u8* levels)
{
    if (!length)
        return direction == BidiDirection::Rtl ? 1 : 0;
    Arena::Marker marker = scratch.mark();
    BC* classes = static_cast<BC*>(scratch.allocate(length * sizeof(BC), alignof(BC)));
    u32* codes = static_cast<u32*>(scratch.allocate(length * sizeof(u32), alignof(u32)));
    u8* pointLevels = static_cast<u8*>(scratch.allocate(length, 1));
    usize count = 0;
    usize position = 0;
    while (position < length) {
        u32 code = codePointAt(text, length, position, position);
        codes[count] = code;
        classes[count] = bidiClass(code);
        ++count;
    }
    u8 level;
    {
        Resolver resolver(classes, codes, count, scratch, pointLevels);
        level = resolver.run(direction);
    }
    usize point = 0;
    position = 0;
    while (position < length) {
        usize at = position;
        codePointAt(text, length, at, position);
        for (usize unit = at; unit < position; ++unit)
            levels[unit] = pointLevels[point];
        ++point;
    }
    scratch.rewind(marker);
    return level;
}

void applyBidiLineRules(const BidiClass* classes, usize start, usize end, u8 paragraphLevel, u8* levels)
{
    lineRules([classes](usize index) { return classes[index]; }, start, end, paragraphLevel, levels);
}

void applyBidiLineRules(const u16* text, usize start, usize end, u8 paragraphLevel, u8* levels)
{
    lineRules(
        [text, start, end](usize index) {
            u32 unit = text[index];
            if (isLeadSurrogate(unit) && index + 1 < end && isTrailSurrogate(text[index + 1]))
                return bidiClass(0x10000 + ((unit - 0xd800) << 10) + (text[index + 1] - 0xdc00u));
            if (isTrailSurrogate(unit) && index > start && isLeadSurrogate(text[index - 1]))
                return bidiClass(0x10000 + ((text[index - 1] - 0xd800u) << 10) + (unit - 0xdc00));
            return bidiClass(unit);
        },
        start, end, paragraphLevel, levels);
}

void reorderBidiLine(const u8* levels, usize count, u32* visualToLogical)
{
    u8 highest = 0;
    u8 lowestOdd = 0xff;
    for (usize index = 0; index < count; ++index) {
        visualToLogical[index] = static_cast<u32>(index);
        u8 level = levels[index];
        if (level > highest)
            highest = level;
        if ((level & 1) && level < lowestOdd)
            lowestOdd = level;
    }
    for (u32 level = highest; level >= lowestOdd && level > 0; --level) {
        usize index = 0;
        while (index < count) {
            if (levels[visualToLogical[index]] < level) {
                ++index;
                continue;
            }
            usize runEnd = index;
            while (runEnd < count && levels[visualToLogical[runEnd]] >= level)
                ++runEnd;
            for (usize low = index, high = runEnd - 1; low < high; ++low, --high) {
                u32 swapValue = visualToLogical[low];
                visualToLogical[low] = visualToLogical[high];
                visualToLogical[high] = swapValue;
            }
            index = runEnd;
        }
    }
}

bool hasRightToLeft(const u16* text, usize length)
{
    usize position = 0;
    while (position < length) {
        if (text[position] < 0x0590) {
            ++position;
            continue;
        }
        BC value = bidiClass(codePointAt(text, length, position, position));
        if (value == BC::R || value == BC::AL || value == BC::AN || value == BC::RLE || value == BC::RLO || value == BC::RLI || value == BC::FSI)
            return true;
    }
    return false;
}

}
