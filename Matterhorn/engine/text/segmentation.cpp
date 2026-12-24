#include "text/segmentation.h"

#include "text/utf16.h"

namespace mh::text {

namespace {

MH_ALWAYS_INLINE bool isControlBreak(GraphemeBreak value)
{
    return value == GraphemeBreak::CN || value == GraphemeBreak::CR || value == GraphemeBreak::LF;
}

MH_ALWAYS_INLINE bool isLineSeparatorBreak(WordBreak value)
{
    return value == WordBreak::NL || value == WordBreak::CR || value == WordBreak::LF;
}

MH_ALWAYS_INLINE bool isIgnorableWordBreak(WordBreak value)
{
    return value == WordBreak::Extend || value == WordBreak::FO || value == WordBreak::ZWJ;
}

MH_ALWAYS_INLINE bool isLetterWordBreak(WordBreak value)
{
    return value == WordBreak::LE || value == WordBreak::HL;
}

MH_ALWAYS_INLINE bool isMidLetterWordBreak(WordBreak value)
{
    return value == WordBreak::ML || value == WordBreak::MB || value == WordBreak::SQ;
}

MH_ALWAYS_INLINE bool isMidNumberWordBreak(WordBreak value)
{
    return value == WordBreak::MN || value == WordBreak::MB || value == WordBreak::SQ;
}

usize alignToCodePoint(const u16* text, usize length, usize offset)
{
    if (offset >= length)
        return length;
    return isCodePointBoundary(text, length, offset) ? offset : offset - 1;
}

usize graphemeRestart(const u16* text, usize length, usize offset)
{
    usize position = offset;
    while (position > 0) {
        usize previous;
        u32 before = codePointBefore(text, position, previous);
        if (position < length) {
            usize after;
            u32 code = codePointAt(text, length, position, after);
            GraphemeBreak beforeClass = graphemeBreak(before);
            u32 properties = unicodeProperties(code);
            GraphemeBreak current = static_cast<GraphemeBreak>((properties >> 11) & 15);
            if (!(beforeClass == GraphemeBreak::CR && current == GraphemeBreak::LF)) {
                if (isControlBreak(beforeClass) || isControlBreak(current))
                    return position;
                bool plain = current == GraphemeBreak::XX && !((properties >> 23) & 1) && static_cast<ConjunctBreak>((properties >> 26) & 3) != ConjunctBreak::Consonant;
                if (plain && beforeClass != GraphemeBreak::PP)
                    return position;
            }
        }
        position = previous;
    }
    return 0;
}

usize wordRestart(const u16* text, usize length, usize offset)
{
    usize position = offset;
    while (position > 0) {
        usize previous;
        u32 before = codePointBefore(text, position, previous);
        if (position < length) {
            usize after;
            u32 code = codePointAt(text, length, position, after);
            WordBreak beforeClass = wordBreak(before);
            WordBreak current = wordBreak(code);
            if (!(beforeClass == WordBreak::CR && current == WordBreak::LF)) {
                if (isLineSeparatorBreak(beforeClass) || isLineSeparatorBreak(current))
                    return position;
                if (current == WordBreak::XX && !isExtendedPictographic(code))
                    return position;
                if (beforeClass == WordBreak::WSegSpace && current != WordBreak::WSegSpace && !isIgnorableWordBreak(current))
                    return position;
            }
        }
        position = previous;
    }
    return 0;
}

}

bool GraphemeBreaker::boundaryBefore(u32 code)
{
    u32 properties = unicodeProperties(code);
    GraphemeBreak current = static_cast<GraphemeBreak>((properties >> 11) & 15);
    bool pictographic = (properties >> 23) & 1;
    ConjunctBreak conjunct = static_cast<ConjunctBreak>((properties >> 26) & 3);
    GraphemeBreak previous = m_previous;
    bool boundary;
    if (!m_started)
        boundary = true;
    else if (previous == GraphemeBreak::CR && current == GraphemeBreak::LF)
        boundary = false;
    else if (isControlBreak(previous) || isControlBreak(current))
        boundary = true;
    else if (previous == GraphemeBreak::L && (current == GraphemeBreak::L || current == GraphemeBreak::V || current == GraphemeBreak::LV || current == GraphemeBreak::LVT))
        boundary = false;
    else if ((previous == GraphemeBreak::LV || previous == GraphemeBreak::V) && (current == GraphemeBreak::V || current == GraphemeBreak::T))
        boundary = false;
    else if ((previous == GraphemeBreak::LVT || previous == GraphemeBreak::T) && current == GraphemeBreak::T)
        boundary = false;
    else if (current == GraphemeBreak::EX || current == GraphemeBreak::ZWJ || current == GraphemeBreak::SM || previous == GraphemeBreak::PP)
        boundary = false;
    else if (m_conjunct && conjunct == ConjunctBreak::Consonant)
        boundary = false;
    else if (m_emoji == 2 && pictographic)
        boundary = false;
    else
        boundary = !(previous == GraphemeBreak::RI && current == GraphemeBreak::RI && m_regionalOdd);

    if (pictographic)
        m_emoji = 1;
    else if (m_emoji == 1 && current == GraphemeBreak::ZWJ)
        m_emoji = 2;
    else if (m_emoji != 1 || current != GraphemeBreak::EX)
        m_emoji = 0;
    m_conjunct = conjunct == ConjunctBreak::Linker || (m_conjunct && conjunct == ConjunctBreak::Extend);
    m_regionalOdd = current == GraphemeBreak::RI && !(previous == GraphemeBreak::RI && m_regionalOdd);
    m_previous = current;
    m_started = true;
    return boundary;
}

WordBreaker::WordBreaker(const u16* text, usize length, usize start)
    : m_text(text)
    , m_length(length)
    , m_position(start)
{
}

u32 WordBreaker::nextSignificant(usize position) const
{
    while (position < m_length) {
        usize after;
        WordBreak value = wordBreak(codePointAt(m_text, m_length, position, after));
        if (!isIgnorableWordBreak(value))
            return static_cast<u32>(value);
        position = after;
    }
    return static_cast<u32>(WordBreak::Count);
}

bool WordBreaker::next(usize& boundary)
{
    while (m_position < m_length) {
        usize at = m_position;
        u32 code = codePointAt(m_text, m_length, at, m_position);
        WordBreak current = wordBreak(code);
        WordBreak previous = m_previous;
        WordBreak beforePrevious = m_beforePrevious;
        bool hadPrevious = m_hasPrevious;
        bool result = false;
        if (hadPrevious) {
            WordBreak raw = m_previousRaw;
            if (raw == WordBreak::CR && current == WordBreak::LF)
                result = false;
            else if (isLineSeparatorBreak(raw) || isLineSeparatorBreak(current))
                result = true;
            else if (raw == WordBreak::ZWJ && isExtendedPictographic(code))
                result = false;
            else if (raw == WordBreak::WSegSpace && current == WordBreak::WSegSpace)
                result = false;
            else if (isIgnorableWordBreak(current))
                result = false;
            else {
                bool previousLetter = isLetterWordBreak(previous);
                bool currentLetter = isLetterWordBreak(current);
                if (previousLetter && currentLetter)
                    result = false;
                else if (previousLetter && isMidLetterWordBreak(current) && isLetterWordBreak(static_cast<WordBreak>(nextSignificant(m_position))))
                    result = false;
                else if (isLetterWordBreak(beforePrevious) && isMidLetterWordBreak(previous) && currentLetter)
                    result = false;
                else if (previous == WordBreak::HL && current == WordBreak::SQ)
                    result = false;
                else if (previous == WordBreak::HL && current == WordBreak::DQ && nextSignificant(m_position) == static_cast<u32>(WordBreak::HL))
                    result = false;
                else if (beforePrevious == WordBreak::HL && previous == WordBreak::DQ && current == WordBreak::HL)
                    result = false;
                else if ((previous == WordBreak::NU || previousLetter) && (current == WordBreak::NU || currentLetter))
                    result = false;
                else if (beforePrevious == WordBreak::NU && isMidNumberWordBreak(previous) && current == WordBreak::NU)
                    result = false;
                else if (previous == WordBreak::NU && isMidNumberWordBreak(current) && nextSignificant(m_position) == static_cast<u32>(WordBreak::NU))
                    result = false;
                else if (previous == WordBreak::KA && current == WordBreak::KA)
                    result = false;
                else if ((previousLetter || previous == WordBreak::NU || previous == WordBreak::KA || previous == WordBreak::EX) && current == WordBreak::EX)
                    result = false;
                else if (previous == WordBreak::EX && (currentLetter || current == WordBreak::NU || current == WordBreak::KA))
                    result = false;
                else
                    result = !(previous == WordBreak::RI && current == WordBreak::RI && m_regionalOdd);
            }
        }
        m_previousRaw = current;
        if (!(hadPrevious && isIgnorableWordBreak(current) && !isLineSeparatorBreak(previous))) {
            m_regionalOdd = current == WordBreak::RI && !(previous == WordBreak::RI && m_regionalOdd);
            m_beforePrevious = previous;
            m_previous = current;
            m_hasPrevious = true;
        }
        if (result) {
            boundary = at;
            return true;
        }
    }
    if (m_hasPrevious) {
        m_hasPrevious = false;
        boundary = m_length;
        return true;
    }
    return false;
}

usize nextGraphemeBoundary(const u16* text, usize length, usize offset)
{
    if (offset >= length)
        return length;
    offset = alignToCodePoint(text, length, offset);
    usize position = graphemeRestart(text, length, offset);
    GraphemeBreaker breaker;
    while (position < length) {
        usize at = position;
        u32 code = codePointAt(text, length, at, position);
        if (breaker.boundaryBefore(code) && at > offset)
            return at;
    }
    return length;
}

usize previousGraphemeBoundary(const u16* text, usize length, usize offset)
{
    if (offset == 0)
        return 0;
    if (offset > length)
        offset = length;
    offset = alignToCodePoint(text, length, offset);
    usize before;
    codePointBefore(text, offset, before);
    usize position = graphemeRestart(text, length, before);
    usize last = position;
    GraphemeBreaker breaker;
    while (position < offset) {
        usize at = position;
        u32 code = codePointAt(text, length, at, position);
        if (breaker.boundaryBefore(code))
            last = at;
    }
    return last;
}

usize nextWordBoundary(const u16* text, usize length, usize offset)
{
    if (offset >= length)
        return length;
    offset = alignToCodePoint(text, length, offset);
    WordBreaker breaker(text, length, wordRestart(text, length, offset));
    usize boundary;
    while (breaker.next(boundary)) {
        if (boundary > offset)
            return boundary;
    }
    return length;
}

usize previousWordBoundary(const u16* text, usize length, usize offset)
{
    if (offset == 0)
        return 0;
    if (offset > length)
        offset = length;
    offset = alignToCodePoint(text, length, offset);
    usize before;
    codePointBefore(text, offset, before);
    usize start = wordRestart(text, length, before);
    WordBreaker breaker(text, length, start);
    usize last = start;
    usize boundary;
    while (breaker.next(boundary) && boundary < offset)
        last = boundary;
    return last;
}

}
