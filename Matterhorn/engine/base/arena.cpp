#include "base/arena.h"

#include <string.h>

namespace mh {

struct Arena::Chunk {
    Chunk* next;
    usize payload;
    usize used;

    static constexpr usize kHeaderSize = alignUp(sizeof(Chunk*) + sizeof(usize) * 2, kMaxAlign);

    u8* begin() { return reinterpret_cast<u8*>(this) + kHeaderSize; }
    u8* end() { return begin() + payload; }
};

Arena::Arena(Pool pool, usize chunkSize)
    : m_pool(pool)
    , m_chunkSize(alignUp(chunkSize < 256 ? 256 : chunkSize, kMaxAlign))
{
}

Arena::~Arena()
{
    release();
}

Arena::Chunk* Arena::newChunk(usize payload)
{
    MH_CHECK(payload <= ~static_cast<usize>(0) - Chunk::kHeaderSize);
    usize total = Chunk::kHeaderSize + payload;
    Chunk* chunk = static_cast<Chunk*>(memory::allocate(m_pool, total));
    chunk->next = nullptr;
    chunk->payload = payload;
    chunk->used = 0;
    m_reserved += total;
    return chunk;
}

void Arena::freeChunk(Chunk* chunk)
{
    usize total = Chunk::kHeaderSize + chunk->payload;
    m_reserved -= total;
    memory::deallocate(m_pool, chunk, total);
}

void Arena::enter(Chunk* chunk)
{
    m_current = chunk;
    chunk->used = 0;
    m_cursor = chunk->begin();
    m_limit = chunk->end();
}

void* Arena::allocateLarge(usize size, usize alignment)
{
    Chunk* chunk = newChunk(size + alignment);
    chunk->next = m_large;
    m_large = chunk;
    uptr aligned = alignUp(reinterpret_cast<uptr>(chunk->begin()), alignment);
    chunk->used = (aligned + size) - reinterpret_cast<uptr>(chunk->begin());
    return reinterpret_cast<void*>(aligned);
}

void* Arena::allocateSlow(usize size, usize alignment)
{
    MH_CHECK(size <= ~static_cast<usize>(0) - kMaxAlign * 2);
    usize needed = size + alignment;
    if (needed > m_chunkSize / 4)
        return allocateLarge(size, alignment);

    if (!m_current) {
        if (!m_first)
            m_first = newChunk(m_chunkSize);
        enter(m_first);
    } else {
        m_current->used = static_cast<usize>(m_cursor - m_current->begin());
        if (!m_current->next)
            m_current->next = newChunk(m_chunkSize);
        enter(m_current->next);
    }

    uptr aligned = alignUp(reinterpret_cast<uptr>(m_cursor), alignment);
    m_cursor = reinterpret_cast<u8*>(aligned + size);
    return reinterpret_cast<void*>(aligned);
}

char* Arena::copyString(const char* data, usize length)
{
    MH_CHECK(length < ~static_cast<usize>(0));
    char* copy = static_cast<char*>(allocate(length + 1, 1));
    if (length)
        memcpy(copy, data, length);
    copy[length] = '\0';
    return copy;
}

void Arena::freeLargeUntil(Chunk* stop)
{
    while (m_large && m_large != stop) {
        Chunk* next = m_large->next;
        freeChunk(m_large);
        m_large = next;
    }
}

void Arena::rewind(Marker marker)
{
    freeLargeUntil(static_cast<Chunk*>(marker.large));
    Chunk* target = static_cast<Chunk*>(marker.chunk);
    if (!target) {
        for (Chunk* chunk = m_first; chunk; chunk = chunk->next)
            chunk->used = 0;
        m_current = nullptr;
        m_cursor = nullptr;
        m_limit = nullptr;
        return;
    }
    for (Chunk* chunk = target->next; chunk; chunk = chunk->next)
        chunk->used = 0;
    m_current = target;
    m_cursor = marker.cursor;
    m_limit = target->end();
}

void Arena::reset()
{
    freeLargeUntil(nullptr);
    if (!m_first)
        return;
    Chunk* chunk = m_first->next;
    while (chunk) {
        Chunk* next = chunk->next;
        freeChunk(chunk);
        chunk = next;
    }
    m_first->next = nullptr;
    m_first->used = 0;
    m_current = nullptr;
    m_cursor = nullptr;
    m_limit = nullptr;
}

void Arena::release()
{
    freeLargeUntil(nullptr);
    Chunk* chunk = m_first;
    while (chunk) {
        Chunk* next = chunk->next;
        freeChunk(chunk);
        chunk = next;
    }
    m_first = nullptr;
    m_current = nullptr;
    m_cursor = nullptr;
    m_limit = nullptr;
}

usize Arena::bytesUsed() const
{
    usize used = 0;
    for (Chunk* chunk = m_first; chunk; chunk = chunk->next) {
        if (chunk == m_current) {
            used += static_cast<usize>(m_cursor - chunk->begin());
            break;
        }
        used += chunk->used;
    }
    for (Chunk* chunk = m_large; chunk; chunk = chunk->next)
        used += chunk->used;
    return used;
}

}
