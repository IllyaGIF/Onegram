#include "base/hash.h"

namespace mh {

namespace {

constexpr u32 kPrime1 = 0x9e3779b1u;
constexpr u32 kPrime2 = 0x85ebca77u;
constexpr u32 kPrime3 = 0xc2b2ae3du;
constexpr u32 kPrime4 = 0x27d4eb2fu;
constexpr u32 kPrime5 = 0x165667b1u;

MH_ALWAYS_INLINE u32 load32(const u8* bytes)
{
    u32 value;
    memcpy(&value, bytes, sizeof(value));
    return value;
}

MH_ALWAYS_INLINE u32 round(u32 accumulator, u32 lane)
{
    accumulator += lane * kPrime2;
    accumulator = rotateLeft(accumulator, 13);
    return accumulator * kPrime1;
}

}

u32 hashBytes(const void* data, usize length, u32 seed)
{
    const u8* cursor = static_cast<const u8*>(data);
    const u8* end = cursor + length;
    u32 hash;

    if (length >= 16) {
        const u8* blockEnd = end - 16;
        u32 v1 = seed + kPrime1 + kPrime2;
        u32 v2 = seed + kPrime2;
        u32 v3 = seed;
        u32 v4 = seed - kPrime1;
        do {
            v1 = round(v1, load32(cursor));
            v2 = round(v2, load32(cursor + 4));
            v3 = round(v3, load32(cursor + 8));
            v4 = round(v4, load32(cursor + 12));
            cursor += 16;
        } while (cursor <= blockEnd);
        hash = rotateLeft(v1, 1) + rotateLeft(v2, 7) + rotateLeft(v3, 12) + rotateLeft(v4, 18);
    } else {
        hash = seed + kPrime5;
    }

    hash += static_cast<u32>(length);

    while (cursor + 4 <= end) {
        hash += load32(cursor) * kPrime3;
        hash = rotateLeft(hash, 17) * kPrime4;
        cursor += 4;
    }

    while (cursor < end) {
        hash += static_cast<u32>(*cursor) * kPrime5;
        hash = rotateLeft(hash, 11) * kPrime1;
        ++cursor;
    }

    hash ^= hash >> 15;
    hash *= kPrime2;
    hash ^= hash >> 13;
    hash *= kPrime3;
    hash ^= hash >> 16;
    return hash;
}

}
