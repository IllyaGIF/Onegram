R"js(
const urlParts = (input, base) => mh.urlParts(usvString(input), base === undefined ? undefined : usvString(base));
const parseUrl = (input, base) => {
    const parts = urlParts(input, base);
    if (!parts)
        throw new TypeError("Failed to construct 'URL': Invalid URL");
    return parts;
};

const iteratorPrototype = Object.getPrototypeOf(Object.getPrototypeOf([][Symbol.iterator]()));
const definePairs = (prototype, name, read) => {
    const states = new WeakMap();
    const iterators = Object.create(iteratorPrototype, {
        [Symbol.toStringTag]: { value: `${name} Iterator`, configurable: true },
        next: {
            value: function next() {
                const state = states.get(this);
                if (!state)
                    throw illegalInvocation();
                const pair = read(state.source)[state.index];
                if (!pair)
                    return { value: undefined, done: true };
                ++state.index;
                return { value: state.select ? pair[state.select - 1] : [pair[0], pair[1]], done: false };
            },
            writable: true, enumerable: true, configurable: true,
        },
    });
    const iterate = (source, select) => {
        read(source);
        const result = Object.create(iterators);
        states.set(result, { source, select, index: 0 });
        return result;
    };
    const members = {
        entries() { return iterate(this, 0); },
        keys() { return iterate(this, 1); },
        values() { return iterate(this, 2); },
        forEach(callback, self) {
            read(this);
            if (typeof callback !== "function")
                throw new TypeError("A callback is required.");
            for (let index = 0, pair; (pair = read(this)[index]); ++index)
                Reflect.apply(callback, self, [pair[1], pair[0], this]);
        },
    };
    for (const [key, value] of Object.entries(members))
        Object.defineProperty(prototype, key, { value, writable: true, enumerable: true, configurable: true });
    Object.defineProperty(prototype, Symbol.iterator, { value: members.entries, writable: true, configurable: true });
    Object.defineProperty(prototype, Symbol.toStringTag, { value: name, configurable: true });
};
const pairSequence = (init, name) => {
    const pairs = [];
    for (const item of init) {
        if (item === null || (typeof item !== "object" && typeof item !== "function") || typeof item[Symbol.iterator] !== "function")
            throw new TypeError(`${name}: every item must be a sequence.`);
        const pair = Array.from(item);
        if (pair.length !== 2)
            throw new TypeError(`${name}: every item must hold a name and a value.`);
        pairs.push(pair);
    }
    return pairs;
};
const recordEntries = init => {
    const entries = [];
    for (const key of Reflect.ownKeys(init)) {
        if (!Reflect.getOwnPropertyDescriptor(init, key)?.enumerable)
            continue;
        if (typeof key === "symbol")
            throw new TypeError("A symbol cannot be converted to a string.");
        entries.push([key, init[key]]);
    }
    return entries;
};
const usvString = value => `${value}`.toWellFormed();
const parseForm = text => {
    const flat = mh.parseForm(text), pairs = [];
    for (let index = 0; index < flat.length; index += 2)
        pairs.push([flat[index], flat[index + 1]]);
    return pairs;
};

