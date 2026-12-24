#include "script/idb_store.h"

#include "base/hash_map.h"
#include "base/ref.h"
#include "platform/file.h"
#include "platform/thread.h"
#include "platform/trace.h"

#include <errno.h>
#include <fcntl.h>
#include <mbedtls/sha256.h>
#include <stdio.h>
#include <string.h>
#include <sys/file.h>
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

bool storePath(const char* profile, StringView origin, char* result, usize capacity, bool webStorage, bool createDirectory = true)
{
    if (!profile || !profile[0] || origin == "null")
        return false;
    char directory[700];
    int length = snprintf(directory, sizeof(directory), "%s/%s", profile, webStorage ? "web-storage" : "indexeddb");
    if (length < 0 || static_cast<usize>(length) >= sizeof(directory) || (createDirectory && !platform::makeDirectory(directory)))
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

int tryLockFile(const char* path, bool shared)
{
    int descriptor = open(path, O_CREAT | O_RDWR | O_NOFOLLOW, 0600);
    if (descriptor < 0)
        return -2;
    if (flock(descriptor, (shared ? LOCK_SH : LOCK_EX) | LOCK_NB) == 0)
        return descriptor;
    int status = errno == EWOULDBLOCK || errno == EINTR ? -1 : -2;
    close(descriptor);
    return status;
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
        m_descriptor = tryLockFile(name, false);
        return m_descriptor >= 0;
    }

    void release()
    {
        if (m_descriptor >= 0)
            close(m_descriptor);
        m_descriptor = -1;
    }

    ~StoreLock() { release(); }

private:
    int m_descriptor { -1 };
};

bool readHeader(const char* path, platform::File& file, usize limit, u32& revision, usize& length)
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
    platform::File snapshot;
    platform::File journal;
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
    return platform::writeFileAtomically(path, header, sizeof(header), data, length);
}

JSValue readPayload(JSContext* context, const platform::File& file, usize length)
{
    if (!length)
        return JS_NewArray(context);
    Vector<u8> bytes;
    if (!file.readExactlyAt(kHeaderSize, bytes.appendUninitialized(length), length))
        return JS_ThrowInternalError(context, "Unable to read storage data");
    return JS_ReadObject(context, bytes.data(), length, JS_READ_OBJ_REFERENCE);
}

constexpr u8 kWebStorageMagic[] = { 'M', 'H', 'W', 'S', 1, 0, 0, 0 };
constexpr usize kWebStorageQuota = 4u << 20;
constexpr usize kWebStorageEntryCost = 16;
constexpr usize kWebStorageEventCost = 32;
constexpr usize kWebStorageEventBytes = 8u << 20;
constexpr usize kWebStorageEvents = 256;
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
    explicit ScriptText(JSContext* context)
        : m_context(context)
    {
    }

    ~ScriptText()
    {
        JS_FreeCString(m_context, m_narrow);
        JS_FreeCStringUTF16(m_context, m_wide);
    }

    ScriptText(const ScriptText&) = delete;
    ScriptText& operator=(const ScriptText&) = delete;

    bool read(JSValueConst value)
    {
        size_t length = 0;
        m_narrow = JS_ToCStringLen(m_context, &length, value);
        if (!m_narrow)
            return false;
        if (isAscii(reinterpret_cast<const u8*>(m_narrow), length)) {
            m_view = textView(m_narrow, static_cast<u32>(length), false);
            return true;
        }
        JS_FreeCString(m_context, m_narrow);
        m_narrow = nullptr;
        m_wide = JS_ToCStringLenUTF16(m_context, &length, value);
        if (!m_wide)
            return false;
        m_view = textView(m_wide, static_cast<u32>(length), true);
        return true;
    }

    const TextView& view() const { return m_view; }

private:
    JSContext* m_context;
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

    struct Event {
        u32 sequence;
        const void* sender;
        Ref<StorageText> key;
        Ref<StorageText> oldValue;
        Ref<StorageText> newValue;
        Vector<char> url;
        usize cost;
    };

    Vector<Entry> entries;
    HashMap<TextView, u32, TextViewHash> indices;
    Vector<Event> events;
    Vector<u8> pending;
    StoreLock lock;
    char path[800] {};
    char logPath[810] {};
    char legacyPath[820] {};
    u64 logLength { 0 };
    u64 lastUse { 0 };
    usize snapshotLength { 0 };
    usize size { 0 };
    usize eventCost { 0 };
    u32 revision { 0 };
    u32 committed { 0 };
    u32 references { 0 };
    bool persistent { false };
    bool locked { false };
    bool rewrite { false };
    bool failed { false };
    bool busy { false };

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

