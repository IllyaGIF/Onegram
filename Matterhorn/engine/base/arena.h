#pragma once

#include "base/check.h"
#include "base/memory.h"
#include "base/utility.h"

namespace mh {

class Arena {
public:
    struct Marker {
        void* chunk;
        u8* cursor;
        void* large;
    };

    explicit Arena(Pool pool, usize chunkSize = 16 * 1024);
    ~Arena();

    Arena(const Arena&) = delete;
    Arena& operator=(const Arena&) = delete;

    MH_ALWAYS_INLINE void* allocate(usize size, usize alignment = alignof(void*))
    {
        MH_DCHECK(isPowerOfTwo(alignment) && alignment <= kMaxAlign);
        uptr limit = reinterpret_cast<uptr>(m_limit);
        uptr aligned = alignUp(reinterpret_cast<uptr>(m_cursor), alignment);
        if (MH_LIKELY(m_cursor && aligned <= limit && size <= limit - aligned)) {
            m_cursor = reinterpret_cast<u8*>(aligned + size);
            return reinterpret_cast<void*>(aligned);
        }
        return allocateSlow(size, alignment);
    }

    template <typename T, typename... Args> T* make(Args&&... args)
    {
        static_assert(MH_IS_TRIVIALLY_DESTRUCTIBLE(T), "Arena objects are never destroyed individually");
        return constructAt<T>(allocate(sizeof(T), alignof(T)), forward<Args>(args)...);
    }

    template <typename T> T* makeArray(usize count)
    {
        static_assert(MH_IS_TRIVIALLY_DESTRUCTIBLE(T), "Arena objects are never destroyed individually");
        MH_CHECK(count <= ~static_cast<usize>(0) / sizeof(T));
        T* array = static_cast<T*>(allocate(sizeof(T) * count, alignof(T)));
        for (usize index = 0; index < count; ++index)
            constructAt<T>(array + index);
        return array;
    }

    char* copyString(const char* data, usize length);

    Marker mark() const { return Marker { m_current, m_cursor, m_large }; }
    void rewind(Marker marker);
    void reset();
    void release();

    usize bytesReserved() const { return m_reserved; }
    usize bytesUsed() const;
    Pool pool() const { return m_pool; }

private:
    struct Chunk;

    void* allocateSlow(usize size, usize alignment);
    void* allocateLarge(usize size, usize alignment);
    Chunk* newChunk(usize payload);
    void freeChunk(Chunk* chunk);
    void freeLargeUntil(Chunk* stop);
    void enter(Chunk* chunk);

    Pool m_pool;
    usize m_chunkSize;
    Chunk* m_first { nullptr };
    Chunk* m_current { nullptr };
    Chunk* m_large { nullptr };
    u8* m_cursor { nullptr };
    u8* m_limit { nullptr };
    usize m_reserved { 0 };
};

}
