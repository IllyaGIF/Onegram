#include "script/idb_store.h"

#include "base/hash_map.h"
#include "base/ref.h"
#include "platform/file.h"
#include "platform/thread.h"
#include "platform/trace.h"
#include "script/private_storage.h"

#include <errno.h>
#include <mbedtls/sha256.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

namespace mh::script {

namespace {

constexpr usize kMaximumBytes = 8u << 20;
constexpr usize kMaximumWebStorageBytes = 40u << 20;
constexpr usize kMaximumJournalBytes = (4u << 20) + (64u << 10);
constexpr u8 kMagic[] = { 'M', 'H', 'I', 'D', 'B', 1, 0, 0 };
constexpr usize kHeaderSize = sizeof(kMagic) + 4;

bool hashName(StringView name, char (&hash)[65])
{
    u8 digest[32];
    if (mbedtls_sha256(reinterpret_cast<const u8*>(name.data()), name.length(), digest, 0))
        return false;
    constexpr char digits[] = "0123456789abcdef";
    for (usize index = 0; index < sizeof(digest); ++index) {
        hash[index * 2] = digits[digest[index] >> 4];
        hash[index * 2 + 1] = digits[digest[index] & 15];
    }
    hash[64] = 0;
    return true;
}

bool storePath(const char* profile, StringView origin, char* result, usize capacity, bool webStorage)
{
    if (!profile || !profile[0] || origin == "null")
        return false;
    char directory[700];
    int length = snprintf(directory, sizeof(directory), "%s/%s", profile, webStorage ? "web-storage" : "indexeddb");
    if (length < 0 || static_cast<usize>(length) >= sizeof(directory) || !makeStorageDirectory(directory))
        return false;
    char hash[65];
    if (!hashName(origin, hash))
        return false;
    length = snprintf(result, capacity, "%s/%s", directory, hash);
    return length >= 0 && static_cast<usize>(length) < capacity;
}

bool connectionPath(const char* profile, StringView origin, StringView database, const char* suffix, char (&result)[900])
{
    char path[800], hash[65];
    if (!storePath(profile, origin, path, sizeof(path), false) || !hashName(database, hash))
        return false;
    int length = snprintf(result, sizeof(result), "%s.%s.%s", path, hash, suffix);
    return length >= 0 && static_cast<usize>(length) < sizeof(result);
}

class StoreLock {
public:
    StoreLock() = default;
    StoreLock(const StoreLock&) = delete;
    StoreLock& operator=(const StoreLock&) = delete;

    bool acquire(const char* path)
    {
        char name[820];
        int length = snprintf(name, sizeof(name), "%s.lock", path);
        if (length < 0 || static_cast<usize>(length) >= sizeof(name))
            return false;
        m_descriptor = tryLockStorageFile(name, false);
        return m_descriptor >= 0;
    }

    void release()
    {
        unlockStorageFile(m_descriptor);
        m_descriptor = -1;
    }

    ~StoreLock() { release(); }

private:
    int m_descriptor { -1 };
};

bool readHeader(const char* path, StorageFile& file, usize limit, u32& revision, usize& length)
{
    revision = 0;
    length = 0;
    if (!file.openForReading(path))
        return errno == ENOENT;
    i64 size = file.size();
    u8 header[kHeaderSize];
    if (size <= static_cast<i64>(kHeaderSize) || static_cast<u64>(size) > limit
        || !file.readExactlyAt(0, header, sizeof(header)) || memcmp(header, kMagic, sizeof(kMagic)))
        return false;
    length = static_cast<usize>(size) - kHeaderSize;
    for (usize index = 0; index < 4; ++index)
        revision |= static_cast<u32>(header[sizeof(kMagic) + index]) << (index * 8);
    return revision != 0;
}

struct StoreState {
    StorageFile snapshot;
    StorageFile journal;
    char journalPath[820] {};
    u32 snapshotRevision { 0 };
    u32 journalRevision { 0 };
    usize snapshotLength { 0 };
    usize journalLength { 0 };

    bool open(const char* path, bool webStorage)
    {
        if (webStorage) {
            int length = snprintf(journalPath, sizeof(journalPath), "%s.changes", path);
            if (length < 0 || static_cast<usize>(length) >= sizeof(journalPath)
                || !readHeader(journalPath, journal, kMaximumJournalBytes, journalRevision, journalLength))
                return false;
        }
        if (!readHeader(path, snapshot, webStorage ? kMaximumWebStorageBytes : kMaximumBytes, snapshotRevision, snapshotLength))
            return false;
        return !journalRevision || snapshotRevision != 0;
    }

    u32 revision() const
    {
        return journalRevision > snapshotRevision ? journalRevision : snapshotRevision;
    }
};

bool publishStorage(const char* path, u32 revision, const u8* data, usize length)
{
    u8 header[kHeaderSize];
    memcpy(header, kMagic, sizeof(kMagic));
    for (usize index = 0; index < 4; ++index)
        header[sizeof(kMagic) + index] = static_cast<u8>(revision >> (index * 8));
    return writeStorageFile(path, header, sizeof(header), data, length);
}

bool isForeignPayload(js::Context* context, const StorageFile& file, usize length)
{
    u8 start[2];
    const usize available = min(length, sizeof(start));
    return available && file.readExactlyAt(kHeaderSize, start, available) && !js::canDeserialize(context, start, available);
}

js::Value readPayload(js::Context* context, const StorageFile& file, usize length)
{
    if (!length || isForeignPayload(context, file, length))
        return js::newArray(context);
    Vector<u8> bytes;
    if (!file.readExactlyAt(kHeaderSize, bytes.appendUninitialized(length), length))
        return js::throwInternalError(context, "Unable to read storage data");
    return js::deserialize(context, bytes.data(), length);
}

constexpr u8 kWebStorageMagic[] = { 'M', 'H', 'W', 'S', 1, 0, 0, 0 };
constexpr usize kWebStorageQuota = 4u << 20;
constexpr usize kWebStorageEntryCost = 16;
constexpr usize kWebStorageIdleAreas = 4;
constexpr usize kWebStorageLogFloor = 256u << 10;
constexpr usize kWebStorageRecordHeader = 8;

enum class StorageRecord : u8 {
    Set,
    Remove,
    Clear,
};

enum class StorageStatus : u8 {
    Changed,
    Unchanged,
    ReadOnly,
    Quota,
    Unpersisted,
    OutOfMemory,
};

u32 loadWord(const u8* bytes)
{
    return static_cast<u32>(bytes[0]) | static_cast<u32>(bytes[1]) << 8 | static_cast<u32>(bytes[2]) << 16 | static_cast<u32>(bytes[3]) << 24;
}

void storeWord(u8* bytes, u32 value)
{
    for (usize index = 0; index < 4; ++index)
        bytes[index] = static_cast<u8>(value >> (index * 8));
}

void appendWord(Vector<u8>& output, u32 value)
{
    storeWord(output.appendUninitialized(4), value);
}

struct TextView {
    const u8* data;
    u32 length;
    u32 hash;
    bool wide;