void recordEvent(WebStorageArea& area, const void* sender, const Ref<StorageText>& key, const Ref<StorageText>& oldValue,
    const Ref<StorageText>& newValue, StringView url)
{
    if (!area.persistent)
        return;
    WebStorageArea::Event event { area.revision, sender, key, oldValue, newValue, {}, 0 };
    event.url.append(url.data(), url.length());
    event.cost = (key ? key->length : 0) + (oldValue ? oldValue->length : 0) + (newValue ? newValue->length : 0) + url.length() + kWebStorageEventCost;
    area.eventCost += event.cost;
    area.events.push(move(event));
    while (area.events.size() > 1 && (area.eventCost > kWebStorageEventBytes || area.events.size() > kWebStorageEvents)) {
        area.eventCost -= area.events[0].cost;
        area.events.remove(0);
    }
}

JSValue element(JSContext* context, JSValueConst array, u32 index)
{
    return JS_GetPropertyUint32(context, array, index);
}

bool readLength(JSContext* context, JSValueConst array, int64_t& length)
{
    if (!JS_IsArray(array)) {
        JS_ThrowDOMException(context, "UnknownError", "Inconsistent storage data.");
        return false;
    }
    return JS_GetLength(context, array, &length) == 0;
}

bool migrateEntries(JSContext* context, WebStorageArea& area, JSValueConst data)
{
    JSValue marker = element(context, data, 0);
    if (JS_IsException(marker))
        return false;
    const bool versioned = JS_VALUE_GET_TAG(marker) == JS_TAG_INT && JS_VALUE_GET_INT(marker) == 1;
    JS_FreeValue(context, marker);
    JSValue entries = versioned ? element(context, data, 1) : JS_DupValue(context, data);
    int64_t count = 0;
    bool success = !JS_IsException(entries) && readLength(context, entries, count);
    for (int64_t index = 0; success && index < count; ++index) {
        JSValue entry = element(context, entries, static_cast<u32>(index));
        JSValue key = JS_IsException(entry) ? JS_EXCEPTION : element(context, entry, 0);
        JSValue value = JS_IsException(key) ? JS_EXCEPTION : element(context, entry, 1);
        ScriptText keyText(context), valueText(context);
        success = !JS_IsException(value) && keyText.read(key) && valueText.read(value);
        if (success && !storeText(area, keyText.view(), valueText.view())) {
            JS_ThrowOutOfMemory(context);
            success = false;
        }
        JS_FreeValue(context, value);
        JS_FreeValue(context, key);
        JS_FreeValue(context, entry);
    }
    JS_FreeValue(context, entries);
    return success;
}

bool migrateJournal(JSContext* context, WebStorageArea& area, JSValueConst changes, u32 base, u32 revision)
{
    int64_t count = 0;
    if (!readLength(context, changes, count))
        return false;
    if (count != static_cast<int64_t>(revision - base) || count > 256) {
        JS_ThrowDOMException(context, "UnknownError", "Inconsistent storage journal.");
        return false;
    }
    bool success = true;
    for (int64_t index = 0; success && index < count; ++index) {
        JSValue change = element(context, changes, static_cast<u32>(index));
        JSValue sequence = JS_IsException(change) ? JS_EXCEPTION : element(context, change, 0);
        JSValue key = JS_IsException(sequence) ? JS_EXCEPTION : element(context, change, 2);
        JSValue value = JS_IsException(key) ? JS_EXCEPTION : element(context, change, 3);
        u32 current = 0;
        success = !JS_IsException(value) && JS_ToUint32(context, &current, sequence) == 0;
        if (success && (current != base + index + 1 || !JS_IsString(key) || (!JS_IsString(value) && !JS_IsNull(value)))) {
            JS_ThrowDOMException(context, "UnknownError", "Inconsistent storage journal.");
            success = false;
        }
        ScriptText keyText(context), valueText(context);
        success = success && keyText.read(key) && (JS_IsNull(value) || valueText.read(value));
        if (success && JS_IsNull(value)) {
            const u32* existing = area.indices.find(keyText.view());
            if (!existing) {
                JS_ThrowDOMException(context, "UnknownError", "Inconsistent storage journal.");
                success = false;
            } else {
                eraseEntry(area, *existing);
            }
        } else if (success && !storeText(area, keyText.view(), valueText.view())) {
            JS_ThrowOutOfMemory(context);
            success = false;
        }
        JS_FreeValue(context, value);
        JS_FreeValue(context, key);
        JS_FreeValue(context, sequence);
        JS_FreeValue(context, change);
    }
    return success;
}