const parameterStates = sharedState(mh.parametersKey);
const parameterState = params => {
    const state = parameterStates.get(params);
    if (!state)
        throw illegalInvocation();
    return state;
};
const encodeFormComponent = text => encodeURIComponent(text)
    .replace(/%20|[!'()~]/g, match => match === "%20" ? "+" : "%" + match.charCodeAt(0).toString(16).toUpperCase());
const encodeForm = pairs => pairs.map(([name, value]) => encodeFormComponent(name) + "=" + encodeFormComponent(value)).join("&");

class URLSearchParams {
    constructor(init = "") {
        const state = { list: [], update: null };
        parameterStates.set(this, state);
        if (init !== null && (typeof init === "object" || typeof init === "function")) {
            if (init[Symbol.iterator] !== undefined && init[Symbol.iterator] !== null)
                state.list = pairSequence(init, "URLSearchParams").map(pair => pair.map(usvString));
            else
                state.list = Array.from(new Map(recordEntries(init).map(pair => pair.map(usvString))));
            return;
        }
        init = usvString(init);
        state.list = parseForm(init.startsWith("?") ? init.slice(1) : init);
    }
    get size() { return parameterState(this).list.length; }
    append(name, value) {
        const state = parameterState(this);
        if (arguments.length < 2) throw new TypeError("A name and a value are required.");
        state.list.push([usvString(name), usvString(value)]);
        state.update?.();
    }
    delete(name, value) {
        const state = parameterState(this);
        if (!arguments.length) throw new TypeError("A name is required.");
        name = usvString(name);
        if (value !== undefined) value = usvString(value);
        state.list = state.list.filter(pair => pair[0] !== name || (value !== undefined && pair[1] !== value));
        state.update?.();
    }
    get(name) {
        const { list } = parameterState(this);
        if (!arguments.length) throw new TypeError("A name is required.");
        name = usvString(name);
        return list.find(pair => pair[0] === name)?.[1] ?? null;
    }
    getAll(name) {
        const { list } = parameterState(this);
        if (!arguments.length) throw new TypeError("A name is required.");
        name = usvString(name);
        return list.filter(pair => pair[0] === name).map(pair => pair[1]);
    }
    has(name, value) {
        const { list } = parameterState(this);
        if (!arguments.length) throw new TypeError("A name is required.");
        name = usvString(name);
        if (value !== undefined) value = usvString(value);
        return list.some(pair => pair[0] === name && (value === undefined || pair[1] === value));
    }
    set(name, value) {
        const state = parameterState(this);
        if (arguments.length < 2) throw new TypeError("A name and a value are required.");
        name = usvString(name);
        value = usvString(value);
        const index = state.list.findIndex(pair => pair[0] === name);
        if (index < 0)
            state.list.push([name, value]);
        else {
            state.list[index][1] = value;
            state.list = state.list.filter((pair, position) => position <= index || pair[0] !== name);
        }
        state.update?.();
    }
    sort() {
        const state = parameterState(this);
        state.list.sort((a, b) => a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0);
        state.update?.();
    }
    toString() { return encodeForm(parameterState(this).list); }
}
definePairs(URLSearchParams.prototype, "URLSearchParams", params => parameterState(params).list);

const urlPart = { protocol: 0, username: 1, password: 2, host: 3, hostname: 4, port: 5, pathname: 6, search: 7, hash: 8 };
const readUrlPart = {
    protocol: parts => parts[1] + ":",
    username: parts => parts[2],
    password: parts => parts[3],
    host: parts => parts[8],
    hostname: parts => parts[4],
    port: parts => `${parts[9]}`,
    pathname: parts => parts[5],
    search: parts => parts[6].length > 1 ? parts[6] : "",
    hash: parts => parts[7].length > 1 ? parts[7] : "",
    origin: parts => parts[1] === "blob" ? parts[10]
        : ["http", "https", "ws", "wss", "ftp"].includes(parts[1]) ? `${parts[1]}://${parts[8]}` : "null",
};
class URL {
    #parts;
    #params = null;
    constructor(input, base) {
        if (!arguments.length) throw new TypeError("A URL is required.");
        this.#parts = parseUrl(input, base);
    }
    #assign(parts) {
        this.#parts = parts;
        if (this.#params)
            parameterStates.get(this.#params).list = parseForm(parts[6].slice(1));
    }
    #set(part, value) {
        const parts = mh.setUrlPart(this.#parts[0], urlPart[part], usvString(value));
        if (parts)
            this.#assign(parts);
    }
    get href() { return this.#parts[0]; }
    set href(value) { this.#assign(parseUrl(value)); }
    get protocol() { return readUrlPart.protocol(this.#parts); }
    set protocol(value) { this.#set("protocol", value); }
    get username() { return readUrlPart.username(this.#parts); }
    set username(value) { this.#set("username", value); }
    get password() { return readUrlPart.password(this.#parts); }
    set password(value) { this.#set("password", value); }
    get host() { return readUrlPart.host(this.#parts); }
    set host(value) { this.#set("host", value); }
    get hostname() { return readUrlPart.hostname(this.#parts); }
    set hostname(value) { this.#set("hostname", value); }
    get port() { return readUrlPart.port(this.#parts); }
    set port(value) { this.#set("port", value); }
    get pathname() { return readUrlPart.pathname(this.#parts); }
    set pathname(value) { this.#set("pathname", value); }
    get search() { return readUrlPart.search(this.#parts); }
    set search(value) { this.#set("search", value); }
    get hash() { return readUrlPart.hash(this.#parts); }
    set hash(value) { this.#set("hash", value); }
    get origin() { return readUrlPart.origin(this.#parts); }
    get searchParams() {
        const parts = this.#parts;
        if (!this.#params) {
            this.#params = new URLSearchParams();
            const state = parameterStates.get(this.#params);
            state.list = parseForm(parts[6].slice(1));
            state.update = () => { this.#parts = mh.setUrlPart(this.#parts[0], urlPart.search, encodeForm(state.list)); };
        }
        return this.#params;
    }
    toString() { return this.#parts[0]; }
    toJSON() { return this.#parts[0]; }
    static canParse(input, base) {
        if (!arguments.length) throw new TypeError("A URL is required.");
        return urlParts(input, base) !== null;
    }
    static parse(input, base) {
        if (!arguments.length) throw new TypeError("A URL is required.");
        const parts = urlParts(input, base);
        return parts && new URL(parts[0]);
    }
    static createObjectURL(blob) {
        const data = blobData(blob);
        if (data.size > 16 * 1024 * 1024)
            throw domException("Object URL exceeds the Blob size limit.", "QuotaExceededError");
        return mh.createBlobUrl(data.type, blobBuffer(blob));
    }
    static revokeObjectURL(value) {
        if (!arguments.length)
            throw new TypeError("URL.revokeObjectURL requires an argument.");
        mh.revokeBlobUrl(`${value}`);
    }
}
Object.defineProperty(URL.prototype, Symbol.toStringTag, { value: "URL", configurable: true });
const headerToken = /^[!#$%&'*+\-.^_`|~0-9A-Za-z]+$/;
const byteString = value => {
    value = `${value}`;
    if (/[^\0-\xff]/.test(value))
        throw new TypeError("The string contains characters outside of the Latin-1 range.");
    return value;
};
const headerName = name => {
    name = byteString(name);
    if (!headerToken.test(name))
        throw new TypeError("Invalid header name.");
    return name;
};
const headerValue = value => byteString(value).replace(/^[\t\n\r ]+|[\t\n\r ]+$/g, "");
const forbiddenHeaders = new Set(["accept-charset", "accept-encoding", "access-control-request-headers", "access-control-request-method",
    "connection", "content-length", "cookie", "cookie2", "date", "dnt", "expect", "host", "keep-alive", "origin", "referer", "set-cookie",
    "te", "trailer", "transfer-encoding", "upgrade", "via"]);
const forbiddenMethod = method => /^(connect|trace|track)$/i.test(method);
const forbiddenHeader = (name, value) => forbiddenHeaders.has(name) || /^(proxy|sec)-/.test(name)
    || /^x-(http-method|http-method-override|method-override)$/.test(name) && headerElements(value).some(forbiddenMethod);
const headerElements = value => {
    const elements = [];
    let start = 0, quoted = false;
    for (let index = 0; index <= value.length; ++index) {
        const character = value[index];
        if (quoted && character === "\\")
            ++index;
        else if (character === "\"")
            quoted = !quoted;
        if (index >= value.length || character === "," && !quoted) {
            elements.push(value.slice(start, index).replace(/^[\t ]+|[\t ]+$/g, ""));
            start = index + 1;
        }
    }
    return elements;
};
const serializeMime = ([essence, ...parameters]) => {
    let result = essence;
    for (let index = 0; index < parameters.length; index += 2) {
        const value = parameters[index + 1];
        result += `;${parameters[index]}=${headerToken.test(value) ? value : `"${value.replace(/["\\]/g, "\\$&")}"`}`;
    }
    return result;
};
const headersMime = headers => mh.extractMimeType(headers.get("content-type") ?? "");
const safelistedHeader = (name, value) => {
    if (value.length > 128)
        return false;
    if (name === "accept-language" || name === "content-language")
        return /^[0-9A-Za-z *,\-.;=]*$/.test(value);
    if (/[\0-\x08\x0a-\x1f"():<>?@[\\\]{}\x7f]/.test(value))
        return false;
    return name === "accept" || name === "content-type"
        && ["application/x-www-form-urlencoded", "multipart/form-data", "text/plain"].includes(mh.mimeType(value)?.[0]);
};
const headerStates = sharedState(mh.headersKey);
const headerState = headers => {
    const state = headerStates.get(headers);
    if (!state)
        throw illegalInvocation();
    return state;
};
const combinedHeader = ({ list }, key) => {
    const values = list.filter(entry => entry.key === key).map(entry => entry.value);
    return values.length ? values.join(", ") : null;
};
const sortedHeaders = headers => {
    const state = headerState(headers);
    if (!state.sorted) {
        const keys = Array.from(new Set(state.list.map(entry => entry.key))).sort();
        state.sorted = keys.flatMap(key => key === "set-cookie" ? state.list.filter(entry => entry.key === key).map(entry => [key, entry.value])
            : [[key, combinedHeader(state, key)]]);
    }
    return state.sorted;
};
const appendHeader = (state, name, value) => {
    const key = name.toLowerCase();
    const known = state.list.find(entry => entry.key === key);
    state.list.push({ name: known ? known.name : name, key, value });
    state.sorted = null;
};
const removeHeader = (state, key) => {
    state.list = state.list.filter(entry => entry.key !== key);
    state.sorted = null;
};
const headerWritable = (state, name, value) => {
    if (/[\0\r\n]/.test(value))
        throw new TypeError("Invalid header value.");
    if (state.guard === "immutable")
        throw new TypeError("The headers are immutable.");
    const key = name.toLowerCase();
    return !(state.guard.startsWith("request") && forbiddenHeader(key, value) || state.guard === "response" && /^set-cookie2?$/.test(key));
};
const fillHeaders = (headers, init) => {
    if (init === undefined)
        return;
    if (init === null || typeof init !== "object" && typeof init !== "function")
        throw new TypeError("The headers must be an object or a sequence of pairs.");
    const iterator = init[Symbol.iterator];
    if (iterator !== undefined && iterator !== null) {
        if (typeof iterator !== "function")
            throw new TypeError("The headers are not iterable.");
        for (const [name, value] of pairSequence(init, "Headers").map(pair => pair.map(byteString)))
            headers.append(name, value);
        return;
    }
    const entries = new Map();
    for (const key of Reflect.ownKeys(init)) {
        if (Reflect.getOwnPropertyDescriptor(init, key)?.enumerable)
            entries.set(byteString(key), byteString(init[key]));
    }
    for (const [name, value] of entries)
        headers.append(name, value);
};
class Headers {
    constructor(init = undefined) {
        headerStates.set(this, { list: [], guard: "none", sorted: null });
        fillHeaders(this, init);
    }
    append(name, value) {
        const state = headerState(this);
        if (arguments.length < 2)
            throw new TypeError("A header name and a value are required.");
        name = headerName(name);
        value = headerValue(value);
        if (!headerWritable(state, name, value))
            return;
        if (state.guard === "request-no-cors") {
            const previous = combinedHeader(state, name.toLowerCase());
            if (!safelistedHeader(name.toLowerCase(), previous === null ? value : `${previous}, ${value}`))
                return;
        }
        appendHeader(state, name, value);
        if (state.guard === "request-no-cors")
            removeHeader(state, "range");
    }
    delete(name) {
        const state = headerState(this);
        if (!arguments.length)
            throw new TypeError("A header name is required.");
        name = headerName(name);
        const key = name.toLowerCase();
        if (!headerWritable(state, name, "") || state.guard === "request-no-cors" && !/^(accept|accept-language|content-language|content-type|range)$/.test(key))
            return;
        removeHeader(state, key);
        if (state.guard === "request-no-cors")
            removeHeader(state, "range");
    }
    get(name) {
        const state = headerState(this);
        if (!arguments.length)
            throw new TypeError("A header name is required.");
        return combinedHeader(state, headerName(name).toLowerCase());
    }
    getSetCookie() { return headerState(this).list.filter(entry => entry.key === "set-cookie").map(entry => entry.value); }
    has(name) {
        const state = headerState(this);
        if (!arguments.length)
            throw new TypeError("A header name is required.");
        const key = headerName(name).toLowerCase();
        return state.list.some(entry => entry.key === key);
    }
    set(name, value) {
        const state = headerState(this);
        if (arguments.length < 2)
            throw new TypeError("A header name and a value are required.");
        name = headerName(name);
        value = headerValue(value);
        if (!headerWritable(state, name, value) || state.guard === "request-no-cors" && !safelistedHeader(name.toLowerCase(), value))
            return;
        const key = name.toLowerCase();
        const index = state.list.findIndex(entry => entry.key === key);
        if (index < 0) {
            appendHeader(state, name, value);
        } else {
            state.list[index] = { ...state.list[index], value };
            state.list = state.list.filter((entry, position) => position <= index || entry.key !== key);
            state.sorted = null;
        }
        if (state.guard === "request-no-cors")
            removeHeader(state, "range");
    }
}
definePairs(Headers.prototype, "Headers", sortedHeaders);

const parseHeaders = (text) => {
    const headers = new Headers();
    const state = headerState(headers);
    for (const line of text.split("\r\n")) {
        const index = line.indexOf(":");
        if (index > 0 && !/^set-cookie2?$/i.test(line.slice(0, index)))
            appendHeader(state, line.slice(0, index), headerValue(line.slice(index + 1)));
    }
    return headers;
};

const utf8Encode = (text) => new Uint8Array(mh.encodeUtf8(String(text)));
const utf8Decode = (bytes) => mh.decodeUtf8(bytes.buffer, bytes.byteOffset, bytes.byteLength);
class TextEncoder {
    get encoding() { return "utf-8"; }
    encode(text) { return utf8Encode(text === undefined ? "" : text); }
    encodeInto(text, target) {
        if (!(target instanceof Uint8Array))
            throw new TypeError("The destination must be a Uint8Array.");
        return mh.encodeUtf8Into(String(text), target.buffer, target.byteOffset, target.byteLength);
    }
}
const utf8PendingLength = bytes => {
    const end = bytes.length;
    let index = end - 1;
    while (index >= 0 && end - index < 4 && (bytes[index] & 0xc0) === 0x80)
        --index;
    const lead = bytes[index];
    const width = lead >= 0xc2 && lead <= 0xdf ? 2 :
        lead >= 0xe0 && lead <= 0xef ? 3 : lead >= 0xf0 && lead <= 0xf4 ? 4 : 0;
    const length = end - index;
    if (length >= width)
        return 0;
    if (length > 1) {
        const second = bytes[index + 1];
        if ((lead === 0xe0 && second < 0xa0) || (lead === 0xed && second > 0x9f) ||
            (lead === 0xf0 && second < 0x90) || (lead === 0xf4 && second > 0x8f))
            return 0;
    }
    return length;
};

const noBytes = new Uint8Array();
class TextDecoder {
    #tail = null;
    #bomSeen = false;
    #fatal;
    #ignoreBOM;
    #encoding;
    #legacy = null;
    constructor(label = "utf-8", options) {
        label = `${label}`;
        this.#encoding = mh.textEncoding(label);
        if (this.#encoding === null)
            throw new RangeError("The encoding label '" + label + "' is invalid.");
        this.#fatal = Boolean(options?.fatal);
        this.#ignoreBOM = Boolean(options?.ignoreBOM);
        if (this.#encoding !== "utf-8")
            this.#legacy = mh.textDecoder(this.#encoding, this.#fatal);
    }
    get encoding() { return this.#encoding; }
    get fatal() { return this.#fatal; }
    get ignoreBOM() { return this.#ignoreBOM; }
    decode(input, options) {
        const stream = Boolean(options?.stream);
        let bytes;
        if (input === undefined)
            bytes = noBytes;
        else if (mh.isBuffer(input))
            bytes = input.byteLength ? new Uint8Array(input) : noBytes;
        else if (ArrayBuffer.isView(input))
            bytes = input.buffer.byteLength ? new Uint8Array(input.buffer, input.byteOffset, input.byteLength) : noBytes;
        else
            throw new TypeError("The input must be an ArrayBuffer or ArrayBufferView.");
        if (this.#legacy)
            return this.#decodeLegacy(bytes, stream);
        const tail = this.#tail;
        if (tail) {
            const joined = new Uint8Array(tail.length + bytes.length);
            joined.set(tail);
            joined.set(bytes, tail.length);
            bytes = joined;
        }
        this.#tail = null;
        const pending = stream ? utf8PendingLength(bytes) : 0;
        let result;
        try {
            result = mh.decodeUtf8(bytes.buffer, bytes.byteOffset, bytes.byteLength - pending, true, this.#fatal);
        } catch (error) {
            this.#bomSeen = false;
            throw error;
        }
        if (pending)
            this.#tail = bytes.slice(bytes.length - pending);
        return this.#withoutBom(result, stream);
    }
    #decodeLegacy(bytes, stream) {
        let result;
        try {
            result = mh.decodeLegacyText(this.#legacy, bytes.buffer, bytes.byteOffset, bytes.byteLength, stream);
        } catch (error) {
            this.#bomSeen = false;
            throw error;
        }
        return this.#encoding.startsWith("utf-16") ? this.#withoutBom(result, stream) : result;
    }
    #withoutBom(result, stream) {
        if (result.length && !this.#bomSeen) {
            this.#bomSeen = true;
            if (!this.#ignoreBOM && result.charCodeAt(0) === 0xfeff)
                result = result.slice(1);
        }
        if (!stream)
            this.#bomSeen = false;
        return result;
    }
}

const decodeText = Function.prototype.call.bind(TextDecoder.prototype.decode);
const bufferBytes = value => {
    if (mh.isBuffer(value))
        return value.byteLength ? new Uint8Array(value) : noBytes;
    if (ArrayBuffer.isView(value))
        return value.buffer.byteLength ? new Uint8Array(value.buffer, value.byteOffset, value.byteLength) : noBytes;
    throw new TypeError("The chunk must be an ArrayBuffer or ArrayBufferView.");
};
const compressionFormats = ["deflate", "deflate-raw", "gzip"];
const transformInterfaces = TransformStream => {
    const compress = (state, bytes, finish, controller) => {
        let offset = 0;
        for (let more = true; more;) {
            const [output, consumed, unfinished] = mh.compress(state, bytes.buffer, bytes.byteOffset + offset, bytes.byteLength - offset, finish);
            offset += consumed;
            more = unfinished;
            if (output !== null)
                controller.enqueue(new Uint8Array(output));
        }
    };
    const compressionTransform = (format, decompresses) => {
        format = `${format}`;
        if (!compressionFormats.includes(format))
            throw new TypeError(`Unsupported compression format: '${format}'`);
        const state = mh.compressor(format, decompresses);
        return new TransformStream({
            __proto__: null,
            transform(chunk, controller) {
                const bytes = bufferBytes(chunk);
                if (bytes.byteLength)
                    compress(state, bytes, false, controller);
            },
            flush(controller) { compress(state, noBytes, true, controller); },
        });
    };
    class TextEncoderStream {
        #transform;
        constructor() {
            let pending = "";
            this.#transform = new TransformStream({
                __proto__: null,
                transform(chunk, controller) {
                    let text = pending + `${chunk}`;
                    const last = text.charCodeAt(text.length - 1);
                    pending = last >= 0xd800 && last < 0xdc00 ? text[text.length - 1] : "";
                    if (pending)
                        text = text.slice(0, -1);
                    if (text)
                        controller.enqueue(utf8Encode(text));
                },
                flush(controller) {
                    if (pending)
                        controller.enqueue(utf8Encode(pending));
                },
            });
        }
        get encoding() { return this.#transform && "utf-8"; }
        get readable() { return this.#transform.readable; }
        get writable() { return this.#transform.writable; }
    }
    class TextDecoderStream {
        #transform;
        #decoder;
        constructor(label = "utf-8", options = undefined) {
            const decoder = this.#decoder = new TextDecoder(label, options);
            this.#transform = new TransformStream({
                __proto__: null,
                transform(chunk, controller) {
                    const text = decodeText(decoder, bufferBytes(chunk), { __proto__: null, stream: true });
                    if (text)
                        controller.enqueue(text);
                },
                flush(controller) {
                    const text = decodeText(decoder);
                    if (text)
                        controller.enqueue(text);
                },
            });
        }
        get encoding() { return this.#decoder.encoding; }
        get fatal() { return this.#decoder.fatal; }
        get ignoreBOM() { return this.#decoder.ignoreBOM; }
        get readable() { return this.#transform.readable; }
        get writable() { return this.#transform.writable; }
    }
    class CompressionStream {
        #transform;
        constructor(format) { this.#transform = compressionTransform(format, false); }
        get readable() { return this.#transform.readable; }
        get writable() { return this.#transform.writable; }
    }
    class DecompressionStream {
        #transform;
        constructor(format) { this.#transform = compressionTransform(format, true); }
        get readable() { return this.#transform.readable; }
        get writable() { return this.#transform.writable; }
    }
    const interfaces = { TextEncoderStream, TextDecoderStream, CompressionStream, DecompressionStream };
    for (const [name, { prototype }] of Object.entries(interfaces)) {
        for (const [property, descriptor] of Object.entries(Object.getOwnPropertyDescriptors(prototype))) {
            if (descriptor.get)
                Object.defineProperty(prototype, property, { enumerable: true });
        }
        Object.defineProperty(prototype, Symbol.toStringTag, { value: name, configurable: true });
    }
    return interfaces;
};

const abortSignalKey = Symbol();
const abortState = signal => {
    const state = abortStates.get(signal);
    if (!state)
        throw illegalInvocation();
    return state;
};
const createAbortSignal = () => new AbortSignal(abortSignalKey);
const refreshAbortRetention = signal => {
    const state = abortStates.get(signal);
    if (!state?.sources)
        return;
    const needed = !state.aborted && (state.algorithms.size > 0 || !!listeners.get(signal)?.get("abort")?.length);
    for (const source of state.sources) {
        if (needed)
            abortStates.get(source).retained.add(signal);
        else
            abortStates.get(source).retained.delete(signal);
    }
};
const localSignal = signal => {
    if (abortStates.has(signal))
        return signal;
    if (signal === null || typeof signal !== "object" || Object.prototype.toString.call(signal) !== "[object AbortSignal]" || signal instanceof AbortSignal)
        throw new TypeError("The signal must be an AbortSignal.");
    const local = createAbortSignal();
    if (signal.aborted)
        signalAbort(local, signal.reason);
    else
        signal.addEventListener("abort", () => signalAbort(local, signal.reason), { once: true });
    return local;
};
const followAbort = (signal, algorithm) => {
    abortStates.get(signal).algorithms.add(algorithm);
    refreshAbortRetention(signal);
};
const unfollowAbort = (signal, algorithm) => {
    abortStates.get(signal).algorithms.delete(algorithm);
    refreshAbortRetention(signal);
};
const signalAbort = (signal, reason) => {
    const state = abortStates.get(signal);
    if (state.aborted)
        return;
    const aborted = [signal];
    state.aborted = true;
    state.reason = reason === undefined ? domException("signal is aborted without reason", "AbortError") : reason;
    for (const reference of state.dependents) {
        const dependent = reference.deref();
        const dependentState = dependent && abortStates.get(dependent);
        if (!dependentState || dependentState.aborted)
            continue;
        dependentState.aborted = true;
        dependentState.reason = state.reason;
        aborted.push(dependent);
    }
    state.dependents.clear();
    for (const current of aborted) {
        const { algorithms } = abortStates.get(current);
        for (const algorithm of Array.from(algorithms))
            algorithm();
        algorithms.clear();
        dispatch(current, trustEvent(new Event("abort")));
        refreshAbortRetention(current);
    }
};
class AbortSignal extends EventTarget {
    constructor(key) {
        if (key !== abortSignalKey)
            throw new TypeError("Illegal constructor");
        super();
        abortStates.set(this, { aborted: false, reason: undefined, algorithms: new Set(), sources: null, dependents: new Set(), retained: new Set() });
    }
    get aborted() { return abortState(this).aborted; }
    get reason() { return abortState(this).reason; }
    throwIfAborted() {
        const { aborted, reason } = abortState(this);
        if (aborted) throw reason;
    }
    static abort(reason) {
        const signal = createAbortSignal();
        signalAbort(signal, reason);
        return signal;
    }
    static timeout(milliseconds) {
        if (!arguments.length)
            throw new TypeError("A timeout is required.");
        const delay = Math.trunc(Number(milliseconds));
        if (!(delay >= 0 && delay <= Number.MAX_SAFE_INTEGER))
            throw new TypeError("The timeout is out of range.");
        const signal = createAbortSignal();
        setTimeout(() => signalAbort(signal, domException("signal timed out", "TimeoutError")), Math.min(delay, 0x7fffffff));
        return signal;
    }
    static any(signals) {
        if (!arguments.length)
            throw new TypeError("A sequence of signals is required.");
        if (typeof signals !== "object" || typeof signals?.[Symbol.iterator] !== "function")
            throw new TypeError("A sequence of signals is required.");
        const inputs = Array.from(signals, localSignal);
        const result = createAbortSignal();
        const state = abortStates.get(result);
        const aborted = inputs.find(input => abortStates.get(input).aborted);
        if (aborted) {
            state.aborted = true;
            state.reason = abortStates.get(aborted).reason;
            return result;
        }
        state.sources = new Set(inputs.flatMap(input => Array.from(abortStates.get(input).sources ?? [input])));
        const reference = new WeakRef(result);
        for (const source of state.sources) {
            const { dependents } = abortStates.get(source);
            for (const known of dependents) {
                if (!known.deref())
                    dependents.delete(known);
            }
            dependents.add(reference);
        }
        return result;
    }
}
installHandlers(AbortSignal.prototype, ["abort"]);
Object.defineProperty(AbortSignal.prototype, Symbol.toStringTag, { configurable: true, value: "AbortSignal" });
const abortControllerSignals = new WeakMap();
const abortControllerSignal = controller => {
    const signal = abortControllerSignals.get(controller);
    if (!signal)
        throw illegalInvocation();
    return signal;
};
class AbortController {
    constructor() { abortControllerSignals.set(this, createAbortSignal()); }
    get signal() { return abortControllerSignal(this); }
    abort(reason) { signalAbort(abortControllerSignal(this), reason); }
}
Object.defineProperty(AbortController.prototype, Symbol.toStringTag, { configurable: true, value: "AbortController" });

const blobState = sharedState(mh.blobKey);
const blobData = (blob) => {
    const data = blobState.get(blob);
    if (!data)
        throw new TypeError("The object is not a Blob.");
    return data;
};
const blobType = (value) => {
    const type = String(value === undefined ? "" : value);
    return /[^\x20-\x7e]/.test(type) ? "" : type.toLowerCase();
};
const blobBuffer = (blob) => {
    const data = blobData(blob);
    const bytes = new Uint8Array(data.size);
    let offset = 0;
    for (const part of data.parts) {
        bytes.set(part, offset);
        offset += part.byteLength;
    }
    return bytes.buffer;
};
const blobFromParts = (parts, size, type) => {
    const blob = Object.create(Blob.prototype);
    blobState.set(blob, { parts, size, type });
    return blob;
};
class Blob {
    constructor(parts = undefined, options = undefined) {
        if (options === null || options === undefined)
            options = {};
        else if (typeof options !== "object" && typeof options !== "function")
            throw new TypeError("Blob options must be an object.");
        const endings = options.endings === undefined ? "transparent" : String(options.endings);
        if (endings !== "transparent" && endings !== "native")
            throw new TypeError("Invalid endings value.");
        const data = { parts: [], size: 0, type: blobType(options.type) };
        if (parts !== undefined) {
            if (parts === null || typeof parts !== "object" || typeof parts[Symbol.iterator] !== "function")
                throw new TypeError("Blob parts must be a sequence.");
            for (const part of parts) {
                if (blobState.has(part)) {
                    const source = blobData(part);
                    for (const bytes of source.parts)
                        data.parts.push(bytes);
                    data.size += source.size;
                } else {
                    let bytes;
                    if (mh.isBuffer(part))
                        bytes = part.byteLength ? new Uint8Array(part).slice() : new Uint8Array();
                    else if (ArrayBuffer.isView(part))
                        bytes = part.byteLength ? new Uint8Array(part.buffer, part.byteOffset, part.byteLength).slice() : new Uint8Array();
                    else {
                        let text = String(part);
                        if (endings === "native")
                            text = text.replace(/\r\n|\r/g, "\n");
                        bytes = utf8Encode(text);
                    }
                    if (bytes.byteLength)
                        data.parts.push(bytes);
                    data.size += bytes.byteLength;
                }
                if (!Number.isSafeInteger(data.size))
                    throw new RangeError("Blob is too large.");
            }
        }
        blobState.set(this, data);
    }
    get size() { return blobData(this).size; }
    get type() { return blobData(this).type; }
    slice(start, end, contentType) {
        const data = blobData(this);
        const position = (value, fallback) => {
            if (value === undefined)
                return fallback;
            const given = Number(value) || 0, nearest = Math.round(given);
            const number = Math.abs(given % 1) === 0.5 && nearest % 2 ? nearest - 1 : nearest;
            return number < 0 ? Math.max(data.size + number, 0) : Math.min(number, data.size);
        };
        let offset = position(start, 0);
        let remaining = Math.max(position(end, data.size) - offset, 0);
        const size = remaining, parts = [];
        for (const bytes of data.parts) {
            if (!remaining)
                break;
            if (offset >= bytes.byteLength) {
                offset -= bytes.byteLength;
                continue;
            }
            const length = Math.min(remaining, bytes.byteLength - offset);
            parts.push(bytes.subarray(offset, offset + length));
            remaining -= length;
            offset = 0;
        }
        return blobFromParts(parts, size, blobType(contentType));
    }
    stream() {
        blobData(this);
        return bytesStream(new Uint8Array(blobBuffer(this)));
    }
    arrayBuffer() { return Promise.resolve().then(() => blobBuffer(this)); }
    bytes() { return this.arrayBuffer().then((buffer) => new Uint8Array(buffer)); }
    text() { return this.arrayBuffer().then((buffer) => utf8Decode(new Uint8Array(buffer))); }
}
Object.defineProperty(Blob.prototype, Symbol.toStringTag, { configurable: true, value: "Blob" });
const fileState = sharedState(mh.fileKey);
const fileData = file => {
    const data = fileState.get(file);
    if (!data)
        throw illegalInvocation();
    return data;
};
class File extends Blob {
    constructor(parts, name, options = undefined) {
        if (arguments.length < 2)
            throw new TypeError("File requires parts and a name.");
        super(parts, options);
        const modified = options && options.lastModified !== undefined ? Number(options.lastModified) : Date.now();
        fileState.set(this, { name: String(name), modified: Number.isFinite(modified) ? Math.trunc(modified) : 0 });
    }
    get name() { return fileData(this).name; }
    get lastModified() { return fileData(this).modified; }
    get webkitRelativePath() { return ""; }
}
const createFile = (bytes, name, type, modified) => {
    const file = Object.create(File.prototype);
    blobState.set(file, { parts: bytes.byteLength ? [bytes] : [], size: bytes.byteLength, type: blobType(type) });
    fileState.set(file, { name, modified });
    return file;
};
Object.defineProperty(File.prototype, Symbol.toStringTag, { configurable: true, value: "File" });
const binaryBase64 = (bytes) => {
    const alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    const chunks = [];
    let text = "";
    for (let index = 0; index < bytes.length; index += 3) {
        const value = bytes[index] * 65536 + (bytes[index + 1] || 0) * 256 + (bytes[index + 2] || 0);
        text += alphabet[value >>> 18] + alphabet[value >>> 12 & 63] + (index + 1 < bytes.length ? alphabet[value >>> 6 & 63] : "=") + (index + 2 < bytes.length ? alphabet[value & 63] : "=");
        if (text.length >= 65536) {
            chunks.push(text);
            text = "";
        }
    }
    chunks.push(text);
    return chunks.join("");
};
const blobText = (blob, label) => mh.decodeResponseText(blobBuffer(blob), blob.type, label === undefined ? "" : `text/plain;charset=${label}`);
const blobDataUrl = blob => `data:${blob.type || "application/octet-stream"};base64,${binaryBase64(new Uint8Array(blobBuffer(blob)))}`;
const binaryString = bytes => {
    const chunks = [];
    for (let offset = 0; offset < bytes.length; offset += 8192)
        chunks.push(String.fromCharCode(...bytes.subarray(offset, offset + 8192)));
    return chunks.join("");
};
class FileReader extends EventTarget {
    #state = 0;
    #result = null;
    #error = null;
    #generation = 0;
    #read(blob, convert) {
        const total = blobData(blob).size;
        if (this.#state === 1)
            throw domException("A read is already in progress.", "InvalidStateError");
        this.#state = 1;
        this.#result = this.#error = null;
        const generation = ++this.#generation;
        const notify = (type, loaded) => {
            if (generation === this.#generation)
                dispatch(this, trustEvent(new ProgressEvent(type, { lengthComputable: true, loaded, total })));
        };
        setTimeout(() => {
            notify("loadstart", 0);
            setTimeout(() => {
                if (generation !== this.#generation)
                    return;
                let result = null, error = null;
                try {
                    result = convert(blob);
                } catch (failure) {
                    error = domException(failure.message, "NotReadableError");
                }
                if (!error && total)
                    notify("progress", total);
                if (generation !== this.#generation)
                    return;
                this.#state = 2;
                this.#result = result;
                this.#error = error;
                notify(error ? "error" : "load", error ? 0 : total);
                notify("loadend", error ? 0 : total);
            }, 0);
        }, 0);
    }
    get readyState() { return this.#state; }
    get result() { return this.#result; }
    get error() { return this.#error; }
    readAsArrayBuffer(blob) { this.#read(blob, blobBuffer); }
    readAsText(blob, label = undefined) { this.#read(blob, source => blobText(source, label)); }
    readAsDataURL(blob) { this.#read(blob, blobDataUrl); }
    readAsBinaryString(blob) { this.#read(blob, source => binaryString(new Uint8Array(blobBuffer(source)))); }
    abort() {
        if (this.#state !== 1) {
            this.#result = null;
            return;
        }
        const generation = ++this.#generation;
        this.#state = 2;
        this.#result = null;
        this.#error = domException("The read was aborted.", "AbortError");
        dispatch(this, trustEvent(new ProgressEvent("abort")));
        if (generation === this.#generation)
            dispatch(this, trustEvent(new ProgressEvent("loadend")));
    }
}
for (const [name, value] of [["EMPTY", 0], ["LOADING", 1], ["DONE", 2]]) {
    Object.defineProperty(FileReader, name, { value, enumerable: true });
    Object.defineProperty(FileReader.prototype, name, { value, enumerable: true });
}
installHandlers(FileReader.prototype, ["loadstart", "progress", "load", "abort", "error", "loadend"]);

const bodyToText = (body) => {
    if (body === undefined || body === null)
        return null;
    if (mh.isBuffer(body))
        return body;
    if (blobState.has(body))
        return blobBuffer(body);
    const buffer = ArrayBuffer.isView(body) ? body.buffer : body;
    if (typeof SharedArrayBuffer === "function" && buffer instanceof SharedArrayBuffer)
        throw new TypeError("A shared buffer cannot be sent.");
    if (ArrayBuffer.isView(body))
        return buffer.slice(body.byteOffset, body.byteOffset + body.byteLength);
    if (parameterStates.has(body))
        return body.toString();
    return String(body);
};
const formString = value => String(value).replace(/[\uD800-\uDFFF]/gu, "\uFFFD");
const formEntry = (value, filename) => {
    if (!blobState.has(value)) {
        if (filename !== undefined)
            throw new TypeError("Filename requires a Blob");
        return formString(value);
    }
    if (fileState.has(value) && filename === undefined)
        return value;
    return new File([value], formString(filename === undefined ? "blob" : filename), { type: value.type, lastModified: fileState.has(value) ? value.lastModified : Date.now() });
};
const formStates = sharedState(mh.formKey);
const formState = data => {
    const state = formStates.get(data);
    if (!state)
        throw illegalInvocation();
    return state;
};
class FormData {
    constructor(form = undefined, submitter = null) {
        formStates.set(this, { list: formSource(form, submitter) });
    }
    append(name, value, filename) { formState(this).list.push([formString(name), formEntry(value, filename)]); }
    set(name, value, filename) {
        name = formString(name);
        const entry = [name, formEntry(value, filename)];
        const index = formState(this).list.findIndex(pair => pair[0] === name);
        if (index < 0) formState(this).list.push(entry);
        else {
            formState(this).list[index] = entry;
            formState(this).list = formState(this).list.filter((pair, position) => position <= index || pair[0] !== name);
        }
    }
    delete(name) { name = formString(name); formState(this).list = formState(this).list.filter(pair => pair[0] !== name); }
    get(name) { name = formString(name); const pair = formState(this).list.find(entry => entry[0] === name); return pair ? pair[1] : null; }
    getAll(name) { name = formString(name); return formState(this).list.filter(pair => pair[0] === name).map(pair => pair[1]); }
    has(name) { name = formString(name); return formState(this).list.some(pair => pair[0] === name); }
    forEach(callback, self) { for (const [name, value] of this) callback.call(self, value, name, this); }
    *entries() { for (let i = 0; i < formState(this).list.length; ++i) yield formState(this).list[i].slice(); }
    *keys() { for (const [name] of this) yield name; }
    *values() { for (const [, value] of this) yield value; }
    [Symbol.iterator]() { return this.entries(); }
}
Object.defineProperty(FormData.prototype, Symbol.toStringTag, { configurable: true, value: "FormData" });
const multipartLimit = 0x7fffffff;
const multipartNewlines = value => value.replace(/\r\n|\r|\n/g, "\r\n");
const multipartEscape = value => value.replace(/\r/g, "%0D").replace(/\n/g, "%0A").replace(/"/g, "%22");
const encodeMultipart = (pairs, encoding = "UTF-8") => {
    const entropy = new Uint8Array(16);
    mh.randomValues(entropy.buffer, 0, entropy.byteLength);
    const boundary = "----MatterhornFormBoundary" + Array.from(entropy, value => value.toString(16).padStart(2, "0")).join("");
    const parts = [];
    let size = 0;
    const add = bytes => {
        size += bytes.byteLength;
        if (size > multipartLimit) throw new RangeError("Multipart body is too large");
        parts.push(bytes);
    };
    const text = value => add(new Uint8Array(mh.encodeText(value, encoding)));
    for (const [name, value] of pairs) {
        let header = "--" + boundary + "\r\nContent-Disposition: form-data; name=\"" + multipartEscape(multipartNewlines(name)) + "\"";
        if (blobState.has(value)) {
            const data = blobData(value);
            header += "; filename=\"" + multipartEscape(value.name) + "\"\r\nContent-Type: " + (data.type || "application/octet-stream");
            text(header + "\r\n\r\n");
            for (const bytes of data.parts) add(bytes);
        } else {
            text(header + "\r\n\r\n");
            text(multipartNewlines(value));
        }
        text("\r\n");
    }
    text("--" + boundary + "--\r\n");
    const body = new Uint8Array(size);
    let offset = 0;
    for (const part of parts) { body.set(part, offset); offset += part.byteLength; }
    return { body: body.buffer, type: "multipart/form-data; boundary=" + boundary };
};
const extractBody = body => {
    if (formStates.has(body)) return encodeMultipart(formState(body).list);
    const payload = bodyToText(body);
    return { body: payload, type: blobState.has(body) ? body.type : parameterStates.has(body) ? "application/x-www-form-urlencoded;charset=UTF-8" : typeof payload === "string" ? "text/plain;charset=UTF-8" : "" };
};
const multipartError = () => new TypeError("Invalid multipart form data");
const dispositionParameters = value => {
    const semi = value.indexOf(";");
    const essence = (semi < 0 ? value : value.slice(0, semi)).trim().toLowerCase();
    const parameters = new Map();
    let pos = semi < 0 ? value.length : semi;
    while (pos < value.length) {
        ++pos;
        while (/[ \t]/.test(value.charAt(pos)) && pos < value.length) ++pos;
        const start = pos;
        while (pos < value.length && /[!#$%&'*+.^_`|~0-9A-Za-z-]/.test(value[pos])) ++pos;
        const name = value.slice(start, pos).toLowerCase();
        while (pos < value.length && /[ \t]/.test(value[pos])) ++pos;
        if (!name || value[pos++] !== "=") throw multipartError();
        while (pos < value.length && /[ \t]/.test(value[pos])) ++pos;
        let parameter = "";
        if (value[pos] === '"') {
            ++pos;
            let closed = false;
            while (pos < value.length) {
                const ch = value[pos++];
                if (ch === '"') { closed = true; break; }
                parameter += ch;
            }
            if (!closed) throw multipartError();
            while (pos < value.length && /[ \t]/.test(value[pos])) ++pos;
            if (pos < value.length && value[pos] !== ";") throw multipartError();
        } else {
            const start = pos;
            while (pos < value.length && value[pos] !== ";") ++pos;
            parameter = value.slice(start, pos).trim();
        }
        if (!parameters.has(name)) parameters.set(name, parameter);
    }
    return { essence, parameters };
};
const findMultipartBytes = (bytes, needle, start) => {
    const last = bytes.length - needle.length;
    while (start <= last) {
        start = bytes.indexOf(needle[0], start);
        if (start < 0 || start > last) return -1;
        let i = 1;
        while (i < needle.length && bytes[start + i] === needle[i]) ++i;
        if (i === needle.length) return start;
        ++start;
    }
    return -1;
};
const decodeMultipart = (bytes, boundary) => {
    if (!boundary || boundary.length > 70 || !/^[0-9A-Za-z'()+_,.\/:=? -]+$/.test(boundary) || boundary.endsWith(" ")) throw multipartError();
    const marker = utf8Encode("--" + boundary);
    const separator = utf8Encode("\r\n--" + boundary);
    const headerEnd = utf8Encode("\r\n\r\n");
    const delimiter = pos => {
        let end = pos + marker.length;
        const final = bytes[end] === 45 && bytes[end + 1] === 45;
        if (final) end += 2;
        while (bytes[end] === 32 || bytes[end] === 9) ++end;
        if (final && end === bytes.length) return { end, final };
        if (bytes[end] !== 13 || bytes[end + 1] !== 10) return null;
        return { end: end + 2, final };
    };
    const next = start => {
        for (;;) {
            const pos = findMultipartBytes(bytes, separator, start);
            if (pos < 0) throw multipartError();
            const line = delimiter(pos + 2);
            if (line) return { pos, ...line };
            start = pos + 2;
        }
    };
    let line = findMultipartBytes(bytes, marker, 0) === 0 ? delimiter(0) : null;
    if (!line) line = next(0);
    const data = new FormData();
    while (!line.final) {
        const end = findMultipartBytes(bytes, headerEnd, line.end);
        if (end < 0 || end - line.end > 65536) throw multipartError();
        const headers = new Map();
        for (const header of utf8Decode(bytes.subarray(line.end, end)).split("\r\n")) {
            const colon = header.indexOf(":");
            if (colon <= 0 || !/^[!#$%&'*+.^_`|~0-9A-Za-z-]+$/.test(header.slice(0, colon)) || /[\r\n\0]/.test(header)) throw multipartError();
            const key = header.slice(0, colon).toLowerCase();
            if (headers.has(key)) throw multipartError();
            headers.set(key, header.slice(colon + 1).trim());
        }
        const disposition = dispositionParameters(headers.get("content-disposition") || "");
        if (disposition.essence !== "form-data" || !disposition.parameters.has("name")) throw multipartError();
        const start = end + 4;
        line = next(start);
        const payload = bytes.subarray(start, line.pos);
        const name = disposition.parameters.get("name");
        if (disposition.parameters.has("filename")) {
            const file = new File([payload], disposition.parameters.get("filename"), { type: headers.has("content-type") ? headers.get("content-type") : "text/plain" });
            formState(data).list.push([name, file]);
        } else {
            formState(data).list.push([name, decodeFormUtf8(payload)]);
        }
    }
    return data;
};
const decodeFormUtf8 = bytes => (bytes[0] === 239 && bytes[1] === 187 && bytes[2] === 191 ? "\uFEFF" : "") + utf8Decode(bytes);
const decodeFormBody = (buffer, type) => {
    const bytes = new Uint8Array(buffer);
    const [essence, ...parameters] = mh.mimeType(type) ?? [];
    if (essence === "multipart/form-data")
        return decodeMultipart(bytes, parameters[parameters.indexOf("boundary") + 1]);
    if (essence !== "application/x-www-form-urlencoded") throw new TypeError("Body is not form data");
    const data = new FormData();
    formState(data).list = parseForm(decodeFormUtf8(bytes));
    return data;
};


let streamLibrary = null;
const webStreams = () => {
    if (!streamLibrary) {
        streamLibrary = {};
        mh.streamLibrary()(AbortController, DOMException, {}, streamLibrary);
        const { ReadableStream, ReadableStreamDefaultReader, ReadableStreamDefaultController, TransformStream } = streamLibrary;
        Object.assign(streamLibrary, transformInterfaces(TransformStream));
        const own = (type, name) => Function.prototype.call.bind(type.prototype[name]);
        Object.assign(streamOperations, {
            cancelReader: own(ReadableStreamDefaultReader, "cancel"),
            tee: own(ReadableStream, "tee"), cancel: own(ReadableStream, "cancel"), pipeThrough: own(ReadableStream, "pipeThrough"),
            enqueue: own(ReadableStreamDefaultController, "enqueue"),
            pullSteps: Object.getOwnPropertySymbols(ReadableStreamDefaultController.prototype).find(symbol => symbol.description === "[[PullSteps]]"),
        });
    }
    return streamLibrary;
};
const streamOperations = {};
const streamInterfaces = ["ReadableStream", "ReadableStreamDefaultReader", "ReadableStreamBYOBReader", "ReadableStreamDefaultController",
    "ReadableByteStreamController", "ReadableStreamBYOBRequest", "WritableStream", "WritableStreamDefaultWriter", "WritableStreamDefaultController",
    "TransformStream", "TransformStreamDefaultController", "ByteLengthQueuingStrategy", "CountQueuingStrategy",
    "TextEncoderStream", "TextDecoderStream", "CompressionStream", "DecompressionStream"];
const isReadableStream = value => streamLibrary !== null && value instanceof streamLibrary.ReadableStream;
const streamUsed = stream => stream._disturbed;
const streamLocked = stream => stream._reader !== undefined;
const lazyStrategy = { __proto__: null, highWaterMark: 0 };
const createStream = source => new (webStreams().ReadableStream)({ __proto__: null, ...source }, lazyStrategy);
const bytesStream = bytes => createStream({
    type: "bytes",
    start(controller) {
        if (bytes.byteLength)
            controller.enqueue(bytes);
        controller.close();
    },
});

const feedCapacity = 65536;
class BodyFeed {
    constructor(pause, stop, finished) {
        this.pause = pause;
        this.stop = stop;
        this.finished = finished;
        this.chunks = [];
        this.bytes = 0;
        this.peak = 0;
        this.state = "open";
        this.error = undefined;
        this.waiting = null;
        this.onError = null;
    }
    push(chunk) {
        if (this.state !== "open")
            return;
        this.chunks.push(chunk);
        this.bytes += chunk.byteLength;
        this.peak = Math.max(this.peak, this.bytes);
        this.advance();
    }
    end() {
        if (this.state === "open") {
            this.state = "ended";
            this.advance();
        }
    }
    fail(error) {
        if (this.state === "failed" || this.state === "ended" && !this.chunks.length)
            return;
        this.state = "failed";
        this.error = error;
        this.chunks = [];
        this.bytes = 0;
        this.waiting = null;
        this.onError?.(error);
    }
    take(callback) {
        this.waiting = callback;
        this.advance();
    }
    advance() {
        const { waiting } = this;
        if (waiting && this.chunks.length) {
            this.waiting = null;
            const chunk = this.chunks.shift();
            this.bytes -= chunk.byteLength;
            if (this.state === "ended" && !this.chunks.length)
                this.finished();
            waiting(chunk);
        } else if (waiting && this.state === "ended") {
            this.waiting = null;
            waiting(null);
        }
        if (this.state === "open")
            this.pause(this.bytes >= feedCapacity && !this.waiting, this.peak);
        else if (this.state === "ended" && !this.chunks.length)
            this.finished();
    }
    cancel() {
        const open = this.state === "open";
        this.state = "failed";
        this.chunks = [];
        this.bytes = 0;
        this.waiting = null;
        if (open)
            this.stop();
        this.finished();
    }
}
const feedStream = feed => createStream({
    type: "bytes",
    start(controller) {
        if (feed.state === "failed")
            controller.error(feed.error);
        feed.onError = error => controller.error(error);
    },
    pull(controller) {
        return new Promise(resolve => feed.take(chunk => {
            if (chunk) {
                controller.enqueue(chunk);
            } else {
                controller.close();
                controller.byobRequest?.respond(0);
            }
            resolve();
        }));
    },
    cancel() { feed.cancel(); },
});
const readStream = (reader, chunk, close, fail) => {
    const stream = reader._ownerReadableStream;
    stream._disturbed = true;
    if (stream._state === "closed")
        close();
    else if (stream._state === "errored")
        fail(stream._storedError);
    else
        stream._readableStreamController[streamOperations.pullSteps]({ _chunkSteps: chunk, _closeSteps: close, _errorSteps: fail });
};
const clonedChunks = stream => {
    const reader = new streamLibrary.ReadableStreamDefaultReader(stream);
    return createStream({
        pull(controller) {
            return new Promise((resolve, reject) => readStream(reader, value => {
                try {
                    resolve(streamOperations.enqueue(controller, cloneStructured(value)));
                } catch (error) {
                    reject(error);
                }
            }, () => resolve(controller.close()), reject));
        },
        cancel: reason => streamOperations.cancelReader(reader, reason),
    });
};
const chunkCollector = (quota, resolve, reject) => {
    const chunks = [];
    let size = 0;
    return {
        add(chunk) {
            size += chunk.byteLength;
            if (size > quota)
                throw domException("CacheStorage quota exceeded", "QuotaExceededError");
            if (size > 0x7fffffff)
                throw new RangeError("The body is too large");
            chunks.push(chunk);
        },
        finish() {
            if (chunks.length === 1 && chunks[0].byteLength === chunks[0].buffer.byteLength) {
                resolve(chunks[0].buffer);
                return;
            }
            let result;
            try {
                result = new Uint8Array(size);
            } catch (error) {
                reject(error);
                return;
            }
            let offset = 0;
            for (const chunk of chunks) {
                result.set(chunk, offset);
                offset += chunk.byteLength;
            }
            resolve(result.buffer);
        },
    };
};
const collectFeed = (feed, quota, resolve, reject) => {
    const collector = chunkCollector(quota, resolve, reject);
    feed.onError = reject;
    const receive = chunk => {
        if (!chunk) {
            collector.finish();
            return;
        }
        try {
            collector.add(chunk);
        } catch (error) {
            feed.cancel();
            reject(error);
            return;
        }
        feed.take(receive);
    };
    feed.take(receive);
};
const collectStream = (stream, quota, resolve, reject) => {
    const reader = new streamLibrary.ReadableStreamDefaultReader(stream);
    const collector = chunkCollector(quota, resolve, reject);
    let reading = false, ready = false;
    const advance = () => {
        if (reading) {
            ready = true;
            return;
        }
        reading = true;
        do {
            ready = false;
            readStream(reader, receive, collector.finish, reject);
        } while (ready);
        reading = false;
    };
    const receive = value => {
        try {
            if (!(value instanceof Uint8Array))
                throw new TypeError("A body stream must contain Uint8Array chunks");
            collector.add(value);
        } catch (error) {
            streamOperations.cancelReader(reader, error).catch(() => {});
            reject(error);
            return;
        }
        advance();
    };
    advance();
};
const bodyStates = sharedState(mh.bodyKey);
const bodyState = holder => {
    const state = bodyStates.get(holder);
    if (!state)
        throw illegalInvocation();
    return state;
};
const createBody = (stream, source = null, feed = null) => ({ stream, source, feed, used: false });
const emptyBody = () => createBody(null);
const bodyMissing = body => body.stream === null && body.source === null && body.feed === null;
const bodyUsed = body => body.stream ? streamUsed(body.stream) : body.used;
const bodyUnusable = body => bodyUsed(body) || body.stream !== null && streamLocked(body.stream);
const bodyFrom = init => {
    if (isReadableStream(init)) {
        if (streamLocked(init) || streamUsed(init))
            throw new TypeError("The stream is locked or was already read.");
        return { body: createBody(init), type: "" };
    }
    const { body, type } = extractBody(init);
    return { body: createBody(null, body === init ? body.slice(0) : body), type };
};
const sourceBytes = source => typeof source === "string" ? utf8Encode(source) : new Uint8Array(source.slice(0));
const bodyStream = body => {
    if (body.stream || bodyMissing(body))
        return body.stream;
    if (body.used) {
        body.stream = bytesStream(new Uint8Array());
        body.stream._disturbed = true;
        new streamLibrary.ReadableStreamDefaultReader(body.stream);
    } else {
        body.stream = body.feed ? feedStream(body.feed) : bytesStream(sourceBytes(body.source));
    }
    body.source = body.feed = null;
    return body.stream;
};
const cloneBody = body => {
    if (!body.stream && !body.feed)
        return createBody(null, body.source);
    const stream = bodyStream(body);
    const [first, second] = streamOperations.tee(stream);
    body.stream = first;
    return createBody(stream._readableStreamController instanceof streamLibrary.ReadableByteStreamController ? second : clonedChunks(second));
};
const collectBody = (body, quota, resolve, reject) => {
    if (body.feed?.state === "failed") {
        reject(body.feed.error);
    } else if (body.stream?._state === "errored") {
        reject(body.stream._storedError);
    } else if (bodyUnusable(body)) {
        reject(new TypeError("The body was already read or is locked."));
    } else if (body.stream) {
        collectStream(body.stream, quota, resolve, reject);
    } else if (body.feed) {
        body.used = true;
        collectFeed(body.feed, quota, resolve, reject);
    } else if (body.source === null) {
        resolve(new ArrayBuffer(0));
    } else {
        body.used = true;
        const { buffer } = sourceBytes(body.source);
        if (buffer.byteLength > quota)
            reject(domException("CacheStorage quota exceeded", "QuotaExceededError"));
        else
            resolve(buffer);
    }
};
const readBody = (body, quota = Infinity) => new Promise((resolve, reject) => collectBody(body, quota, resolve, reject));
const consumeResponse = (response, quota) => new Promise((resolve, reject) => collectBody(bodyState(response), quota, resolve, reject));
const consumeBody = (holder, convert) => new Promise((resolve, reject) => collectBody(bodyState(holder), Infinity, buffer => {
    try {
        resolve(convert(buffer, holder));
    } catch (error) {
        reject(error);
    }
}, reject));
const bodyMixin = {
    get body() { return bodyStream(bodyState(this)); },
    get bodyUsed() { return bodyUsed(bodyState(this)); },
    arrayBuffer() { return consumeBody(this, buffer => buffer); },
    blob() { return consumeBody(this, (buffer, holder) => new Blob([buffer], { type: headersMime(holder.headers) })); },
    bytes() { return consumeBody(this, buffer => new Uint8Array(buffer)); },
    formData() { return consumeBody(this, (buffer, holder) => decodeFormBody(buffer, headersMime(holder.headers))); },
    json() { return consumeBody(this, buffer => JSON.parse(utf8Decode(new Uint8Array(buffer)))); },
    text() { return consumeBody(this, buffer => utf8Decode(new Uint8Array(buffer))); },
};
const dictionary = init => {
    if (init === undefined || init === null)
        return {};
    if (typeof init !== "object" && typeof init !== "function")
        throw new TypeError("The options must be an object.");
    return init;
};
const guardedHeaders = guard => {
    const headers = new Headers();
    headerState(headers).guard = guard;
    return headers;
};
const copyHeaders = (source, guard) => {
    const headers = guardedHeaders(guard);
    headerState(headers).list = headerState(source).list.slice();
    return headers;
};

const responseStates = sharedState(mh.responseKey);
const responseState = response => {
    const state = responseStates.get(response);
    if (!state)
        throw illegalInvocation();
    return state;
};
const createResponse = (state, body = emptyBody()) => {
    const response = Object.create(Response.prototype);
    responseStates.set(response, { type: "default", url: "", redirected: false, status: 200, statusText: "", ...state });
    bodyStates.set(response, body);
    return response;
};
const responseStorage = {
    cacheResponseBytes: consumeResponse,
    isResponse: value => responseStates.has(value),
    restoreResponse: ({ type, url, redirected, status, statusText, headers }, body) => {
        const stored = guardedHeaders("none");
        for (const [name, value] of headers)
            stored.append(name, value);
        headerState(stored).guard = "immutable";
        return createResponse({ type, url, redirected, status, statusText, headers: stored }, createBody(null, body));
    },
};
const initResponse = (response, init, body, type) => {
    init = dictionary(init);
    const headers = init.headers;
    const status = init.status === undefined ? 200 : +init.status & 0xffff;
    const statusText = init.statusText === undefined ? "" : byteString(init.statusText);
    if (status < 200 || status > 599)
        throw new RangeError("The status must be between 200 and 599.");
    if (!/^[\t\x20-\x7e\x80-\xff]*$/.test(statusText))
        throw new TypeError("Invalid status text.");
    const state = { type: "default", url: "", redirected: false, status, statusText, headers: guardedHeaders("response") };
    fillHeaders(state.headers, headers);
    if (!bodyMissing(body)) {
        if ([204, 205, 304].includes(status))
            throw new TypeError("A response with this status cannot have a body.");
        if (type && !state.headers.has("content-type"))
            appendHeader(headerState(state.headers), "Content-Type", type);
    }
    responseStates.set(response, state);
    bodyStates.set(response, body);
};
class Response {
    constructor(body = null, init = undefined) {
        const extracted = body === null ? { body: emptyBody(), type: "" } : bodyFrom(body);
        initResponse(this, init, extracted.body, extracted.type);
    }
    get type() { return responseState(this).type; }
    get url() { return responseState(this).url; }
    get redirected() { return responseState(this).redirected; }
    get status() { return responseState(this).status; }
    get ok() { const { status } = responseState(this); return status >= 200 && status < 300; }
    get statusText() { return responseState(this).statusText; }
    get headers() { return responseState(this).headers; }
    clone() {
        const state = responseState(this), body = bodyState(this);
        if (bodyUnusable(body))
            throw new TypeError("The body was already read or is locked.");
        return createResponse({ ...state, headers: copyHeaders(state.headers, headerState(state.headers).guard) }, cloneBody(body));
    }
    static error() { return createResponse({ type: "error", status: 0, headers: guardedHeaders("immutable") }); }
    static json(data, init = undefined) {
        if (!arguments.length)
            throw new TypeError("The data is required.");
        const text = JSON.stringify(data);
        if (text === undefined)
            throw new TypeError("The data cannot be converted to JSON.");
        const response = Object.create(Response.prototype);
        initResponse(response, init, createBody(null, text), "application/json");
        return response;
    }
    static redirect(url, status = 302) {
        if (!arguments.length)
            throw new TypeError("The address is required.");
        const address = new URL(url, baseAddress()).href;
        status = +status & 0xffff;
        if (![301, 302, 303, 307, 308].includes(status))
            throw new RangeError("The status is not a redirect status.");
        const headers = guardedHeaders("immutable");
        appendHeader(headerState(headers), "Location", address);
        return createResponse({ status, headers });
    }
}
mixin(Response.prototype, bodyMixin);
Object.defineProperty(Response.prototype, Symbol.toStringTag, { value: "Response", configurable: true });

const requestStates = sharedState(mh.requestKey);
const fetchState = request => {
    const state = requestStates.get(request);
    if (!state)
        throw illegalInvocation();
    return state;
};
const normalizedMethod = method => {
    method = byteString(method);
    if (!headerToken.test(method) || forbiddenMethod(method))
        throw new TypeError(`'${method}' is not an allowed HTTP method.`);
    return /^(delete|get|head|options|post|put)$/i.test(method) ? method.toUpperCase() : method;
};
const requestOption = (init, name, values, fallback) => {
    const given = init[name];
    if (given === undefined)
        return fallback;
    const value = `${given}`;
    if (!values.includes(value))
        throw new TypeError(`'${value}' is not a valid value of ${name}.`);
    return value;
};
const requestReferrer = value => {
    value = usvString(value);
    if (value === "")
        return "";
    const referrer = new URL(value, baseAddress());
    return referrer.href === "about:client" || referrer.origin !== new URL(baseAddress()).origin && referrer.origin !== global.origin ? "about:client" : referrer.href;
};
const initRequest = (request, input, init) => {
    init = dictionary(init);
    const source = requestStates.get(input);
    let state;
    if (source) {
        state = { ...source };
    } else {
        const url = new URL(input, baseAddress());
        if (url.username || url.password)
            throw new TypeError("The address of a request cannot include credentials.");
        state = { url: url.href, method: "GET", mode: "cors", credentials: "same-origin", cache: "default", redirect: "follow", referrer: "about:client",
            referrerPolicy: "", integrity: "", keepalive: false, signal: null, blob: url.protocol === "blob:" ? mh.captureBlobUrl(url.href) : undefined };
    }
    if (init.window !== undefined && init.window !== null)
        throw new TypeError("The window of a request can only be null.");
    const given = init.body;
    if (init.referrer !== undefined)
        state.referrer = requestReferrer(init.referrer);
    state.referrerPolicy = requestOption(init, "referrerPolicy", ["", "no-referrer", "no-referrer-when-downgrade", "same-origin", "origin", "strict-origin",
        "origin-when-cross-origin", "strict-origin-when-cross-origin", "unsafe-url"], state.referrerPolicy);
    const mode = requestOption(init, "mode", ["navigate", "same-origin", "no-cors", "cors"], state.mode);
    if (mode === "navigate")
        throw new TypeError("A request cannot be constructed with the navigate mode.");
    state.mode = mode;
    state.credentials = requestOption(init, "credentials", ["omit", "same-origin", "include"], state.credentials);
    state.cache = requestOption(init, "cache", ["default", "no-store", "reload", "no-cache", "force-cache", "only-if-cached"], state.cache);
    state.redirect = requestOption(init, "redirect", ["follow", "error", "manual"], state.redirect);
    requestOption(init, "duplex", ["half"], "half");
    requestOption(init, "priority", ["high", "low", "auto"], "auto");
    if (init.integrity !== undefined)
        state.integrity = `${init.integrity}`;
    if (init.keepalive !== undefined)
        state.keepalive = !!init.keepalive;
    if (state.cache === "only-if-cached" && state.mode !== "same-origin")
        throw new TypeError("The only-if-cached mode requires the same-origin mode.");
    if (init.method !== undefined)
        state.method = normalizedMethod(init.method);
    const signal = init.signal === undefined ? source?.signal : init.signal;
    state.signal = signal ? AbortSignal.any([signal]) : createAbortSignal();
    if (state.mode === "no-cors" && !/^(GET|HEAD|POST)$/.test(state.method))
        throw new TypeError(`'${state.method}' is not allowed in the no-cors mode.`);
    const guard = state.mode === "no-cors" ? "request-no-cors" : "request";
    if (init.headers === undefined && source) {
        state.headers = guardedHeaders(guard);
        for (const { name, value } of headerState(source.headers).list)
            state.headers.append(name, value);
    } else {
        state.headers = guardedHeaders(guard);
        fillHeaders(state.headers, init.headers);
    }
    const sourceBody = source ? bodyState(input) : emptyBody();
    const supplied = given !== undefined && given !== null;
    if ((supplied || given === undefined && !bodyMissing(sourceBody)) && /^(GET|HEAD)$/.test(state.method))
        throw new TypeError("A request with the method GET or HEAD cannot have a body.");
    let body = emptyBody();
    if (supplied) {
        if (isReadableStream(given)) {
            if (state.keepalive)
                throw new TypeError("A keepalive request cannot have a stream body.");
            if (init.duplex === undefined)
                throw new TypeError("A stream body requires the duplex option.");
            if (state.mode !== "same-origin" && state.mode !== "cors")
                throw new TypeError("A stream body requires the same-origin or the cors mode.");
        }
        const extracted = bodyFrom(given);
        body = extracted.body;
        if (extracted.type && !state.headers.has("content-type"))
            state.headers.append("Content-Type", extracted.type);
    } else if (given === undefined && !bodyMissing(sourceBody)) {
        if (bodyUnusable(sourceBody))
            throw new TypeError("The body of the request was already read or is locked.");
        body = sourceBody.stream ? createBody(streamOperations.pipeThrough(sourceBody.stream, new streamLibrary.TransformStream()))
            : createBody(null, sourceBody.source, sourceBody.feed);
        sourceBody.used = true;
    }
    requestStates.set(request, state);
    bodyStates.set(request, body);
};
class Request {
    constructor(input, init = undefined) {
        if (!arguments.length)
            throw new TypeError("The address of the request is required.");
        initRequest(this, input, init);
    }
    get method() { return fetchState(this).method; }
    get url() { return fetchState(this).url; }
    get headers() { return fetchState(this).headers; }
    get destination() { fetchState(this); return ""; }
    get referrer() { return fetchState(this).referrer; }
    get referrerPolicy() { return fetchState(this).referrerPolicy; }
    get mode() { return fetchState(this).mode; }
    get credentials() { return fetchState(this).credentials; }
    get cache() { return fetchState(this).cache; }
    get redirect() { return fetchState(this).redirect; }
    get integrity() { return fetchState(this).integrity; }
    get keepalive() { return fetchState(this).keepalive; }
    get isReloadNavigation() { fetchState(this); return false; }
    get isHistoryNavigation() { fetchState(this); return false; }
    get signal() { return fetchState(this).signal; }
    get duplex() { fetchState(this); return "half"; }
    clone() {
        const state = fetchState(this), body = bodyState(this);
        if (bodyUnusable(body))
            throw new TypeError("The body was already read or is locked.");
        const request = Object.create(Request.prototype);
        requestStates.set(request, { ...state, headers: copyHeaders(state.headers, headerState(state.headers).guard), signal: AbortSignal.any([state.signal]) });
        bodyStates.set(request, cloneBody(body));
        return request;
    }
}
mixin(Request.prototype, bodyMixin);
Object.defineProperty(Request.prototype, Symbol.toStringTag, { value: "Request", configurable: true });

const keepaliveQuota = 65536;
let keepaliveBytes = 0;
const responseTypes = ["basic", "cors", "opaque", "opaqueredirect"];
const networkActivity = new Set();
const fetchResource = (input, init, destination, lastEventId) => new Promise((resolve, reject) => {
    const request = new Request(input, init);
    const { url, method, headers, mode, credentials, cache, redirect, referrer, referrerPolicy, integrity, keepalive, signal, blob } = fetchState(request);
    if (signal.aborted) {
        reject(signal.reason);
        const { stream } = bodyState(request);
        if (stream)
            streamOperations.cancel(stream, signal.reason).catch(() => {});
        return;
    }
    let id = 0, settled = false, ended = false, feed = null, kept = 0;
    const cleanup = () => {
        keepaliveBytes -= kept;
        kept = 0;
        networkActivity.delete(cancel);
        unfollowAbort(signal, abort);
    };
    const stop = () => {
        if (ended) return;
        ended = true;
        cleanup();
        if (id) mh.abort(id);
    };
    const fail = error => {
        if (!settled) reject(error);
        settled = true;
        stop();
    };
    const cancel = () => {
        const error = new TypeError("Failed to fetch");
        feed?.fail(error);
        fail(error);
    };
    const abort = () => {
        if (ended && !feed) return;
        feed?.fail(signal.reason);
        fail(signal.reason);
    };
    const settle = response => {
        if (!integrity) {
            settled = true;
            resolve(response);
            return;
        }
        if (response.type === "opaque" || response.type === "opaqueredirect") {
            fail(new TypeError("The integrity of an opaque response cannot be checked."));
            return;
        }
        readBody(bodyState(response)).then(buffer => {
            if (!mh.matchesIntegrity(integrity, buffer))
                throw new TypeError("The response does not match its integrity metadata.");
            settled = true;
            resolve(createResponse({ ...responseState(response) }, createBody(null, buffer)));
        }).catch(fail);
    };
    const callback = (event, status, headerText, address, buffer, type, redirected, statusText) => {
        if (ended) return;
        if (event === 0) {
            const opaque = type === 2 || type === 3;
            const response = createResponse({ type: responseTypes[type], status: opaque ? 0 : status, statusText: opaque ? "" : statusText,
                headers: parseHeaders(opaque ? "" : headerText), url: type === 3 ? url.split("#", 1)[0] : address.split("#", 1)[0], redirected: !opaque && redirected });
            headerState(response.headers).guard = "immutable";
            if (!opaque && method !== "HEAD" && ![101, 103, 204, 205, 304].includes(status)) {
                feed = new BodyFeed((paused, peak) => { if (id && !ended) mh.requestPause(id, paused, peak); }, () => Promise.resolve().then(stop), cleanup);
                bodyState(response).feed = feed;
            }
            settle(response);
        } else if (event === 1) {
            feed?.push(new Uint8Array(buffer));
        } else {
            const error = status ? new TypeError(settled ? "Failed to fetch response body" : "Failed to fetch") : undefined;
            if (error) {
                feed?.fail(error);
                fail(error);
                return;
            }
            ended = true;
            if (feed) feed.end();
            else cleanup();
        }
    };
    followAbort(signal, abort);
    const start = body => {
        if (ended) return;
        const options = { __proto__: null, mode, credentials, cache, redirect, destination, referrer: referrer === "about:client" ? undefined : referrer, referrerPolicy: referrerPolicy || undefined, streamedBody: !!bodyState(request).stream, keepalive };
        const state = headerState(headers), sent = new Map();
        for (const { name, key } of state.list)
            sent.set(key, sent.get(key) ?? [name, combinedHeader(state, key)]);
        const list = Array.from(sent.values()).flat();
        kept = keepalive && body !== null ? typeof body === "string" ? utf8Encode(body).byteLength : body.byteLength : 0;
        if (keepaliveBytes + kept > keepaliveQuota) {
            kept = 0;
            fail(new TypeError("The keepalive requests exceed their size limit."));
            return;
        }
        keepaliveBytes += kept;
        try {
            id = mh.request(method, url, list, body, callback, options, true, blob, false, false, lastEventId);
            if (id && !ended && !keepalive) networkActivity.add(cancel);
            if (!id && !ended) fail(new TypeError("Failed to start request"));
        } catch (error) {
            fail(error);
        }
    };
    const body = bodyState(request);
    if (body.stream)
        readBody(body).then(start, fail);
    else
        start(body.source);
});
const fetch = (input, init = undefined) => fetchResource(input, init, "");
const fetchEventStream = (input, init, lastEventId) => fetchResource(input, init, "", lastEventId);
const serializeMessage = (data, open) => {
    if (blobState.has(data))
        return open ? blobBuffer(data) : blobData(data).size;
    if (mh.isBuffer(data))
        return open ? new Uint8Array(data) : data.byteLength;
    if (ArrayBuffer.isView(data))
        return open ? new Uint8Array(data.buffer, data.byteOffset, data.byteLength) : data.byteLength;
    const text = String(data).toWellFormed();
    return open ? text : utf8Encode(text).length;
};
)js"
