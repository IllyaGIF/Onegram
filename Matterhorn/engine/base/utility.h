#pragma once

#include "base/compiler.h"

namespace mh {

struct PlacementTag {
};

}

MH_ALWAYS_INLINE void* operator new(size_t, void* where, mh::PlacementTag) noexcept
{
    return where;
}

MH_ALWAYS_INLINE void operator delete(void*, void*, mh::PlacementTag) noexcept
{
}

namespace mh {

template <typename T> struct RemoveReferenceT {
    using Type = T;
};
template <typename T> struct RemoveReferenceT<T&> {
    using Type = T;
};
template <typename T> struct RemoveReferenceT<T&&> {
    using Type = T;
};
template <typename T> using RemoveReference = typename RemoveReferenceT<T>::Type;

template <typename T> MH_ALWAYS_INLINE constexpr RemoveReference<T>&& move(T&& value) noexcept
{
    return static_cast<RemoveReference<T>&&>(value);
}

template <typename T> MH_ALWAYS_INLINE constexpr T&& forward(RemoveReference<T>& value) noexcept
{
    return static_cast<T&&>(value);
}

template <typename T> MH_ALWAYS_INLINE constexpr T&& forward(RemoveReference<T>&& value) noexcept
{
    return static_cast<T&&>(value);
}

template <typename T> MH_ALWAYS_INLINE constexpr void swap(T& a, T& b) noexcept
{
    T temporary = move(a);
    a = move(b);
    b = move(temporary);
}

template <typename T> MH_ALWAYS_INLINE constexpr const T& min(const T& a, const T& b)
{
    return b < a ? b : a;
}

template <typename T> MH_ALWAYS_INLINE constexpr const T& max(const T& a, const T& b)
{
    return a < b ? b : a;
}

template <typename T> MH_ALWAYS_INLINE constexpr T clamp(T value, T low, T high)
{
    return value < low ? low : (value > high ? high : value);
}

template <typename T, typename... Args> MH_ALWAYS_INLINE T* constructAt(void* where, Args&&... args)
{
    return new (where, PlacementTag {}) T(forward<Args>(args)...);
}

template <typename T> MH_ALWAYS_INLINE void destroyAt(T* object)
{
    object->~T();
}

MH_ALWAYS_INLINE constexpr bool isPowerOfTwo(usize value)
{
    return value != 0 && (value & (value - 1)) == 0;
}

MH_ALWAYS_INLINE constexpr usize alignUp(usize value, usize alignment)
{
    return (value + alignment - 1) & ~(alignment - 1);
}

MH_ALWAYS_INLINE constexpr u32 roundUpToPowerOfTwo(u32 value)
{
    if (value <= 1)
        return 1;
    return 1u << (32 - __builtin_clz(value - 1));
}

template <typename T> class Span {
public:
    constexpr Span() = default;
    constexpr Span(T* data, usize size)
        : m_data(data)
        , m_size(size)
    {
    }

    constexpr T* data() const { return m_data; }
    constexpr usize size() const { return m_size; }
    constexpr bool isEmpty() const { return m_size == 0; }
    constexpr T* begin() const { return m_data; }
    constexpr T* end() const { return m_data + m_size; }
    constexpr T& operator[](usize index) const { return m_data[index]; }

private:
    T* m_data { nullptr };
    usize m_size { 0 };
};

}
