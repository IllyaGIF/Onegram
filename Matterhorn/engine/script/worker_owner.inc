R"js(
const workers = new WeakMap();
const workerNavigator = () => ({
    userAgent: String(navigator.userAgent), appVersion: String(navigator.appVersion), appName: String(navigator.appName),
    appCodeName: String(navigator.appCodeName), product: String(navigator.product), platform: String(navigator.platform),
    language: String(navigator.language), languages: Array.from(navigator.languages, String), onLine: !!navigator.onLine,
    hardwareConcurrency: Number(navigator.hardwareConcurrency)
});
let socketOperations = null;
const serveSocket = (state, [id, operation, ...values]) => {
    const respond = (...event) => {
        if (state.id)
            mh.workerSend(state.id, ["socket", id, ...event], true);
    };
    if (operation === "open") {
        const entry = { native: 0, received: 0, timer: 0 };
        state.sockets.set(id, entry);
        const receive = (kind, ...event) => {
            respond(kind, ...event);
            if (kind === 4) {
                clearTimeout(entry.timer);
                state.sockets.delete(id);
            }
        };
        try {
            entry.native = socketOperations.open(...values, receive);
        } catch { }
        if (!entry.native) {
            receive(3);
            receive(4, 1006, "", false);
        }
        return;
    }
    const entry = state.sockets.get(id);
    if (!entry)
        return;
    if (operation === "close") {
        socketOperations.close(entry.native, ...values);
        return;
    }
    const [data, size] = values;
    const reportProgress = () => {
        const waiting = socketOperations.bufferedAmount(entry.native);
        respond("sent", entry.received - waiting);
        entry.timer = waiting ? setTimeout(reportProgress, progressInterval) : 0;
    };
    entry.received += size;
    if (typeof data === "string")
        socketOperations.sendText(entry.native, data);
    else
        socketOperations.sendBinary(entry.native, data);
    if (!entry.timer)
        reportProgress();
};
const serveBroadcast = (state, [action, id, ...values]) => {
    const { channels } = state;
    if (action === "open") {
        let native = 0;
        try {
            native = mh.broadcastOpen(values[0], (...message) => {
                if (state.id && mh.workerSend(state.id, ["broadcast", id, ...message], true) === 3) {
                    channels.delete(id);
                    mh.broadcastClose(native);
                }
            });
        } catch { }
        if (native)
            channels.set(id, native);
        return;
    }
    const native = channels.get(id);
    if (!native)
        return;
    if (action === "post") {
        try {
            mh.broadcastPost(native, ...values);
        } catch (error) {
            reportError(error);
        }
        return;
    }
    channels.delete(id);
    mh.broadcastClose(native);
};
const serveWorker = (state, [operation, ...values]) => {
    const { requests } = state;
    const respond = (id, ...event) => {
        if (state.id)
            mh.workerSend(state.id, [id, ...event], true);
    };
    if (operation === "createBlobUrl") {
        mh.createBlobUrl(...values);
        return;
    }
    if (operation === "port") {
        state.ports.deliver(values);
        return;
    }
    if (operation === "lock") {
        const [action, ...details] = values;
        if (action === "request")
            mh.lockRequest(state.id, ...details);
        else if (action === "release")
            mh.lockRelease(state.id, ...details);
        else
            respond("lock", "query", ...details, mh.lockQuery());
        return;
    }
    if (operation === "broadcast") {
        serveBroadcast(state, values);
        return;
    }
    if (operation === "socket") {
        serveSocket(state, values);
        return;
    }
    if (operation === "revokeBlobUrl") {
        mh.revokeBlobUrl(values[0]);
        return;
    }
    const id = values[0], entry = requests.get(id);
    const finish = ({ timer }) => {
        clearTimeout(timer);
        requests.delete(id);
    };
    if (operation === "pause") {
        if (entry)
            mh.requestPause(entry.native, values[1], values[2]);
    } else if (operation === "abort") {
        if (entry) {
            finish(entry);
            mh.abort(entry.native);
        }
    } else if (operation === "request") {
        const [, method, url, headers, body, options, scripted] = values;
        const started = { native: 0, timer: 0 };
        requests.set(id, started);
        const receive = (...event) => {
            respond(id, ...event);
            if (event[0] === 2)
                finish(started);
        };
        try {
            started.native = mh.request(method, url, headers, body, receive, { __proto__: null, ...options, worker: state.id }, true,
                url.startsWith("blob:") ? mh.captureBlobUrl(url) : undefined, scripted);
        } catch { }
        if (!started.native)
            receive(2, 1);
        else if (options.observesUpload)
            started.timer = setInterval(() => respond(id, "uploaded", mh.requestUploaded(started.native)), progressInterval);
    }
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
        const requestedCredentials = options?.credentials;
        const credentials = requestedCredentials === undefined ? "same-origin" : `${requestedCredentials}`;
        if (credentials !== "omit" && credentials !== "same-origin" && credentials !== "include")
            throw new TypeError("Invalid worker credentials mode.");
        const requestedName = options?.name;
        const name = requestedName === undefined ? "" : `${requestedName}`;
        const state = { id: 0, requests: new Map(), sockets: new Map(), channels: new Map(), ports: null };
        state.ports = createPortRelay(2, message => {
            if (state.id)
                mh.workerSend(state.id, ["port", ...message], true);
        });
        const id = mh.workerStart(url, (kind, data) => {
            if (kind === 3) {
                serveWorker(state, data);
                return;
            }
            if (kind === 1) {
                const [filename, lineno, colno, ...text] = data.split("\n");
                const details = { message: text.join("\n"), filename, lineno, colno, cancelable: true };
                if (dispatch(this, trustEvent(new ErrorEvent("error", details))) && dispatch(global, trustEvent(new ErrorEvent("error", details))))
                    mh.log(2, [`${details.message} (${filename}:${lineno})`]);
                return;
            }
            if (kind === 4) {
                dispatch(this, trustEvent(new Event("error")));
                return;
            }
            let event;
            try {
                event = kind === 0 ? receivedMessage(unpackPortMessage(data[0], state.ports.arrivals(data[1]))) : new MessageEvent("messageerror");
            } catch {
                event = new MessageEvent("messageerror");
            }
            dispatch(this, trustEvent(event));
        }, name, type === "module", workerNavigator(), type === "module" ? credentials : "same-origin");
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
        const packet = preparePortMessage(value, transfer, DOMException);
        if (!state.id)
            return;
        const ports = state.ports.reserve(packet.endpoints.length);
        const status = mh.workerSend(state.id, [packet.graph, ports]);
        if (status === 1)
            throw domException("The value could not be cloned.", "DataCloneError");
        if (status === 2)
            throw domException("Worker message queue is full.", "QuotaExceededError");
        packet.commit();
        state.ports.depart(ports, packet.endpoints);
    }
    terminate() {
        const state = workers.get(this);
        if (!state)
            throw new TypeError("Invalid Worker.");
        if (state.id) {
            mh.workerTerminate(state.id);
            state.id = 0;
            for (const { native, timer } of state.requests.values()) {
                clearTimeout(timer);
                mh.abort(native);
            }
            state.requests.clear();
            for (const { native, timer } of state.sockets.values()) {
                clearTimeout(timer);
                socketOperations.close(native, 0, "");
            }
            state.sockets.clear();
            for (const native of state.channels.values())
                mh.broadcastClose(native);
            state.channels.clear();
            state.ports.close();
        }
    }
}
Object.defineProperty(Worker.prototype, Symbol.toStringTag, { configurable: true, value: "Worker" });
for (const type of ["message", "messageerror", "error"]) {
    getter(Worker.prototype, "on" + type, function () { return handlers.get(this)?.get(type) || null; }, function (value) { setHandler(this, type, value); });
}
)js"
