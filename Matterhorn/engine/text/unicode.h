#pragma once

#include "base/vector.h"
#include "text/unicode_data.h"

namespace mh::text {

MH_ALWAYS_INLINE bool isMark(u32 code)
{
    GeneralCategory category = generalCategory(code);
    return category == GeneralCategory::Mn || category == GeneralCategory::Mc || category == GeneralCategory::Me;
}

void normalizeNfc(const u32* input, usize length, Vector<u32>& output);
bool isNfc(const u32* input, usize length);

}