    usize byteLength() const { return wide ? static_cast<usize>(length) * 2 : length; }

    bool operator==(const TextView& other) const
    {
        return length == other.length && wide == other.wide && !memcmp(data, other.data, byteLength());
    }
};

struct TextViewHash {
    static u32 hash(const TextView& text) { return text.hash; }
    static bool equal(const TextView& a, const TextView& b) { return a == b; }
};

TextView textView(const void* data, u32 length, bool wide)
{
    const usize bytes = wide ? static_cast<usize>(length) * 2 : length;
    return { static_cast<const u8*>(data), length, hashBytes(data, bytes, wide), wide };
}

bool isAscii(const u8* data, usize length)
{
    for (usize index = 0; index < length; ++index) {
        if (data[index] >= 0x80)
            return false;
    }
    return true;
}

bool isCanonical(const TextView& text)
{
    if (!text.wide)
        return isAscii(text.data, text.length);
    for (u32 index = 0; index < text.length; ++index) {
        if ((text.data[index * 2] | text.data[index * 2 + 1] << 8) >= 0x80)
            return true;
    }
    return false;
}

void appendText(Vector<u8>& output, const TextView& text)
{
    appendWord(output, text.length << 1 | static_cast<u32>(text.wide));
    output.append(text.data, text.byteLength());
}

struct ByteReader {
    const u8* cursor;
    const u8* end;

    bool readWord(u32& value)
    {
        if (end - cursor < 4)
            return false;
        value = loadWord(cursor);
        cursor += 4;
        return true;
    }

    bool readByte(u8& value)
    {
        if (cursor == end)
            return false;
        value = *cursor++;
        return true;
    }

    bool readText(TextView& text)
    {
        u32 header;
        if (!readWord(header))
            return false;
        const bool wide = header & 1;
        const u32 length = header >> 1;
        const usize bytes = wide ? static_cast<usize>(length) * 2 : length;
        if (static_cast<usize>(end - cursor) < bytes)
            return false;
        text = textView(cursor, length, wide);
        cursor += bytes;
        return isCanonical(text);
    }
};

class ScriptText {
public:
    explicit ScriptText(js::Context* context)
        : m_context(context)
    {
    }

    ~ScriptText()
    {
        js::freeCString(m_context, m_narrow);
        js::freeCStringUtf16(m_context, m_wide);
    }

    ScriptText(const ScriptText&) = delete;
    ScriptText& operator=(const ScriptText&) = delete;

    bool read(js::Value value)
    {
        size_t length = 0;
        m_narrow = js::toCStringLen(m_context, &length, value);
        if (!m_narrow)
            return false;
        if (isAscii(reinterpret_cast<const u8*>(m_narrow), length)) {
            m_view = textView(m_narrow, static_cast<u32>(length), false);
            return true;
        }
        js::freeCString(m_context, m_narrow);
        m_narrow = nullptr;
        m_wide = js::toCStringUtf16(m_context, &length, value);
        if (!m_wide)
            return false;
        m_view = textView(m_wide, static_cast<u32>(length), true);
        return true;
    }

    const TextView& view() const { return m_view; }

private:
    js::Context* m_context;
    const char* m_narrow { nullptr };
    const uint16_t* m_wide { nullptr };
    TextView m_view {};
};

}

struct StorageText {
    AtomicRefCount refCount { 1 };
    u32 length;
    u32 hash;
    bool wide;

    TextView view() const { return { reinterpret_cast<const u8*>(this + 1), length, hash, wide }; }

    static Ref<StorageText> create(const TextView& text)
    {
        void* allocation = memory::tryAllocate(Pool::Base, sizeof(StorageText) + text.byteLength());
        if (!allocation)
            return {};
        auto* stored = constructAt<StorageText>(allocation);
        stored->length = text.length;
        stored->hash = text.hash;
        stored->wide = text.wide;
        memcpy(static_cast<void*>(stored + 1), text.data, text.byteLength());
        return Ref<StorageText>::adopt(stored);
    }

    static void destroy(StorageText* text)
    {
        const usize size = sizeof(StorageText) + text->view().byteLength();
        destroyAt(text);
        memory::deallocate(Pool::Base, text, size);
    }
};

struct WebStorageArea {
    struct Entry {
        Ref<StorageText> key;
        Ref<StorageText> value;
    };

    Vector<Entry> entries;
    HashMap<TextView, u32, TextViewHash> indices;
    Vector<u8> pending;
    StoreLock lock;
    char path[800] {};
    char logPath[810] {};
    char legacyPath[820] {};
    u64 logLength { 0 };
    u64 lastUse { 0 };
    usize snapshotLength { 0 };
    usize size { 0 };
    u32 revision { 0 };
    u32 committed { 0 };
    u32 references { 0 };
    bool persistent { false };
    bool locked { false };
    bool rewrite { false };
    bool failed { false };
    bool busy { false };
    bool discarded { false };

