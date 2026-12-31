R"js(
class XMLHttpRequestEventTarget extends EventTarget {}
installHandlers(XMLHttpRequestEventTarget.prototype, ["loadstart", "progress", "abort", "error", "load", "timeout", "loadend"]);
const uploadKey = Symbol();
class XMLHttpRequestUpload extends XMLHttpRequestEventTarget {
    constructor(key) {
        if (key !== uploadKey)
            throw new TypeError("Illegal constructor");
        super();
    }
}
const progressInterval = 50;
const requestTypes = new Set(["", "arraybuffer", "blob", "json", "text", ...(responseDocuments ? ["document"] : [])]);
const withUtf8Charset = type => {
    const mime = mh.mimeType(type);
    const position = mime ? mime.findIndex((name, index) => index % 2 === 1 && name === "charset") : -1;
    if (position < 0 || mime[position + 1].toLowerCase() === "utf-8")
        return type;
    mime[position + 1] = "UTF-8";
    return serializeMime(mime);
};
class XMLHttpRequest extends XMLHttpRequestEventTarget {
    #state = 0;
    #method = "";
    #url = "";
    #blobEntry;
    #headers = [];
    #synchronous = false;
    #sending = false;
    #credentials = false;
    #timeout = 0;
    #started = 0;
    #timer = 0;
    #uploadTimer = 0;
    #upload = new XMLHttpRequestUpload(uploadKey);
    #uploadObserved = false;
    #uploadComplete = false;
    #uploadTotal = 0;
    #uploadSent = 0;
    #id = 0;
    #generation = 0;
    #type = "";
    #mimeOverride = "";
    #status = 0;
    #statusText = "";
    #responseURL = "";
    #responseHeaders = new Headers();
    #chunks = [];
    #received = 0;
    #reported = 0;
    #notified = -1;
    #text = null;
    #object;
    #document;
    get readyState() { return this.#state; }
    get timeout() { return this.#timeout; }
    set timeout(value) {
        value = +value >>> 0;
        if (responseDocuments && this.#synchronous)
            throw domException("Timeout is unavailable for synchronous requests.", "InvalidAccessError");
        this.#timeout = value;
        if (this.#sending)
            this.#watchTimeout();
    }
    get withCredentials() { return this.#credentials; }
    set withCredentials(value) {
        if (this.#state > 1 || this.#sending)
            throw domException("The request has already been sent.", "InvalidStateError");
        this.#credentials = !!value;
    }
    get upload() { return this.#upload; }
    get responseURL() { return this.#responseURL; }
    get status() { return this.#status; }
    get statusText() { return this.#statusText; }
    get responseType() { return this.#type; }
    set responseType(value) {
        value = `${value}`;
        if (!requestTypes.has(value))
            return;
        if (this.#state >= 3)
            throw domException("The response has started loading.", "InvalidStateError");
        if (responseDocuments && this.#synchronous)
            throw domException("A response type is unavailable for synchronous requests.", "InvalidAccessError");
        this.#type = value;
    }
    #changeState(value) {
        this.#state = value;
        const event = new Event("readystatechange");
        trustEvent(event);
        dispatch(this, event);
    }
    #progress(target, type, loaded = 0, total = 0) {
        const event = new ProgressEvent(type, { lengthComputable: total !== 0, loaded, total });
        trustEvent(event);
        dispatch(target, event);
    }
    #cancel = () => this.#fail("abort");
    #resetResponse() {
        this.#status = 0;
        this.#statusText = this.#responseURL = "";
        this.#responseHeaders = new Headers();
        this.#chunks = [];
        this.#received = this.#reported = 0;
        this.#notified = -1;
        this.#text = null;
        this.#object = this.#document = undefined;
    }
    #stop() {
        ++this.#generation;
        if (this.#id)
            mh.abort(this.#id);
        clearTimeout(this.#timer);
        clearTimeout(this.#uploadTimer);
        this.#id = this.#timer = this.#uploadTimer = 0;
        networkActivity.delete(this.#cancel);
    }
    open(method, url, async = true, username = null, password = null) {
        if (arguments.length < 2)
            throw new TypeError(`Failed to execute 'open' on 'XMLHttpRequest': 2 arguments required, but only ${arguments.length} present.`);
        method = byteString(method);
        if (!headerToken.test(method))
            throw domException("Invalid HTTP method.", "SyntaxError");
        const upper = method.toUpperCase();
        if (upper === "CONNECT" || upper === "TRACE" || upper === "TRACK")
            throw domException("Forbidden HTTP method.", "SecurityError");
        const address = resolveAddress(usvString(url));
        if (address === null)
            throw domException("Invalid request URL.", "SyntaxError");
        const target = new URL(address);
        async = arguments.length < 3 || !!async;
        if (target.host) {
            if (username !== null && username !== undefined)
                target.username = `${username}`;
            if (password !== null && password !== undefined)
                target.password = `${password}`;
        }
        if (responseDocuments && !async && (this.#timeout !== 0 || this.#type !== ""))
            throw domException("Timeout and response type are unavailable for synchronous requests.", "InvalidAccessError");
        this.#stop();
        this.#sending = false;
        this.#uploadObserved = false;
        this.#method = ["DELETE", "GET", "HEAD", "OPTIONS", "POST", "PUT"].includes(upper) ? upper : method;
        this.#url = target.href;
        this.#blobEntry = this.#url.startsWith("blob:") ? mh.captureBlobUrl(this.#url) : undefined;
        this.#synchronous = !async;
        this.#headers = [];
        this.#resetResponse();
        if (this.#state !== 1)
            this.#changeState(1);
    }
    setRequestHeader(name, value) {
        if (arguments.length < 2)
            throw new TypeError(`Failed to execute 'setRequestHeader' on 'XMLHttpRequest': 2 arguments required, but only ${arguments.length} present.`);
        name = byteString(name);
        value = byteString(value);
        if (this.#state !== 1 || this.#sending)
            throw domException("The request is not open for setting headers.", "InvalidStateError");
        value = headerValue(value);
        if (!headerToken.test(name) || /[\r\n\0]/.test(value))
            throw domException("Invalid HTTP header.", "SyntaxError");
        if (forbiddenHeader(name.toLowerCase(), value))
            return;
        const existing = this.#header(name);
        if (existing)
            existing.value += `, ${value}`;
        else
            this.#headers.push({ name, value });
    }
    #header(name) {
        name = name.toLowerCase();
        return this.#headers.find(header => header.name.toLowerCase() === name);
    }
    overrideMimeType(value) {
        value = `${value}`;
        if (this.#state >= 3)
            throw domException("The response has started loading.", "InvalidStateError");
        this.#mimeOverride = value || "application/octet-stream";
    }
    #payload(body) {
        if (body === null || body === undefined || this.#method === "GET" || this.#method === "HEAD")
            return null;
        const structured = responseDocuments?.serialize(body);
        const { body: content, type } = structured ?? extractBody(body);
        const textual = structured || parameterStates.has(body) || typeof body !== "object" && typeof body !== "function";
        const author = this.#header("content-type");
        if (author) {
            if (textual)
                author.value = withUtf8Charset(author.value);
        } else if (type) {
            this.#headers.push({ name: "Content-Type", value: type });
        }
        return typeof content === "string" ? mh.encodeUtf8(formString(content)) : content;
    }
    send(body = null) {
        if (this.#state !== 1 || this.#sending)
            throw domException("The object's state must be OPENED.", "InvalidStateError");
        const payload = this.#payload(body);
        if (this.#state !== 1 || this.#sending)
            throw domException("The object's state must be OPENED.", "InvalidStateError");
        const headers = this.#headers.flatMap(({ name, value }) => [name, value]);
        const options = { mode: "cors", credentials: this.#credentials ? "include" : "same-origin" };
        this.#sending = true;
        this.#uploadComplete = payload === null;
        this.#uploadTotal = payload?.byteLength ?? 0;
        this.#uploadSent = 0;
        if (this.#synchronous) {
            this.#sendAndWait(headers, payload, options);
            return;
        }
        const generation = this.#generation;
        const current = () => generation === this.#generation;
        options.observesUpload = this.#uploadObserved = !this.#uploadComplete && Array.from(listeners.get(this.#upload)?.values() ?? []).some(list => list.length);
        this.#progress(this, "loadstart");
        if (!this.#uploadComplete && this.#uploadObserved)
            this.#progress(this.#upload, "loadstart", 0, this.#uploadTotal);
        if (this.#state !== 1 || !this.#sending || !current())
            return;
        this.#started = performance.now();
        this.#watchTimeout();
        let starting = true;
        const receive = (...event) => {
            if (starting)
                setTimeout(receive, 0, ...event);
            else if (current())
                this.#receive(current, ...event);
        };
        try {
            this.#id = mh.request(this.#method, this.#url, headers, payload, receive, options, true, this.#blobEntry, true);
            if (this.#id) networkActivity.add(this.#cancel);
        } catch (error) {
            this.#id = 0;
        }
        starting = false;
        if (!this.#id) {
            setTimeout(() => { if (current()) this.#fail("error"); }, 0);
        } else if (!this.#uploadComplete && this.#uploadObserved) {
            this.#watchUpload();
        }
    }
    #sendAndWait(headers, payload, options) {
        let response;
        try {
            response = mh.request(this.#method, this.#url, headers, payload, undefined, options, false, this.#blobEntry, true, true);
        } finally {
            this.#sending = false;
        }
        this.#uploadComplete = true;
        if (!response || !response[0]) {
            this.#state = 4;
            throw domException("The request failed.", "NetworkError");
        }
        const [status, headerText, statusText, url, buffer] = response;
        this.#accept(status, headerText, statusText, url);
        this.#chunks = [buffer];
        this.#received = buffer.byteLength;
        this.#finish(() => true);
    }
    #watchTimeout() {
        clearTimeout(this.#timer);
        this.#timer = 0;
        if (this.#timeout)
            this.#timer = setTimeout(() => this.#fail("timeout"), Math.max(0, this.#started + this.#timeout - performance.now()));
    }
    #watchUpload() {
        this.#uploadTimer = setTimeout(() => {
            const sent = Math.min(mh.requestUploaded(this.#id), this.#uploadTotal);
            const generation = this.#generation;
            if (sent > this.#uploadSent && sent < this.#uploadTotal) {
                this.#uploadSent = sent;
                this.#progress(this.#upload, "progress", sent, this.#uploadTotal);
            }
            if (generation === this.#generation && !this.#uploadComplete)
                this.#watchUpload();
        }, progressInterval);
    }
    #finishUpload(current) {
        clearTimeout(this.#uploadTimer);
        if (this.#uploadComplete)
            return;
        this.#uploadComplete = true;
        for (const type of this.#uploadObserved ? ["progress", "load", "loadend"] : []) {
            if (current())
                this.#progress(this.#upload, type, this.#uploadTotal, this.#uploadTotal);
        }
    }
    #receive(current, event, status, headerText, url, buffer, type, redirected, statusText) {
        if (event === 0) {
            this.#finishUpload(current);
            if (!current())
                return;
            this.#accept(status, headerText, statusText, url);
            this.#changeState(2);
        } else if (event === 1) {
            this.#chunks.push(buffer);
            this.#received += buffer.byteLength;
            const now = performance.now();
            if (this.#state === 3 && now - this.#reported < progressInterval)
                return;
            this.#reported = now;
            this.#changeState(3);
            if (!current())
                return;
            this.#notified = this.#received;
            this.#progress(this, "progress", this.#received, this.#length());
        } else if (status) {
            this.#fail("error");
        } else {
            this.#finish(current);
        }
    }
    #accept(status, headerText, statusText, url) {
        this.#status = status;
        this.#statusText = statusText ?? "";
        this.#responseURL = url.split("#", 1)[0];
        this.#responseHeaders = parseHeaders(headerText);
    }
    #length() {
        const length = this.#responseHeaders.get("content-length");
        return this.#responseHeaders.has("content-encoding") || !/^\d+$/.test(length ?? "") ? 0 : Number(length);
    }
    #finish(current) {
        const total = this.#length();
        const loaded = this.#received;
        clearTimeout(this.#timer);
        if (!this.#synchronous && this.#notified !== loaded) {
            this.#progress(this, "progress", loaded, total);
            if (!current())
                return;
        }
        this.#id = this.#timer = 0;
        networkActivity.delete(this.#cancel);
        this.#sending = false;
        this.#text = null;
        this.#changeState(4);
        if (current() && this.#state === 4)
            this.#progress(this, "load", loaded, total);
        if (current() && this.#state === 4)
            this.#progress(this, "loadend", loaded, total);
    }
    #fail(type) {
        this.#stop();
        this.#sending = false;
        this.#resetResponse();
        this.#changeState(4);
        if (!this.#uploadComplete) {
            this.#uploadComplete = true;
            for (const name of this.#uploadObserved ? [type, "loadend"] : [])
                this.#progress(this.#upload, name);
        }
        for (const name of [type, "loadend"])
            this.#progress(this, name);
    }
    abort() {
        if (this.#sending || this.#state === 2 || this.#state === 3)
            this.#fail("abort");
        else
            this.#stop();
        if (this.#state === 4) {
            this.#resetResponse();
            this.#state = 0;
        }
    }
    getResponseHeader(name) { return this.#responseHeaders.get(byteString(name)); }
    getAllResponseHeaders() {
        let result = "";
        const order = ([first], [second]) => first.toUpperCase() < second.toUpperCase() ? -1 : 1;
        for (const [name, value] of Array.from(this.#responseHeaders).sort(order))
            result += `${name}: ${value}\r\n`;
        return result;
    }
    #bytes() {
        if (this.#chunks.length !== 1) {
            const bytes = new Uint8Array(this.#received);
            let offset = 0;
            for (const chunk of this.#chunks) {
                bytes.set(new Uint8Array(chunk), offset);
                offset += chunk.byteLength;
            }
            this.#chunks = [bytes.buffer];
        }
        return this.#chunks[0];
    }
    #decoded() {
        if (this.#state < 3 || !this.#received)
            return "";
        if (this.#text?.received !== this.#received) {
            const value = mh.decodeResponseText(this.#bytes(), this.#responseHeaders.get("content-type") ?? "", this.#mimeOverride, this.#type === "");
            this.#text = { received: this.#received, value: this.#state === 3 ? value.replace(/\uFFFD$/, "") : value };
        }
        return this.#text.value;
    }
    get responseText() {
        if (this.#type !== "" && this.#type !== "text")
            throw domException("The response type is not text.", "InvalidStateError");
        return this.#decoded();
    }
    get responseXML() {
        if (this.#type !== "" && this.#type !== "document")
            throw domException("The response type is neither empty nor document.", "InvalidStateError");
        if (this.#state !== 4 || !this.#received)
            return null;
        if (this.#document === undefined) {
            this.#document = responseDocuments.parse(this.#bytes(), this.#responseHeaders.get("content-type") ?? "", this.#mimeOverride, this.#type === "document", this.#responseURL);
        }
        return this.#document;
    }
    get response() {
        if (this.#type === "" || this.#type === "text")
            return this.#decoded();
        if (this.#state !== 4 || !this.#status)
            return null;
        if (this.#type === "document")
            return this.responseXML;
        if (this.#object === undefined) {
            const bytes = this.#bytes();
            if (this.#type === "arraybuffer") {
                this.#object = bytes;
            } else if (this.#type === "blob") {
                this.#object = new Blob([bytes], { type: this.#mimeOverride || this.#responseHeaders.get("content-type") || "text/xml" });
            } else {
                try {
                    this.#object = JSON.parse(utf8Decode(new Uint8Array(bytes)));
                } catch (error) {
                    this.#object = null;
                }
            }
        }
        return this.#object;
    }
}
installHandlers(XMLHttpRequest.prototype, ["readystatechange"]);
for (const [name, value] of [["UNSENT", 0], ["OPENED", 1], ["HEADERS_RECEIVED", 2], ["LOADING", 3], ["DONE", 4]]) {
    for (const target of [XMLHttpRequest, XMLHttpRequest.prototype])
        Object.defineProperty(target, name, { value, enumerable: true });
}
if (!responseDocuments)
    delete XMLHttpRequest.prototype.responseXML;
)js"
