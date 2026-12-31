R"js(
const idbToken = Symbol();
const idbRequests = new WeakMap();
const idbTransactions = new WeakMap();
const idbConnections = new WeakMap();
const idbStores = new WeakMap();
const idbRanges = new WeakMap();
const idbIndexes = new WeakMap();
const idbIndexLists = new WeakMap();
const idbCursors = new WeakMap();
const idbEvents = new WeakMap();
const idbTrackedEvents = new WeakMap();
const idbTasks = [];
let idbBusy = false;

const idbError = (name, message) => domException(message || name, name);
const idbState = (table, receiver) => {
    const value = table.get(receiver);
    if (!value)
        throw new TypeError("Invalid IndexedDB receiver.");
    return value;
};
const idbSchedule = callback => setTimeout(callback, 0);
const idbFire = (target, event) => {
    trustEvent(event);
    const transaction = idbRequests.get(target)?.transaction;
    if (transaction)
        idbTrackedEvents.set(event, transaction);
    return dispatch(target, event);
};
const idbListenerFailed = event => {
    const transaction = idbTrackedEvents.get(event);
    if (!transaction)
        return;
    const state = idbTransactions.get(transaction);
    if (state.phase !== "running" || state.aborted)
        return;
    state.aborted = true;
    state.accepting = false;
    state.error = idbError("AbortError", "An IndexedDB event handler threw.");
    idbPumpLater(transaction);
};
const idbQueue = operation => {
    idbTasks.push(operation);
    idbNext();
};
const idbNext = () => {
    if (idbBusy || !idbTasks.length)
        return;
    idbBusy = true;
    idbSchedule(() => idbTasks.shift()(() => {
        idbBusy = false;
        idbNext();
    }));
};
const idbLock = (start, fail, shared = false) => {
    const status = mh.idbLock(shared);
    if (status === -1) {
        setTimeout(() => idbLock(start, fail, shared), 10);
        return;
    }
    if (status) {
        fail(idbError("UnknownError", "IndexedDB transaction storage is unavailable."));
        return;
    }
    start();
};
let idbSnapshot = null;
const idbRead = (writable = false) => {
    const origin = mh.origin();
    if (origin === "null")
        throw idbError("SecurityError");
    if (writable || idbSnapshot?.origin !== origin)
        idbSnapshot = null;
    const state = mh.idbRead(idbSnapshot?.state[0] ?? 0);
    if (state === undefined)
        return idbSnapshot.state;
    if (!state)
        throw idbError("UnknownError", "IndexedDB profile storage is unavailable.");
    if (!writable)
        idbSnapshot = { origin, state };
    return state;
};
const idbWrite = (revision, snapshot) => {
    const status = mh.idbWrite(revision, snapshot);
    if (status)
        throw idbError(status === 2 ? "QuotaExceededError" : "UnknownError", "IndexedDB commit failed.");
};

const readDate = Date.prototype.getTime;
const isDate = value => {
    if (value instanceof Date)
        return true;
    if (value === null || typeof value !== "object")
        return false;
    try {
        readDate.call(value);
        return true;
    } catch {
        return false;
    }
};
const idbKey = (key, parents = new Set()) => {
    if (typeof key === "number" && !Number.isNaN(key))
        return key === 0 ? 0 : key;
    if (typeof key === "string")
        return key;
    if (isDate(key) && !Number.isNaN(key.getTime()))
        return new Date(key.getTime());
    if (mh.isBuffer(key) || ArrayBuffer.isView(key)) {
        try {
            return (mh.isBuffer(key) ? new Uint8Array(key) : new Uint8Array(key.buffer, key.byteOffset, key.byteLength)).slice().buffer;
        } catch {}
    }
    if (Array.isArray(key) && !parents.has(key)) {
        parents.add(key);
        const result = Array.from(key, item => idbKey(item, parents));
        parents.delete(key);
        return result;
    }
    throw idbError("DataError", "Invalid IndexedDB key.");
};
const idbKeyType = key => typeof key === "number" ? 0 : isDate(key) ? 1 : typeof key === "string" ? 2 : mh.isBuffer(key) ? 3 : 4;
const idbCompare = (first, second) => {
    const a = idbKeyType(first), b = idbKeyType(second);
    if (a !== b)
        return a < b ? -1 : 1;
    if (a <= 2) {
        if (a === 1) {
            first = first.getTime();
            second = second.getTime();
        }
        return first < second ? -1 : first > second ? 1 : 0;
    }
    if (a === 3) {
        first = new Uint8Array(first);
        second = new Uint8Array(second);
    }
    for (let index = 0; index < Math.min(first.length, second.length); ++index) {
        const order = a === 3 ? first[index] - second[index] : idbCompare(first[index], second[index]);
        if (order)
            return order < 0 ? -1 : 1;
    }
    return first.length < second.length ? -1 : first.length > second.length ? 1 : 0;
};
const idbMatches = (key, range) => {
    if (range.lower !== undefined) {
        const order = idbCompare(key, range.lower);
        if (order < 0 || (order === 0 && range.lowerOpen))
            return false;
    }
    if (range.upper !== undefined) {
        const order = idbCompare(key, range.upper);
        if (order > 0 || (order === 0 && range.upperOpen))
            return false;
    }
    return true;
};
class IDBKeyRange {
    constructor(token, lower, upper, lowerOpen, upperOpen) {
        if (token !== idbToken)
            throw new TypeError("Illegal constructor");
        idbRanges.set(this, { lower, upper, lowerOpen, upperOpen });
    }
    get lower() {
        const value = idbState(idbRanges, this).lower;
        return value === undefined ? undefined : idbKey(value);
    }
    get upper() {
        const value = idbState(idbRanges, this).upper;
        return value === undefined ? undefined : idbKey(value);
    }
    get lowerOpen() { return idbState(idbRanges, this).lowerOpen; }
    get upperOpen() { return idbState(idbRanges, this).upperOpen; }
    includes(key) {
        if (!arguments.length)
            throw new TypeError("A key is required.");
        return idbMatches(idbKey(key), idbState(idbRanges, this));
    }
    static only(key) {
        const value = idbKey(key);
        return new IDBKeyRange(idbToken, value, value, false, false);
    }
    static lowerBound(value, open = false) { return new IDBKeyRange(idbToken, idbKey(value), undefined, !!open, true); }
    static upperBound(value, open = false) { return new IDBKeyRange(idbToken, undefined, idbKey(value), true, !!open); }
    static bound(lower, upper, lowerOpen = false, upperOpen = false) {
        lower = idbKey(lower);
        upper = idbKey(upper);
        const order = idbCompare(lower, upper);
        if (order > 0 || (order === 0 && (lowerOpen || upperOpen)))
            throw idbError("DataError");
        return new IDBKeyRange(idbToken, lower, upper, !!lowerOpen, !!upperOpen);
    }
}
const idbRange = (value, optional) => {
    if (optional && value == null)
        return {};
    const range = idbRanges.get(value);
    if (range)
        return range;
    const key = idbKey(value);
    return { lower: key, upper: key };
};
const idbFind = (records, key, after = false, primary) => {
    let begin = 0, end = records.length;
    while (begin < end) {
        const middle = begin + Math.floor((end - begin) / 2);
        const record = records[middle];
        let order = idbCompare(record[0], key);
        if (!order && primary !== undefined)
            order = idbCompare(record[1], primary);
        if (order < 0 || (after && !order))
            begin = middle + 1;
        else
            end = middle;
    }
    return begin;
};