    bool isClean() const { return !busy && !rewrite && !failed && pending.isEmpty() && committed == revision; }
};

namespace {

usize entryCost(const StorageText& key, const StorageText& value)
{
    return static_cast<usize>(key.length) + value.length + kWebStorageEntryCost;
}

void storeEntry(WebStorageArea& area, Ref<StorageText> key, Ref<StorageText> value)
{
    if (u32* index = area.indices.find(key->view())) {
        auto& entry = area.entries[*index];
        area.size = area.size - entry.value->length + value->length;
        entry.value = move(value);
        return;
    }
    area.size += entryCost(*key, *value);
    area.indices.set(key->view(), static_cast<u32>(area.entries.size()));
    area.entries.push({ move(key), move(value) });
}

void eraseEntry(WebStorageArea& area, u32 index)
{
    area.size -= entryCost(*area.entries[index].key, *area.entries[index].value);
    area.indices.remove(area.entries[index].key->view());
    area.entries.remove(index);
    for (usize next = index; next < area.entries.size(); ++next)
        area.indices.set(area.entries[next].key->view(), static_cast<u32>(next));
}

void clearEntries(WebStorageArea& area)
{
    area.indices.clear();
    area.entries.clear();
    area.size = 0;
}

bool storeText(WebStorageArea& area, const TextView& key, const TextView& value)
{
    auto storedKey = StorageText::create(key);
    auto storedValue = StorageText::create(value);
    if (!storedKey || !storedValue)
        return false;
    storeEntry(area, move(storedKey), move(storedValue));
    return true;
}

bool parseSnapshot(WebStorageArea& area, const u8* data, usize length)
{
    ByteReader reader { data, data + length };
    u32 count;
    if (!reader.readWord(count))
        return false;
    for (u32 index = 0; index < count; ++index) {
        TextView key, value;
        if (!reader.readText(key) || !reader.readText(value) || area.indices.contains(key) || !storeText(area, key, value))
            return false;
    }
    return reader.cursor == reader.end;
}

bool applyRecord(WebStorageArea& area, u8 type, ByteReader& reader)
{
    TextView key, value;
    switch (static_cast<StorageRecord>(type)) {
    case StorageRecord::Set:
        return reader.readText(key) && reader.readText(value) && reader.cursor == reader.end && storeText(area, key, value);
    case StorageRecord::Remove:
        if (!reader.readText(key) || reader.cursor != reader.end)
            return false;
        if (const u32* index = area.indices.find(key))
            eraseEntry(area, *index);
        return true;
    case StorageRecord::Clear:
        if (reader.cursor != reader.end)
            return false;
        clearEntries(area);
        return true;
    }
    return false;
}

void replayLog(WebStorageArea& area, const u8* data, usize length)
{
    usize offset = 0;
    while (length - offset >= kWebStorageRecordHeader) {
        const u32 body = loadWord(data + offset);
        const u8* start = data + offset + kWebStorageRecordHeader;
        if (body > length - offset - kWebStorageRecordHeader || hashBytes(start, body) != loadWord(data + offset + 4))
            break;
        ByteReader reader { start, start + body };
        u32 revision;
        u8 type;
        if (!reader.readWord(revision) || !reader.readByte(type) || revision > area.revision + 1)
            break;
        if (revision == area.revision + 1) {
            if (!applyRecord(area, type, reader))
                break;
            area.revision = revision;
        }
        offset += kWebStorageRecordHeader + body;
    }
    area.logLength = offset;
}

void appendRecord(WebStorageArea& area, StorageRecord type, const TextView* key, const TextView* value)
{
    if (!area.persistent || area.rewrite)
        return;
    auto& output = area.pending;
    const usize start = output.size();
    output.appendUninitialized(kWebStorageRecordHeader);
    appendWord(output, area.revision);
    output.push(static_cast<u8>(type));
    if (key)
        appendText(output, *key);
    if (value)
        appendText(output, *value);
    const usize body = output.size() - start - kWebStorageRecordHeader;
    storeWord(output.data() + start, static_cast<u32>(body));
    storeWord(output.data() + start + 4, hashBytes(output.data() + start + kWebStorageRecordHeader, body));
    if (output.size() > kMaximumJournalBytes) {
        area.pending = Vector<u8>();
        area.rewrite = true;
    }
}

bool readLength(js::Context* context, js::Value array, int64_t& length)
{
    if (!js::isArray(array)) {
        js::throwDOMException(context, "UnknownError", "Inconsistent storage data.");
        return false;
    }
    return js::length(context, array, &length) == 0;
}

bool migrateEntries(js::Context* context, WebStorageArea& area, js::Value data)
{
    js::Value marker = js::element(context, data, 0);
    if (js::isException(marker))
        return false;
    const bool versioned = js::isStrictEqual(context, marker, js::newInt32(context, 1));
    js::Value entries = versioned ? js::element(context, data, 1) : data;
    int64_t count = 0;
    bool success = !js::isException(entries) && readLength(context, entries, count);
    for (int64_t index = 0; success && index < count; ++index) {
        js::Value entry = js::element(context, entries, static_cast<u32>(index));
        js::Value key = js::isException(entry) ? js::kException : js::element(context, entry, 0);
        js::Value value = js::isException(key) ? js::kException : js::element(context, entry, 1);
        ScriptText keyText(context), valueText(context);
        success = !js::isException(value) && keyText.read(key) && valueText.read(value);
        if (success && !storeText(area, keyText.view(), valueText.view())) {
            js::throwOutOfMemory(context);
            success = false;
        }
    }
    return success;
}

bool migrateJournal(js::Context* context, WebStorageArea& area, js::Value changes, u32 base, u32 revision)
{
    int64_t count = 0;
    if (!readLength(context, changes, count))
        return false;
    if (count != static_cast<int64_t>(revision - base) || count > 256) {
        js::throwDOMException(context, "UnknownError", "Inconsistent storage journal.");
        return false;
    }
    bool success = true;
    for (int64_t index = 0; success && index < count; ++index) {
        js::Value change = js::element(context, changes, static_cast<u32>(index));
        js::Value sequence = js::isException(change) ? js::kException : js::element(context, change, 0);
        js::Value key = js::isException(sequence) ? js::kException : js::element(context, change, 2);
        js::Value value = js::isException(key) ? js::kException : js::element(context, change, 3);
        u32 current = 0;
        success = !js::isException(value) && js::toUint32(context, &current, sequence) == 0;
        if (success && (current != base + index + 1 || !js::isString(key) || (!js::isString(value) && !js::isNull(value)))) {
            js::throwDOMException(context, "UnknownError", "Inconsistent storage journal.");
            success = false;
        }
        ScriptText keyText(context), valueText(context);
        success = success && keyText.read(key) && (js::isNull(value) || valueText.read(value));
        if (success && js::isNull(value)) {
            const u32* existing = area.indices.find(keyText.view());
            if (!existing) {
                js::throwDOMException(context, "UnknownError", "Inconsistent storage journal.");
                success = false;
            } else {
                eraseEntry(area, *existing);
            }
        } else if (success && !storeText(area, keyText.view(), valueText.view())) {
            js::throwOutOfMemory(context);
            success = false;
        }
    }
    return success;
}

bool migrateLegacy(js::Context* context, WebStorageArea& area)
{
    StoreState state;
    if (!state.open(area.path, true))
        return false;
    platform::trace::Scope timing("storage.migrate");
    js::Value snapshot = readPayload(context, state.snapshot, state.snapshotLength);
    if (js::isException(snapshot))
        return false;
    bool success = migrateEntries(context, area, snapshot);
    const bool foreign = isForeignPayload(context, state.snapshot, state.snapshotLength) || isForeignPayload(context, state.journal, state.journalLength);
    if (success && !foreign && state.journalRevision > state.snapshotRevision) {
        js::Value changes = readPayload(context, state.journal, state.journalLength);
        success = !js::isException(changes) && migrateJournal(context, area, changes, state.snapshotRevision, state.journalRevision);
    }
    area.revision = state.revision();
    return success;
}

bool loadArea(js::Context* context, WebStorageArea& area)
{
    platform::trace::Scope timing("storage.read");
    clearEntries(area);
    area.revision = 0;
    area.logLength = 0;
    area.snapshotLength = 0;
    area.rewrite = false;
    Vector<u8> contents;
    platform::FileResult result = platform::readFile(area.path, contents, kMaximumWebStorageBytes);
    if (result == platform::FileResult::Ok && contents.size() >= kHeaderSize
        && !memcmp(contents.data(), kWebStorageMagic, sizeof(kWebStorageMagic))) {
        area.revision = loadWord(contents.data() + sizeof(kWebStorageMagic));
        if (!parseSnapshot(area, contents.data() + kHeaderSize, contents.size() - kHeaderSize))
            return false;
        area.snapshotLength = contents.size();
    } else if (result == platform::FileResult::Ok) {
        if (!migrateLegacy(context, area))
            return false;
        area.rewrite = true;
    } else if (result != platform::FileResult::NotFound) {
        return false;
    }
    contents = Vector<u8>();
    result = platform::readFile(area.logPath, contents, kMaximumWebStorageBytes + kMaximumJournalBytes);
    if (result == platform::FileResult::Ok)
        replayLog(area, contents.data(), contents.size());
    else if (result != platform::FileResult::NotFound)
        return false;
    area.committed = area.revision;
    platform::trace::event("storage.loaded", platform::trace::navigation(), "entries=%zu size=%zu revision=%u log=%llu migrated=%d",
        area.entries.size(), area.size, area.revision, static_cast<unsigned long long>(area.logLength), area.rewrite);
    return true;
}

bool writeSnapshot(WebStorageArea& area, u32 revision, const Vector<WebStorageArea::Entry>& entries)
{
    Vector<u8> payload;
    appendWord(payload, static_cast<u32>(entries.size()));
    for (const auto& entry : entries) {
        appendText(payload, entry.key->view());
        appendText(payload, entry.value->view());
    }
    u8 header[kHeaderSize];
    memcpy(header, kWebStorageMagic, sizeof(kWebStorageMagic));
    storeWord(header + sizeof(kWebStorageMagic), revision);
    if (!platform::writeFileAtomically(area.path, header, sizeof(header), payload.data(), payload.size()))
        return false;
    area.snapshotLength = sizeof(header) + payload.size();
    if (!platform::removeFile(area.legacyPath)) {
        const int error = errno;
        platform::trace::event("storage.cleanup_failed", platform::trace::navigation(), "errno=%d", error);
    }
    platform::File log;
    if (log.openForUpdate(area.logPath) && !log.truncate(0)) {
        const int error = errno;
        platform::trace::event("storage.cleanup_failed", platform::trace::navigation(), "errno=%d", error);
    }
    area.logLength = 0;
    return true;
}

bool appendLog(WebStorageArea& area, const Vector<u8>& records)
{
    platform::File log;
    if ((!log.openForUpdate(area.logPath) && !log.create(area.logPath)) || !log.truncate(area.logLength)
        || !log.writeAllAt(area.logLength, records.data(), records.size()) || !log.sync())
        return false;
    area.logLength += records.size();
    return true;
}

bool isUnchanged(const WebStorageArea& area, WebStorageCommand command, const TextView& key, const TextView& value)
{
    if (command == WebStorageCommand::Clear)
        return area.entries.isEmpty();
    const u32* index = area.indices.find(key);
    if (command == WebStorageCommand::Remove)
        return !index;
    return index && area.entries[*index].value->view() == value;
}

StorageStatus applyChange(WebStorageArea& area, WebStorageCommand command, const TextView& key, const TextView& value,
    Ref<StorageText>& previous)
{
    const u32* index = command == WebStorageCommand::Clear ? nullptr : area.indices.find(key);
    if (command == WebStorageCommand::Set) {
        if (index && area.entries[*index].value->view() == value)
            return StorageStatus::Unchanged;
        const usize existing = index ? entryCost(*area.entries[*index].key, *area.entries[*index].value) : 0;
        const usize cost = static_cast<usize>(key.length) + value.length + kWebStorageEntryCost;
        if (area.size - existing + cost > kWebStorageQuota)
            return StorageStatus::Quota;
        auto storedKey = index ? area.entries[*index].key : StorageText::create(key);
        auto storedValue = StorageText::create(value);
        if (!storedKey || !storedValue)
            return StorageStatus::OutOfMemory;
        if (index)
            previous = area.entries[*index].value;
        ++area.revision;
        appendRecord(area, StorageRecord::Set, &key, &value);
        storeEntry(area, move(storedKey), move(storedValue));
        return StorageStatus::Changed;
    }
    if (command == WebStorageCommand::Remove) {
        if (!index)
            return StorageStatus::Unchanged;
        const u32 position = *index;
        previous = area.entries[position].value;
        ++area.revision;
        appendRecord(area, StorageRecord::Remove, &key, nullptr);
        eraseEntry(area, position);
        return StorageStatus::Changed;
    }
    if (area.entries.isEmpty())
        return StorageStatus::Unchanged;
    ++area.revision;
    appendRecord(area, StorageRecord::Clear, nullptr, nullptr);
    clearEntries(area);
    return StorageStatus::Changed;
}

class WebStorageAreas {
public:
    ~WebStorageAreas()
    {
        if (m_thread.isRunning()) {
            if (!flush(nullptr))
                platform::trace::event("storage.shutdown_failed", platform::trace::navigation());
            {
                platform::MutexLocker locker(m_mutex);
                m_stopping = true;
                m_wake.signal();
            }
            m_thread.join();
        }
        for (WebStorageArea* area : m_areas)
            destroy(area);
    }

