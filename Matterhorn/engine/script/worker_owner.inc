R"js(
const workers = new WeakMap();
const serializableClone = (value, Exception = DOMException) => {
    const result = cloneStructured(value, undefined, Exception);
    const seen = new Set();
    const inspect = entry => {
        if (!entry || typeof entry !== "object" || seen.has(entry))
            return;
        if (blobState.has(entry) || portState.has(entry))
            throw new Exception("This object cannot be serialized.", "DataCloneError");
        seen.add(entry);
        if (ArrayBuffer.isView(entry) || entry instanceof ArrayBuffer || entry instanceof Date || entry instanceof RegExp)
            return;
        if (entry instanceof Map) {
            for (const [key, item] of entry) {
                inspect(key);
                inspect(item);
            }
        } else if (entry instanceof Set) {
            for (const item of entry)
                inspect(item);
        } else {
            for (const key of Object.keys(entry))
                inspect(entry[key]);
        }
    };
    inspect(result);
    return result;
};
const workerFetchQuota = 1 << 20;
const workerNavigator = () => ({
    userAgent: String(navigator.userAgent), appVersion: String(navigator.appVersion), appName: String(navigator.appName),
    appCodeName: String(navigator.appCodeName), product: String(navigator.product), platform: String(navigator.platform),
    language: String(navigator.language), languages: Array.from(navigator.languages, String), onLine: !!navigator.onLine,
    hardwareConcurrency: Number(navigator.hardwareConcurrency)
});
const fetchForWorker = (state, request) => {
    if (!request || typeof request !== "object")
        return;
    const id = request.id;
    const respond = result => {
        if (state.id && mh.workerSend(state.id, result, true) !== 0)
            mh.workerSend(state.id, { id, error: "Failed to fetch" }, true);
    };
    let url;
    try {
        url = new URL(String(request.url), String(request.base)).href;
    } catch {
        respond({ id, error: "Failed to parse URL" });
        return;
    }
    const controller = new AbortController();
    state.fetches.add(controller);
    fetchResource(url, {
        method: request.method, headers: request.headers, body: request.body === null ? undefined : request.body,
        mode: request.mode, credentials: request.credentials, cache: request.cache, redirect: request.redirect, signal: controller.signal
    }, "").then(response => consumeResponse(response, workerFetchQuota).then(body => respond({
        id, status: response.status, statusText: response.statusText, headers: Array.from(response.headers),
        url: response.url, redirected: response.redirected, type: response.type, body
    }))).catch(() => respond({ id, error: "Failed to fetch" })).finally(() => state.fetches.delete(controller));
};
class Worker extends EventTarget {
    constructor(url, options) {
        super();
        if (!arguments.length)
            throw new TypeError("Worker requires a script URL.");
        url = `${url}`;
        const requestedType = options?.type;
        const type = requestedType === undefined ? "classic" : `${requestedType}`;
        if (type !== "classic" && type !== "module")
            throw new TypeError("Invalid worker type.");
        const requestedName = options?.name;
        const name = requestedName === undefined ? "" : `${requestedName}`;
        const state = { id: 0, fetches: new Set() };
        const id = mh.workerStart(url, (kind, data) => {
            if (kind === 3) {
                fetchForWorker(state, data);
                return;
            }
            let event;
            if (kind === 0)
                event = new MessageEvent("message", { data });
            else if (kind === 1)
                event = new ErrorEvent("error", { message: data, cancelable: true });
            else
                event = new MessageEvent("messageerror");
            trustEvent(event);
            if (dispatch(this, event) && kind === 1)
                reportError(new Error(data));
        }, name, type === "module", workerNavigator());
        if (id === -1)
            throw domException("Invalid worker script URL.", "SyntaxError");
        if (id === -2)
            throw domException("Worker script URL is not same-origin.", "SecurityError");
        if (id === -3)
            throw domException("Too many active workers.", "QuotaExceededError");
        state.id = id;
        workers.set(this, state);
    }
    postMessage(value, options) {
        const state = workers.get(this);
        if (!state || !arguments.length)
            throw new TypeError("Invalid Worker or missing message.");
        const transfer = options == null ? [] : typeof options[Symbol.iterator] === "function" ? Array.from(options) : Array.from(options.transfer || []);
        const seen = new Set();
        for (const item of transfer) {
            if (!(item instanceof ArrayBuffer) || seen.has(item))
                throw domException("Invalid transferable.", "DataCloneError");
            try { new Uint8Array(item); }
            catch { throw domException("Detached transferable buffer.", "DataCloneError"); }
            seen.add(item);
        }
        const status = mh.workerSend(state.id, serializableClone(value));
        if (status === 1)
            throw domException("The value could not be cloned.", "DataCloneError");
        if (status === 2)
            throw domException("Worker message queue is full.", "QuotaExceededError");
        for (const item of transfer)
            mh.detachBuffer(item);
    }
    terminate() {
        const state = workers.get(this);
        if (!state)
            throw new TypeError("Invalid Worker.");
        if (state.id) {
            mh.workerTerminate(state.id);
            state.id = 0;
            for (const controller of state.fetches)
                controller.abort();
            state.fetches.clear();
        }
    }
}
Object.defineProperty(Worker.prototype, Symbol.toStringTag, { configurable: true, value: "Worker" });
for (const type of ["message", "messageerror", "error"]) {
    getter(Worker.prototype, "on" + type, function () { return handlers.get(this)?.get(type) || null; }, function (value) {
        let map = handlers.get(this);
        if (!map) {
            map = new Map();
            handlers.set(this, map);
        }
        if (typeof value === "function")
            map.set(type, value);
        else
            map.delete(type);
    });
}
)js"
