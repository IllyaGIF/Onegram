R"js(
const cloneConstructors = {
    Error, EvalError, RangeError, ReferenceError, SyntaxError, TypeError, URIError,
    Int8Array, Uint8Array, Uint8ClampedArray, Int16Array, Uint16Array, Int32Array, Uint32Array, Float32Array, Float64Array, BigInt64Array, BigUint64Array,
};
const platformInterfaces = new Map();
const isPlatformTag = name => {
    let known = platformInterfaces.get(name);
    if (known === undefined) {
        const type = Object.getOwnPropertyDescriptor(global, name)?.value;
        known = / Iterator$|^(Async)?Generator$/.test(name) || (typeof type === "function" && !!type.prototype && Object.hasOwn(type.prototype, Symbol.toStringTag));
        platformInterfaces.set(name, known);
    }
    return known;
};

const describePlatform = source => {
    const key = cryptoKeys?.describe(source);
    if (key)
        return ["CryptoKey", ...key];
    if (source instanceof QuotaExceededError)
        return ["QuotaExceededError", source.message, source.quota, source.requested, String(source.stack)];
    if (source instanceof DOMException)
        return ["DOMException", source.message, source.name, String(source.stack)];
    if (imageDataState.has(source)) {
        const { data, width, height } = imageDataState.get(source);
        return ["ImageData", data, width, height];
    }
    return windowPlatform?.describe(source) ?? null;
};
const revivePlatform = ([type, ...values]) => {
    if (type === "CryptoKey") {
        if (!cryptoKeys)
            throw new DOMException("A CryptoKey is only available in a secure context.", "DataCloneError");
        return cryptoKeys.revive(...values);
    }
    if (type === "ImageData")
        return new ImageData(...values);
    if (type !== "QuotaExceededError" && type !== "DOMException") {
        if (!windowPlatform)
            throw new DOMException("This object is not available here.", "DataCloneError");
        return windowPlatform.revive(type, values);
    }
    const stack = values.pop();
    const [message, detail, requested] = values;
    const error = type === "DOMException" ? new DOMException(message, detail)
        : new QuotaExceededError(message, { quota: detail ?? undefined, requested: requested ?? undefined });
    Object.defineProperty(error, "stack", { value: stack, writable: true, configurable: true });
    return error;
};

