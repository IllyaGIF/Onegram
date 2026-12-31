R"MH_PROXY(
((mh) => {
"use strict";
delete globalThis.mh;
const secureRealm = () => {
    const functions = [() => {}, function* () {}, async () => {}, async function* () {}];
    for (const sample of functions)
        delete Object.getPrototypeOf(sample).constructor;
    delete Error.prepareStackTrace;
    delete Error.stackTraceLimit;
    delete Array.fromAsync;
    const iterator = [].values();
    const pending = [globalThis, ...functions, iterator, "".matchAll(/a/g), ""[Symbol.iterator](), new Map().entries(), new Set().values(),
        iterator.map?.(value => value), new Error(), Promise.prototype, Object(true), Object(0n)];
    const kept = new Set(["Array", "DOMException", "Error", "FinalizationRegistry", "InternalError", "Map", "Number", "Object", "Proxy", "RangeError",
        "ReferenceError", "Reflect", "RegExp", "Set", "String", "Symbol", "SyntaxError", "TypeError", "WeakMap", "WeakRef", "globalThis"]);
    for (const key of Reflect.ownKeys(globalThis)) {
        if (!kept.has(key))
            Reflect.deleteProperty(globalThis, key);
    }
    const seen = new Set();
    while (pending.length) {
        const value = pending.pop();
        if (value === null || typeof value !== "object" && typeof value !== "function" || seen.has(value))
            continue;
        seen.add(value);
        pending.push(Object.getPrototypeOf(value));
        for (const key of Reflect.ownKeys(value)) {
            const descriptor = Reflect.getOwnPropertyDescriptor(value, key);
            pending.push(descriptor.value, descriptor.get, descriptor.set);
            if (value === globalThis)
                Object.defineProperty(value, key, "value" in descriptor ? { configurable: false, writable: false } : { configurable: false });
        }
        if (value !== globalThis)
            Object.freeze(value);
    }
};
secureRealm();
const frameWindows = new Map();
const windowTargets = new WeakMap();
const releasedWindows = new FinalizationRegistry(id => {
    if (!frameWindows.get(id)?.deref()) frameWindows.delete(id);
});
const iframeWindow = id => mh.keepsWindows() ? mh.windowProxy(id, true) : proxiedWindow(id);
const foreignView = id => {
    const postMessage = Object.freeze((...args) => mh.proxyPostMessage(id, ...args));
    const navigate = (value, replace) => {
        if (!mh.frameNavigate(id, String(value), replace))
            mh.refuseAccess();
    };
    const fallbackKeys = Object.freeze(["then", Symbol.toStringTag, Symbol.hasInstance, Symbol.isConcatSpreadable]);
    const readonly = value => ({ configurable: true, enumerable: false, writable: false, value });
    const inaccessible = () => mh.refuseAccess();
    const replaceLocation = Object.freeze(value => navigate(value, true));
    const setLocation = Object.freeze(value => navigate(value, false));
    const locationProperties = new Map([
        ["replace", readonly(replaceLocation)],
        ["href", { configurable: true, enumerable: false, get: undefined, set: setLocation }],
    ]);
    const crossLocation = new Proxy(Object.create(null), {
        get(target, key) {
            const descriptor = locationProperties.get(key);
            if (descriptor && "value" in descriptor)
                return descriptor.value;
            if (fallbackKeys.includes(key))
                return undefined;
            return inaccessible();
        },
        set(target, key, value) {
            if (key !== "href")
                return inaccessible();
            setLocation(value);
            return true;
        },
        has(target, key) {
            return locationProperties.has(key) || inaccessible();
        },
        getOwnPropertyDescriptor(target, key) {
            return locationProperties.get(key) ?? (fallbackKeys.includes(key) ? readonly(undefined) : inaccessible());
        },
        ownKeys() { return [...locationProperties.keys(), ...fallbackKeys]; },
        defineProperty: inaccessible,
        deleteProperty: inaccessible,
        setPrototypeOf: inaccessible,
        preventExtensions: inaccessible,
    });
    const windowAction = action => Object.freeze(() => mh.windowAction(id, action));
    const related = key => {
        const ids = mh.frameRelations(id);
        const namedWindow = frame => iframeWindow(frame);
        if (key === "parent")
            return ids && ids[0] !== id ? namedWindow(ids[0]) : iframeWindow(id);
        if (key === "top") {
            let top = id;
            let parent = ids?.[0];
            while (parent !== undefined && parent !== top) {
                top = parent;
                parent = mh.frameRelations(top)?.[0];
            }
            return namedWindow(top);
        }
        if (key === "length")
            return ids ? ids.length - 1 : 0;
        if (typeof key === "string" && /^(0|[1-9][0-9]*)$/.test(key)) {
            const index = Number(key) + 1;
            if (ids && index < ids.length)
                return iframeWindow(ids[index]);
        }
        return undefined;
    };
    const crossKeys = Object.freeze(["window", "self", "frames", "closed", "postMessage", "parent", "top", "length", "opener", "blur", "focus", "close", "location"]);
    const crossMethods = new Map([["postMessage", postMessage], ["focus", windowAction(1)], ["blur", windowAction(2)], ["close", windowAction(0)]]);
    const readCrossWindow = key => {
        if (key === "window" || key === "self" || key === "frames") return iframeWindow(id);
        if (key === "closed") return mh.windowClosed(id);
        if (key === "opener") { const opener = mh.windowOpener(id); return opener === null ? null : iframeWindow(opener); }
        if (key === "location") return crossLocation;
        return related(key);
    };
    const namedChild = key => typeof key === "string" ? mh.proxyNamedChild(id, key) : undefined;
    const indexed = key => typeof key === "string" && /^(0|[1-9][0-9]*)$/.test(key) && Number(key) < 0xffffffff;
    const crossDescriptors = new Map();
    const crossDescriptor = (key, includeFallback) => {
        if (crossMethods.has(key))
            return readonly(crossMethods.get(key));
        if (crossKeys.includes(key)) {
            let descriptor = crossDescriptors.get(key);
            if (!descriptor) {
                descriptor = { configurable: true, enumerable: false, get: Object.freeze(() => readCrossWindow(key)),
                    set: key === "location" ? setLocation : undefined };
                crossDescriptors.set(key, descriptor);
            }
            return descriptor;
        }
        if (indexed(key)) {
            const value = related(key);
            if (value !== undefined) return { ...readonly(value), enumerable: true };
            return inaccessible();
        }
        const child = namedChild(key);
        if (child !== undefined) return readonly(child);
        if (includeFallback && fallbackKeys.includes(key)) return readonly(undefined);
        return inaccessible();
    };
    const closedRelation = key => (key === "parent" || key === "top" || key === "opener" && mh.windowOpener(id) === null) && mh.windowClosed(id) && !mh.frameRelations(id);
    const read = key => {
        if (closedRelation(key))
            return null;
        const descriptor = crossDescriptor(key, true);
        return descriptor.get ? descriptor.get() : descriptor.value;
    };
    const write = (key, value) => {
        if (key !== "location")
            return inaccessible();
        setLocation(value);
        return true;
    };
    const indices = () => {
        const found = [], count = related("length");
        for (let index = 0; index < count; ++index)
            found.push(index);
        return found;
    };
    return { postMessage, crossMethods, crossDescriptor, closedRelation, read, write, indices, indexed, names: crossKeys.concat(fallbackKeys) };
};
const proxiedWindow = id => {
    const existing = frameWindows.get(id)?.deref();
    if (existing) return existing;
    const view = foreignView(id);
    let lastWindow = null, lastOrigin = "";
    const activeWindow = () => {
        const current = mh.frameWindow(id);
        if (current) {
            if (lastWindow?.deref() !== current) {
                lastWindow = new WeakRef(current);
                lastOrigin = mh.windowOrigin(id);
            }
            return current;
        }
        const former = mh.windowClosed(id) ? lastWindow?.deref() : undefined;
        return former !== undefined && mh.readsFormerWindow(former, lastOrigin) ? former : undefined;
    };
    const accessibleWindow = () => {
        const current = activeWindow();
        if (!current)
            mh.refuseAccess();
        return current;
    };
    const directKeys = new Set(["window", "self", "frames", "closed", "parent", "top", "opener", ...view.crossMethods.keys()]);
    const readWindow = (current, key) => {
        const value = Reflect.get(current, key);
        return value === current ? window : value;
    };
    const window = mh.createWindowProxy({}, {
        get(target, key) {
            if (!directKeys.has(key)) {
                const current = activeWindow();
                if (current)
                    return readWindow(current, key);
            }
            if (key === "window" || key === "self" || key === "frames")
                return window;
            if (key === "closed")
                return mh.windowClosed(id);
            if (view.crossMethods.has(key))
                return view.crossMethods.get(key);
            const current = view.closedRelation(key) ? undefined : activeWindow();
            return current ? readWindow(current, key) : view.read(key);
        },
        set(target, key, value) {
            const current = activeWindow();
            return current ? Reflect.set(current, key, value) : view.write(key, value);
        },
        has(target, key) {
            const current = activeWindow();
            return current ? Reflect.has(current, key) : !!view.crossDescriptor(key, false);
        },
        getPrototypeOf() {
            const current = activeWindow();
            return current ? Reflect.getPrototypeOf(current) : null;
        },
        setPrototypeOf(target, prototype) {
            return Reflect.getPrototypeOf(accessibleWindow()) === prototype;
        },
        preventExtensions() {
            accessibleWindow();
            return false;
        },
        ownKeys() {
            const current = activeWindow();
            if (current)
                return Reflect.ownKeys(current);
            return view.indices().map(String).concat(view.names);
        },
        getOwnPropertyDescriptor(target, key) {
            const current = activeWindow();
            if (!current)
                return view.crossDescriptor(key, true);
            const descriptor = Reflect.getOwnPropertyDescriptor(current, key);
            if (!descriptor)
                return undefined;
            if (descriptor.value === current)
                descriptor.value = window;
            return descriptor;
        },
        defineProperty(target, key, descriptor) {
            const current = accessibleWindow();
            return !view.indexed(key) && Reflect.defineProperty(current, key, descriptor);
        },
        deleteProperty(target, key) {
            return Reflect.deleteProperty(accessibleWindow(), key);
        }
    });
    frameWindows.set(id, new WeakRef(window));
    windowTargets.set(window, accessibleWindow);
    releasedWindows.register(window, id);
    return window;
};
iframeWindow.target = value => windowTargets.get(value)?.();
const attributes = { readOnly: 1, hidden: 2 };
const views = new WeakMap();
const named = key => typeof key === "number" ? String(key) : key;
iframeWindow.adopt = (window, id) => { views.set(window, foreignView(id)); };
iframeWindow.guard = {
    get: (window, key) => views.get(window).read(named(key)),
    set: (window, key, value) => views.get(window).write(named(key), value),
    attributes(window, key) {
        const descriptor = views.get(window).crossDescriptor(named(key), true);
        return (descriptor.get || descriptor.writable ? 0 : attributes.readOnly) | (descriptor.enumerable ? 0 : attributes.hidden);
    },
    getOwnPropertyDescriptor: (window, key) => views.get(window).crossDescriptor(named(key), true),
    names: window => views.get(window).names,
    indices: window => views.get(window).indices(),
    refuse: () => mh.refuseAccess(),
};
return iframeWindow;
})(globalThis.mh)
)MH_PROXY"