const idbBounds = (records, range) => [
    range.lower === undefined ? 0 : idbFind(records, range.lower, range.lowerOpen),
    range.upper === undefined ? records.length : idbFind(records, range.upper, !range.upperOpen)
];

const idbTransformValue = (root, special) => {
    const seen = new Map();
    const visit = value => {
        if (value === null || typeof value !== "object")
            return value;
        if (seen.has(value))
            return seen.get(value);
        const replacement = special(value, visit);
        if (replacement !== undefined) {
            seen.set(value, replacement);
            return replacement;
        }
        if (value instanceof Map) {
            const result = new Map();
            seen.set(value, result);
            for (const [k, v] of value)
                result.set(visit(k), visit(v));
            return result;
        }
        if (value instanceof Set) {
            const result = new Set();
            seen.set(value, result);
            for (const v of value)
                result.add(visit(v));
            return result;
        }
        if (mh.isBuffer(value) || ArrayBuffer.isView(value) || isDate(value) || value instanceof RegExp || value instanceof Error)
            return value;
        const result = Array.isArray(value) ? new Array(value.length) : {};
        seen.set(value, result);
        for (const key of Object.keys(value))
            Object.defineProperty(result, key, { value: visit(value[key]), writable: true, enumerable: true, configurable: true });
        return result;
    };
    return visit(root);
};
const idbPack = value => {
    const blobs = [], platform = [];
    const root = idbTransformValue(value, (entry, visit) => {
        const description = describePlatform(entry);
        if (description) {
            const marker = {};
            platform.push([marker, description.map(visit)]);
            return marker;
        }
        if (!blobState.has(entry))
            return undefined;
        const marker = {};
        const data = blobState.get(entry);
        blobs.push([marker, data.parts, data.type, fileState.has(entry) ? [entry.name, entry.lastModified] : null]);
        return marker;
    });
    return [root, blobs, platform];
};
const idbUnpack = packed => {
    if (!packed[1].length && !packed[2]?.length)
        return cloneStructured(packed[0]);
    const platform = new Map(packed[2]);
    const blobs = new Map(packed[1].map(([marker, parts, type, file]) => [marker, file ? new File(parts, file[0], { type, lastModified: file[1] }) : new Blob(parts, { type })]));
    return cloneStructured(idbTransformValue(packed[0], (entry, visit) => blobs.get(entry) ?? (platform.has(entry) ? revivePlatform(platform.get(entry).map(visit)) : undefined)));
};
const idbList = values => {
    const list = values.slice().sort();
    method(list, "contains", value => list.includes(String(value)));
    method(list, "item", index => list[index >>> 0] ?? null);
    return list;
};
class IDBVersionChangeEvent extends Event {
    constructor(type, options = {}) {
        super(type, options);
        eventInit(this, { oldVersion: Number(options?.oldVersion ?? 0), newVersion: options?.newVersion == null ? null : Number(options.newVersion) });
    }
}
eventFields(IDBVersionChangeEvent, ["oldVersion", "newVersion"]);
class IDBRequest extends EventTarget {
    constructor(token, source, transaction) {
        super();
        if (token !== idbToken)
            throw new TypeError("Illegal constructor");
        idbRequests.set(this, { source, transaction, result: undefined, error: null, done: false });
        if (transaction)
            idbEvents.set(this, transaction);
    }
    get source() { return idbState(idbRequests, this).source; }
    get transaction() { return idbState(idbRequests, this).transaction; }
    get readyState() { return idbState(idbRequests, this).done ? "done" : "pending"; }
    get result() {
        const state = idbState(idbRequests, this);
        if (!state.done)
            throw idbError("InvalidStateError");
        return state.result;
    }
    get error() {
        const state = idbState(idbRequests, this);
        if (!state.done)
            throw idbError("InvalidStateError");
        return state.error;
    }
}
class IDBOpenDBRequest extends IDBRequest {}
const idbRequestDone = (request, result, error = null) => {
    const state = idbRequests.get(request);
    state.done = true;
    state.result = result;
    state.error = error;
    return idbFire(request, error ? new Event("error", { bubbles: true, cancelable: true }) : new Event("success"));
};
const idbNames = names => typeof names === "string" ? [names] : Array.from(names, value => String(value));

