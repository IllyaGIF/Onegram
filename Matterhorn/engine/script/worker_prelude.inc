R"js((function (global) {
"use strict";
const mh = global.__mhWorkerNative;
delete global.__mhWorkerNative;
const listeners = new WeakMap();
const abortStates = new WeakMap();
const handlers = new WeakMap();
const { href, origin, scheme, host, hostname, port, pathname, search, hash, secure } = mh.location();

)js"
#include "script/base_prelude.inc"
#include "script/intl_prelude.inc"
R"js(
const requests = new Map();
const deferredEvents = [];
let nextRequest = 1;
const receiveRequestEvent = ([id, ...event]) => {
    if (id === "port") {
        portRelay.deliver(event);
        return;
    }
    if (id === "lock") {
        receiveLockEvent(event);
        return;
    }
    if (id === "socket") {
        receiveSocketEvent(event);
        return;
    }
    if (id === "broadcast") {
        const [channel, ...message] = event;
        broadcastCallbacks.get(channel)?.(...message);
        return;
    }
    const request = requests.get(id);
    if (!request)
        return;
    if (event[0] === "uploaded") {
        request.uploaded = event[1];
        return;
    }
    if (event[0] === 2)
        requests.delete(id);
    request.callback(...event);
};
const flushDeferredEvents = () => {
    while (deferredEvents.length)
        receiveRequestEvent(deferredEvents.shift());
};
const waitForResponse = id => {
    let head = null;
    const chunks = [];
    for (;;) {
        const message = mh.waitNetwork();
        if (message === undefined)
            return null;
        if (message[0] !== id) {
            if (!deferredEvents.length)
                setTimeout(flushDeferredEvents, 0);
            deferredEvents.push(message);
            continue;
        }
        const [, event, status, headerText, address, buffer, type, , statusText] = message;
        if (event === 0)
            head = [status, headerText, statusText, address, type];
        else if (event === 1)
            chunks.push(new Uint8Array(buffer));
        else if (event === 2) {
            if (status || !head)
                return null;
            const body = new Uint8Array(chunks.reduce((total, chunk) => total + chunk.byteLength, 0));
            let offset = 0;
            for (const chunk of chunks) {
                body.set(chunk, offset);
                offset += chunk.byteLength;
            }
            return [...head.slice(0, 4), body.buffer, head[4]];
        }
    }
};
const broadcastCallbacks = new Map();
let nextBroadcast = 1;
Object.assign(mh, {
    broadcastActive() { return true; },
    broadcastOpen(name, callback) {
        const id = nextBroadcast++;
        if (mh.sendNetwork(["broadcast", "open", id, name]) !== 0)
            throw domException("Too many broadcast channels", "QuotaExceededError");
        broadcastCallbacks.set(id, callback);
        return id;
    },
    broadcastPost(id, name, graph) {
        const status = mh.sendNetwork(["broadcast", "post", id, name, graph]);
        if (status === 1)
            throw domException("The broadcast message could not be cloned", "DataCloneError");
        if (status !== 0)
            throw domException("The broadcast message queue is full", "QuotaExceededError");
    },
    broadcastClose(id) {
        if (broadcastCallbacks.delete(id))
            mh.sendNetwork(["broadcast", "close", id]);
    },
    portDocumentActive() { return true; },
    captureBlobUrl() { return undefined; },
    createBlobUrl(type, buffer) {
        const address = mh.blobAddress();
        if (mh.sendNetwork(["createBlobUrl", type, buffer, address]) !== 0)
            throw domException("Object URL storage is unavailable", "QuotaExceededError");
        return address;
    },
    revokeBlobUrl(address) { mh.sendNetwork(["revokeBlobUrl", address]); },
    request(method, url, headers, body, callback, options, streaming, blob, scripted, synchronous, lastEventId) {
        const id = nextRequest++;
        const sent = { ...options, referrer: options.referrer ?? href };
        if (mh.sendNetwork(["request", id, method, url, headers, body, sent, !!scripted]) !== 0)
            return synchronous ? null : 0;
        if (synchronous)
            return waitForResponse(id);
        requests.set(id, { callback, uploaded: 0 });
        return id;
    },
    abort(id) {
        if (requests.delete(id))
            mh.sendNetwork(["abort", id]);
    },
    requestPause(id, paused, peak) {
        if (requests.has(id))
            mh.sendNetwork(["pause", id, paused, peak]);
    },
    requestUploaded(id) { return requests.get(id)?.uploaded ?? 0; },
});

