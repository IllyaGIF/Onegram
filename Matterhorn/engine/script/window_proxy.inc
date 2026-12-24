R"MH_PROXY(
((mh) => {
"use strict";
delete globalThis.mh;
const frameWindows = new Map();
const releasedWindows = new FinalizationRegistry(id => {
    if (!frameWindows.get(id)?.deref()) frameWindows.delete(id);
});
const frameSecurityError = () => new DOMException("Access to this window is restricted by its origin.", "SecurityError");
const iframeWindow = id => {
    const existing = frameWindows.get(id)?.deref();
    if (existing) return existing;
    const activeWindow = () => mh.frameWindow(id);
    const postMessage = (...args) => mh.proxyPostMessage(id, ...args);
    const accessibleWindow = () => {
        const current = activeWindow();
        if (!current)
            throw frameSecurityError();
        return current;
    };
    const navigate = (value, replace) => {
        if (!mh.frameNavigate(id, String(value), replace))
            throw frameSecurityError();
    };
    const fallbackKeys = ["then", Symbol.toStringTag, Symbol.hasInstance, Symbol.isConcatSpreadable];
    const readonly = value => ({ configurable: true, enumerable: false, writable: false, value });
    const inaccessible = () => { throw frameSecurityError(); };
    const replaceLocation = value => navigate(value, true);
    const setLocation = value => navigate(value, false);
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
    const windowAction = action => () => mh.windowAction(id, action);
    const related = key => {
        const ids = mh.frameRelations(id);
        const namedWindow = frame => iframeWindow(frame);
        if (key === "parent")
            return ids && ids[0] !== id ? namedWindow(ids[0]) : window;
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
            const child = ids && ids[Number(key) + 1];
            if (child !== undefined && child !== null)
                return iframeWindow(child);
        }
        return undefined;
    };
    const crossKeys = ["window", "self", "frames", "closed", "postMessage", "parent", "top", "length", "opener", "blur", "focus", "close", "location"];
    const crossMethods = new Map([["postMessage", postMessage], ["focus", windowAction(1)], ["blur", windowAction(2)], ["close", windowAction(0)]]);
    const readCrossWindow = key => {
        if (key === "window" || key === "self" || key === "frames") return window;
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
                descriptor = { configurable: true, enumerable: false, get: () => readCrossWindow(key),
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
    const window = mh.createWindowProxy({}, {
        get(target, key) {
            if (key === "window" || key === "self" || key === "frames")
                return window;
            if (key === "closed")
                return mh.windowClosed(id);
            if (key === "postMessage")
                return postMessage;
            if (crossMethods.has(key))
                return crossMethods.get(key);
            const current = activeWindow();
            if (current) {
                const value = Reflect.get(current, key);
                return value === current ? window : value;
            }
            const descriptor = crossDescriptor(key, true);
            return descriptor.get ? descriptor.get() : descriptor.value;
        },
        set(target, key, value) {
            const current = activeWindow();
            if (!current) {
                if (key !== "location")
                    return inaccessible();
                setLocation(value);
                return true;
            }
            return Reflect.set(current, key, value);
        },
        has(target, key) {
            const current = activeWindow();
            return current ? Reflect.has(current, key) : !!crossDescriptor(key, false);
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
            const ids = mh.frameRelations(id);
            const keys = ids ? ids.slice(1).map((_, index) => String(index)) : [];
            return keys.concat(crossKeys, fallbackKeys);
        },
        getOwnPropertyDescriptor(target, key) {
            const current = activeWindow();
            if (!current)
                return crossDescriptor(key, true);
            const descriptor = Reflect.getOwnPropertyDescriptor(current, key);
            if (!descriptor)
                return undefined;
            if (descriptor.value === current)
                descriptor.value = window;
            return descriptor;
        },
        defineProperty(target, key, descriptor) {
            const current = accessibleWindow();
            return !indexed(key) && Reflect.defineProperty(current, key, descriptor);
        },
        deleteProperty(target, key) {
            return Reflect.deleteProperty(accessibleWindow(), key);
        }
    });
    frameWindows.set(id, new WeakRef(window));
    releasedWindows.register(window, id);
    return window;
};
return iframeWindow;
})(globalThis.mh)
)MH_PROXY"