const typedArrayKeys = Object.getPrototypeOf(Uint8Array.prototype).keys;
const bufferLength = Object.getOwnPropertyDescriptor(ArrayBuffer.prototype, "byteLength").get;
const isBuffer = value => {
    try { bufferLength.call(value); return true; } catch { return false; }
};
const cloneStructured = (value, options, Exception = DOMException, packet) => {
    const seen = new Map();
    const transfer = options && options.transfer !== undefined ? Array.from(options.transfer) : [];
    const transferred = new Set();
    const transferredPorts = new Map();
    const fail = () => { throw new Exception("The value could not be cloned.", "DataCloneError"); };
    if (transfer.some(value => value === null || (typeof value !== "object" && typeof value !== "function")))
        throw new TypeError("Only objects can be transferred.");
    for (const buffer of transfer) {
        if (transferred.has(buffer))
            fail();
        if (portState.has(buffer))
            transferredPorts.set(buffer, packet ? {} : new MessagePort(portKey));
        else if (!isBuffer(buffer))
            fail();
        transferred.add(buffer);
    }
    const copyBuffer = source => {
        try {
            if (!source.resizable)
                return ArrayBuffer.prototype.slice.call(source, 0);
            const copy = new ArrayBuffer(source.byteLength, { maxByteLength: source.maxByteLength });
            new Uint8Array(copy).set(new Uint8Array(source));
            return copy;
        } catch {
            return fail();
        }
    };
    const cloneProperties = (source, result) => {
        seen.set(source, result);
        for (const key of Object.keys(source)) {
            if (!Object.hasOwn(source, key))
                continue;
            const entry = clone(source[key]);
            if (key in result)
                Object.defineProperty(result, key, { value: entry, writable: true, enumerable: true, configurable: true });
            else
                result[key] = entry;
        }
        return result;
    };
    const cloneError = source => {
        const constructor = Error.prototype.isPrototypeOf.call(Error, cloneConstructors[source.name]) || cloneConstructors[source.name] === Error
            ? cloneConstructors[source.name] : Error;
        const message = Object.getOwnPropertyDescriptor(source, "message");
        const result = message && "value" in message ? new constructor(`${message.value}`) : new constructor();
        seen.set(source, result);
        const stack = source.stack;
        if (stack !== undefined)
            Object.defineProperty(result, "stack", { value: `${stack}`, writable: true, configurable: true });
        const cause = Object.getOwnPropertyDescriptor(source, "cause");
        if (cause && "value" in cause)
            Object.defineProperty(result, "cause", { value: clone(cause.value), writable: true, configurable: true });
        return result;
    };
    const cloneObject = source => {
        if (transferredPorts.has(source))
            return transferredPorts.get(source);
        if (packet?.replacements?.has(source))
            return packet.replacements.get(source);
        if (packet?.revive?.has(source))
            return revivePlatform(packet.revive.get(source).map(clone));
        const prototype = Object.getPrototypeOf(source);
        if (prototype === null || (prototype === Object.prototype && !Object.hasOwn(source, Symbol.toStringTag)))
            return cloneProperties(source, {});
        if (Array.isArray(source))
            return cloneProperties(source, new Array(source.length));
        if (fileState.has(source) || blobState.has(source)) {
            const file = fileState.has(source) ? [source.name, source.lastModified] : null;
            if (packet?.blobs) {
                const marker = {};
                const data = blobState.get(source);
                packet.blobs.push([marker, data.parts, data.type, file]);
                return marker;
            }
            return file ? new File([source], file[0], { type: source.type, lastModified: file[1] }) : source.slice(0, source.size, source.type);
        }
        const description = describePlatform(source);
        if (description) {
            const values = description.map(clone);
            if (!packet?.platform)
                return revivePlatform(values);
            const marker = {};
            packet.platform.push([marker, values]);
            return marker;
        }
        if (ArrayBuffer.isView(source)) {
            const tag = Object.prototype.toString.call(source).slice(8, -1);
            if (tag === "DataView") {
                let offset, length;
                try { offset = source.byteOffset; length = source.byteLength; } catch { fail(); }
                const buffer = clone(source.buffer);
                if (!packet?.views)
                    return new DataView(buffer, offset, length);
                const marker = {};
                packet.views.push([marker, buffer, offset, length]);
                return marker;
            }
            try { typedArrayKeys.call(source); } catch { fail(); }
            return new cloneConstructors[tag](clone(source.buffer), source.byteOffset, source.length);
        }
        const tag = Object.prototype.toString.call(source).slice(8, -1);
        try {
            switch (tag) {
            case "Boolean": return Object(Boolean.prototype.valueOf.call(source));
            case "Number": return Object(Number.prototype.valueOf.call(source));
            case "String": return Object(String.prototype.valueOf.call(source));
            case "BigInt": return Object(BigInt.prototype.valueOf.call(source));
            case "Symbol": return fail();
            case "Date": return new Date(Date.prototype.getTime.call(source));
            case "RegExp": return new RegExp(source.source, source.flags);
            }
        } catch (error) {
            if (error instanceof Exception)
                throw error;
        }
        if (tag === "ArrayBuffer" && isBuffer(source))
            return copyBuffer(source);
        let entries = null;
        if (tag === "Map") {
            try { entries = Array.from(Map.prototype.entries.call(source)); } catch { }
            if (entries) {
                const result = new Map();
                seen.set(source, result);
                for (const [key, entry] of entries)
                    result.set(clone(key), clone(entry));
                return result;
            }
        }
        if (tag === "Set") {
            try { entries = Array.from(Set.prototype.values.call(source)); } catch { }
            if (entries) {
                const result = new Set();
                seen.set(source, result);
                for (const entry of entries)
                    result.add(clone(entry));
                return result;
            }
        }
        if (tag === "Error")
            return cloneError(source);
        if (source instanceof EventTarget || (tag !== "Object" && tag !== "Arguments" && isPlatformTag(tag)))
            return fail();
        return cloneProperties(source, {});
    };
    const clone = source => {
        if (typeof source === "function" || typeof source === "symbol")
            return fail();
        if (source === null || typeof source !== "object")
            return source;
        const known = seen.get(source);
        if (known !== undefined)
            return known;
        const result = cloneObject(source);
        seen.set(source, result);
        return result;
    };
    const result = clone(value);
    for (const buffer of transfer) {
        if (portState.has(buffer)) {
            if (portState.get(buffer).detached)
                fail();
            continue;
        }
        if (!mh.detachBuffer(buffer, false))
            fail();
    }
    const commit = () => {
        for (let index = 0; index < transfer.length; ++index) {
            const value = transfer[index];
            if (transferredPorts.has(value)) {
                const state = portState.get(value);
                detachPort(value, state);
                if (!packet)
                    attachPort(transferredPorts.get(value), state);
            } else {
                mh.detachBuffer(value);
            }
        }
    };
    if (!packet) {
        commit();
        return result;
    }
    return { result, transferredPorts, commit };
};
const preparePortMessage = (message, transfer, Exception) => {
    const blobs = [], views = [], platform = [];
    const { result, transferredPorts, commit } = cloneStructured(message, { transfer }, Exception, { blobs, views, platform });
    const placeholders = [];
    const endpoints = [];
    for (const [port, placeholder] of transferredPorts) {
        placeholders.push(placeholder);
        endpoints.push(portState.get(port));
    }
    return { graph: [result, placeholders, blobs, views, platform], endpoints, commit };
};
const unpackPortMessage = (graph, endpoints) => {
    const [data, placeholders, blobs, views, platform] = graph;
    if (!endpoints.length && !blobs.length && !views.length && !platform.length)
        return { data, ports: [] };
    const replacements = new Map();
    for (const [marker, parts, type, file] of blobs)
        replacements.set(marker, file ? new File(parts, file[0], { type, lastModified: file[1] }) : new Blob(parts, { type }));
    for (const [marker, buffer, offset, length] of views) {
        replacements.set(buffer, buffer);
        replacements.set(marker, new DataView(buffer, offset, length));
    }
    const ports = [];
    for (let index = 0; index < endpoints.length; ++index) {
        const port = new MessagePort(portKey);
        attachPort(port, endpoints[index]);
        ports.push(port);
        replacements.set(placeholders[index], port);
    }
    const result = cloneStructured(data, undefined, DOMException, { replacements, revive: new Map(platform) });
    return { data: result.result, ports };
};
const postToPort = MessagePort.prototype.postMessage;
const closePort = MessagePort.prototype.close;
const createPortRelay = (firstId, send) => {
    const relays = new Map();
    let nextId = firstId;
    const connect = (id, endpoint) => {
        const relay = new MessagePort(portKey);
        attachPort(relay, endpoint);
        relays.set(id, relay);
        setHandler(relay, "message", ({ data, ports }) => {
            const packet = preparePortMessage(data, ports, DOMException);
            const departing = reserve(ports.length);
            packet.commit();
            send([id, packet.graph, departing]);
            depart(departing, packet.endpoints);
        });
        endpoint.active = true;
        schedulePort(relay, endpoint);
    };
    const reserve = count => Array.from({ length: count }, () => (nextId += 2) - 2);
    const depart = (ids, endpoints) => ids.forEach((id, index) => connect(id, endpoints[index]));
    const arrivals = ids => ids.map(id => {
        const { port1, port2 } = new MessageChannel();
        const states = [port1, port2].map(port => {
            const state = portState.get(port);
            detachPort(port, state);
            return state;
        });
        connect(id, states[0]);
        return states[1];
    });
    return {
        reserve,
        depart,
        arrivals,
        deliver([id, graph, ids]) {
            const relay = relays.get(id);
            if (!relay)
                return;
            const { data, ports } = unpackPortMessage(graph, arrivals(ids));
            postToPort.call(relay, data, ports);
        },
        close() {
            for (const relay of relays.values())
                closePort.call(relay);
            relays.clear();
        },
    };
};
)js"