class IDBTransaction extends EventTarget {
    constructor(token, db, names, mode) {
        super();
        if (token !== idbToken)
            throw new TypeError("Illegal constructor");
        idbEvents.set(this, db);
        idbTransactions.set(this, { db, names, mode, queue: [], handles: new Map(), phase: "queued", accepting: true, error: null, errorRequest: null, scheduled: false });
    }
    get db() { return idbState(idbTransactions, this).db; }
    get mode() { return idbState(idbTransactions, this).mode; }
    get durability() { return "default"; }
    get error() { return idbState(idbTransactions, this).error; }
    get objectStoreNames() { return idbList(idbState(idbTransactions, this).names); }
    objectStore(name) {
        const state = idbState(idbTransactions, this);
        if (state.phase === "finished")
            throw idbError("InvalidStateError");
        name = `${name}`;
        if (!state.names.includes(name))
            throw idbError("NotFoundError");
        let handle = state.handles.get(name);
        if (!handle) {
            handle = new IDBObjectStore(idbToken, this, name);
            state.handles.set(name, handle);
        }
        return handle;
    }
    abort() {
        const state = idbState(idbTransactions, this);
        if (state.phase === "finished" || !state.accepting)
            throw idbError("InvalidStateError");
        state.accepting = false;
        state.aborted = true;
        idbPumpLater(this);
    }
    commit() {
        const state = idbState(idbTransactions, this);
        if (!state.accepting)
            throw idbError("InvalidStateError");
        state.accepting = false;
        idbPumpLater(this);
    }
}

const idbTransactionDone = (transaction, error) => {
    const state = idbTransactions.get(transaction);
    state.phase = "finished";
    state.accepting = false;
    state.error = error;
    const connection = idbConnections.get(state.db);
    if (!state.aborted) {
        connection.schema = state.database.stores.map(store => ({ ...store, records: [] }));
        idbFire(transaction, new Event("complete"));
    } else {
        for (const item of state.queue.splice(0))
            idbRequestDone(item.request, undefined, idbError("AbortError"));
        idbFire(transaction, new Event("abort", { bubbles: true }));
    }
    if (state.finalize)
        state.finalize(state.aborted);
    state.release();
};
const idbPumpLater = transaction => {
    const state = idbTransactions.get(transaction);
    if (state.scheduled || state.phase !== "running")
        return;
    state.scheduled = true;
    idbSchedule(() => {
        state.scheduled = false;
        if (state.aborted) {
            idbTransactionDone(transaction, state.error);
            return;
        }
        const next = state.queue.shift();
        if (next) {
            let result, error = null;
            try { result = next.run(state.database); }
            catch (failure) { error = failure; }
            if (idbRequestDone(next.request, result, error) && error && !state.aborted) {
                state.aborted = true;
                state.error = error;
            }
            idbPumpLater(transaction);
            return;
        }
        try {
            if (state.mode !== "readonly")
                idbWrite(state.revision, state.snapshot);
        } catch (failure) {
            state.aborted = true;
            state.error = failure;
        }
        idbTransactionDone(transaction, state.error);
    });
};
const idbStart = (transaction, revision, snapshot, database, release, finalize) => {
    const state = idbTransactions.get(transaction);
    Object.assign(state, { revision, snapshot, database, release, finalize, phase: "running" });
    idbPumpLater(transaction);
};
const idbRequest = (handle, write, run, source = handle, existing = null) => {
    const { transaction, name } = idbState(idbStores, handle);
    const state = idbTransactions.get(transaction);
    if (!state.accepting || state.phase === "finished")
        throw idbError("TransactionInactiveError");
    if (write && state.mode === "readonly")
        throw idbError("ReadOnlyError");
    const request = existing || new IDBRequest(idbToken, source, transaction);
    if (existing)
        idbRequests.get(request).done = false;
    state.queue.push({ request, run: database => {
        const store = database.stores.find(item => item.name === name);
        if (!store)
            throw idbError("InvalidStateError");
        return run(store);
    }});
    idbPumpLater(transaction);
    return request;
};
const idbStoreSchema = handle => {
    const { transaction, name } = idbState(idbStores, handle);
    const state = idbTransactions.get(transaction);
    const stores = state.database?.stores || idbConnections.get(state.db).schema;
    const store = stores.find(item => item.name === name);
    if (!store)
        throw idbError("InvalidStateError");
    return store;
};

