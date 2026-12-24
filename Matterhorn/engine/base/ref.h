#pragma once

#include "base/compiler.h"

namespace mh {

class AtomicRefCount {
public:
    explicit AtomicRefCount(u32 value) : m_value(value) { }

    void operator++() { __atomic_add_fetch(&m_value, 1u, __ATOMIC_RELAXED); }
    u32 operator--() { return __atomic_sub_fetch(&m_value, 1u, __ATOMIC_ACQ_REL); }
    u32 load() const { return __atomic_load_n(&m_value, __ATOMIC_ACQUIRE); }

private:
    u32 m_value;
};

template <typename T> class Ref {
public:
    Ref() = default;

    explicit Ref(T* pointer)
        : m_pointer(pointer)
    {
    }

    static Ref adopt(T* pointer) { return Ref(pointer); }

    static Ref retain(T* pointer)
    {
        if (pointer)
            ++pointer->refCount;
        return Ref(pointer);
    }

    Ref(const Ref& other)
        : m_pointer(other.m_pointer)
    {
        if (m_pointer)
            ++m_pointer->refCount;
    }

    Ref(Ref&& other) noexcept
        : m_pointer(other.m_pointer)
    {
        other.m_pointer = nullptr;
    }

    ~Ref() { reset(); }

    Ref& operator=(const Ref& other)
    {
        if (other.m_pointer)
            ++other.m_pointer->refCount;
        reset();
        m_pointer = other.m_pointer;
        return *this;
    }

    Ref& operator=(Ref&& other) noexcept
    {
        if (this != &other) {
            reset();
            m_pointer = other.m_pointer;
            other.m_pointer = nullptr;
        }
        return *this;
    }

    void reset()
    {
        if (m_pointer && --m_pointer->refCount == 0)
            T::destroy(m_pointer);
        m_pointer = nullptr;
    }

    T* get() const { return m_pointer; }
    T* operator->() const { return m_pointer; }
    T& operator*() const { return *m_pointer; }
    explicit operator bool() const { return m_pointer != nullptr; }
    T* leak()
    {
        T* pointer = m_pointer;
        m_pointer = nullptr;
        return pointer;
    }

private:
    T* m_pointer { nullptr };
};

}
