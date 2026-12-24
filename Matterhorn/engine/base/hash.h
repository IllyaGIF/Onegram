#pragma once

#include "base/compiler.h"

#include <string.h>

namespace mh {

MH_ALWAYS_INLINE constexpr u32 rotateLeft(u32 value, u32 count)
{
    return (value << count) | (value >> ((32 - count) & 31));
}

MH_ALWAYS_INLINE constexpr u32 mixHash(u32 value)
{
    value ^= value >> 16;
    value *= 0x85ebca6bu;
    value ^= value >> 13;
    value *= 0xc2b2ae35u;
    value ^= value >> 16;
    return value;
}

MH_ALWAYS_INLINE constexpr u32 combineHash(u32 seed, u32 value)
{
    return mixHash(seed ^ (value + 0x9e3779b9u + (seed << 6) + (seed >> 2)));
}

u32 hashBytes(const void* data, usize length, u32 seed = 0);

template <typename T> struct DefaultHash;

template <> struct DefaultHash<u32> {
    static MH_ALWAYS_INLINE u32 hash(u32 value) { return mixHash(value); }
    static MH_ALWAYS_INLINE bool equal(u32 a, u32 b) { return a == b; }
};

template <> struct DefaultHash<i32> {
    static MH_ALWAYS_INLINE u32 hash(i32 value) { return mixHash(static_cast<u32>(value)); }
    static MH_ALWAYS_INLINE bool equal(i32 a, i32 b) { return a == b; }
};

template <> struct DefaultHash<u64> {
    static MH_ALWAYS_INLINE u32 hash(u64 value) { return combineHash(mixHash(static_cast<u32>(value)), static_cast<u32>(value >> 32)); }
    static MH_ALWAYS_INLINE bool equal(u64 a, u64 b) { return a == b; }
};

template <typename T> struct DefaultHash<T*> {
    static MH_ALWAYS_INLINE u32 hash(T* pointer)
    {
        uptr bits = reinterpret_cast<uptr>(pointer);
        if constexpr (sizeof(uptr) > 4)
            return combineHash(mixHash(static_cast<u32>(bits)), static_cast<u32>(static_cast<u64>(bits) >> 32));
        else
            return mixHash(static_cast<u32>(bits));
    }
    static MH_ALWAYS_INLINE bool equal(T* a, T* b) { return a == b; }
};

}