bool migrateLegacy(JSContext* context, WebStorageArea& area)
{
    StoreState state;
    if (!state.open(area.path, true))
        return false;
    platform::trace::Scope timing("storage.migrate");
    JSValue snapshot = readPayload(context, state.snapshot, state.snapshotLength);
    if (JS_IsException(snapshot))
        return false;
    bool success = migrateEntries(context, area, snapshot);
    JS_FreeValue(context, snapshot);
    if (success && state.journalRevision > state.snapshotRevision) {
        JSValue changes = readPayload(context, state.journal, state.journalLength);
        success = !JS_IsException(changes) && migrateJournal(context, area, changes, state.snapshotRevision, state.journalRevision);
        JS_FreeValue(context, changes);
    }
    area.revision = state.revision();
    return success;
}

bool loadArea(JSContext* context, WebStorageArea& area)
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

    WebStorageArea* acquire(JSContext* context, const char* path, bool load)
    {
        {
            platform::MutexLocker locker(m_mutex);
            if (WebStorageArea* area = find(path)) {
                ++area->references;
                return area;
            }
        }
        if (!load)
            return nullptr;
        auto* area = create();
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
        evictIdle();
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

    bool flush(const char* profile)
    {
        platform::MutexLocker locker(m_mutex);
        const usize length = profile ? strlen(profile) : 0;
        Vector<WebStorageArea*> targets;
        Vector<u32> revisions;
        for (WebStorageArea* area : m_areas) {
            if (profile && (strncmp(area->path, profile, length) || area->path[length] != '/'))
                continue;
            if (area->committed >= area->revision)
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
                if (area->references || !area->isClean())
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

JSValue textValue(JSContext* context, const StorageText* text)
{
    if (!text)
        return JS_NULL;
    if (text->wide)
        return JS_NewStringUTF16(context, reinterpret_cast<const uint16_t*>(text + 1), text->length);
    return JS_NewStringLen(context, reinterpret_cast<const char*>(text + 1), text->length);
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
    const void* sender, StringView url, Ref<StorageText>& previous)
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
        recordEvent(area, sender, storedKey, previous, storedValue, url);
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
        recordEvent(area, sender, area.entries[position].key, previous, {}, url);
        eraseEntry(area, position);
        return StorageStatus::Changed;
    }
    if (area.entries.isEmpty())
        return StorageStatus::Unchanged;
    ++area.revision;
    appendRecord(area, StorageRecord::Clear, nullptr, nullptr);
    recordEvent(area, sender, {}, {}, {}, url);
    clearEntries(area);
    return StorageStatus::Changed;
}

JSValue changeArea(JSContext* context, WebStorageArea& area, WebStorageCommand command, JSValueConst key, JSValueConst value,
    const void* sender, StringView url)
{
    ScriptText keyText(context), valueText(context);
    if (command != WebStorageCommand::Clear && !keyText.read(key))
        return JS_EXCEPTION;
    if (command == WebStorageCommand::Set && !valueText.read(value))
        return JS_EXCEPTION;
    Ref<StorageText> previous;
    StorageStatus status;
    {
        platform::MutexLocker locker(webStorageAreas.mutex());
        status = isUnchanged(area, command, keyText.view(), valueText.view()) ? StorageStatus::Unchanged : webStorageAreas.prepareWrite(area);
        if (status == StorageStatus::Changed)
            status = applyChange(area, command, keyText.view(), valueText.view(), sender, url, previous);
        if (status == StorageStatus::Changed)
            webStorageAreas.wake();
    }
    switch (status) {
    case StorageStatus::Changed:
        return textValue(context, previous.get());
    case StorageStatus::Unchanged:
        return JS_UNDEFINED;
    case StorageStatus::ReadOnly:
    case StorageStatus::Quota:
        return JS_ThrowDOMException(context, "QuotaExceededError", "Unable to write storage.");
    case StorageStatus::Unpersisted:
        return JS_ThrowInternalError(context, "Unable to persist localStorage");
    case StorageStatus::OutOfMemory:
        return JS_ThrowOutOfMemory(context);
    }
    return JS_EXCEPTION;
}

JSValue storageEvents(JSContext* context, WebStorageArea& area, u32 since, const void* sender)
{
    Vector<WebStorageArea::Event> events;
    u32 revision;
    {
        platform::MutexLocker locker(webStorageAreas.mutex());
        revision = area.revision;
        if (revision == since)
            return JS_UNDEFINED;
        for (const auto& event : area.events) {
            if (event.sequence <= since || event.sender == sender)
                continue;
            WebStorageArea::Event copy { event.sequence, event.sender, event.key, event.oldValue, event.newValue, {}, event.cost };
            copy.url.append(event.url.data(), event.url.size());
            events.push(move(copy));
        }
    }
    JSValue result = JS_NewArray(context);
    if (JS_IsException(result))
        return result;
    u32 slot = 0;
    if (JS_SetPropertyUint32(context, result, slot++, JS_NewUint32(context, revision)) < 0) {
        JS_FreeValue(context, result);
        return JS_EXCEPTION;
    }
    for (const auto& event : events) {
        JSValue fields[] = {
            textValue(context, event.key.get()), textValue(context, event.oldValue.get()), textValue(context, event.newValue.get()),
            JS_NewStringLen(context, event.url.data(), event.url.size()),
        };
        for (usize field = 0; field < 4; ++field) {
            if (JS_IsException(fields[field]) || JS_SetPropertyUint32(context, result, slot++, fields[field]) < 0) {
                for (usize remaining = field + 1; remaining < 4; ++remaining)
                    JS_FreeValue(context, fields[remaining]);
                JS_FreeValue(context, result);
                return JS_EXCEPTION;
            }
        }
    }
    return result;
}

}

