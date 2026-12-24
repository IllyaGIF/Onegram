#pragma once

#include "base/compiler.h"

namespace mh::text {

MH_ALWAYS_INLINE bool isLeadSurrogate(u32 unit)
{
    return (unit & 0xfc00) == 0xd800;
}

MH_ALWAYS_INLINE bool isTrailSurrogate(u32 unit)
{
    return (unit & 0xfc00) == 0xdc00;
}

MH_ALWAYS_INLINE u32 codePointAt(const u16* text, usize length, usize index, usize& next)
{
    u32 unit = text[index];
    if (isLeadSurrogate(unit) && index + 1 < length && isTrailSurrogate(text[index + 1])) {
        next = index + 2;
        return 0x10000 + ((unit - 0xd800) << 10) + (text[index + 1] - 0xdc00u);
    }
    next = index + 1;
    return unit;
}

MH_ALWAYS_INLINE u32 codePointBefore(const u16* text, usize index, usize& previous)
{
    u32 unit = text[index - 1];
    if (isTrailSurrogate(unit) && index >= 2 && isLeadSurrogate(text[index - 2])) {
        previous = index - 2;
        return 0x10000 + ((text[index - 2] - 0xd800u) << 10) + (unit - 0xdc00);
    }
    previous = index - 1;
    return unit;
}

MH_ALWAYS_INLINE bool isCodePointBoundary(const u16* text, usize length, usize index)
{
    return index == 0 || index >= length || !isTrailSurrogate(text[index]) || !isLeadSurrogate(text[index - 1]);
}

}