    platform::Mutex& mutex() { return m_mutex; }

    WebStorageArea* acquire(js::Context* context, const char* path)
    {
        {
            platform::MutexLocker locker(m_mutex);
            if (WebStorageArea* area = find(path)) {
                ++area->references;
                return area;
            }
        }
        auto* area = create();
        if (isPrivatePath(path)) {
            memcpy(area->path, path, strlen(path) + 1);
            area->references = 1;
            platform::MutexLocker locker(m_mutex);
            m_areas.push(area);
            return area;
        }
        area->persistent = true;
        const int logLength = snprintf(area->logPath, sizeof(area->logPath), "%s.log", path);
        const int legacyLength = snprintf(area->legacyPath, sizeof(area->legacyPath), "%s.changes", path);
        if (logLength < 0 || static_cast<usize>(logLength) >= sizeof(area->logPath)
            || legacyLength < 0 || static_cast<usize>(legacyLength) >= sizeof(area->legacyPath)) {
            destroy(area);
            return nullptr;
        }
        memcpy(area->path, path, strlen(path) + 1);
        area->locked = area->lock.acquire(path);
        if (!loadArea(context, *area)) {
            destroy(area);
            return nullptr;
        }
        platform::MutexLocker locker(m_mutex);
        if (WebStorageArea* existing = find(path)) {
            destroy(area);
            ++existing->references;
            return existing;
        }
        if (area->rewrite && area->locked && !start())
            area->failed = true;
        area->references = 1;
        m_areas.push(area);
        m_wake.signal();
        return area;
    }