const keyPathPart = /^[\p{ID_Start}$_][\p{ID_Continue}$\u200c\u200d]*$/u;
const validateKeyPath = value => value === "" || value.split(".").every(part => keyPathPart.test(part));
const idbPathValue = (value, path) => {
    if (Array.isArray(path))
        return path.map(part => idbPathValue(value, part));
    if (!path)
        return value;
    for (const part of path.split(".")) {
        if (typeof value === "string" && part === "length") {
            value = value.length;
            continue;
        }
        if (typeof value !== "object" || value === null || !Object.prototype.hasOwnProperty.call(value, part))
            return undefined;
        value = value[part];
    }
    return value;
};
const idbInjectKey = (value, path, key) => {
    const parts = path.split(".");
    for (let index = 0; index < parts.length; ++index) {
        if (value === null || typeof value !== "object")
            throw idbError("DataError");
        const part = parts[index];
        if (index === parts.length - 1 || !Object.prototype.hasOwnProperty.call(value, part))
            Object.defineProperty(value, part, { value: index === parts.length - 1 ? key : {}, writable: true, enumerable: true, configurable: true });
        value = value[part];
    }
};
const idbPut = (handle, value, supplied, overwrite, source = handle) => {
    const state = idbTransactions.get(idbState(idbStores, handle).transaction);
    if (!state.accepting || state.phase === "finished")
        throw idbError("TransactionInactiveError");
    if (state.mode === "readonly")
        throw idbError("ReadOnlyError");
    const metadata = idbStoreSchema(handle);
    const primary = metadata.keyPath;
    const explicit = supplied !== undefined;
    if (explicit && primary !== null)
        throw idbError("DataError");
    if (!explicit && primary === null && !metadata.autoIncrement)
        throw idbError("DataError");
    const copy = global.structuredClone(value);
    const inline = primary === null ? undefined : idbPathValue(copy, primary);
    const key = explicit ? idbKey(supplied) : inline === undefined ? undefined : idbKey(inline);
    if (primary !== null && key === undefined && !metadata.autoIncrement)
        throw idbError("DataError");
    if (primary !== null && key === undefined)
        idbInjectKey(global.structuredClone(copy), primary, 1);
    return idbRequest(handle, true, store => {
        let actual = key;
        let generator = store.next;
        if (actual === undefined) {
            if (generator > 2 ** 53)
                throw idbError("ConstraintError");
            actual = generator;
            generator = generator === 2 ** 53 ? Infinity : generator + 1;
            if (primary !== null)
                idbInjectKey(copy, primary, actual);
        } else if (store.autoIncrement && typeof actual === "number" && actual >= generator) {
            generator = actual >= 2 ** 53 ? Infinity : Math.floor(actual) + 1;
        }
        const index = idbFind(store.records, actual);
        const replace = index < store.records.length && !idbCompare(store.records[index][0], actual);
        if (replace && !overwrite)
            throw idbError("ConstraintError");
        const packed = idbPack(copy);
        for (const metadata of store.indexes || []) {
            if (!metadata.unique)
                continue;
            const keys = idbIndexKeys(copy, metadata);
            const entries = idbIndexEntries(store, metadata);
            if (keys.some(key => entries.some(entry => idbCompare(entry[0], key) === 0 && idbCompare(entry[1], actual) !== 0)))
                throw idbError("ConstraintError");
        }
        store.records.splice(index, replace ? 1 : 0, [actual, packed]);
        idbIndexLists.delete(store);
        store.next = generator;
        return idbKey(actual);
    }, source);
};
const idbLimit = value => {
    const count = Math.trunc(Number(value));
    if (!Number.isFinite(count) || count < 0 || count > 0xffffffff)
        throw new TypeError("Invalid IndexedDB result count.");
    return count || Infinity;
};
const idbResults = (handle, query, optional, values, count) => {
    const range = idbRange(query, optional);
    return idbRequest(handle, false, store => {
        const records = store.records;
        const [begin, end] = idbBounds(records, range);
        if (count === null)
            return Math.max(0, end - begin);
        const results = [];
        for (let i = begin; i < end && results.length < count; ++i)
            results.push(values ? idbUnpack(records[i][1]) : idbKey(records[i][0]));
        return optional ? results : results[0];
    });
};

