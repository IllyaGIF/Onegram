#pragma once

#include "base/arena.h"
#include "text/unicode_data.h"

namespace mh::text {

enum class LineBreakStrictness : u8 {
    Auto,
    Loose,
    Normal,
    Strict,
    Anywhere,
};

enum class WordBreakMode : u8 {
    Normal,
    BreakAll,
    KeepAll,
};

enum LineBreakOpportunity : u8 {
    kLineBreakNone,
    kLineBreakAllowed,
    kLineBreakMandatory,
};

struct LineBreakOptions {
    LineBreakStrictness strictness { LineBreakStrictness::Auto };
    WordBreakMode wordBreak { WordBreakMode::Normal };
};

void findLineBreaks(const u16* text, usize length, const LineBreakOptions& options, Arena& scratch, u8* breaks);

}
