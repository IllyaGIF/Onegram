#include "script/cache_store.h"

#include "base/compiler.h"
#include "base/memory.h"
#include "base/utility.h"
#include "base/vector.h"
#include "platform/file.h"

#include <mbedtls/sha256.h>
#include <pthread.h>
#include <quickjs.h>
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
    if (length < 0 || static_cast<usize>(length) >= sizeof(directory) || !platform::makeDirectory(directory))
        return false;
    char hash[65];
    if (!sha256Hex(origin.data(), origin.length(), hash))
        return false;
    const int written = snprintf(path, capacity, "%s/%s.bin", directory, hash);
    return written >= 0 && static_cast<usize>(written) < capacity;
}

JSValue cacheNativeCall(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv, int magic, JSValue* data)
{
    const char* path = JS_ToCString(ctx, data[0]);
    if (!path)
        return JS_EXCEPTION;
    if (!magic) {
        Vector<u8> bytes;
        pthread_mutex_lock(&g_cacheMutex);
        const u64 revision = g_cacheRevision;
        const auto status = platform::readFile(path, bytes, kMaxCacheSnapshotBytes);
        pthread_mutex_unlock(&g_cacheMutex);
        JS_FreeCString(ctx, path);
        JSValue snapshot = JS_NULL;
        if (status == platform::FileResult::Ok && bytes.size() > sizeof(kCacheMagic)
            && memcmp(bytes.data(), kCacheMagic, sizeof(kCacheMagic)) == 0) {
            snapshot = JS_ReadObject(ctx, bytes.data() + sizeof(kCacheMagic), bytes.size() - sizeof(kCacheMagic), JS_READ_OBJ_REFERENCE);
            if (JS_IsException(snapshot))
                return snapshot;
        } else if (status != platform::FileResult::NotFound) {
            return JS_ThrowDOMException(ctx, "UnknownError", "CacheStorage could not read the snapshot");
        }
        JSValue stamp = JS_NewBigUint64(ctx, revision);
        if (JS_IsException(stamp)) {
            JS_FreeValue(ctx, snapshot);
            return stamp;
        }
        JSValue values[] { stamp, snapshot };
        return JS_NewArrayFrom(ctx, 2, values);
    }
    uint64_t expected = 0;
    if (argc < 2 || JS_ToBigUint64(ctx, &expected, argv[0]) < 0) {
        JS_FreeCString(ctx, path);
        return argc < 2 ? JS_ThrowTypeError(ctx, "Missing cache revision or snapshot") : JS_EXCEPTION;
    }
    size_t size = 0;
    u8* encoded = JS_WriteObject(ctx, &size, argv[1], JS_WRITE_OBJ_REFERENCE);
    if (!encoded) {
        JS_FreeCString(ctx, path);
        return JS_EXCEPTION;
    }
    if (size > kMaxCacheSnapshotBytes - sizeof(kCacheMagic)) {
        js_free(ctx, encoded);
        JS_FreeCString(ctx, path);
        return JS_ThrowDOMException(ctx, "QuotaExceededError", "CacheStorage quota exceeded");
    }
    Vector<u8, Pool::Script> bytes;
    bytes.append(kCacheMagic, sizeof(kCacheMagic));
    bytes.append(encoded, size);
    js_free(ctx, encoded);
    pthread_mutex_lock(&g_cacheMutex);
    const bool stale = expected != g_cacheRevision;
    const bool stored = !stale && platform::writeFileAtomically(path, bytes.data(), bytes.size());
    if (stored)
        ++g_cacheRevision;
    pthread_mutex_unlock(&g_cacheMutex);
    JS_FreeCString(ctx, path);
    return stored || stale ? JS_NewBool(ctx, stored)
                           : JS_ThrowDOMException(ctx, "UnknownError", "CacheStorage could not save the snapshot");
}