    void release(WebStorageArea* area)
    {
        platform::MutexLocker locker(m_mutex);
        --area->references;
        area->lastUse = ++m_clock;
        if (area->discarded && !area->references) {
            destroy(area);
            return;
        }
        evictIdle();
    }

    void discard(const char* profile)
    {
        platform::MutexLocker locker(m_mutex);
        const usize length = strlen(profile);
        for (usize index = m_areas.size(); index; --index) {
            WebStorageArea* area = m_areas[index - 1];
            if (strncmp(area->path, profile, length) || area->path[length] != '/')
                continue;
            m_areas.removeUnordered(index - 1);
            area->discarded = true;
            if (!area->references)
                destroy(area);
        }
    }

    StorageStatus prepareWrite(WebStorageArea& area)
    {
        if (!area.persistent)
            return StorageStatus::Changed;
        if (area.failed) {
            area.failed = false;
            m_wake.signal();
            return StorageStatus::Unpersisted;
        }
        if (!area.locked)
            return StorageStatus::ReadOnly;
        return start() ? StorageStatus::Changed : StorageStatus::Unpersisted;
    }

    void wake() { m_wake.signal(); }

    void clearLoaded(const char* directory, Vector<Vector<char>>& names)
    {
        platform::MutexLocker locker(m_mutex);
        const usize length = strlen(directory);
        for (WebStorageArea* area : m_areas) {
            if (strncmp(area->path, directory, length) || area->path[length] != '/')
                continue;
            Vector<char> name;
            name.append(area->path + length + 1, strlen(area->path + length + 1));
            names.push(move(name));
            Ref<StorageText> previous;
            if (!isUnchanged(*area, WebStorageCommand::Clear, {}, {}) && prepareWrite(*area) == StorageStatus::Changed)
                applyChange(*area, WebStorageCommand::Clear, {}, {}, previous);
        }
        m_wake.signal();
    }

    bool flush(const char* profile)
    {
        platform::MutexLocker locker(m_mutex);
        const usize length = profile ? strlen(profile) : 0;
        Vector<WebStorageArea*> targets;
        Vector<u32> revisions;
        for (WebStorageArea* area : m_areas) {
            if (profile && (strncmp(area->path, profile, length) || area->path[length] != '/'))
                continue;
            if (!area->persistent || area->committed >= area->revision)
                continue;
            area->failed = false;
            ++area->references;
            targets.push(area);
            revisions.push(area->revision);
        }
        if (targets.isEmpty())
            return true;
        bool success = start();
        m_wake.signal();
        for (usize index = 0; index < targets.size(); ++index) {
            WebStorageArea* area = targets[index];
            while (success && area->committed < revisions[index] && !area->failed)
                m_changed.wait(m_mutex);
            success = success && area->committed >= revisions[index];
            --area->references;
        }
        evictIdle();
        return success;
    }

private:
    WebStorageArea* find(const char* path)
    {
        for (WebStorageArea* area : m_areas) {
            if (!strcmp(area->path, path))
                return area;
        }
        return nullptr;
    }