class IDBObjectStore {
    constructor(token, transaction, name) {
        if (token !== idbToken)
            throw new TypeError("Illegal constructor");
        idbStores.set(this, { transaction, name });
    }
    get transaction() { return idbState(idbStores, this).transaction; }
    get name() { return idbState(idbStores, this).name; }
    get keyPath() {
        const path = idbStoreSchema(this).keyPath;
        return Array.isArray(path) ? path.slice() : path;
    }
    get indexNames() { return idbList((idbStoreSchema(this).indexes || []).map(index => index.name)); }
    index(name) {
        name = `${name}`;
        const metadata = (idbStoreSchema(this).indexes || []).find(index => index.name === name);
        if (!metadata)
            throw idbError("NotFoundError");
        let handles = idbStores.get(this).indexes;
        if (!handles) {
            handles = new Map();
            idbStores.get(this).indexes = handles;
        }
        if (!handles.has(name))
            handles.set(name, new IDBIndex(idbToken, this, name));
        return handles.get(name);
    }
    createIndex(name, keyPath, options = {}) {
        if (arguments.length < 2)
            throw new TypeError("Index name and key path are required.");
        const state = idbTransactions.get(this.transaction);
        if (state.mode !== "versionchange" || state.phase !== "running")
            throw idbError("InvalidStateError");
        if (!state.accepting)
            throw idbError("TransactionInactiveError");
        name = `${name}`;
        keyPath = Array.isArray(keyPath) ? Array.from(keyPath, part => `${part}`) : `${keyPath}`;
        if (!(Array.isArray(keyPath) ? keyPath.length && keyPath.every(validateKeyPath) : validateKeyPath(keyPath)))
            throw idbError("SyntaxError");
        const store = idbStoreSchema(this);
        const indexes = store.indexes || (store.indexes = []);
        if (indexes.some(index => index.name === name))
            throw idbError("ConstraintError");
        const multiEntry = !!options?.multiEntry;
        const unique = !!options?.unique;
        if (multiEntry && Array.isArray(keyPath))
            throw idbError("InvalidAccessError");
        const metadata = { name, keyPath, multiEntry, unique };
        indexes.push(metadata);
        if (unique) {
            const rows = idbIndexEntries(store, metadata);
            if (rows.some((row, index) => index > 0 && idbCompare(row[0], rows[index - 1][0]) === 0)) {
                state.aborted = true;
                state.accepting = false;
                state.error = idbError("ConstraintError");
                idbPumpLater(this.transaction);
            }
        }
        return this.index(name);
    }
    deleteIndex(name) {
        const state = idbTransactions.get(this.transaction);
        if (state.mode !== "versionchange" || state.phase !== "running")
            throw idbError("InvalidStateError");
        if (!state.accepting)
            throw idbError("TransactionInactiveError");
        name = `${name}`;
        const store = idbStoreSchema(this);
        const index = (store.indexes || []).findIndex(item => item.name === name);
        if (index < 0)
            throw idbError("NotFoundError");
        store.indexes.splice(index, 1);
        idbStores.get(this).indexes?.delete(name);
        idbIndexLists.delete(store);
    }
    get autoIncrement() { return idbStoreSchema(this).autoIncrement; }
    add(value, key) {
        if (!arguments.length) throw new TypeError("A value is required.");
        return idbPut(this, value, key, false);
    }
    put(value, key) {
        if (!arguments.length) throw new TypeError("A value is required.");
        return idbPut(this, value, key, true);
    }
    get(query) { return idbResults(this, query, false, true, 1); }
    getKey(query) { return idbResults(this, query, false, false, 1); }
    getAll(query, limit = 0) { return idbResults(this, query, true, true, idbLimit(limit)); }
    getAllKeys(query, limit = 0) { return idbResults(this, query, true, false, idbLimit(limit)); }
    count(query) { return idbResults(this, query, true, false, null); }
    delete(query) {
        const range = idbRange(query, false);
        return idbRequest(this, true, store => {
            const [begin, end] = idbBounds(store.records, range);
            store.records.splice(begin, end - begin);
            idbIndexLists.delete(store);
        });
    }
    clear() {
        return idbRequest(this, true, store => {
            store.records = [];
            idbIndexLists.delete(store);
        });
    }
    openCursor(query, direction = "next") { return idbOpenCursor(this, query, direction, false); }
    openKeyCursor(query, direction = "next") { return idbOpenCursor(this, query, direction, true); }
}

const idbIndexKeys = (value, metadata) => {
    const selected = idbPathValue(value, metadata.keyPath);
    const candidates = metadata.multiEntry && Array.isArray(selected) ? selected : [selected];
    const keys = [];
    for (const candidate of candidates) {
        let key;
        try { key = idbKey(candidate); }
        catch (error) { if (error.name !== "DataError") throw error; continue; }
        if (!keys.some(existing => idbCompare(existing, key) === 0))
            keys.push(key);
    }
    return keys;
};
const idbIndexEntries = (store, metadata) => {
    let state = idbIndexLists.get(store);
    if (!state) {
        state = new Map();
        idbIndexLists.set(store, state);
    }
    if (state.has(metadata))
        return state.get(metadata);
    const rows = [];
    for (const [primary, value] of store.records) {
        for (const key of idbIndexKeys(idbUnpack(value), metadata))
            rows.push([key, primary, value]);
    }
    rows.sort((first, second) => idbCompare(first[0], second[0]) || idbCompare(first[1], second[1]));
    state.set(metadata, rows);
    return rows;
};

const idbIndexMetadata = (handle, store) => {
    const state = idbState(idbIndexes, handle);
    const metadata = ((store || idbStoreSchema(state.handle)).indexes || []).find(index => index.name === state.name);
    if (!metadata)
        throw idbError("InvalidStateError");
    return metadata;
};
const idbIndexResults = (handle, query, optional, type, limit) => {
    const { handle: objectStore } = idbState(idbIndexes, handle);
    const range = idbRange(query, optional);
    return idbRequest(objectStore, false, store => {
        const rows = idbIndexEntries(store, idbIndexMetadata(handle, store));
        const [begin, end] = idbBounds(rows, range);
        if (type === "count")
            return end - begin;
        const selected = rows.slice(begin, Math.min(end, begin + limit)).map(row => type === "key" ? idbKey(row[1]) : idbUnpack(row[2]));
        return optional ? selected : selected[0];
    }, handle);
};
class IDBIndex {
    constructor(token, handle, name) {
        if (token !== idbToken)
            throw new TypeError("Illegal constructor");
        idbIndexes.set(this, { handle, name });
    }
    get name() { return idbState(idbIndexes, this).name; }
    get objectStore() { return idbState(idbIndexes, this).handle; }
    get keyPath() {
        const path = idbIndexMetadata(this).keyPath;
        return Array.isArray(path) ? path.slice() : path;
    }
    get unique() { return idbIndexMetadata(this).unique; }
    get multiEntry() { return idbIndexMetadata(this).multiEntry; }
    get(query) { return idbIndexResults(this, query, false, "value", 1); }
    getKey(query) { return idbIndexResults(this, query, false, "key", 1); }
    getAll(query, limit = 0) { return idbIndexResults(this, query, true, "value", idbLimit(limit)); }
    getAllKeys(query, limit = 0) { return idbIndexResults(this, query, true, "key", idbLimit(limit)); }
    count(query) { return idbIndexResults(this, query, true, "count", 0); }
    openCursor(query, direction = "next") { return idbOpenCursor(this, query, direction, false); }
    openKeyCursor(query, direction = "next") { return idbOpenCursor(this, query, direction, true); }
}