int tryLockIndexedDB(const char* profile, StringView origin, bool shared)
{
    char path[800], lockPath[820];
    if (!storePath(profile, origin, path, sizeof(path), false))
        return -2;
    int length = snprintf(lockPath, sizeof(lockPath), "%s.transaction", path);
    if (length < 0 || static_cast<usize>(length) >= sizeof(lockPath))
        return -2;
    return tryLockFile(lockPath, shared);
}

int tryLockIDBConnection(const char* profile, StringView origin, StringView database, bool upgrade, bool shared)
{
    char path[900];
    if (!connectionPath(profile, origin, database, upgrade ? "open" : "connections", path))
        return -2;
    return tryLockFile(path, shared);
}

bool setIDBUpgrade(const char* profile, StringView origin, StringView database, StringView intent)
{
    char path[900];
    if (!connectionPath(profile, origin, database, "intent", path) || intent.length() > 256)
        return false;
    if (intent.isEmpty())
        return unlink(path) == 0 || errno == ENOENT;
    return platform::writeFileAtomically(path, intent.data(), intent.length());
}

void readIDBUpgrade(const char* profile, StringView origin, StringView database, Vector<u8>& intent)
{
    char path[900];
    if (!connectionPath(profile, origin, database, "intent", path) || platform::readFile(path, intent, 256) != platform::FileResult::Ok) {
        intent.clear();
        return;
    }
    int gate = tryLockIDBConnection(profile, origin, database, true, true);
    if (gate != -1) {
        unlockIndexedDB(gate);
        intent.clear();
    }
}

void unlockIndexedDB(int descriptor)
{
    if (descriptor >= 0)
        close(descriptor);
}

void flushWebStorage(const char* profile)
{
    if (!webStorageAreas.flush(profile))
        platform::trace::event("storage.flush_failed", platform::trace::navigation());
}