const char kCacheJs[] = R"JS(
(function(Store, { cacheResponseBytes }) {
    function loadSnapshot() {
        const [revision, snapshot] = Store.read();
        if (snapshot === null)
            return [revision, { caches: [] }];
        if (typeof snapshot !== 'object' || !Array.isArray(snapshot.caches))
            throw new DOMException('Invalid CacheStorage snapshot', 'UnknownError');
        return [revision, snapshot];
    }

    function loadStoreData() {
        return loadSnapshot()[1];
    }

    function updateSnapshot(update) {
        for (let attempt = 0; attempt < 8; ++attempt) {
            const [revision, data] = loadSnapshot();
            if (!update(data))
                return false;
            if (Store.write(revision, data))
                return true;
        }
        throw new DOMException('CacheStorage changed during the operation', 'AbortError');
    }

    const RequestClass = globalThis.Request;
    const ResponseClass = globalThis.Response;
    const fetchRequest = globalThis.fetch;
    const cacheNames = new WeakMap();
    const constructorKey = {};

    function requestRecord(request) {
        return { url: request.url, method: request.method, headers: Array.from(request.headers) };
    }

    function resolveRequestInfo(input) {
        return requestRecord(new RequestClass(input));
    }

    function comparisonUrl(url, ignoreSearch) {
        const hash = url.indexOf('#');
        if (hash !== -1)
            url = url.slice(0, hash);
        const search = ignoreSearch ? url.indexOf('?') : -1;
        return search === -1 ? url : url.slice(0, search);
    }

    function fieldValue(headers, name) {
        const header = headers.find(entry => entry[0] === name);
        return header ? header[1] : null;
    }

    function varyFields(headers) {
        return (fieldValue(headers, 'vary') || '').split(',').map(name => name.trim().toLowerCase()).filter(Boolean);
    }

    function matchesEntry(entry, request, options = {}) {
        if (!options?.ignoreMethod && request.method !== 'GET')
            return false;
        const ignoreSearch = options?.ignoreSearch;
        if (comparisonUrl(entry.url, ignoreSearch) !== comparisonUrl(request.url, ignoreSearch))
            return false;
        return options?.ignoreVary || varyFields(entry.response.headers).every(name => name !== '*' &&
            fieldValue(entry.headers, name) === fieldValue(request.headers, name));
    }

    function deserializeResponse(record) {
        const noBody = record.body == null || [0, 204, 205, 304].includes(record.status);
        const response = new ResponseClass(noBody ? null : new Uint8Array(record.body), {
            status: record.status,
            statusText: record.statusText,
            headers: record.headers,
            url: record.url
        });
        response.type = record.type || 'default';
        response.redirected = Boolean(record.redirected);
        return response;
    }

    function validateRequest(request) {
        if (request.method !== 'GET' || !/^https?:/.test(request.url))
            throw new TypeError('Cache writes require an HTTP(S) GET request');
    }

    async function serializeResponse(response, budget) {
        if (!(response instanceof ResponseClass))
            throw new TypeError('Expected a Response instance');
        const headers = Array.from(response.headers);
        const record = { status: response.status, statusText: response.statusText, headers,
            url: response.url, type: response.type, redirected: response.redirected, body: null };
        if (record.status === 206 || varyFields(headers).includes('*'))
            throw new TypeError('This response cannot be stored in a cache');
        if (response.body !== null) {
            const bytes = await cacheResponseBytes(response, budget.remaining);
            budget.remaining -= bytes.byteLength;
            record.body = new Uint8Array(bytes);
        }
        return record;
    }

    function commitEntries(cache, entries) {
        if (!cacheNames.has(cache))
            throw new TypeError('Expected a Cache instance');
        if (!entries.length)
            return;
        const cacheName = cacheNames.get(cache);
        updateSnapshot(data => {
            let bucket = data.caches.find(candidate => candidate.name === cacheName);
            if (!bucket) {
                bucket = { name: cacheName, entries: [] };
                data.caches.push(bucket);
            }
            const added = [];
            for (const record of entries) {
                if (added.some(entry => matchesEntry(entry, record)))
                    throw new DOMException('The cache batch contains a duplicate request', 'InvalidStateError');
                bucket.entries = bucket.entries.filter(entry => !matchesEntry(entry, record));
                bucket.entries.push(record);
                added.push(record);
            }
            return true;
        });
    }

    class Cache {
        constructor(token, name) {
            if (token !== constructorKey)
                throw new TypeError('Illegal constructor');
            cacheNames.set(this, name);
        }

        async match(request, options = {}) {
            const all = await this.matchAll(request, options);
            return all.length > 0 ? all[0] : undefined;
        }

        async matchAll(request, options = {}) {
            const data = loadStoreData();
            const bucket = data.caches.find(c => c.name === cacheNames.get(this));
            if (!bucket)
                return [];
            if (request === undefined)
                return bucket.entries.map(e => deserializeResponse(e.response));
            const reqInfo = resolveRequestInfo(request);
            const results = [];
            for (const entry of bucket.entries) {
                if (matchesEntry(entry, reqInfo, options))
                    results.push(deserializeResponse(entry.response));
            }
            return results;
        }

        async add(request) {
            return this.addAll([request]);
        }

        async addAll(requests) {
            const sources = Array.from(requests, value => new RequestClass(value));
            const requestsToStore = sources.map(requestRecord);
            for (const request of requestsToStore)
                validateRequest(request);
            const budget = { remaining: Store.quota };
            const entries = [];
            for (let i = 0; i < sources.length; ++i) {
                const response = await fetchRequest(sources[i]);
                if (!response.ok)
                    throw new TypeError('Cache.addAll received an unsuccessful response');
                entries.push({ ...requestsToStore[i], response: await serializeResponse(response, budget) });
            }
            commitEntries(this, entries);
        }

        async put(request, response) {
            const record = resolveRequestInfo(request);
            validateRequest(record);
            record.response = await serializeResponse(response, { remaining: Store.quota });
            commitEntries(this, [record]);
        }

        async delete(request, options = {}) {
            const reqInfo = resolveRequestInfo(request);
            const cacheName = cacheNames.get(this);
            const query = { ignoreMethod: Boolean(options?.ignoreMethod), ignoreSearch: Boolean(options?.ignoreSearch),
                ignoreVary: Boolean(options?.ignoreVary) };
            return updateSnapshot(data => {
                const bucket = data.caches.find(candidate => candidate.name === cacheName);
                if (!bucket)
                    return false;
                const before = bucket.entries.length;
                bucket.entries = bucket.entries.filter(entry => !matchesEntry(entry, reqInfo, query));
                return bucket.entries.length !== before;
            });
        }

        async keys(request, options = {}) {
            const data = loadStoreData();
            const bucket = data.caches.find(c => c.name === cacheNames.get(this));
            if (!bucket)
                return [];
            const entries = request === undefined
                ? bucket.entries
                : bucket.entries.filter(e => matchesEntry(e, resolveRequestInfo(request), options));
            return entries.map(e => new RequestClass(e.url, { headers: e.headers || [] }));
        }
    }
    Object.defineProperty(Cache.prototype, Symbol.toStringTag, { value: 'Cache', configurable: true });

    class CacheStorage {
        constructor(token) {
            if (token !== constructorKey)
                throw new TypeError('Illegal constructor');
        }

        async open(cacheName) {
            const name = String(cacheName);
            updateSnapshot(data => {
                if (data.caches.some(candidate => candidate.name === name))
                    return false;
                data.caches.push({ name, entries: [] });
                return true;
            });
            return new Cache(constructorKey, name);
        }

        async has(cacheName) {
            const name = String(cacheName);
            const data = loadStoreData();
            return data.caches.some(c => c.name === name);
        }

        async delete(cacheName) {
            const name = String(cacheName);
            return updateSnapshot(data => {
                const index = data.caches.findIndex(candidate => candidate.name === name);
                if (index === -1)
                    return false;
                data.caches.splice(index, 1);
                return true;
            });
        }

        async keys() {
            const data = loadStoreData();
            return data.caches.map(c => c.name);
        }

        async match(request, options = {}) {
            const data = loadStoreData();
            const reqInfo = resolveRequestInfo(request);
            if (options && options.cacheName !== undefined) {
                const target = String(options.cacheName);
                const bucket = data.caches.find(c => c.name === target);
                if (!bucket)
                    return undefined;
                for (const entry of bucket.entries) {
                    if (matchesEntry(entry, reqInfo, options))
                        return deserializeResponse(entry.response);
                }
                return undefined;
            }
            for (const bucket of data.caches) {
                for (const entry of bucket.entries) {
                    if (matchesEntry(entry, reqInfo, options))
                        return deserializeResponse(entry.response);
                }
            }
            return undefined;
        }
    }
    Object.defineProperty(CacheStorage.prototype, Symbol.toStringTag, { value: 'CacheStorage', configurable: true });

    const cachesInstance = new CacheStorage(constructorKey);
    Object.defineProperty(globalThis, 'Cache', { value: Cache, writable: true, configurable: true });
    Object.defineProperty(globalThis, 'CacheStorage', { value: CacheStorage, writable: true, configurable: true });
    Object.defineProperty(globalThis, 'caches', {
        get() { return cachesInstance; },
        configurable: true,
        enumerable: true
    });

})
)JS";

}