const idbCursorRun = (cursor, count, target, primary) => store => {
    const state = idbCursors.get(cursor);
    const indexed = idbIndexes.has(state.source);
    const rows = indexed ? idbIndexEntries(store, idbIndexMetadata(state.source, store)) : store.records;
    const [begin, end] = idbBounds(rows, state.range);
    const forward = state.sign > 0;
    let index = forward ? begin : end - 1;
    if (target !== undefined || state.position) {
        const resume = target === undefined;
        const key = resume ? state.position[0] : target;
        const secondary = resume && indexed && !state.unique ? state.position[1] : primary;
        const offset = idbFind(rows, key, forward === resume, secondary);
        index = forward ? Math.max(begin, offset) : Math.min(end, offset) - 1;
    }
    if (indexed && state.unique) {
        while (index >= begin && index < end && --count > 0)
            index = idbFind(rows, rows[index][0], forward) - (forward ? 0 : 1);
        if (!forward && index >= begin && index < end)
            index = idbFind(rows, rows[index][0]);
    } else {
        index += state.sign * (count - 1);
    }
    let row = index >= begin && index < end ? rows[index] : null;
    if (row && !indexed)
        row = [row[0], row[0], row[1]];
    state.position = row;
    state.valid = !!row;
    if (row) {
        state.key = idbKey(row[0]);
        state.primary = idbKey(row[1]);
        if (!state.keyOnly)
            state.value = idbUnpack(row[2]);
    }
    return row ? cursor : null;
};
const idbOpenCursor = (source, query, direction, keyOnly) => {
    direction = `${direction}`;
    if (!["next", "prev", "nextunique", "prevunique"].includes(direction))
        throw new TypeError("Invalid cursor direction.");
    const range = idbRange(query, true);
    const handle = idbIndexes.get(source)?.handle || source;
    const cursor = keyOnly ? new IDBCursor(idbToken) : new IDBCursorWithValue(idbToken);
    const state = { source, handle, range, direction, keyOnly, sign: direction.startsWith("prev") ? -1 : 1, unique: direction.endsWith("unique"), valid: false, position: null };
    idbCursors.set(cursor, state);
    state.request = idbRequest(handle, false, idbCursorRun(cursor, 1), source);
    return state.request;
};
const idbAdvanceCursor = (cursor, count, target, primary) => {
    const state = idbState(idbCursors, cursor);
    if (!state.valid)
        throw idbError("InvalidStateError");
    if (target !== undefined) {
        const order = state.sign * idbCompare(target, state.position[0]);
        if (order < 0 || (order === 0 && (primary === undefined || state.sign * idbCompare(primary, state.position[1]) <= 0)))
            throw idbError("DataError");
    }
    idbRequest(state.handle, false, idbCursorRun(cursor, count, target, primary), state.source, state.request);
    state.valid = false;
};
class IDBCursor {
    constructor(token) {
        if (token !== idbToken)
            throw new TypeError("Illegal constructor");
    }
    get source() { return idbState(idbCursors, this).source; }
    get request() { return idbState(idbCursors, this).request; }
    get direction() { return idbState(idbCursors, this).direction; }
    get key() { return idbState(idbCursors, this).key; }
    get primaryKey() { return idbState(idbCursors, this).primary; }
    continue(key) { idbAdvanceCursor(this, 1, key === undefined ? undefined : idbKey(key)); }
    continuePrimaryKey(key, primary) {
        const state = idbState(idbCursors, this);
        if (!idbIndexes.has(state.source) || state.unique)
            throw idbError("InvalidAccessError");
        idbAdvanceCursor(this, 1, idbKey(key), idbKey(primary));
    }
    advance(count) {
        count = Math.trunc(Number(count));
        if (!Number.isFinite(count) || count < 1 || count > 0xffffffff)
            throw new TypeError("Cursor count must be a positive unsigned integer.");
        idbAdvanceCursor(this, count);
    }
    update(value) {
        const state = idbState(idbCursors, this);
        if (!state.valid || state.keyOnly)
            throw idbError("InvalidStateError");
        const path = idbStoreSchema(state.handle).keyPath;
        const key = state.position[1];
        if (path !== null && idbCompare(idbKey(idbPathValue(value, path)), key) !== 0)
            throw idbError("DataError");
        return idbPut(state.handle, value, path === null ? key : undefined, true, this);
    }
    delete() {
        const state = idbState(idbCursors, this);
        if (!state.valid)
            throw idbError("InvalidStateError");
        const key = state.position[1];
        return idbRequest(state.handle, true, store => {
            const index = idbFind(store.records, key);
            if (index < store.records.length && idbCompare(store.records[index][0], key) === 0)
                store.records.splice(index, 1);
            idbIndexLists.delete(store);
        }, this);
    }
}
class IDBCursorWithValue extends IDBCursor {
    get value() { return idbState(idbCursors, this).value; }
}