    static WebStorageArea* create()
    {
        return constructAt<WebStorageArea>(memory::allocate(Pool::Base, sizeof(WebStorageArea)));
    }

    static void destroy(WebStorageArea* area)
    {
        destroyAt(area);
        memory::deallocate(Pool::Base, area, sizeof(WebStorageArea));
    }

    bool start()
    {
        return m_thread.isRunning() || m_thread.start(run, this, 256u << 10, "mh-storage");
    }

    void evictIdle()
    {
        for (;;) {
            usize idle = 0;
            usize oldest = m_areas.size();
            for (usize index = 0; index < m_areas.size(); ++index) {
                const WebStorageArea* area = m_areas[index];
                if (area->references || !area->persistent || !area->isClean())
                    continue;
                ++idle;
                if (oldest == m_areas.size() || area->lastUse < m_areas[oldest]->lastUse)
                    oldest = index;
            }
            if (idle <= kWebStorageIdleAreas)
                return;
            destroy(m_areas[oldest]);
            m_areas.removeUnordered(oldest);
        }
    }

    WebStorageArea* nextWork()
    {
        for (usize step = 0; step < m_areas.size(); ++step) {
            m_cursor = (m_cursor + 1) % m_areas.size();
            WebStorageArea* area = m_areas[m_cursor];
            if (area->locked && !area->failed && !area->busy && (area->rewrite || !area->pending.isEmpty()))
                return area;
        }
        return nullptr;
    }

    static void run(void* opaque)
    {
        auto& self = *static_cast<WebStorageAreas*>(opaque);
        self.m_mutex.lock();
        for (;;) {
            WebStorageArea* area = nullptr;
            while (!self.m_stopping && !(area = self.nextWork()))
                self.m_wake.wait(self.m_mutex);
            if (self.m_stopping)
                break;
            area->busy = true;
            const u32 revision = area->revision;
            const bool snapshot = area->rewrite;
            Vector<WebStorageArea::Entry> entries;
            Vector<u8> records;
            if (snapshot) {
                entries.reserve(area->entries.size());
                for (const auto& entry : area->entries)
                    entries.push(entry);
                area->rewrite = false;
                area->pending = Vector<u8>();
            } else {
                records = move(area->pending);
            }
            self.m_mutex.unlock();
            bool saved;
            {
                platform::trace::Scope timing(snapshot ? "storage.persist" : "storage.journal");
                saved = snapshot ? writeSnapshot(*area, revision, entries) : appendLog(*area, records);
                if (!saved) {
                    const int error = errno;
                    platform::trace::event("storage.persist_failed", platform::trace::navigation(),
                        "revision=%u journal=%d errno=%d", revision, !snapshot, error);
                }
            }
            entries.clear();
            self.m_mutex.lock();
            area->busy = false;
            if (saved) {
                area->committed = revision;
                const u64 threshold = area->snapshotLength > kWebStorageLogFloor ? area->snapshotLength : kWebStorageLogFloor;
                if (!snapshot && area->logLength > threshold)
                    area->rewrite = true;
            } else {
                area->failed = true;
                area->rewrite = true;
                area->pending = Vector<u8>();
            }
            self.evictIdle();
            self.m_changed.broadcast();
        }
        self.m_mutex.unlock();
    }

