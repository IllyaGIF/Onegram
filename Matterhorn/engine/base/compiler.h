#pragma once

#include <stddef.h>
#include <stdint.h>

#define MH_LIKELY(x) __builtin_expect(!!(x), 1)
#define MH_UNLIKELY(x) __builtin_expect(!!(x), 0)
#define MH_ALWAYS_INLINE inline __attribute__((always_inline))
#define MH_NOINLINE __attribute__((noinline))
#define MH_NORETURN __attribute__((noreturn))
#define MH_COLD __attribute__((cold))
#define MH_UNUSED __attribute__((unused))

#if defined(__clang__)
#define MH_IS_TRIVIALLY_DESTRUCTIBLE(T) __is_trivially_destructible(T)
#else
#define MH_IS_TRIVIALLY_DESTRUCTIBLE(T) __has_trivial_destructor(T)
#endif

#define MH_IS_TRIVIALLY_COPYABLE(T) __is_trivially_copyable(T)

namespace mh {

using u8 = uint8_t;
using u16 = uint16_t;
using u32 = uint32_t;
using u64 = uint64_t;
using i8 = int8_t;
using i16 = int16_t;
using i32 = int32_t;
using i64 = int64_t;
using usize = size_t;
using uptr = uintptr_t;
using isize = intptr_t;

inline constexpr usize kMaxAlign = 16;

}
