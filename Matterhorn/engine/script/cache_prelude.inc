R"JS(
(function(Store, { cacheResponseBytes, isResponse, restoreResponse }) {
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
        return restoreResponse({ type: 'default', url: '', redirected: false, ...record }, noBody ? null : new Uint8Array(record.body).buffer);
    }

    function validateRequest(request) {
        if (request.method !== 'GET' || !/^https?:/.test(request.url))
            throw new TypeError('Cache writes require an HTTP(S) GET request');
    }

    async function serializeResponse(response, budget) {
        if (!isResponse(response))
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
)JS"
