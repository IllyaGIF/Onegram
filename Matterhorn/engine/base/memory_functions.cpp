#include "base/compiler.h"

#if defined(__APPLE__) && defined(__arm__) && defined(__ARM_NEON__)

#include <arm_neon.h>

#define MH_LOCAL_FUNCTION __attribute__((visibility("hidden"), used, no_builtin("memcpy", "memmove", "memset", "bcmp", "strlen")))

namespace mh {

extern "C" {
void copyWithSystem(const void* source, void* target, usize size) __asm__("_bcopy");
void clearWithSystem(void* target, usize size) __asm__("_bzero");
void fillWithSystem(void* target, const void* pattern, usize size) __asm__("_memset_pattern4");
int compareWithSystem(const void* left, const void* right, usize size) __asm__("_memcmp");
}

namespace {

constexpr usize kShortCopy = 64;
constexpr usize kShortFill = 64;
constexpr usize kShortComparison = 16;

struct UnalignedWord {
    u32 value;
} __attribute__((packed, may_alias));

MH_ALWAYS_INLINE u32 load(const u8* place) { return reinterpret_cast<const UnalignedWord*>(place)->value; }
MH_ALWAYS_INLINE void store(u8* place, u32 value) { reinterpret_cast<UnalignedWord*>(place)->value = value; }

MH_ALWAYS_INLINE void* copy(void* output, const void* input, usize size)
{
    auto* target = static_cast<u8*>(output);
    const auto* source = static_cast<const u8*>(input);
    if (size >= 16) {
        if (size > kShortCopy) {
            copyWithSystem(input, output, size);
        } else if (size > 32) {
            const uint8x16_t first = vld1q_u8(source);
            const uint8x16_t second = vld1q_u8(source + 16);
            const uint8x16_t third = vld1q_u8(source + size - 32);
            const uint8x16_t fourth = vld1q_u8(source + size - 16);
            vst1q_u8(target, first);
            vst1q_u8(target + 16, second);
            vst1q_u8(target + size - 32, third);
            vst1q_u8(target + size - 16, fourth);
        } else {
            const uint8x16_t head = vld1q_u8(source);
            const uint8x16_t tail = vld1q_u8(source + size - 16);
            vst1q_u8(target, head);
            vst1q_u8(target + size - 16, tail);
        }
    } else if (size >= 8) {
        const uint8x8_t head = vld1_u8(source);
        const uint8x8_t tail = vld1_u8(source + size - 8);
        vst1_u8(target, head);
        vst1_u8(target + size - 8, tail);
    } else if (size >= 4) {
        const u32 head = load(source);
        const u32 tail = load(source + size - 4);
        store(target, head);
        store(target + size - 4, tail);
    } else if (size) {
        const u8 head = source[0];
        const u8 middle = source[size >> 1];
        const u8 tail = source[size - 1];
        target[0] = head;
        target[size >> 1] = middle;
        target[size - 1] = tail;
    }
    return output;
}

}

extern "C" {

MH_LOCAL_FUNCTION void* memcpy(void* output, const void* input, usize size) { return copy(output, input, size); }
MH_LOCAL_FUNCTION void* memmove(void* output, const void* input, usize size) { return copy(output, input, size); }

MH_LOCAL_FUNCTION void* memset(void* output, int value, usize size)
{
    auto* target = static_cast<u8*>(output);
    const u32 word = static_cast<u8>(value) * 0x01010101u;
    if (size >= 16) {
        const uint8x16_t bytes = vreinterpretq_u8_u32(vdupq_n_u32(word));
        if (size > kShortFill) {
            if (word)
                fillWithSystem(output, &word, size);
            else
                clearWithSystem(output, size);
        } else if (size > 32) {
            vst1q_u8(target, bytes);
            vst1q_u8(target + 16, bytes);
            vst1q_u8(target + size - 32, bytes);
            vst1q_u8(target + size - 16, bytes);
        } else {
            vst1q_u8(target, bytes);
            vst1q_u8(target + size - 16, bytes);
        }
    } else if (size >= 4) {
        store(target, word);
        store(target + (size >> 3 << 2), word);
        store(target + size - 4 - (size >> 3 << 2), word);
        store(target + size - 4, word);
    } else if (size) {
        target[0] = static_cast<u8>(word);
        target[size >> 1] = static_cast<u8>(word);
        target[size - 1] = static_cast<u8>(word);
    }
    return output;
}

MH_LOCAL_FUNCTION int bcmp(const void* left, const void* right, usize size)
{
    const auto* a = static_cast<const u8*>(left);
    const auto* b = static_cast<const u8*>(right);
    if (size > kShortComparison)
        return compareWithSystem(left, right, size);
    if (size >= 4) {
        const u8* const last = a + size - 4;
        const u32 tail = load(last) ^ load(b + size - 4);
        for (; a < last; a += 4, b += 4) {
            if (load(a) != load(b))
                return 1;
        }
        return tail != 0;
    }
    for (; size; --size, ++a, ++b) {
        if (*a != *b)
            return 1;
    }
    return 0;
}

MH_LOCAL_FUNCTION usize strlen(const char* text)
{
    const char* cursor = text;
    for (; reinterpret_cast<usize>(cursor) & 3; ++cursor) {
        if (!*cursor)
            return static_cast<usize>(cursor - text);
    }
    for (;; cursor += 4) {
        const u32 word = load(reinterpret_cast<const u8*>(cursor));
        if ((word - 0x01010101u) & ~word & 0x80808080u)
            break;
    }
    while (*cursor)
        ++cursor;
    return static_cast<usize>(cursor - text);
}

}

}

#endif