const refreshListeners = target => {
    refreshAbortRetention(target);
    refreshBroadcastRetention(target);
};
const noteListener = () => false;
const passiveByDefault = () => false;
const prepareHandler = () => {};
const eventReceiver = target => target ?? globalThis;
const isEventReceiver = target => target === globalThis || target instanceof EventTarget;
const foreignReceiver = () => undefined;
const activateEventTarget = () => undefined;
)js"
#include "script/event_target_prelude.inc"
R"js(
const visiblePath = path => path.slice();
)js"
#include "script/event_prelude.inc"
R"js(
const callHandler = (target, event, state) => {
    const handler = handlers.get(target)?.get(state.type);
    if (typeof handler !== "function")
        return;
    if (state.type === "error" && target === global && event instanceof ErrorEvent) {
        if (handler.call(target, event.message, event.filename, event.lineno, event.colno, event.error) === true)
            event.preventDefault();
    } else if (handler.call(target, event) === false) {
        event.preventDefault();
    }
};
const callListener = (target, event, state, entry) => {
    try {
        if (entry.handler) {
            callHandler(target, event, state);
            return;
        }
        if (entry.once)
            target.removeEventListener(state.type, entry.callback, entry.capture);
        state.passive = entry.passive;
        const callback = entry.callback;
        if (typeof callback === "function") {
            callback.call(target, event);
            return;
        }
        const handleEvent = callback.handleEvent;
        if (typeof handleEvent !== "function")
            throw new TypeError("The event listener has no callable handleEvent member.");
        Reflect.apply(handleEvent, callback, [event]);
    } catch (error) {
        idbListenerFailed(event);
        reportError(error);
    } finally {
        state.passive = false;
        if (state.trusted)
            mh.runMicrotasks();
    }
};
const dispatch = (target, event) => {
    const state = eventSlot(event);
    const path = [target];
    if (state.type === "error" || state.type === "abort") {
        for (let parent = idbEvents.get(target); parent; parent = idbEvents.get(parent))
            path.push(parent);
    }
    Object.assign(state, { dispatching: true, target, path });
    const visit = (index, capture) => {
        if (state.stopped || index && !capture && !state.bubbles)
            return;
        state.currentTarget = path[index];
        state.eventPhase = !index ? 2 : capture ? 1 : 3;
        for (const entry of listeners.get(path[index])?.get(state.type) ?? []) {
            if (!state.immediate && !entry.removed && entry.capture === capture)
                callListener(path[index], event, state, entry);
        }
    };
    for (let index = path.length - 1; index >= 0; --index)
        visit(index, true);
    for (let index = 0; index < path.length; ++index)
        visit(index, false);
    Object.assign(state, { dispatching: false, currentTarget: null, eventPhase: 0, path: null, stopped: false, immediate: false });
    return !state.defaultPrevented;
};
let reportingError = false;
const reportError = error => {
    if (!reportingError) {
        reportingError = true;
        try {
            const [message, filename, lineno, colno] = mh.errorSite(error);
            if (!dispatch(global, trustEvent(new ErrorEvent("error", { cancelable: true, message, filename, lineno, colno, error }))))
                return;
        } finally {
            reportingError = false;
        }
    }
    mh.reportError(error);
};
const exposedHandler = (target, type) => handlers.get(target)?.get(type) ?? null;
const assignHandler = setHandler;
const installHandlers = (target, names) => {
    for (const name of names)
        getter(target, "on" + name, function () { return exposedHandler(this ?? global, name); }, function (value) { assignHandler(this ?? global, name, value); });
};
const baseAddress = () => href;
const resolveAddress = address => mh.urlParts(address, href)?.[0] ?? null;
const formSource = form => {
    if (form !== undefined)
        throw new TypeError("Expected an HTML form");
    return [];
};
const responseDocuments = null;
const windowPlatform = null;
let cryptoKeys = null;
const timeOrigin = mh.now();
const performance = Object.freeze({ now: () => mh.now() - timeOrigin, timeOrigin: Date.now() });
)js"
#include "script/data_prelude.inc"
#include "script/request_prelude.inc"
#include "script/image_data_prelude.inc"
#include "script/port_prelude.inc"
#include "script/clone_prelude.inc"
#include "script/lock_prelude.inc"
#include "script/broadcast_prelude.inc"
R"js(
mh.origin = () => origin;
)js"
#include "script/idb_prelude.inc"
R"js(
const lockQueries = new Map();
const lockOperations = {
    check() {
        if (origin === "null")
            throw domException("Locks are not available for this origin.", "SecurityError");
    },
    request(...values) { mh.sendNetwork(["lock", "request", ...values]); },
    release(id) { mh.sendNetwork(["lock", "release", id]); },
    query(callback) {
        const id = nextLockRequest++;
        lockQueries.set(id, callback);
        mh.sendNetwork(["lock", "query", id]);
    },
};
const receiveLockEvent = ([kind, id, value]) => {
    if (kind === "notice") {
        receiveLock(id, value);
        return;
    }
    const callback = lockQueries.get(id);
    lockQueries.delete(id);
    callback(value);
};
const portRelay = createPortRelay(1, message => { mh.sendNetwork(["port", ...message]); });

