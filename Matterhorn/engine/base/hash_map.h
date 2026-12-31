#pragma once

#include "base/check.h"
#include "base/hash.h"
#include "base/memory.h"
#include "base/utility.h"

namespace mh {

template <typename K, typename V, typename H = DefaultHash<K>, Pool P = Pool::Base> class HashMap {
public:
    struct Entry {
        K key;
        V value;
    };

    struct AddResult {
        V* value;
        bool isNew;
    };

    HashMap() = default;

    ~HashMap()
    {
        destroyEntries();
        releaseStorage();
    }

    HashMap(const HashMap&) = delete;
    HashMap& operator=(const HashMap&) = delete;

    HashMap(HashMap&& other) noexcept
        : m_hashes(other.m_hashes)
        , m_entries(other.m_entries)
        , m_capacity(other.m_capacity)
        , m_size(other.m_size)
    {
        other.m_hashes = nullptr;
        other.m_entries = nullptr;
        other.m_capacity = 0;
        other.m_size = 0;
    }

    HashMap& operator=(HashMap&& other) noexcept
    {
        if (this != &other) {
            destroyEntries();
            releaseStorage();
            m_hashes = other.m_hashes;
            m_entries = other.m_entries;
            m_capacity = other.m_capacity;
            m_size = other.m_size;
            other.m_hashes = nullptr;
            other.m_entries = nullptr;
            other.m_capacity = 0;
            other.m_size = 0;
        }
        return *this;
    }

    MH_ALWAYS_INLINE u32 size() const { return m_size; }
    MH_ALWAYS_INLINE bool isEmpty() const { return m_size == 0; }
    MH_ALWAYS_INLINE u32 capacity() const { return m_capacity; }

    V* find(const K& key)
    {
        u32 slot = findSlot(key, storedHash(key));
        return slot == kNotFound ? nullptr : &m_entries[slot].value;
    }

    const V* find(const K& key) const
    {
        u32 slot = findSlot(key, storedHash(key));
        return slot == kNotFound ? nullptr : &m_entries[slot].value;
    }

    bool contains(const K& key) const { return find(key) != nullptr; }

    void prefetch(const K& key) const
    {
        if (m_capacity)
            __builtin_prefetch(&m_hashes[storedHash(key) & (m_capacity - 1)]);
    }

    template <typename... Args> AddResult add(const K& key, Args&&... args)
    {
        u32 hash = storedHash(key);
        u32 slot = findSlot(key, hash);
        if (slot != kNotFound)
            return AddResult { &m_entries[slot].value, false };
        if (MH_UNLIKELY(needsGrowth()))
            return addAfterGrowth(K(key), V(forward<Args>(args)...), hash);
        slot = emptySlotFor(hash);
        Entry* entry = &m_entries[slot];
        constructAt<K>(&entry->key, key);
        constructAt<V>(&entry->value, forward<Args>(args)...);
        m_hashes[slot] = hash;
        ++m_size;
        return AddResult { &entry->value, true };
    }

    template <typename T> V& set(const K& key, T&& value)
    {
        AddResult result = add(key, forward<T>(value));
        if (!result.isNew)
            *result.value = forward<T>(value);
        return *result.value;
    }

    bool remove(const K& key)
    {
        if (!m_size)
            return false;
        u32 slot = findSlot(key, storedHash(key));
        if (slot == kNotFound)
            return false;
        eraseSlot(slot);
        return true;
    }

    void clear()
    {
        destroyEntries();
        for (u32 index = 0; index < m_capacity; ++index)
            m_hashes[index] = 0;
        m_size = 0;
    }

    void reserve(u32 count)
    {
        u32 needed = capacityFor(count);
        if (needed > m_capacity)
            rehash(needed);
    }

    bool tryGrow()
    {
        if (!needsGrowth())
            return true;
        const u32 capacity = m_capacity ? m_capacity * 2 : kMinimumCapacity;
        auto* hashes = static_cast<u32*>(memory::tryAllocate(P, sizeof(u32) * capacity));
        auto* entries = hashes ? static_cast<Entry*>(memory::tryAllocate(P, sizeof(Entry) * capacity)) : nullptr;
        if (entries) {
            moveTo(hashes, entries, capacity);
            return true;
        }
        if (hashes)
            memory::deallocate(P, hashes, sizeof(u32) * capacity);
        return false;
    }

    template <typename F> void forEach(F&& visitor)
    {
        for (u32 index = 0; index < m_capacity; ++index) {
            if (m_hashes[index])
                visitor(m_entries[index].key, m_entries[index].value);
        }
    }

    template <typename F> void forEach(F&& visitor) const
    {
        for (u32 index = 0; index < m_capacity; ++index) {
            if (m_hashes[index])
                visitor(m_entries[index].key, m_entries[index].value);
        }
    }

private:
    static constexpr u32 kNotFound = ~0u;
    static constexpr u32 kMinimumCapacity = 8;

    static MH_ALWAYS_INLINE u32 storedHash(const K& key)
    {
        u32 hash = H::hash(key);
        return hash ? hash : 1;
    }

    static u32 capacityFor(u32 count)
    {
        MH_CHECK(count <= 0x30000000u);
        u32 wanted = count + count / 3 + 1;
        u32 capacity = roundUpToPowerOfTwo(wanted);
        return capacity < kMinimumCapacity ? kMinimumCapacity : capacity;
    }

    MH_ALWAYS_INLINE u32 findSlot(const K& key, u32 hash) const
    {
        if (!m_capacity)
            return kNotFound;
        u32 mask = m_capacity - 1;
        u32 slot = hash & mask;
        while (true) {
            u32 stored = m_hashes[slot];
            if (!stored)
                return kNotFound;
            if (stored == hash && H::equal(m_entries[slot].key, key))
                return slot;
            slot = (slot + 1) & mask;
        }
    }

    MH_ALWAYS_INLINE u32 emptySlotFor(u32 hash) const
    {
        u32 mask = m_capacity - 1;
        u32 slot = hash & mask;
        while (m_hashes[slot])
            slot = (slot + 1) & mask;
        return slot;
    }

    MH_ALWAYS_INLINE bool needsGrowth() const
    {
        return (m_size + 1) * 4 > m_capacity * 3;
    }

    MH_NOINLINE AddResult addAfterGrowth(K&& key, V&& value, u32 hash)
    {
        rehash(m_capacity ? m_capacity * 2 : kMinimumCapacity);
        u32 slot = emptySlotFor(hash);
        Entry* entry = &m_entries[slot];
        constructAt<K>(&entry->key, move(key));
        constructAt<V>(&entry->value, move(value));
        m_hashes[slot] = hash;
        ++m_size;
        return AddResult { &entry->value, true };
    }

    void eraseSlot(u32 slot)
    {
        u32 mask = m_capacity - 1;
        destroyEntry(m_entries[slot]);
        m_hashes[slot] = 0;
        --m_size;
        u32 hole = slot;
        u32 probe = (slot + 1) & mask;
        while (m_hashes[probe]) {
            u32 home = m_hashes[probe] & mask;
            bool movable = hole <= probe ? (home <= hole || home > probe) : (home <= hole && home > probe);
            if (movable) {
                constructAt<K>(&m_entries[hole].key, move(m_entries[probe].key));
                constructAt<V>(&m_entries[hole].value, move(m_entries[probe].value));
                destroyEntry(m_entries[probe]);
                m_hashes[hole] = m_hashes[probe];
                m_hashes[probe] = 0;
                hole = probe;
            }
            probe = (probe + 1) & mask;
        }
    }

    void rehash(u32 newCapacity)
    {
        MH_CHECK(isPowerOfTwo(newCapacity));
        auto* hashes = static_cast<u32*>(memory::allocate(P, sizeof(u32) * newCapacity));
        moveTo(hashes, static_cast<Entry*>(memory::allocate(P, sizeof(Entry) * newCapacity)), newCapacity);
    }

    void moveTo(u32* hashes, Entry* entries, u32 newCapacity)
    {
        u32* oldHashes = m_hashes;
        Entry* oldEntries = m_entries;
        u32 oldCapacity = m_capacity;

        m_hashes = hashes;
        m_entries = entries;
        m_capacity = newCapacity;
        for (u32 index = 0; index < newCapacity; ++index)
            m_hashes[index] = 0;

        for (u32 index = 0; index < oldCapacity; ++index) {
            u32 hash = oldHashes[index];
            if (!hash)
                continue;
            u32 slot = emptySlotFor(hash);
            constructAt<K>(&m_entries[slot].key, move(oldEntries[index].key));
            constructAt<V>(&m_entries[slot].value, move(oldEntries[index].value));
            destroyEntry(oldEntries[index]);
            m_hashes[slot] = hash;
        }

        if (oldHashes) {
            memory::deallocate(P, oldHashes, sizeof(u32) * oldCapacity);
            memory::deallocate(P, oldEntries, sizeof(Entry) * oldCapacity);
        }
    }

    static MH_ALWAYS_INLINE void destroyEntry(Entry& entry)
    {
        destroyAt(&entry.key);
        destroyAt(&entry.value);
    }

    void destroyEntries()
    {
        if constexpr (!MH_IS_TRIVIALLY_DESTRUCTIBLE(K) || !MH_IS_TRIVIALLY_DESTRUCTIBLE(V)) {
            for (u32 index = 0; index < m_capacity; ++index) {
                if (m_hashes[index])
                    destroyEntry(m_entries[index]);
            }
        }
    }

    void releaseStorage()
    {
        if (m_hashes) {
            memory::deallocate(P, m_hashes, sizeof(u32) * m_capacity);
            memory::deallocate(P, m_entries, sizeof(Entry) * m_capacity);
        }
        m_hashes = nullptr;
        m_entries = nullptr;
        m_capacity = 0;
    }

    u32* m_hashes { nullptr };
    Entry* m_entries { nullptr };
    u32 m_capacity { 0 };
    u32 m_size { 0 };
};

}
