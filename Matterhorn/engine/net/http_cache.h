#pragma once

#include "base/hash_map.h"
#include "base/string_view.h"
#include "base/vector.h"
#include "net/event_loop.h"
#include "net/http_headers.h"
#include "platform/file.h"

namespace mh::net {

struct CacheMetadata {
    u16 status { 0 };
    i64 requestTime { 0 };
    i64 responseTime { 0 };
    HeaderList headers;
    HeaderList vary;
    Vector<char, Pool::Network> statusText;
};

class HttpCache;

class CacheReader {
public:
    const CacheMetadata& metadata() const { return m_metadata; }
    usize bodyLength() const { return m_bodyLength; }
    usize remaining() const { return m_bodyLength - m_offset; }
    isize read(u8* buffer, usize capacity);

private:
    friend class HttpCache;
    struct MemoryEntry;

    CacheMetadata m_metadata;
    HttpCache* m_cache { nullptr };
    u64 m_hash { 0 };
    platform::File m_file;
    MemoryEntry* m_memory { nullptr };
    usize m_bodyLength { 0 };
    usize m_offset { 0 };
};

class CacheWriter {
public:
    bool append(const u8* data, usize length);
    usize bodyLength() const { return m_bodyLength; }

private:
    friend class HttpCache;

    Vector<u8, Pool::Network> m_metadata;
    platform::File m_file;
    u8* m_buffer { nullptr };
    usize m_capacity { 0 };
    usize m_bodyLength { 0 };
    usize m_limit { 0 };
    u64 m_hash { 0 };
    u32 m_serial { 0 };
    bool m_failed { false };
    bool m_onDisk { false };
};

class HttpCache {
public:
    explicit HttpCache(EventLoop& loop);
    ~HttpCache();

    HttpCache(const HttpCache&) = delete;
    HttpCache& operator=(const HttpCache&) = delete;

    bool openInMemory(usize capacity);
    bool openOnDisk(const char* directory, usize capacity);
    void flush();
    void clear();
    usize trim(usize bytes);

    CacheReader* openEntry(StringView key);
    bool contains(StringView key);
    void closeEntry(CacheReader* reader);
    CacheWriter* createEntry(StringView key, const CacheMetadata& metadata);
    bool commitEntry(CacheWriter* writer);
    bool storeBytecode(StringView key, const u8* tag, usize tagSize, const u8* data, usize length);
    void discardEntry(CacheWriter* writer);
    bool updateMetadata(StringView key, const CacheMetadata& metadata);
    void removeEntry(StringView key);

    bool isOpen() const { return m_open; }
    bool isOnDisk() const { return m_onDisk; }
    usize size() const { return m_size; }
    usize capacity() const { return m_capacity; }
    usize entryCount() const { return m_index.size(); }
    usize maximumEntrySize() const { return m_maximumEntry; }

    static constexpr usize kMaximumEntrySize = 16 * 1024 * 1024;
    static constexpr usize kMaximumMetadataSize = 256 * 1024;
    static constexpr u32 kIndexFlushDelay = 5000;

private:
    friend class CacheReader;

    struct IndexEntry {
        u32 size;
        u32 lastUsed;
        CacheReader::MemoryEntry* memory;
    };

    static u64 hashKey(StringView key);
    static void flushTimerFired(void* self);
    static void sweepDirectory(const char* name, void* self);

    IndexEntry* findEntry(u64 hash);
    bool entryPath(u64 hash, const char* suffix, char* path, usize capacity) const;
    void touch(IndexEntry& entry);
    void insert(u64 hash, u32 size, CacheReader::MemoryEntry* memory);
    void dropEntry(u64 hash);
    bool openBody(CacheReader& reader) const;
    void retainBodies(u64 hash);
    void releaseMemoryEntry(CacheReader::MemoryEntry* entry);
    void evict(u64 keep);
    void evictTo(usize target, u64 keep);
    void markDirty();
    bool loadIndex();
    void saveIndex();
    void resetWriter(CacheWriter* writer);

    struct PendingWrite {
        CacheWriter* writer;
        u8* bytes;
        usize size;
    };

    static void writeBodies(void* context);
    static void publishWrites(void* context);
    void commitReadyWrites(bool notified);
    void finishWrites(bool discard);

    EventLoop& m_loop;
    platform::Thread m_writeThread;
    platform::Mutex m_writeMutex;
    platform::ConditionVariable m_writeWake;
    Vector<PendingWrite, Pool::Network> m_pendingWrites;
    Vector<CacheWriter*, Pool::Network> m_written;
    bool m_publicationPosted { false };
    usize m_pendingBytes { 0 };
    bool m_stoppingWrites { false };
    HashMap<u64, IndexEntry, DefaultHash<u64>, Pool::Network> m_index;
    Vector<CacheReader*, Pool::Network> m_readers;
    Vector<char, Pool::Network> m_directory;
    usize m_capacity { 0 };
    usize m_maximumEntry { 0 };
    usize m_size { 0 };
    u32 m_clock { 0 };
    u32 m_serial { 0 };
    TimerId m_flushTimer;
    bool m_open { false };
    bool m_onDisk { false };
    bool m_dirty { false };
};

}