const idbClose = db => {
    const state = idbConnections.get(db);
    if (state.closed || state.pending)
        return;
    state.closed = true;
    if (state.watch)
        clearTimeout(state.watch);
    if (state.lease >= 0) {
        mh.idbConnection(3, state.lease);
        state.lease = -1;
    }
};

const idbWatch = (db, lease) => {
    const state = idbConnections.get(db);
    state.lease = lease;
    const poll = () => {
        if (state.closed)
            return;
        const intent = mh.idbConnection(5, state.name);
        if (intent && intent !== state.lastIntent && !state.closing) {
            state.lastIntent = intent;
            const version = JSON.parse(intent).version;
            idbFire(db, new IDBVersionChangeEvent("versionchange", { oldVersion: state.version, newVersion: version }));
        }
        if (!state.closed)
            state.watch = setTimeout(poll, 100);
    };
    state.watch = setTimeout(poll, 100);
};

class IDBDatabase extends EventTarget {
    constructor(token, database) {
        super();
        if (token !== idbToken)
            throw new TypeError("Illegal constructor");
        idbConnections.set(this, { name: database.name, version: database.version, schema: database.stores.map(store => ({ ...store, records: [] })), pending: 0, lease: -1 });
    }
    get name() { return idbState(idbConnections, this).name; }
    get version() { return idbState(idbConnections, this).version; }
    get objectStoreNames() {
        const state = idbState(idbConnections, this);
        return idbList(state.upgrade?.objectStoreNames || state.schema.map(store => store.name));
    }
    createObjectStore(name, options = {}) {
        const connection = idbState(idbConnections, this);
        const transaction = connection.upgrade;
        const state = transaction && idbTransactions.get(transaction);
        if (!state || state.phase !== "running")
            throw idbError("InvalidStateError");
        if (!state.accepting)
            throw idbError("TransactionInactiveError");
        name = `${name}`;
        let path = options?.keyPath ?? null;
        if (path !== null)
            path = Array.isArray(path) ? Array.from(path, part => `${part}`) : `${path}`;
        if (path !== null && !(Array.isArray(path) ? path.length && path.every(validateKeyPath) : validateKeyPath(path)))
            throw idbError("SyntaxError");
        const autoIncrement = !!options?.autoIncrement;
        if (autoIncrement && (path === "" || Array.isArray(path)))
            throw idbError("InvalidAccessError");
        if (state.names.includes(name))
            throw idbError("ConstraintError");
        state.database.stores.push({ name, keyPath: path, autoIncrement, next: 1, records: [], indexes: [] });
        state.names.push(name);
        return transaction.objectStore(name);
    }
    deleteObjectStore(name) {
        const connection = idbState(idbConnections, this);
        const transaction = connection.upgrade;
        const state = transaction && idbTransactions.get(transaction);
        if (!state || state.phase !== "running")
            throw idbError("InvalidStateError");
        if (!state.accepting)
            throw idbError("TransactionInactiveError");
        name = `${name}`;
        const index = state.database.stores.findIndex(store => store.name === name);
        if (index < 0)
            throw idbError("NotFoundError");
        state.database.stores.splice(index, 1);
        state.names = state.names.filter(key => key !== name);
        state.handles.delete(name);
    }
    transaction(names, mode = "readonly") {
        const connection = idbState(idbConnections, this);
        if (connection.upgrade || connection.closing)
            throw idbError("InvalidStateError");
        mode = `${mode}`;
        if (mode !== "readonly" && mode !== "readwrite")
            throw new TypeError("Invalid IndexedDB transaction mode.");
        const scope = Array.from(new Set(idbNames(names)));
        if (!scope.length)
            throw idbError("InvalidAccessError");
        if (scope.some(name => !connection.schema.some(store => store.name === name)))
            throw idbError("NotFoundError");
        const transaction = new IDBTransaction(idbToken, this, scope, mode);
        ++connection.pending;
        idbQueue(release => {
            let locked = false;
            const finish = () => {
                if (locked)
                    mh.idbUnlock();
                --connection.pending;
                if (connection.closing)
                    idbClose(this);
                release();
            };
            const fail = error => {
                const state = idbTransactions.get(transaction);
                state.aborted = true;
                state.release = finish;
                idbTransactionDone(transaction, error);
            };
            const start = () => {
                try {
                    const [revision, snapshot] = idbRead(mode !== "readonly");
                    const database = snapshot.find(item => item.name === connection.name);
                    if (!database || database.version !== connection.version)
                        throw idbError("AbortError", "The database version changed.");
                    idbStart(transaction, revision, snapshot, database, finish);
                } catch (error) { fail(error); }
            };
            idbLock(() => { locked = true; start(); }, fail, mode === "readonly");
        });
        return transaction;
    }
    close() {
        const state = idbState(idbConnections, this);
        state.closing = true;
        idbClose(this);
    }
}

