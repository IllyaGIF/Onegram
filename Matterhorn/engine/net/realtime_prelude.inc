R"JS(
(function(native, { fetchEventStream, serializeMessage, dispatchTrusted, createSockets, installHandlers }) {
    const W = createSockets(native);
    const BaseEventTarget = globalThis.EventTarget;
    const BaseEvent = globalThis.Event;
    const BaseMessageEvent = globalThis.MessageEvent;

    class CloseEvent extends BaseEvent {
        constructor(type, init = {}) {
            super(type, init);
            this._wasClean = Boolean(init.wasClean);
            this._code = init.code !== undefined ? (Number(init.code) & 0xffff) : 0;
            this._reason = init.reason !== undefined ? String(init.reason) : '';
        }
        get wasClean() { return this._wasClean; }
        get code() { return this._code; }
        get reason() { return this._reason; }
    }
    Object.defineProperty(CloseEvent.prototype, Symbol.toStringTag, { value: 'CloseEvent', configurable: true });

    const webSocketStates = new WeakMap();

    class WebSocket extends BaseEventTarget {
        constructor(url, protocols = []) {
            super();
            if (arguments.length < 1)
                throw new TypeError("Failed to construct 'WebSocket': 1 argument required");

            const resolvedUrl = W.resolveUrl(String(url));
            const protoList = typeof protocols === 'string' ? [protocols] : Array.from(protocols);
            const seen = new Set();
            for (const p of protoList) {
                const s = String(p);
                if (!/^[!#$%&'*+\-.^_`|~0-9A-Za-z]+$/.test(s) || seen.has(s))
                    throw new DOMException('Invalid WebSocket subprotocol: ' + s, 'SyntaxError');
                seen.add(s);
            }

            const st = {
                url: resolvedUrl,
                readyState: 0,
                protocol: '',
                extensions: '',
                binaryType: 'blob',
                localBuffered: 0,
                id: 0
            };
            webSocketStates.set(this, st);

            const sid = W.open(resolvedUrl, Array.from(seen).join(', '), (kind, a, b, c) => {
                if (kind === 1) {
                    st.readyState = 1;
                    st.protocol = a || '';
                    st.extensions = b || '';
                    dispatchTrusted(this, new BaseEvent('open'));
                } else if (kind === 2) {
                    if (st.readyState !== 1)
                        return;
                    let data = a;
                    if (b && st.binaryType === 'blob' && typeof Blob === 'function')
                        data = new Blob([a]);
                    let origin = '';
                    try { origin = new URL(st.url).origin; } catch (_) {}
                    dispatchTrusted(this, new BaseMessageEvent('message', { data, origin }));
                } else if (kind === 3) {
                    st.readyState = 3;
                    dispatchTrusted(this, new BaseEvent('error'));
                } else if (kind === 4) {
                    st.readyState = 3;
                    st.localBuffered += W.bufferedAmount(st.id);
                    st.id = 0;
                    dispatchTrusted(this, new CloseEvent('close', { code: a, reason: b, wasClean: c }));
                }
            });

            if (!sid) {
                setTimeout(() => {
                    if (st.readyState === 3) return;
                    st.readyState = 3;
                    dispatchTrusted(this, new BaseEvent('error'));
                    dispatchTrusted(this, new CloseEvent('close', { code: 1006, reason: '', wasClean: false }));
                }, 0);
            } else {
                st.id = sid;
            }
        }

        get url() { return webSocketStates.get(this).url; }
        get readyState() { return webSocketStates.get(this).readyState; }
        get bufferedAmount() {
            const st = webSocketStates.get(this);
            return st.localBuffered + (st.id ? W.bufferedAmount(st.id) : 0);
        }
        get extensions() { return webSocketStates.get(this).extensions; }
        get protocol() { return webSocketStates.get(this).protocol; }
        get binaryType() { return webSocketStates.get(this).binaryType; }
        set binaryType(val) {
            if (val === 'blob' || val === 'arraybuffer')
                webSocketStates.get(this).binaryType = val;
        }

        send(data) {
            const st = webSocketStates.get(this);
            if (!arguments.length)
                throw new TypeError("Failed to execute 'send' on 'WebSocket': 1 argument required, but only 0 present.");
            if (st.readyState === 0)
                throw new DOMException('WebSocket is still in CONNECTING state', 'InvalidStateError');
            const open = st.readyState === 1 && st.id;
            const message = serializeMessage(data, open);
            if (!open) {
                st.localBuffered += message;
                return;
            }
            if (typeof message === 'string')
                W.sendText(st.id, message);
            else
                W.sendBinary(st.id, message);
        }

        close(code, reason) {
            const st = webSocketStates.get(this);
            let closeCode = 0;
            if (code !== undefined) {
                const n = Number(code);
                if (!Number.isInteger(n) || (n !== 1000 && (n < 3000 || n > 4999)))
                    throw new DOMException('Invalid WebSocket close code: ' + code, 'InvalidAccessError');
                closeCode = n;
            }
            let reasonStr = '';
            if (reason !== undefined) {
                reasonStr = String(reason).toWellFormed();
                if (new TextEncoder().encode(reasonStr).byteLength > 123)
                    throw new DOMException('WebSocket close reason exceeds 123 UTF-8 bytes', 'SyntaxError');
            }
            if (st.readyState === 2 || st.readyState === 3)
                return;
            st.readyState = 2;
            if (st.id)
                W.close(st.id, closeCode, reasonStr);
        }
    }

    for (const [k, v] of [['CONNECTING', 0], ['OPEN', 1], ['CLOSING', 2], ['CLOSED', 3]]) {
        Object.defineProperty(WebSocket, k, { value: v, enumerable: true });
        Object.defineProperty(WebSocket.prototype, k, { value: v, enumerable: true });
    }
    installHandlers(WebSocket.prototype, ['open', 'message', 'error', 'close']);
    Object.defineProperty(WebSocket.prototype, Symbol.toStringTag, { value: 'WebSocket', configurable: true });

    const eventSourceStates = new WeakMap();
    const enqueueEventTask = globalThis.setTimeout;
    const waitForEventTask = () => new Promise(resolve => enqueueEventTask(resolve, 0));

    class EventSource extends BaseEventTarget {
        constructor(url, eventSourceInitDict = {}) {
            super();
            if (arguments.length < 1)
                throw new TypeError("Failed to construct 'EventSource': 1 argument required");
            let parsed;
            try {
                parsed = new URL(String(url), globalThis.location ? globalThis.location.href : undefined);
            } catch (_) {
                throw new DOMException('Invalid EventSource URL', 'SyntaxError');
            }

            const st = {
                url: parsed.href,
                withCredentials: Boolean(eventSourceInitDict && eventSourceInitDict.withCredentials),
                readyState: 0,
                retryMs: 3000,
                lastEventId: '',
                abortCtrl: null,
                reconnectTimer: 0
            };
            eventSourceStates.set(this, st);
            this.#connect();
        }

        get url() { return eventSourceStates.get(this).url; }
        get withCredentials() { return eventSourceStates.get(this).withCredentials; }
        get readyState() { return eventSourceStates.get(this).readyState; }

        close() {
            const st = eventSourceStates.get(this);
            st.readyState = 2;
            if (st.reconnectTimer) {
                clearTimeout(st.reconnectTimer);
                st.reconnectTimer = 0;
            }
            if (st.abortCtrl) {
                try { st.abortCtrl.abort(); } catch (_) {}
                st.abortCtrl = null;
            }
        }

        async #connect() {
            const st = eventSourceStates.get(this);
            if (st.readyState === 2 || typeof fetchEventStream !== 'function')
                return;

            const ctrl = typeof AbortController === 'function' ? new AbortController() : null;
            st.abortCtrl = ctrl;
            try {
                const resp = await fetchEventStream(st.url, {
                    method: 'GET',
                    headers: { Accept: 'text/event-stream' },
                    cache: 'no-store',
                    credentials: st.withCredentials ? 'include' : 'same-origin',
                    signal: ctrl ? ctrl.signal : undefined
                }, st.lastEventId);
                await waitForEventTask();
                if (st.readyState === 2)
                    return;

                const ct = (resp.headers && resp.headers.get('content-type')) || '';
                if (resp.status !== 200 || ct.toLowerCase().split(';')[0].trim() !== 'text/event-stream') {
                    this.close();
                    dispatchTrusted(this, new BaseEvent('error'));
                    return;
                }

                st.readyState = 1;
                dispatchTrusted(this, new BaseEvent('open'));
                if (st.readyState === 2)
                    return;
                const finalOrigin = new URL(resp.url || st.url).origin;
                const decoder = new TextDecoder('utf-8');
                let buffer = '';
                let eventType = '';
                let dataLines = [];
                let dataBlocks = [];
                let dataLength = 0;
                const maxEventLength = 8 * 1024 * 1024;
                let lastEventId = st.lastEventId;
                let scan = 0;
                let skipLF = false;

                const processLines = async () => {
                    let start = 0;
                    while (scan < buffer.length && st.readyState !== 2) {
                        const code = buffer.charCodeAt(scan);
                        if (skipLF) {
                            skipLF = false;
                            if (code === 10) {
                                start = ++scan;
                                continue;
                            }
                        }
                        if (code !== 13 && code !== 10) {
                            ++scan;
                            continue;
                        }
                        skipLF = code === 13;
                        const message = handleLine(buffer.slice(start, scan));
                        start = ++scan;
                        if (message) {
                            await waitForEventTask();
                            if (st.readyState === 1)
                                dispatchTrusted(this, message);
                        }
                    }
                    buffer = buffer.slice(start);
                    scan -= start;
                    if (buffer.length > maxEventLength)
                        throw new RangeError('EventSource field exceeds the buffer quota');
                };

                const handleLine = line => {
                    if (line === '') {
                        st.lastEventId = lastEventId;
                        const type = eventType || 'message';
                        eventType = '';
                        if (!dataLength)
                            return;
                        if (dataLines.length)
                            dataBlocks.push(dataLines.join('\n'));
                        const data = dataBlocks.join('\n');
                        dataBlocks = [];
                        dataLines = [];
                        dataLength = 0;
                        return new BaseMessageEvent(type, { data, origin: finalOrigin, lastEventId: st.lastEventId });
                    }
                    if (line[0] === ':')
                        return;
                    const colon = line.indexOf(':');
                    let field = colon === -1 ? line : line.slice(0, colon);
                    let value = colon === -1 ? '' : line.slice(colon + 1);
                    if (value[0] === ' ')
                        value = value.slice(1);

                    if (field === 'event') {
                        eventType = value;
                    } else if (field === 'data') {
                        dataLength += value.length + 1;
                        if (dataLength > maxEventLength)
                            throw new RangeError('EventSource message exceeds the buffer quota');
                        dataLines.push(value);
                        if (dataLines.length === 128) {
                            dataBlocks.push(dataLines.join('\n'));
                            dataLines = [];
                        }
                    } else if (field === 'id') {
                        if (!value.includes('\0'))
                            lastEventId = value;
                    } else if (field === 'retry') {
                        if (/^\d+$/.test(value))
                            st.retryMs = Math.min(2147483647, Number(value));
                    }
                };

                if (resp.body && typeof resp.body.getReader === 'function') {
                    const reader = resp.body.getReader();
                    try {
                        for (;;) {
                            const { value, done } = await reader.read();
                            if (st.readyState === 2)
                                return;
                            buffer += done ? decoder.decode() : decoder.decode(value, { stream: true });
                            await processLines();
                            if (done)
                                break;
                        }
                    } finally {
                        reader.releaseLock();
                    }
                } else {
                    buffer = await resp.text();
                    await processLines();
                }
            } catch (_) {
                if (ctrl)
                    ctrl.abort();
                if (st.readyState === 2)
                    return;
            } finally {
                if (st.abortCtrl === ctrl) st.abortCtrl = null;
            }

            if (st.readyState === 2)
                return;
            await waitForEventTask();
            if (st.readyState === 2)
                return;
            st.readyState = 0;
            dispatchTrusted(this, new BaseEvent('error'));
            if (st.readyState === 2)
                return;
            st.reconnectTimer = setTimeout(() => {
                st.reconnectTimer = 0;
                this.#connect();
            }, st.retryMs);
        }
    }

    for (const [k, v] of [['CONNECTING', 0], ['OPEN', 1], ['CLOSED', 2]]) {
        Object.defineProperty(EventSource, k, { value: v, enumerable: true });
        Object.defineProperty(EventSource.prototype, k, { value: v, enumerable: true });
    }
    installHandlers(EventSource.prototype, ['open', 'message', 'error']);
    Object.defineProperty(EventSource.prototype, Symbol.toStringTag, { value: 'EventSource', configurable: true });

    Object.defineProperty(globalThis, 'CloseEvent', { value: CloseEvent, writable: true, configurable: true });
    Object.defineProperty(globalThis, 'WebSocket', { value: WebSocket, writable: true, configurable: true });
    Object.defineProperty(globalThis, 'EventSource', { value: EventSource, writable: true, configurable: true });
})
)JS"
