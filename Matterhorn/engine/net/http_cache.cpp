#include "net/http_cache.h"

#include "base/hash.h"
#include "base/memory.h"
#include "platform/trace.h"

#include <stdio.h>
#include <string.h>

namespace mh::net {

struct CacheReader::MemoryEntry {
    u8* body;
    usize bodyLength;
    Vector<u8, Pool::Network> metadata;
    u32 references;
    bool linked;
};

namespace {

constexpr u32 kEntryMagic = 0x3243484du;
constexpr u32 kIndexMagic = 0x3158484du;
constexpr usize kTrailerSize = 16;
constexpr usize kIndexRecordSize = 16;

void putU16(Vector<u8, Pool::Network>& out, u16 value)
{
    u8* p = out.appendUninitialized(2);
    p[0] = static_cast<u8>(value);
    p[1] = static_cast<u8>(value >> 8);
}

void putU32(u8* p, u32 value)
{
    p[0] = static_cast<u8>(value);
    p[1] = static_cast<u8>(value >> 8);
    p[2] = static_cast<u8>(value >> 16);
    p[3] = static_cast<u8>(value >> 24);
}

void putU32(Vector<u8, Pool::Network>& out, u32 value)
{
    putU32(out.appendUninitialized(4), value);
}

void putI64(Vector<u8, Pool::Network>& out, i64 value)
{
    u64 bits = static_cast<u64>(value);
    putU32(out, static_cast<u32>(bits));
    putU32(out, static_cast<u32>(bits >> 32));
}

u32 getU32(const u8* p)
{
    return static_cast<u32>(p[0]) | (static_cast<u32>(p[1]) << 8) | (static_cast<u32>(p[2]) << 16) | (static_cast<u32>(p[3]) << 24);
}

struct BlobReader {
    const u8* data;
    usize length;
    usize offset;
    bool ok;