const socketEntries = new Map();
let nextSocket = 1;
const sendSocket = (id, ...message) => mh.sendNetwork(["socket", id, ...message]);
const queueSocketMessage = (id, data, size) => {
    const entry = socketEntries.get(id);
    if (!entry)
        return;
    entry.queued += size;
    sendSocket(id, "send", data, size);
};
const createSockets = native => ({
    resolveUrl: address => native.resolveUrl(address, href),
    open(address, protocols, callback) {
        const id = nextSocket++;
        socketEntries.set(id, { callback, queued: 0, sent: 0 });
        sendSocket(id, "open", address, protocols);
        return id;
    },
    sendText(id, text) { queueSocketMessage(id, text, utf8Encode(text).length); },
    sendBinary(id, data) {
        queueSocketMessage(id, ArrayBuffer.isView(data) ? data.buffer.slice(data.byteOffset, data.byteOffset + data.byteLength) : data, data.byteLength);
    },
    close(id, code, reason) { sendSocket(id, "close", code, reason); },
    bufferedAmount(id) {
        const entry = socketEntries.get(id);
        return entry ? entry.queued - entry.sent : 0;
    },
});
const receiveSocketEvent = ([id, kind, ...values]) => {
    const entry = socketEntries.get(id);
    if (!entry)
        return;
    if (kind === "sent") {
        [entry.sent] = values;
        return;
    }
    entry.callback(kind, ...values);
    if (kind === 4)
        socketEntries.delete(id);
};

class FileReaderSync {
    readAsArrayBuffer(blob) { return blobBuffer(blob); }
    readAsText(blob, label = undefined) { return blobText(blob, label); }
    readAsDataURL(blob) { return blobDataUrl(blob); }
    readAsBinaryString(blob) { return binaryString(new Uint8Array(blobBuffer(blob))); }
}
Object.defineProperty(FileReaderSync.prototype, Symbol.toStringTag, { configurable: true, value: "FileReaderSync" });

const platformInstance = (constructor, members) => {
    for (const [name, value] of Object.entries(members))
        Object.defineProperty(constructor.prototype, name, { get() { return value; }, enumerable: true, configurable: true });
    Object.defineProperty(constructor.prototype, Symbol.toStringTag, { value: constructor.name, configurable: true });
    return Object.create(constructor.prototype);
};
const WorkerLocation = interfaceObject("WorkerLocation");
const location = platformInstance(WorkerLocation, { href, origin, protocol: scheme + ":", host, hostname, port: String(port), pathname, search, hash });
method(WorkerLocation.prototype, "toString", function toString() { return this.href; });
const WorkerNavigator = interfaceObject("WorkerNavigator");
const navigatorValues = mh.navigator();
Object.freeze(navigatorValues.languages);
const navigatorLanguages = navigatorValues.languages;
const navigator = platformInstance(WorkerNavigator, secure ? { ...navigatorValues, locks: lockManager } : navigatorValues);

const transferList = options => options === undefined || options === null ? []
    : Array.from(typeof options[Symbol.iterator] === "function" ? options : options.transfer ?? []);
const WorkerGlobalScope = interfaceObject("WorkerGlobalScope", EventTarget);
const DedicatedWorkerGlobalScope = interfaceObject("DedicatedWorkerGlobalScope", WorkerGlobalScope);
for (const constructor of [WorkerGlobalScope, DedicatedWorkerGlobalScope])
    Object.defineProperty(constructor.prototype, Symbol.toStringTag, { value: constructor.name, configurable: true });
