#pragma once

#include "base/check.h"
#include "base/memory.h"
#include "base/utility.h"

#include <string.h>

namespace mh {

template <typename T, Pool P = Pool::Base> class Vector {
public:
    Vector() = default;

    ~Vector()
    {
        destroyRange(0, m_size);
        release();
    }

    Vector(const Vector&) = delete;
    Vector& operator=(const Vector&) = delete;

    Vector(Vector&& other) noexcept
        : m_data(other.m_data)
        , m_size(other.m_size)
        , m_capacity(other.m_capacity)
    {
        other.m_data = nullptr;
        other.m_size = 0;
        other.m_capacity = 0;
    }

    Vector& operator=(Vector&& other) noexcept
    {
        if (this != &other) {
            destroyRange(0, m_size);
            release();
            m_data = other.m_data;
            m_size = other.m_size;
            m_capacity = other.m_capacity;
            other.m_data = nullptr;
            other.m_size = 0;
            other.m_capacity = 0;
        }
        return *this;
    }

    MH_ALWAYS_INLINE usize size() const { return m_size; }
    MH_ALWAYS_INLINE usize capacity() const { return m_capacity; }
    MH_ALWAYS_INLINE bool isEmpty() const { return m_size == 0; }
    MH_ALWAYS_INLINE T* data() { return m_data; }
    MH_ALWAYS_INLINE const T* data() const { return m_data; }
    MH_ALWAYS_INLINE T* begin() { return m_data; }
    MH_ALWAYS_INLINE T* end() { return m_data + m_size; }
    MH_ALWAYS_INLINE const T* begin() const { return m_data; }
    MH_ALWAYS_INLINE const T* end() const { return m_data + m_size; }
    MH_ALWAYS_INLINE Span<T> span() { return Span<T>(m_data, m_size); }
    MH_ALWAYS_INLINE Span<const T> span() const { return Span<const T>(m_data, m_size); }

    MH_ALWAYS_INLINE T& operator[](usize index)
    {
        MH_DCHECK(index < m_size);
        return m_data[index];
    }

    MH_ALWAYS_INLINE const T& operator[](usize index) const
    {
        MH_DCHECK(index < m_size);
        return m_data[index];
    }

    MH_ALWAYS_INLINE T& first()
    {
        MH_DCHECK(m_size);
        return m_data[0];
    }

    MH_ALWAYS_INLINE T& last()
    {
        MH_DCHECK(m_size);
        return m_data[m_size - 1];
    }

    MH_ALWAYS_INLINE const T& last() const
    {
        MH_DCHECK(m_size);
        return m_data[m_size - 1];
    }

    template <typename... Args> MH_ALWAYS_INLINE T& emplace(Args&&... args)
    {
        if (MH_UNLIKELY(m_size == m_capacity))
            return emplaceSlow(forward<Args>(args)...);
        T* slot = constructAt<T>(m_data + m_size, forward<Args>(args)...);
        ++m_size;
        return *slot;
    }

    MH_ALWAYS_INLINE void push(const T& value) { emplace(value); }
    MH_ALWAYS_INLINE void push(T&& value) { emplace(move(value)); }

    void append(const T* values, usize count)
    {
        MH_CHECK(count <= ~static_cast<usize>(0) - m_size);
        ensureCapacityForGrowth(m_size + count);
        if constexpr (MH_IS_TRIVIALLY_COPYABLE(T)) {
            if (count)
                memcpy(static_cast<void*>(m_data + m_size), values, count * sizeof(T));
        } else {
            for (usize index = 0; index < count; ++index)
                constructAt<T>(m_data + m_size + index, values[index]);
        }
        m_size += count;
    }

    T* appendUninitialized(usize count)
    {
        static_assert(MH_IS_TRIVIALLY_COPYABLE(T), "Uninitialized storage is only valid for trivial types");
        MH_CHECK(count <= ~static_cast<usize>(0) - m_size);
        ensureCapacityForGrowth(m_size + count);
        T* destination = m_data + m_size;
        m_size += count;
        return destination;
    }

    T takeLast()
    {
        MH_CHECK(m_size);
        T value = move(m_data[m_size - 1]);
        destroyAt(m_data + m_size - 1);
        --m_size;
        return value;
    }

    void pop()
    {
        MH_CHECK(m_size);
        destroyAt(m_data + m_size - 1);
        --m_size;
    }

    void insert(usize index, T value)
    {
        MH_CHECK(index <= m_size);
        ensureCapacityForGrowth(m_size + 1);
        if (index == m_size) {
            constructAt<T>(m_data + m_size, move(value));
            ++m_size;
            return;
        }
        if constexpr (MH_IS_TRIVIALLY_COPYABLE(T)) {
            memmove(static_cast<void*>(m_data + index + 1), m_data + index, (m_size - index) * sizeof(T));
            constructAt<T>(m_data + index, move(value));
        } else {
            constructAt<T>(m_data + m_size, move(m_data[m_size - 1]));
            for (usize position = m_size - 1; position > index; --position)
                m_data[position] = move(m_data[position - 1]);
            m_data[index] = move(value);
        }
        ++m_size;
    }

    void remove(usize index)
    {
        MH_CHECK(index < m_size);
        if constexpr (MH_IS_TRIVIALLY_COPYABLE(T)) {
            memmove(static_cast<void*>(m_data + index), m_data + index + 1, (m_size - index - 1) * sizeof(T));
        } else {
            for (usize position = index; position + 1 < m_size; ++position)
                m_data[position] = move(m_data[position + 1]);
            destroyAt(m_data + m_size - 1);
        }
        --m_size;
    }

    void removeUnordered(usize index)
    {
        MH_CHECK(index < m_size);
        if (index != m_size - 1)
            m_data[index] = move(m_data[m_size - 1]);
        destroyAt(m_data + m_size - 1);
        --m_size;
    }

    void resize(usize newSize)
    {
        if (newSize < m_size) {
            destroyRange(newSize, m_size);
        } else if (newSize > m_size) {
            reserve(newSize);
            for (usize index = m_size; index < newSize; ++index)
                constructAt<T>(m_data + index);
        }
        m_size = newSize;
    }

    void clear()
    {
        destroyRange(0, m_size);
        m_size = 0;
    }

    void reserve(usize wanted)
    {
        if (wanted > m_capacity)
            reallocateTo(wanted);
    }

    void shrinkToFit()
    {
        if (m_size == m_capacity)
            return;
        if (m_size == 0) {
            release();
            return;
        }
        reallocateTo(m_size);
    }

private:
    template <typename... Args> MH_NOINLINE T& emplaceSlow(Args&&... args)
    {
        T temporary(forward<Args>(args)...);
        reallocateTo(grownCapacity(m_size + 1));
        T* slot = constructAt<T>(m_data + m_size, move(temporary));
        ++m_size;
        return *slot;
    }

    MH_ALWAYS_INLINE void ensureCapacityForGrowth(usize minimum)
    {
        if (minimum > m_capacity)
            reallocateTo(grownCapacity(minimum));
    }

    usize grownCapacity(usize minimum) const
    {
        usize grown = m_capacity + (m_capacity >> 1);
        if (grown < m_capacity)
            return minimum;
        if (grown < 4)
            grown = 4;
        return grown < minimum ? minimum : grown;
    }

    void reallocateTo(usize newCapacity)
    {
        MH_CHECK(newCapacity >= m_size);
        MH_CHECK(newCapacity <= ~static_cast<usize>(0) / sizeof(T));
        if constexpr (MH_IS_TRIVIALLY_COPYABLE(T)) {
            m_data = static_cast<T*>(memory::reallocate(P, m_data, m_capacity * sizeof(T), newCapacity * sizeof(T)));
        } else {
            T* fresh = static_cast<T*>(memory::allocate(P, newCapacity * sizeof(T)));
            for (usize index = 0; index < m_size; ++index) {
                constructAt<T>(fresh + index, move(m_data[index]));
                destroyAt(m_data + index);
            }
            if (m_data)
                memory::deallocate(P, m_data, m_capacity * sizeof(T));
            m_data = fresh;
        }
        m_capacity = newCapacity;
    }

    void destroyRange(usize from, usize to)
    {
        if constexpr (!MH_IS_TRIVIALLY_DESTRUCTIBLE(T)) {
            for (usize index = from; index < to; ++index)
                destroyAt(m_data + index);
        }
    }

    void release()
    {
        if (m_data)
            memory::deallocate(P, m_data, m_capacity * sizeof(T));
        m_data = nullptr;
        m_capacity = 0;
    }

    T* m_data { nullptr };
    usize m_size { 0 };
    usize m_capacity { 0 };
};

}