WebStorageArea* acquireWebStorage(JSContext* context, const char* profile, StringView origin, bool load)
{
    char path[800];
    if (!storePath(profile, origin, path, sizeof(path), true, load)) {
        if (load)
            JS_ThrowDOMException(context, "UnknownError", "Unable to read storage.");
        return nullptr;
    }
    WebStorageArea* area = webStorageAreas.acquire(context, path, load);
    if (!area && load && !JS_HasException(context))
        JS_ThrowDOMException(context, "UnknownError", "Unable to read storage.");
    return area;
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

void destroySessionStorage(WebStorageArea* area)
{
    destroyAt(area);
    memory::deallocate(Pool::Base, area, sizeof(WebStorageArea));
}

JSValue callWebStorage(JSContext* context, WebStorageArea& area, WebStorageCommand command, int count, JSValueConst* arguments,
    const void* sender, StringView url)
{
    const JSValueConst first = count > 0 ? arguments[0] : JS_UNDEFINED;
    const JSValueConst second = count > 1 ? arguments[1] : JS_UNDEFINED;
    switch (command) {
    case WebStorageCommand::Length: {
        platform::MutexLocker locker(webStorageAreas.mutex());
        return JS_NewUint32(context, static_cast<u32>(area.entries.size()));
    }
    case WebStorageCommand::Key: {
        u32 index = 0;
        if (JS_ToUint32(context, &index, first) < 0)
            return JS_EXCEPTION;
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
            return JS_EXCEPTION;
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
        return changeArea(context, area, command, first, second, sender, url);
    case WebStorageCommand::Keys: {
        Vector<Ref<StorageText>> keys;
        {
            platform::MutexLocker locker(webStorageAreas.mutex());
            keys.reserve(area.entries.size());
            for (const auto& entry : area.entries)
                keys.push(entry.key);
        }
        JSValue result = JS_NewArray(context);
        if (JS_IsException(result))
            return result;
        for (usize index = 0; index < keys.size(); ++index) {
            JSValue key = textValue(context, keys[index].get());
            if (JS_IsException(key) || JS_SetPropertyUint32(context, result, static_cast<u32>(index), key) < 0) {
                JS_FreeValue(context, result);
                return JS_EXCEPTION;
            }
        }
        return result;
    }
    case WebStorageCommand::Revision: {
        platform::MutexLocker locker(webStorageAreas.mutex());
        return JS_NewUint32(context, area.revision);
    }
    case WebStorageCommand::Events: {
        u32 since = 0;
        if (JS_ToUint32(context, &since, first) < 0)
            return JS_EXCEPTION;
        return storageEvents(context, area, since, sender);
    }
    }
    return JS_ThrowTypeError(context, "Invalid storage command");
}

JSValue readIndexedDB(JSContext* context, const char* profile, StringView origin, u32 cachedRevision)
{
    char path[800];
    StoreState state;
    if (!storePath(profile, origin, path, sizeof(path), false) || !state.open(path, false))
        return JS_NULL;
    u32 revision = state.revision();
    if (revision && revision == cachedRevision)
        return JS_UNDEFINED;
    platform::trace::Scope timing("idb.read");
    JSValue snapshot = readPayload(context, state.snapshot, state.snapshotLength);
    if (JS_IsException(snapshot))
        return snapshot;
    JSValue result = JS_NewArray(context);
    if (JS_IsException(result)) {
        JS_FreeValue(context, snapshot);
        return result;
    }
    if (JS_SetPropertyUint32(context, result, 0, JS_NewUint32(context, revision)) < 0) {
        JS_FreeValue(context, result);
        JS_FreeValue(context, snapshot);
        return JS_EXCEPTION;
    }
    if (JS_SetPropertyUint32(context, result, 1, snapshot) < 0) {
        JS_FreeValue(context, result);
        return JS_EXCEPTION;
    }
    return result;
}

JSValue writeIndexedDB(JSContext* context, const char* profile, StringView origin, u32 revision, JSValueConst snapshot)
{
    if (!JS_IsArray(snapshot))
        return JS_ThrowTypeError(context, "Invalid database snapshot");
    char path[800];
    if (!storePath(profile, origin, path, sizeof(path), false))
        return JS_NewInt32(context, 1);
    platform::trace::Scope timing("idb.write");
    size_t length = 0;
    u8* serialized = JS_WriteObject(context, &length, snapshot, JS_WRITE_OBJ_REFERENCE);
    if (!serialized)
        return JS_EXCEPTION;
    if (length > kMaximumBytes - kHeaderSize) {
        js_free(context, serialized);
        return JS_NewInt32(context, 2);
    }
    if (revision == 0xffffffff) {
        js_free(context, serialized);
        return JS_NewInt32(context, 1);
    }
    StoreLock lock;
    StoreState previous;
    bool committed = lock.acquire(path) && previous.open(path, false) && previous.revision() == revision
        && publishStorage(path, revision + 1, serialized, length);
    js_free(context, serialized);
    return JS_NewInt32(context, committed ? 0 : 1);
}

u64 indexedDBUsage(const char* profile, StringView origin)
{
    char path[800];
    platform::File file;
    if (!storePath(profile, origin, path, sizeof(path), false) || !file.openForReading(path))
        return 0;
    i64 size = file.size();
    return size > 0 ? static_cast<u64>(size) : 0;
}

u64 indexedDBQuota()
{
    return kMaximumBytes;
}

}
