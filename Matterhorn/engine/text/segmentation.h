#pragma once

#include "text/unicode_data.h"

namespace mh::text {

class GraphemeBreaker {
public:
    void reset() { *this = GraphemeBreaker(); }
    bool boundaryBefore(u32 code);

private:
    GraphemeBreak m_previous { GraphemeBreak::XX };
    u8 m_emoji { 0 };
    bool m_regionalOdd { false };
    bool m_conjunct { false };
    bool m_started { false };
};

class WordBreaker {
public:
    WordBreaker(const u16* text, usize length, usize start);

    bool next(usize& boundary);

private:
    u32 nextSignificant(usize position) const;

    const u16* m_text;
    usize m_length;
    usize m_position;
    WordBreak m_previousRaw { WordBreak::XX };
    WordBreak m_previous { WordBreak::XX };
    WordBreak m_beforePrevious { WordBreak::XX };
    bool m_hasPrevious { false };
    bool m_regionalOdd { false };
};

usize nextGraphemeBoundary(const u16* text, usize length, usize offset);
usize previousGraphemeBoundary(const u16* text, usize length, usize offset);
usize nextWordBoundary(const u16* text, usize length, usize offset);
usize previousWordBoundary(const u16* text, usize length, usize offset);

}
