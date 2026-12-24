R"js((function (global) {
"use strict";
const host = global.__mhWorkerNative;
delete global.__mhWorkerNative;
const listeners = new Map();
const eventSlots = new WeakMap();
const eventSlot = event => {
    const state = eventSlots.get(event);
    if (!state)
        throw new TypeError("Illegal invocation");
    return state;
};
const trustedAccessor = () => Object.getOwnPropertyDescriptor({ get isTrusted() { return eventSlot(this).trusted; } }, "isTrusted").get;
class WorkerEvent {
    constructor(type, options) {
        if (!arguments.length)
            throw new TypeError("Failed to construct 'Event': 1 argument required");
        options = options || {};
        eventSlots.set(this, {
            type: String(type), bubbles: !!options.bubbles, cancelable: !!options.cancelable, composed: !!options.composed,
            defaultPrevented: false, trusted: false, target: null, currentTarget: null, eventPhase: 0,
            timeStamp: performance.now(), stopped: false, immediate: false,
        });
        Object.defineProperty(this, "isTrusted", { get: trustedAccessor(), enumerable: true, configurable: false });
    }
    get type() { return eventSlot(this).type; }
    get target() { return eventSlot(this).target; }
    get currentTarget() { return eventSlot(this).currentTarget; }
    get srcElement() { return eventSlot(this).target; }
    get eventPhase() { return eventSlot(this).eventPhase; }
    get bubbles() { return eventSlot(this).bubbles; }
    get cancelable() { return eventSlot(this).cancelable; }
    get defaultPrevented() { return eventSlot(this).defaultPrevented; }
    get composed() { return eventSlot(this).composed; }
    get timeStamp() { return eventSlot(this).timeStamp; }
    get returnValue() { return !eventSlot(this).defaultPrevented; }
    set returnValue(value) { if (!value) this.preventDefault(); }
    get cancelBubble() { return eventSlot(this).stopped; }
    set cancelBubble(value) { if (value) eventSlot(this).stopped = true; }
    preventDefault() {
        const state = eventSlot(this);
        if (state.cancelable)
            state.defaultPrevented = true;
    }
    stopPropagation() { eventSlot(this).stopped = true; }
    stopImmediatePropagation() {
        const state = eventSlot(this);
        state.stopped = true;
        state.immediate = true;
    }
    composedPath() {
        const state = eventSlot(this);
        return state.currentTarget ? [state.currentTarget] : [];
    }
}
for (const [name, value] of [["NONE", 0], ["CAPTURING_PHASE", 1], ["AT_TARGET", 2], ["BUBBLING_PHASE", 3]]) {
    const descriptor = { value, enumerable: true };
    Object.defineProperty(WorkerEvent, name, descriptor);
    Object.defineProperty(WorkerEvent.prototype, name, descriptor);
}
class WorkerMessageEvent extends WorkerEvent {
    constructor(type, options) {
        super(type, options);
        options = options || {};
        Object.assign(eventSlot(this), {
            data: options.data === undefined ? null : options.data,
            origin: options.origin === undefined ? "" : String(options.origin),
            lastEventId: options.lastEventId === undefined ? "" : String(options.lastEventId),
            source: options.source || null,
            ports: Object.freeze(Array.from(options.ports || [])),
        });
    }
}
for (const name of ["data", "origin", "lastEventId", "source", "ports"]) {
    const get = Object.getOwnPropertyDescriptor({ get [name]() {
        const state = eventSlot(this);
        if (!(name in state))
            throw new TypeError("Illegal invocation");
        return state[name];
    } }, name).get;
    Object.defineProperty(WorkerMessageEvent.prototype, name, { get, enumerable: true, configurable: true });
}
for (const constructor of [WorkerEvent, WorkerMessageEvent]) {
    for (const key of Object.getOwnPropertyNames(constructor.prototype)) {
        const member = Object.getOwnPropertyDescriptor(constructor.prototype, key);
        if (key !== "constructor" && member.configurable && !member.enumerable)
            Object.defineProperty(constructor.prototype, key, { enumerable: true });
    }
}
Object.defineProperty(WorkerEvent, "name", { value: "Event" });
Object.defineProperty(WorkerMessageEvent, "name", { value: "MessageEvent" });
const dispatch = event => {
    const state = eventSlot(event);
    state.target = state.currentTarget = global;
    state.eventPhase = 2;
    try {
        const callbacks = listeners.get(event.type);
        for (const item of callbacks ? callbacks.slice() : []) {
            if (!callbacks.includes(item))
                continue;
            if (item.once)
                global.removeEventListener(event.type, item.callback, item.capture);
            if (typeof item.callback === "function")
                item.callback.call(global, event);
            else if (typeof item.callback.handleEvent === "function")
                item.callback.handleEvent(event);
            if (state.immediate)
                break;
        }
        const handler = global["on" + event.type];
        if (typeof handler === "function")
            handler.call(global, event);
        return !state.defaultPrevented;
    } finally {
        state.currentTarget = null;
        state.eventPhase = 0;
    }
};
const { href, origin, scheme, host: hostnameAndPort, hostname, port, pathname, search, hash } = host.location();
const platformObject = (tag, properties) => {
    const object = Object.assign(host.platformObject(), properties);
    Object.defineProperty(object, Symbol.toStringTag, { value: tag });
    return Object.freeze(object);
};
const location = platformObject("WorkerLocation", {
    href, origin, protocol: scheme + ":", host: hostnameAndPort, hostname, port: String(port), pathname, search, hash,
    toString() { return href; }
});
const navigatorData = host.navigator();
Object.freeze(navigatorData.languages);
const navigator = platformObject("WorkerNavigator", navigatorData);
const now = host.now;
const timeOrigin = now();
const evaluate = global.eval;
const timer = repeat => function (handler, delay = 0, ...args) {
    if (!arguments.length)
        throw new TypeError("Expected a timer handler.");
    let callback = handler;
    if (typeof handler !== "function") {
        const source = `${handler}`;
        callback = () => { evaluate(source); };
    }
    delay = Number(delay);
    return host.timer(callback, Number.isFinite(delay) ? Math.min(2147483647, Math.max(0, Math.trunc(delay))) : 0, args, repeat);
};
class Headers {
    #list = [];
    constructor(init) {
        if (init == null)
            return;
        const entries = init instanceof Headers ? init.#list : Array.isArray(init) || typeof init[Symbol.iterator] === "function" ? init : Object.entries(init);
        for (const pair of entries) {
            const items = Array.from(pair);
            if (items.length !== 2)
                throw new TypeError("Header pairs must contain a name and a value.");
            this.append(items[0], items[1]);
        }
    }
    append(name, value) { this.#list.push([String(name).toLowerCase(), String(value).trim()]); }
    set(name, value) { this.delete(name); this.append(name, value); }
    delete(name) { const key = String(name).toLowerCase(); this.#list = this.#list.filter(pair => pair[0] !== key); }
    get(name) {
        const key = String(name).toLowerCase();
        const values = this.#list.filter(pair => pair[0] === key).map(pair => pair[1]);
        return values.length ? values.join(", ") : null;
    }
    has(name) { const key = String(name).toLowerCase(); return this.#list.some(pair => pair[0] === key); }
    forEach(callback, self) { for (const [name, value] of this.entries()) callback.call(self, value, name, this); }
    entries() {
        const names = Array.from(new Set(this.#list.map(pair => pair[0]))).sort();
        return names.map(name => [name, this.get(name)])[Symbol.iterator]();
    }
    keys() { return Array.from(this.entries(), pair => pair[0])[Symbol.iterator](); }
    values() { return Array.from(this.entries(), pair => pair[1])[Symbol.iterator](); }
    getSetCookie() { return []; }
    [Symbol.iterator]() { return this.entries(); }
}
Object.defineProperty(Headers.prototype, Symbol.toStringTag, { value: "Headers", configurable: true });
const extractBody = body => {
    if (body == null)
        return null;
    if (body instanceof ArrayBuffer)
        return { bytes: body.slice(0), type: "" };
    if (ArrayBuffer.isView(body))
        return { bytes: body.buffer.slice(body.byteOffset, body.byteOffset + body.byteLength), type: "" };
    return { bytes: host.encodeUtf8(String(body)), type: "text/plain;charset=UTF-8" };
};
const networkResponse = Symbol();
class Response {
    #status;
    #statusText;
    #headers;
    #url = "";
    #redirected = false;
    #type = "default";
    #body;
    #used = false;
    constructor(body = null, init = undefined) {
        if (init === networkResponse) {
            this.#status = body.status;
            this.#statusText = body.statusText;
            this.#headers = new Headers(body.headers);
            this.#url = body.url;
            this.#redirected = body.redirected;
            this.#type = body.type;
            this.#body = body.body;
            return;
        }
        init = init ?? {};
        const status = init.status === undefined ? 200 : Number(init.status);
        if (!Number.isInteger(status) || status < 200 || status > 599)
            throw new RangeError("Invalid response status.");
        const extracted = extractBody(body);
        if (extracted && [101, 103, 204, 205, 304].includes(status))
            throw new TypeError("Response status does not allow a body.");
        this.#status = status;
        this.#statusText = init.statusText === undefined ? "" : String(init.statusText);
        this.#headers = new Headers(init.headers);
        this.#body = extracted ? extracted.bytes : null;
        if (extracted?.type && !this.#headers.has("content-type"))
            this.#headers.set("content-type", extracted.type);
    }
    get status() { return this.#status; }
    get ok() { return this.#status >= 200 && this.#status < 300; }
    get statusText() { return this.#statusText; }
    get headers() { return this.#headers; }
    get url() { return this.#url; }
    get redirected() { return this.#redirected; }
    get type() { return this.#type; }
    get bodyUsed() { return this.#used; }
    #consume() {
        if (this.#used)
            return Promise.reject(new TypeError("Response body is already used."));
        if (!this.#body)
            return Promise.resolve(new ArrayBuffer(0));
        this.#used = true;
        const body = this.#body;
        this.#body = null;
        return Promise.resolve(body);
    }
    arrayBuffer() { return this.#consume(); }
    text() { return this.#consume().then(buffer => host.decodeUtf8(buffer)); }
    json() { return this.text().then(text => JSON.parse(text)); }
    clone() {
        if (this.#used)
            throw new TypeError("Response body is already used.");
        return new Response({
            status: this.#status, statusText: this.#statusText, headers: this.#headers, url: this.#url,
            redirected: this.#redirected, type: this.#type, body: this.#body && this.#body.slice(0)
        }, networkResponse);
    }
    static error() {
        return new Response({ status: 0, statusText: "", headers: null, url: "", redirected: false, type: "error", body: null }, networkResponse);
    }
    static json(data, init = undefined) {
        const text = JSON.stringify(data);
        if (text === undefined)
            throw new TypeError("The value cannot be serialized as JSON.");
        const headers = new Headers(init?.headers);
        if (!headers.has("content-type"))
            headers.set("content-type", "application/json");
        return new Response(text, Object.assign({}, init, { headers }));
    }
    static redirect(url, status = 302) {
        status = Number(status);
        if (![301, 302, 303, 307, 308].includes(status))
            throw new RangeError("Invalid redirect status.");
        return new Response(null, { status, headers: [["location", String(url)]] });
    }
}
Object.defineProperty(Response.prototype, Symbol.toStringTag, { value: "Response", configurable: true });
const maximumFetches = 8;
const pendingFetches = new Map();
const queuedFetches = [];
let nextFetch = 1;
const startFetch = entry => {
    pendingFetches.set(entry.request.id, entry);
    if (host.fetch(entry.request) !== 0)
        finishFetch(entry.request.id, { error: "Failed to fetch" });
};
const finishFetch = (id, result) => {
    const entry = pendingFetches.get(id);
    if (!entry)
        return;
    pendingFetches.delete(id);
    if (result.error !== undefined)
        entry.reject(new TypeError(String(result.error)));
    else
        entry.resolve(new Response(result.type === "opaque" || result.type === "opaqueredirect" ? Object.assign({}, result, { body: null }) : result, networkResponse));
    while (pendingFetches.size < maximumFetches && queuedFetches.length)
        startFetch(queuedFetches.shift());
};
const standardMethods = ["DELETE", "GET", "HEAD", "OPTIONS", "POST", "PUT"];
const fetch = (input, init = undefined) => new Promise((resolve, reject) => {
    init = init ?? {};
    let method = init.method === undefined ? "GET" : String(init.method);
    if (standardMethods.includes(method.toUpperCase()))
        method = method.toUpperCase();
    if (["CONNECT", "TRACE", "TRACK"].includes(method.toUpperCase()))
        throw new TypeError("Forbidden request method.");
    const headers = new Headers(init.headers);
    const extracted = extractBody(init.body);
    if (extracted && (method === "GET" || method === "HEAD"))
        throw new TypeError("Request with GET or HEAD method cannot have a body.");
    if (extracted?.type && !headers.has("content-type"))
        headers.set("content-type", extracted.type);
    const request = {
        id: nextFetch++, base: href, url: String(input), method, headers: Array.from(headers), body: extracted ? extracted.bytes : null,
        mode: init.mode === undefined ? "cors" : String(init.mode),
        credentials: init.credentials === undefined ? "same-origin" : String(init.credentials),
        cache: init.cache === undefined ? "default" : String(init.cache),
        redirect: init.redirect === undefined ? "follow" : String(init.redirect)
    };
    const entry = { request, resolve, reject };
    if (pendingFetches.size < maximumFetches)
        startFetch(entry);
    else
        queuedFetches.push(entry);
});
Object.assign(global, {
    Event: WorkerEvent, MessageEvent: WorkerMessageEvent, onmessage: null, onmessageerror: null, onerror: null,
    Headers, Response, fetch,
    navigator, location, origin: location.origin,
    name: host.name(),
    performance: Object.freeze({ now: () => now() - timeOrigin, timeOrigin: Date.now() }),
    close: host.close,
    postMessage(value, options) {
        if (!arguments.length)
            throw new TypeError("postMessage requires a value.");
        const transfer = options == null ? [] : typeof options[Symbol.iterator] === "function" ? Array.from(options) : Array.from(options.transfer || []);
        const seen = new Set();
        for (const item of transfer) {
            if (!(item instanceof ArrayBuffer) || seen.has(item))
                throw new DOMException("Invalid transferable.", "DataCloneError");
            try { new Uint8Array(item); }
            catch { throw new DOMException("Detached transferable buffer.", "DataCloneError"); }
            seen.add(item);
        }
        const status = host.send(value);
        if (status === 1)
            throw new DOMException("The value could not be cloned.", "DataCloneError");
        if (status === 2)
            throw new DOMException("Worker message queue is full.", "QuotaExceededError");
        for (const item of transfer)
            host.detach(item);
    },
    addEventListener(type, callback, options) {
        type = String(type);
        if (callback == null || (typeof callback !== "function" && typeof callback !== "object"))
            return;
        const capture = typeof options === "boolean" ? options : !!options?.capture;
        let callbacks = listeners.get(type);
        if (!callbacks) {
            callbacks = [];
            listeners.set(type, callbacks);
        }
        if (!callbacks.some(item => item.callback === callback && item.capture === capture))
            callbacks.push({ callback, capture, once: !!options?.once });
    },
    removeEventListener(type, callback, options) {
        const callbacks = listeners.get(String(type));
        const capture = typeof options === "boolean" ? options : !!options?.capture;
        const index = callbacks ? callbacks.findIndex(item => item.callback === callback && item.capture === capture) : -1;
        if (index >= 0)
            callbacks.splice(index, 1);
    },
    dispatchEvent: dispatch,
    setTimeout: timer(false),
    setInterval: timer(true),
    clearTimeout: host.clearTimer,
    clearInterval: host.clearTimer,
    queueMicrotask(callback) {
        if (typeof callback !== "function")
            throw new TypeError("Expected a microtask callback.");
        Promise.resolve().then(callback);
    }
});
Object.defineProperty(global, "self", { get: () => global, configurable: true });
host.register((kind, data) => {
    if (kind === 2) {
        if (data && typeof data === "object")
            finishFetch(data.id, data);
        return;
    }
    const event = new WorkerMessageEvent(kind ? "messageerror" : "message", { data });
    eventSlot(event).trusted = true;
    dispatch(event);
});
})(globalThis);
)js"