const idbOpen = (name, version, deleting) => {
    if (mh.origin() === "null")
        throw idbError("SecurityError");
    const request = new IDBOpenDBRequest(idbToken, null, null);
    idbQueue(release => {
        let gate = -1, exclusive = -1, intent = false, locked = false;
        const clearIntent = () => {
            if (intent) mh.idbConnection(4, name, "");
            intent = false;
        };
        const releaseExclusive = () => {
            if (exclusive >= 0) mh.idbConnection(3, exclusive);
            exclusive = -1;
        };
        const done = () => {
            if (locked) mh.idbUnlock();
            clearIntent();
            releaseExclusive();
            if (gate >= 0) mh.idbConnection(3, gate);
            release();
        };
        const fail = error => { idbRequestDone(request, undefined, error); done(); };
        const storageError = () => fail(idbError("UnknownError", "IndexedDB connection storage is unavailable."));
        const connect = db => {
            clearIntent();
            releaseExclusive();
            const lease = mh.idbConnection(1, name);
            if (lease < 0) {
                db.close();
                idbRequestDone(request, undefined, idbError("UnknownError", "IndexedDB connection lock is unavailable."));
            } else {
                idbWatch(db, lease);
                idbRequestDone(request, db);
            }
        };
        const write = () => {
            locked = true;
            let revision, snapshot;
            try { [revision, snapshot] = idbRead(true); } catch (error) { fail(error); return; }
            const index = snapshot.findIndex(item => item.name === name);
            const previous = index < 0 ? null : snapshot[index];
            const oldVersion = previous?.version ?? 0;
            if (deleting) {
                try {
                    if (index >= 0) {
                        snapshot.splice(index, 1);
                        idbWrite(revision, snapshot);
                    }
                } catch (error) { fail(error); return; }
                idbRequests.get(request).done = true;
                idbFire(request, new IDBVersionChangeEvent("success", { oldVersion }));
                done();
                return;
            }
            const nextVersion = version ?? (oldVersion || 1);
            const database = previous || { name, version: 0, stores: [] };
            database.version = nextVersion;
            if (!previous)
                snapshot.push(database);
            const db = new IDBDatabase(idbToken, database);
            const transaction = new IDBTransaction(idbToken, db, database.stores.map(store => store.name), "versionchange");
            const connection = idbConnections.get(db);
            connection.upgrade = transaction;
            const state = idbRequests.get(request);
            Object.assign(state, { done: true, result: db, transaction });
            idbStart(transaction, revision, snapshot, database, done, aborted => {
                connection.upgrade = null;
                state.transaction = null;
                if (aborted || connection.closing) {
                    db.close();
                    idbRequestDone(request, undefined, idbError("AbortError"));
                } else {
                    connect(db);
                }
            });
            idbFire(request, new IDBVersionChangeEvent("upgradeneeded", { oldVersion, newVersion: nextVersion }));
        };
        const awaitConnections = (oldVersion, nextVersion, reported) => {
            exclusive = mh.idbConnection(2, name);
            if (exclusive >= 0) {
                idbLock(write, fail);
                return;
            }
            if (exclusive !== -1) {
                storageError();
                return;
            }
            if (!intent) {
                intent = mh.idbConnection(4, name, JSON.stringify({ version: nextVersion, time: Date.now(), nonce: Math.random() }));
                if (!intent) {
                    storageError();
                    return;
                }
                setTimeout(() => awaitConnections(oldVersion, nextVersion, false), 140);
                return;
            }
            if (!reported)
                idbFire(request, new IDBVersionChangeEvent("blocked", { oldVersion, newVersion: nextVersion }));
            setTimeout(() => awaitConnections(oldVersion, nextVersion, true), 35);
        };
        const start = () => {
            gate = mh.idbConnection(0, name);
            if (gate === -1) {
                setTimeout(start, 35);
                return;
            }
            if (gate < 0) {
                storageError();
                return;
            }
            clearIntent();
            let snapshot;
            try { [, snapshot] = idbRead(); } catch (error) { fail(error); return; }
            const previous = snapshot.find(item => item.name === name);
            const oldVersion = previous?.version ?? 0;
            const nextVersion = version ?? (oldVersion || 1);
            if (!deleting && nextVersion < oldVersion) {
                fail(idbError("VersionError"));
                return;
            }
            if (!deleting && previous && nextVersion === oldVersion) {
                connect(new IDBDatabase(idbToken, previous));
                done();
                return;
            }
            awaitConnections(oldVersion, deleting ? null : nextVersion, false);
        };
        start();
    });
    return request;
};
class IDBFactory {
    constructor(token) {
        if (token !== idbToken)
            throw new TypeError("Illegal constructor");
    }
    open(name, version) {
        if (!arguments.length)
            throw new TypeError("A database name is required.");
        name = `${name}`;
        if (version !== undefined) {
            version = Math.trunc(Number(version));
            if (!Number.isSafeInteger(version) || version < 1)
                throw new TypeError("Invalid database version.");
        }
        return idbOpen(name, version, false);
    }
    deleteDatabase(name) {
        if (!arguments.length)
            throw new TypeError("A database name is required.");
        return idbOpen(`${name}`, undefined, true);
    }
    cmp(first, second) {
        if (arguments.length < 2)
            throw new TypeError("Two keys are required.");
        return idbCompare(idbKey(first), idbKey(second));
    }
    databases() {
        return new Promise((resolve, reject) => idbSchedule(() => {
            try { resolve(idbRead()[1].map(({ name, version }) => ({ name, version }))); }
            catch (error) { reject(error); }
        }));
    }
}
const indexedDB = new IDBFactory(idbToken);

for (const [type, names] of [[IDBRequest, ["success", "error"]], [IDBOpenDBRequest, ["upgradeneeded", "blocked"]], [IDBTransaction, ["complete", "abort", "error"]], [IDBDatabase, ["versionchange", "abort", "error", "close"]]]) {
    for (const name of names) {
        getter(type.prototype, "on" + name, function () { return handlers.get(this)?.get(name) || null; }, function (value) { setHandler(this, name, value); });
    }
}
)js"