    platform::Mutex m_mutex;
    platform::ConditionVariable m_wake;
    platform::ConditionVariable m_changed;
    platform::Thread m_thread;
    Vector<WebStorageArea*> m_areas;
    usize m_cursor { 0 };
    u64 m_clock { 0 };
    bool m_stopping { false };
};

WebStorageAreas webStorageAreas;

js::Value textValue(js::Context* context, const StorageText* text)
{
    if (!text)
        return js::kNull;
    if (text->wide)
        return js::newStringUtf16(context, reinterpret_cast<const uint16_t*>(text + 1), text->length);
    return js::newStringLen(context, reinterpret_cast<const char*>(text + 1), text->length);
}

js::Value changeArea(js::Context* context, WebStorageArea& area, WebStorageCommand command, js::Value key, js::Value value)
{
    ScriptText keyText(context), valueText(context);
    if (command != WebStorageCommand::Clear && !keyText.read(key))
        return js::kException;
    if (command == WebStorageCommand::Set && !valueText.read(value))
        return js::kException;
    Ref<StorageText> previous;
    StorageStatus status;
    {
        platform::MutexLocker locker(webStorageAreas.mutex());
        status = isUnchanged(area, command, keyText.view(), valueText.view()) ? StorageStatus::Unchanged : webStorageAreas.prepareWrite(area);
        if (status == StorageStatus::Changed)
            status = applyChange(area, command, keyText.view(), valueText.view(), previous);
        if (status == StorageStatus::Changed)
            webStorageAreas.wake();
    }
    switch (status) {
    case StorageStatus::Changed:
        return textValue(context, previous.get());
    case StorageStatus::Unchanged:
        return js::kUndefined;
    case StorageStatus::ReadOnly:
    case StorageStatus::Quota:
        return js::throwDOMException(context, "QuotaExceededError", "Unable to write storage.");
    case StorageStatus::Unpersisted:
        return js::throwInternalError(context, "Unable to persist localStorage");
    case StorageStatus::OutOfMemory:
        return js::throwOutOfMemory(context);
    }
    return js::kException;
}

}

bool clearStoredData(const char* profile)
{
    if (!profile || !profile[0])
        return true;
    struct Listing {
        const Vector<Vector<char>>& kept;
        Vector<Vector<char>> names;
    };
    bool cleared = true;
    const char* const stores[] = { "web-storage", "indexeddb", "cache-storage" };
    for (const char* store : stores) {
        char directory[700];
        const int length = snprintf(directory, sizeof(directory), "%s/%s", profile, store);
        if (length < 0 || static_cast<usize>(length) >= sizeof(directory))
            return false;
        Vector<Vector<char>> kept;
        if (store == stores[0])
            webStorageAreas.clearLoaded(directory, kept);
        Listing listing { kept, {} };
        platform::listDirectory(directory, [](const char* name, void* context) {
            auto& listing = *static_cast<Listing*>(context);
            for (const auto& prefix : listing.kept) {
                if (!strncmp(name, prefix.data(), prefix.size()))
                    return;
            }
            Vector<char> entry;
            entry.append(name, strlen(name));
            listing.names.push(move(entry));
        }, &listing);
        for (const auto& name : listing.names) {
            char path[1000];
            const int pathLength = snprintf(path, sizeof(path), "%s/%.*s", directory, static_cast<int>(name.size()), name.data());
            cleared = pathLength > 0 && static_cast<usize>(pathLength) < sizeof(path) && platform::removeFile(path) && cleared;
        }
    }
    webStorageAreas.flush(profile);
    return cleared;
}

static void unlockIndexedDB(int descriptor)
{
    unlockStorageFile(descriptor);
}

static int tryLockIndexedDB(const char* profile, StringView origin, bool shared)
{
    char path[800], lockPath[820];
    if (!storePath(profile, origin, path, sizeof(path), false))
        return -2;
    int length = snprintf(lockPath, sizeof(lockPath), "%s.transaction", path);
    if (length < 0 || static_cast<usize>(length) >= sizeof(lockPath))
        return -2;
    return tryLockStorageFile(lockPath, shared);
}

static int tryLockIDBConnection(const char* profile, StringView origin, StringView database, bool upgrade, bool shared)
{
    char path[900];
    if (!connectionPath(profile, origin, database, upgrade ? "open" : "connections", path))
        return -2;
    return tryLockStorageFile(path, shared);
}

static bool setIDBUpgrade(const char* profile, StringView origin, StringView database, StringView intent)
{
    char path[900];
    if (!connectionPath(profile, origin, database, "intent", path) || intent.length() > 256)
        return false;
    if (intent.isEmpty())
        return removeStorageFile(path);
    return writeStorageFile(path, intent.data(), intent.length(), nullptr, 0);
}

static void readIDBUpgrade(const char* profile, StringView origin, StringView database, Vector<u8>& intent)
{
    char path[900];
    if (!connectionPath(profile, origin, database, "intent", path) || readStorageFile(path, intent, 256) != platform::FileResult::Ok) {
        intent.clear();
        return;
    }
    int gate = tryLockIDBConnection(profile, origin, database, true, true);
    if (gate != -1) {
        unlockIndexedDB(gate);
        intent.clear();
    }
}

void flushWebStorage(const char* profile)
{
    if (!webStorageAreas.flush(profile))
        platform::trace::event("storage.flush_failed", platform::trace::navigation());
}

WebStorageArea* acquireWebStorage(js::Context* context, const char* profile, StringView origin)
{
    char path[800];
    if (!storePath(profile, origin, path, sizeof(path), true)) {
        js::throwDOMException(context, "UnknownError", "Unable to read storage.");
        return nullptr;
    }
    WebStorageArea* area = webStorageAreas.acquire(context, path);
    if (!area && !js::hasException(context))
        js::throwDOMException(context, "UnknownError", "Unable to read storage.");
    return area;
}

void discardWebStorage(const char* profile)
{
    webStorageAreas.discard(profile);
}

void releaseWebStorage(WebStorageArea* area)
{
    if (area)
        webStorageAreas.release(area);
}

WebStorageArea* createSessionStorage()
{
    void* allocation = memory::tryAllocate(Pool::Base, sizeof(WebStorageArea));
    return allocation ? constructAt<WebStorageArea>(allocation) : nullptr;
}

WebStorageArea* copySessionStorage(const WebStorageArea& source)
{
    WebStorageArea* area = createSessionStorage();
    if (area) {
        for (const auto& entry : source.entries)
            storeEntry(*area, entry.key, entry.value);
    }
    return area;
}

void destroySessionStorage(WebStorageArea* area)
{
    destroyAt(area);
    memory::deallocate(Pool::Base, area, sizeof(WebStorageArea));
}

js::Value callWebStorage(js::Context* context, WebStorageArea& area, WebStorageCommand command, int count, js::Value* arguments)
{
    const js::Value first = count > 0 ? arguments[0] : js::kUndefined;
    const js::Value second = count > 1 ? arguments[1] : js::kUndefined;
    switch (command) {
    case WebStorageCommand::Length: {
        platform::MutexLocker locker(webStorageAreas.mutex());
        return js::newUint32(context, static_cast<u32>(area.entries.size()));
    }
    case WebStorageCommand::Key: {
        u32 index = 0;
        if (js::toUint32(context, &index, first) < 0)
            return js::kException;
        Ref<StorageText> key;
        {
            platform::MutexLocker locker(webStorageAreas.mutex());
            if (index < area.entries.size())
                key = area.entries[index].key;
        }
        return textValue(context, key.get());
    }
    case WebStorageCommand::Get: {
        ScriptText key(context);
        if (!key.read(first))
            return js::kException;
        Ref<StorageText> value;
        {
            platform::MutexLocker locker(webStorageAreas.mutex());
            if (const u32* index = area.indices.find(key.view()))
                value = area.entries[*index].value;
        }
        return textValue(context, value.get());
    }
    case WebStorageCommand::Set:
    case WebStorageCommand::Remove:
    case WebStorageCommand::Clear:
        return changeArea(context, area, command, first, second);
    case WebStorageCommand::Keys: {
        Vector<Ref<StorageText>> keys;
        {
            platform::MutexLocker locker(webStorageAreas.mutex());
            keys.reserve(area.entries.size());
            for (const auto& entry : area.entries)
                keys.push(entry.key);
        }
        js::Value result = js::newArray(context);
        if (js::isException(result))
            return result;
        for (usize index = 0; index < keys.size(); ++index) {
            js::Value key = textValue(context, keys[index].get());
            if (js::isException(key) || js::setElement(context, result, static_cast<u32>(index), key) < 0)
                return js::kException;
        }
        return result;
    }
    }
    return js::throwTypeError(context, "Invalid storage command");
}

static js::Value readIndexedDB(js::Context* context, const char* profile, StringView origin, u32 cachedRevision)
{
    char path[800];
    StoreState state;
    if (!storePath(profile, origin, path, sizeof(path), false) || !state.open(path, false))
        return js::kNull;
    u32 revision = state.revision();
    if (revision && revision == cachedRevision)
        return js::kUndefined;
    platform::trace::Scope timing("idb.read");
    js::Value snapshot = readPayload(context, state.snapshot, state.snapshotLength);
    if (js::isException(snapshot))
        return snapshot;
    js::Value result = js::newArray(context);
    if (js::isException(result))
        return result;
    if (js::setElement(context, result, 0, js::newUint32(context, revision)) < 0)
        return js::kException;
    if (js::setElement(context, result, 1, snapshot) < 0)
        return js::kException;
    return result;
}

static js::Value writeIndexedDB(js::Context* context, const char* profile, StringView origin, u32 revision, js::Value snapshot)
{
    if (!js::isArray(snapshot))
        return js::throwTypeError(context, "Invalid database snapshot");
    char path[800];
    if (!storePath(profile, origin, path, sizeof(path), false))
        return js::newInt32(context, 1);
    platform::trace::Scope timing("idb.write");
    size_t length = 0;
    u8* serialized = js::serialize(context, &length, snapshot);
    if (!serialized)
        return js::kException;
    if (length > kMaximumBytes - kHeaderSize || !hasPrivateRoom(path, length + kHeaderSize)) {
        js::release(serialized);
        return js::newInt32(context, 2);
    }
    if (revision == 0xffffffff) {
        js::release(serialized);
        return js::newInt32(context, 1);
    }
    StoreLock lock;
    StoreState previous;
    bool committed = lock.acquire(path) && previous.open(path, false) && previous.revision() == revision
        && publishStorage(path, revision + 1, serialized, length);
    js::release(serialized);
    return js::newInt32(context, committed ? 0 : 1);
}

u64 indexedDBUsage(const char* profile, StringView origin)
{
    char path[800];
    StorageFile file;
    if (!storePath(profile, origin, path, sizeof(path), false) || !file.openForReading(path))
        return 0;
    i64 size = file.size();
    return size > 0 ? static_cast<u64>(size) : 0;
}

u64 indexedDBQuota()
{
    return kMaximumBytes;
}

void IndexedDBAccess::release()
{
    unlockIndexedDB(m_lock);
    m_lock = -1;
    for (int descriptor : m_connections)
        unlockIndexedDB(descriptor);
    m_connections.clear();
}

js::Value IndexedDBAccess::connect(js::Context* context, const char* profile, StringView origin, int count, js::Value* arguments)
{
    i32 command = 0;
    if (count < 2)
        return js::throwTypeError(context, "Expected a database command");
    if (js::toInt32(context, &command, arguments[0]) < 0)
        return js::kException;
    if (command == 3) {
        i32 descriptor = -1;
        if (js::toInt32(context, &descriptor, arguments[1]) < 0)
            return js::kException;
        for (usize index = 0; index < m_connections.size(); ++index) {
            if (m_connections[index] == descriptor) {
                unlockIndexedDB(descriptor);
                m_connections.removeUnordered(index);
                break;
            }
        }
        return js::kUndefined;
    }
    const auto text = [&](js::Value value, Vector<char>& output) {
        size_t length = 0;
        const char* bytes = js::toCStringLen(context, &length, value);
        if (!bytes)
            return false;
        output.append(bytes, length);
        js::freeCString(context, bytes);
        return true;
    };
    Vector<char> name;
    if (!text(arguments[1], name))
        return js::kException;
    const StringView database(name.data(), name.size());
    if (command == 4) {
        Vector<char> intent;
        if (count < 3 || !text(arguments[2], intent))
            return js::kException;
        return js::newBool(context, setIDBUpgrade(profile, origin, database, StringView(intent.data(), intent.size())));
    }
    if (command == 5) {
        Vector<u8> intent;
        readIDBUpgrade(profile, origin, database, intent);
        return intent.isEmpty() ? js::kNull : js::newStringLen(context, reinterpret_cast<const char*>(intent.data()), intent.size());
    }
    if (command < 0 || command > 2 || m_connections.size() >= 256)
        return js::newInt32(context, -2);
    const int result = tryLockIDBConnection(profile, origin, database, command == 0, command == 1);
    if (result >= 0)
        m_connections.push(result);
    return js::newInt32(context, result);
}

js::Value IndexedDBAccess::call(js::Context* context, const char* profile, StringView origin, IndexedDBCommand command, int count, js::Value* arguments)
{
    u32 revision = 0;
    switch (command) {
    case IndexedDBCommand::Connection:
        return connect(context, profile, origin, count, arguments);
    case IndexedDBCommand::Lock: {
        if (m_lock >= 0)
            return js::newInt32(context, -2);
        const int result = tryLockIndexedDB(profile, origin, count && js::toBool(context, arguments[0]));
        if (result >= 0)
            m_lock = result;
        return js::newInt32(context, result >= 0 ? 0 : result);
    }
    case IndexedDBCommand::Unlock:
        unlockIndexedDB(m_lock);
        m_lock = -1;
        return js::kUndefined;
    case IndexedDBCommand::Read:
        if (count && js::toUint32(context, &revision, arguments[0]) < 0)
            return js::kException;
        return readIndexedDB(context, profile, origin, revision);
    case IndexedDBCommand::Write:
        if (m_lock < 0)
            return js::newInt32(context, 1);
        if (count < 2 || js::toUint32(context, &revision, arguments[0]) < 0)
            return js::kException;
        return writeIndexedDB(context, profile, origin, revision, arguments[1]);
    }
    return js::kUndefined;
}

}
