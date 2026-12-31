#include "script/cache_store.h"

#include "base/compiler.h"
#include "base/memory.h"
#include "base/utility.h"
#include "base/vector.h"
#include "platform/file.h"
#include "script/private_storage.h"

#include <mbedtls/sha256.h>
#include <pthread.h>
#include "js/js.h"
#include <stdio.h>
#include <string.h>

namespace mh::script {

namespace {

constexpr usize kMaxCacheSnapshotBytes = 32u << 20;
constexpr u8 kCacheMagic[8] = { 'M', 'H', 'C', 'S', 'T', 'R', 1, 0 };

pthread_mutex_t g_cacheMutex = PTHREAD_MUTEX_INITIALIZER;
u64 g_cacheRevision = 0;

bool sha256Hex(const char* data, usize len, char (&hex)[65])
{
    u8 digest[32];
    static const u8 kEmpty = 0;
    if (mbedtls_sha256(len ? reinterpret_cast<const u8*>(data) : &kEmpty, len, digest, 0) != 0)
        return false;
    static constexpr char kHex[] = "0123456789abcdef";
    for (usize i = 0; i < 32; ++i) {
        hex[i * 2] = kHex[digest[i] >> 4];
        hex[i * 2 + 1] = kHex[digest[i] & 0x0F];
    }
    hex[64] = '\0';
    return true;
}

bool buildOriginCachePath(const char* profile, StringView origin, char* path, usize capacity)
{
    if (!profile || !profile[0] || origin.isEmpty() || origin == "null")
        return false;
    char directory[640];
    const int length = snprintf(directory, sizeof(directory), "%s/cache-storage", profile);
    if (length < 0 || static_cast<usize>(length) >= sizeof(directory) || !makeStorageDirectory(directory))
        return false;
    char hash[65];
    if (!sha256Hex(origin.data(), origin.length(), hash))
        return false;
    const int written = snprintf(path, capacity, "%s/%s.bin", directory, hash);
    return written >= 0 && static_cast<usize>(written) < capacity;
}

js::Value cacheNativeCall(js::Context* ctx, js::Value, int argc, js::Value* argv, int magic, js::Value* data)
{
    const char* path = js::toCString(ctx, data[0]);
    if (!path)
        return js::kException;
    if (!magic) {
        Vector<u8> bytes;
        pthread_mutex_lock(&g_cacheMutex);
        const u64 revision = g_cacheRevision;
        const auto status = readStorageFile(path, bytes, kMaxCacheSnapshotBytes);
        pthread_mutex_unlock(&g_cacheMutex);
        js::freeCString(ctx, path);
        js::Value snapshot = js::kNull;
        if (status == platform::FileResult::Ok && bytes.size() > sizeof(kCacheMagic)
            && memcmp(bytes.data(), kCacheMagic, sizeof(kCacheMagic)) == 0) {
            const u8* stored = bytes.data() + sizeof(kCacheMagic);
            const usize length = bytes.size() - sizeof(kCacheMagic);
            if (js::canDeserialize(ctx, stored, length))
                snapshot = js::deserialize(ctx, stored, length);
            if (js::isException(snapshot))
                return snapshot;
        } else if (status != platform::FileResult::NotFound) {
            return js::throwDOMException(ctx, "UnknownError", "CacheStorage could not read the snapshot");
        }
        js::Value stamp = js::newBigUint64(ctx, revision);
        if (js::isException(stamp))
            return stamp;
        js::Value values[] { stamp, snapshot };
        return js::newArrayFrom(ctx, 2, values);
    }
    uint64_t expected = 0;
    if (argc < 2 || js::toBigUint64(ctx, &expected, argv[0]) < 0) {
        js::freeCString(ctx, path);
        return argc < 2 ? js::throwTypeError(ctx, "Missing cache revision or snapshot") : js::kException;
    }
    size_t size = 0;
    u8* encoded = js::serialize(ctx, &size, argv[1]);
    if (!encoded) {
        js::freeCString(ctx, path);
        return js::kException;
    }
    if (size > kMaxCacheSnapshotBytes - sizeof(kCacheMagic) || !hasPrivateRoom(path, size + sizeof(kCacheMagic))) {
        js::release(encoded);
        js::freeCString(ctx, path);
        return js::throwDOMException(ctx, "QuotaExceededError", "CacheStorage quota exceeded");
    }
    Vector<u8, Pool::Script> bytes;
    bytes.append(kCacheMagic, sizeof(kCacheMagic));
    bytes.append(encoded, size);
    js::release(encoded);
    pthread_mutex_lock(&g_cacheMutex);
    const bool stale = expected != g_cacheRevision;
    const bool stored = !stale && writeStorageFile(path, bytes.data(), bytes.size(), nullptr, 0);
    if (stored)
        ++g_cacheRevision;
    pthread_mutex_unlock(&g_cacheMutex);
    js::freeCString(ctx, path);
    return stored || stale ? js::newBool(ctx, stored)
                           : js::throwDOMException(ctx, "UnknownError", "CacheStorage could not save the snapshot");
}

const char kCacheJs[] =
#include "script/cache_prelude.inc"
    ;

}

bool installCacheStorage(js::Context* context, const char* profile, StringView origin, js::Value platformFunctions)
{
    char path[800];
    if (!buildOriginCachePath(profile, origin, path, sizeof(path)))
        return false;
    js::Value key = js::newString(context, path);
    js::Value store = js::newObject(context);
    js::setProperty(context, store, "quota", js::newUint32(context, kMaxCacheSnapshotBytes - sizeof(kCacheMagic)));
    js::setProperty(context, store, "read", js::newFunctionData(context, cacheNativeCall, nullptr, 0, 0, 1, &key));
    js::setProperty(context, store, "write", js::newFunctionData(context, cacheNativeCall, nullptr, 2, 1, 1, &key));
    js::Value init = js::evaluate(context, kCacheJs, sizeof(kCacheJs) - 1, "<cache-storage>", true);
    js::Value arguments[] { store, platformFunctions };
    js::Value result = js::isException(init) ? js::kException : js::call(context, init, js::kUndefined, 2, arguments);
    if (js::isException(result)) {
        js::takeException(context);
        return false;
    }
    return true;
}

u64 cacheStorageUsage(const char* profile, StringView origin)
{
    char path[800];
    StorageFile file;
    if (!buildOriginCachePath(profile, origin, path, sizeof(path)) || !file.openForReading(path))
        return 0;
    i64 size = file.size();
    return size > 0 ? static_cast<u64>(size) : 0;
}

u64 cacheStorageQuota()
{
    return kMaxCacheSnapshotBytes;
}

}