    bool need(usize count)
    {
        if (!ok || length - offset < count)
            ok = false;
        return ok;
    }
    u16 u16Value()
    {
        if (!need(2))
            return 0;
        u16 value = static_cast<u16>(data[offset] | (data[offset + 1] << 8));
        offset += 2;
        return value;
    }
    u32 u32Value()
    {
        if (!need(4))
            return 0;
        u32 value = getU32(data + offset);
        offset += 4;
        return value;
    }
    i64 i64Value()
    {
        u64 low = u32Value();
        u64 high = u32Value();
        return static_cast<i64>(low | (high << 32));
    }
    StringView bytes(usize count)
    {
        if (!need(count))
            return StringView();
        StringView view(reinterpret_cast<const char*>(data + offset), count);
        offset += count;
        return view;
    }
};

void putHeaders(Vector<u8, Pool::Network>& out, const HeaderList& headers)
{
    putU16(out, static_cast<u16>(headers.size()));
    for (usize index = 0; index < headers.size(); ++index) {
        StringView name = headers.name(index);
        StringView value = headers.value(index);
        putU16(out, static_cast<u16>(name.length()));
        out.append(reinterpret_cast<const u8*>(name.data()), name.length());
        putU32(out, static_cast<u32>(value.length()));
        out.append(reinterpret_cast<const u8*>(value.data()), value.length());
    }
}

bool readHeaders(BlobReader& reader, HeaderList& headers)
{
    headers.clear();
    u16 count = reader.u16Value();
    for (u16 index = 0; index < count && reader.ok; ++index) {
        StringView name = reader.bytes(reader.u16Value());
        StringView value = reader.bytes(reader.u32Value());
        if (reader.ok)
            headers.add(name, value);
    }
    return reader.ok;
}

bool serializeMetadata(StringView key, const CacheMetadata& metadata, Vector<u8, Pool::Network>& out)
{
    if (key.length() > 0xffff || metadata.headers.size() > 0xffff || metadata.vary.size() > 0xffff || metadata.statusText.size() > 0xffff)
        return false;
    out.clear();
    putU16(out, static_cast<u16>(key.length()));
    out.append(reinterpret_cast<const u8*>(key.data()), key.length());
    putI64(out, metadata.requestTime);
    putI64(out, metadata.responseTime);
    putU16(out, metadata.status);
    putHeaders(out, metadata.headers);
    putHeaders(out, metadata.vary);
    if (!metadata.statusText.isEmpty()) {
        putU16(out, static_cast<u16>(metadata.statusText.size()));
        out.append(reinterpret_cast<const u8*>(metadata.statusText.data()), metadata.statusText.size());
    }
    return out.size() <= HttpCache::kMaximumMetadataSize;
}

bool parseMetadata(const u8* data, usize length, StringView key, CacheMetadata& metadata)
{
    BlobReader reader { data, length, 0, true };
    StringView storedKey = reader.bytes(reader.u16Value());
    if (!reader.ok || storedKey != key)
        return false;
    metadata.requestTime = reader.i64Value();
    metadata.responseTime = reader.i64Value();
    metadata.status = reader.u16Value();
    if (!readHeaders(reader, metadata.headers) || !readHeaders(reader, metadata.vary))
        return false;
    metadata.statusText.clear();
    if (reader.offset < length) {
        const auto reason = reader.bytes(reader.u16Value());
        if (reader.ok)
            metadata.statusText.append(reason.data(), reason.length());
    }
    return reader.ok && reader.offset == length;
}

void hexName(u64 hash, char* out)
{
    const char digits[] = "0123456789abcdef";
    for (int index = 15; index >= 0; --index) {
        out[index] = digits[hash & 0xf];
        hash >>= 4;
    }
    out[16] = '\0';
}

bool parseHexName(const char* name, u64& hash)
{
    u64 value = 0;
    for (int index = 0; index < 16; ++index) {
        char c = name[index];
        u64 digit;
        if (c >= '0' && c <= '9')
            digit = static_cast<u64>(c - '0');
        else if (c >= 'a' && c <= 'f')
            digit = static_cast<u64>(c - 'a' + 10);
        else
            return false;
        value = (value << 4) | digit;
    }
    hash = value;
    return true;
}

}

isize CacheReader::read(u8* buffer, usize capacity)
{
    usize count = remaining() < capacity ? remaining() : capacity;
    if (!count)
        return 0;
    if (m_memory) {
        memcpy(buffer, m_memory->body + m_offset, count);
    } else {
        const bool retained = m_file.isOpen();
        if (!retained && !m_cache->openBody(*this))
            return -1;
        const bool complete = m_file.readExactlyAt(m_offset, buffer, count);
        if (!retained)
            m_file.close();
        if (!complete)
            return -1;
    }
    m_offset += count;
    return static_cast<isize>(count);
}

bool CacheWriter::append(const u8* data, usize length)
{
    if (m_failed)
        return false;
    if (length > m_limit - m_bodyLength) {
        m_failed = true;
        return false;
    }
    if (m_onDisk) {
        if (!m_file.writeAll(data, length)) {
            m_failed = true;
            return false;
        }
    } else {
        usize needed = m_bodyLength + length;
        if (needed > m_capacity) {
            usize grown = m_capacity ? m_capacity * 2 : 16 * 1024;
            while (grown < needed)
                grown *= 2;
            if (grown > m_limit)
                grown = m_limit;
            u8* resized = static_cast<u8*>(memory::tryReallocate(Pool::Network, m_buffer, m_capacity, grown));
            if (!resized) {
                m_failed = true;
                return false;
            }
            m_buffer = resized;
            m_capacity = grown;
        }
        memcpy(m_buffer + m_bodyLength, data, length);
    }
    m_bodyLength += length;
    return true;
}

HttpCache::HttpCache(EventLoop& loop)
    : m_loop(loop)
{
}

HttpCache::~HttpCache()
{
    flush();
    m_index.forEach([&](u64, IndexEntry& entry) {
        if (entry.memory)
            releaseMemoryEntry(entry.memory);
    });
    m_index.clear();
}

u64 HttpCache::hashKey(StringView key)
{
    u64 high = hashBytes(key.data(), key.length(), 0x4d48u);
    u64 low = hashBytes(key.data(), key.length(), 0x9747b28cu);
    u64 hash = (high << 32) | low;
    return hash ? hash : 1;
}

bool HttpCache::openInMemory(usize capacity)
{
    MH_CHECK(!m_open);
    m_capacity = capacity;
    m_maximumEntry = capacity / 8 < kMaximumEntrySize ? capacity / 8 : kMaximumEntrySize;
    m_onDisk = false;
    m_open = capacity > 0;
    return m_open;
}

bool HttpCache::openOnDisk(const char* directory, usize capacity)
{
    MH_CHECK(!m_open);
    usize length = strlen(directory);
    if (!length || length > 900 || capacity == 0)
        return false;
    if (!platform::makeDirectory(directory))
        return false;
    m_directory.clear();
    m_directory.append(directory, length);
    m_capacity = capacity;
    m_maximumEntry = capacity / 8 < kMaximumEntrySize ? capacity / 8 : kMaximumEntrySize;
    m_onDisk = true;
    m_open = true;
    if (!loadIndex()) {
        m_index.clear();
        m_size = 0;
        m_dirty = true;
    }
    Vector<char, Pool::Network> terminated;
    terminated.append(m_directory.data(), m_directory.size());
    terminated.push('\0');
    platform::listDirectory(terminated.data(), &sweepDirectory, this);
    if (m_size > m_capacity)
        evict(0);
    return true;
}

void HttpCache::sweepDirectory(const char* name, void* opaque)
{
    HttpCache* self = static_cast<HttpCache*>(opaque);
    if (strcmp(name, "index") == 0 || strcmp(name, "bytecode") == 0)
        return;
    u64 hash;
    bool keep = strlen(name) == 16 && parseHexName(name, hash) && self->m_index.contains(hash);
    if (keep)
        return;
    char path[1024];
    int written = snprintf(path, sizeof(path), "%.*s/%s", static_cast<int>(self->m_directory.size()), self->m_directory.data(), name);
    if (written > 0 && static_cast<usize>(written) < sizeof(path))
        platform::removeFile(path);
}

bool HttpCache::entryPath(u64 hash, const char* suffix, char* path, usize capacity) const
{
    char name[17];
    hexName(hash, name);
    int written = snprintf(path, capacity, "%.*s/%s%s", static_cast<int>(m_directory.size()), m_directory.data(), name, suffix);
    return written > 0 && static_cast<usize>(written) < capacity;
}

void HttpCache::touch(IndexEntry& entry)
{
    entry.lastUsed = ++m_clock;
    markDirty();
}

void HttpCache::markDirty()
{
    if (!m_onDisk)
        return;
    m_dirty = true;
    if (!m_flushTimer.isValid())
        m_flushTimer = m_loop.schedule(kIndexFlushDelay, &flushTimerFired, this);
}

void HttpCache::flushTimerFired(void* opaque)
{
    HttpCache* self = static_cast<HttpCache*>(opaque);
    self->m_flushTimer = TimerId();
    self->saveIndex();
}

void HttpCache::flush()
{
    finishWrites(false);
    m_loop.cancel(m_flushTimer);
    m_flushTimer = TimerId();
    saveIndex();
}

bool HttpCache::loadIndex()
{
    char path[1024];
    int written = snprintf(path, sizeof(path), "%.*s/index", static_cast<int>(m_directory.size()), m_directory.data());
    if (written <= 0 || static_cast<usize>(written) >= sizeof(path))
        return false;
    Vector<u8> contents;
    if (platform::readFile(path, contents, 64 * 1024 * 1024) != platform::FileResult::Ok)
        return false;
    if (contents.size() < 16 || getU32(contents.data()) != kIndexMagic)
        return false;
    u32 count = getU32(contents.data() + 4);
    m_clock = getU32(contents.data() + 8);
    u32 checksum = getU32(contents.data() + 12);
    if (contents.size() != 16 + static_cast<usize>(count) * kIndexRecordSize)
        return false;
    if (hashBytes(contents.data() + 16, contents.size() - 16) != checksum)
        return false;
    m_index.reserve(count);
    m_size = 0;
    for (u32 index = 0; index < count; ++index) {
        const u8* record = contents.data() + 16 + index * kIndexRecordSize;
        u64 hash = static_cast<u64>(getU32(record)) | (static_cast<u64>(getU32(record + 4)) << 32);
        IndexEntry entry { getU32(record + 8), getU32(record + 12), nullptr };
        if (!hash || m_index.contains(hash))
            return false;
        m_index.add(hash, entry);
        m_size += entry.size;
    }
    m_dirty = false;
    return true;
}

void HttpCache::saveIndex()
{
    if (!m_onDisk || !m_dirty)
        return;
    Vector<u8> contents;
    u8* header = contents.appendUninitialized(16);
    putU32(header, kIndexMagic);
    putU32(header + 4, m_index.size());
    putU32(header + 8, m_clock);
    m_index.forEach([&](u64 hash, const IndexEntry& entry) {
        u8* record = contents.appendUninitialized(kIndexRecordSize);
        putU32(record, static_cast<u32>(hash));
        putU32(record + 4, static_cast<u32>(hash >> 32));
        putU32(record + 8, entry.size);
        putU32(record + 12, entry.lastUsed);
    });
    putU32(contents.data() + 12, hashBytes(contents.data() + 16, contents.size() - 16));
    char path[1024];
    int written = snprintf(path, sizeof(path), "%.*s/index", static_cast<int>(m_directory.size()), m_directory.data());
    if (written <= 0 || static_cast<usize>(written) >= sizeof(path))
        return;
    if (platform::writeFileAtomically(path, contents.data(), contents.size()))
        m_dirty = false;
}

void HttpCache::releaseMemoryEntry(CacheReader::MemoryEntry* entry)
{
    entry->linked = false;
    if (entry->references)
        return;
    memory::deallocate(Pool::Network, entry->body, entry->bodyLength);
    destroyAt(entry);
    memory::deallocate(Pool::Network, entry, sizeof(CacheReader::MemoryEntry));
}

bool HttpCache::openBody(CacheReader& reader) const
{
    char path[1024];
    return entryPath(reader.m_hash, "", path, sizeof(path)) && reader.m_file.openForReading(path);
}

void HttpCache::retainBodies(u64 hash)
{
    for (CacheReader* reader : m_readers) {
        if (reader->m_hash == hash && !reader->m_memory && reader->remaining() && !reader->m_file.isOpen())
            openBody(*reader);
    }
}

void HttpCache::dropEntry(u64 hash)
{
    IndexEntry* entry = m_index.find(hash);
    if (!entry)
        return;
    m_size -= entry->size;
    if (entry->memory)
        releaseMemoryEntry(entry->memory);
    m_index.remove(hash);
    if (m_onDisk) {
        retainBodies(hash);
        char path[1024];
        if (entryPath(hash, "", path, sizeof(path)))
            platform::removeFile(path);
        markDirty();
    }
}

void HttpCache::insert(u64 hash, u32 size, CacheReader::MemoryEntry* memoryEntry)
{
    IndexEntry* existing = m_index.find(hash);
    if (existing) {
        m_size -= existing->size;
        if (existing->memory)
            releaseMemoryEntry(existing->memory);
        existing->size = size;
        existing->memory = memoryEntry;
        touch(*existing);
    } else {
        IndexEntry entry { size, ++m_clock, memoryEntry };
        m_index.add(hash, entry);
        markDirty();
    }
    m_size += size;
    if (m_size > m_capacity)
        evict(hash);
}

void HttpCache::evict(u64 keep)
{
    evictTo(m_capacity - m_capacity / 10, keep);
}

usize HttpCache::trim(usize bytes)
{
    usize before = m_size;
    evictTo(bytes < m_size ? m_size - bytes : 0, 0);
    return before - m_size;
}

void HttpCache::evictTo(usize target, u64 keep)
{
    while (m_size > target && m_index.size()) {
        u64 victim = 0;
        u32 oldest = 0;
        bool found = false;
        m_index.forEach([&](u64 hash, const IndexEntry& entry) {
            if (hash == keep)
                return;
            if (!found || static_cast<i32>(entry.lastUsed - oldest) < 0) {
                victim = hash;
                oldest = entry.lastUsed;
                found = true;
            }
        });
        if (!found)
            return;
        dropEntry(victim);
    }
}

HttpCache::IndexEntry* HttpCache::findEntry(u64 hash)
{
    IndexEntry* entry = m_index.find(hash);
    if (!entry && m_writeThread.isRunning()) {
        commitReadyWrites(false);
        entry = m_index.find(hash);
    }
    return entry;
}

bool HttpCache::contains(StringView key)
{
    return m_open && findEntry(hashKey(key));
}

CacheReader* HttpCache::openEntry(StringView key)
{
    if (!m_open)
        return nullptr;
    u64 hash = hashKey(key);
    IndexEntry* entry = findEntry(hash);
    if (!entry)
        return nullptr;
    void* storage = memory::tryAllocate(Pool::Network, sizeof(CacheReader));
    if (!storage)
        return nullptr;
    CacheReader* reader = constructAt<CacheReader>(storage);
    reader->m_cache = this;
    reader->m_hash = hash;
    bool ok = false;
    if (entry->memory) {
        CacheReader::MemoryEntry* memoryEntry = entry->memory;
        if (parseMetadata(memoryEntry->metadata.data(), memoryEntry->metadata.size(), key, reader->m_metadata)) {
            reader->m_memory = memoryEntry;
            reader->m_bodyLength = memoryEntry->bodyLength;
            ++memoryEntry->references;
            ok = true;
        }
    } else if (m_onDisk) {
        if (openBody(*reader)) {
            i64 size = reader->m_file.size();
            u8 trailer[kTrailerSize];
            if (size >= static_cast<i64>(kTrailerSize) && reader->m_file.readExactlyAt(static_cast<u64>(size) - kTrailerSize, trailer, kTrailerSize)) {
                u32 bodyLength = getU32(trailer);
                u32 metadataLength = getU32(trailer + 4);
                u32 checksum = getU32(trailer + 8);
                u32 magic = getU32(trailer + 12);
                if (magic == kEntryMagic && metadataLength <= kMaximumMetadataSize && static_cast<u64>(bodyLength) + metadataLength + kTrailerSize == static_cast<u64>(size)) {
                    Vector<u8, Pool::Network> blob;
                    u8* bytes = blob.appendUninitialized(metadataLength);
                    if (reader->m_file.readExactlyAt(bodyLength, bytes, metadataLength) && hashBytes(bytes, metadataLength) == checksum && parseMetadata(bytes, metadataLength, key, reader->m_metadata)) {
                        reader->m_bodyLength = bodyLength;
                        if (entry->size != static_cast<u32>(size)) {
                            m_size = m_size - entry->size + static_cast<usize>(size);
                            entry->size = static_cast<u32>(size);
                        }
                        ok = true;
                    }
                }
            }
        }
    }
    if (!ok) {
        destroyAt(reader);
        memory::deallocate(Pool::Network, reader, sizeof(CacheReader));
        dropEntry(hash);
        return nullptr;
    }
    reader->m_file.close();
    m_readers.push(reader);
    touch(*m_index.find(hash));
    return reader;
}

void HttpCache::closeEntry(CacheReader* reader)
{
    if (!reader)
        return;
    for (usize index = 0; index < m_readers.size(); ++index) {
        if (m_readers[index] == reader) {
            m_readers.removeUnordered(index);
            break;
        }
    }
    if (CacheReader::MemoryEntry* entry = reader->m_memory) {
        --entry->references;
        if (!entry->linked)
            releaseMemoryEntry(entry);
    }
    destroyAt(reader);
    memory::deallocate(Pool::Network, reader, sizeof(CacheReader));
}

CacheWriter* HttpCache::createEntry(StringView key, const CacheMetadata& metadata)
{
    if (!m_open)
        return nullptr;
    void* storage = memory::tryAllocate(Pool::Network, sizeof(CacheWriter));
    if (!storage)
        return nullptr;
    CacheWriter* writer = constructAt<CacheWriter>(storage);
    writer->m_hash = hashKey(key);
    writer->m_limit = m_maximumEntry;
    writer->m_onDisk = m_onDisk;
    writer->m_serial = ++m_serial;
    bool ok = serializeMetadata(key, metadata, writer->m_metadata);
    if (ok && m_onDisk) {
        char suffix[16];
        snprintf(suffix, sizeof(suffix), ".%u.tmp", static_cast<unsigned>(writer->m_serial));
        char path[1024];
        ok = entryPath(writer->m_hash, suffix, path, sizeof(path)) && writer->m_file.create(path);
    }
    if (!ok) {
        resetWriter(writer);
        return nullptr;
    }
    return writer;
}

void HttpCache::resetWriter(CacheWriter* writer)
{
    if (writer->m_onDisk && writer->m_file.isOpen()) {
        writer->m_file.close();
        char suffix[16];
        snprintf(suffix, sizeof(suffix), ".%u.tmp", static_cast<unsigned>(writer->m_serial));
        char path[1024];
        if (entryPath(writer->m_hash, suffix, path, sizeof(path)))
            platform::removeFile(path);
    }
    if (writer->m_buffer)
        memory::deallocate(Pool::Network, writer->m_buffer, writer->m_capacity);
    destroyAt(writer);
    memory::deallocate(Pool::Network, writer, sizeof(CacheWriter));
}

void HttpCache::discardEntry(CacheWriter* writer)
{
    if (writer)
        resetWriter(writer);
}

bool HttpCache::storeBytecode(StringView key, const u8* tag, usize tagSize, const u8* data, usize length)
{
    if (!m_open || tagSize > m_maximumEntry || length > m_maximumEntry - tagSize)
        return false;
    const usize size = length + tagSize;
    if (m_onDisk) {
        constexpr usize budget = kMaximumEntrySize;
        platform::MutexLocker locker(m_writeMutex);
        if (size > budget - m_pendingBytes || m_pendingWrites.size() + m_written.size() >= 32)
            return false;
    }
    CacheMetadata metadata;
    metadata.status = 200;
    auto* writer = createEntry(key, metadata);
    if (!writer)
        return false;
    if (!m_onDisk) {
        if (writer->append(tag, tagSize) && writer->append(data, length))
            return commitEntry(writer);
        discardEntry(writer);
        return false;
    }
    auto* bytes = static_cast<u8*>(memory::tryAllocate(Pool::Network, size));
    if (!bytes) {
        discardEntry(writer);
        return false;
    }
    if (!m_writeThread.isRunning() && !m_writeThread.start(writeBodies, this, 256u << 10, "mh-cache")) {
        memory::deallocate(Pool::Network, bytes, size);
        discardEntry(writer);
        return false;
    }
    memcpy(bytes, tag, tagSize);
    memcpy(bytes + tagSize, data, length);
    {
        platform::MutexLocker locker(m_writeMutex);
        m_pendingBytes += size;
        m_pendingWrites.push({ writer, bytes, size });
        m_writeWake.signal();
    }
    return true;
}

void HttpCache::writeBodies(void* context)
{
    auto& cache = *static_cast<HttpCache*>(context);
    for (;;) {
        PendingWrite job;
        {
            platform::MutexLocker locker(cache.m_writeMutex);
            while (!cache.m_stoppingWrites && cache.m_pendingWrites.isEmpty())
                cache.m_writeWake.wait(cache.m_writeMutex);
            if (cache.m_pendingWrites.isEmpty())
                return;
            job = cache.m_pendingWrites[0];
            cache.m_pendingWrites.remove(0);
        }
        job.writer->append(job.bytes, job.size);
        memory::deallocate(Pool::Network, job.bytes, job.size);
        bool notify;
        {
            platform::MutexLocker locker(cache.m_writeMutex);
            cache.m_pendingBytes -= job.size;
            cache.m_written.push(job.writer);
            notify = !cache.m_publicationPosted && !cache.m_stoppingWrites;
            if (notify)
                cache.m_publicationPosted = true;
        }
        if (notify)
            cache.m_loop.post(publishWrites, &cache);
    }
}

void HttpCache::publishWrites(void* context)
{
    static_cast<HttpCache*>(context)->commitReadyWrites(true);
}

void HttpCache::commitReadyWrites(bool notified)
{
    Vector<CacheWriter*, Pool::Network> ready;
    {
        platform::MutexLocker locker(m_writeMutex);
        swap(ready, m_written);
        if (notified)
            m_publicationPosted = false;
    }
    for (auto* writer : ready) {
        const usize size = writer->bodyLength();
        if (!commitEntry(writer))
            platform::trace::event("js.cache.commit_error", platform::trace::navigation(), "bytes=%zu", size);
    }
}

void HttpCache::finishWrites(bool discard)
{
    if (!m_writeThread.isRunning())
        return;
    {
        platform::MutexLocker locker(m_writeMutex);
        m_stoppingWrites = true;
        m_writeWake.signal();
    }
    m_writeThread.join();
    m_loop.cancelPosted(publishWrites, this);
    m_publicationPosted = false;
    m_stoppingWrites = false;
    if (discard) {
        for (auto* writer : m_written)
            discardEntry(writer);
        m_written.clear();
    } else {
        commitReadyWrites(false);
    }
}

bool HttpCache::commitEntry(CacheWriter* writer)
{
    if (!writer)
        return false;
    if (writer->m_failed || !m_open) {
        resetWriter(writer);
        return false;
    }
    u64 hash = writer->m_hash;
    usize metadataLength = writer->m_metadata.size();
    usize total = writer->m_bodyLength + metadataLength + kTrailerSize;
    if (writer->m_onDisk) {
        u8 trailer[kTrailerSize];
        putU32(trailer, static_cast<u32>(writer->m_bodyLength));
        putU32(trailer + 4, static_cast<u32>(metadataLength));
        putU32(trailer + 8, hashBytes(writer->m_metadata.data(), metadataLength));
        putU32(trailer + 12, kEntryMagic);
        char suffix[16];
        snprintf(suffix, sizeof(suffix), ".%u.tmp", static_cast<unsigned>(writer->m_serial));
        char temporary[1024];
        char final[1024];
        bool ok = writer->m_file.writeAll(writer->m_metadata.data(), metadataLength) && writer->m_file.writeAll(trailer, kTrailerSize);
        writer->m_file.close();
        retainBodies(hash);
        ok = ok && entryPath(hash, suffix, temporary, sizeof(temporary)) && entryPath(hash, "", final, sizeof(final)) && platform::renameFile(temporary, final);
        if (!ok) {
            if (entryPath(hash, suffix, temporary, sizeof(temporary)))
                platform::removeFile(temporary);
            resetWriter(writer);
            return false;
        }
        resetWriter(writer);
        insert(hash, static_cast<u32>(total), nullptr);
        return true;
    }
    void* storage = memory::tryAllocate(Pool::Network, sizeof(CacheReader::MemoryEntry));
    if (!storage) {
        resetWriter(writer);
        return false;
    }
    u8* body = writer->m_buffer;
    if (body && writer->m_capacity != writer->m_bodyLength) {
        body = static_cast<u8*>(memory::tryReallocate(Pool::Network, writer->m_buffer, writer->m_capacity, writer->m_bodyLength));
        if (!body) {
            memory::deallocate(Pool::Network, storage, sizeof(CacheReader::MemoryEntry));
            resetWriter(writer);
            return false;
        }
        writer->m_buffer = body;
        writer->m_capacity = writer->m_bodyLength;
    }
    CacheReader::MemoryEntry* entry = constructAt<CacheReader::MemoryEntry>(storage);
    entry->body = body;
    entry->bodyLength = writer->m_bodyLength;
    entry->metadata = move(writer->m_metadata);
    entry->references = 0;
    entry->linked = true;
    writer->m_buffer = nullptr;
    writer->m_capacity = 0;
    resetWriter(writer);
    insert(hash, static_cast<u32>(total), entry);
    return true;
}

bool HttpCache::updateMetadata(StringView key, const CacheMetadata& metadata)
{
    if (!m_open)
        return false;
    u64 hash = hashKey(key);
    IndexEntry* entry = m_index.find(hash);
    if (!entry)
        return false;
    Vector<u8, Pool::Network> blob;
    if (!serializeMetadata(key, metadata, blob)) {
        dropEntry(hash);
        return false;
    }
    if (entry->memory) {
        usize total = entry->memory->bodyLength + blob.size() + kTrailerSize;
        entry->memory->metadata = move(blob);
        m_size = m_size - entry->size + total;
        entry->size = static_cast<u32>(total);
        touch(*entry);
        return true;
    }
    char path[1024];
    platform::File file;
    bool ok = entryPath(hash, "", path, sizeof(path)) && file.openForUpdate(path);
    i64 size = ok ? file.size() : -1;
    u8 trailer[kTrailerSize];
    ok = ok && size >= static_cast<i64>(kTrailerSize) && file.readExactlyAt(static_cast<u64>(size) - kTrailerSize, trailer, kTrailerSize) && getU32(trailer + 12) == kEntryMagic;
    u32 bodyLength = ok ? getU32(trailer) : 0;
    ok = ok && static_cast<u64>(bodyLength) + getU32(trailer + 4) + kTrailerSize == static_cast<u64>(size);
    if (ok) {
        putU32(trailer + 4, static_cast<u32>(blob.size()));
        putU32(trailer + 8, hashBytes(blob.data(), blob.size()));
        ok = file.truncate(bodyLength) && file.writeAllAt(bodyLength, blob.data(), blob.size()) && file.writeAllAt(bodyLength + blob.size(), trailer, kTrailerSize);
    }
    file.close();
    if (!ok) {
        dropEntry(hash);
        return false;
    }
    usize total = bodyLength + blob.size() + kTrailerSize;
    m_size = m_size - entry->size + total;
    entry->size = static_cast<u32>(total);
    touch(*entry);
    return true;
}

void HttpCache::removeEntry(StringView key)
{
    if (m_open)
        dropEntry(hashKey(key));
}

void HttpCache::clear()
{
    finishWrites(true);
    Vector<u64, Pool::Network> hashes;
    m_index.forEach([&](u64 hash, const IndexEntry&) { hashes.push(hash); });
    for (u64 hash : hashes)
        dropEntry(hash);
    m_size = 0;
}

}