bool installCacheStorage(JSContext* context, const char* profile, StringView origin, JSValueConst platformFunctions)
{
    char path[800];
    if (!buildOriginCachePath(profile, origin, path, sizeof(path)))
        return false;
    JSValue key = JS_NewString(context, path);
    JSValue store = JS_NewObject(context);
    JS_SetPropertyStr(context, store, "quota", JS_NewUint32(context, kMaxCacheSnapshotBytes - sizeof(kCacheMagic)));
    JS_SetPropertyStr(context, store, "read", JS_NewCFunctionData(context, cacheNativeCall, 0, 0, 1, &key));
    JS_SetPropertyStr(context, store, "write", JS_NewCFunctionData(context, cacheNativeCall, 2, 1, 1, &key));
    JS_FreeValue(context, key);
    JSValue init = JS_Eval(context, kCacheJs, sizeof(kCacheJs) - 1, "<cache-storage>", JS_EVAL_TYPE_GLOBAL | JS_EVAL_FLAG_NATIVE_CODE);
    JSValueConst arguments[] { store, platformFunctions };
    JSValue result = JS_IsException(init) ? JS_EXCEPTION : JS_Call(context, init, JS_UNDEFINED, 2, arguments);
    JS_FreeValue(context, init);
    JS_FreeValue(context, store);
    if (JS_IsException(result)) {
        JS_FreeValue(context, JS_GetException(context));
        return false;
    }
    JS_FreeValue(context, result);
    return true;
}

u64 cacheStorageUsage(const char* profile, StringView origin)
{
    char path[800];
    platform::File file;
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