Object.setPrototypeOf(global, DedicatedWorkerGlobalScope.prototype);
installHandlers(global, ["message", "messageerror", "error"]);
const scope = {
    addEventListener(type, callback, options) { EventTarget.prototype.addEventListener.call(this ?? global, type, callback, options); },
    removeEventListener(type, callback, options) { EventTarget.prototype.removeEventListener.call(this ?? global, type, callback, options); },
    dispatchEvent(event) { return EventTarget.prototype.dispatchEvent.call(this ?? global, event); },
    postMessage(message, options) {
        if (!arguments.length)
            throw new TypeError("postMessage requires a value.");
        const packet = preparePortMessage(message, transferList(options), DOMException);
        const ports = portRelay.reserve(packet.endpoints.length);
        const status = mh.send([packet.graph, ports]);
        if (status === 1)
            throw domException("The value could not be cloned.", "DataCloneError");
        if (status === 2)
            throw domException("Worker message queue is full.", "QuotaExceededError");
        packet.commit();
        portRelay.depart(ports, packet.endpoints);
    },
    importScripts(...addresses) { mh.importScripts(addresses.map(address => `${address}`)); },
    close() { mh.close(); },
    fetch, setTimeout, setInterval, clearTimeout, clearInterval: clearTimeout, reportError,
    queueMicrotask(callback) {
        if (typeof callback !== "function")
            throw new TypeError("Expected a microtask callback.");
        Promise.resolve().then(() => callback()).catch(reportError);
    },
    structuredClone(value, options) { return cloneStructured(value, options); },
};
for (const [name, value] of Object.entries(scope))
    method(global, name, value);
for (const [name, value] of Object.entries({ self: global, location, navigator, performance, origin, name: mh.name(), isSecureContext: secure, crossOriginIsolated: false }))
    Object.defineProperty(global, name, { value, enumerable: true, configurable: true, writable: name === "name" || name === "origin" || name === "performance" });
getter(global, "indexedDB", () => indexedDB);
const interfaces = {
    BroadcastChannel, EventTarget, Event, CustomEvent, MessageEvent, ProgressEvent, PromiseRejectionEvent, ErrorEvent, QuotaExceededError,
    WorkerGlobalScope, DedicatedWorkerGlobalScope, WorkerLocation, WorkerNavigator,
    URL, URLSearchParams, Headers, Request, Response, FormData, TextEncoder, TextDecoder, AbortSignal, AbortController,
    IDBFactory, IDBDatabase, IDBRequest, IDBOpenDBRequest, IDBTransaction, IDBObjectStore, IDBIndex, IDBCursor, IDBCursorWithValue, IDBKeyRange, IDBVersionChangeEvent,
    Blob, File, FileReader, FileReaderSync, ImageData, MessageChannel, MessagePort,
    XMLHttpRequest, XMLHttpRequestUpload, XMLHttpRequestEventTarget,
    ...(secure ? { Lock, LockManager } : {}),
};
for (const [name, value] of Object.entries(interfaces)) {
    Object.defineProperty(global, name, { value, writable: true, configurable: true });
    if (!Object.hasOwn(value.prototype, Symbol.toStringTag))
        Object.defineProperty(value.prototype, Symbol.toStringTag, { value: name, configurable: true });
}

for (const name of streamInterfaces)
    mh.defineLazy(global, name, () => webStreams()[name]);

const notifiedRejections = new WeakSet();
const reportRejection = ([promise, reason, handled]) => {
    if (handled && !notifiedRejections.delete(promise))
        return;
    if (!handled)
        notifiedRejections.add(promise);
    const event = new PromiseRejectionEvent(handled ? "rejectionhandled" : "unhandledrejection", { promise, reason, cancelable: !handled });
    if (dispatch(global, trustEvent(event)) && !handled)
        mh.reportError(reason);
};
mh.register((kind, data) => {
    switch (kind) {
    case 2:
        flushDeferredEvents();
        receiveRequestEvent(data);
        return;
    case 3:
        reportRejection(data);
        return;
    case 4:
        data.catch(reportError);
        return;
    }
    let event;
    try {
        event = kind ? new MessageEvent("messageerror") : receivedMessage(unpackPortMessage(data[0], portRelay.arrivals(data[1])));
    } catch {
        event = new MessageEvent("messageerror");
    }
    dispatch(global, trustEvent(event));
}, (evaluated, namespace) => evaluated.then(() => namespace), reportError,
    { registerCryptoKeys(operations) { cryptoKeys = operations; }, dispatchTrusted: (target, event) => dispatch(target, trustEvent(event)), ...responseStorage, createSockets, fetchEventStream, serializeMessage, installHandlers });
})(globalThis);
)js"
