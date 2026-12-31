#include "script/prelude.h"

namespace mh::script {

const char kPrelude[] = R"js((function (global) {
"use strict";
const mh = global.__mh;
delete global.__mh;
const intrinsicGlobals = new Set(Object.getOwnPropertyNames(global));
let homeWindow = global;
const listenersKey = mh.privateKey("listeners");
const windowListeners = new WeakMap();
const proxyTargets = new WeakSet();
let proxiesListen = false;
const listenThroughProxy = proxy => {
    proxyTargets.add(proxy);
    proxiesListen = true;
};
const listeners = {
    get(target) {
        if (target === global || target === undefined || target === null)
            return windowListeners.get(target);
        const types = target[listenersKey];
        return types === undefined && proxiesListen ? windowListeners.get(target) : types;
    },
    set(target, types) {
        if (target === global || proxiesListen && proxyTargets.has(target))
            windowListeners.set(target, types);
        else
            target[listenersKey] = types;
    },
    delete(target) {
        if (target === global || proxiesListen && proxyTargets.has(target))
            windowListeners.delete(target);
        else if (target[listenersKey] !== undefined)
            target[listenersKey] = undefined;
    },
};
const abortStates = new WeakMap();
const animationStates = new WeakMap();
const animationRetained = new Set();
const refreshAnimationRetention = (animation, dispatched = false) => {
    const state = animationStates.get(animation);
    if (!state) return;
    const info = mh.animation(state.nativeId);
    const map = listeners.get(animation);
    const listening = ["finish", "cancel", "remove"].some(type => map?.get(type)?.some(entry => !entry.removed));
    const active = info && (state.pending || info[20] > (dispatched ? 1 : 0)
        || info[5] === 1 && info[6] && info[4] !== 0 || info[5] === 3 && !info[21]
        || info[19] === 0 && info[7] && info[1]?.isConnected && map?.get("remove")?.some(entry => !entry.removed));
    if (listening && active) animationRetained.add(animation);
    else animationRetained.delete(animation);
};
const passiveByDefault = (target, type) => (type === "touchstart" || type === "touchmove" || type === "wheel" || type === "mousewheel")
    && (target === global || target === homeWindow || target === document || target === document?.body || target === document?.documentElement);
const touchBlockers = new WeakSet();
const refreshTouchBlocking = (target, type) => {
    if (type !== "touchstart" && type !== "touchmove")
        return;
    const map = listeners.get(target);
    const blocking = ["touchstart", "touchmove"].some(name => map?.get(name)?.some(entry =>
        entry.handler ? !passiveByDefault(target, name) : !entry.passive));
    if (blocking === touchBlockers.has(target))
        return;
    if (blocking)
        touchBlockers.add(target);
    else
        touchBlockers.delete(target);
    if (target === global || target === homeWindow)
        mh.touchBlocking(null, blocking);
    else if (target instanceof Node)
        mh.touchBlocking(target, blocking);
};
)js"
#include "script/base_prelude.inc"
R"js(const visibleTarget = target => target === global ? homeWindow : target;
const modifierState = (state, key) => {
    key = `${key}`;
    if (key === "Control") return state.ctrlKey;
    if (key === "Shift") return state.shiftKey;
    if (key === "Alt") return state.altKey;
    if (key === "Meta") return state.metaKey;
    return !!state.modifiers?.[key];
};
const extendedModifiers = ["AltGraph", "CapsLock", "Fn", "FnLock", "Hyper", "NumLock", "ScrollLock", "Super", "Symbol", "SymbolLock"];
const extendedModifierMembers = extendedModifiers.map(key => "modifier" + key);
const extendedModifierInit = init => {
    if (!(init.modifierAltGraph || init.modifierCapsLock || init.modifierFn || init.modifierFnLock || init.modifierHyper
        || init.modifierNumLock || init.modifierScrollLock || init.modifierSuper || init.modifierSymbol || init.modifierSymbolLock))
        return null;
    let modifiers = null;
    for (let index = 0; index < extendedModifiers.length; ++index) {
        if (init[extendedModifierMembers[index]])
            (modifiers ??= {})[extendedModifiers[index]] = true;
    }
    return modifiers;
};
const modifierInit = init => ({
    ctrlKey: !!init.ctrlKey, shiftKey: !!init.shiftKey, altKey: !!init.altKey, metaKey: !!init.metaKey,
    modifiers: extendedModifierInit(init),
});
const handlers = new WeakMap();
const inlineHandlers = new WeakMap();
const windowHandlerNames = new Set(["afterprint", "beforeprint", "beforeunload", "blur", "error", "focus", "hashchange", "languagechange", "load", "message", "messageerror", "offline", "online", "pagehide", "pageshow", "popstate", "rejectionhandled", "resize", "scroll", "storage", "unhandledrejection", "unload"]);
const deviceEventTypes = new Set(["devicemotion", "deviceorientation", "deviceorientationabsolute"]);
const windowHandlerElements = new Map();
const nodeState = new WeakMap();
const shadowState = new WeakMap();
const windowSecureContext = mh.secureContext();
)js"
#include "script/intl_prelude.inc"
R"js(
const state = (node) => {
    let value = nodeState.get(node);
    if (!value) {
        value = {};
        nodeState.set(node, value);
    }
    return value;
};
let reportingError = false;
const reportError = error => {
    if (!reportingError) {
        reportingError = true;
        try {
            const [message, filename, lineno, colno] = mh.errorSite(error);
            const event = trustEvent(new ErrorEvent("error", { cancelable: true, message, filename, lineno, colno, error }));
            if (!dispatch(global, event))
                return;
        } finally {
            reportingError = false;
        }
    }
    mh.log(2, [error]);
};
const legacyEventTypes = new Map([["animationstart", "webkitAnimationStart"], ["animationiteration", "webkitAnimationIteration"],
    ["animationend", "webkitAnimationEnd"], ["transitionend", "webkitTransitionEnd"]]);
const standardEventTypes = new Map(Array.from(legacyEventTypes, ([standard, legacy]) => [legacy, standard]));
let legacyEventsObserved = false;
const eventTypeNumbers = new Map();
const eventTypeNumber = type => {
    let number = eventTypeNumbers.get(type);
    if (number === undefined) {
        if (eventTypeNumbers.size >= 512)
            return 0;
        number = eventTypeNumbers.size + 1;
        eventTypeNumbers.set(type, number);
    }
    return number;
};
const eventNumberBit = number => number === 0 ? 0xffff : 1 << (number - 1 & 15);
const eventTypeBit = type => eventNumberBit(eventTypeNumber(type));
const routeOptions = (type, composed, bubbles) =>
    eventTypeNumber(type) << 3 | (bubbles ? 4 : 0) | (type === "load" ? 0 : 2) | (composed ? 1 : 0);
let listenerChanges = 0;
const announcedEventTypes = [];
const noteListener = (target, type, capture) => {
    ++listenerChanges;
    const number = eventTypeNumber(type);
    const bit = eventNumberBit(number);
    const types = capture ? bit << 16 : bit;
    const phase = capture ? 2 : 1;
    const announced = announcedEventTypes[number] ?? 0;
    let found;
    if (announced & phase)
        found = mh.noteListeners(target, types, number);
    else {
        found = mh.noteListeners(target, types, number, type);
        if (number !== 0)
            announcedEventTypes[number] = announced | phase;
    }
    const standard = standardEventTypes.get(type);
    if (standard !== undefined) {
        legacyEventsObserved = true;
        noteListener(target, standard, capture);
    }
    return found;
};
const refreshListeners = (target, type) => {
    if (!(target instanceof Node)) {
        refreshBroadcastRetention(target);
        refreshAnimationRetention(target);
        refreshAbortRetention(target);
        if (target === global && windowSecureContext && deviceEventTypes.has(type))
            loadDevices().listenersChanged(type);
    }
    refreshTouchBlocking(target, type);
};
const forwardsHandlerToWindow = (target, type) => {
    if (!windowHandlerNames.has(type) || !(target instanceof HTMLElement))
        return false;
    const name = mh.localName(target);
    return (name === "body" || name === "frameset") && mh.isHtml(target);
};
const bindWindowHandler = (element, type) => {
    windowHandlerElements.set(type, element);
    handlers.get(global)?.delete(type);
    registerHandler(global, type);
};
const adoptBodyHandler = type => {
    if (!windowHandlerNames.has(type))
        return;
    const body = document?.body;
    if (body && windowHandlerElements.get(type) !== body && mh.getAttribute(body, "on" + type) !== null)
        bindWindowHandler(body, type);
};
const contentHandlerChanged = (element, attribute, value) => {
    ++listenerChanges;
    const type = attribute.slice(2).toLowerCase();
    if (forwardsHandlerToWindow(element, type)) {
        if (element.ownerDocument !== document)
            return;
        if (value !== null)
            bindWindowHandler(element, type);
        else {
            windowHandlerElements.delete(type);
            handlers.get(global)?.delete(type);
            unregisterHandler(global, type);
        }
        return;
    }
    handlers.get(element)?.delete(type);
    if (value === null)
        unregisterHandler(element, type);
    else if (listeners.get(element)?.has(type))
        registerHandler(element, type);
};
const eventHandlerAttribute = /^on[a-z]/i;

const eventReceiver = target => target === undefined || target === null || target === homeWindow ? global : target;
const foreignReceiver = target => target instanceof Node || target instanceof EventTarget ? undefined
    : mh.foreignRealm(target) ?? mh.windowTarget(target)?.[mh.realmKey];
const isEventReceiver = target => target === global || target instanceof EventTarget;
const prepareHandler = (target, type) => {
    if (target === global)
        adoptBodyHandler(type);
};
const activateEventTarget = (target, event) => {
    if (eventSlot(event).type !== "click" || !("button" in eventSlot(event)) || !(target instanceof Node))
        return undefined;
    const element = target instanceof Element || !event.bubbles ? target : mh.parent(target);
    if (!(element instanceof Element))
        return undefined;
    const outerPageScript = runsInsidePageScript;
    runsInsidePageScript = true;
    try {
        return clickActivation(element, event, false, target);
    } finally {
        runsInsidePageScript = outerPageScript;
    }
};
)js"
#include "script/event_target_prelude.inc"
R"js(const { addEventListener: addListener, removeEventListener: removeListener } = EventTarget.prototype;
const performanceKey = Symbol();
const entryState = new WeakMap();
const entryListState = new WeakMap();
const observerState = new WeakMap();
const performanceObservers = new Set();
const supportedPerformanceTypes = Object.freeze(["mark", "measure", "navigation", "resource"]);
const sortedEntries = (entries) => entries.slice().sort((a, b) => a.startTime - b.startTime);
const matchingEntries = (entries, name, type) => sortedEntries(entries.filter(entry =>
    (name === undefined || entry.name === name) && (type === undefined || entry.entryType === type)));
let performanceTask = 0;
let navigationRecorded = false;
const observerQueueLimit = 4096;
const enqueuePerformanceEntry = (state, entry) => {
    if (state.queue.length < observerQueueLimit)
        state.queue.push(entry);
    else
        ++state.dropped;
};
const schedulePerformanceObservers = () => {
    if (performanceTask)
        return;
    performanceTask = mh.setTimer(() => {
        performanceTask = 0;
        for (const observer of Array.from(performanceObservers)) {
            const state = observerState.get(observer);
            if (!performanceObservers.has(observer) || !state.queue.length)
                continue;
            const entries = state.queue;
            state.queue = [];
            const dropped = state.dropped;
            state.dropped = 0;
            try {
                state.callback.call(observer, new PerformanceObserverEntryList(performanceKey, entries), observer, { droppedEntriesCount: dropped });
            } catch (error) { reportError(error); }
        }
    }, 0, false);
};
const publishPerformanceEntry = (entry) => {
    let queued = false;
    for (const observer of performanceObservers) {
        const state = observerState.get(observer);
        if (state.types.has(entry.entryType)) {
            enqueuePerformanceEntry(state, entry);
            queued = true;
        }
    }
    if (queued)
        schedulePerformanceObservers();
};
class PerformanceObserverEntryList {
    constructor(key, entries) {
        if (key !== performanceKey)
            throw new TypeError("Illegal constructor");
        entryListState.set(this, entries);
    }
    getEntries() { return sortedEntries(entryListState.get(this)); }
    getEntriesByType(type) {
        if (!arguments.length) throw new TypeError("Entry type required");
        return matchingEntries(entryListState.get(this), undefined, String(type));
    }
    getEntriesByName(name, type) {
        if (!arguments.length) throw new TypeError("Entry name required");
        return matchingEntries(entryListState.get(this), String(name), type === undefined ? undefined : String(type));
    }
}
class PerformanceObserver {
    constructor(callback) {
        if (typeof callback !== "function")
            throw new TypeError("Callback must be a function");
        observerState.set(this, { callback, mode: null, types: new Set(), queue: [], dropped: 0 });
    }
    static get supportedEntryTypes() { return supportedPerformanceTypes; }
    observe(options) {
        const state = observerState.get(this);
        if (!state || options == null) throw new TypeError("Observer options required");
        const multiple = options.entryTypes !== undefined;
        const single = options.type !== undefined;
        if (multiple === single || multiple && (options.buffered !== undefined || options.durationThreshold !== undefined))
            throw new TypeError("Specify either entryTypes or type");
        const mode = multiple ? "multiple" : "single";
        if (state.mode && state.mode !== mode)
            throw domException("Observer mode cannot be changed", "InvalidModificationError");
        let types;
        if (multiple) {
            if (options.entryTypes == null || typeof options.entryTypes[Symbol.iterator] !== "function")
                throw new TypeError("entryTypes must be iterable");
            types = Array.from(options.entryTypes, String).filter(type => supportedPerformanceTypes.includes(type));
        } else {
            types = [String(options.type)].filter(type => supportedPerformanceTypes.includes(type));
        }
        state.mode = mode;
        if (!types.length)
            return;
        if (multiple)
            state.types = new Set(types);
        else
            state.types.add(types[0]);
        performanceObservers.add(this);
        if (single && options.buffered) {
            const timeline = performanceState.get(performance);
            for (const entry of matchingEntries([timeline.navigation, ...timeline.entries, ...timeline.resources], undefined, types[0])) {
                if (entry.entryType !== "navigation" || navigationRecorded)
                    enqueuePerformanceEntry(state, entry);
            }
            if (state.queue.length)
                schedulePerformanceObservers();
        }
    }
    disconnect() {
        const state = observerState.get(this);
        performanceObservers.delete(this);
        state.types.clear();
        state.queue = [];
        state.dropped = 0;
    }
    takeRecords() {
        const state = observerState.get(this);
        const entries = state.queue;
        state.queue = [];
        return entries;
    }
}

class PerformanceEntry {
    constructor(key, name, type, start, duration) {
        if (key !== performanceKey)
            throw new TypeError("Illegal constructor");
        entryState.set(this, { name, type, start, duration });
    }
    get name() { return entryState.get(this).name; }
    get entryType() { return entryState.get(this).type; }
    get startTime() { return entryState.get(this).start; }
    get duration() { return entryState.get(this).duration; }
    toJSON() { return { name: this.name, entryType: this.entryType, startTime: this.startTime, duration: this.duration }; }
}
const resourceFields = ["initiatorType", "nextHopProtocol", "workerStart", "redirectStart", "redirectEnd", "fetchStart", "domainLookupStart", "domainLookupEnd", "connectStart", "connectEnd", "secureConnectionStart", "requestStart", "responseStart", "responseEnd", "transferSize", "encodedBodySize", "decodedBodySize"];
class PerformanceResourceTiming extends PerformanceEntry {
    constructor(key, name, type, start, duration, fields = {}) {
        super(key, name, type, start, duration);
        entryState.get(this).resource = fields;
    }
    toJSON() {
        const result = super.toJSON();
        for (const name of resourceFields)
            result[name] = this[name];
        if (windowSecureContext)
            result.serverTiming = this.serverTiming;
        return result;
    }
}
for (const name of resourceFields)
    getter(PerformanceResourceTiming.prototype, name, function () {
        const fields = entryState.get(this).resource;
        return fields[name] ?? (name === "initiatorType" || name === "nextHopProtocol" ? "" : 0);
    });
class PerformanceNavigationTiming extends PerformanceResourceTiming {
    get initiatorType() { return "navigation"; }
    get duration() { return Math.max(0, mh.navigationTiming()[9]); }
    get type() { return ["navigate", "reload", "back_forward"][mh.navigationTiming()[10]]; }
    get redirectCount() { return mh.navigationTiming()[11]; }
    get encodedBodySize() { return mh.navigationTiming()[14]; }
    get decodedBodySize() { return mh.navigationTiming()[15]; }
    get transferSize() { return mh.navigationTiming()[14] + 300; }
    get nextHopProtocol() { return ["", "http/1.1", "h2"][mh.navigationTiming()[16]] ?? ""; }
    toJSON() {
        const result = super.toJSON();
        for (const name of ["type", "redirectCount", ...Object.keys(navigationFields)])
            result[name] = this[name];
        return result;
    }
}
const serverTimingKey = Symbol();
const serverTimingState = new WeakMap();
class PerformanceServerTiming {
    constructor(key, name, duration, description) {
        if (key !== serverTimingKey)
            throw new TypeError("Illegal constructor");
        serverTimingState.set(this, { name, duration, description });
    }
    get name() { return serverTimingBrand(this).name; }
    get duration() { return serverTimingBrand(this).duration; }
    get description() { return serverTimingBrand(this).description; }
    toJSON() {
        const state = serverTimingBrand(this);
        return { name: state.name, duration: state.duration, description: state.description };
    }
}
const serverTimingBrand = value => {
    const state = serverTimingState.get(value);
    if (!state)
        throw illegalInvocation();
    return state;
};
const parseServerTiming = header => {
    const metrics = [];
    const token = /[!#$%&'*+.^_`|~0-9A-Za-z-]+/y;
    const whitespace = /[ \t]*/y;
    let position = 0;
    const skipWhitespace = () => {
        whitespace.lastIndex = position;
        whitespace.exec(header);
        position = whitespace.lastIndex;
    };
    const readToken = () => {
        token.lastIndex = position;
        const match = token.exec(header);
        if (!match)
            return null;
        position = token.lastIndex;
        return match[0];
    };
    const readValue = () => {
        if (header[position] !== "\"")
            return readToken();
        let value = "";
        for (++position; position < header.length; ++position) {
            const character = header[position];
            if (character === "\"") {
                ++position;
                return value;
            }
            if (character === "\\" && position + 1 < header.length)
                ++position;
            value += header[position];
        }
        return null;
    };
    const skipEntry = () => {
        let quoted = false;
        for (; position < header.length; ++position) {
            const character = header[position];
            if (quoted && character === "\\")
                ++position;
            else if (character === "\"")
                quoted = !quoted;
            else if (!quoted && character === ",")
                break;
        }
    };
    while (position < header.length) {
        skipWhitespace();
        const name = readToken();
        if (name === null) {
            skipEntry();
            ++position;
            continue;
        }
        let duration, description;
        skipWhitespace();
        while (header[position] === ";") {
            ++position;
            skipWhitespace();
            const parameter = readToken();
            if (parameter === null)
                break;
            skipWhitespace();
            let value = "";
            if (header[position] === "=") {
                ++position;
                skipWhitespace();
                value = readValue();
                if (value === null)
                    break;
                skipWhitespace();
            }
            const lowered = parameter.toLowerCase();
            if (lowered === "dur" && duration === undefined)
                duration = /^[+-]?(?:\d+\.?\d*|\.\d+)(?:e[+-]?\d+)?$/i.test(value) ? Number(value) : 0;
            else if (lowered === "desc" && description === undefined)
                description = value;
        }
        metrics.push(new PerformanceServerTiming(serverTimingKey, name, duration ?? 0, description ?? ""));
        skipEntry();
        ++position;
    }
    return Object.freeze(metrics);
};
const serverTimingEntries = new WeakMap();
const serverTimingFor = (entry, header) => {
    let metrics = serverTimingEntries.get(entry);
    if (!metrics)
        serverTimingEntries.set(entry, metrics = parseServerTiming(header));
    return metrics;
};
if (windowSecureContext) {
    getter(PerformanceResourceTiming.prototype, "serverTiming", function () {
        const fields = entryState.get(this).resource;
        return serverTimingFor(this, this instanceof PerformanceNavigationTiming ? mh.navigationServerTiming() : fields.serverTiming ?? "");
    });
}
const navigationFields = { fetchStart: 12, requestStart: 13, responseStart: 2, responseEnd: 3, domInteractive: 4, domContentLoadedEventStart: 5, domContentLoadedEventEnd: 6, domComplete: 7, loadEventStart: 8, loadEventEnd: 9 };
for (const [name, index] of Object.entries(navigationFields))
    getter(PerformanceNavigationTiming.prototype, name, () => Math.max(0, mh.navigationTiming()[index]));
class PerformanceMark extends PerformanceEntry {
    constructor(name, options) {
        if (!arguments.length)
            throw new TypeError("A mark name is required.");
        name = `${name}`;
        if (legacyTimingFields.some(([field]) => field === name))
            throw domException("The mark name is reserved for a navigation timestamp.", "SyntaxError");
        const start = options && options.startTime !== undefined ? Number(options.startTime) : mh.now();
        if (!Number.isFinite(start) || start < 0)
            throw new TypeError("Invalid mark start time.");
        super(performanceKey, name, "mark", start, 0);
        this.detail = options && options.detail !== undefined ? global.structuredClone(options.detail) : null;
    }
    toJSON() { return { ...super.toJSON(), detail: this.detail }; }
}
class PerformanceMeasure extends PerformanceEntry {
    toJSON() { return { ...super.toJSON(), detail: this.detail }; }
}
const performanceState = new WeakMap();
const addPerformanceEntry = (entry) => {
    performanceState.get(performance).entries.push(entry);
    publishPerformanceEntry(entry);
};
class Performance extends EventTarget {
    constructor(key) {
        super();
        if (key !== performanceKey)
            throw new TypeError("Illegal constructor");
        performanceState.set(this, { entries: [], latestMarkStart: new Map(), resources: [], resourceLimit: 250, overflow: [], overflowTask: 0,
            navigation: new PerformanceNavigationTiming(performanceKey, mh.href(), "navigation", 0, 0) });
    }
    get timing() { return legacyTiming; }
    get navigation() { return legacyNavigation; }
    now() { return mh.now(); }
    get timeOrigin() { return mh.navigationTiming()[0]; }
    getEntries() {
        const state = performanceState.get(this);
        return sortedEntries([state.navigation, ...state.entries, ...state.resources]);
    }
    getEntriesByType(type) { return matchingEntries(this.getEntries(), undefined, String(type)); }
    getEntriesByName(name, type) { return matchingEntries(this.getEntries(), String(name), type === undefined ? undefined : String(type)); }
    clearMarks(name) {
        const state = performanceState.get(this);
        if (name === undefined)
            state.latestMarkStart.clear();
        else
            state.latestMarkStart.delete(String(name));
        state.entries = state.entries.filter(entry => entry.entryType !== "mark" || name !== undefined && entry.name !== String(name));
    }
    clearMeasures(name) { const state = performanceState.get(this); state.entries = state.entries.filter(entry => entry.entryType !== "measure" || name !== undefined && entry.name !== String(name)); }
    clearResourceTimings() { performanceState.get(this).resources = []; }
    setResourceTimingBufferSize(size) {
        if (!arguments.length) throw new TypeError("Buffer size required");
        performanceState.get(this).resourceLimit = Number(size) >>> 0;
    }
    mark(name, options) {
        if (!arguments.length) throw new TypeError("A mark name is required");
        const entry = new PerformanceMark(name, options);
        performanceState.get(this).latestMarkStart.set(entry.name, entry.startTime);
        addPerformanceEntry(entry);
        return entry;
    }
    measure(name, startOrOptions, endMark) {
        if (!arguments.length) throw new TypeError("A measure name is required");
        let options = null;
        if (startOrOptions === null || typeof startOrOptions === "object" || typeof startOrOptions === "function") {
            const { detail, duration, end, start } = startOrOptions ?? {};
            if (detail !== undefined || duration !== undefined || end !== undefined || start !== undefined)
                options = { detail, duration, end, start };
            startOrOptions = undefined;
        }
        const resolve = (value, fallback) => {
            if (value === undefined)
                return fallback;
            if (typeof value === "number") {
                if (!Number.isFinite(value) || value < 0)
                    throw new TypeError("Invalid measure timestamp.");
                return value;
            }
            const name = String(value);
            if (name === "navigationStart")
                return 0;
            if (Object.hasOwn(navigationFields, name)) {
                const timestamp = mh.navigationTiming()[navigationFields[name]];
                if (timestamp < 0)
                    throw domException("The navigation timestamp is unavailable.", "InvalidAccessError");
                return timestamp;
            }
            const start = performanceState.get(this).latestMarkStart.get(name);
            if (start === undefined)
                throw domException("The named mark does not exist.", "SyntaxError");
            return start;
        };
        if (options && endMark !== undefined)
            throw new TypeError("An end mark cannot be combined with options.");
        if (options && options.start === undefined && options.end === undefined)
            throw new TypeError("A measure needs a start or an end.");
        if (options && options.start !== undefined && options.end !== undefined && options.duration !== undefined)
            throw new TypeError("A measure cannot specify start, end and duration together.");
        let start = resolve(options ? options.start : startOrOptions, 0);
        let end = resolve(options ? options.end : endMark, this.now());
        if (options && options.duration !== undefined) {
            const duration = Number(options.duration);
            if (!Number.isFinite(duration) || duration < 0)
                throw new TypeError("Invalid measure duration.");
            if (options.start !== undefined)
                end = start + duration;
            else
                start = end - duration;
        }
        const entry = new PerformanceMeasure(performanceKey, String(name), "measure", start, end - start);
        entry.detail = options && options.detail !== undefined ? global.structuredClone(options.detail) : null;
        addPerformanceEntry(entry);
        mh.traceMeasure(entry.name, start, end - start);
        return entry;
    }
    toJSON() { return { timeOrigin: this.timeOrigin, timing: this.timing, navigation: this.navigation }; }
}
class PerformanceTiming {
    constructor(key) {
        if (key !== performanceKey)
            throw new TypeError("Illegal constructor");
    }
    toJSON() { return Object.fromEntries(legacyTimingFields.map(([name]) => [name, this[name]])); }
}
const legacyTimingFields = [["navigationStart", 0], ["unloadEventStart"], ["unloadEventEnd"], ["redirectStart"], ["redirectEnd"], ["fetchStart", 12],
    ["domainLookupStart", 12], ["domainLookupEnd", 12], ["connectStart", 12], ["connectEnd", 12], ["secureConnectionStart"], ["requestStart", 13],
    ["responseStart", 2], ["responseEnd", 3], ["domLoading", 2], ["domInteractive", 4], ["domContentLoadedEventStart", 5], ["domContentLoadedEventEnd", 6],
    ["domComplete", 7], ["loadEventStart", 8], ["loadEventEnd", 9]];
for (const [name, index] of legacyTimingFields) {
    getter(PerformanceTiming.prototype, name, () => {
        const data = mh.navigationTiming();
        return index === undefined || (index && data[index] < 0) ? 0 : Math.floor(data[0] + (index ? data[index] : 0));
    });
}
class PerformanceNavigation {
    constructor(key) {
        if (key !== performanceKey)
            throw new TypeError("Illegal constructor");
    }
    get type() { return mh.navigationTiming()[10]; }
    get redirectCount() { return mh.navigationTiming()[11]; }
    toJSON() { return { type: this.type, redirectCount: this.redirectCount }; }
}
for (const [index, name] of ["TYPE_NAVIGATE", "TYPE_RELOAD", "TYPE_BACK_FORWARD"].entries()) {
    for (const target of [PerformanceNavigation, PerformanceNavigation.prototype])
        Object.defineProperty(target, name, { value: index, enumerable: true });
}
Object.defineProperty(PerformanceNavigation, "TYPE_RESERVED", { value: 255, enumerable: true });
Object.defineProperty(PerformanceNavigation.prototype, "TYPE_RESERVED", { value: 255, enumerable: true });
const legacyTiming = new PerformanceTiming(performanceKey);
const legacyNavigation = new PerformanceNavigation(performanceKey);
const performance = new Performance(performanceKey);
const storeResourceTiming = (entry) => {
    const state = performanceState.get(performance);
    if (!state.overflowTask && state.resources.length < state.resourceLimit) {
        state.resources.push(entry);
        return;
    }
    if (state.overflow.length < 250)
        state.overflow.push(entry);
    if (state.overflowTask)
        return;
    state.overflowTask = mh.setTimer(() => {
        while (state.overflow.length) {
            const count = state.overflow.length;
            if (state.resources.length >= state.resourceLimit)
                dispatch(performance, trustedEvent("resourcetimingbufferfull", false, false));
            while (state.overflow.length && state.resources.length < state.resourceLimit)
                state.resources.push(state.overflow.shift());
            if (state.overflow.length === count) {
                state.overflow = [];
                break;
            }
        }
        state.overflowTask = 0;
    }, 0, false);
};
mh.registerPerformance((...args) => {
    if (!args.length) {
        if (!navigationRecorded) {
            navigationRecorded = true;
            publishPerformanceEntry(performanceState.get(performance).navigation);
        }
        return;
    }
    const [name, initiatorType, start, requestStart, responseStart, responseEnd, fetchStart, redirectStart, redirectEnd,
        encodedBodySize, decodedBodySize, transferSize, nextHopProtocol, serverTiming] = args;
    const entry = new PerformanceResourceTiming(performanceKey, name, "resource", start, responseEnd - start,
        { initiatorType, fetchStart, requestStart, responseStart, responseEnd, redirectStart, redirectEnd,
            encodedBodySize, decodedBodySize, transferSize, nextHopProtocol, serverTiming });
    publishPerformanceEntry(entry);
    storeResourceTiming(entry);
});

class Window extends EventTarget {
    constructor() { super(); throw new TypeError("Illegal constructor"); }
}
Object.defineProperty(Window.prototype, Symbol.toStringTag, { configurable: true, value: "Window" });
Object.setPrototypeOf(global, Window.prototype);
Object.defineProperty(global, Symbol.toStringTag, { configurable: true, value: "Window" });

const visiblePath = (path, current) => {
    const visible = current && path.some((node) => node instanceof ShadowRoot)
        ? path.filter((node) => !shadowHidden(node, current))
        : path;
    return visible.map(visibleTarget);
};
)js"
#include "script/event_prelude.inc"
R"js(const mouseState = (type, init) => ({
    type: String(type), bubbles: !!init.bubbles, cancelable: !!init.cancelable, composed: !!init.composed,
    defaultPrevented: false, target: null, currentTarget: null, eventPhase: 0, trusted: false,
    timeStamp: mh.now(), stopped: false, immediate: false,
    dispatching: false, uninitialized: false, passive: false, path: null,
    view: init.view || null, detail: init.detail | 0,
    screenX: Number(init.screenX) || 0, screenY: Number(init.screenY) || 0,
    clientX: Number(init.clientX) || 0, clientY: Number(init.clientY) || 0,
    movementX: Number(init.movementX) || 0, movementY: Number(init.movementY) || 0,
    button: init.button << 16 >> 16, buttons: init.buttons & 0xffff,
    relatedTarget: init.relatedTarget || null,
    ctrlKey: !!init.ctrlKey, shiftKey: !!init.shiftKey, altKey: !!init.altKey, metaKey: !!init.metaKey,
    modifiers: extendedModifierInit(init),
});
const tiltToSpherical = (tiltX, tiltY) => {
    const radians = Math.PI / 180;
    let azimuth = 0;
    if (tiltX === 0)
        azimuth = tiltY > 0 ? Math.PI / 2 : tiltY < 0 ? 3 * Math.PI / 2 : 0;
    else if (tiltY === 0)
        azimuth = tiltX < 0 ? Math.PI : 0;
    else if (Math.abs(tiltX) !== 90 && Math.abs(tiltY) !== 90) {
        azimuth = Math.atan2(Math.tan(tiltY * radians), Math.tan(tiltX * radians));
        if (azimuth < 0)
            azimuth += 2 * Math.PI;
    }
    let altitude = 0;
    if (Math.abs(tiltX) !== 90 && Math.abs(tiltY) !== 90) {
        if (tiltX === 0)
            altitude = Math.PI / 2 - Math.abs(tiltY * radians);
        else if (tiltY === 0)
            altitude = Math.PI / 2 - Math.abs(tiltX * radians);
        else
            altitude = Math.atan(1 / Math.hypot(Math.tan(tiltX * radians), Math.tan(tiltY * radians)));
    }
    return [azimuth, altitude];
};
const sphericalToTilt = (azimuth, altitude) => {
    const cosine = Math.cos(azimuth), sine = Math.sin(azimuth), small = 1e-9;
    if (altitude === 0)
        return [Math.abs(cosine) < small ? 0 : cosine > 0 ? 90 : -90, Math.abs(sine) < small ? 0 : sine > 0 ? 90 : -90];
    const slope = Math.tan(altitude);
    return [Math.round(Math.atan(cosine / slope) * 180 / Math.PI) || 0, Math.round(Math.atan(sine / slope) * 180 / Math.PI) || 0];
};
const pointerAngles = init => {
    const tilted = init.tiltX !== undefined || init.tiltY !== undefined;
    const spherical = init.altitudeAngle !== undefined || init.azimuthAngle !== undefined;
    let tiltX = init.tiltX === undefined ? 0 : Number(init.tiltX), tiltY = init.tiltY === undefined ? 0 : Number(init.tiltY);
    let altitudeAngle = init.altitudeAngle === undefined ? Math.PI / 2 : Number(init.altitudeAngle);
    let azimuthAngle = init.azimuthAngle === undefined ? 0 : Number(init.azimuthAngle);
    if (tilted && !spherical)
        [azimuthAngle, altitudeAngle] = tiltToSpherical(tiltX, tiltY);
    else if (spherical && !tilted)
        [tiltX, tiltY] = sphericalToTilt(azimuthAngle, altitudeAngle);
    return { tiltX, tiltY, altitudeAngle, azimuthAngle };
};
const pointerState = (type, init) => ({
    ...mouseState(type, init),
    pointerId: init.pointerId === undefined ? 0 : Number(init.pointerId),
    width: init.width === undefined ? 1 : Number(init.width),
    height: init.height === undefined ? 1 : Number(init.height),
    pressure: init.pressure === undefined ? 0 : Number(init.pressure),
    tangentialPressure: init.tangentialPressure === undefined ? 0 : Number(init.tangentialPressure),
    ...pointerAngles(init),
    twist: init.twist === undefined ? 0 : Number(init.twist),
    persistentDeviceId: init.persistentDeviceId === undefined ? 0 : Number(init.persistentDeviceId),
    pointerType: init.pointerType === undefined ? "" : `${init.pointerType}`,
    isPrimary: !!init.isPrimary,
});

class SubmitEvent extends Event {
    constructor(type, init) {
        if (!arguments.length) throw new TypeError("An event type is required.");
        const submitter = init?.submitter ?? null;
        if (submitter !== null && !(submitter instanceof HTMLElement))
            throw new TypeError("The submitter must be an HTML element.");
        super(type, init);
        eventInit(this, { submitter });
    }
}
eventFields(SubmitEvent, ["submitter"]);
class ToggleEvent extends Event {
    constructor(type, init) {
        if (!arguments.length) throw new TypeError("An event type is required.");
        const source = init?.source ?? null;
        if (source !== null && !(source instanceof Element))
            throw new TypeError("The source must be an element.");
        super(type, init);
        eventInit(this, { oldState: `${init?.oldState === undefined ? "" : init.oldState}`, newState: `${init?.newState === undefined ? "" : init.newState}`, source, toggleSource: source });
    }
}
eventFields(ToggleEvent, ["oldState", "newState", "source"]);

const animationEventState = new WeakMap();
class AnimationEvent extends Event {
    constructor(type, init = {}) {
        if (!arguments.length) throw new TypeError("An event type is required.");
        if (init != null && typeof init !== "object" && typeof init !== "function")
            throw new TypeError("Expected an AnimationEventInit dictionary.");
        super(type, init);
        const name = init?.animationName;
        const time = init?.elapsedTime;
        const elapsed = time === undefined ? 0 : +time;
        if (!Number.isFinite(elapsed))
            throw new TypeError("Elapsed time must be finite.");
        const pseudo = init?.pseudoElement;
        const animation = init?.animation ?? null;
        if (animation !== null && !(animation instanceof CSSAnimation)) throw new TypeError("Invalid CSS animation.");
        animationEventState.set(this, {
            name: name === undefined ? "" : `${name}`,
            elapsed,
            pseudo: pseudo === undefined ? "" : `${pseudo}`,
            animation,
        });
    }
    get animationName() { return animationEventState.get(this).name; }
    get elapsedTime() { return animationEventState.get(this).elapsed; }
    get pseudoElement() { return animationEventState.get(this).pseudo; }
    get animation() { return animationEventState.get(this).animation; }
}

const transitionEventState = new WeakMap();
class TransitionEvent extends Event {
    constructor(type, init) {
        if (!arguments.length) throw new TypeError("An event type is required.");
        super(type, init);
        const propertyName = init?.propertyName === undefined ? "" : `${init.propertyName}`;
        const elapsedTime = init?.elapsedTime === undefined ? 0 : +init.elapsedTime;
        if (!Number.isFinite(elapsedTime)) throw new TypeError("Elapsed time must be finite.");
        const pseudoElement = init?.pseudoElement === undefined ? "" : `${init.pseudoElement}`;
        const transition = init?.transition ?? null;
        if (transition !== null && !(transition instanceof CSSTransition)) throw new TypeError("Invalid CSS transition.");
        transitionEventState.set(this, { propertyName, elapsedTime, pseudoElement, transition });
    }
    get propertyName() { return transitionEventState.get(this).propertyName; }
    get elapsedTime() { return transitionEventState.get(this).elapsedTime; }
    get pseudoElement() { return transitionEventState.get(this).pseudoElement; }
    get transition() { return transitionEventState.get(this).transition; }
}

const beforeUnloadKey = Symbol();
class BeforeUnloadEvent extends Event {
    constructor(key, type = "beforeunload") {
        if (key !== beforeUnloadKey) throw new TypeError("Illegal constructor.");
        super(type, { cancelable: type !== "" });
        eventInit(this, { returnText: "" });
    }
    get returnValue() { return eventSlot(this).returnText; }
    set returnValue(value) { eventSlot(this).returnText = `${value}`; }
}
class PageTransitionEvent extends Event {
    constructor(type, init = {}) {
        super(type, init);
        eventInit(this, { persisted: !!init?.persisted });
    }
}
eventFields(PageTransitionEvent, ["persisted"]);

const gamepadState = new WeakMap();
const gamepadBrand = value => {
    const state = gamepadState.get(value);
    if (!state)
        throw illegalInvocation();
    return state;
};
const Gamepad = interfaceObject("Gamepad");
for (const name of ["id", "index", "connected", "timestamp", "mapping", "axes", "buttons"])
    getter(Gamepad.prototype, name, function () { return gamepadBrand(this)[name]; });
const GamepadButton = interfaceObject("GamepadButton");
for (const name of ["pressed", "value"])
    getter(GamepadButton.prototype, name, function () { return gamepadBrand(this)[name]; });
class GamepadEvent extends Event {
    constructor(type, init = {}) {
        if (!arguments.length)
            throw new TypeError("Failed to construct 'GamepadEvent': 1 argument required, but only 0 present.");
        const gamepad = init?.gamepad ?? null;
        if (gamepad !== null && !gamepadState.has(gamepad))
            throw new TypeError("Failed to construct 'GamepadEvent': member gamepad is not of type Gamepad.");
        super(type, init);
        eventInit(this, { gamepad });
    }
}
eventFields(GamepadEvent, ["gamepad"]);

class UIEvent extends Event {
    constructor(type, init, state = null) {
        super(type, init, state);
        if (this[eventKey] === state)
            return;
        const fields = this[eventKey];
        fields.view = (init && init.view) || null;
        fields.detail = (init && init.detail) | 0;
    }
    get which() {
        const state = eventSlot(this);
        if ("keyCode" in state)
            return state.keyCode || state.charCode;
        if ("button" in state)
            return state.button + 1;
        return 0;
    }
    initUIEvent(type, bubbles = false, cancelable = false, view = null, detail = 0) {
        if (!arguments.length)
            throw new TypeError("An event type is required");
        if (eventSlot(this).dispatching)
            return;
        initializeEvent(this, String(type), bubbles, cancelable);
        eventInit(this, { view, detail: detail | 0 });
    }
}
eventFields(UIEvent, ["view", "detail"]);
const elementOrigin = (element, padding) => {
    const rect = element.getBoundingClientRect();
    return padding ? [rect.left + element.clientLeft, rect.top + element.clientTop] : [rect.left, rect.top];
};
const layerElement = element => {
    for (let current = element; current instanceof Element; current = current.parentElement) {
        if (current === document.documentElement || current === document.body)
            return null;
        if (getComputedStyle(current).position !== "static")
            return current;
    }
    return null;
};
class MouseEvent extends UIEvent {
    constructor(type, init, state = null) {
        if (state === null || state !== preparedState)
            state = preparedState = mouseState(type, init || {});
        super(type, init, state);
    }
    get button() {
        const value = eventSlot(this).button;
        return value === -1 && !(this instanceof PointerEvent) ? 0 : value;
    }
    get x() { return eventSlot(this).clientX; }
    get y() { return eventSlot(this).clientY; }
    get pageX() { return mousePagePosition.get(this)?.[0] ?? eventSlot(this).clientX + mh.scrollPosition()[0]; }
    get pageY() { return mousePagePosition.get(this)?.[1] ?? eventSlot(this).clientY + mh.scrollPosition()[1]; }
    get offsetX() {
        const { target, clientX } = eventSlot(this);
        return target instanceof Element && target.isConnected ? clientX - elementOrigin(target, true)[0] : this.pageX;
    }
    get offsetY() {
        const { target, clientY } = eventSlot(this);
        return target instanceof Element && target.isConnected ? clientY - elementOrigin(target, true)[1] : this.pageY;
    }
    get layerX() {
        const { target, clientX } = eventSlot(this);
        const layer = target instanceof Element && target.isConnected ? layerElement(target) : null;
        return Math.trunc(layer ? clientX - elementOrigin(layer, false)[0] : this.pageX);
    }
    get layerY() {
        const { target, clientY } = eventSlot(this);
        const layer = target instanceof Element && target.isConnected ? layerElement(target) : null;
        return Math.trunc(layer ? clientY - elementOrigin(layer, false)[1] : this.pageY);
    }
    get fromElement() {
        const state = eventSlot(this);
        return state.type === "mouseout" || state.type === "mouseleave" ? state.target : state.relatedTarget;
    }
    get toElement() {
        const state = eventSlot(this);
        return state.type === "mouseout" || state.type === "mouseleave" ? state.relatedTarget : state.target;
    }
    getModifierState(key) {
        if (!arguments.length)
            throw new TypeError("A modifier key is required.");
        return modifierState(eventSlot(this), key);
    }
    initMouseEvent(type, bubbles = false, cancelable = false, view = null, detail = 0, screenX = 0, screenY = 0, clientX = 0, clientY = 0,
        ctrlKey = false, altKey = false, shiftKey = false, metaKey = false, button = 0, relatedTarget = null) {
        if (!arguments.length)
            throw new TypeError("An event type is required");
        if (eventSlot(this).dispatching)
            return;
        initializeEvent(this, String(type), bubbles, cancelable);
        eventInit(this, {
            view, detail: detail | 0, screenX: Number(screenX) || 0, screenY: Number(screenY) || 0,
            clientX: Number(clientX) || 0, clientY: Number(clientY) || 0, ctrlKey: !!ctrlKey, altKey: !!altKey,
            shiftKey: !!shiftKey, metaKey: !!metaKey, button: button << 16 >> 16, relatedTarget,
        });
        mousePagePosition.delete(this);
    }
}
eventFields(MouseEvent, ["screenX", "screenY", "clientX", "clientY", "ctrlKey", "shiftKey", "altKey", "metaKey", "buttons", "relatedTarget", "movementX", "movementY"]);
const mousePagePosition = new WeakMap();
const pointerFields = ["pointerId", "width", "height", "pressure", "tangentialPressure", "tiltX", "tiltY", "twist", "altitudeAngle", "azimuthAngle", "persistentDeviceId"];
class PointerEvent extends MouseEvent {
    constructor(type, init = {}, state = null) {
        init ||= {};
        if (state === null || state !== preparedState)
            state = preparedState = pointerState(type, init);
        super(type, init, state);
        const coalesced = init.coalescedEvents, predicted = init.predictedEvents;
        if (coalesced || predicted)
            pointerSequences.set(this, [Array.from(coalesced || []), Array.from(predicted || [])]);
    }
    getCoalescedEvents() { return pointerSequence(this, 0); }
    getPredictedEvents() { return pointerSequence(this, 1); }
}
eventFields(PointerEvent, [...pointerFields, "pointerType", "isPrimary"]);
const pointerSequences = new WeakMap();
const pointerSequence = (event, index) => {
    const sequences = pointerSequences.get(event);
    if (!sequences && eventSlot(event).pointerId === undefined)
        throw illegalInvocation();
    return sequences ? sequences[index].slice() : [];
};
const touchState = new WeakMap();
const touchData = new WeakMap();
const touchFields = ["identifier", "screenX", "screenY", "clientX", "clientY", "pageX", "pageY", "radiusX", "radiusY", "rotationAngle", "force"];
class Touch {
    constructor(init) {
        if (!init || init.identifier === undefined || !(init.target instanceof EventTarget))
            throw new TypeError("Touch requires an identifier and target.");
        touchState.set(this, init.target);
        const values = { identifier: Number(init.identifier) | 0 };
        for (const name of touchFields.slice(1))
            values[name] = init[name] === undefined ? 0 : Number(init[name]);
        touchData.set(this, values);
    }
    get target() { return touchState.get(this); }
}
for (const name of touchFields) {
    const get = Object.getOwnPropertyDescriptor({ get [name]() {
        const values = touchData.get(this);
        if (!values)
            throw new TypeError("Illegal invocation");
        return values[name];
    } }, name).get;
    Object.defineProperty(Touch.prototype, name, { get, enumerable: true, configurable: true });
}
const touchListKey = Symbol();
class TouchList {
    constructor(key, values) {
        if (key !== touchListKey) throw new TypeError("Illegal constructor");
        define(this, "length", { value: values.length, enumerable: false });
        for (let i = 0; i < values.length; ++i)
            define(this, i, { value: values[i] });
    }
    item(index) {
        if (!arguments.length) throw new TypeError("A touch index is required.");
        return this[index >>> 0] ?? null;
    }
    [Symbol.iterator]() { return Array.prototype.values.call(this); }
}
class TouchEvent extends UIEvent {
    constructor(type, init = {}) {
        super(type, init);
        init ||= {};
        const lists = ["touches", "targetTouches", "changedTouches"].map(name => {
            const values = Array.from(init[name] || []);
            if (values.some(value => !touchState.has(value)))
                throw new TypeError("Touch lists require Touch objects.");
            return new TouchList(touchListKey, values);
        });
        eventInit(this, modifierInit(init));
        eventSlot(this).touchLists = { original: lists, visible: lists };
    }
    get touches() { return eventSlot(this).touchLists.visible[0]; }
    get targetTouches() { return eventSlot(this).touchLists.visible[1]; }
    get changedTouches() { return eventSlot(this).touchLists.visible[2]; }
}
eventFields(TouchEvent, ["altKey", "ctrlKey", "metaKey", "shiftKey"]);
Object.defineProperty(Touch.prototype, Symbol.toStringTag, { value: "Touch", configurable: true });
Object.defineProperty(TouchList.prototype, Symbol.toStringTag, { value: "TouchList", configurable: true });
Object.defineProperty(TouchEvent.prototype, Symbol.toStringTag, { value: "TouchEvent", configurable: true });
const activeTouches = new Map();
const requireTouchPointer = identifier => {
    const contact = activeTouches.get((+identifier | 0) - 2);
    if (!contact || !contact.pointerActive)
        throw domException("No active pointer with that identifier.", "NotFoundError");
    return contact;
};
class FocusEvent extends UIEvent {
    constructor(type, init) {
        super(type, init);
        this[eventKey].relatedTarget = (init && init.relatedTarget) || null;
    }
}
eventFields(FocusEvent, ["relatedTarget"]);
class KeyboardEvent extends UIEvent {
    constructor(type, init) {
        super(type, init);
        init = init || {};
        const fields = this[eventKey];
        fields.key = init.key === undefined ? "" : `${init.key}`;
        fields.code = init.code === undefined ? "" : `${init.code}`;
        fields.location = init.location >>> 0;
        fields.repeat = !!init.repeat;
        fields.isComposing = !!init.isComposing;
        fields.keyCode = init.keyCode >>> 0;
        fields.charCode = init.charCode >>> 0;
        fields.ctrlKey = !!init.ctrlKey;
        fields.shiftKey = !!init.shiftKey;
        fields.altKey = !!init.altKey;
        fields.metaKey = !!init.metaKey;
        fields.modifiers = extendedModifierInit(init);
    }
    getModifierState(key) {
        if (!arguments.length)
            throw new TypeError("A modifier key is required.");
        return modifierState(eventSlot(this), key);
    }
    initKeyboardEvent(type, bubbles = false, cancelable = false, view = null, key = "", location = 0, ctrlKey = false, altKey = false, shiftKey = false, metaKey = false) {
        if (!arguments.length)
            throw new TypeError("An event type is required");
        if (eventSlot(this).dispatching)
            return;
        initializeEvent(this, String(type), bubbles, cancelable);
        eventInit(this, { view, key: `${key}`, location: location >>> 0, ctrlKey: !!ctrlKey, altKey: !!altKey, shiftKey: !!shiftKey, metaKey: !!metaKey });
    }
}
eventFields(KeyboardEvent, ["key", "code", "location", "ctrlKey", "shiftKey", "altKey", "metaKey", "repeat", "isComposing", "charCode", "keyCode"]);
for (const [name, value] of [["DOM_KEY_LOCATION_STANDARD", 0], ["DOM_KEY_LOCATION_LEFT", 1], ["DOM_KEY_LOCATION_RIGHT", 2], ["DOM_KEY_LOCATION_NUMPAD", 3]]) {
    const descriptor = { value, enumerable: true };
    Object.defineProperty(KeyboardEvent, name, descriptor);
    Object.defineProperty(KeyboardEvent.prototype, name, descriptor);
}
class InputEvent extends UIEvent {
    constructor(type, init) {
        super(type, init);
        const fields = this[eventKey];
        fields.data = init && init.data != null ? `${init.data}` : null;
        fields.inputType = init && init.inputType !== undefined ? `${init.inputType}` : "";
        fields.isComposing = !!(init && init.isComposing);
        fields.dataTransfer = (init && init.dataTransfer) || null;
    }
    getTargetRanges() { eventSlot(this); return []; }
}
eventFields(InputEvent, ["data", "inputType", "isComposing", "dataTransfer"]);
class CompositionEvent extends UIEvent {
    constructor(type, init) {
        super(type, init);
        eventInit(this, { data: init?.data === undefined ? "" : `${init.data}` });
    }
    initCompositionEvent(type, bubbles = false, cancelable = false, view = null, data = "") {
        if (!arguments.length)
            throw new TypeError("An event type is required");
        if (eventSlot(this).dispatching)
            return;
        initializeEvent(this, `${type}`, bubbles, cancelable);
        eventInit(this, { view, data: `${data}` });
    }
}
eventFields(CompositionEvent, ["data"]);
class PopStateEvent extends Event {
    constructor(type, init) {
        super(type, init);
        eventInit(this, { state: init && init.state !== undefined ? init.state : null, hasUAVisualTransition: !!(init && init.hasUAVisualTransition) });
    }
}
eventFields(PopStateEvent, ["state", "hasUAVisualTransition"]);
class MediaQueryListEvent extends Event {
    constructor(type, init) {
        super(type, init);
        eventInit(this, { media: init && init.media !== undefined ? `${init.media}` : "", matches: !!(init && init.matches) });
    }
}
eventFields(MediaQueryListEvent, ["media", "matches"]);
class HashChangeEvent extends Event {
    constructor(type, init) {
        super(type, init);
        eventInit(this, {
            oldURL: init && init.oldURL !== undefined ? `${init.oldURL}` : "",
            newURL: init && init.newURL !== undefined ? `${init.newURL}` : "",
        });
    }
}
eventFields(HashChangeEvent, ["oldURL", "newURL"]);
class WheelEvent extends MouseEvent {
    constructor(type, init) {
        super(type, init);
        eventInit(this, {
            deltaX: Number(init?.deltaX) || 0, deltaY: Number(init?.deltaY) || 0, deltaZ: Number(init?.deltaZ) || 0,
            deltaMode: init?.deltaMode >>> 0,
        });
        const state = eventSlot(this);
        state.wheelDeltaX = init?.wheelDeltaX ? init.wheelDeltaX | 0 : Math.trunc(-state.deltaX);
        state.wheelDeltaY = init?.wheelDeltaY ? init.wheelDeltaY | 0 : Math.trunc(-state.deltaY);
        state.wheelDelta = state.wheelDeltaY || state.wheelDeltaX;
    }
}
eventFields(WheelEvent, ["deltaX", "deltaY", "deltaZ", "deltaMode", "wheelDelta", "wheelDeltaX", "wheelDeltaY"]);
for (const [name, value] of [["DOM_DELTA_PIXEL", 0], ["DOM_DELTA_LINE", 1], ["DOM_DELTA_PAGE", 2]]) {
    const descriptor = { value, enumerable: true };
    Object.defineProperty(WheelEvent, name, descriptor);
    Object.defineProperty(WheelEvent.prototype, name, descriptor);
}
const notifiedRejections = new WeakSet();
mh.registerErrorReporter(error => {
    runsInsidePageScript = false;
    reportError(error);
});
mh.registerRejection((promise, reason, handled) => {
    if (handled && !notifiedRejections.delete(promise)) return;
    if (!handled) notifiedRejections.add(promise);
    const event = new PromiseRejectionEvent(handled ? "rejectionhandled" : "unhandledrejection", { promise, reason, cancelable: !handled });
    trustEvent(event);
    if (dispatch(global, event) && !handled) mh.log(2, [reason]);
});

const withinShadow = (target, root) => {
    for (let current = target; current instanceof Node;) {
        const tree = mh.composedRoot(current, false);
        if (tree === root)
            return true;
        current = tree instanceof ShadowRoot ? tree.host : null;
    }
    return false;
};

const retarget = (target, against) => {
    while (target instanceof Node) {
        const root = mh.composedRoot(target, false);
        if (!(root instanceof ShadowRoot) || withinShadow(against, root))
            break;
        target = root.host;
    }
    return target;
};

const pointArguments = coordinates => {
    if (coordinates.length < 2)
        throw new TypeError("Two coordinates are required.");
    const point = [+coordinates[0], +coordinates[1]];
    if (!point.every(Number.isFinite))
        throw new TypeError("The coordinate is not finite.");
    return point;
};
const elementAtPoint = (scope, coordinates) => {
    const point = pointArguments(coordinates);
    return scope.getRootNode({ composed: true }) === document ? retarget(mh.elementFromPoint(...point), scope) : null;
};
const elementsAtPoint = (scope, coordinates) => {
    const point = pointArguments(coordinates);
    if (scope.getRootNode({ composed: true }) !== document)
        return [];
    return Array.from(new Set(mh.elementsFromPoint(...point).map(element => retarget(element, scope))));
};

const adjustTouchLists = (lists, against) => {
    lists.visible = lists.original.map(list => {
        let adjusted = false;
        const values = Array.from(list, touch => {
            const original = touchState.get(touch);
            const target = retarget(original, against);
            if (original === target) return touch;
            adjusted = true;
            return new Touch({ ...touchData.get(touch), target });
        });
        return adjusted ? new TouchList(touchListKey, values) : list;
    });
};

const shadowHidden = (node, against) => {
    while (node instanceof Node) {
        const root = mh.composedRoot(node, false);
        if (!(root instanceof ShadowRoot) || withinShadow(against, root))
            return false;
        if (rootState(root).mode === "closed")
            return true;
        node = root.host;
    }
    return false;
};

const attributeHandler = (element, type) => {
    const code = mh.getAttribute(element, "on" + type);
    if (code === null || element.ownerDocument !== document || !mh.allowsAuthorCode())
        return null;
    let cache = inlineHandlers.get(element);
    if (!cache) {
        cache = new Map();
        inlineHandlers.set(element, cache);
    }
    const cached = cache.get(type);
    if (cached && cached.code === code)
        return cached.fn;
    let fn = null;
    try {
        const parameters = type === "error" && forwardsHandlerToWindow(element, type) ? "event, source, lineno, colno, error" : "event";
        new Function(parameters, code);
        const form = mh.isHtml(element) ? formOwner(element) : null;
        const scope = form ? "with(this.document)with(this.form)with(this.element)" : "with(this.document)with(this.element)";
        fn = new Function(`${scope}return function on${type}(${parameters}) {\n${code}\n}`).call({ document, form, element });
    } catch (error) {
        reportError(error);
    }
    cache.set(type, { code, fn });
    return fn;
};
const handlerFor = (target, type) => {
    const handler = handlers.get(target)?.get(type);
    if (handler !== undefined)
        return handler;
    if (target instanceof Element)
        return forwardsHandlerToWindow(target, type) ? null : attributeHandler(target, type);
    const element = target === global ? windowHandlerElements.get(type) : undefined;
    return element ? attributeHandler(element, type) : null;
};
const handlerRealm = target => target === global || target instanceof EventTarget ? undefined : foreignReceiver(target);
const exposedHandler = (target, type) => {
    const realm = handlerRealm(target);
    if (realm)
        return realm.readHandler(target, type);
    if (forwardsHandlerToWindow(target, type)) {
        if (target.ownerDocument !== document)
            return null;
        target = global;
    }
    if (target === global)
        adoptBodyHandler(type);
    return handlerFor(target, type);
};
const assignHandler = (target, type, value) => {
    const realm = handlerRealm(target);
    if (realm)
        realm.assignHandler(target, type, value);
    else if (!forwardsHandlerToWindow(target, type))
        setHandler(target, type, value);
    else if (target.ownerDocument === document)
        setHandler(global, type, value);
};

let currentEvent;
let runsInsidePageScript = false;
const settleMicrotasks = () => {
    if (!runsInsidePageScript)
        runsInsidePageScript = mh.runMicrotasks();
};
const invokeHandler = (target, receiver, event, state, handler) => {
    const type = state.type;
    if (passiveByDefault(target, type))
        state.passive = true;
    try {
        if (type === "error" && target === global && event instanceof ErrorEvent) {
            if (handler.call(receiver, event.message, event.filename, event.lineno, event.colno, event.error) === true)
                event.preventDefault();
            return;
        }
        const result = handler.call(receiver, event);
        if (type === "beforeunload" && target === global) {
            if (event instanceof BeforeUnloadEvent && result !== null && result !== undefined) {
                event.preventDefault();
                if (event.returnValue === "")
                    event.returnValue = result;
            }
        } else if (result === false)
            event.preventDefault();
    } catch (error) {
        idbListenerFailed(event);
        reportError(error);
    } finally {
        state.passive = false;
        if (state.trusted)
            settleMicrotasks();
    }
};
const invokeListener = (receiver, event, state, entry) => {
    if (entry.passive)
        state.passive = true;
    try {
        const callback = entry.callback;
        if (typeof callback === "function")
            callback.call(receiver, event);
        else {
            const handleEvent = callback.handleEvent;
            if (typeof handleEvent !== "function")
                throw new TypeError("The event listener has no callable handleEvent member.");
            Reflect.apply(handleEvent, callback, [event]);
        }
    } catch (error) {
        idbListenerFailed(event);
        reportError(error);
    } finally {
        state.passive = false;
        if (state.trusted)
            settleMicrotasks();
    }
};
const windowActivity = { left: false, othersLeft: false };
const mayCall = (target, callback) => !windowActivity.left && (!windowActivity.othersLeft || mh.listenerActive(target, callback));
const invoke = (target, event, state, list, phase, capture) => {
    const receiver = target === global ? homeWindow : target;
    const type = state.type;
    state.currentTarget = receiver;
    state.eventPhase = phase;
    let found = false;
    if (list) {
        for (let index = 0, count = list.length; index < count; ++index) {
            const entry = list[index];
            if (entry.removed || entry.capture !== capture)
                continue;
            found = true;
            if (windowActivity.left)
                return true;
            if (entry.handler) {
                const handler = handlerFor(target, type);
                if (typeof handler === "function" && mayCall(target, handler))
                    invokeHandler(target, receiver, event, state, handler);
            } else {
                if (entry.once)
                    removeListener.call(target, type, entry.callback, entry.capture);
                if (mayCall(target, entry.callback))
                    invokeListener(receiver, event, state, entry);
            }
            if (state.immediate)
                return true;
        }
    }
    if (capture || list)
        return found;
    const handler = handlerFor(target, type);
    if (typeof handler === "function") {
        found = true;
        if (mayCall(target, handler))
            invokeHandler(target, receiver, event, state, handler);
    }
    return found;
};

const foreignEventPath = (target, type) => {
    const path = [target];
    if (type === "error" || type === "abort") {
        for (let parent = idbEvents.get(target); parent; parent = idbEvents.get(parent))
            path.push(parent);
    }
    return path;
};
const eventPath = (target, state) => mh.eventPath(target, state.composed, state.type !== "load") ?? foreignEventPath(target, state.type);
const relatedPath = (path, target, related) => {
    const end = path.findIndex((node, index) => index && retarget(related, node) === retarget(target, node));
    return end < 0 ? path : path.slice(0, end);
};

const insideShadow = node => node instanceof Node && mh.composedRoot(node, false) instanceof ShadowRoot;
const touchInsideShadow = touch => insideShadow(touchState.get(touch));
const prepareExtras = (extras, state, current) => {
    const { samples, related, source, lists } = extras;
    if (samples) for (const sample of samples) eventSlot(sample).target = state.target;
    if (related) state.relatedTarget = retarget(related, current);
    if (source) state.source = retarget(source, current);
    if (lists) {
        const listTarget = current instanceof Node ? mh.composedRoot(current, false) : document;
        if (lists.root !== listTarget) {
            adjustTouchLists(lists, listTarget);
            lists.root = listTarget;
        }
    }
};
const visit = (current, adjusted, atTarget, capture, event, state, shadows, outerEvent, extras) => {
    if (windowActivity.left)
        return;
    const type = state.type;
    if (current === global)
        adoptBodyHandler(type);
    const list = listeners.get(current)?.get(type);
    const legacyType = extras === null ? undefined : extras.legacyType;
    if (!list && (capture || !handlerFor(current, type)) && legacyType === undefined)
        return;
    if (!capture && !atTarget && !state.bubbles)
        return;
    state.target = visibleTarget(adjusted);
    if (extras !== null)
        prepareExtras(extras, state, current);
    const phase = atTarget ? 2 : capture ? 1 : 3;
    currentEvent = shadows && insideShadow(current) ? outerEvent : event;
    if (!invoke(current, event, state, list, phase, capture) && legacyType !== undefined) {
        state.type = legacyType;
        invoke(current, event, state, listeners.get(current)?.get(legacyType), phase, capture);
        state.type = type;
    }
};

const dispatch = (target, event, knownRoute = undefined) => {
    const state = eventSlot(event);
    const type = state.type;
    const outerEvent = currentEvent;
    const outerPageScript = runsInsidePageScript;
    const lists = state.trusted ? state.touchLists : undefined;
    const shadowTouches = lists && lists.original.some(list => Array.prototype.some.call(list, touchInsideShadow));
    const pointer = state.pointerId !== undefined;
    const samples = pointer ? state.samples : undefined;
    const possibleRelated = state.relatedTarget ?? null;
    const related = possibleRelated !== null && (pointer || mh.hasShadowRoots()) ? possibleRelated : null;
    const source = state.toggleSource;
    if (related && related !== target && retarget(related, target) === target)
        return !state.defaultPrevented;
    const legacyType = legacyEventsObserved && state.trusted ? legacyEventTypes.get(type) : undefined;
    const boundary = !state.bubbles && state.trusted && (type === "mouseenter" || type === "mouseleave"
        || type === "pointerenter" || type === "pointerleave");
    const route = boundary || related ? undefined
        : knownRoute !== undefined ? knownRoute
        : mh.eventRoute(target, type, routeOptions(type, state.composed, state.bubbles));
    if (route === null || route?.length === 1) {
        state.target = route === null ? target : route[0];
        if (source) state.source = retarget(source, document);
        state.stopped = false;
        state.immediate = false;
        return !state.defaultPrevented;
    }
    const routed = route && route[2] >= 0;
    const routeChanges = listenerChanges;
    const typeBit = eventTypeBit(type);
    const shadows = route ? route[1] !== null : mh.hasShadowRoots();
    let path = route ? route[0] : boundary ? [target] : eventPath(target, state);
    if (related)
        path = relatedPath(path, target, related);
    const targets = route ? route[1] : shadows ? mh.eventTargets(target, path) : null;
    const extras = samples || related || source || shadowTouches || legacyType !== undefined
        ? { samples, related, source, lists: shadowTouches ? lists : null, legacyType } : null;
    state.dispatching = true;
    try {
        state.target = visibleTarget(target);
        state.path = path;
        let captures = routed ? route[2] : 0;
        for (let index = routed ? 31 - Math.clz32(captures) : mh.nextListener(path, path.length, -1, type, typeBit); index >= 0 && !state.stopped;) {
            visit(path[index], targets ? targets[index] : target, index === 0 || (targets !== null && targets[index] !== targets[index - 1]), true, event, state, shadows, outerEvent, extras);
            if (routed && routeChanges === listenerChanges) {
                captures ^= 1 << index;
                index = 31 - Math.clz32(captures);
            } else
                index = mh.nextListener(path, index, -1, type, typeBit);
        }
        let bubblings = routed ? route[3] : 0;
        for (let index = routed && routeChanges === listenerChanges ? 31 - Math.clz32(bubblings & -bubblings) : mh.nextListener(path, -1, 1, type, typeBit); index >= 0 && !state.stopped;) {
            visit(path[index], targets ? targets[index] : target, index === 0 || (targets !== null && targets[index] !== targets[index - 1]), false, event, state, shadows, outerEvent, extras);
            if (routed && routeChanges === listenerChanges) {
                bubblings &= ~((2 << index) - 1);
                index = 31 - Math.clz32(bubblings & -bubblings);
            } else
                index = mh.nextListener(path, index, 1, type, typeBit);
        }
        return !state.defaultPrevented;
    } finally {
        currentEvent = outerEvent;
        runsInsidePageScript = outerPageScript;
        state.dispatching = false;
        state.currentTarget = null;
        const outerTarget = path[path.length - 1];
        if (related) state.relatedTarget = retarget(related, outerTarget);
        if (source) state.source = retarget(source, document);
        if (shadowTouches) {
            adjustTouchLists(lists, outerTarget);
            lists.root = null;
        }
        if (targets) {
            const last = targets[targets.length - 1];
            if (insideShadow(last) || insideShadow(related && state.relatedTarget)) {
                state.target = null;
                if (related) state.relatedTarget = null;
            } else
                state.target = visibleTarget(last);
        }
        if (samples) for (const sample of samples) eventSlot(sample).target = state.target;
        state.eventPhase = 0;
        state.path = null;
        state.stopped = false;
        state.immediate = false;
    }
};

const eventHandlerNames = ["beforetoggle", "cancel", "close", "beforeinput", "focusin", "focusout", "compositionstart", "compositionupdate", "compositionend", "copy", "cut", "paste", "abort", "blur", "change", "click", "contextmenu", "dblclick", "error", "focus", "input", "invalid", "keydown", "keypress", "keyup", "load", "mousedown", "mousemove", "mouseout", "mouseover", "mouseup", "reset", "resize", "scroll", "scrollend", "select", "selectstart", "selectionchange", "submit", "touchstart", "touchmove", "touchend", "touchcancel", "transitionrun", "transitionstart", "transitionend", "transitioncancel", "animationstart", "animationiteration", "animationend", "animationcancel", "pointerdown", "pointerup", "pointermove", "pointerrawupdate", "pointercancel", "pointerover", "pointerout", "pointerenter", "pointerleave", "gotpointercapture", "lostpointercapture", "wheel", "unload", "beforeunload", "hashchange", "popstate", "readystatechange", "slotchange", "storage", "message", "messageerror", "pageshow", "pagehide", "visibilitychange", "webkitvisibilitychange", "loadend", "progress", "timeout", "loadstart", "formdata", "unhandledrejection", "rejectionhandled", "toggle", "mouseenter", "mouseleave",
    "canplay", "canplaythrough", "cuechange", "durationchange", "emptied", "ended", "loadeddata", "loadedmetadata", "pause", "play", "playing", "ratechange", "seeked",
    "seeking", "stalled", "suspend", "timeupdate", "volumechange", "waiting", ...legacyEventTypes.values()];
const installHandlers = (target, names = eventHandlerNames) => {
    for (const name of names) {
        getter(target, "on" + name.toLowerCase(), function () { return exposedHandler(this, name); }, function (value) { assignHandler(this, name, value); });
    }
};

installHandlers(Performance.prototype, ["resourcetimingbufferfull"]);

)js"
#include "script/port_prelude.inc"
R"js(const nodeList = (array) => {
    method(array, "item", (index) => array[index] || null);
    return array;
};
const children = (node) => {
    const result = [];
    for (let child = mh.firstChild(node); child; child = mh.nextSibling(child))
        result.push(child);
    return result;
};
const elementChildren = (node) => {
    const result = [];
    for (let child = mh.firstChild(node); child; child = mh.nextSibling(child)) {
        if (mh.nodeType(child) === 1)
            result.push(child);
    }
    return result;
};
let customNodesLeft = false;
const isOwnNode = value => value instanceof Node && (!customNodesLeft || !mh.foreignRealm(value));
const isNode = value => value instanceof Node || mh.foreignRealm(value) !== undefined;
const elementBrand = value => {
    if (mh.nodeType(value) !== 1)
        throw illegalInvocation();
    return value;
};
const tagBrand = (value, tag) => {
    if (controlTag(value) !== tag)
        throw illegalInvocation();
    return value;
};
const isElementNode = value => value instanceof Element || isNode(value) && mh.nodeType(value) === 1;
const nodePrototype = node => prototypeFor(mh.nodeType(node), mh.localName(node) ?? "",
    mh.nodeType(node) !== 1 || mh.isHtml(node) ? 0 : mh.elementNamespace(node) === "http://www.w3.org/2000/svg" ? 1 : 2);
const transferredStates = () => [nodeState, customValidation, cryptographicNonces, outputDefaults];
const receiveNode = (node, destination) => {
    const realm = mh.foreignRealm(node);
    if (!realm)
        return node;
    if (mh.nodeType(node) === 9 || mh.shadowHost(node))
        throw domException("The node cannot be moved to another document.", "HierarchyRequestError");
    const former = realm.release(node);
    const kept = [], stores = transferredStates();
    for (const moved of mh.transferNode(destination, node))
        kept.push([moved, realm.surrender(moved)]);
    for (const [moved, { ordinary, types, callbacks, states }] of kept) {
        if (ordinary)
            Object.setPrototypeOf(moved, nodePrototype(moved));
        states.forEach((value, index) => value !== undefined && stores[index].set(moved, value));
        if (states[0]?.customDefinition)
            noteCustomDefinition(states[0].customDefinition);
        if (callbacks)
            handlers.set(moved, callbacks);
        if (!types)
            continue;
        listeners.set(moved, types);
        for (const [type, list] of types) {
            for (const entry of list)
                noteListener(moved, type, entry.capture);
            refreshTouchBlocking(moved, type);
        }
    }
    withReactions(() => adopted(node, former, destination));
    return node;
};
const ownNode = (value, owner, message = "parameter 1 is not of type 'Node'") => {
    if (isOwnNode(value))
        return value;
    if (!isNode(value))
        throw new TypeError(message);
    return receiveNode(value, nodeDocument(owner));
};
mh.registerRealm(global[mh.realmKey] = {
    readHandler: (target, type) => exposedHandler(target, type),
    assignHandler: (target, type, value) => assignHandler(target, type, value),
    operateListeners: (target, operation, values) => Reflect.apply(listenerOperations[operation], target, values),
    release(node) {
        const former = nodeDocument(node);
        if (mh.nodeType(node) === 2 && node.ownerElement)
            node.ownerElement.removeAttributeNode(node);
        else
            removeNode(node);
        return former;
    },
    surrender(node) {
        const held = nodeState.get(node);
        if (held)
            held.descendantLists = undefined;
        const stores = transferredStates();
        const result = { ordinary: Object.getPrototypeOf(node) === nodePrototype(node), types: listeners.get(node), callbacks: handlers.get(node),
            states: stores.map(states => states.get(node)) };
        for (const states of [listeners, handlers, inlineHandlers, ...stores])
            states.delete(node);
        touchBlockers.delete(node);
        customNodesLeft ||= !result.ordinary;
        return result;
    },
    attributeChanged(element, name, oldValue, value, namespace) { customAttributeChanged(element, name, oldValue, value, namespace); },
    observe(observer, state, target, options) { observeNode(observer, state, target, options); },
    forget(observer) { forgetObserver(observer); },
    computedStyle(element, pseudo) { return getComputedStyle(element, pseudo); },
    canvasSource(image) { return canvasSource(image); },
    resizeGeometry(element) { return mh.resizeGeometry(element); },
    watchResize(wake) { foreignResizeWakes.add(wake); },
}, windowActivity);
const toNode = (value, owner = document) => isOwnNode(value) ? value
    : typeof value === "object" && value !== null && isNode(value) ? receiveNode(value, owner) : owner.createTextNode(String(value));
const toFragment = (nodes, owner = document) => {
    for (const node of nodes) {
        if (typeof node === "object" && node !== null && !isOwnNode(node) && isNode(node))
            receiveNode(node, owner);
    }
    if (nodes.length === 1)
        return toNode(nodes[0], owner);
    const fragment = mh.nodesFragment(owner, nodes);
    if (fragment)
        return fragment;
    return convertedFragment(nodes, owner);
};
const convertedFragment = (nodes, owner) => {
    const fragment = owner.createDocumentFragment();
    for (const value of nodes)
        insertNode(fragment, toNode(value, owner));
    return fragment;
};

const observers = [];
const mutationFlags = { observers: 1, ranges: 2, dialogs: 4, styles: 8, customElements: 16, builtInElements: 32, iterators: 64, details: 128, formReferrers: 256, childLists: 512, subtrees: 1024, insertions: 2048, styleAttribute: 4096, reactions: 8192, formAssociated: 16384 };
const noteObservers = () => {
    let childLists = false, subtrees = false;
    for (const observer of observers) {
        for (const { options } of mutationObserverState.get(observer).registrations) {
            childLists ||= options.childList;
            subtrees ||= options.childList && options.subtree;
        }
    }
    mh.mutationFlag(mutationFlags.observers, observers.length > 0);
    mh.mutationFlag(mutationFlags.childLists, childLists);
    mh.mutationFlag(mutationFlags.subtrees, subtrees);
};
const pendingSlotChanges = new Set();
let observerQueued = false;
const queueMutationObservers = () => {
    if (observerQueued)
        return;
    observerQueued = true;
    queueMicrotask(() => {
        observerQueued = false;
        const slots = Array.from(pendingSlotChanges);
        pendingSlotChanges.clear();
        for (const observer of observers.slice()) {
            const state = mutationObserverState.get(observer);
            const { records } = state;
            state.records = [];
            state.transients.clear();
            if (records.length) {
                try {
                    state.callback.call(observer, records, observer);
                } catch (error) {
                    reportError(error);
                }
            }
        }
        for (const target of slots) {
            const event = new Event("slotchange", { bubbles: true });
            trustEvent(event);
            dispatch(target, event);
        }
    });
};
const mutationObserverState = new WeakMap();
let mutationObserverCount = 0;
const mutationRecordKey = Symbol();
class MutationRecord {
    #fields;
    #added = null;
    #removed = null;
    #oldValue;
    constructor(key, fields, oldValue) {
        if (key !== mutationRecordKey)
            throw new TypeError("Illegal constructor");
        this.#fields = fields;
        this.#oldValue = oldValue;
    }
    get type() { return this.#fields.type; }
    get target() { return this.#fields.target; }
    get addedNodes() {
        const nodes = this.#fields.addedNodes ?? [];
        return this.#added ??= nodeCollection(() => nodes);
    }
    get removedNodes() {
        const nodes = this.#fields.removedNodes ?? [];
        return this.#removed ??= nodeCollection(() => nodes);
    }
    get previousSibling() { return this.#fields.previousSibling ?? null; }
    get nextSibling() { return this.#fields.nextSibling ?? null; }
    get attributeName() { return this.#fields.attributeName ?? null; }
    get attributeNamespace() { return this.#fields.attributeNamespace ?? null; }
    get oldValue() { return this.#oldValue; }
}
Object.defineProperty(MutationRecord.prototype, Symbol.toStringTag, { configurable: true, value: "MutationRecord" });
const reachesMutation = ({ target, options }, changed) => target === changed || (options.subtree && mh.contains(target, changed));
const wantsMutation = (options, fields) => {
    if (fields.type === "childList")
        return options.childList;
    if (fields.type === "characterData")
        return options.characterData;
    return options.attributes && (options.attributeFilter === undefined
        || fields.attributeNamespace === null && options.attributeFilter.includes(fields.attributeName));
};
const wantsOldValue = (options, fields) => fields.type === "attributes" ? options.attributeOldValue : options.characterDataOldValue;
const transientRegistrations = (transients, node) => {
    const found = [];
    for (; node; node = mh.parent(node)) {
        const registrations = transients.get(node);
        if (registrations !== undefined)
            found.push(...registrations);
    }
    return found;
};
const addTransients = (transients, nodes, { options, source }) => {
    for (const target of nodes) {
        const registrations = transients.get(target);
        if (registrations === undefined)
            transients.set(target, [{ target, options, source }]);
        else if (!registrations.some(registration => registration.source === source))
            registrations.push({ target, options, source });
    }
};
const recordMutation = fields => {
    const { target, removedNodes } = fields;
    let queued = false;
    for (const observer of observers) {
        const state = mutationObserverState.get(observer);
        const registrations = state.transients.size ? state.registrations.concat(transientRegistrations(state.transients, target)) : state.registrations;
        let interested = false, oldValue = null;
        for (const registration of registrations) {
            if (!reachesMutation(registration, target))
                continue;
            const { options } = registration;
            if (wantsMutation(options, fields)) {
                interested = true;
                if (wantsOldValue(options, fields))
                    oldValue = fields.oldValue ?? null;
            }
            if (options.subtree && removedNodes?.length) {
                addTransients(state.transients, removedNodes, registration);
                queued = true;
            }
        }
        if (interested) {
            state.records.push(new MutationRecord(mutationRecordKey, fields, oldValue));
            queued = true;
        }
    }
    if (queued)
        queueMutationObservers();
};
const mutationRecord = (type, target, fields) => {
    fields.type = type;
    fields.target = target;
    return fields;
};
mh.registerParserMoves(moves => {
    for (let index = 0; index < moves.length; index += 5) {
        const [target, node, previousSibling, nextSibling, inserted] = moves.slice(index, index + 5);
        recordMutation({ type: "childList", target, [inserted ? "addedNodes" : "removedNodes"]: [node], previousSibling, nextSibling });
    }
});

const mutationObserverBrand = observer => {
    const state = mutationObserverState.get(observer);
    if (!state)
        throw illegalInvocation();
    return state;
};
const mutationObserverOptions = init => {
    if (init !== undefined && init !== null && typeof init !== "object" && typeof init !== "function")
        throw new TypeError("The observer options must be an object.");
    const flag = name => {
        const value = init?.[name];
        return value === undefined ? undefined : !!value;
    };
    const attributeFilter = init?.attributeFilter === undefined ? undefined : Array.from(init.attributeFilter, value => `${value}`);
    const options = { attributeFilter, attributeOldValue: flag("attributeOldValue"), attributes: flag("attributes"),
        characterData: flag("characterData"), characterDataOldValue: flag("characterDataOldValue"),
        childList: flag("childList"), subtree: flag("subtree") };
    if (options.attributes === undefined && (options.attributeOldValue !== undefined || attributeFilter !== undefined))
        options.attributes = true;
    if (options.characterData === undefined && options.characterDataOldValue !== undefined)
        options.characterData = true;
    if (!options.childList && !options.attributes && !options.characterData)
        throw new TypeError("At least one of childList, attributes and characterData must be observed.");
    if (!options.attributes && (options.attributeOldValue || attributeFilter !== undefined))
        throw new TypeError("Attribute options require observing attributes.");
    if (!options.characterData && options.characterDataOldValue)
        throw new TypeError("The characterDataOldValue option requires observing characterData.");
    return options;
};
class MutationObserver {
    constructor(callback) {
        if (typeof callback !== "function")
            throw new TypeError("callback is not a function");
        mutationObserverState.set(this, { callback, order: ++mutationObserverCount, registrations: [], transients: new Map(), records: [], realms: new Set() });
    }
    observe(target, init) {
        const state = mutationObserverBrand(this);
        if (!isNode(target))
            throw new TypeError("The observed target must be a Node.");
        const options = mutationObserverOptions(init);
        const realm = mh.foreignRealm(target);
        if (realm) {
            state.realms.add(realm);
            realm.observe(this, state, target, options);
        } else {
            observeNode(this, state, target, options);
        }
    }
    disconnect() {
        const state = mutationObserverBrand(this);
        state.registrations = [];
        state.transients.clear();
        state.records = [];
        forgetObserver(this);
        for (const realm of state.realms)
            realm.forget(this);
        state.realms.clear();
    }
    takeRecords() {
        const state = mutationObserverBrand(this);
        const { records } = state;
        state.records = [];
        return records;
    }
}
const observeNode = (observer, state, target, options) => {
    mutationObserverState.set(observer, state);
    const existing = state.registrations.find(entry => entry.target === target);
    if (existing) {
        for (const [node, registrations] of state.transients) {
            const kept = registrations.filter(entry => entry.source !== existing);
            if (kept.length)
                state.transients.set(node, kept);
            else
                state.transients.delete(node);
        }
        existing.options = options;
    } else {
        const registration = { target, options, source: null };
        registration.source = registration;
        state.registrations.push(registration);
    }
    if (!observers.includes(observer)) {
        const index = observers.findIndex(other => mutationObserverState.get(other).order > state.order);
        observers.splice(index < 0 ? observers.length : index, 0, observer);
    }
    noteObservers();
};
const forgetObserver = observer => {
    const index = observers.indexOf(observer);
    if (index >= 0)
        observers.splice(index, 1);
    noteObservers();
};
Object.defineProperty(MutationObserver.prototype, Symbol.toStringTag, { configurable: true, value: "MutationObserver" });

const noSlots = new Map();
const shadowDetails = flags => ({
    mode: flags & 1 ? "closed" : "open", delegatesFocus: !!(flags & 2), clonable: !!(flags & 4), serializable: !!(flags & 8), slots: noSlots, internal: false,
});
const rootState = (root) => {
    let data = shadowState.get(root);
    if (!data) {
        const flags = mh.shadowFlags(root);
        data = shadowDetails(flags);
        shadowState.set(root, data);
        if (flags & 16) {
            data.slots = new Map();
            for (const slot of mh.queryAll(root, "slot")) {
                const assigned = mh.assignedNodes(slot);
                const nodes = assigned.length ? assigned : children(slot).filter(child => child.nodeType === 1 || child.nodeType === 3);
                data.slots.set(slot, { assigned, nodes });
            }
        }
    }
    return data;
};
const signalSlotChange = (slot) => {
    pendingSlotChanges.add(slot);
    queueMutationObservers();
};
const rootsForSlotChanges = (node, added) => {
    if (!node || !mh.hasSlots())
        return [];
    const roots = mh.slotRoots(node, added);
    for (const root of roots)
        rootState(root);
    return roots;
};
const updateSlots = (roots) => {
    for (const root of new Set(roots)) {
        const previous = rootState(root).slots;
        const next = new Map();
        for (const slot of mh.queryAll(root, "slot")) {
            if (!(slot instanceof htmlClasses.HTMLSlotElement))
                continue;
            const assigned = mh.assignedNodes(slot);
            const nodes = assigned.length ? assigned : children(slot).filter((child) => child.nodeType === 1 || child.nodeType === 3);
            next.set(slot, { assigned, nodes });
            const old = previous.get(slot);
            if (old ? old.nodes.length !== nodes.length || old.assigned.length !== assigned.length || old.nodes.some((node, index) => node !== nodes[index]) : assigned.length || nodes.length)
                signalSlotChange(slot);
        }
        for (const [slot, old] of previous) {
            if (!next.has(slot) && old.assigned.length)
                signalSlotChange(slot);
        }
        rootState(root).slots = next;
    }
};

const noteIterators = () => mh.mutationFlag(mutationFlags.iterators, liveIterators.size > 0);
const mutationUnobserved = () => !observers.length && !formReferrers.size && !liveRanges.size && !liveIterators.size && !topLayerOccupied() && !groupsDetails;
const childrenUnobserved = parent => mutationUnobserved()
    && !mh.needsReactions(parent, parent, true, customElementsPresent, extendsBuiltInElements);
const nodeUnobserved = (parent, node) => mutationUnobserved()
    && !mh.needsReactions(parent, node, false, customElementsPresent, extendsBuiltInElements);
let insertionWatchers = 0;
const insertionWatcher = { graphics: 1, tracks: 2 };
const watchInsertion = (watcher, active) => {
    insertionWatchers = active ? insertionWatchers | watcher : insertionWatchers & ~watcher;
    mh.mutationFlag(mutationFlags.insertions, insertionWatchers !== 0);
};
const announceInsertion = () => {
    if (insertionWatchers & insertionWatcher.graphics)
        requestPresentation();
    if (insertionWatchers & insertionWatcher.tracks)
        settleTracks();
};
const nodeDocument = node => mh.nodeType(node) === 9 ? node : mh.ownerDocument(node);
const insertionKind = { fragment: 1, attached: 2, foreign: 4, shadowed: 8 };
const placeNode = (parent, node, reference, recorded = true) => {
    if (reference === node)
        reference = mh.nextSibling(node);
    const kind = mh.insertionKind(parent, node);
    const fragment = (kind & insertionKind.fragment) !== 0, foreign = (kind & insertionKind.foreign) !== 0;
    const added = fragment ? children(node) : [node];
    if (!added.length)
        return;
    const former = foreign ? nodeDocument(node) : null;
    if (fragment) {
        detachIterators(added[0], added[added.length - 1]);
        const boundaries = !reachesRange(node, node) ? [] : added.map(child => ({ node: child, parent: node, index: rangeIndex(child) }));
        for (let index = boundaries.length; index > 0;)
            adjustRemovedRange(boundaries[--index]);
        if (observers.length)
            recordMutation(mutationRecord("childList", node, { removedNodes: added }));
    } else if (kind & insertionKind.attached)
        takeNode(node);
    const records = recorded && observers.length > 0;
    const previous = !records ? null : reference ? mh.previousSibling(reference) : mh.lastChild(parent);
    const roots = kind & insertionKind.shadowed ? rootsForSlotChanges(parent, node) : [];
    mh.insert(parent, node, reference, true);
    if (liveRanges.size)
        adjustInsertedRange(parent, added[0], added.length);
    if (roots.length)
        updateSlots(roots);
    if (records)
        recordMutation(mutationRecord("childList", parent, { addedNodes: added, previousSibling: previous, nextSibling: reference }));
    if (foreign) {
        const destination = nodeDocument(parent);
        for (const child of added)
            adopted(child, former, destination);
    }
    if (groupsDetails)
        settleDetails(added);
    for (const child of added)
        connected(child);
};
const takeNode = (node, recorded = true) => {
    const parent = mh.parent(node);
    const records = recorded && observers.length > 0;
    const previousSibling = records ? mh.previousSibling(node) : null;
    const nextSibling = records ? mh.nextSibling(node) : null;
    const roots = rootsForSlotChanges(parent);
    detachIterators(node, node);
    const boundary = rangeRemoval(parent, node);
    mh.remove(node);
    if (boundary)
        adjustRemovedRange(boundary);
    if (roots.length)
        updateSlots(roots);
    disconnected(node);
    if (records)
        recordMutation(mutationRecord("childList", parent, { removedNodes: [node], previousSibling, nextSibling }));
};
const insertNode = (parent, node, reference = null) => {
    if (insertionWatchers)
        announceInsertion();
    if (mutationUnobserved() && mh.insertPlainly(parent, node, reference))
        return node;
    node = ownNode(node, parent);
    mh.checkInsertion(parent, node, reference, false);
    withReactions(() => {
        placeNode(parent, node, reference);
        mh.runInsertedElements();
    });
    return node;
};
const removeNode = (node) => {
    if (!(mutationUnobserved() && mh.removePlainly(node)) && mh.parent(node))
        withReactions(() => takeNode(node));
    return node;
};
const replaceNode = (parent, node, old) => {
    if (insertionWatchers)
        announceInsertion();
    mh.checkInsertion(parent, node, old, true);
    let reference = mh.nextSibling(old);
    if (reference === node)
        reference = mh.nextSibling(node);
    if (nodeUnobserved(parent, old) && nodeUnobserved(parent, node)) {
        mh.remove(old);
        mh.insert(parent, node, reference);
        return;
    }
    withReactions(() => {
        const previousSibling = mh.previousSibling(old);
        const addedNodes = node === old || mh.nodeType(node) !== 11 ? [node] : children(node);
        takeNode(old, false);
        placeNode(parent, node, reference, false);
        if (observers.length)
            recordMutation(mutationRecord("childList", parent, { addedNodes, removedNodes: [old], previousSibling, nextSibling: reference }));
        mh.runInsertedElements();
    });
};
const replaceAllChildren = (parent, node) => {
    if (insertionWatchers)
        announceInsertion();
    if (mutationUnobserved() && mh.replaceChildrenPlainly(parent, node))
        return;
    withReactions(() => {
        const removedNodes = children(parent);
        const addedNodes = !node ? [] : mh.nodeType(node) === 11 ? children(node) : [node];
        for (const child of removedNodes)
            takeNode(child, false);
        if (node)
            placeNode(parent, node, null, false);
        if (observers.length && addedNodes.length + removedNodes.length)
            recordMutation(mutationRecord("childList", parent, { addedNodes, removedNodes }));
        mh.runInsertedElements();
    });
};

const disconnectedRoots = new WeakMap();
let disconnectedRootCount = 0;
const disconnectedOrder = root => {
    let order = disconnectedRoots.get(root);
    if (order === undefined)
        disconnectedRoots.set(root, order = ++disconnectedRootCount);
    return order;
};

class Node extends EventTarget {
    constructor() {
        super();
        throw new TypeError("Illegal constructor");
    }
    get baseURI() { return this.ownerDocument ? this.ownerDocument.baseURI : null; }
    get parentElement() {
        const parent = mh.parent(this);
        return parent && mh.nodeType(parent) === 1 ? parent : null;
    }
    get childNodes() { return liveChildren(this, "childNodes", false); }
    get isConnected() { return mh.nodeType(mh.composedRoot(this)) === 9; }
    get textContent() {
        const type = mh.nodeType(this);
        return type === 9 || type === 10 ? null : mh.getText(this);
    }
    set textContent(value) {
        const type = mh.nodeType(this);
        if (type === 9 || type === 10)
            return;
        if ((type === 1 || type === 11) && childrenUnobserved(this)) {
            mh.setText(this, value === null || value === undefined ? "" : String(value));
            return;
        }
        const removed = type === 1 || type === 11 ? children(this) : [];
        const roots = type === 1 || type === 11 ? rootsForSlotChanges(this) : [];
        if (this instanceof CharacterData) {
            replaceCharacterData(this, 0, this.length, value == null ? "" : String(value));
            return;
        }
        mh.setText(this, value === null || value === undefined ? "" : String(value));
        if (liveRanges.size) {
            for (let i = removed.length; i > 0;)
                adjustRemovedRange({ node: removed[--i], parent: this, index: i });
        }
        updateSlots(roots);
        for (const child of removed)
            disconnected(child);
        if (observers.length) {
            const added = children(this);
            if (added.length + removed.length)
                recordMutation(mutationRecord("childList", this, { removedNodes: removed, addedNodes: added }));
        }
    }
    get nodeValue() {
        const type = mh.nodeType(this);
        return type === 3 || type === 4 || type === 7 || type === 8 ? mh.getText(this) : null;
    }
    set nodeValue(value) {
        const type = mh.nodeType(this);
        if (type === 3 || type === 4 || type === 7 || type === 8)
            this.textContent = value;
    }
    hasChildNodes() { return mh.firstChild(this) !== null; }
    appendChild(node) {
        return insertNode(this, node, null);
    }
    insertBefore(node, reference) {
        if (arguments.length < 2)
            throw new TypeError("Two nodes are required.");
        if (reference != null && !isNode(reference))
            throw new TypeError("parameter 2 is not of type 'Node'");
        return insertNode(this, node, reference ?? null);
    }
    removeChild(node) {
        if (!isNode(node))
            throw new TypeError("parameter 1 is not of type 'Node'");
        if (mh.parent(node) !== this)
            throw domException("The node to be removed is not a child of this node.", "NotFoundError");
        return removeNode(node);
    }
    replaceChild(node, old) {
        if (arguments.length < 2 || !isNode(old))
            throw new TypeError("Two nodes are required.");
        replaceNode(this, ownNode(node, this), old);
        return old;
    }
    cloneNode(deep) {
        if (this instanceof ShadowRoot)
            throw domException("A shadow root cannot be cloned.", "NotSupportedError");
        const copy = mh.clone(this, !!deep);
        if (this instanceof Document || !(this instanceof Node) && this.nodeType === 9)
            state(copy).documentURL = this.URL;
        connected(copy, true);
        return copy;
    }
    contains(other) {
        return other === this || mh.contains(this, other);
    }
    getRootNode(options) { return mh.composedRoot(this, !!(options && options.composed)); }
    isSameNode(other) { return this === other; }
    isEqualNode(other) {
        if (!arguments.length || (other != null && !isNode(other) && !(other instanceof Attr)))
            throw new TypeError("A node or null is required.");
        return mh.nodesEqual(this, other);
    }
    compareDocumentPosition(other) {
        if (!isNode(other))
            throw new TypeError("A node is required.");
        if (other === this)
            return 0;
        if (this.contains(other))
            return 20;
        if (other.contains(this))
            return 10;
        const ancestors = (node) => {
            const chain = [];
            for (; node; node = mh.parent(node))
                chain.unshift(node);
            return chain;
        };
        const ownAttribute = this instanceof Attr ? this : null;
        const otherAttribute = other instanceof Attr ? other : null;
        const own = ownAttribute ? ownAttribute.ownerElement ?? this : this;
        const against = otherAttribute ? otherAttribute.ownerElement ?? other : other;
        if (ownAttribute && otherAttribute && own === against) {
            const attributes = mh.attributes(own);
            return 32 | (attributes.indexOf(ownAttribute) < attributes.indexOf(otherAttribute) ? 4 : 2);
        }
        if (ownAttribute || otherAttribute) {
            if (own === against || own.contains(against))
                return ownAttribute && own !== against ? own.compareDocumentPosition(against) & 6 : 20;
            if (against.contains(own))
                return otherAttribute ? against.compareDocumentPosition(own) & 4 ? 2 : 4 : 10;
        }
        const mine = ancestors(own);
        const theirs = ancestors(against);
        if (mine[0] !== theirs[0])
            return 1 | 32 | (disconnectedOrder(mine[0]) < disconnectedOrder(theirs[0]) ? 4 : 2);
        let depth = 0;
        while (mine[depth] === theirs[depth])
            ++depth;
        for (let sibling = mh.nextSibling(mine[depth]); sibling; sibling = mh.nextSibling(sibling)) {
            if (sibling === theirs[depth])
                return 4;
        }
        return 2;
    }
    normalize() {
        for (let node = mh.nextShown(this, this, 4); node;) {
            const next = mh.nextShown(this, node, 4);
            let length = node.length;
            if (!length) {
                removeNode(node);
                node = next;
                continue;
            }
            const merged = [];
            for (let sibling = mh.nextSibling(node); sibling && mh.nodeType(sibling) === 3; sibling = mh.nextSibling(sibling))
                merged.push(sibling);
            if (!merged.length) {
                node = next;
                continue;
            }
            const following = mh.nextShown(this, merged[merged.length - 1], 4);
            const data = merged.map(sibling => sibling.data).join("");
            if (data)
                replaceCharacterData(node, length, 0, data);
            if (liveRanges.size) {
                for (const sibling of merged) {
                    const start = length, parent = mh.parent(sibling), index = rangeIndex(sibling);
                    updateLiveRanges(point => point.node === sibling ? { node, offset: start + point.offset }
                        : point.node === parent && point.offset === index ? { node, offset: start } : point);
                    length += sibling.length;
                }
            }
            merged.forEach(removeNode);
            node = following;
        }
    }
    lookupPrefix(namespace) {
        if (!arguments.length)
            throw new TypeError("A namespace is required.");
        const wanted = optionalNamespace(namespace);
        if (wanted === null)
            return null;
        for (let element = namespaceElement(this); element; element = element.parentElement) {
            if (element.namespaceURI === wanted && element.prefix !== null)
                return element.prefix;
            for (const attribute of mh.attributes(element)) {
                if (attribute.prefix === "xmlns" && attribute.value === wanted)
                    return attribute.localName;
            }
        }
        return null;
    }
    lookupNamespaceURI(prefix) {
        if (!arguments.length)
            throw new TypeError("A prefix is required.");
        return locateNamespace(this, optionalNamespace(prefix));
    }
    isDefaultNamespace(namespace) {
        if (!arguments.length)
            throw new TypeError("A namespace is required.");
        return locateNamespace(this, null) === optionalNamespace(namespace);
    }
}
const namespaceElement = node => {
    switch (mh.nodeType(node)) {
    case 1: return node;
    case 2: return node.ownerElement;
    case 9: return node.documentElement;
    case 10:
    case 11: return null;
    default: return node.parentElement;
    }
};
const locateNamespace = (node, prefix) => {
    const start = namespaceElement(node);
    if (start && prefix === "xml")
        return xmlNamespace;
    if (start && prefix === "xmlns")
        return xmlnsNamespace;
    for (let element = start; element; element = element.parentElement) {
        if (element.namespaceURI !== null && element.prefix === prefix)
            return element.namespaceURI;
        for (const attribute of mh.attributes(element)) {
            if (attribute.namespaceURI === xmlnsNamespace && (prefix === null ? attribute.prefix === null && attribute.localName === "xmlns"
                : attribute.prefix === "xmlns" && attribute.localName === prefix))
                return attribute.value || null;
        }
    }
    return null;
};
const elementAccessors = new Set(["firstElementChild", "lastElementChild", "nextElementSibling", "previousElementSibling", "childElementCount"]);
for (const [name, get] of Object.entries(mh.nodeAccessors))
    if (!elementAccessors.has(name))
        Object.defineProperty(Node.prototype, name, { get, enumerable: false, configurable: true });
for (const [name, value] of [["ELEMENT_NODE", 1], ["ATTRIBUTE_NODE", 2], ["TEXT_NODE", 3], ["CDATA_SECTION_NODE", 4], ["ENTITY_REFERENCE_NODE", 5], ["ENTITY_NODE", 6], ["PROCESSING_INSTRUCTION_NODE", 7], ["COMMENT_NODE", 8], ["DOCUMENT_NODE", 9], ["DOCUMENT_TYPE_NODE", 10], ["DOCUMENT_FRAGMENT_NODE", 11], ["NOTATION_NODE", 12], ["DOCUMENT_POSITION_DISCONNECTED", 1], ["DOCUMENT_POSITION_PRECEDING", 2], ["DOCUMENT_POSITION_FOLLOWING", 4], ["DOCUMENT_POSITION_CONTAINS", 8], ["DOCUMENT_POSITION_CONTAINED_BY", 16], ["DOCUMENT_POSITION_IMPLEMENTATION_SPECIFIC", 32]]) {
    Object.defineProperty(Node, name, { value, writable: false, enumerable: true, configurable: false });
    Object.defineProperty(Node.prototype, name, { value, writable: false, enumerable: true, configurable: false });
}

const parentNodeMixin = {
    get children() { return liveChildren(this, "children", true); },
    append(...nodes) { if (nodes.length) insertNode(this, toFragment(nodes, this.ownerDocument || this), null); },
    prepend(...nodes) { if (nodes.length) insertNode(this, toFragment(nodes, this.ownerDocument || this), mh.firstChild(this)); },
    replaceChildren(...nodes) {
        const node = nodes.length ? toFragment(nodes, this.ownerDocument || this) : null;
        if (node)
            mh.checkInsertion(this, node, null, false);
        replaceAllChildren(this, node);
    },
    querySelector(selector) {
        if (!arguments.length) throw new TypeError("A selector is required.");
        return mh.query(this, String(selector));
    },
    querySelectorAll(selector) {
        if (!arguments.length) throw new TypeError("A selector is required.");
        return mh.queryCollection(this, `${selector}`, NodeList.prototype);
    },
    getElementsByTagName(name) {
        if (!arguments.length) throw new TypeError("A tag name is required.");
        return descendantList(this, "tagName", `${name}`);
    },
    getElementsByTagNameNS(namespace, name) {
        if (arguments.length < 2) throw new TypeError("A namespace and a local name are required.");
        const ns = namespace == null ? null : `${namespace}` || null;
        return createCollection(HTMLCollection.prototype, collectionKinds.tagNameNS, true, this, `${name}`, ns);
    },
    getElementsByClassName(names) {
        if (!arguments.length) throw new TypeError("A class name is required.");
        return descendantList(this, "className", `${names}`);
    },
};
const childNodeMixin = {
    remove() { removeNode(this); },
    before(...nodes) {
        const parent = mh.parent(this);
        if (!parent || !nodes.length)
            return;
        let previous = mh.previousSibling(this);
        while (previous && nodes.includes(previous))
            previous = mh.previousSibling(previous);
        const node = toFragment(nodes, parent.ownerDocument || parent);
        const next = previous ? mh.nextSibling(previous) : mh.firstChild(parent);
        insertNode(parent, node, next);
    },
    after(...nodes) {
        const parent = mh.parent(this);
        if (!parent || !nodes.length)
            return;
        let next = mh.nextSibling(this);
        while (next && nodes.includes(next))
            next = mh.nextSibling(next);
        insertNode(parent, toFragment(nodes, parent.ownerDocument || parent), next);
    },
    replaceWith(...nodes) {
        const parent = mh.parent(this);
        if (!parent)
            return;
        let next = mh.nextSibling(this);
        while (next && nodes.includes(next))
            next = mh.nextSibling(next);
        const node = toFragment(nodes, parent.ownerDocument || parent);
        if (mh.parent(this) === parent)
            replaceNode(parent, node, this);
        else
            insertNode(parent, node, next);
    },
};
for (const [name, target] of [["firstElementChild", parentNodeMixin], ["lastElementChild", parentNodeMixin], ["childElementCount", parentNodeMixin], ["nextElementSibling", childNodeMixin], ["previousElementSibling", childNodeMixin]])
    Object.defineProperty(target, name, { get: mh.nodeAccessors[name], enumerable: true, configurable: true });


const checkDataOffset = (data, offset) => {
    if (offset > data.length)
        throw domException("The offset exceeds the length of the data.", "IndexSizeError");
};
const replaceCharacterData = (node, offset, count, value) => {
    const data = node.data;
    checkDataOffset(data, offset);
    const removed = Math.min(count, data.length - offset);
    mh.setText(node, data.slice(0, offset) + value + data.slice(offset + removed));
    adjustCharacterRange(node, offset, removed, value.length);
    if (observers.length)
        recordMutation(mutationRecord("characterData", node, { oldValue: data }));
};

class CharacterData extends Node {
    get data() { return mh.getText(this); }
    set data(value) { replaceCharacterData(this, 0, this.length, value === null ? "" : `${value}`); }
    get length() { return mh.getText(this).length; }
    appendData(value) {
        if (!arguments.length)
            throw new TypeError("Data is required");
        const text = `${value}`;
        replaceCharacterData(this, this.length, 0, text);
    }
    substringData(offset, count) {
        if (arguments.length < 2)
            throw new TypeError("An offset and count are required");
        const start = offset >>> 0;
        const length = count >>> 0;
        const data = this.data;
        checkDataOffset(data, start);
        return data.slice(start, start + length);
    }
    insertData(offset, value) {
        if (arguments.length < 2)
            throw new TypeError("An offset and data are required");
        replaceCharacterData(this, offset >>> 0, 0, `${value}`);
    }
    deleteData(offset, count) {
        if (arguments.length < 2)
            throw new TypeError("An offset and count are required");
        replaceCharacterData(this, offset >>> 0, count >>> 0, "");
    }
    replaceData(offset, count, value) {
        if (arguments.length < 3)
            throw new TypeError("An offset, count, and data are required");
        replaceCharacterData(this, offset >>> 0, count >>> 0, `${value}`);
    }
}
mixin(CharacterData.prototype, childNodeMixin);
class Text extends CharacterData {
    constructor(data = "") {
        const node = mh.createText(`${data}`);
        if (new.target !== Text)
            Object.setPrototypeOf(node, new.target.prototype);
        return node;
    }
    get wholeText() {
        let first = this;
        for (let sibling = this; sibling instanceof Text; sibling = mh.previousSibling(sibling))
            first = sibling;
        let text = "";
        for (let sibling = first; sibling instanceof Text; sibling = mh.nextSibling(sibling))
            text += sibling.data;
        return text;
    }
    splitText(offset) {
        if (!arguments.length)
            throw new TypeError("An offset is required");
        const start = offset >>> 0;
        const data = this.data;
        checkDataOffset(data, start);
        const tail = this.nodeType === 4 ? this.cloneNode(false) : this.ownerDocument.createTextNode(data.slice(start));
        if (this.nodeType === 4)
            tail.data = data.slice(start);
        const parent = mh.parent(this);
        if (parent) {
            const index = rangeIndex(this) + 1;
            insertNode(parent, tail, mh.nextSibling(this));
            updateLiveRanges(point => {
                if (point.node === this && point.offset > start)
                    return { node: tail, offset: point.offset - start };
                if (point.node === parent && point.offset === index)
                    return { node: parent, offset: index + 1 };
                return point;
            });
        }
        replaceCharacterData(this, start, data.length - start, "");
        return tail;
    }
}
class CDATASection extends Text {
    constructor() { throw new TypeError("Illegal constructor"); }
}
class ProcessingInstruction extends CharacterData {
    get target() { return mh.nodeName(this); }
    get sheet() { return elementSheet(this); }
}
class Comment extends CharacterData {
    constructor(data = "") {
        const node = mh.createComment(`${data}`);
        if (new.target !== Comment)
            Object.setPrototypeOf(node, new.target.prototype);
        return node;
    }
}
class DocumentType extends Node {
    get name() { return mh.nodeName(this); }
    get publicId() { return mh.documentTypeId(this, false); }
    get systemId() { return mh.documentTypeId(this, true); }
}
mixin(DocumentType.prototype, { remove: childNodeMixin.remove, before: childNodeMixin.before, after: childNodeMixin.after, replaceWith: childNodeMixin.replaceWith });
class DocumentFragment extends Node {
    constructor() { return mh.createFragment(document); }
    getElementById(id) {
        if (!arguments.length) throw new TypeError("An identifier is required.");
        id = `${id}`;
        return id ? mh.query(this, "#" + CSS.escape(id)) : null;
    }
}
const { getElementsByTagName, getElementsByTagNameNS, getElementsByClassName, ...fragmentParentMethods } = Object.getOwnPropertyDescriptors(parentNodeMixin);
Object.defineProperties(DocumentFragment.prototype, fragmentParentMethods);

const xmlNamespace = "http://www.w3.org/XML/1998/namespace";
const xmlnsNamespace = "http://www.w3.org/2000/xmlns/";
const xhtmlNamespace = "http://www.w3.org/1999/xhtml";
const htmlVoidElements = new Set(["area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "param", "source", "track", "wbr"]);
const xmlEscape = (value, attribute) => {
    const characters = attribute ? /[&<>"\t\n\r]/g : /[&<>]/g;
    return value.replace(characters, character => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;",
        "\t": "&#9;", "\n": "&#10;", "\r": "&#13;" })[character]);
};
const xmlDocument = node => {
    const type = (node.ownerDocument ?? node).contentType;
    return type !== "text/html" && (type.endsWith("/xml") || type.endsWith("+xml"));
};
const serializeXml = (node, onlyChildren = false, requireWellFormed = false) => {
    let nextPrefix = 1;
    const output = [];
    const initial = new Map([[xmlNamespace, ["xml"]]]);
    const fail = () => { throw domException("The node cannot be serialized as XML.", "InvalidStateError"); };
    const characters = value => {
        if (requireWellFormed && /[^\u0009\u000a\u000d\u0020-\ud7ff\ue000-\ufffd\u{10000}-\u{10ffff}]/u.test(value)) fail();
        return value;
    };
    const attributeValue = value => xmlEscape(characters(value), true);
    const walk = (node, inherited, prefixes) => {
        switch (node.nodeType) {
        case 1: {
            if (requireWellFormed && (node.localName.includes(":") || !mh.xmlNameValid(node.localName))) fail();
            const map = new Map(Array.from(prefixes, ([ns, values]) => [ns, values.slice()]));
            const local = new Map();
            const attrs = Array.from(node.attributes);
            const ns = node.namespaceURI;
            let localDefault = null;
            const add = (ns, prefix) => {
                for (const [otherNamespace, candidates] of map) {
                    if (otherNamespace !== ns)
                        map.set(otherNamespace, candidates.filter(value => value !== prefix));
                }
                const values = map.get(ns) ?? [];
                values.push(prefix);
                map.set(ns, values);
            };
            const preferred = (ns, prefix) => {
                const values = map.get(ns);
                return values?.length ? values.includes(prefix) ? prefix : values[values.length - 1] : null;
            };
            const generated = ns => {
                let prefix;
                do { prefix = "ns" + nextPrefix++; } while (Array.from(map.values()).some(values => values.includes(prefix)));
                add(ns, prefix);
                return prefix;
            };
            for (const attr of attrs) {
                if (attr.namespaceURI !== xmlnsNamespace) continue;
                if (attr.prefix === null) { localDefault = attr.value; continue; }
                const value = attr.value || null;
                if (value === xmlNamespace || map.get(value)?.includes(attr.localName)) continue;
                add(value, attr.localName);
                local.set(attr.localName, attr.value);
            }
            let name = node.localName;
            let childNamespace = inherited;
            let ignoreDefault = false;
            const declaration = (prefix, value) => output.push(prefix ? " xmlns:" + prefix : " xmlns", '="', attributeValue(value ?? ""), '"');
            output.push("<");
            if (inherited === ns) {
                ignoreDefault = localDefault !== null;
                if (ns === xmlNamespace) name = "xml:" + name;
                output.push(name);
            } else {
                let prefix = node.prefix;
                let candidate = preferred(ns, prefix);
                if (prefix === "xmlns") { if (requireWellFormed) fail(); candidate = prefix; }
                if (candidate !== null) {
                    name = candidate + ":" + name;
                    if (localDefault !== null && localDefault !== xmlNamespace) childNamespace = localDefault || null;
                    output.push(name);
                } else if (prefix !== null) {
                    if (local.has(prefix)) prefix = generated(ns);
                    add(ns, prefix);
                    name = prefix + ":" + name;
                    output.push(name);
                    declaration(prefix, ns);
                    if (localDefault !== null) childNamespace = localDefault || null;
                } else if (localDefault === null || localDefault !== (ns ?? "")) {
                    ignoreDefault = true;
                    childNamespace = ns;
                    output.push(name);
                    declaration("", ns);
                } else {
                    childNamespace = ns;
                    output.push(name);
                }
            }
            const names = new Set();
            for (const attr of attrs) {
                const attrNamespace = attr.namespaceURI;
                const key = JSON.stringify([attrNamespace, attr.localName]);
                if (requireWellFormed && names.has(key)) fail();
                names.add(key);
                let candidate = null;
                if (attrNamespace !== null) {
                    candidate = preferred(attrNamespace, attr.prefix);
                    if (attrNamespace === xmlnsNamespace) {
                        if (attr.value === xmlNamespace || (attr.prefix === null && ignoreDefault)
                            || (attr.prefix !== null && (!local.has(attr.localName) || local.get(attr.localName) !== attr.value)
                                && map.get(attr.value || null)?.includes(attr.localName))) continue;
                        if (requireWellFormed && (attr.value === xmlnsNamespace || (attr.prefix !== null && attr.value === ""))) fail();
                        if (attr.prefix === "xmlns") candidate = "xmlns";
                    } else if (candidate === null) {
                        candidate = attr.prefix !== null && !local.has(attr.prefix) && !Array.from(map.values()).some(values => values.includes(attr.prefix))
                            ? attr.prefix : generated(attrNamespace);
                        add(attrNamespace, candidate);
                        local.set(candidate, attrNamespace ?? "");
                        declaration(candidate, attrNamespace);
                    }
                }
                if (requireWellFormed && (attr.localName.includes(":") || !mh.xmlNameValid(attr.localName)
                    || (attr.localName === "xmlns" && attrNamespace === null))) fail();
                output.push(" ", candidate === null ? attr.localName : candidate + ":" + attr.localName,
                    '="', attributeValue(attr.value), '"');
            }
            const content = ns === xhtmlNamespace && node.localName === "template" && node.content ? node.content : node;
            if (!content.firstChild && ns !== xhtmlNamespace) output.push("/>");
            else if (!content.firstChild && htmlVoidElements.has(node.localName)) output.push(" />");
            else {
                output.push(">");
                for (const child of content.childNodes) walk(child, childNamespace, map);
                output.push("</", name, ">");
            }
            break;
        }
        case 2: break;
        case 3: output.push(xmlEscape(characters(node.data), false)); break;
        case 4: output.push("<![CDATA[", node.data, "]]>"); break;
        case 7:
            if (requireWellFormed && (node.target.includes(":") || /^xml$/i.test(node.target) || node.data.includes("?>"))) fail();
            output.push("<?", node.target, " ", characters(node.data), "?>");
            break;
        case 8:
            if (requireWellFormed && (node.data.includes("--") || node.data.endsWith("-"))) fail();
            output.push("<!--", characters(node.data), "-->");
            break;
        case 9:
            if (requireWellFormed && !node.documentElement) fail();
        case 11:
            for (const child of node.childNodes) walk(child, inherited, prefixes);
            break;
        case 10: {
            const quote = value => (value.includes('"') ? "'" + value + "'" : '"' + value + '"');
            if (requireWellFormed && (/[^\r\n a-zA-Z0-9\-'()+,./:=?;!*#@$_%]/.test(node.publicId)
                || (node.systemId.includes('"') && node.systemId.includes("'")))) fail();
            characters(node.systemId);
            output.push("<!DOCTYPE ", node.name);
            if (node.publicId) output.push(" PUBLIC ", quote(node.publicId));
            else if (node.systemId) output.push(" SYSTEM");
            if (node.systemId) output.push(" ", quote(node.systemId));
            output.push(">");
            break;
        }
        default: throw new TypeError("The value is not an XML node.");
        }
    };
    if (onlyChildren) {
        for (const child of node.childNodes) walk(child, null, initial);
    } else walk(node, null, initial);
    return output.join("");
};
class XMLSerializer {
    serializeToString(node) {
        if (!isNode(node)) throw new TypeError("Expected a Node.");
        return serializeXml(node);
    }
}
const parseContextFragment = (context, value, runsScripts = false) => {
    if (!xmlDocument(context)) return mh.parseFragment(context, value, runsScripts);
    const bindings = new Map();
    const seen = new Set();
    for (let element = context; element instanceof Element; element = element.parentElement) {
        for (const attr of element.attributes) {
            if (attr.namespaceURI === xmlnsNamespace) {
                const prefix = attr.prefix === "xmlns" ? attr.localName : "";
                if (!seen.has(prefix)) {
                    seen.add(prefix);
                    bindings.set(prefix, attr.value);
                }
            }
        }
        const prefix = element.prefix ?? "";
        if (element.namespaceURI && !seen.has(prefix)) {
            seen.add(prefix);
            bindings.set(prefix, element.namespaceURI);
        }
    }
    let wrapper = "<mh-fragment";
    for (const [prefix, value] of bindings) {
        if (prefix === "xml" || prefix === "xmlns") continue;
        wrapper += (prefix ? " xmlns:" + prefix : " xmlns") + '="' + xmlEscape(value, true) + '"';
    }
    return mh.parseXmlFragment(context, wrapper + ">" + value + "</mh-fragment>");
};
const replaceInnerHTML = (container, value) => {
    if (!xmlDocument(container) && childrenUnobserved(container)) {
        mh.setInnerHtml(container, value === null ? "" : `${value}`);
        if (mh.hasSlots() && mh.firstChild(container))
            updateSlots(rootsForSlotChanges(container));
        if (customElementRegistry.size && mh.ownerDocument(container) === document)
            upgradeAll(mh.customElements(container, true, extendsBuiltInElements));
        return;
    }
    const target = container instanceof Element && container.localName === "template" && container.namespaceURI === "http://www.w3.org/1999/xhtml" ? container.content : container;
    const removed = children(target);
    const markup = value === null ? "" : `${value}`;
    if (xmlDocument(container)) {
        const fragment = parseContextFragment(container instanceof ShadowRoot ? container.host : container, markup);
        for (const child of removed) mh.remove(child);
        mh.insert(target, fragment, null);
    } else {
        mh.setInnerHtml(container, markup);
    }
    if (liveRanges.size) {
        for (let i = removed.length; i > 0;)
            adjustRemovedRange({ node: removed[--i], parent: target, index: i });
    }
    updateSlots(rootsForSlotChanges(target));
    const added = children(target);
    for (const child of removed)
        disconnected(child);
    if (groupsDetails)
        settleDetails(added);
    if (target === container)
        for (const child of added)
            connected(child, true);
    if (observers.length)
        recordMutation(mutationRecord("childList", target, { removedNodes: removed, addedNodes: added }));
};

class ShadowRoot extends DocumentFragment {
    get host() { return mh.shadowHost(this); }
    get mode() { return rootState(this).mode; }
    get delegatesFocus() { return rootState(this).delegatesFocus; }
    get slotAssignment() { return mh.shadowFlags(this) & 32 ? "manual" : "named"; }
    get clonable() { return rootState(this).clonable; }
    get serializable() { return rootState(this).serializable; }
    get activeElement() { return activeElement && isInDocument(activeElement) && withinShadow(activeElement, this) ? retarget(activeElement, this) : null; }
    elementFromPoint(x, y) { return elementAtPoint(this, arguments); }
    elementsFromPoint(x, y) { return elementsAtPoint(this, arguments); }
    get innerHTML() { return xmlDocument(this) ? serializeXml(this, true, true) : mh.innerHtml(this); }
    set innerHTML(value) { replaceInnerHTML(this, value); }
    get adoptedStyleSheets() { return adoptedStylesheets(this); }
    set adoptedStyleSheets(value) { setAdoptedStyleSheets(this, value); }
}
installHandlers(ShadowRoot.prototype, ["slotchange"]);

const exposedSlot = (node) => {
    const slot = mh.assignedSlot(node);
    return slot && rootState(slot.getRootNode()).mode === "open" ? slot : null;
};
getter(Text.prototype, "assignedSlot", function () { return exposedSlot(this); });

const supportedTokens = {
    link: ["alternate", "dns-prefetch", "modulepreload", "preconnect", "prefetch", "preload", "stylesheet"],
    rel: ["noopener", "noreferrer", "opener"],
    sandbox: ["allow-same-origin", "allow-scripts", "allow-forms", "allow-modals", "allow-popups", "allow-popups-to-escape-sandbox", "allow-downloads", "allow-top-navigation", "allow-top-navigation-by-user-activation"],
};
const tokenEdits = { toggle: 0, list: 0, add: 1, remove: 2, replace: 3, validate: 4 };
const tokenErrors = { empty: 1, whitespace: 2 };
const tokenListKey = Symbol();
class DOMTokenList extends function (list) { return list; } {
    #element;
    #attribute;
    constructor(key, element, attribute) {
        if (key !== tokenListKey)
            throw new TypeError("Illegal constructor");
        super(createCollection(DOMTokenList.prototype, collectionKinds.reader, false, () => mh.editTokens(element, attribute, tokenEdits.list)));
        this.#element = element;
        this.#attribute = attribute;
    }
    #tokens() { return mh.editTokens(this.#element, this.#attribute, tokenEdits.list); }
    #edit(kind, tokens) {
        const value = mh.editTokens(this.#element, this.#attribute, kind, tokens);
        if (value === tokenErrors.empty)
            throw domException("The token provided must not be empty.", "SyntaxError");
        if (value === tokenErrors.whitespace)
            throw domException("The token provided contains HTML space characters, which are not valid in tokens.", "InvalidCharacterError");
        if (value === undefined)
            return false;
        setAttribute(this.#element, this.#attribute, value);
        return true;
    }
    supports(token) {
        const tokens = supportedTokens[this.#attribute === "rel" && this.#element instanceof htmlClasses.HTMLLinkElement ? "link" : this.#attribute];
        if (!arguments.length || !tokens)
            throw new TypeError(`Failed to execute 'supports' on 'DOMTokenList': the '${this.#attribute}' attribute has no supported tokens.`);
        return tokens.includes(asciiLower(`${token}`));
    }
    get length() { return this.#tokens().length; }
    get value() { return mh.getAttribute(this.#element, this.#attribute) || ""; }
    set value(value) { setAttribute(this.#element, this.#attribute, `${value}`); }
    item(index) {
        if (!arguments.length) throw new TypeError("An index is required.");
        return this.#tokens()[index >>> 0] ?? null;
    }
    contains(token) {
        if (!arguments.length) throw new TypeError("A token is required.");
        return mh.hasToken(this.#element, this.#attribute, `${token}`);
    }
    #editOne(kind, token, force) { return mh.editToken(this.#element, this.#attribute, kind, token, force); }
    add(...tokens) {
        if (tokens.length !== 1 || this.#editOne(tokenEdits.add, tokens[0] = `${tokens[0]}`) === null)
            this.#edit(tokenEdits.add, tokens);
    }
    remove(...tokens) {
        if (tokens.length !== 1 || this.#editOne(tokenEdits.remove, tokens[0] = `${tokens[0]}`) === null)
            this.#edit(tokenEdits.remove, tokens);
    }
    toggle(token, force) {
        if (!arguments.length) throw new TypeError("A token is required.");
        token = `${token}`;
        const toggled = this.#editOne(tokenEdits.toggle, token, force);
        if (toggled !== null)
            return toggled;
        const present = mh.hasToken(this.#element, this.#attribute, token);
        const wanted = force === undefined ? !present : !!force;
        this.#edit(wanted === present ? tokenEdits.validate : wanted ? tokenEdits.add : tokenEdits.remove, [token]);
        return wanted;
    }
    replace(token, replacement) {
        if (arguments.length < 2) throw new TypeError("Two tokens are required.");
        return this.#edit(tokenEdits.replace, [`${token}`, `${replacement}`]);
    }
    toString() { return this.value; }
}
Object.setPrototypeOf(DOMTokenList.prototype, Object.prototype);
for (const name of ["entries", "keys", "values", "forEach"])
    Object.defineProperty(DOMTokenList.prototype, name, { value: Array.prototype[name], writable: true, enumerable: true, configurable: true });
Object.defineProperty(DOMTokenList.prototype, Symbol.iterator, { value: Array.prototype.values, writable: true, configurable: true });
Object.defineProperty(DOMTokenList.prototype, Symbol.toStringTag, { value: "DOMTokenList", configurable: true });
const tokenLists = new WeakMap();
const tokenList = (element, attribute) => {
    let lists = tokenLists.get(element);
    if (!lists)
        tokenLists.set(element, lists = new Map());
    let list = lists.get(attribute);
    if (!list)
        lists.set(attribute, list = new DOMTokenList(tokenListKey, element, attribute));
    return list;
};
const defineTokenList = (prototype, property, attribute) => Object.defineProperty(prototype, property, {
    get() { return tokenList(this, attribute); },
    set(value) { setAttribute(this, attribute, `${value}`); },
    enumerable: true,
    configurable: true,
});

const kebabNames = new Map();
const camelToKebab = (name) => {
    if (name.startsWith("--"))
        return name;
    let kebab = kebabNames.get(name);
    if (kebab === undefined) {
        kebab = name.replace(/^(webkit|moz|ms)(?=[A-Z])/, "-$1").replace(/[A-Z]/g, (letter) => "-" + letter.toLowerCase()).replace(/^css-?float$/, "float").replace(/^-?css-float$/, "float");
        if (kebabNames.size < 1024)
            kebabNames.set(name, kebab);
    }
    return kebab;
};
const kebabToCamel = (name) => name.replace(/^-(webkit|moz|ms)-/, "$1-").replace(/-([a-z])/g, (match, letter) => letter.toUpperCase());

const styleProperties = new Map();
class StyleProperty {
    #longhandNames;
    #shorthandNames;
    #longhands;
    #shorthands;
    constructor(name, longhands, shorthands, group, logical, custom, id) {
        this.name = name;
        this.id = id;
        this.isShorthand = longhands.length > 0;
        this.group = group;
        this.logical = logical;
        this.custom = custom;
        this.#longhandNames = longhands;
        this.#shorthandNames = shorthands;
    }
    get longhands() { return this.#longhands ??= this.#longhandNames.map(styleProperty); }
    get shorthands() { return this.#shorthands ??= this.#shorthandNames.map(styleProperty); }
}
const styleProperty = (name) => {
    name = `${name}`;
    let property = styleProperties.get(name);
    if (property !== undefined)
        return property;
    if (name.startsWith("--"))
        property = new StyleProperty(name, [], [], 0, false, true, -1);
    else {
        const found = mh.styleProperty(name);
        if (found && found[0] !== name)
            property = styleProperty(found[0]);
        else
            property = found && new StyleProperty(name, found[1], found[2], found[3], found[4], false, found[5]);
    }
    if (styleProperties.size < 2048 || (property && !property.custom))
        styleProperties.set(name, property);
    return property;
};
const readDeclarations = (text) => {
    const list = [];
    if (!text)
        return list;
    const parts = text.split("\0");
    for (let index = 0; index < parts.length; index += 5)
        list.push({ property: styleProperty(parts[index]), value: parts[index + 1], priority: parts[index + 2], shorthand: parts[index + 3], whole: parts[index + 4], given: "" });
    return list;
};
const parseDeclarations = (text) => text ? readDeclarations(mh.styleDeclarations(text, mh.documentMode(document))) : [];
const wideKeywords = new Set(["initial", "inherit", "unset", "revert", "revert-layer"]);
const isDeclarationOf = (entry, property) => entry.property === property || (property.custom && entry.property.name === property.name);
const findDeclaration = (list, property) => {
    for (let index = list.length - 1; index >= 0; --index) {
        if (isDeclarationOf(list[index], property))
            return list[index];
    }
};
const longhandDeclarations = (list, property) => {
    const { longhands } = property;
    if (longhands.length > list.length)
        return null;
    const found = [];
    for (const longhand of longhands) {
        const entry = findDeclaration(list, longhand);
        if (!entry || (found.length && entry.priority !== found[0].priority))
            return null;
        found.push(entry);
    }
    return found;
};
const joinDeclarations = (property, entries) => {
    const [{ shorthand, whole }] = entries;
    if (entries.some(entry => entry.shorthand))
        return shorthand === property.name && entries.every(entry => entry.shorthand === shorthand && entry.whole === whole) ? whole : "";
    const values = entries.map(entry => entry.value);
    if (values.some(value => wideKeywords.has(value)))
        return values.every(value => value === values[0]) ? values[0] : "";
    return mh.styleShorthand(property.name, ...values);
};
const declarationValue = (list, property) => {
    if (!property.isShorthand)
        return findDeclaration(list, property)?.value ?? "";
    const entries = longhandDeclarations(list, property);
    return entries ? joinDeclarations(property, entries) : "";
};
const appendDeclaration = (text, name, value, priority) => `${text && " "}${name}:${value && " "}${value}${priority && " !important"};`;
let serializedShorthand = false;
const serializeDeclarations = (list) => {
    let text = "", written = null;
    for (const entry of list) {
        const { property, value, priority } = entry;
        if (written !== null && written.has(property))
            continue;
        let joined = "";
        if (list.length > 1) {
            for (const shorthand of property.shorthands) {
                const { longhands } = shorthand;
                if (longhands.length > list.length || (written !== null && longhands.some(longhand => written.has(longhand))))
                    continue;
                const entries = longhandDeclarations(list, shorthand);
                joined = entries === null ? "" : joinDeclarations(shorthand, entries);
                if (!joined)
                    continue;
                text += appendDeclaration(text, shorthand.name, joined, priority);
                written ??= new Set();
                for (const longhand of longhands)
                    written.add(longhand);
                break;
            }
        }
        if (!joined)
            text += appendDeclaration(text, property.name, value, priority);
    }
    serializedShorthand = written !== null;
    return text;
};
const placeDeclaration = (list, entry) => {
    const { property } = entry;
    let index = 0;
    while (index < list.length && !isDeclarationOf(list[index], property))
        ++index;
    if (index === list.length) {
        list.push(entry);
        return true;
    }
    const { group, logical } = property;
    if (group) {
        for (let later = index + 1; later < list.length; ++later) {
            const other = list[later].property;
            if (other.group === group && other.logical !== logical) {
                list.splice(index, 1);
                list.push(entry);
                return true;
            }
        }
    }
    const old = list[index];
    if (old.value === entry.value && old.priority === entry.priority && old.shorthand === entry.shorthand && old.whole === entry.whole)
        return false;
    list[index] = entry;
    return true;
};
class CSSStyleDeclaration {
    _element;
    _parsedText = "";
    _parsed = null;
    _edited = false;
    constructor(element) {
        this._element = element;
    }
    _read() {
        const text = (this._element && mh.getAttribute(this._element, "style")) || "";
        if (this._parsed === null || text !== this._parsedText) {
            this._parsed = parseDeclarations(text);
            this._parsedText = text;
        }
        return this._parsed;
    }
    _write(list) {
        if (!this._element)
            return;
        const text = serializeDeclarations(list);
        this._parsed = list;
        this._parsedText = text;
        if (serializedShorthand || !mh.writeSerializedStyle(this._element, text))
            setAttribute(this._element, "style", text);
    }
    _edit(property, value) {
        return property.id >= 0 && this._element && mh.editStyle(this._element, property.id, value) && (this._edited = true);
    }
    _assign(property, value, priority) {
        value = value === null || value === undefined ? "" : `${value}`;
        if (value === "") {
            this._remove(property);
            return;
        }
        const before = this._read();
        let entries;
        if (property.custom) {
            value = value.replace(/^[ \t\n\r\f]+|[ \t\n\r\f]+$/g, "");
            entries = mh.styleCustomValue(value) ? [{ property, value, priority: "", shorthand: "", whole: "", given: "" }] : undefined;
        } else {
            const current = property.isShorthand ? null : findDeclaration(before, property);
            if (current && (current.given === value || current.value === value) && current.priority === priority)
                return;
            const text = mh.styleValue(property.name, value, mh.documentMode(document));
            if (text !== undefined && text !== "" && !text.includes("\0"))
                entries = [{ property, value: text, priority: "", shorthand: "", whole: "", given: current ? value : "" }];
            else {
                entries = text === undefined ? undefined : readDeclarations(text);
                if (entries && current && entries.length === 1)
                    entries[0].given = value;
            }
        }
        if (!entries)
            return;
        const list = before.slice();
        let changed = false;
        for (const entry of entries) {
            entry.priority = priority;
            changed = placeDeclaration(list, entry) || changed;
        }
        if (changed)
            this._write(list);
    }
    _remove(property) {
        const list = this._read();
        const removed = property.isShorthand ? property.longhands : [property];
        const rest = list.filter(entry => !removed.some(name => isDeclarationOf(entry, name)));
        if (rest.length !== list.length)
            this._write(rest);
    }
    get parentRule() { return null; }
    get cssText() { return serializeDeclarations(this._read()); }
    set cssText(value) { this._write(parseDeclarations(String(value))); }
    get length() { return this._read().length; }
    item(index) { return this._read()[index >>> 0]?.property.name ?? ""; }
    getPropertyValue(name) {
        const property = styleProperty(name);
        return property ? declarationValue(this._read(), property) : "";
    }
    getPropertyPriority(name) {
        const property = styleProperty(name);
        if (!property)
            return "";
        if (!property.isShorthand)
            return findDeclaration(this._read(), property)?.priority ?? "";
        return longhandDeclarations(this._read(), property)?.[0].priority ?? "";
    }
    setProperty(name, value, priority = "") {
        const property = styleProperty(name);
        value = value === null ? "" : `${value}`;
        priority = asciiLower(priority === null ? "" : `${priority}`);
        if (property && (value === "" || !priority || priority === "important") && (priority || !this._edit(property, value)))
            this._assign(property, value, priority);
    }
    removeProperty(name) {
        const property = styleProperty(name);
        if (!property)
            return "";
        const value = declarationValue(this._read(), property);
        this._remove(property);
        return value;
    }
}
const styleAccessorPrototype = CSSStyleDeclaration.prototype;
Object.defineProperty(styleAccessorPrototype, Symbol.iterator, { value: Array.prototype[Symbol.iterator], writable: true, configurable: true });
const defineStyleAccessor = (property) => {
    const name = camelToKebab(property);
    const known = name.startsWith("--") ? null : styleProperty(name);
    if (!known)
        return false;
    Object.defineProperty(styleAccessorPrototype, property, {
        get() {
            if (this._edited) {
                const value = mh.readStyle(this._element, known.id);
                if (value !== undefined)
                    return value;
                this._edited = false;
            }
            return declarationValue(this._read(), known);
        },
        set(value) {
            const text = value === null ? "" : `${value}`;
            if (!this._edit(known, text))
                this._assign(known, text, "");
        },
        enumerable: true,
        configurable: true,
    });
    return true;
};
Object.setPrototypeOf(styleAccessorPrototype, new Proxy(Object.prototype, {
    get(target, property, receiver) {
        if (typeof property !== "string" || property in target)
            return Reflect.get(target, property, receiver);
        if (!(receiver instanceof CSSStyleDeclaration) || receiver === styleAccessorPrototype)
            return undefined;
        if (/^(0|[1-9]\d*)$/.test(property))
            return receiver._read()[property]?.property.name;
        return defineStyleAccessor(property) ? receiver[property] : receiver.getPropertyValue(camelToKebab(property)) || undefined;
    },
    set(target, property, value, receiver) {
        if (typeof property === "string" && !(property in target) && receiver instanceof CSSStyleDeclaration
            && receiver !== styleAccessorPrototype && defineStyleAccessor(property)) {
            receiver[property] = value;
            return true;
        }
        return Reflect.set(target, property, value, receiver);
    },
    has(target, property) { return property in target || (typeof property === "string" && defineStyleAccessor(property)); },
}));

const optionalNamespace = value => value == null ? null : `${value}` || null;
const attributePublicName = (element, name) => mh.isHtml(element) && element.ownerDocument instanceof HTMLDocument ? asciiLower(name) : name;
const validElementName = /^(?:[A-Za-z][^\t\n\f\r \/>\0]*|[:_\u{80}-\u{10ffff}][A-Za-z0-9\-.:_\u{80}-\u{10ffff}]*)$/u;
const validAttributeName = /^[^\t\n\f\r >\/=\0]+$/;
const validNamespacePrefix = /^[^\t\n\f\r >\/\0]+$/;
const validateQualifiedName = (namespace, qualified, attribute = false) => {
    const colon = qualified.indexOf(":");
    const prefix = colon < 0 ? null : qualified.slice(0, colon);
    const local = colon < 0 ? qualified : qualified.slice(colon + 1);
    const validLocal = attribute ? validAttributeName : validElementName;
    if ((prefix !== null && !validNamespacePrefix.test(prefix)) || !validLocal.test(local))
        throw domException("Invalid qualified name.", "InvalidCharacterError");
    const xmlns = qualified === "xmlns" || prefix === "xmlns";
    if ((prefix && namespace === null) || (prefix === "xml" && namespace !== "http://www.w3.org/XML/1998/namespace") ||
        xmlns !== (namespace === "http://www.w3.org/2000/xmlns/"))
        throw domException("The prefix does not match the namespace.", "NamespaceError");
    return [prefix, local];
};
let mediaSourceAttributeChanged;
const withAttributeChange = (element, name, namespace, old, value, mutate) => {
    const roots = namespace === null && (name === "slot" || (name === "name" && mh.localName(element) === "slot"))
        ? rootsForSlotChanges(name === "slot" ? mh.parent(element) : element) : [];
    const input = namespace === null && controlTag(element) === "input";
    const oldType = input && name === "type" ? formControlType(element, "input") : null;
    const oldInputValue = oldType && inputValueMode(oldType) === 0 ?
        sanitizeInputValue(mh.controlValue(element), oldType, mh.getAttribute(element, "multiple") !== null, element) : "";
    const result = mutate();
    if (observers.length)
        recordMutation(mutationRecord("attributes", element, { attributeName: name, attributeNamespace: namespace, oldValue: old }));
    if (namespace === null) {
        if (name === "open" && value === null && element.localName === "dialog")
            forgetModal(element);
        else if (name === "open" && element.localName === "details" && (old === null) !== (value === null))
            detailsToggled(element, value !== null);
        else if (name === "name" && element.localName === "details") {
            groupDetails();
            closeRepeatedDetails(element);
        }
        else if (name === "popover")
            popoverAttributeChanged(element, old);
        else if (name === "popovertarget")
            popoverTargets.delete(element);
        if ((name === "width" || name === "height") && canvasContexts.has(element))
            canvasReset(element);
        if ((name === "width" || name === "height") && graphicsContexts.has(element))
            graphicsLibrary.resize(graphicsContexts.get(element), element.width, element.height);
        updateSlots(roots);
        if (input)
            updateInputValue(element, name, oldType, oldInputValue);
    }
    customAttributeChanged(element, name, old, value, namespace);
    if (namespace === null && name === "src")
        mediaSourceAttributeChanged?.(element, old, value);
    else if (namespace === null && name === "muted" && element instanceof htmlClasses.HTMLMediaElement && (old === null) !== (value === null))
        defaultMutedChanged(element);
    return result;
};
const changeAttribute = (element, qualified, value, namespace, local) => {
    const existing = namespace === undefined ? mh.attributeSnapshot(element, qualified) : mh.attributeSnapshot(element, local, namespace);
    if (!existing && value === null)
        return;
    const actualNamespace = existing ? existing[1] : namespace ?? null;
    if (actualNamespace === null && (qualified.charCodeAt(0) | 32) === 111 && eventHandlerAttribute.test(qualified))
        contentHandlerChanged(element, qualified, value);
    return withAttributeChange(element, existing?.[0] ?? local ?? qualified, actualNamespace,
        existing?.[2] ?? null, value, () => {
            if (value === null) {
                if (namespace === undefined)
                    mh.removeAttribute(element, qualified);
                else
                    mh.removeAttribute(element, local, namespace);
            } else if (namespace === undefined)
                mh.setAttribute(element, qualified, value);
            else
                mh.setAttribute(element, qualified, value, namespace);
        });
};
let extendsBuiltInElements = false;
const writePlainAttribute = (element, name, value) =>
    !observers.length && !extendsBuiltInElements && !formReferrers.size && mh.writePlainAttribute(element, name, value);
const setAttribute = (element, name, value) => {
    if (!writePlainAttribute(element, name, value))
        changeAttribute(element, name, value);
};
const removeAttribute = (element, name) => changeAttribute(element, name, null);

class DOMRectReadOnly {
    #x;
    #y;
    #width;
    #height;
    constructor(x = 0, y = 0, width = 0, height = 0) {
        this.#x = +x;
        this.#y = +y;
        this.#width = +width;
        this.#height = +height;
    }
    static fromRect(other) {
        const { x, y, width, height } = other ?? {};
        return new this(x, y, width, height);
    }
    static assign(rect, part, value) {
        value = +value;
        switch (part) {
        case 0: rect.#x = value; break;
        case 1: rect.#y = value; break;
        case 2: rect.#width = value; break;
        default: rect.#height = value; break;
        }
    }
    static brand(value) { return #x in value; }
    get x() { return this.#x; }
    get y() { return this.#y; }
    get width() { return this.#width; }
    get height() { return this.#height; }
    get top() { return Math.min(this.#y, this.#y + this.#height); }
    get right() { return Math.max(this.#x, this.#x + this.#width); }
    get bottom() { return Math.max(this.#y, this.#y + this.#height); }
    get left() { return Math.min(this.#x, this.#x + this.#width); }
    toJSON() { return { x: this.x, y: this.y, width: this.width, height: this.height, top: this.top, right: this.right, bottom: this.bottom, left: this.left }; }
}
const { assign: assignRect, brand: isRect } = DOMRectReadOnly;
delete DOMRectReadOnly.assign;
delete DOMRectReadOnly.brand;
class DOMRect extends DOMRectReadOnly {
    get x() { return super.x; }
    set x(value) { assignRect(this, 0, value); }
    get y() { return super.y; }
    set y(value) { assignRect(this, 1, value); }
    get width() { return super.width; }
    set width(value) { assignRect(this, 2, value); }
    get height() { return super.height; }
    set height(value) { assignRect(this, 3, value); }
}

const pointState = new WeakMap();
const pointBrand = (value) => {
    const state = pointState.get(value);
    if (!state) throw illegalInvocation();
    return state;
};
class DOMPointReadOnly {
    constructor(x = 0, y = 0, z = 0, w = 1) {
        pointState.set(this, { x: +x, y: +y, z: +z, w: +w });
    }
    static fromPoint(other = {}) {
        return new this(other.x, other.y, other.z, other.w);
    }
    get x() { return pointBrand(this).x; }
    get y() { return pointBrand(this).y; }
    get z() { return pointBrand(this).z; }
    get w() { return pointBrand(this).w; }
    matrixTransform(matrix = {}) {
        const { x, y, z, w } = pointBrand(this);
        const m = matrixBrand(matrix instanceof DOMMatrixReadOnly ? matrix : DOMMatrixReadOnly.fromMatrix(matrix)).m;
        return new DOMPoint(
            m[0] * x + m[4] * y + m[8] * z + m[12] * w,
            m[1] * x + m[5] * y + m[9] * z + m[13] * w,
            m[2] * x + m[6] * y + m[10] * z + m[14] * w,
            m[3] * x + m[7] * y + m[11] * z + m[15] * w);
    }
    toJSON() {
        const { x, y, z, w } = pointBrand(this);
        return { x, y, z, w };
    }
}
class DOMPoint extends DOMPointReadOnly {
    get x() { return pointBrand(this).x; }
    set x(value) { pointBrand(this).x = +value; }
    get y() { return pointBrand(this).y; }
    set y(value) { pointBrand(this).y = +value; }
    get z() { return pointBrand(this).z; }
    set z(value) { pointBrand(this).z = +value; }
    get w() { return pointBrand(this).w; }
    set w(value) { pointBrand(this).w = +value; }
}
Object.defineProperty(DOMPointReadOnly.prototype, Symbol.toStringTag, { configurable: true, value: "DOMPointReadOnly" });
Object.defineProperty(DOMPoint.prototype, Symbol.toStringTag, { configurable: true, value: "DOMPoint" });

class DOMQuad {
    #points;
    constructor(p1, p2, p3, p4) {
        this.#points = [p1, p2, p3, p4].map(point => DOMPoint.fromPoint(point ?? {}));
    }
    static fromRect(other) {
        const { x = 0, y = 0, width = 0, height = 0 } = other ?? {};
        const left = +x, top = +y, right = left + +width, bottom = top + +height;
        return new DOMQuad({ x: left, y: top }, { x: right, y: top }, { x: right, y: bottom }, { x: left, y: bottom });
    }
    static fromQuad(other) {
        const { p1, p2, p3, p4 } = other ?? {};
        return new DOMQuad(p1, p2, p3, p4);
    }
    static brand(value) { return #points in value; }
    get p1() { return this.#points[0]; }
    get p2() { return this.#points[1]; }
    get p3() { return this.#points[2]; }
    get p4() { return this.#points[3]; }
    getBounds() {
        const xs = this.#points.map(point => point.x), ys = this.#points.map(point => point.y);
        const left = Math.min(...xs), top = Math.min(...ys);
        return new DOMRect(left, top, Math.max(...xs) - left, Math.max(...ys) - top);
    }
    toJSON() { return { p1: this.p1, p2: this.p2, p3: this.p3, p4: this.p4 }; }
}
const isQuad = DOMQuad.brand;
delete DOMQuad.brand;

const matrixState = new WeakMap();
const matrixBrand = (value) => {
    const state = matrixState.get(value);
    if (!state) throw illegalInvocation();
    return state;
};
const identityMatrix = () => [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
const matrix2D = (a, b, c, d, e, f) => [a, b, 0, 0, c, d, 0, 0, 0, 0, 1, 0, e, f, 0, 1];
const multiplyMatrices = (left, right) => {
    const result = new Array(16);
    for (let column = 0; column < 4; ++column) {
        for (let row = 0; row < 4; ++row) {
            let sum = 0;
            for (let index = 0; index < 4; ++index)
                sum += left[index * 4 + row] * right[column * 4 + index];
            result[column * 4 + row] = sum;
        }
    }
    return result;
};
const invertMatrix = (m) => {
    const inverse = [
        m[5] * m[10] * m[15] - m[5] * m[11] * m[14] - m[9] * m[6] * m[15] + m[9] * m[7] * m[14] + m[13] * m[6] * m[11] - m[13] * m[7] * m[10],
        -m[1] * m[10] * m[15] + m[1] * m[11] * m[14] + m[9] * m[2] * m[15] - m[9] * m[3] * m[14] - m[13] * m[2] * m[11] + m[13] * m[3] * m[10],
        m[1] * m[6] * m[15] - m[1] * m[7] * m[14] - m[5] * m[2] * m[15] + m[5] * m[3] * m[14] + m[13] * m[2] * m[7] - m[13] * m[3] * m[6],
        -m[1] * m[6] * m[11] + m[1] * m[7] * m[10] + m[5] * m[2] * m[11] - m[5] * m[3] * m[10] - m[9] * m[2] * m[7] + m[9] * m[3] * m[6],
        -m[4] * m[10] * m[15] + m[4] * m[11] * m[14] + m[8] * m[6] * m[15] - m[8] * m[7] * m[14] - m[12] * m[6] * m[11] + m[12] * m[7] * m[10],
        m[0] * m[10] * m[15] - m[0] * m[11] * m[14] - m[8] * m[2] * m[15] + m[8] * m[3] * m[14] + m[12] * m[2] * m[11] - m[12] * m[3] * m[10],
        -m[0] * m[6] * m[15] + m[0] * m[7] * m[14] + m[4] * m[2] * m[15] - m[4] * m[3] * m[14] - m[12] * m[2] * m[7] + m[12] * m[3] * m[6],
        m[0] * m[6] * m[11] - m[0] * m[7] * m[10] - m[4] * m[2] * m[11] + m[4] * m[3] * m[10] + m[8] * m[2] * m[7] - m[8] * m[3] * m[6],
        m[4] * m[9] * m[15] - m[4] * m[11] * m[13] - m[8] * m[5] * m[15] + m[8] * m[7] * m[13] + m[12] * m[5] * m[11] - m[12] * m[7] * m[9],
        -m[0] * m[9] * m[15] + m[0] * m[11] * m[13] + m[8] * m[1] * m[15] - m[8] * m[3] * m[13] - m[12] * m[1] * m[11] + m[12] * m[3] * m[9],
        m[0] * m[5] * m[15] - m[0] * m[7] * m[13] - m[4] * m[1] * m[15] + m[4] * m[3] * m[13] + m[12] * m[1] * m[7] - m[12] * m[3] * m[5],
        -m[0] * m[5] * m[11] + m[0] * m[7] * m[9] + m[4] * m[1] * m[11] - m[4] * m[3] * m[9] - m[8] * m[1] * m[7] + m[8] * m[3] * m[5],
        -m[4] * m[9] * m[14] + m[4] * m[10] * m[13] + m[8] * m[5] * m[14] - m[8] * m[6] * m[13] - m[12] * m[5] * m[10] + m[12] * m[6] * m[9],
        m[0] * m[9] * m[14] - m[0] * m[10] * m[13] - m[8] * m[1] * m[14] + m[8] * m[2] * m[13] + m[12] * m[1] * m[10] - m[12] * m[2] * m[9],
        -m[0] * m[5] * m[14] + m[0] * m[6] * m[13] + m[4] * m[1] * m[14] - m[4] * m[2] * m[13] - m[12] * m[1] * m[6] + m[12] * m[2] * m[5],
        m[0] * m[5] * m[10] - m[0] * m[6] * m[9] - m[4] * m[1] * m[10] + m[4] * m[2] * m[9] + m[8] * m[1] * m[6] - m[8] * m[2] * m[5],
    ];
    const determinant = m[0] * inverse[0] + m[1] * inverse[4] + m[2] * inverse[8] + m[3] * inverse[12];
    if (!determinant || !Number.isFinite(determinant))
        return null;
    return inverse.map(value => value / determinant);
};
const degrees = Math.PI / 180;
const rotationMatrix = (x, y, z, angle) => {
    const length = Math.hypot(x, y, z);
    if (!length)
        return identityMatrix();
    x /= length;
    y /= length;
    z /= length;
    if ((x === 0) + (y === 0) + (z === 0) === 2) {
        const radians = angle * degrees * (x + y + z);
        const cosine = Math.cos(radians), sine = Math.sin(radians);
        if (z !== 0)
            return [cosine, sine, 0, 0, -sine, cosine, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
        if (x !== 0)
            return [1, 0, 0, 0, 0, cosine, sine, 0, 0, -sine, cosine, 0, 0, 0, 0, 1];
        return [cosine, 0, -sine, 0, 0, 1, 0, 0, sine, 0, cosine, 0, 0, 0, 0, 1];
    }
    const half = angle * degrees / 2;
    const sc = Math.sin(half) * Math.cos(half);
    const sq = Math.sin(half) * Math.sin(half);
    return [
        1 - 2 * (y * y + z * z) * sq, 2 * (x * y * sq + z * sc), 2 * (x * z * sq - y * sc), 0,
        2 * (x * y * sq - z * sc), 1 - 2 * (x * x + z * z) * sq, 2 * (y * z * sq + x * sc), 0,
        2 * (x * z * sq + y * sc), 2 * (y * z * sq - x * sc), 1 - 2 * (x * x + y * y) * sq, 0,
        0, 0, 0, 1];
};
const translationMatrix = (x, y, z) => [1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, x, y, z, 1];
const scaleMatrix = (x, y, z) => [x, 0, 0, 0, 0, y, 0, 0, 0, 0, z, 0, 0, 0, 0, 1];
const skewMatrix = (x, y) => [1, Math.tan(y * degrees), 0, 0, Math.tan(x * degrees), 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
const matrixKeys = ["m11", "m12", "m13", "m14", "m21", "m22", "m23", "m24", "m31", "m32", "m33", "m34", "m41", "m42", "m43", "m44"];
const legacyKeys = [["a", 0], ["b", 1], ["c", 4], ["d", 5], ["e", 12], ["f", 13]];
const thirdDimension = [2, 3, 6, 7, 8, 9, 11, 14];
const matrixFromDictionary = (other) => {
    if (other === undefined || other === null)
        other = {};
    else if (typeof other !== "object" && typeof other !== "function")
        throw new TypeError("The provided value is not of type 'DOMMatrixInit'.");
    const read = key => other[key] === undefined ? undefined : +other[key];
    const m = identityMatrix();
    for (const [legacy, index] of legacyKeys) {
        const legacyValue = read(legacy);
        const value = read(matrixKeys[index]);
        if (legacyValue !== undefined && value !== undefined && !(legacyValue === value || (Number.isNaN(legacyValue) && Number.isNaN(value))))
            throw new TypeError(`Property mismatch on matrix initialization: ${legacy} and ${matrixKeys[index]}.`);
        m[index] = value !== undefined ? value : legacyValue !== undefined ? legacyValue : m[index];
    }
    for (const index of [...thirdDimension, 10, 15]) {
        const value = read(matrixKeys[index]);
        if (value !== undefined)
            m[index] = value;
    }
    const flat = thirdDimension.every(index => m[index] === 0) && m[10] === 1 && m[15] === 1;
    const requested = other.is2D === undefined ? undefined : !!other.is2D;
    if (requested === true && !flat)
        throw new TypeError("The is2D member is set to true but the input matrix is a 3d matrix.");
    return { m, is2D: requested === undefined ? flat : requested };
};
const absoluteLengths = { px: 1, cm: 96 / 2.54, mm: 96 / 25.4, q: 96 / 101.6, in: 96, pt: 4 / 3, pc: 16 };
const angleUnits = { deg: 1, rad: 180 / Math.PI, grad: 0.9, turn: 360 };
const transformSyntaxError = () => domException("Failed to parse the transform list.", "SyntaxError");
const parseTransformArgument = (text, kind) => {
    const match = /^([+-]?(?:\d+\.?\d*|\.\d+)(?:e[+-]?\d+)?)([a-z%]*)$/i.exec(text.trim());
    if (!match)
        throw transformSyntaxError();
    const value = Number(match[1]);
    const unit = match[2].toLowerCase();
    if (kind === "number" && !unit)
        return value;
    if (kind === "length" && (unit in absoluteLengths || (!unit && value === 0)))
        return value * (absoluteLengths[unit] || 1);
    if (kind === "angle" && (unit in angleUnits || (!unit && value === 0)))
        return value * (angleUnits[unit] || 1);
    throw transformSyntaxError();
};
const transformFunctions = {
    matrix: [6, 6, "number", (v) => [matrix2D(...v), true]],
    matrix3d: [16, 16, "number", (v) => [v, false]],
    translate: [1, 2, "length", (v) => [translationMatrix(v[0], v[1] || 0, 0), true]],
    translatex: [1, 1, "length", (v) => [translationMatrix(v[0], 0, 0), true]],
    translatey: [1, 1, "length", (v) => [translationMatrix(0, v[0], 0), true]],
    translatez: [1, 1, "length", (v) => [translationMatrix(0, 0, v[0]), false]],
    translate3d: [3, 3, "length", (v) => [translationMatrix(v[0], v[1], v[2]), false]],
    scale: [1, 2, "number", (v) => [scaleMatrix(v[0], v.length > 1 ? v[1] : v[0], 1), true]],
    scalex: [1, 1, "number", (v) => [scaleMatrix(v[0], 1, 1), true]],
    scaley: [1, 1, "number", (v) => [scaleMatrix(1, v[0], 1), true]],
    scalez: [1, 1, "number", (v) => [scaleMatrix(1, 1, v[0]), false]],
    scale3d: [3, 3, "number", (v) => [scaleMatrix(v[0], v[1], v[2]), false]],
    rotate: [1, 1, "angle", (v) => [rotationMatrix(0, 0, 1, v[0]), true]],
    rotatez: [1, 1, "angle", (v) => [rotationMatrix(0, 0, 1, v[0]), false]],
    rotatex: [1, 1, "angle", (v) => [rotationMatrix(1, 0, 0, v[0]), false]],
    rotatey: [1, 1, "angle", (v) => [rotationMatrix(0, 1, 0, v[0]), false]],
    rotate3d: [4, 4, ["number", "number", "number", "angle"], (v) => [rotationMatrix(v[0], v[1], v[2], v[3]), false]],
    skew: [1, 2, "angle", (v) => [skewMatrix(v[0], v[1] || 0), true]],
    skewx: [1, 1, "angle", (v) => [skewMatrix(v[0], 0), true]],
    skewy: [1, 1, "angle", (v) => [skewMatrix(0, v[0]), true]],
    perspective: [1, 1, "length", (v) => {
        const m = identityMatrix();
        m[11] = -1 / Math.max(v[0], 1);
        return [m, false];
    }],
};
const parseTransformList = (text) => {
    text = text.trim();
    if (!text)
        return { m: identityMatrix(), is2D: true };
    if (text.toLowerCase() === "none")
        return { m: identityMatrix(), is2D: true };
    let m = identityMatrix();
    let is2D = true;
    const pattern = /\s*([a-z0-9]+)\(([^()]*)\)\s*/iy;
    let position = 0;
    while (position < text.length) {
        pattern.lastIndex = position;
        const match = pattern.exec(text);
        if (!match)
            throw transformSyntaxError();
        position = pattern.lastIndex;
        const definition = transformFunctions[match[1].toLowerCase()];
        if (!definition)
            throw transformSyntaxError();
        const [minimum, maximum, kind, build] = definition;
        const parts = match[2].trim() === "" ? [] : match[2].split(",");
        if (parts.length < minimum || parts.length > maximum)
            throw transformSyntaxError();
        if (match[1].toLowerCase() === "perspective" && parts[0].trim().toLowerCase() === "none")
            continue;
        const values = parts.map((part, index) => parseTransformArgument(part, Array.isArray(kind) ? kind[index] : kind));
        const [step, flat] = build(values);
        m = multiplyMatrices(m, step);
        is2D = is2D && flat;
    }
    return { m, is2D };
};
const createMatrix = (type, m, is2D) => {
    const matrix = Object.create(type.prototype);
    matrixState.set(matrix, { m, is2D });
    return matrix;
};
class DOMMatrixReadOnly {
    constructor(init) {
        let state;
        if (init === undefined)
            state = { m: identityMatrix(), is2D: true };
        else if (typeof init === "string")
            state = parseTransformList(init);
        else if (init !== null && typeof init === "object" && typeof init[Symbol.iterator] === "function") {
            const values = Array.from(init, Number);
            if (values.length === 6)
                state = { m: matrix2D(...values), is2D: true };
            else if (values.length === 16)
                state = { m: values, is2D: false };
            else
                throw new TypeError(`Failed to construct '${new.target.name}': The sequence must contain 6 elements for a 2D matrix or 16 elements for a 3D matrix.`);
        } else
            state = parseTransformList(String(init));
        matrixState.set(this, state);
    }
    static fromMatrix(other) {
        if (other instanceof DOMMatrixReadOnly) {
            const state = matrixBrand(other);
            return createMatrix(this, state.m.slice(), state.is2D);
        }
        const { m, is2D } = matrixFromDictionary(other);
        return createMatrix(this, m, is2D);
    }
    static fromFloat32Array(array) {
        if (!(array instanceof Float32Array))
            throw new TypeError("The provided value is not of type 'Float32Array'.");
        return new this(Array.from(array));
    }
    static fromFloat64Array(array) {
        if (!(array instanceof Float64Array))
            throw new TypeError("The provided value is not of type 'Float64Array'.");
        return new this(Array.from(array));
    }
    get is2D() { return matrixBrand(this).is2D; }
    get isIdentity() {
        const m = matrixBrand(this).m;
        return identityMatrix().every((value, index) => m[index] === value);
    }
    translate(x = 0, y = 0, z = 0) { return DOMMatrix.fromMatrix(this).translateSelf(x, y, z); }
    scale(x = 1, y, z = 1, originX = 0, originY = 0, originZ = 0) { return DOMMatrix.fromMatrix(this).scaleSelf(x, y, z, originX, originY, originZ); }
    scaleNonUniform(x = 1, y = 1) { return DOMMatrix.fromMatrix(this).scaleSelf(x, y, 1, 0, 0, 0); }
    scale3d(scale = 1, originX = 0, originY = 0, originZ = 0) { return DOMMatrix.fromMatrix(this).scale3dSelf(scale, originX, originY, originZ); }
    rotate(x = 0, y, z) { return DOMMatrix.fromMatrix(this).rotateSelf(x, y, z); }
    rotateFromVector(x = 0, y = 0) { return DOMMatrix.fromMatrix(this).rotateFromVectorSelf(x, y); }
    rotateAxisAngle(x = 0, y = 0, z = 0, angle = 0) { return DOMMatrix.fromMatrix(this).rotateAxisAngleSelf(x, y, z, angle); }
    skewX(angle = 0) { return DOMMatrix.fromMatrix(this).skewXSelf(angle); }
    skewY(angle = 0) { return DOMMatrix.fromMatrix(this).skewYSelf(angle); }
    multiply(other) { return DOMMatrix.fromMatrix(this).multiplySelf(other); }
    flipX() { return DOMMatrix.fromMatrix(this).multiplySelf(new DOMMatrix([-1, 0, 0, 1, 0, 0])); }
    flipY() { return DOMMatrix.fromMatrix(this).multiplySelf(new DOMMatrix([1, 0, 0, -1, 0, 0])); }
    inverse() { return DOMMatrix.fromMatrix(this).invertSelf(); }
    transformPoint(point) { return DOMPointReadOnly.fromPoint(point).matrixTransform(this); }
    toFloat32Array() { return new Float32Array(matrixBrand(this).m); }
    toFloat64Array() { return new Float64Array(matrixBrand(this).m); }
    toJSON() {
        const result = {};
        for (const [key] of legacyKeys)
            result[key] = this[key];
        for (const key of matrixKeys)
            result[key] = this[key];
        result.is2D = this.is2D;
        result.isIdentity = this.isIdentity;
        return result;
    }
    toString() {
        const { m, is2D } = matrixBrand(this);
        if (!m.every(Number.isFinite))
            throw domException("Cannot be serialized with NaN or Infinity values.", "InvalidStateError");
        return is2D ? `matrix(${[m[0], m[1], m[4], m[5], m[12], m[13]].join(", ")})` : `matrix3d(${m.join(", ")})`;
    }
}
class DOMMatrix extends DOMMatrixReadOnly {
    multiplySelf(other) {
        const state = matrixBrand(this);
        const right = other instanceof DOMMatrixReadOnly ? matrixBrand(other) : matrixFromDictionary(other);
        state.m = multiplyMatrices(state.m, right.m);
        state.is2D = state.is2D && right.is2D;
        return this;
    }
    preMultiplySelf(other) {
        const state = matrixBrand(this);
        const left = other instanceof DOMMatrixReadOnly ? matrixBrand(other) : matrixFromDictionary(other);
        state.m = multiplyMatrices(left.m, state.m);
        state.is2D = state.is2D && left.is2D;
        return this;
    }
    translateSelf(x = 0, y = 0, z = 0) {
        const state = matrixBrand(this);
        x = +x; y = +y; z = +z;
        state.m = multiplyMatrices(state.m, translationMatrix(x, y, z));
        if (z !== 0)
            state.is2D = false;
        return this;
    }
    scaleSelf(x = 1, y, z = 1, originX = 0, originY = 0, originZ = 0) {
        const state = matrixBrand(this);
        x = +x;
        y = y === undefined ? x : +y;
        z = +z; originX = +originX; originY = +originY; originZ = +originZ;
        state.m = multiplyMatrices(multiplyMatrices(multiplyMatrices(state.m, translationMatrix(originX, originY, originZ)), scaleMatrix(x, y, z)), translationMatrix(-originX, -originY, -originZ));
        if (z !== 1 || originZ !== 0)
            state.is2D = false;
        return this;
    }
    scale3dSelf(scale = 1, originX = 0, originY = 0, originZ = 0) {
        scale = +scale;
        return this.scaleSelf(scale, scale, scale, originX, originY, originZ);
    }
    rotateSelf(x = 0, y, z) {
        const state = matrixBrand(this);
        if (y === undefined && z === undefined) {
            z = x;
            x = 0;
            y = 0;
        }
        x = +x; y = y === undefined ? 0 : +y; z = z === undefined ? 0 : +z;
        if (x !== 0 || y !== 0)
            state.is2D = false;
        state.m = multiplyMatrices(state.m, rotationMatrix(0, 0, 1, z));
        state.m = multiplyMatrices(state.m, rotationMatrix(0, 1, 0, y));
        state.m = multiplyMatrices(state.m, rotationMatrix(1, 0, 0, x));
        return this;
    }
    rotateFromVectorSelf(x = 0, y = 0) {
        x = +x; y = +y;
        const state = matrixBrand(this);
        const angle = x === 0 && y === 0 ? 0 : Math.atan2(y, x) / degrees;
        state.m = multiplyMatrices(state.m, rotationMatrix(0, 0, 1, angle));
        return this;
    }
    rotateAxisAngleSelf(x = 0, y = 0, z = 0, angle = 0) {
        const state = matrixBrand(this);
        x = +x; y = +y; z = +z; angle = +angle;
        state.m = multiplyMatrices(state.m, rotationMatrix(x, y, z, angle));
        if (x !== 0 || y !== 0)
            state.is2D = false;
        return this;
    }
    skewXSelf(angle = 0) {
        const state = matrixBrand(this);
        state.m = multiplyMatrices(state.m, skewMatrix(+angle, 0));
        return this;
    }
    skewYSelf(angle = 0) {
        const state = matrixBrand(this);
        state.m = multiplyMatrices(state.m, skewMatrix(0, +angle));
        return this;
    }
    invertSelf() {
        const state = matrixBrand(this);
        const inverse = invertMatrix(state.m);
        if (inverse)
            state.m = inverse;
        else {
            state.m = new Array(16).fill(NaN);
            state.is2D = false;
        }
        return this;
    }
    setMatrixValue(text) {
        const parsed = parseTransformList(String(text));
        const state = matrixBrand(this);
        state.m = parsed.m;
        state.is2D = parsed.is2D;
        return this;
    }
}
for (const [key, index] of [...legacyKeys, ...matrixKeys.map((key, index) => [key, index])]) {
    getter(DOMMatrixReadOnly.prototype, key, function () { return matrixBrand(this).m[index]; });
    getter(DOMMatrix.prototype, key, function () { return matrixBrand(this).m[index]; }, function (value) {
        const state = matrixBrand(this);
        state.m[index] = +value;
        if (thirdDimension.includes(index) ? state.m[index] !== 0 : (index === 10 || index === 15) && state.m[index] !== 1)
            state.is2D = false;
    });
}
Object.defineProperty(DOMMatrixReadOnly.prototype, Symbol.toStringTag, { configurable: true, value: "DOMMatrixReadOnly" });
Object.defineProperty(DOMMatrix.prototype, Symbol.toStringTag, { configurable: true, value: "DOMMatrix" });

const rectListToken = Symbol();
class DOMRectList {
    constructor(token, values) {
        if (token !== rectListToken) throw new TypeError("Illegal constructor");
        Object.defineProperty(this, "length", { value: values.length, configurable: true });
        for (let index = 0; index < values.length; ++index)
            Object.defineProperty(this, index, { value: values[index], enumerable: true, configurable: true });
    }
    item(index) {
        if (!arguments.length) throw new TypeError("An index is required.");
        return this[index >>> 0] ?? null;
    }
    [Symbol.iterator]() { return Array.prototype.values.call(this); }
}
Object.defineProperty(DOMRectList.prototype, Symbol.toStringTag, { value: "DOMRectList", configurable: true });
const appendClientRects = (rects, values) => {
    const [x, y] = mh.scrollPosition();
    for (let index = 0; index < values.length; index += 4)
        rects.push(new DOMRect(values[index] - x, values[index + 1] - y, values[index + 2], values[index + 3]));
};
const boundingClientRect = rects => {
    if (!rects.length) return new DOMRect();
    if (!Array.prototype.some.call(rects, rect => rect.width && rect.height)) return rects[0];
    let left = Infinity, top = Infinity, right = -Infinity, bottom = -Infinity;
    for (const rect of rects) {
        if (!rect.width || !rect.height) continue;
        left = Math.min(left, rect.left);
        top = Math.min(top, rect.top);
        right = Math.max(right, rect.right);
        bottom = Math.max(bottom, rect.bottom);
    }
    return new DOMRect(left, top, right - left, bottom - top);
};

class Attr extends Node {
    get name() { return mh.nodeName(this); }
    get localName() { return mh.attributeLocalName(this); }
    get namespaceURI() { return mh.attributeNamespace(this); }
    get prefix() { return mh.attributePrefix(this); }
    get ownerElement() { return mh.attributeOwner(this); }
    get specified() { return true; }
    get value() { return mh.getText(this); }
    set value(value) {
        const data = `${value}`;
        const element = this.ownerElement;
        if (element)
            withAttributeChange(element, this.localName, this.namespaceURI, this.value, data, () => mh.setText(this, data));
        else
            mh.setText(this, data);
    }
    get nodeValue() { return this.value; }
    set nodeValue(value) { this.value = value == null ? "" : value; }
    get textContent() { return this.value; }
    set textContent(value) { this.value = value == null ? "" : value; }
}

const attributeMapKey = Symbol();
const attributeMapOwners = new WeakMap();
const attributeMapOwner = (map) => {
    const owner = attributeMapOwners.get(map);
    if (!owner) throw new TypeError("Illegal invocation");
    return owner;
};

class NamedNodeMap {
    constructor(key) {
        if (key !== attributeMapKey) throw new TypeError("Illegal constructor");
    }
    get length() { return mh.attributes(attributeMapOwner(this), true).length; }
    item(index) {
        if (!arguments.length) throw new TypeError("An index is required.");
        return mh.attributes(attributeMapOwner(this))[index >>> 0] ?? null;
    }
    getNamedItem(name) {
        if (!arguments.length) throw new TypeError("A name is required.");
        return attributeMapOwner(this).getAttributeNode(name);
    }
    getNamedItemNS(namespace, name) {
        if (arguments.length < 2) throw new TypeError("A namespace and a name are required.");
        return attributeMapOwner(this).getAttributeNodeNS(namespace, name);
    }
    setNamedItem(attr) { return attributeMapOwner(this).setAttributeNode(attr); }
    setNamedItemNS(attr) { return attributeMapOwner(this).setAttributeNodeNS(attr); }
    removeNamedItem(name) {
        if (!arguments.length) throw new TypeError("A name is required.");
        const attribute = this.getNamedItem(name);
        if (!attribute) throw domException("The attribute does not exist.", "NotFoundError");
        return attributeMapOwner(this).removeAttributeNode(attribute);
    }
    removeNamedItemNS(namespace, name) {
        if (arguments.length < 2) throw new TypeError("A namespace and a name are required.");
        const attribute = this.getNamedItemNS(namespace, name);
        if (!attribute) throw domException("The attribute does not exist.", "NotFoundError");
        return attributeMapOwner(this).removeAttributeNode(attribute);
    }
}
Object.defineProperty(NamedNodeMap.prototype, Symbol.toStringTag, { value: "NamedNodeMap", configurable: true });
Object.defineProperty(NamedNodeMap.prototype, Symbol.iterator, { value: Array.prototype.values, configurable: true, writable: true });
const createAttributeMap = element => {
    const target = new NamedNodeMap(attributeMapKey);
    const descriptor = key => {
        if (typeof key !== "string" || key in target) return undefined;
        const index = indexedProperty(key);
        if (!index && mh.isHtml(element) && key !== asciiLower(key)) return undefined;
        const attr = index ? mh.attributes(element)[Number(key)] : element.getAttributeNode(key);
        return attr ? {value:attr, enumerable:index, writable:false, configurable:true} : undefined;
    };
    const map = new Proxy(target, {
        get(target, key, receiver) { return descriptor(key)?.value ?? Reflect.get(target, key, receiver); },
        has(target, key) { return key in target || descriptor(key) !== undefined; },
        getOwnPropertyDescriptor(target, key) { return Reflect.getOwnPropertyDescriptor(target, key) || descriptor(key); },
        defineProperty(target, key, value) { return !indexedProperty(key) && !descriptor(key) && Reflect.defineProperty(target, key, value); },
        deleteProperty(target, key) { return !descriptor(key) && Reflect.deleteProperty(target, key); },
        ownKeys(target) {
            const attributes = mh.attributes(element, true);
            const named = attributes.filter(name => !indexedProperty(name) && !(name in target) &&
                (!mh.isHtml(element) || name === asciiLower(name)));
            return attributes.map((_, index) => String(index)).concat(Array.from(new Set(named)), Reflect.ownKeys(target));
        },
        preventExtensions() { return false; }
    });
    attributeMapOwners.set(map, element);
    return map;
};
const attachAttribute = (element, attribute) => {
    if (!(attribute instanceof Attr))
        throw new TypeError("An Attr is required.");
    if (attribute.ownerElement === element)
        return attribute;
    return withAttributeChange(element, attribute.localName, attribute.namespaceURI,
        mh.getAttribute(element, attribute.localName, attribute.namespaceURI), attribute.value, () => mh.attachAttribute(element, attribute));
};

const adjacentInsertionPoint = (element, position) => {
    switch (position) {
    case "beforebegin": return { parent: mh.parent(element), reference: element };
    case "afterbegin": return { parent: element, reference: mh.firstChild(element) };
    case "beforeend": return { parent: element, reference: null };
    case "afterend": return { parent: mh.parent(element), reference: mh.nextSibling(element) };
    default: throw domException("The insertion position is invalid.", "SyntaxError");
    }
};

const scrollCoordinate = value => {
    const number = +value;
    return Number.isFinite(number) ? number : 0;
};
const scrollBehavior = value => {
    if (value === undefined) return 0;
    const text = `${value}`;
    if (text === "auto") return 0;
    if (text === "instant") return 1;
    if (text === "smooth") return 2;
    throw new TypeError("Invalid scroll behavior.");
};
const scrollAlignments = ["start", "center", "end", "nearest"];
const centerIfNeeded = 4;
const scrollAlignment = (value, fallback) => {
    if (value === undefined) return fallback;
    const mode = scrollAlignments.indexOf(`${value}`);
    if (mode < 0) throw new TypeError("Invalid scroll alignment.");
    return mode;
};
const scrollParent = node => {
    if (node.assignedSlot) return node.assignedSlot;
    const parent = node.parentNode;
    return parent instanceof ShadowRoot ? parent.host : parent;
};

class Element extends Node {
    get tagName() { return mh.nodeName(this); }
    get localName() { return mh.localName(this); }
    get namespaceURI() { return mh.elementNamespace(this); }
    get prefix() { return mh.elementPrefix(this); }
    get id() { return mh.getAttribute(this, "id", null) || ""; }
    set id(value) { setAttribute(this, "id", String(value)); }
    get className() { return mh.getAttribute(this, "class", null) || ""; }
    set className(value) { setAttribute(this, "class", String(value)); }
    get classList() {
        const data = state(this);
        return data.classList || (data.classList = new DOMTokenList(tokenListKey, this, "class"));
    }
    set classList(value) { setAttribute(this, "class", `${value}`); }
    get slot() { return mh.getAttribute(this, "slot") || ""; }
    set slot(value) { setAttribute(this, "slot", `${value}`); }
    getAttribute(name) {
        if (!arguments.length) throw new TypeError("An attribute name is required.");
        return mh.readAttribute(this, `${name}`);
    }
    getAttributeNS(namespace, name) {
        if (arguments.length < 2) throw new TypeError("A namespace and a local name are required.");
        return mh.getAttribute(this, `${name}`, optionalNamespace(namespace));
    }
    setAttribute(name, value) {
        if (arguments.length < 2) throw new TypeError("An attribute name and value are required.");
        name = `${name}`;
        const data = `${value}`;
        if (writePlainAttribute(this, name, data))
            return;
        const attribute = attributePublicName(this, name);
        if (!validAttributeName.test(attribute))
            throw domException("'" + attribute + "' is not a valid attribute name.", "InvalidCharacterError");
        setAttribute(this, attribute, data);
    }
    setAttributeNS(namespace, name, value) {
        if (arguments.length < 3) throw new TypeError("A namespace, qualified name and value are required.");
        const ns = optionalNamespace(namespace);
        const qualified = `${name}`;
        const data = `${value}`;
        const [, local] = validateQualifiedName(ns, qualified, true);
        changeAttribute(this, qualified, data, ns, local);
    }
    removeAttribute(name) {
        if (!arguments.length) throw new TypeError("An attribute name is required.");
        removeAttribute(this, attributePublicName(this, `${name}`));
    }
    removeAttributeNS(namespace, name) {
        if (arguments.length < 2) throw new TypeError("A namespace and a local name are required.");
        const ns = optionalNamespace(namespace);
        const local = `${name}`;
        changeAttribute(this, local, null, ns, local);
    }
    hasAttribute(name) {
        if (!arguments.length) throw new TypeError("An attribute name is required.");
        return this.getAttribute(name) !== null;
    }
    hasAttributeNS(namespace, name) {
        if (arguments.length < 2) throw new TypeError("A namespace and a local name are required.");
        return this.getAttributeNS(namespace, name) !== null;
    }
    hasAttributes() { return mh.attributes(this).length > 0; }
    toggleAttribute(name, force) {
        const has = this.hasAttribute(name);
        const wanted = force === undefined ? !has : !!force;
        if (wanted && !has)
            this.setAttribute(name, "");
        else if (!wanted && has)
            this.removeAttribute(name);
        return wanted;
    }
    getAttributeNames() { return mh.attributes(this, true); }
    get attributes() {
        const data = state(this);
        return data.attributeMap || (data.attributeMap = createAttributeMap(this));
    }
    getAttributeNode(name) {
        if (!arguments.length) throw new TypeError("An attribute name is required.");
        return mh.attributeNode(this, attributePublicName(this, `${name}`));
    }
    getAttributeNodeNS(namespace, name) {
        if (arguments.length < 2) throw new TypeError("A namespace and a local name are required.");
        const ns = optionalNamespace(namespace);
        return mh.attributeNode(this, `${name}`, ns);
    }
    setAttributeNode(attribute) { return attachAttribute(this, attribute); }
    setAttributeNodeNS(attribute) { return attachAttribute(this, attribute); }
    removeAttributeNode(attribute) {
        if (!(attribute instanceof Attr))
            throw new TypeError("An Attr is required.");
        if (attribute.ownerElement !== this)
            throw domException("The attribute is not attached to this element.", "NotFoundError");
        changeAttribute(this, attribute.name, null, attribute.namespaceURI, attribute.localName);
        return attribute;
    }
    get innerHTML() { return xmlDocument(this) ? serializeXml(this, true, true) : mh.innerHtml(this); }
    set innerHTML(value) { replaceInnerHTML(this, value); }
    get outerHTML() { return xmlDocument(this) ? serializeXml(this, false, true) : mh.outerHtml(this); }
    set outerHTML(value) {
        const parent = mh.parent(this);
        if (!parent)
            return;
        if (parent.nodeType === Node.DOCUMENT_NODE)
            throw domException("Cannot replace the document element using outerHTML.", "NoModificationAllowedError");
        const context = parent instanceof Element ? parent : this.ownerDocument.createElement("body");
        replaceNode(parent, parseContextFragment(context, value === null ? "" : `${value}`), this);
    }
    insertAdjacentHTML(position, html) {
        if (arguments.length < 2)
            throw new TypeError("Position and markup are required.");
        const where = String(position).toLowerCase();
        const markup = String(html);
        const point = adjacentInsertionPoint(this, where);
        if (!point.parent || point.parent.nodeType === Node.DOCUMENT_NODE)
            throw domException("Cannot insert adjacent markup here.", "NoModificationAllowedError");
        const owner = this.ownerDocument;
        let context = point.parent;
        if (!(context instanceof Element) || (mh.isHtml(context) && context.localName === "html"))
            context = owner.createElement("body");
        const fragment = parseContextFragment(context, markup);
        if (mh.firstChild(fragment))
            insertNode(point.parent, fragment, point.reference);
    }
    insertAdjacentElement(position, element) {
        if (arguments.length < 2 || !isNode(element) || mh.nodeType(element) !== 1)
            throw new TypeError("Position and an Element are required.");
        const point = adjacentInsertionPoint(this, String(position).toLowerCase());
        if (!point.parent)
            return null;
        return insertNode(point.parent, ownNode(element, this), point.reference);
    }
    insertAdjacentText(position, text) {
        if (arguments.length < 2)
            throw new TypeError("Position and text are required.");
        const where = String(position).toLowerCase();
        const value = String(text);
        const point = adjacentInsertionPoint(this, where);
        if (point.parent)
            insertNode(point.parent, this.ownerDocument.createTextNode(value), point.reference);
    }
    matches(selector) {
        if (!arguments.length) throw new TypeError("A selector is required.");
        return mh.matches(this, `${selector}`);
    }
    webkitMatchesSelector(selector) {
        if (!arguments.length) throw new TypeError("A selector is required.");
        return mh.matches(this, `${selector}`);
    }
    closest(selector) {
        if (!arguments.length) throw new TypeError("A selector is required.");
        return mh.closest(this, String(selector));
    }
    checkVisibility(options = {}) {
        const { opacityProperty, checkOpacity, visibilityProperty, checkVisibilityCSS } = options ?? {};
        return isShown(elementBrand(this), visibilityProperty || checkVisibilityCSS, opacityProperty || checkOpacity);
    }
    getBoundingClientRect() {
        const bounds = mh.boundingRect(this);
        return new DOMRect(bounds[0], bounds[1], bounds[2], bounds[3]);
    }
    getClientRects() {
        const rects = [];
        appendClientRects(rects, mh.clientRects(this));
        return new DOMRectList(rectListToken, rects);
    }
    get clientWidth() { return Math.round(mh.elementMetric(this, 0)); }
    get clientHeight() { return Math.round(mh.elementMetric(this, 1)); }
    get clientTop() { return Math.round(mh.elementMetric(this, 3)); }
    get clientLeft() { return Math.round(mh.elementMetric(this, 2)); }
    get scrollWidth() { return Math.round(mh.elementMetric(this, 4)); }
    get scrollHeight() { return Math.round(mh.elementMetric(this, 5)); }
    get scrollTop() { return mh.elementScrollPosition(this)[1]; }
    set scrollTop(value) { mh.elementScrollTo(this, this.scrollLeft, scrollCoordinate(value)); }
    get scrollLeft() { return mh.elementScrollPosition(this)[0]; }
    set scrollLeft(value) { mh.elementScrollTo(this, scrollCoordinate(value), this.scrollTop); }
    scrollIntoView(options) {
        const dictionary = options !== null && (typeof options === "object" || typeof options === "function") ? options : null;
        const behavior = scrollBehavior(dictionary?.behavior);
        const block = scrollAlignment(dictionary?.block, options === false ? 2 : 0);
        const rawContainer = dictionary?.container;
        const container = rawContainer === undefined ? "all" : `${rawContainer}`;
        if (container !== "all" && container !== "nearest") throw new TypeError("Invalid scroll container.");
        const inline = scrollAlignment(dictionary?.inline, 3);
        mh.reveal(this, block, inline, behavior, container === "nearest" ? 1 : 0);
    }
    scrollIntoViewIfNeeded(center = true) {
        const alignment = center ? centerIfNeeded : 3;
        mh.reveal(this, alignment, alignment, 0, 0);
    }
    scrollTo(x, y) {
        let behavior = 0;
        if (typeof x === "object" && x) {
            behavior = scrollBehavior(x.behavior);
            y = x.top;
            x = x.left;
        }
        const [left, top] = mh.elementScrollPosition(this);
        mh.elementScrollTo(this, x === undefined ? left : scrollCoordinate(x), y === undefined ? top : scrollCoordinate(y), behavior);
    }
    scroll(x, y) { this.scrollTo(x, y); }
    scrollBy(x, y) {
        let behavior = 0;
        if (typeof x === "object" && x) {
            behavior = scrollBehavior(x.behavior);
            y = x.top;
            x = x.left;
        }
        const [left, top] = mh.elementScrollPosition(this);
        mh.elementScrollTo(this, left + scrollCoordinate(x), top + scrollCoordinate(y), behavior, false, true);
    }
    setPointerCapture(identifier) {
        const contact = requireTouchPointer(identifier);
        if (!this.isConnected) throw domException("The element is detached.", "InvalidStateError");
        if (contact.buttons)
            contact.pendingCapture = this;
    }
    releasePointerCapture(identifier) {
        const contact = requireTouchPointer(identifier);
        if (contact.pendingCapture === this)
            contact.pendingCapture = null;
    }
    hasPointerCapture(identifier) {
        const contact = activeTouches.get((+identifier | 0) - 2);
        return !!contact?.pointerActive && contact.pendingCapture === this;
    }
    attachShadow(init) {
        const modeValue = init == null ? undefined : init.mode;
        if (modeValue === undefined)
            throw new TypeError("Shadow root mode is required.");
        const mode = `${modeValue}`;
        if (mode !== "open" && mode !== "closed")
            throw new TypeError("Invalid shadow root mode.");
        const delegatesFocus = !!init.delegatesFocus;
        const slotValue = init.slotAssignment;
        const slotAssignment = slotValue === undefined ? "named" : `${slotValue}`;
        if (slotAssignment !== "named" && slotAssignment !== "manual")
            throw new TypeError("Invalid slot assignment mode.");
        const data = nodeState.get(this);
        const definition = data?.customDefinition;
        if (definition ? !hostsShadow(definition.localName, definition) : !mh.isHtml(this) || !plainHostsShadow(this, mh.localName(this)))
            throw domException("This element cannot host a shadow root.", "NotSupportedError");
        const existing = mh.shadowRoot(this);
        if (existing)
            rootState(existing);
        const flags = (mode === "closed" ? 1 : 0) | (delegatesFocus ? 2 : 0) | (init.clonable ? 4 : 0) | (init.serializable ? 8 : 0) | (slotAssignment === "manual" ? 32 : 0);
        const root = mh.attachShadow(this, flags);
        if (!root)
            throw domException("This element already has a shadow root.", "NotSupportedError");
        if (data !== undefined && (data.customState === "precustomized" || data.customState === "custom"))
            rootState(root).internal = true;
        if (existing) {
            while (root.firstChild)
                removeNode(root.firstChild);
        }
        return root;
    }
    get shadowRoot() {
        const root = mh.shadowRoot(this);
        return root && rootState(root).mode === "open" ? root : null;
    }
    get assignedSlot() { return exposedSlot(this); }
}
const hostsShadow = (name, definition) => !definition?.disableShadow
    && (definition?.name === name || shadowHostNames.has(name) || customNameValid(name));
const plainHostsShadow = (element, name) => shadowHostNames.has(name) && !extendsBuiltInElements
    || hostsShadow(name, customDefinitionFor(element));
const shadowHostNames = new Set(["article", "aside", "blockquote", "body", "div", "footer", "h1", "h2", "h3", "h4", "h5", "h6", "header", "main", "nav", "p", "section", "span"]);
mixin(Element.prototype, parentNodeMixin);
mixin(Element.prototype, childNodeMixin);

const parseInteger = text => {
    const match = text === null ? null : /^[\t\n\f\r ]*([+-]?[0-9]+)/.exec(text);
    return match ? +match[1] + 0 : NaN;
};
const parseDecimal = text => {
    const match = text === null ? null : /^[\t\n\f\r ]*([+-]?(?:[0-9]+(?:\.[0-9]*)?|\.[0-9]+)(?:[eE][+-]?[0-9]+)?)/.exec(text);
    const value = match ? +match[1] + 0 : NaN;
    return Number.isFinite(value) ? value : NaN;
};
const largestInteger = 0x7fffffff;
const finiteNumber = value => {
    value = +value;
    if (!Number.isFinite(value))
        throw new TypeError("The value must be a finite number.");
    return value;
};
const elementAddress = (element, value) => {
    const base = element.ownerDocument === document ? undefined : element.ownerDocument.baseURI;
    return (base === undefined ? mh.resolve(value) : urlParts(value, base)?.[0]) ?? value.toWellFormed();
};
const reflectedKinds = {
    string: [value => value ?? "", value => `${value}`],
    legacyString: [value => value ?? "", value => value === null ? "" : `${value}`],
    nullable: [value => value, value => value === null || value === undefined ? null : `${value}`],
    boolean: [value => value !== null, value => value ? "" : null],
    url: [(value, _, element) => value === null ? "" : elementAddress(element, value), usvValue => usvString(usvValue)],
    action: [(value, _, element) => value ? elementAddress(element, value) : element.ownerDocument.URL, usvValue => usvString(usvValue)],
    enumerated: [
        (value, { values, missing = "", invalid = missing, aliases }) => {
            if (value === null)
                return missing;
            value = asciiLower(value);
            return values.includes(value) ? value : aliases?.[value] ?? invalid;
        },
        (value, { missing }) => missing === null && (value === null || value === undefined) ? null : `${value}`,
    ],
    long: [
        (value, { fallback = 0 }) => {
            const number = parseInteger(value);
            return number >= -largestInteger - 1 && number <= largestInteger ? number : fallback;
        },
        value => `${value | 0}`,
    ],
    length: [
        value => {
            const number = parseInteger(value);
            return number >= 0 && number <= largestInteger ? number : -1;
        },
        value => {
            value |= 0;
            if (value < 0)
                throw domException("The value must not be negative.", "IndexSizeError");
            return `${value}`;
        },
    ],
    unsigned: [
        (value, { fallback = 0, positive = false }) => {
            const number = parseInteger(value);
            return number >= (positive ? 1 : 0) && number <= largestInteger ? number : fallback;
        },
        (value, { fallback = 0, positive = false, strict = false }) => {
            value >>>= 0;
            if (strict && value === 0)
                throw domException("The value must not be zero.", "IndexSizeError");
            return `${value > largestInteger || (positive && value === 0) ? fallback : value}`;
        },
    ],
    clamped: [
        (value, { fallback, minimum, maximum }) => {
            const number = parseInteger(value);
            return number >= 0 ? Math.min(maximum, Math.max(minimum, number)) : fallback;
        },
        (value, { fallback }) => {
            value >>>= 0;
            return `${value > largestInteger ? fallback : value}`;
        },
    ],
};
const reflect = (prototype, property, attribute = property.toLowerCase(), kind = "string", options = {}) => {
    const [read, write] = reflectedKinds[kind];
    getter(prototype, property, function () {
        return read(mh.getAttribute(this, attribute), options, this);
    }, function (value) {
        const text = write(value, options);
        if (text === null)
            removeAttribute(this, attribute);
        else
            setAttribute(this, attribute, text);
    });
};
const reflectAll = (prototype, kinds) => {
    for (const [kind, names] of Object.entries(kinds)) {
        for (const name of names.split(" ")) {
            const [property, attribute] = name.split(":");
            reflect(prototype, property, attribute, kind);
        }
    }
};

class DOMStringMap {
    constructor() { throw new TypeError("Illegal constructor"); }
}
Object.defineProperty(DOMStringMap.prototype, Symbol.toStringTag, { configurable: true, value: "DOMStringMap" });
global.DOMStringMap = DOMStringMap;
const datasetNames = new Map();
const datasetName = property => {
    let name = datasetNames.get(property);
    if (name === undefined) {
        name = /-[a-z]/.test(property) ? null : "data-" + property.replace(/[A-Z]/g, letter => "-" + letter.toLowerCase());
        if (datasetNames.size >= 512)
            datasetNames.clear();
        datasetNames.set(property, name);
    }
    return name;
};
const datasetValue = (element, property) => {
    const name = datasetName(property);
    return name === null ? null : mh.getAttribute(element, name);
};
const datasetAttribute = property => {
    const name = datasetName(property);
    if (name === null)
        throw domException("Invalid dataset property name", "SyntaxError");
    return name;
};

const linesFragment = text => {
    const fragment = document.createDocumentFragment();
    text.split(/\r\n|\r|\n/).forEach((line, index) => {
        if (index)
            fragment.appendChild(document.createElement("br"));
        if (line)
            fragment.appendChild(document.createTextNode(line));
    });
    return fragment;
};
class HTMLElement extends Element {
    constructor() {
        const definition = customElementDefinitions.get(new.target);
        if (!definition)
            throw new TypeError("Illegal constructor");
        const entry = definition.stack[definition.stack.length - 1];
        if (entry) {
            if (entry.used)
                throw domException("The custom element is already constructed.", "InvalidStateError");
            entry.used = true;
            const { prototype } = new.target;
            if (Object.getPrototypeOf(entry.element) !== prototype)
                Object.setPrototypeOf(entry.element, prototype);
            return entry.element;
        }
        const { prototype } = new.target;
        if (!definition.formAssociated && definition.localName === definition.name && typeof prototype === "object" && prototype !== null) {
            const created = mh.createElement(definition.localName, null, prototype, definition.reactions);
            nodeState.set(created, { customDefinition: definition, customState: "custom" });
            return created;
        }
        const element = mh.createElement(definition.localName, null, prototype);
        if (Object.getPrototypeOf(element) !== prototype)
            Object.setPrototypeOf(element, prototype);
        const data = state(element);
        data.customDefinition = definition;
        customized(element, data);
        if (definition.localName !== definition.name)
            mh.setAttribute(element, "is", definition.name);
        return element;
    }
    attachInternals() {
        const { customIsValue, customDefinition, customState, internals } = state(this);
        const name = mh.localName(this);
        const definition = customDefinition ?? customDefinitionFor(this);
        if (customIsValue || !definition || definition.name !== name || definition.localName !== name)
            throw domException("Only an autonomous custom element can have internals.", "NotSupportedError");
        if (definition.disableInternals)
            throw domException("The custom element disables its internals.", "NotSupportedError");
        if (internals)
            throw domException("The internals of this element are already attached.", "NotSupportedError");
        if (customState !== "precustomized" && customState !== "custom")
            throw domException("The custom element is not constructed yet.", "NotSupportedError");
        return state(this).internals = new ElementInternals(validityKey, this);
    }
    get innerText() { return mh.renderedText(this); }
    set innerText(value) {
        value = value === null ? "" : `${value}`;
        if (/[\r\n]/.test(value))
            this.replaceChildren(linesFragment(value));
        else
            this.textContent = value;
    }
    get outerText() { return mh.renderedText(this); }
    set outerText(value) {
        const parent = this.parentNode;
        if (!parent)
            throw domException("The element has no parent.", "NoModificationAllowedError");
        const { previousSibling: previous, nextSibling: next } = this;
        const fragment = linesFragment(value === null ? "" : `${value}`);
        if (!fragment.firstChild)
            fragment.append("");
        parent.replaceChild(fragment, this);
        const joinNext = node => {
            const following = node?.nextSibling;
            if (node?.nodeType !== 3 || following?.nodeType !== 3)
                return;
            node.appendData(following.data);
            following.remove();
        };
        joinNext(next?.previousSibling);
        joinNext(previous);
    }
    get style() {
        const data = state(this);
        return data.style || (data.style = new CSSStyleDeclaration(this));
    }
    set style(value) { this.style.cssText = value; }
    get dataset() {
        const element = this;
        const data = state(this);
        return data.dataset || (data.dataset = new Proxy(Object.create(DOMStringMap.prototype), {
            get(target, property) {
                if (typeof property !== "string")
                    return Reflect.get(target, property);
                const value = datasetValue(element, property);
                return value === null ? Reflect.get(target, property) : value;
            },
            set(target, property, value) {
                if (typeof property !== "string")
                    return Reflect.set(target, property, value);
                setAttribute(element, datasetAttribute(property), String(value));
                return true;
            },
            deleteProperty(target, property) {
                if (typeof property !== "string")
                    return Reflect.deleteProperty(target, property);
                removeAttribute(element, datasetAttribute(property));
                return true;
            },
            has(target, property) { return Reflect.has(target, property) || typeof property === "string" && datasetValue(element, property) !== null; },
            ownKeys(target) { return element.getAttributeNames().filter((name) => name.startsWith("data-") && !/[A-Z]/.test(name)).map((name) => name.slice(5).replace(/-([a-z])/g, (_, letter) => letter.toUpperCase())).concat(Reflect.ownKeys(target)); },
            getOwnPropertyDescriptor(target, property) {
                if (typeof property !== "string")
                    return Reflect.getOwnPropertyDescriptor(target, property);
                const value = datasetValue(element, property);
                return value === null ? Reflect.getOwnPropertyDescriptor(target, property) : { value, writable: true, enumerable: true, configurable: true };
            },
            defineProperty(target, property, descriptor) {
                if (typeof property !== "string")
                    return Reflect.defineProperty(target, property, descriptor);
                if (!("value" in descriptor) || !descriptor.configurable || !descriptor.enumerable || !descriptor.writable)
                    return false;
                setAttribute(element, datasetAttribute(property), String(descriptor.value));
                return true;
            },
            preventExtensions() { return false; },
        }));
    }
    get offsetWidth() { return Math.round(mh.elementMetric(this, 8)); }
    get offsetHeight() { return Math.round(mh.elementMetric(this, 9)); }
    get offsetTop() { return Math.round(mh.elementMetric(this, 7)); }
    get offsetLeft() { return Math.round(mh.elementMetric(this, 6)); }
    get offsetParent() { return mh.offsetParent(this); }
    get tabIndex() {
        const value = parseInteger(mh.getAttribute(this, "tabindex"));
        if (value >= -largestInteger - 1 && value <= largestInteger)
            return value;
        return /^(a|area|button|frame|iframe|input|object|select|textarea)$/.test(controlTag(this)) || summaryDetails(this) ? 0 : -1;
    }
    set tabIndex(value) { setAttribute(this, "tabindex", `${value | 0}`); }
    focus(options) { focusElement(elementBrand(this), !!options?.preventScroll, options?.focusVisible === undefined ? undefined : !!options.focusVisible); }
    blur() { blurElement(elementBrand(this)); }
    click() {
        const outerPageScript = runsInsidePageScript;
        runsInsidePageScript = true;
        try {
            clickElement(this);
        } finally {
            runsInsidePageScript = outerPageScript;
        }
    }
}
reflect(HTMLElement.prototype, "title");
reflect(HTMLElement.prototype, "lang");
reflect(HTMLElement.prototype, "dir", "dir", "enumerated", { values: ["ltr", "rtl", "auto"] });
reflectAll(HTMLElement.prototype, { boolean: "autofocus inert" });
reflect(HTMLElement.prototype, "inputMode", "inputmode", "enumerated", { values: ["none", "text", "tel", "url", "email", "numeric", "decimal", "search"] });
reflect(HTMLElement.prototype, "enterKeyHint", "enterkeyhint", "enumerated", { values: ["enter", "done", "go", "next", "previous", "search", "send"] });
reflect(HTMLElement.prototype, "accessKey", "accesskey");
reflect(HTMLElement.prototype, "hidden", "hidden", "boolean");
getter(HTMLElement.prototype, "draggable", function () {
    const value = asciiLower(mh.getAttribute(this, "draggable") ?? "");
    if (value === "true" || value === "false")
        return value === "true";
    const tag = controlTag(this);
    return tag === "img" || (tag === "a" && mh.getAttribute(this, "href") !== null);
}, function (value) { setAttribute(this, "draggable", `${!!value}`); });
getter(HTMLElement.prototype, "contentEditable", function () {
    const value = mh.getAttribute(this, "contenteditable");
    const state = value === null ? "inherit" : asciiLower(value) || "true";
    return ["true", "false", "plaintext-only"].includes(state) ? state : "inherit";
}, function (value) {
    value = asciiLower(`${value}`);
    if (value === "inherit")
        removeAttribute(this, "contenteditable");
    else if (["true", "false", "plaintext-only"].includes(value))
        setAttribute(this, "contenteditable", value);
    else
        throw domException("The value is not a valid editing state.", "SyntaxError");
});
reflectAll(Element.prototype, {
    nullable: "role " + ["Atomic", "AutoComplete", "BrailleLabel", "BrailleRoleDescription", "Busy", "Checked", "ColCount", "ColIndex", "ColIndexText", "ColSpan",
        "Current", "Description", "Disabled", "Expanded", "HasPopup", "Hidden", "Invalid", "KeyShortcuts", "Label", "Level", "Live", "Modal", "MultiLine",
        "MultiSelectable", "Orientation", "Placeholder", "PosInSet", "Pressed", "ReadOnly", "Relevant", "Required", "RoleDescription", "RowCount", "RowIndex",
        "RowIndexText", "RowSpan", "Selected", "SetSize", "Sort", "ValueMax", "ValueMin", "ValueNow", "ValueText"]
        .map(name => `aria${name}:aria-${name.toLowerCase()}`).join(" "),
});
const inheritedAttributeState = (element, attribute, states, fallback) => {
    for (let node = element; node && node.nodeType === 1; node = node.parentNode) {
        const value = mh.getAttribute(node, attribute);
        if (value === null)
            continue;
        const state = states[value.toLowerCase()];
        if (state !== undefined)
            return state;
    }
    return fallback;
};
getter(HTMLElement.prototype, "spellcheck", function () {
    return inheritedAttributeState(this, "spellcheck", { "": true, "true": true, "false": false }, true);
}, function (value) { setAttribute(this, "spellcheck", value ? "true" : "false"); });
getter(HTMLElement.prototype, "translate", function () {
    return inheritedAttributeState(this, "translate", { "": true, "yes": true, "no": false }, true);
}, function (value) { setAttribute(this, "translate", value ? "yes" : "no"); });
const cryptographicNonces = new WeakMap();
const nonceAccessors = [function () {
    const nonce = cryptographicNonces.get(this);
    return nonce !== undefined ? nonce : mh.getAttribute(this, "nonce") || "";
}, function (value) { cryptographicNonces.set(this, String(value)); }];
getter(HTMLElement.prototype, "nonce", ...nonceAccessors);
installHandlers(HTMLElement.prototype);

class SVGElement extends Element {
    get style() {
        const data = state(this);
        return data.style || (data.style = new CSSStyleDeclaration(this));
    }
    get dataset() { return Object.getOwnPropertyDescriptor(HTMLElement.prototype, "dataset").get.call(this); }
    get ownerSVGElement() { return this.closest("svg"); }
}
getter(SVGElement.prototype, "nonce", ...nonceAccessors);
for (const name of ["focus", "blur", "tabIndex"])
    Object.defineProperty(SVGElement.prototype, name, Object.getOwnPropertyDescriptor(HTMLElement.prototype, name));
installHandlers(SVGElement.prototype);
class SVGGraphicsElement extends SVGElement {
    getBBox() {
        const bounds = mh.svgBounds(this);
        return bounds ? new DOMRect(...bounds) : new DOMRect();
    }
    getScreenCTM() {
        const values = mh.svgTransform(this);
        return values && createMatrix(DOMMatrix, matrix2D(...values), true);
    }
}
class SVGSVGElement extends SVGGraphicsElement {
    createSVGPoint() { return new DOMPoint(); }
}
const svgGraphicsTags = new Set(["a", "circle", "defs", "ellipse", "foreignobject", "g", "image", "line", "path", "polygon", "polyline", "rect", "switch", "symbol", "text", "textpath", "tspan", "use"]);

const chosenTarget = (element, target) => {
    target ??= mh.query(document, "base[target]")?.getAttribute("target") ?? "";
    if (/[\t\n\r]/.test(target) && target.includes("<"))
        target = "_blank";
    const rel = asciiLower(mh.getAttribute(element, "rel") ?? "").split(/[\t\n\f\r ]+/);
    const noreferrer = rel.includes("noreferrer");
    const noopener = noreferrer || rel.includes("noopener") || (asciiLower(target) === "_blank" && !rel.includes("opener"));
    return [target || "_self", noopener, noreferrer];
};
const sendPings = (anchor, address) => {
    for (const token of (mh.getAttribute(anchor, "ping") ?? "").split(/[\t\n\f\r ]+/)) {
        const receiver = token ? mh.resolve(token) : null;
        if (receiver === null || !/^https?:/.test(receiver))
            continue;
        const headers = ["Content-Type", "text/ping", "Ping-To", address];
        if (new URL(receiver).origin === global.origin || location.protocol !== "https:")
            headers.push("Ping-From", document.URL);
        mh.request("POST", receiver, headers, "PING", () => {}, { __proto__: null, mode: "no-cors", credentials: "include", referrer: "", keepalive: true, auditsLink: true }, true);
    }
};
const activate = (element, userActivated = false, bubbles = true) => {
    const subject = mh.clickSubject(element, bubbles);
    if (subject === undefined)
        return;
    const name = subject === null ? "" : mh.localName(subject);
    if (name === "a" || name === "area") {
        const anchor = subject;
        const [target, noopener, noreferrer] = chosenTarget(anchor, mh.getAttribute(anchor, "target"));
        const address = mh.resolve(mh.getAttribute(anchor, "href") ?? mh.getAttribute(anchor, "xlink:href"));
        if (address === null)
            return;
        const policy = noreferrer ? "no-referrer" : mh.getAttribute(anchor, "referrerpolicy") || "";
        const download = mh.getAttribute(anchor, "download");
        if (mh.getAttribute(anchor, "ping"))
            sendPings(anchor, address);
        if (download === null || !mh.download(address, download, policy))
            mh.openWindow(address, target, userActivated, policy, noopener);
        return;
    }
    activateControl(element, subject);
};
const isInDocument = node => mh.nodeType(mh.composedRoot(node)) === 9;
let keyboardFocus = false, visibleFocus = true;
const focusByPointer = element => {
    keyboardFocus = false;
    focusElement(element, false, null);
};
const takesKeyboardInput = element => {
    const tag = controlTag(element);
    if (tag === "input")
        return !formTypeIn(pointerOnlyTypes, formControlType(element, "input"));
    return tag === "textarea" || tag === "select" || mh.closest(element, "[contenteditable]:not([contenteditable=false i])") !== null;
};
const focusElement = (element, preventScroll = false, focusVisible = undefined) => {
    if (nodeDocument(element) !== document || !isInDocument(element))
        return;
    const label = controlTag(element) === "label";
    if (activeElement === element && !frameFocused && !mh.shadowRoot(element) && !label) {
        mh.focusControl(element, true);
        return;
    }
    const control = label ? labeledControl(element) : null;
    const target = focusTarget(element) ?? (control ? focusTarget(control) : null);
    if (target === null)
        return;
    if (target !== element)
        return focusElement(target, preventScroll, focusVisible);
    if (activeElement === element && !frameFocused)
        return;
    const previous = frameFocused ? null : activeElement;
    if (frameFocused) {
        activeElement = null;
        frameFocused = false;
    } else if (previous && previous !== document.body) {
        unfocusElement(previous, element);
    }
    activeElement = element;
    if (typeof focusVisible !== "boolean")
        visibleFocus = takesKeyboardInput(element) || (focusVisible !== null && (keyboardFocus || visibleFocus || !previous || previous === document.body));
    mh.focusControl(element, true, focusVisible ?? visibleFocus);
    if (activeElement !== element)
        return;
    const related = previous && previous !== document.body ? previous : null;
    dispatch(element, trustEvent(new FocusEvent("focus", { composed: true, view: global, relatedTarget: related })));
    dispatch(element, trustEvent(new FocusEvent("focusin", { bubbles: true, composed: true, view: global, relatedTarget: related })));
    if (!preventScroll && activeElement === element)
        mh.reveal(element, centerIfNeeded, centerIfNeeded, 0, 0);
};
const blurElement = element => {
    if (activeElement !== element)
        return;
    if (frameFocused) {
        activeElement = null;
        frameFocused = false;
        return;
    }
    unfocusElement(element, null);
};
const clicksInProgress = [];
const clickTraits = { refused: -1, disabled: 1, idle: 2, checkbox: 4, checked: 8, indeterminate: 16, connected: 32 };
const syntheticClickInit = Object.freeze({ __proto__: null, bubbles: true, cancelable: true, composed: true, view: global, pointerId: -1 });
class SyntheticClickState {
    constructor() {
        this.type = "click";
        this.bubbles = this.cancelable = this.composed = true;
        this.defaultPrevented = false;
        this.target = this.currentTarget = null;
        this.eventPhase = 0;
        this.trusted = false;
        this.timeStamp = mh.now();
        this.stopped = this.immediate = this.dispatching = this.uninitialized = this.passive = false;
        this.path = null;
    }
}
const shareClickFields = (names, value) => {
    for (const name of names)
        SyntheticClickState.prototype[name] = value;
};
shareClickFields(["detail", "screenX", "screenY", "clientX", "clientY", "movementX", "movementY", "button", "buttons", "pressure", "tangentialPressure",
    "tiltX", "tiltY", "azimuthAngle", "twist", "persistentDeviceId"], 0);
shareClickFields(["ctrlKey", "shiftKey", "altKey", "metaKey", "isPrimary"], false);
shareClickFields(["width", "height"], 1);
shareClickFields(["view"], syntheticClickInit.view);
shareClickFields(["relatedTarget"], null);
shareClickFields(["modifiers"], extendedModifierInit(syntheticClickInit));
shareClickFields(["pointerId"], syntheticClickInit.pointerId);
shareClickFields(["altitudeAngle"], Math.PI / 2);
shareClickFields(["pointerType"], "");
const syntheticClick = () => {
    preparedState = new SyntheticClickState();
    return new PointerEvent("click", syntheticClickInit, preparedState);
};
const heardRoute = (target, type, composed) => {
    const route = mh.eventRoute(target, type, routeOptions(type, composed, true));
    return route === null || route.length === 1 ? null : route;
};
const inputEventInit = Object.freeze({ __proto__: null, bubbles: true, composed: true });
const changeEventInit = Object.freeze({ __proto__: null, bubbles: true });
const announceControlChange = control => {
    const inputRoute = heardRoute(control, "input", true);
    if (inputRoute !== null)
        dispatch(control, trustEvent(new Event("input", inputEventInit)), inputRoute);
    const changeRoute = heardRoute(control, "change", false);
    if (changeRoute !== null)
        dispatch(control, trustEvent(new Event("change", changeEventInit)), changeRoute);
};
const cancelActivation = (element, checked, indeterminate, previousRadio = null) => {
    const type = formControlType(element, "input");
    if (type === "checkbox") {
        setChecked(element, checked);
        mh.controlIndeterminate(element, indeterminate);
    } else if (type === "radio") {
        if (previousRadio && radioGroup(element).includes(previousRadio))
            setChecked(previousRadio, true);
        else
            setChecked(element, false);
    }
};
const clickCheckbox = (element, traits) => {
    const route = heardRoute(element, "click", true);
    if (route !== null) {
        if (!dispatch(element, syntheticClick(), route)) {
            cancelActivation(element, (traits & clickTraits.checked) !== 0, (traits & clickTraits.indeterminate) !== 0);
            return;
        }
        traits = mh.clickTraits(element, false);
        if (!(traits & clickTraits.checkbox)) {
            activate(element);
            return;
        }
    }
    if (traits & clickTraits.connected)
        announceControlChange(element);
};
const clickElement = element => {
    if (clicksInProgress.length !== 0 && clicksInProgress.includes(element))
        return;
    const traits = mh.clickTraits(element, true);
    if (traits === clickTraits.refused)
        throw illegalInvocation();
    if (traits & clickTraits.disabled)
        return;
    clicksInProgress.push(element);
    try {
        if (traits & clickTraits.checkbox)
            clickCheckbox(element, traits);
        else if (traits & clickTraits.idle)
            clickIdleElement(element);
        else
            clickActivation(element, syntheticClick(), false);
    } finally {
        clicksInProgress.pop();
    }
};
const clickIdleElement = element => {
    const route = heardRoute(element, "click", true);
    if (route !== null && dispatch(element, syntheticClick(), route) && !(mh.clickTraits(element, false) & clickTraits.idle))
        activate(element);
};
const legacyPreActivation = (origin, target = origin instanceof Element ? mh.clickSubject(origin) : null) => {
    if (!target || controlTag(target) !== "input")
        return null;
    const type = formControlType(target, "input");
    const checked = mh.controlChecked(target), indeterminate = mh.controlIndeterminate(target);
    if (type === "checkbox") {
        setChecked(target, !checked);
        mh.controlIndeterminate(target, false);
        return () => cancelActivation(target, checked, indeterminate);
    }
    if (type === "radio") {
        const previous = checked ? target : radioGroup(target).find(radio => radio !== target && mh.controlChecked(radio)) ?? null;
        setChecked(target, true);
        return () => cancelActivation(target, checked, indeterminate, previous);
    }
    return null;
};
const heldSubmissions = new Map();
const holdSubmission = (target, control = target instanceof Element ? mh.clickSubject(target) : null) => {
    const tag = control ? controlTag(control) : "";
    const type = tag === "button" || tag === "input" ? formControlType(control, tag) : "";
    const form = type === "submit" || type === "image" ? formOwner(control) : null;
    if (!form || heldSubmissions.has(form))
        return null;
    heldSubmissions.set(form, null);
    return () => {
        const start = heldSubmissions.get(form);
        heldSubmissions.delete(form);
        start?.();
    };
};
const clickActivation = (target, event, userActivated, origin = target) => {
    const { bubbles } = event;
    const subject = mh.clickSubject(target, bubbles);
    const release = subject ? holdSubmission(target, subject) : null;
    const revert = subject ? legacyPreActivation(target, subject) : null;
    if (!release)
        return runClickActivation(target, event, userActivated, revert, origin, bubbles);
    try {
        return runClickActivation(target, event, userActivated, revert, origin, bubbles);
    } finally {
        release();
    }
};
const runClickActivation = (target, event, userActivated, revert, origin, bubbles) => {
    const proceed = dispatch(origin, event);
    if (proceed) {
        if (controlTag(target) === "input" && formControlType(target, "input") === "image") {
            const { clientX, clientY, pointerId } = event;
            const [left, top] = mh.rect(target);
            activationPoints.set(target, pointerId === -1 ? [0, 0] : [clientX - left, clientY - top].map(value => Math.max(0, Math.round(value))));
        }
        activate(target, userActivated, bubbles);
    }
    else if (revert)
        revert();
    return proceed;
};
const activationPoints = new WeakMap();
const isInteractive = element => {
    const tag = controlTag(element);
    if (!tag)
        return false;
    if (/^(button|details|embed|iframe|label|select|textarea)$/.test(tag))
        return true;
    const required = { a: "href", audio: "controls", video: "controls", img: "usemap" }[tag];
    return required !== undefined && mh.getAttribute(element, required) !== null || !Number.isNaN(parseInteger(mh.getAttribute(element, "tabindex")))
        || tag === "input" && formControlType(element, "input") !== "hidden";
};
const interactiveContent = "a[href], button, input, label, summary, details, select, textarea, iframe, embed, audio[controls], video[controls], img[usemap], object[usemap]";
const activateControl = (element, control = mh.closest(element, interactiveContent)) => {
    control ??= mh.closest(element, "audio[controls], video[controls]");
    const tag = control ? mh.localName(control) : "";
    if ((tag === "audio" || tag === "video") && control instanceof htmlClasses.HTMLMediaElement) {
        if (mh.mediaAvailable()) {
            if (control.paused) control.play().catch(() => {});
            else control.pause();
        }
        return;
    }
    if (tag === "label") {
        for (let inner = element; inner !== control; inner = mh.parent(inner)) {
            if (isInteractive(inner))
                return;
        }
        const target = labeledControl(control);
        const button = target ? null : closestControlAncestor(control, "button");
        if (target && target !== element && !mh.contains(target, element)) {
            if (!mh.controlDisabled(target))
                focusElement(target, false, keyboardFocus ? undefined : null);
            clickElement(target);
        }
        else if (button)
            activateControl(element, button);
        return;
    }
    if (tag === "summary" || tag === "details") {
        const details = summaryDetails(control);
        if (details)
            setDetailsOpen(details, !isOpen(details));
        return;
    }
    if (tag === "button" || tag === "input") {
        const type = (mh.getAttribute(control, "type") || (tag === "button" ? "submit" : "text")).toLowerCase();
        if (type !== "checkbox" && type !== "radio" && mh.controlDisabled(control))
            return;
        if (tag === "input" && type === "file") {
            chooseFiles(control);
            return;
        }
        const form = type === "submit" || type === "image" || type === "reset" ? formOwner(control) : null;
        if ((type === "checkbox" || type === "radio") && isInDocument(control))
            announceControlChange(control);
        if (form && type !== "reset")
            requestFormSubmission(form, control);
        else if (form)
            resetForm(form);
        else if (popoverInvoker(control))
            activatePopoverTarget(control, element);
    }
};

const makeTouchPointer = (contact, type, button, relatedTarget, position, samples) => {
    const { touch, timestamp, pressure } = position;
    const boundary = type === "pointerenter" || type === "pointerleave";
    const cancelable = !boundary && !["gotpointercapture", "lostpointercapture", "pointercancel", "pointerrawupdate"].includes(type);
    const event = new PointerEvent(type, {
        view: homeWindow, bubbles: !boundary, composed: !boundary, cancelable,
        clientX: touch.clientX, clientY: touch.clientY, screenX: touch.screenX, screenY: touch.screenY,
        pointerId: touch.identifier + 2, pointerType: "touch", isPrimary: contact.isPrimary,
        pressure, buttons: contact.buttons, button, relatedTarget, detail: type === "click" ? 1 : 0,
        coalescedEvents: samples,
    });
    eventSlot(event).timeStamp = timestamp;
    mousePagePosition.set(event, [touch.pageX, touch.pageY]);
    trustEvent(event);
    return event;
};
const pointerEventFor = (contact, target, type, button = -1, relatedTarget = null, previous = null, positions = null) => {
    if (!target) return true;
    const position = previous || { touch: contact.touch, timestamp: contact.timestamp, pressure: contact.buttons ? 0.5 : 0 };
    const samples = positions?.map(point => makeTouchPointer(contact, type, button, relatedTarget, point));
    const event = makeTouchPointer(contact, type, button, relatedTarget, position, samples);
    if (samples) eventSlot(event).samples = samples;
    if (type !== "pointerrawupdate" && type !== "pointercancel")
        contact.lastPointer = position;
    return dispatch(target, event);
};
const pointerAncestors = target => {
    const result = [];
    for (let node = target; node instanceof Element; node = scrollParent(node))
        result.push(node);
    return result;
};
const pointerBoundary = (contact, target) => {
    const previous = contact.pointerTarget;
    if (previous === target) return;
    const oldPath = pointerAncestors(previous), newPath = pointerAncestors(target);
    let oldIndex = oldPath.length, newIndex = newPath.length;
    while (oldIndex && newIndex && oldPath[oldIndex - 1] === newPath[newIndex - 1]) {
        --oldIndex;
        --newIndex;
    }
    pointerEventFor(contact, previous, "pointerout", -1, target);
    for (let i = 0; i < oldIndex; ++i)
        pointerEventFor(contact, oldPath[i], "pointerleave", -1, target);
    contact.pointerTarget = target;
    pointerEventFor(contact, target, "pointerover", -1, previous);
    while (newIndex)
        pointerEventFor(contact, newPath[--newIndex], "pointerenter", -1, previous);
};
const updatePointerCapture = (contact, target) => {
    const previous = contact.capture;
    if (contact.pendingCapture && !contact.pendingCapture.isConnected)
        contact.pendingCapture = null;
    if (previous !== contact.pendingCapture) {
        contact.capture = contact.pendingCapture;
        if (previous)
            pointerEventFor(contact, previous.isConnected ? previous : document, "lostpointercapture");
        if (contact.capture) {
            pointerBoundary(contact, contact.capture);
            pointerEventFor(contact, contact.capture, "gotpointercapture");
        }
    }
    if (!contact.capture && target)
        pointerBoundary(contact, target);
};
let mouseHover = null;
const dispatchTouchMouse = (contact, target, type, relatedTarget = null) => {
    const touch = contact.touch;
    const boundary = type === "mouseenter" || type === "mouseleave";
    const event = new MouseEvent(type, { view: homeWindow, bubbles: !boundary, cancelable: !boundary, composed: !boundary,
        screenX: touch.screenX, screenY: touch.screenY, clientX: touch.clientX, clientY: touch.clientY, relatedTarget,
        button: type === "mousedown" || type === "mouseup" ? 0 : -1,
        buttons: type === "mousedown" ? 1 : 0, detail: type === "mousedown" || type === "mouseup" ? 1 : 0 });
    mousePagePosition.set(event, [touch.pageX, touch.pageY]);
    trustEvent(event);
    return dispatch(target, event);
};
const mouseBoundary = (contact, target) => {
    const previous = mouseHover && isInDocument(mouseHover) ? mouseHover : null;
    if (previous === target) return;
    const oldPath = pointerAncestors(previous), newPath = pointerAncestors(target);
    let oldIndex = oldPath.length, newIndex = newPath.length;
    while (oldIndex && newIndex && oldPath[oldIndex - 1] === newPath[newIndex - 1]) {
        --oldIndex;
        --newIndex;
    }
    if (previous) {
        dispatchTouchMouse(contact, previous, "mouseout", target);
        for (let i = 0; i < oldIndex; ++i)
            dispatchTouchMouse(contact, oldPath[i], "mouseleave", target);
    }
    mouseHover = target;
    dispatchTouchMouse(contact, target, "mouseover", previous);
    while (newIndex)
        dispatchTouchMouse(contact, newPath[--newIndex], "mouseenter", previous);
};
const choiceHeading = 1, choiceEnabled = 2, choiceChosen = 4;
let openedChoices = null;
const isRendered = element => getComputedStyle(element).display !== "none";
const openChoices = select => {
    if (!isInDocument(select) || mh.controlDisabled(select))
        return;
    const options = [], labels = [], flags = [];
    let group = null, groupShown = true, groupDisabled = false;
    const list = (option, label, flag) => {
        options.push(option);
        labels.push(label.replace(/[\t\n\f\r ]+/g, " ").trim());
        flags.push(flag);
    };
    for (const option of selectOptions(select)) {
        const parent = closestControlAncestor(option, "optgroup");
        if (parent !== group) {
            group = parent;
            groupShown = !group || isRendered(group);
            groupDisabled = !!group && mh.getAttribute(group, "disabled") !== null;
            if (group && groupShown)
                list(null, mh.getAttribute(group, "label") ?? "", choiceHeading);
        }
        if (!groupShown || !isRendered(option))
            continue;
        const enabled = !groupDisabled && mh.getAttribute(option, "disabled") === null;
        list(option, mh.getAttribute(option, "label") || collapsedText(option),
            (enabled ? choiceEnabled : 0) | (mh.controlChecked(option) ? choiceChosen : 0));
    }
    openedChoices = { select, options, flags };
    mh.openChoices(select, mh.getAttribute(select, "multiple") !== null, labels, flags);
};
let openedFiles = null;
const chooseFiles = input => {
    if (!mh.userActivated()) {
        console.warn("A file chooser can only be shown after a user action.");
        return;
    }
    openedFiles = input;
    mh.chooseFiles(input, mh.getAttribute(input, "accept") ?? "", mh.getAttribute(input, "capture"), mh.getAttribute(input, "multiple") !== null);
};
const finishFiles = entries => {
    const input = openedFiles;
    openedFiles = null;
    if (!input || formControlType(input, "input") !== "file")
        return;
    const files = [];
    for (let index = 0; index < entries.length; index += 4) {
        const [contents, name, type, modified] = entries.slice(index, index + 4);
        files.push(createFile(new Uint8Array(contents), name, type, modified));
    }
    if (!files.length) {
        dispatch(input, trustEvent(new Event("cancel", { bubbles: true })));
        return;
    }
    setFiles(input, new FileList(fileListKey, files));
    dispatch(input, trustEvent(new Event("input", { bubbles: true, composed: true })));
    dispatch(input, trustEvent(new Event("change", { bubbles: true })));
};
const reachesTopWindow = () => {
    try {
        return global.top.document !== undefined;
    } catch {
        return false;
    }
};
const showControlPicker = control => {
    const tag = controlTag(control), type = tag === "input" ? formControlType(control, "input") : tag;
    if (mh.controlDisabled(control) || (tag === "input" && mh.getAttribute(control, "readonly") !== null && formTypeIn(readOnlyTypes, type)))
        throw domException("The control cannot be changed.", "InvalidStateError");
    if (type !== "file" && type !== "color" && !reachesTopWindow())
        throw domException("The picker cannot be shown in a frame of another origin.", "SecurityError");
    if (!mh.userActivated())
        throw domException("The picker can only be shown after a user action.", "NotAllowedError");
    if (tag === "select" && !isRendered(control))
        throw domException("The control is not rendered.", "NotSupportedError");
    if (type === "file")
        chooseFiles(control);
    else if (tag === "select")
        openChoices(control);
};
const finishChoices = positions => {
    const { select, options, flags } = openedChoices ?? {};
    openedChoices = null;
    if (!positions || !select || !isInDocument(select) || mh.controlDisabled(select))
        return;
    const present = selectOptions(select);
    const wanted = new Set(positions.filter(position => flags[position] & choiceEnabled).map(position => options[position]));
    const multiple = mh.getAttribute(select, "multiple") !== null;
    const listed = new Set(options.filter((option, position) => flags[position] & choiceEnabled));
    const before = chosenOptions(select);
    if (multiple) {
        for (const option of present)
            if (listed.has(option) && mh.controlChecked(option) !== wanted.has(option))
                mh.setControlChecked(option, wanted.has(option));
    } else {
        const picked = present.find(option => wanted.has(option));
        if (!picked || picked === before[0])
            return;
        for (const option of present)
            mh.setControlChecked(option, option === picked, option !== picked);
    }
    const after = chosenOptions(select);
    if (after.length === before.length && after.every((option, index) => option === before[index]))
        return;
    dispatch(select, trustEvent(new Event("input", { bubbles: true, composed: true })));
    dispatch(select, trustEvent(new Event("change", { bubbles: true })));
};
const activateTouch = (contact, target) => {
    keyboardFocus = false;
    if (!(target instanceof Element) || !isInDocument(target))
        return;
    const pressed = mh.closest(target, "button, input, select, textarea");
    if (pressed && mh.matches(pressed, ":disabled"))
        return;
    let pressedSelect = null;
    if (!contact.suppressMouse) {
        mouseBoundary(contact, target);
        dispatchTouchMouse(contact, target, "mousemove");
        if (dispatchTouchMouse(contact, target, "mousedown")) {
            const control = mh.closest(target, "button, input, select, textarea, summary, [tabindex], [contenteditable]:not([contenteditable=false i])");
            if (control) {
                mh.placeFieldCaret(control, contact.touch.clientX, contact.touch.clientY);
                focusByPointer(control);
            } else {
                if (activeElement) blurElement(activeElement);
                mh.windowAction(mh.currentFrameId(), 1);
            }
            pressedSelect = mh.closest(target, "select");
        }
        dispatchTouchMouse(contact, target, "mouseup");
    }
    const revert = legacyPreActivation(target);
    if (pointerEventFor(contact, target, "click", 0))
        activate(target, true);
    else if (revert)
        revert();
    if (pressedSelect)
        openChoices(pressedSelect);
};
const stopSelectionHold = contact => {
    if (!contact.selectionHold) return;
    clearTimeout(contact.selectionHold);
    contact.selectionHold = 0;
};
const beginSelectionHold = contact => {
    contact.selectionHold = setTimeout(() => {
        contact.selectionHold = 0;
        if (!contact.pointerActive || contact.movedPastSlop || !contact.target.isConnected) return;
        const caret = mh.caretAtPoint(contact.touch.clientX, contact.touch.clientY);
        if (!caret) return;
        const [node, offset] = caret;
        const event = new Event("selectstart", { bubbles: true, cancelable: true });
        trustEvent(event);
        if (!dispatch(node.parentElement || node, event) || !node.isConnected) return;
        const word = /[\p{L}\p{M}\p{N}\p{Pc}]+|[^\p{L}\p{M}\p{N}\p{Pc}\s]/gu;
        for (const match of node.data.matchAll(word)) {
            const end = match.index + match[0].length;
            if (match.index > offset) return;
            if (offset > end) continue;
            const selection = documentSelection(document);
            selection.setBaseAndExtent(node, match.index, node, end);
            contact.selectionDrag = { node, first: match.index, last: end };
            contact.clickAllowed = false;
            return;
        }
    }, 480);
};
const extendTouchSelection = (contact, x = contact.touch.clientX, y = contact.touch.clientY) => {
    const start = contact.selectionDrag;
    if (!start?.node.isConnected) return false;
    const caret = mh.caretAtPoint(x, y);
    if (caret && caret[0].getRootNode() === start.node.getRootNode()) {
        const selection = documentSelection(document);
        const offset = compareRange({node: caret[0], offset: caret[1]}, {node: start.node, offset: start.first}) < 0
            ? start.last : start.first;
        if (selection.focusNode !== caret[0] || selection.focusOffset !== caret[1]
            || selection.anchorNode !== start.node || selection.anchorOffset !== offset)
            selection.setBaseAndExtent(start.node, offset, ...caret);
    }
    return true;
};
const selectionScrollStep = (position, low, high) => {
    const band = Math.min(28, (high - low) / 3);
    const distance = position < low + band ? position - low - band : position > high - band ? position - high + band : 0;
    return Math.max(-28, Math.min(28, distance * 0.4));
};
const selectionScrollPorts = (node) => {
    const ports = [];
    let root = node.getRootNode();
    for (let element = node.parentElement ?? root.host; element; element = element.parentElement ?? root.host) {
        root = element.parentNode?.getRootNode() ?? document;
        if (element === document.scrollingElement) break;
        if (element.scrollWidth <= element.clientWidth && element.scrollHeight <= element.clientHeight) continue;
        const style = getComputedStyle(element);
        const horizontal = /^(auto|scroll|overlay)$/.test(style.overflowX);
        const vertical = /^(auto|scroll|overlay)$/.test(style.overflowY);
        if (!horizontal && !vertical) continue;
        const viewport = mh.scrollPortRect(element, 0, 0, element.clientWidth, element.clientHeight, false);
        if (!viewport) continue;
        const left = Math.max(0, viewport[0]), top = Math.max(0, viewport[1]);
        const right = Math.min(innerWidth, viewport[0] + viewport[2]), bottom = Math.min(innerHeight, viewport[1] + viewport[3]);
        if (left < right && top < bottom)
            ports.push({ element, horizontal, vertical, left, top, right, bottom });
    }
    ports.push({ element: null, horizontal: true, vertical: true, left: 0, top: 0, right: innerWidth, bottom: innerHeight });
    return ports;
};
const scheduleSelectionScroll = contact => {
    if (contact.selectionScroll) return;
    contact.selectionScroll = requestAnimationFrame(() => {
        contact.selectionScroll = 0;
        if (activeTouches.get(contact.touch.identifier) !== contact || !contact.pointerActive || !contact.selectionDrag?.node.isConnected) return;
        const {clientX: x, clientY: y} = contact.touch;
        for (const {element, horizontal, vertical, left, top, right, bottom} of selectionScrollPorts(contact.selectionDrag.node)) {
            const dx = horizontal ? selectionScrollStep(x, left, right) : 0;
            const dy = vertical ? selectionScrollStep(y, top, bottom) : 0;
            if (!dx && !dy) continue;
            const before = element ? [element.scrollLeft, element.scrollTop] : mh.scrollPosition();
            if (element) element.scrollTo({ left: before[0] + dx, top: before[1] + dy, behavior: "instant" });
            else scrollTo({ left: before[0] + dx, top: before[1] + dy, behavior: "instant" });
            const after = element ? [element.scrollLeft, element.scrollTop] : mh.scrollPosition();
            if (before[0] === after[0] && before[1] === after[1]) continue;
            extendTouchSelection(contact, Math.max(left + 0.5, Math.min(right - 0.5, x)),
                Math.max(top + 0.5, Math.min(bottom - 0.5, y)));
            scheduleSelectionScroll(contact);
            break;
        }
    });
};
mh.registerTouch((phase, rows, cancelable) => {
    const [pageX, pageY] = mh.scrollPosition();
    const groups = new Map();
    const changed = new Map();
    const raw = [];
    for (const [identifier, clientX, clientY, screenX, screenY, hit, primary, tapAllowed, timestamp] of rows) {
        let contact = activeTouches.get(identifier);
        if (phase === 0) {
            if (contact) continue;
            const target = hit || document.documentElement || document;
            contact = { target, isPrimary: primary, startX: screenX, startY: screenY,
                clickAllowed: primary, pointerActive: true, buttons: 1 };
            if (activeTouches.size) {
                for (const other of activeTouches.values()) {
                    other.clickAllowed = false;
                    stopSelectionHold(other);
                }
            }
            activeTouches.set(identifier, contact);
        } else if (!contact) {
            continue;
        }
        const touch = new Touch({ identifier, target: contact.target, clientX, clientY, screenX, screenY,
            pageX: clientX + pageX, pageY: clientY + pageY, radiusX: 1, radiusY: 1, force: phase >= 2 && phase !== 4 ? 0 : 0.5 });
        contact.touch = touch;
        contact.timestamp = timestamp;
        contact.movedPastSlop ||= Math.hypot(screenX - contact.startX, screenY - contact.startY) > 8;
        if (!tapAllowed || phase === 4 || contact.movedPastSlop)
            contact.clickAllowed = false;
        let entry = changed.get(contact);
        if (!entry) changed.set(contact, entry = { hit, positions: [] });
        entry.hit = hit;
        if (phase === 1) {
            const position = { touch, timestamp, pressure: 0.5 };
            entry.positions.push(position);
            raw.push({ contact, hit, position });
        }
    }
    for (const { contact, hit, position } of raw) {
        if (!contact.pointerActive || !homeWindow.isSecureContext) continue;
        const { touch, timestamp } = contact;
        contact.touch = position.touch;
        contact.timestamp = position.timestamp;
        updatePointerCapture(contact, null);
        pointerEventFor(contact, contact.capture || hit || contact.target, "pointerrawupdate", -1, null, position, [position]);
        contact.touch = touch;
        contact.timestamp = timestamp;
    }
    const ending = phase === 2 || phase === 3;
    for (const [contact, { hit, positions }] of changed) {
        if (phase !== 4 && (phase !== 1 || contact.movedPastSlop)) {
            let group = groups.get(contact.target);
            if (!group) groups.set(contact.target, group = { changedTouches: [], timestamp: 0 });
            group.changedTouches.push(contact.touch);
            group.timestamp = Math.max(group.timestamp, contact.timestamp);
        }
        if (!contact.pointerActive) continue;
        if (phase === 0) {
            pointerBoundary(contact, contact.target);
            contact.dismissal = openPopovers.size ? pressedPopover(contact.target) : undefined;
            contact.pendingCapture = contact.target instanceof Element ? contact.target : null;
            contact.suppressMouse = !pointerEventFor(contact, contact.target, "pointerdown", 0);
        } else {
            const cancelled = phase === 3 || phase === 4;
            const previous = cancelled && contact.lastPointer ? { ...contact.lastPointer, timestamp: contact.timestamp } : null;
            updatePointerCapture(contact, hit || contact.target);
            const target = contact.capture || hit || contact.target;
            if (phase === 1) {
                pointerEventFor(contact, target, "pointermove", -1, null, null, positions);
            } else {
                const captured = contact.capture;
                contact.buttons = 0;
                if (phase === 2) mh.notifyUserActivation();
                if (phase === 2 && contact.dismissal !== undefined && !contact.movedPastSlop && pressedPopover(hit) === contact.dismissal)
                    hidePopoversAbove(contact.dismissal, false, true);
                pointerEventFor(contact, target, phase === 2 ? "pointerup" : "pointercancel", phase === 2 ? 0 : -1, null, previous);
                contact.pendingCapture = null;
                updatePointerCapture(contact, null);
                contact.pointerActive = false;
                pointerBoundary(contact, null);
                if (phase === 2 && contact.clickAllowed) {
                    const startPath = pointerAncestors(contact.target);
                    contact.clickTarget = captured || pointerAncestors(hit).find(node => startPath.includes(node));
                }
            }
        }
    }
    let proceed = true;
    if (phase !== 4) {
        const removed = ending ? changed : null;
        const touches = Array.from(activeTouches.values()).filter(contact => !removed?.has(contact)).map(contact => contact.touch);
        const copy = touch => new Touch({ ...touchData.get(touch), target: touch.target });
        for (const [target, { changedTouches, timestamp }] of groups) {
            const event = new TouchEvent(["touchstart", "touchmove", "touchend", "touchcancel"][phase], {
                bubbles: true, composed: true, cancelable: cancelable && phase !== 3, view: homeWindow,
                touches: touches.map(copy), targetTouches: touches.filter(touch => touch.target === target).map(copy),
                changedTouches: changedTouches.map(copy),
            });
            trustEvent(event);
            eventSlot(event).timeStamp = timestamp;
            if (!dispatch(target, event)) {
                proceed = false;
                for (const touch of changedTouches)
                    activeTouches.get(touch.identifier).clickAllowed = false;
            }
        }
    }
    for (const contact of changed.keys()) {
        if (phase === 0 && proceed && contact.isPrimary && activeTouches.size === 1)
            beginSelectionHold(contact);
        if (phase === 3 || phase === 4 || phase === 2 || contact.movedPastSlop || !proceed)
            stopSelectionHold(contact);
        if (phase === 1 && proceed && extendTouchSelection(contact)) {
            scheduleSelectionScroll(contact);
            proceed = false;
        }
        if (phase === 2 && contact.selectionDrag)
            offerSelectionCopy();
        if (phase >= 2 && contact.selectionScroll) {
            cancelAnimationFrame(contact.selectionScroll);
            contact.selectionScroll = 0;
        }
    }
    if (ending) {
        for (const contact of changed.keys()) {
            activeTouches.delete(contact.touch.identifier);
            if (phase === 2 && contact.clickAllowed && contact.clickTarget)
                activateTouch(contact, contact.clickTarget);
        }
    }
    return proceed;
});

const htmlClasses = {};
const defineElementClass = (name, tags, body, base) => {
    const parent = base || HTMLElement;
    const cls = body ? body(parent) : class extends parent {};
    Object.defineProperty(cls, "name", { value: name });
    htmlClasses[name] = cls;
    for (const tag of tags)
        tagClasses[tag] = cls;
    global[name] = cls;
    return cls;
};
const tagClasses = Object.create(null);

defineElementClass("HTMLAnchorElement", ["a"], (base) => class extends base {
    get text() { return this.textContent; }
    set text(value) { this.textContent = value; }
    toString() {
        if (!(this instanceof htmlClasses.HTMLAnchorElement) && !(this instanceof htmlClasses.HTMLAreaElement))
            throw illegalInvocation();
        return this.href;
    }
});
defineElementClass("HTMLAreaElement", ["area"]);
defineTokenList(Element.prototype, "part", "part");
defineTokenList(htmlClasses.HTMLAnchorElement.prototype, "relList", "rel");
defineTokenList(htmlClasses.HTMLAreaElement.prototype, "relList", "rel");
for (const prototype of [htmlClasses.HTMLAnchorElement.prototype, htmlClasses.HTMLAreaElement.prototype]) {
    reflect(prototype, "href", "href", "url");
    reflect(prototype, "target");
    reflect(prototype, "rel");
    reflect(prototype, "download");
    reflect(prototype, "hreflang");
    reflect(prototype, "type");
    for (const part of ["protocol", "host", "hostname", "port", "pathname", "search", "hash", "origin", "username", "password"]) {
        const read = element => {
            const { href } = element;
            return mh.getAttribute(element, "href") === null ? null : mh.urlParts(href);
        };
        Object.defineProperty(prototype, part, {
            get() {
                const parts = read(this);
                return parts ? readUrlPart[part](parts) : part === "protocol" ? ":" : "";
            },
            set: part === "origin" ? undefined : function (value) {
                value = usvString(value);
                const parts = read(this);
                const changed = parts && mh.setUrlPart(parts[0], urlPart[part], value);
                if (changed)
                    setAttribute(this, "href", changed[0]);
            },
            enumerable: true,
            configurable: true,
        });
    }
}
const loadedImages = new WeakSet();
defineElementClass("HTMLImageElement", ["img"], (base) => class extends base {
    get naturalWidth() { return mh.imageState(this)[0]; }
    get naturalHeight() { return mh.imageState(this)[1]; }
    get width() {
        const rect = mh.rect(this);
        if (rect[2] || rect[3])
            return Math.round(rect[2]);
        const value = parseInt(mh.getAttribute(this, "width"), 10);
        return isNaN(value) ? mh.imageState(this)[0] : value;
    }
    set width(value) { setAttribute(this, "width", reflectedKinds.unsigned[1](value, {})); }
    get height() {
        const rect = mh.rect(this);
        if (rect[2] || rect[3])
            return Math.round(rect[3]);
        const value = parseInt(mh.getAttribute(this, "height"), 10);
        return isNaN(value) ? mh.imageState(this)[1] : value;
    }
    set height(value) { setAttribute(this, "height", reflectedKinds.unsigned[1](value, {})); }
    get x() { return Math.round(mh.elementMetric(this, 10)); }
    get y() { return Math.round(mh.elementMetric(this, 11)); }
    get complete() { return mh.imageState(this)[2] !== 0; }
    get currentSrc() { return mh.imageState(this)[3]; }
    decode() {
        const state = mh.imageState(this);
        if (state[2] === 2)
            return Promise.resolve();
        if (state[2] === 1)
            return Promise.reject(domException("The source image cannot be decoded.", "EncodingError"));
        return new Promise((resolve, reject) => {
            const done = () => {
                removeListener.call(this, "load", done);
                removeListener.call(this, "error", fail);
                resolve();
            };
            const fail = () => {
                removeListener.call(this, "load", done);
                removeListener.call(this, "error", fail);
                reject(domException("The source image cannot be decoded.", "EncodingError"));
            };
            addListener.call(this, "load", done);
            addListener.call(this, "error", fail);
        });
    }
});
global.Image = function Image(width, height) {
    const image = document.createElement("img");
    if (width !== undefined)
        image.setAttribute("width", String(width));
    if (height !== undefined)
        image.setAttribute("height", String(height));
    return image;
};
reflect(htmlClasses.HTMLImageElement.prototype, "src", "src", "url");
reflect(htmlClasses.HTMLImageElement.prototype, "srcset");
reflect(htmlClasses.HTMLImageElement.prototype, "sizes");
reflect(htmlClasses.HTMLImageElement.prototype, "alt");
reflect(htmlClasses.HTMLImageElement.prototype, "useMap", "usemap");
reflect(htmlClasses.HTMLImageElement.prototype, "isMap", "ismap", "boolean");

const listedFormElements = "button, fieldset, input, object, output, select, textarea";
const applyFormIntrinsic = Reflect.apply;
const formWeakMapGet = WeakMap.prototype.get;
const formRegExpExec = RegExp.prototype.exec;
const formStringSplit = String.prototype.split;
const formStringPadEnd = String.prototype.padEnd;
const formStringPadStart = String.prototype.padStart;
const formStringSlice = String.prototype.slice;
const formStringIndexOf = String.prototype.indexOf;
const formStringReplace = String.prototype.replace;
const formCharCodeAt = String.prototype.charCodeAt;
const formFromCharCode = String.fromCharCode;
const formDateConstructor = Date;
const formRegExpConstructor = RegExp;
const formIsFinite = Number.isFinite;
const formIsNaN = Number.isNaN;
const formAbs = Math.abs;
const formRound = Math.round;
const formFloor = Math.floor;
const formTrunc = Math.trunc;
const formMin = Math.min;
const formMax = Math.max;
const formBigInt = BigInt;
const formNumberConstructor = Number;
const formExec = (pattern, value) => applyFormIntrinsic(formRegExpExec, pattern, [value]);
const typeTable = types => Object.assign({ __proto__: null }, ...types.map(type => ({ [type]: true })));
const formTypeIn = (types, type) => types[type] === true;
const formWeakGet = (map, key) => applyFormIntrinsic(formWeakMapGet, map, [key]);
const formAsciiLower = value => {
    let result = "";
    for (let i = 0; i < value.length; ++i) {
        const code = applyFormIntrinsic(formCharCodeAt, value, [i]);
        result += code >= 65 && code <= 90 ? formFromCharCode(code + 32) : value[i];
    }
    return result;
};
const formAsciiTrim = value => {
    let start = 0, end = value.length;
    const space = c => c === " " || c === "\t" || c === "\n" || c === "\r" || c === "\f";
    while (start < end && space(value[start])) ++start;
    while (end > start && space(value[end - 1])) --end;
    return applyFormIntrinsic(formStringSlice, value, [start, end]);
};
const controlTag = node => mh.isHtml(node) ? mh.localName(node) : "";
const closestControlAncestor = (element, tag) => mh.closestControl(element, tag);
const visitDescendants = (root, visit) => {
    let node = mh.firstChild(root);
    while (node) {
        if (visit(node)) return true;
        const first = mh.firstChild(node);
        if (first) {
            node = first;
            continue;
        }
        while (node !== root && !mh.nextSibling(node)) node = mh.parent(node);
        if (node === root) break;
        node = mh.nextSibling(node);
    }
    return false;
};
const setChecked = (element, checked) => {
    mh.setControlChecked(element, checked);
    if (!checked || formControlType(element, "input") !== "radio" || !mh.getAttribute(element, "name"))
        return;
    for (const other of radioGroup(element)) {
        if (other !== element)
            mh.setControlChecked(other, false);
    }
};
const inputDefaultTypes = typeTable(["hidden", "submit", "image", "reset", "button", "checkbox", "radio"]);
const labelableTags = new Set(["button", "input", "meter", "output", "progress", "select", "textarea"]);
const isLabelable = element => {
    const tag = controlTag(element);
    return labelableTags.has(tag) && (tag !== "input" || formControlType(element, "input") !== "hidden") || isFormAssociated(element);
};
const labeledControl = label => {
    const wanted = mh.getAttribute(label, "for");
    if (wanted !== null) {
        const element = mh.byId(wanted, mh.composedRoot(label, false));
        return element && isLabelable(element) ? element : null;
    }
    let control = null;
    visitDescendants(label, node => {
        if (isLabelable(node))
            control = node;
        return !!control;
    });
    return control;
};
const autofill = {
    get autocomplete() { return autofillValue(this); },
    set autocomplete(value) { setAttribute(this, "autocomplete", `${value}`); },
};
const labelsOf = element => sameNodeCollection(element, "labels", () => mh.queryAll(mh.composedRoot(element, false), "label").filter(label => labeledControl(label) === element));
const labelable = {
    get labels() {
        return isLabelable(this) ? labelsOf(this) : null;
    },
};
const submission = [["formAction", "formaction", "action"], ["formTarget", "formtarget"], ["formNoValidate", "formnovalidate", "boolean"]];
const encodings = ["application/x-www-form-urlencoded", "multipart/form-data", "text/plain"];
const inputValueMode = type => type === "file" ? 2 : formTypeIn(inputDefaultTypes, type) ? 1 : 0;
const inputTypes = mh.inputTypes();
const formControlType = (element, tag) => {
    if (tag === "input") return inputTypes[mh.inputType(element)];
    const type = formAsciiLower(mh.getAttribute(element, "type") ?? "");
    if (tag === "button") return type === "button" || type === "reset" ? type : "submit";
    return tag;
};
const formOwner = mh.formOwner;
const isSubmitter = element => element instanceof htmlClasses.HTMLButtonElement && element.type === "submit" ||
    element instanceof htmlClasses.HTMLInputElement && (element.type === "submit" || element.type === "image");
const validateSubmitter = (form, element) => {
    if (element == null) return;
    if (!isSubmitter(element)) throw new TypeError("Expected a submit button.");
    if (element.form !== form) throw domException("Submitter is not owned by the form.", "NotFoundError");
};
const ownedFormControls = form => mh.formControls(form);
const radioGroup = element => {
    const root = mh.composedRoot(element, false);
    const name = mh.getAttribute(element, "name"), owner = formOwner(element);
    if (!name || root === element) return [element];
    const result = [];
    visitDescendants(root, node => {
        if (controlTag(node) === "input" && formControlType(node, "input") === "radio" &&
            mh.getAttribute(node, "name") === name && formOwner(node) === owner)
            result[result.length] = node;
        return false;
    });
    return result;
};
const readOnlyTypes = new Set(["text", "search", "url", "tel", "email", "password", "date", "month", "week", "time", "datetime-local", "number"]);
const pointerOnlyTypes = typeTable(["button", "checkbox", "color", "file", "image", "radio", "range", "reset", "submit"]);
const requiredTypes = typeTable([...readOnlyTypes, "checkbox", "radio", "file"]);
const patternTypes = typeTable(["text", "search", "tel", "url", "email", "password"]);
const numberToken = /^-?(?:\d+(?:\.\d+)?|\.\d+)(?:[Ee][+-]?\d+)?$(?![\s\S])/;
const formNumber = value => formExec(numberToken, value) && formIsFinite(+value) ? +value : NaN;
const dayMilliseconds = 86400000;
const formSetYear = Date.prototype.setUTCFullYear;
const formGetYear = Date.prototype.getUTCFullYear;
const formGetMonth = Date.prototype.getUTCMonth;
const formGetDate = Date.prototype.getUTCDate;
const formGetDay = Date.prototype.getUTCDay;
const formGetTime = Date.prototype.getTime;
const formDate = (year, month, day) => {
    const date = new formDateConstructor(0);
    if (year < 1 || month < 1 || month > 12 || day < 1 || day > 31)
        return NaN;
    const time = applyFormIntrinsic(formSetYear, date, [year, month - 1, day]);
    return applyFormIntrinsic(formGetYear, date, []) === year && applyFormIntrinsic(formGetMonth, date, []) === month - 1
        && applyFormIntrinsic(formGetDate, date, []) === day ? time : NaN;
};
const formWeek = (year, week) => {
    const first = formDate(year, 1, 4);
    const monday = first - ((applyFormIntrinsic(formGetDay, new formDateConstructor(first), []) + 6) % 7) * dayMilliseconds;
    const result = monday + (week - 1) * 7 * dayMilliseconds;
    return week >= 1 && applyFormIntrinsic(formGetYear, new formDateConstructor(result + 3 * dayMilliseconds), []) === year ? result : NaN;
};
const formTime = value => {
    const match = formExec(/^(\d{2}):(\d{2})(?::(\d{2})(?:\.(\d{1,3}))?)?$(?![\s\S])/, value);
    if (!match) return NaN;
    const hour = +match[1], minute = +match[2], second = +(match[3] || 0);
    if (hour > 23 || minute > 59 || second > 59) return NaN;
    return ((hour * 60 + minute) * 60 + second) * 1000 + +applyFormIntrinsic(formStringPadEnd, match[4] || "", [3, "0"]);
};
const numericValue = (type, value) => {
    let match;
    switch (type) {
    case "number":
    case "range":
        return formNumber(value);
    case "date":
        match = formExec(/^(\d{4,})-(\d{2})-(\d{2})$(?![\s\S])/, value);
        return match ? formDate(+match[1], +match[2], +match[3]) : NaN;
    case "datetime-local":
        match = formExec(/^(\d{4,})-(\d{2})-(\d{2})[T ](.+)$(?![\s\S])/, value);
        return match ? formDate(+match[1], +match[2], +match[3]) + formTime(match[4]) : NaN;
    case "month":
        match = formExec(/^(\d{4,})-(\d{2})$(?![\s\S])/, value);
        return match && formIsFinite(formDate(+match[1], +match[2], 1)) ? (+match[1] - 1970) * 12 + +match[2] - 1 : NaN;
    case "week":
        match = formExec(/^(\d{4,})-W(\d{2})$(?![\s\S])/, value);
        return match ? formWeek(+match[1], +match[2]) : NaN;
    case "time":
        return formTime(value);
    default:
        return NaN;
    }
};
const formPad = (value, size) => applyFormIntrinsic(formStringPadStart, `${value}`, [size, "0"]);
const formatFormTime = value => {
    const milliseconds = value % 1000;
    const second = formFloor(value / 1000) % 60;
    const minute = formFloor(value / 60000) % 60;
    const hour = formFloor(value / 3600000);
    let result = `${formPad(hour, 2)}:${formPad(minute, 2)}`;
    if (second || milliseconds) result += `:${formPad(second, 2)}`;
    if (milliseconds)
        result += "." + applyFormIntrinsic(formStringReplace, formPad(milliseconds, 3), [/0+$/, ""]);
    return result;
};
const serializeInputNumber = (type, value) => {
    if (formIsNaN(value)) return "";
    if (type === "number" || type === "range") return `${value}`;
    if (type === "time") {
        const offset = formTrunc(value) % dayMilliseconds;
        return formatFormTime(offset < 0 ? offset + dayMilliseconds : offset);
    }
    if (type === "month") {
        const months = value < 0 ? -formRound(-value) : formRound(value);
        const year = 1970 + formFloor(months / 12);
        const month = (months % 12 + 12) % 12 + 1;
        return formIsFinite(formDate(year, month, 1)) ? `${formPad(year, 4)}-${formPad(month, 2)}` : "";
    }
    if (type === "datetime-local") value = value < 0 ? -formRound(-value) : formRound(value);
    const dayStart = formFloor(value / dayMilliseconds) * dayMilliseconds;
    const date = new formDateConstructor(dayStart);
    if (type === "week") {
        const day = (applyFormIntrinsic(formGetDay, date, []) + 6) % 7;
        const thursday = new formDateConstructor(dayStart + (3 - day) * dayMilliseconds);
        const year = applyFormIntrinsic(formGetYear, thursday, []);
        if (!(year > 0)) return "";
        return `${formPad(year, 4)}-W${formPad(formFloor((dayStart - formWeek(year, 1)) / (7 * dayMilliseconds)) + 1, 2)}`;
    }
    const year = applyFormIntrinsic(formGetYear, date, []);
    const milliseconds = value - dayStart;
    if (!(year > 0) || (type === "datetime-local" && !formIsFinite(applyFormIntrinsic(formGetTime, new formDateConstructor(value), []))))
        return "";
    const month = applyFormIntrinsic(formGetMonth, date, []) + 1;
    const day = applyFormIntrinsic(formGetDate, date, []);
    const calendar = `${formPad(year, 4)}-${formPad(month, 2)}-${formPad(day, 2)}`;
    return type === "date" ? calendar : calendar + "T" + formatFormTime(milliseconds);
};
const numericTypes = {
    __proto__: null, number: [1, 1, 0], range: [1, 1, 0], date: [1, dayMilliseconds, 0],
    month: [1, 1, 0], week: [1, 7 * dayMilliseconds, -3 * dayMilliseconds],
    time: [60, 1000, 0], "datetime-local": [60, 1000, 0],
};
const numericConstraints = type => numericTypes[type];
const toDecimalParts = value => {
    const [digits, exp = "0"] = applyFormIntrinsic(formStringSplit, `${value}`, ["e"]);
    const [whole, fraction = ""] = applyFormIntrinsic(formStringSplit, digits, ["."]);
    return [formBigInt(whole + fraction), +exp - fraction.length];
};
const rangeValue = (control, raw) => {
    const parsedLow = formNumber(mh.getAttribute(control, "min") ?? "");
    const parsedHigh = formNumber(mh.getAttribute(control, "max") ?? "");
    const minimum = formIsNaN(parsedLow) ? 0 : parsedLow;
    const maximum = formMax(minimum, formIsNaN(parsedHigh) ? 100 : parsedHigh);
    const supplied = formNumber(raw);
    const initial = formIsNaN(supplied) ? minimum * .5 + maximum * .5 : supplied;
    const value = formMax(minimum, formMin(maximum, initial));
    const stepText = mh.getAttribute(control, "step") ?? "";
    if (formAsciiLower(stepText) === "any")
        return `${value}`;
    const step = formNumber(stepText);
    const initialAttribute = formNumber(mh.getAttribute(control, "value") ?? "");
    const base = !formIsNaN(parsedLow) ? parsedLow : !formIsNaN(initialAttribute) ? initialAttribute : 0;
    const decimal = [value, base, step > 0 ? step : 1, minimum, maximum].map(toDecimalParts);
    const exponent = formMin(...decimal.map(part => part[1]));
    const [scaled, scaledBase, increment, low, high] = decimal.map(([significand, power]) =>
        significand * 10n ** formBigInt(power - exponent));
    const modulo = ((scaled - scaledBase) % increment + increment) % increment;
    const lower = scaled - modulo, upper = lower + increment;
    let candidate = lower;
    if (lower < low || (upper <= high && modulo * 2n >= increment)) candidate = upper;
    if (candidate < low || candidate > high) return `${value}`;
    return `${formNumberConstructor(`${candidate}e${exponent}`)}`;
};
const autofillFields = new Set(("name honorific-prefix given-name additional-name family-name honorific-suffix nickname username new-password current-password one-time-code "
    + "organization-title organization street-address address-line1 address-line2 address-line3 address-level4 address-level3 address-level2 address-level1 country country-name "
    + "postal-code cc-name cc-given-name cc-additional-name cc-family-name cc-number cc-exp cc-exp-month cc-exp-year cc-csc cc-type transaction-currency transaction-amount "
    + "language bday bday-day bday-month bday-year sex url photo").split(" "));
const autofillContacts = new Set("tel tel-country-code tel-national tel-area-code tel-local tel-local-prefix tel-local-suffix tel-extension email impp".split(" "));
const autofillValue = element => {
    const tokens = asciiLower(mh.getAttribute(element, "autocomplete") ?? "").split(/[\t\n\f\r ]+/).filter(Boolean);
    let index = tokens.length - 1;
    if (index < 0)
        return "";
    if (tokens[index] === "on" || tokens[index] === "off")
        return index === 0 && !(controlTag(element) === "input" && formControlType(element, "input") === "hidden") ? tokens[0] : "";
    if (tokens[index] === "webauthn" && --index < 0)
        return "webauthn";
    const contact = autofillContacts.has(tokens[index]);
    if (!contact && !autofillFields.has(tokens[index]))
        return "";
    --index;
    if (contact && index >= 0 && /^(home|work|mobile|fax|pager)$/.test(tokens[index]))
        --index;
    if (index >= 0 && /^(shipping|billing)$/.test(tokens[index]))
        --index;
    if (index >= 0 && tokens[index].startsWith("section-"))
        --index;
    return index < 0 ? tokens.join(" ") : "";
};
const dateTypes = typeTable(["date", "month", "week", "time"]);
const imageButtonSize = (control, name) => {
    if (formControlType(control, "input") !== "image")
        return 0;
    const rect = mh.rect(control);
    return rect[2] || rect[3] ? Math.round(parseFloat(getComputedStyle(control)[name])) : reflectedKinds.unsigned[0](mh.getAttribute(control, name), {});
};
const stepBase = (control, type) => {
    for (const name of ["min", "value"]) {
        const value = numericValue(type, mh.getAttribute(control, name) ?? "");
        if (!formIsNaN(value))
            return value;
    }
    return numericConstraints(type)[2];
};
const allowedStep = (control, type) => {
    const constraints = numericConstraints(type);
    const text = mh.getAttribute(control, "step") ?? "";
    if (!constraints || formAsciiLower(text) === "any")
        return null;
    const step = formNumber(text);
    return (step > 0 ? step : constraints[0]) * constraints[1];
};
const stepInput = (control, count) => {
    const type = formControlType(control, "input");
    const step = allowedStep(control, type);
    if (step === null)
        throw domException("This input has no allowed value step.", "InvalidStateError");
    const parse = name => numericValue(type, mh.getAttribute(control, name) ?? "");
    const minimum = type === "range" && formIsNaN(parse("min")) ? 0 : parse("min");
    const maximum = type === "range" && formIsNaN(parse("max")) ? 100 : parse("max");
    const base = stepBase(control, type);
    const parts = [base, step].map(toDecimalParts);
    const exponent = formMin(parts[0][1], parts[1][1]);
    const [start, increment] = parts.map(([digits, power]) => digits * 10n ** formBigInt(power - exponent));
    const position = steps => formNumberConstructor(`${start + formBigInt(steps) * increment}e${exponent}`);
    if (minimum > maximum)
        return;
    const lowest = formIsNaN(minimum) ? -Infinity : Math.ceil((minimum - base) / step - 1e-9);
    const highest = formIsNaN(maximum) ? Infinity : formFloor((maximum - base) / step + 1e-9);
    if (lowest > highest)
        return;
    const current = numericValue(type, inputValue(control));
    const value = formIsNaN(current) ? 0 : current;
    const offset = (value - base) / step;
    const nearest = formRound(offset);
    const aligned = formAbs(offset - nearest) < 1e-9;
    let target = aligned ? nearest + count : count > 0 ? formFloor(offset) + count : Math.ceil(offset) + count;
    if (count === 0)
        return;
    target = formMax(lowest, formMin(highest, target));
    const result = position(target);
    if ((count > 0 && result < value) || (count < 0 && result > value))
        return;
    setInputValue(control, serializeInputNumber(type, result));
};
const willValidateControl = control => {
    if (mh.controlDisabled(control) || closestControlAncestor(control, "datalist"))
        return false;
    const tag = controlTag(control);
    const type = formControlType(control, tag);
    const readOnly = mh.getAttribute(control, "readonly") !== null;
    if (tag === "input")
        return type !== "hidden" && type !== "button" && type !== "reset" && !readOnly;
    if (tag === "button") return type === "submit";
    if (tag === "textarea") return !readOnly;
    if (isFormAssociated(control)) return !readOnly;
    return tag === "select";
};
const formEmail = /^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)*$/;
const isAbsoluteURL = value => {
    return mh.resolve(value, null) !== null;
};
const sanitizeInputValue = (value, type, multiple, control) => {
    if (formTypeIn(patternTypes, type)) {
        if (applyFormIntrinsic(formStringIndexOf, value, ["\r"]) >= 0 || applyFormIntrinsic(formStringIndexOf, value, ["\n"]) >= 0) {
            let stripped = "";
            for (let index = 0; index < value.length; ++index) {
                if (value[index] !== "\r" && value[index] !== "\n") stripped += value[index];
            }
            value = stripped;
        }
    }
    if (type === "email" && multiple) {
        const parts = applyFormIntrinsic(formStringSplit, value, [","]);
        let result = "";
        for (let i = 0; i < parts.length; ++i)
            result += (i === 0 ? "" : ",") + formAsciiTrim(parts[i]);
        return result;
    }
    if (type === "url" || type === "email") return formAsciiTrim(value);
    if (type === "range") return rangeValue(control, value);
    if (type === "color") {
        const rgb = mh.colorInput(value) >>> 8;
        const digits = "0123456789abcdef";
        let hex = "#";
        for (let shift = 20; shift >= 0; shift -= 4)
            hex += digits[(rgb >>> shift) & 15];
        return hex;
    }
    if (numericConstraints(type)) {
        if (!formIsFinite(numericValue(type, value))) return "";
        if (type === "datetime-local") {
            value = applyFormIntrinsic(formStringReplace, value, [" ", "T"]);
            value = applyFormIntrinsic(formStringReplace, value, [/(\.\d*?[1-9])0+$|\.0+$/, "$1"]);
            return applyFormIntrinsic(formStringReplace, value, [/T(\d{2}:\d{2}):00$/, "T$1"]);
        }
    }
    return value;
};
const requiredSelectionMissing = control => {
    let first = null, selected = null, count = 0;
    visitDescendants(control, node => {
        if (controlTag(node) === "option" && closestControlAncestor(node, "select") === control) {
            if (!first) first = node;
            if (mh.controlChecked(node)) {
                selected = node;
                ++count;
            }
        }
        return false;
    });
    if (!count) return true;
    if (mh.getAttribute(control, "multiple") !== null || +mh.getAttribute(control, "size") > 1) return false;
    return count === 1 && selected === first && mh.parent(first) === control &&
        (mh.getAttribute(first, "value") ?? formAsciiTrim(mh.controlValue(first))) === "";
};
const lengthConstraint = (control, name) => {
    const value = mh.getAttribute(control, name);
    const digits = value === null ? null : formExec(/^[\t\n\f\r ]*\+?(\d+)/, value);
    return digits ? +digits[1] : -1;
};
const selectableTypes = typeTable(["text", "search", "tel", "url", "password"]);
const customValidation = new WeakMap();
const controlFiles = new WeakMap();
const updateInputValue = (element, name, oldType, oldValue) => {
    const type = formControlType(element, "input");
    if (name === "type" && type !== oldType) {
        const before = inputValueMode(oldType), after = inputValueMode(type);
        if (after === 1 && before === 0 && oldValue !== "" && mh.dirtyControlValue(element))
            setAttribute(element, "value", oldValue);
        if (before !== after)
            mh.dirtyControlValue(element, true);
        if (before === 2 || after === 2)
            controlFiles.delete(element);
    } else if (name !== "multiple" && (type !== "range" || (name !== "min" && name !== "max" && name !== "step" && name !== "value"))) {
        return;
    }
    if (name === "type" && type !== oldType && !formTypeIn(selectableTypes, oldType) && formTypeIn(selectableTypes, type))
        mh.setControlSelection(element, 0, 0, 0);
    if (inputValueMode(type) !== 0 || !mh.dirtyControlValue(element))
        return;
    const raw = mh.controlValue(element);
    const value = sanitizeInputValue(raw, type, mh.getAttribute(element, "multiple") !== null, element);
    if (value !== raw)
        mh.setControlValue(element, value);
};
const validityCheck = control => {
    const flags = {
        badInput: false, customError: !!formWeakGet(customValidation, control),
        patternMismatch: false, rangeOverflow: false, rangeUnderflow: false, stepMismatch: false,
        tooLong: false, tooShort: false, typeMismatch: false, valueMissing: false,
    };
    const internal = formWeakGet(internalsByElement, control);
    if (internal) return internal.flags ?? flags;
    if (isFormAssociated(control)) return flags;
    const tag = controlTag(control), type = formControlType(control, tag);
    const required = mh.getAttribute(control, "required") !== null;
    const multiple = mh.getAttribute(control, "multiple") !== null;
    if (tag === "select") {
        flags.valueMissing = required && requiredSelectionMissing(control);
        return flags;
    }
    const rawValue = mh.controlValue(control);
    const value = tag === "input" ? sanitizeInputValue(rawValue, type, multiple, control) : rawValue;
    const userValue = mh.controlUserValue(control);
    if (tag === "input" && userValue && rawValue && !value && numericConstraints(type))
        flags.badInput = true;
    if (tag === "input" && type === "radio" && mh.getAttribute(control, "name")) {
        const group = radioGroup(control);
        let groupRequired = false, groupChecked = false;
        for (let i = 0; i < group.length; ++i) {
            groupRequired ||= mh.getAttribute(group[i], "required") !== null;
            groupChecked ||= mh.controlChecked(group[i]);
        }
        flags.valueMissing = groupRequired && !groupChecked;
    } else if (required && (tag === "textarea" || formTypeIn(requiredTypes, type))) {
        const mutable = !mh.controlDisabled(control) && mh.getAttribute(control, "readonly") === null;
        flags.valueMissing = type === "checkbox" ? !mh.controlChecked(control) :
            type === "file" ? !formWeakGet(fileListState, formWeakGet(controlFiles, control))?.length : mutable && !value;
    }
    if (value && (tag === "textarea" || formTypeIn(patternTypes, type))) {
        if (userValue) {
            const maximum = lengthConstraint(control, "maxlength"), minimum = lengthConstraint(control, "minlength");
            flags.tooLong = maximum >= 0 && value.length > maximum;
            flags.tooShort = minimum >= 0 && value.length < minimum;
        }
        const values = type === "email" && multiple ? applyFormIntrinsic(formStringSplit, value, [","]) : [value];
        if (type === "url") flags.typeMismatch = !isAbsoluteURL(value);
        const pattern = tag === "input" ? mh.getAttribute(control, "pattern") : null;
        let regex = null;
        if (pattern !== null) {
            try {
                new formRegExpConstructor(pattern, "v");
                regex = new formRegExpConstructor("^(?:" + pattern + ")$", "v");
            } catch (_) {}
        }
        for (let index = 0; index < values.length; ++index) {
            const part = values[index];
            if (type === "email" && !formExec(formEmail, part)) flags.typeMismatch = true;
            if (regex && part !== "" && !formExec(regex, part)) flags.patternMismatch = true;
        }
    }
    const constraints = numericConstraints(type);
    if (value && constraints) {
        const number = numericValue(type, value);
        if (formIsNaN(number)) {
            flags.badInput = userValue;
            flags.valueMissing = required && formTypeIn(requiredTypes, type);
        } else {
            const parse = name => numericValue(type, mh.getAttribute(control, name) ?? "");
            const lower = parse("min"), upper = parse("max");
            const periodic = type === "time" && lower > upper;
            flags.rangeUnderflow = number < lower && (!periodic || number > upper);
            flags.rangeOverflow = number > upper && (!periodic || number < lower);
            const stepAttribute = mh.getAttribute(control, "step") ?? "";
            if (formAsciiLower(stepAttribute) !== "any") {
                const authorStep = formNumber(stepAttribute);
                const step = (authorStep > 0 ? authorStep : constraints[0]) * constraints[1];
                const initial = parse("value");
                const base = !formIsNaN(lower) ? lower : !formIsNaN(initial) ? initial : constraints[2];
                const delta = formAbs(number - base);
                if (formIsFinite(step) && delta < 2 ** 53 * step)
                    flags.stepMismatch = formAbs(delta - formRound(delta / step) * step) > step / 2 ** 24;
            }
        }
    }
    return flags;
};
const validityKey = Symbol();
const validityOwners = new WeakMap();
class ValidityState {
    constructor(key, control) {
        if (key !== validityKey) throw new TypeError("Illegal constructor.");
        validityOwners.set(this, control);
    }
    get valid() {
        const control = validityOwners.get(this);
        if (!control) throw new TypeError("Illegal invocation.");
        return !hasValidationError(control);
    }
}
const validationMessages = {
    badInput: "Please enter a number.",
    valueMissing: "Please fill out this field.",
    typeMismatch: "Please enter a value of the requested type.",
    patternMismatch: "Please match the requested format.",
    tooLong: "Please shorten this text.",
    tooShort: "Please lengthen this text.",
    rangeUnderflow: "Value is below the minimum.",
    rangeOverflow: "Value is above the maximum.",
    stepMismatch: "Please enter a valid value.",
};
const validityFlags = ["badInput", "customError", "patternMismatch", "rangeOverflow", "rangeUnderflow", "stepMismatch", "tooLong", "tooShort", "typeMismatch", "valueMissing"];
for (const flag of validityFlags) {
    getter(ValidityState.prototype, flag, function () {
        const control = validityOwners.get(this);
        if (!control) throw new TypeError("Illegal invocation.");
        return validityCheck(control)[flag];
    });
}
const invalidFlags = flags => flags.badInput || flags.customError || flags.patternMismatch || flags.rangeOverflow ||
    flags.rangeUnderflow || flags.stepMismatch || flags.tooLong || flags.tooShort || flags.typeMismatch || flags.valueMissing;
const hasValidationError = control => invalidFlags(validityCheck(control));
mh.registerFormState(control => {
    const tag = controlTag(control);
    if (tag === "form" || tag === "fieldset") {
        const root = tag === "form" ? mh.composedRoot(control, false) : control;
        const invalid = visitDescendants(root, node =>
            (tag !== "form" || formOwner(node) === control) && willValidateControl(node) && hasValidationError(node));
        return invalid ? 2 : 1;
    }
    if (!willValidateControl(control))
        return 0;
    const flags = validityCheck(control);
    let result = invalidFlags(flags) ? 2 : 1;
    const type = formControlType(control, tag);
    if (numericConstraints(type)) {
        const min = numericValue(type, mh.getAttribute(control, "min") ?? "");
        const max = numericValue(type, mh.getAttribute(control, "max") ?? "");
        if (type === "range" || formIsFinite(min) || formIsFinite(max))
            result |= flags.rangeUnderflow || flags.rangeOverflow ? 8 : 4;
    }
    return result;
});
const validateControls = (controls, interactive, form = null) => {
    let valid = true;
    const unhandled = [];
    for (const control of controls) {
        if (form && formOwner(control) !== form || !willValidateControl(control) || !hasValidationError(control)) continue;
        valid = false;
        const event = new Event("invalid", { cancelable: true });
        trustEvent(event);
        if (dispatch(control, event))
            unhandled.push(control);
    }
    if (interactive) {
        for (const control of unhandled) {
            if (!isInDocument(control) || !willValidateControl(control) || !mh.clientRects(control).length ||
                getComputedStyle(control).visibility === "hidden") continue;
            focusElement(control);
            break;
        }
    }
    return valid;
};
const constraintValidation = {
    get willValidate() { return willValidateControl(this); },
    get validity() { const data = state(this); return data.validity || (data.validity = new ValidityState(validityKey, this)); },
    get validationMessage() {
        if (!willValidateControl(this)) return "";
        const flags = validityCheck(this);
        if (flags.customError) return formWeakGet(customValidation, this);
        for (const name of Object.keys(validationMessages))
            if (flags[name]) return validationMessages[name];
        return "";
    },
    setCustomValidity(message) {
        if (!arguments.length) throw new TypeError("A validation message is required.");
        customValidation.set(this, `${message}`);
        mh.formValidationChanged(this);
    },
    checkValidity() { return validateControls([this], false); },
    reportValidity() { return validateControls([this], true); },
};
const valueOf = control => {
    if (control.localName === "select") return control.value;
    const value = mh.controlValue(control);
    return control.localName === "input" && formControlType(control, "input") === "color"
        ? sanitizeInputValue(value, "color", false, control) : value;
};
const selectionSupported = control => {
    const tag = controlTag(control);
    return tag === "textarea" || tag === "input" && /^(text|search|tel|url|password)$/.test(formControlType(control, tag));
};
const selectionDirections = ["none", "forward", "backward"];
const requireSelection = (control) => {
    if (!selectionSupported(control))
        throw domException("The input type does not support selection.", "InvalidStateError");
};
let selectedControl = null;
const setSelection = (control, start, end, direction) => {
    selectedControl = control;
    const old = mh.controlSelection(control);
    const index = selectionDirections.indexOf(direction);
    mh.setControlSelection(control, start, end, index < 0 ? 0 : index);
    const next = mh.controlSelection(control);
    if (old.some((value, position) => value !== next[position]))
        setTimeout(() => {
            const event = new Event("select", { bubbles: true });
            trustEvent(event);
            dispatch(control, event);
        }, 0);
};
const textSelection = tag => ({
    get selectionStart() { return mh.selectionPoint(tagBrand(this, tag), 0); },
    set selectionStart(value) {
        const start = value >>> 0;
        requireSelection(tagBrand(this, tag));
        const [, end, direction] = mh.controlSelection(this);
        setSelection(this, start, Math.max(start, end), selectionDirections[direction]);
    },
    get selectionEnd() { return mh.selectionPoint(tagBrand(this, tag), 1); },
    set selectionEnd(value) {
        const end = value >>> 0;
        requireSelection(tagBrand(this, tag));
        const [start, , direction] = mh.controlSelection(this);
        setSelection(this, start, end, selectionDirections[direction]);
    },
    get selectionDirection() { return selectionDirections[mh.selectionPoint(tagBrand(this, tag), 2)] ?? null; },
    set selectionDirection(value) {
        const direction = value == null ? "none" : `${value}`;
        requireSelection(tagBrand(this, tag));
        const [start, end] = mh.controlSelection(this);
        setSelection(this, start, end, direction);
    },
    setSelectionRange(start, end, direction = "none") {
        if (arguments.length < 2)
            throw new TypeError("Two selection endpoints are required.");
        start = start >>> 0;
        end = end >>> 0;
        direction = `${direction}`;
        requireSelection(tagBrand(this, tag));
        setSelection(this, start, end, direction);
    },
    select() {
        if (selectionSupported(tagBrand(this, tag)))
            setSelection(this, 0, this.value.length, "none");
    },
    setRangeText(replacement, start, end, mode = "preserve") {
        if (!arguments.length)
            throw new TypeError("A replacement text is required.");
        if (arguments.length === 2)
            throw new TypeError("Both range endpoints are required.");
        replacement = `${replacement}`;
        const ranged = arguments.length > 2;
        if (ranged) {
            start >>>= 0;
            end >>>= 0;
            mode = `${mode}`;
            if (!["select", "start", "end", "preserve"].includes(mode))
                throw new TypeError("The selection mode is not valid.");
        }
        requireSelection(tagBrand(this, tag));
        let [first, last] = mh.controlSelection(this);
        if (!ranged)
            [start, end] = [first, last];
        if (start > end)
            throw domException("The start of the range is after its end.", "IndexSizeError");
        const { value } = this;
        start = Math.min(start, value.length);
        end = Math.min(end, value.length);
        mh.setControlValue(this, value.slice(0, start) + replacement + value.slice(end));
        const finish = start + replacement.length;
        if (mode === "select")
            [first, last] = [start, finish];
        else if (mode === "start")
            first = last = start;
        else if (mode === "end")
            first = last = finish;
        else {
            const shift = replacement.length - (end - start);
            first = first > end ? first + shift : first > start ? start : first;
            last = last > end ? last + shift : last > start ? finish : last;
        }
        setSelection(this, first, last, "none");
    },
});
const setFiles = (input, files) => {
    controlFiles.set(input, files);
    const chosen = formWeakGet(fileListState, files);
    mh.setChosenFiles(input, chosen.length, chosen[0]?.name ?? "");
    mh.formValidationChanged(input);
};
const filesOf = input => {
    let files = formWeakGet(controlFiles, input);
    if (!files) {
        files = new FileList(fileListKey, []);
        controlFiles.set(input, files);
    }
    return files;
};
const inputValue = input => {
    const type = formControlType(input, "input");
    if (type === "file") {
        const file = formWeakGet(fileListState, filesOf(input))[0];
        return file ? "C:\\fakepath\\" + file.name : "";
    }
    return sanitizeInputValue(mh.controlValue(input), type, type === "email" && mh.getAttribute(input, "multiple") !== null, input);
};
const setInputValue = (input, value) => {
    const type = formControlType(input, "input");
    if (type === "file") {
        if (value !== "")
            throw domException("The filename may only be set to the empty string.", "InvalidStateError");
        if (formWeakGet(fileListState, formWeakGet(controlFiles, input))?.length) {
            controlFiles.delete(input);
            mh.setChosenFiles(input, 0, "");
            mh.formValidationChanged(input);
        }
        return;
    }
    if (inputValueMode(type) === 1)
        setAttribute(input, "value", value);
    else
        mh.setControlValue(input, sanitizeInputValue(value, type, type === "email" && mh.getAttribute(input, "multiple") !== null, input));
};
const inputBrand = value => tagBrand(value, "input");
defineElementClass("HTMLInputElement", ["input"], (base) => class extends base {
    get value() { return inputValue(inputBrand(this)); }
    set value(value) { setInputValue(inputBrand(this), value === null ? "" : String(value)); }
    get defaultValue() { return mh.getAttribute(this, "value") || ""; }
    set defaultValue(value) { setAttribute(this, "value", String(value)); }
    get checked() { return mh.controlChecked(inputBrand(this)); }
    set checked(value) {
        setChecked(inputBrand(this), !!value);
    }
    get defaultChecked() { return mh.getAttribute(this, "checked") !== null; }
    set defaultChecked(value) { if (value) setAttribute(this, "checked", ""); else removeAttribute(this, "checked"); }
    get type() {
        return formControlType(this, "input");
    }
    set type(value) { setAttribute(this, "type", String(value)); }
    get form() { return formOwner(this); }
    get indeterminate() { return mh.controlIndeterminate(this); }
    set indeterminate(value) { mh.controlIndeterminate(this, !!value); }
    get list() {
        if (/^(hidden|password|checkbox|radio|file|submit|image|reset|button)$/.test(this.type))
            return null;
        const wanted = mh.getAttribute(this, "list");
        const element = wanted ? mh.byId(wanted, mh.composedRoot(this, false)) : null;
        return element && controlTag(element) === "datalist" ? element : null;
    }
    get width() { return imageButtonSize(this, "width"); }
    set width(value) { setAttribute(this, "width", reflectedKinds.unsigned[1](value, {})); }
    get height() { return imageButtonSize(this, "height"); }
    set height(value) { setAttribute(this, "height", reflectedKinds.unsigned[1](value, {})); }
    showPicker() { showControlPicker(inputBrand(this)); }
    stepUp(count = 1) { stepInput(inputBrand(this), count | 0); }
    stepDown(count = 1) { stepInput(inputBrand(this), -(count | 0)); }
    get valueAsDate() {
        const type = formControlType(inputBrand(this), "input");
        if (!formTypeIn(dateTypes, type))
            return null;
        const value = numericValue(type, inputValue(this));
        return formIsNaN(value) ? null : new formDateConstructor(type === "month" ? Date.UTC(1970, value, 1) : value);
    }
    set valueAsDate(value) {
        const type = formControlType(inputBrand(this), "input");
        if (!formTypeIn(dateTypes, type))
            throw domException("This input type does not support a date.", "InvalidStateError");
        if (value !== null && !(value instanceof formDateConstructor))
            throw new TypeError("The value must be a Date.");
        const time = value === null ? NaN : applyFormIntrinsic(formGetTime, value, []);
        setInputValue(this, serializeInputNumber(type, type === "month" && !formIsNaN(time)
            ? (applyFormIntrinsic(formGetYear, value, []) - 1970) * 12 + applyFormIntrinsic(formGetMonth, value, []) : time));
    }
    get valueAsNumber() { return numericValue(formControlType(inputBrand(this), "input"), inputValue(this)); }
    set valueAsNumber(value) {
        value = +value;
        if (value === Infinity || value === -Infinity) throw new TypeError("The number must be finite or NaN.");
        const type = formControlType(inputBrand(this), "input");
        if (!numericConstraints(type))
            throw domException("This input type does not support a numeric value.", "InvalidStateError");
        setInputValue(this, serializeInputNumber(type, value));
    }
    get files() {
        return formControlType(inputBrand(this), "input") === "file" ? filesOf(this) : null;
    }
    set files(value) {
        const type = formControlType(inputBrand(this), "input");
        if (value !== null && value !== undefined && !fileListState.has(value))
            throw new TypeError("The selected files must be a FileList.");
        if (type === "file" && value) {
            setFiles(this, value);
        }
    }
});
for (const [property, attribute, kind] of [["name"], ["placeholder"], ["min"], ["max"], ["step"], ["pattern"], ["accept"], ["capture"], ["src", "src", "url"], ["alt"], ["disabled", "disabled", "boolean"], ["required", "required", "boolean"], ["readOnly", "readonly", "boolean"], ["multiple", "multiple", "boolean"]])
    reflect(htmlClasses.HTMLInputElement.prototype, property, attribute, kind);
mixin(htmlClasses.HTMLInputElement.prototype, textSelection("input"));
mixin(htmlClasses.HTMLInputElement.prototype, constraintValidation);
mixin(htmlClasses.HTMLInputElement.prototype, labelable);
mixin(htmlClasses.HTMLInputElement.prototype, autofill);
for (const entry of submission)
    reflect(htmlClasses.HTMLInputElement.prototype, ...entry);
reflect(htmlClasses.HTMLInputElement.prototype, "formEnctype", "formenctype", "enumerated", { values: encodings, invalid: encodings[0] });
reflect(htmlClasses.HTMLInputElement.prototype, "formMethod", "formmethod", "enumerated", { values: ["get", "post", "dialog"], invalid: "get" });
reflectAll(htmlClasses.HTMLInputElement.prototype, { length: "maxLength minLength", string: "align useMap" });
reflect(htmlClasses.HTMLInputElement.prototype, "size", "size", "unsigned", { fallback: 20, positive: true, strict: true });
reflect(htmlClasses.HTMLInputElement.prototype, "dirName", "dirname");
defineElementClass("HTMLTextAreaElement", ["textarea"], (base) => class extends base {
    get value() { return valueOf(this); }
    set value(value) {
        value = value === null ? "" : String(value);
        if (this.localName === "input" && this.type === "file" && value !== "")
            throw domException("The filename may only be set to the empty string.", "InvalidStateError");
        if (this.localName === "input" && /^(hidden|button|submit|reset|image|checkbox|radio)$/.test(this.type))
            setAttribute(this, "value", value);
        else
            mh.setControlValue(this, value);
    }
    get defaultValue() { return mh.childText(this); }
    set defaultValue(value) { this.textContent = value; }
    get form() { return formOwner(this); }
    get type() { return "textarea"; }
    get textLength() { return this.value.length; }
});
for (const [property, attribute, kind] of [["name"], ["placeholder"], ["disabled", "disabled", "boolean"], ["required", "required", "boolean"], ["readOnly", "readonly", "boolean"]])
    reflect(htmlClasses.HTMLTextAreaElement.prototype, property, attribute, kind);
mixin(htmlClasses.HTMLTextAreaElement.prototype, textSelection("textarea"));
mixin(htmlClasses.HTMLTextAreaElement.prototype, constraintValidation);
mixin(htmlClasses.HTMLTextAreaElement.prototype, labelable);
mixin(htmlClasses.HTMLTextAreaElement.prototype, autofill);
reflectAll(htmlClasses.HTMLTextAreaElement.prototype, { length: "maxLength minLength", string: "wrap" });
reflect(htmlClasses.HTMLTextAreaElement.prototype, "rows", "rows", "unsigned", { fallback: 2, positive: true });
reflect(htmlClasses.HTMLTextAreaElement.prototype, "cols", "cols", "unsigned", { fallback: 20, positive: true });
reflect(htmlClasses.HTMLTextAreaElement.prototype, "dirName", "dirname");
const collapsedText = element => {
    let source = element;
    const scripts = root => mh.queryAll(root, "script").filter(script => /^http:\/\/www\.w3\.org\/(1999\/xhtml|2000\/svg)$/.test(script.namespaceURI));
    if (scripts(element).length) {
        source = mh.clone(element, true);
        for (const script of scripts(source))
            mh.remove(script);
    }
    return mh.getText(source).replace(/[\t\n\f\r ]+/g, " ").replace(/^ | $/g, "");
};
const selectOptions = mh.selectOptions;
const chosenOptions = select => {
    if (select.multiple)
        return selectOptions(select).filter(option => mh.controlChecked(option));
    const option = mh.selectedOption(select);
    return option ? [option] : [];
};
const optionValue = option => mh.getAttribute(option, "value", null) ?? collapsedText(option);
defineElementClass("HTMLOptionElement", ["option"], (base) => class extends base {
    get value() { return optionValue(this); }
    set value(value) { setAttribute(this, "value", `${value}`); }
    get text() { return collapsedText(this); }
    set text(value) { this.textContent = value; }
    get label() { return mh.getAttribute(this, "label", null) || this.text; }
    set label(value) { setAttribute(this, "label", `${value}`); }
    get selected() { return mh.controlChecked(this); }
    set selected(value) {
        const select = closestControlAncestor(this, "select");
        if (value && select && !select.multiple) {
            for (const option of selectOptions(select))
                mh.setControlChecked(option, false, true);
        }
        mh.setControlChecked(this, !!value);
    }
    get index() {
        const select = closestControlAncestor(this, "select");
        return select ? selectOptions(select).indexOf(this) : 0;
    }
    get form() {
        const select = closestControlAncestor(this, "select");
        return select && formOwner(select);
    }
});
reflectAll(htmlClasses.HTMLOptionElement.prototype, { boolean: "disabled defaultSelected:selected" });
global.Option = function Option(text = "", value, defaultSelected = false, selected = false) {
    const option = document.createElement("option");
    text = `${text}`;
    if (text !== "")
        option.append(text);
    if (value !== undefined)
        option.setAttribute("value", `${value}`);
    if (defaultSelected)
        option.setAttribute("selected", "");
    mh.setControlChecked(option, !!selected, true);
    return option;
};
global.Option.prototype = htmlClasses.HTMLOptionElement.prototype;
const addOption = (select, option, before = null) => {
    if (!(option instanceof htmlClasses.HTMLOptionElement) && !(option instanceof htmlClasses.HTMLOptGroupElement))
        throw new TypeError("Expected an option or an option group.");
    if (before !== null && !(before instanceof HTMLElement))
        before = selectOptions(select)[before | 0] ?? null;
    if (before && !select.contains(before))
        throw domException("The reference element is not inside the list.", "NotFoundError");
    if (option.contains(select))
        throw domException("The option contains the list.", "HierarchyRequestError");
    if (before !== option)
        insertNode(before ? mh.parent(before) : select, option, before);
};
const removeOption = (select, index) => {
    const option = selectOptions(select)[index | 0];
    if (option)
        removeNode(option);
};
const resizeOptions = (select, length) => {
    length >>>= 0;
    const options = selectOptions(select);
    if (length > options.length) {
        if (length > 100000)
            return;
        const added = select.ownerDocument.createDocumentFragment();
        for (let count = options.length; count < length; ++count)
            added.append(select.ownerDocument.createElement("option"));
        select.append(added);
    }
    for (let index = options.length; index > length; --index)
        removeNode(options[index - 1]);
};
const replaceOption = (select, index, option) => {
    if (option === null || option === undefined) {
        removeOption(select, index);
        return;
    }
    if (!(option instanceof htmlClasses.HTMLOptionElement))
        throw new TypeError("Expected an option.");
    const options = selectOptions(select);
    if (index < options.length) {
        if (options[index] !== option)
            replaceNode(mh.parent(options[index]), option, options[index]);
        return;
    }
    resizeOptions(select, index);
    select.append(option);
};
defineElementClass("HTMLSelectElement", ["select"], (base) => class extends base {
    get options() { return optionsCollection(this); }
    get selectedOptions() {
        const data = state(this);
        return data.selectedOptions || (data.selectedOptions = nodeCollection(() => chosenOptions(this), true));
    }
    get selectedIndex() {
        const option = mh.selectedOption(this);
        return option ? selectOptions(this).indexOf(option) : -1;
    }
    set selectedIndex(index) {
        index |= 0;
        selectOptions(this).forEach((option, position) => mh.setControlChecked(option, position === index, position !== index));
    }
    get value() { return mh.selectedOption(this)?.value ?? ""; }
    set value(value) {
        value = `${value}`;
        let matched = false;
        for (const option of selectOptions(this)) {
            const selected = !matched && option.value === value;
            mh.setControlChecked(option, selected, !selected);
            matched ||= selected;
        }
    }
    get length() { return selectOptions(this).length; }
    set length(value) { resizeOptions(this, value); }
    get type() { return this.multiple ? "select-multiple" : "select-one"; }
    get form() { return formOwner(this); }
    add(option, before) { addOption(this, option, before); }
    remove(index) {
        if (arguments.length)
            removeOption(this, index);
        else
            removeNode(this);
    }
    item(index) { return this.options.item(index); }
    namedItem(name) { return this.options.namedItem(name); }
});
Object.defineProperty(htmlClasses.HTMLSelectElement.prototype, Symbol.iterator, { value: Array.prototype.values, writable: true, configurable: true });
reflectAll(htmlClasses.HTMLSelectElement.prototype, { string: "name", boolean: "disabled required multiple", unsigned: "size" });
mixin(htmlClasses.HTMLSelectElement.prototype, { showPicker() { showControlPicker(tagBrand(this, "select")); } });
mixin(htmlClasses.HTMLSelectElement.prototype, constraintValidation);
mixin(htmlClasses.HTMLSelectElement.prototype, labelable);
mixin(htmlClasses.HTMLSelectElement.prototype, autofill);
defineElementClass("HTMLButtonElement", ["button"], (base) => class extends base {
    get type() { return formControlType(this, "button"); }
    set type(value) { setAttribute(this, "type", `${value}`); }
    get form() { return formOwner(this); }
});
reflectAll(htmlClasses.HTMLButtonElement.prototype, { string: "name value", boolean: "disabled" });
mixin(htmlClasses.HTMLButtonElement.prototype, constraintValidation);
mixin(htmlClasses.HTMLButtonElement.prototype, labelable);
for (const entry of submission)
    reflect(htmlClasses.HTMLButtonElement.prototype, ...entry);
reflect(htmlClasses.HTMLButtonElement.prototype, "formEnctype", "formenctype", "enumerated", { values: encodings, invalid: encodings[0] });
reflect(htmlClasses.HTMLButtonElement.prototype, "formMethod", "formmethod", "enumerated", { values: ["get", "post", "dialog"], invalid: "get" });

const collectionToken = Symbol();
const collectionReaders = new WeakMap();
const collectionReader = collection => {
    const read = collectionReaders.get(collection);
    if (!read) throw new TypeError("Invalid collection receiver.");
    return read;
};
const collectionIndex = key => {
    if (!key.length || key.length > 10 || key[0] < "0" || key[0] > "9")
        return false;
    const index = key >>> 0;
    return index !== 0xffffffff && String(index) === key;
};
const collectionProxy = (target, read, named) => {
    const lookup = (key, elements) => collectionIndex(key) ? elements[Number(key)] : named?.(elements, key) ?? undefined;
    const result = new Proxy(target, {
        get(target, key, receiver) {
            if (typeof key !== "string" || key in target) return Reflect.get(target, key, receiver);
            return lookup(key, read());
        },
        has(target, key) {
            return key in target || typeof key === "string" && lookup(key, read()) !== undefined;
        },
        getOwnPropertyDescriptor(target, key) {
            const descriptor = Reflect.getOwnPropertyDescriptor(target, key);
            if (descriptor || typeof key !== "string" || key in target) return descriptor;
            const value = lookup(key, read());
            if (value !== undefined) return { value, writable: false, enumerable: collectionIndex(key), configurable: true };
        },
        defineProperty(target, key, descriptor) {
            return !(typeof key === "string" && collectionIndex(key)) && Reflect.defineProperty(target, key, descriptor);
        },
        ownKeys(target) {
            const elements = read(), keys = new Set(elements.map((_, index) => String(index)));
            if (named) {
                for (const element of elements) {
                    for (const key of [element.id, element.getAttribute("name")])
                        if (key && !collectionIndex(key) && !(key in target)) keys.add(key);
                }
            }
            return [...keys, ...Reflect.ownKeys(target).filter(key => !keys.has(key))];
        },
        preventExtensions() { return false; }
    });
    collectionReaders.set(result, read);
    return result;
};
const nodeCollectionToken = Symbol();
const indexedProperty = key => typeof key === "string" && collectionIndex(key);
const collectionName = (element) => mh.isHtml(element) ? element.getAttribute("name") : null;

class NodeList {
    constructor(key) {
        if (key !== nodeCollectionToken) throw new TypeError("Illegal constructor");
    }
    entries() { return Array.prototype.entries.call(this); }
    keys() { return Array.prototype.keys.call(this); }
    values() { return Array.prototype.values.call(this); }
    forEach(callback, thisArg) { Array.prototype.forEach.call(this, callback, thisArg); }
}
Object.defineProperty(NodeList.prototype, Symbol.iterator, { value: NodeList.prototype.values, writable: true, configurable: true });
Object.defineProperty(NodeList.prototype, Symbol.toStringTag, { value: "NodeList", configurable: true });

class HTMLCollection {
    constructor(key) {
        if (key !== nodeCollectionToken) throw new TypeError("Illegal constructor");
    }
}
Object.defineProperty(HTMLCollection.prototype, Symbol.iterator, { value: Array.prototype.values, writable: true, configurable: true });
Object.defineProperty(HTMLCollection.prototype, Symbol.toStringTag, { value: "HTMLCollection", configurable: true });
for (const prototype of [NodeList.prototype, HTMLCollection.prototype]) {
    Object.defineProperty(prototype, "length", { get: mh.collections.length, configurable: true });
    Object.defineProperty(prototype, "item", { value: mh.collections.item, writable: true, configurable: true });
}
Object.defineProperty(HTMLCollection.prototype, "namedItem", { value: mh.collections.namedItem, writable: true, configurable: true });

const createCollection = mh.collections.create;
const collectionKinds = { childNodes: 1, children: 2, tagName: 3, tagNameNS: 4, className: 5, reader: 6, cachedReader: 7 };
const collectionPrototype = named => named ? HTMLCollection.prototype : NodeList.prototype;
const nodeCollection = (read, named = false) => createCollection(collectionPrototype(named), collectionKinds.reader, named, read);
const cachedNodeCollection = (read, named = false) => createCollection(collectionPrototype(named), collectionKinds.cachedReader, named, read);
const sameNodeCollection = (root, key, read, named = false) => {
    const data = state(root);
    return data[key] || (data[key] = cachedNodeCollection(read, named));
};
const liveChildren = (root, key, named) => {
    const data = state(root);
    return data[key] || (data[key] = createCollection(collectionPrototype(named), collectionKinds[key], named, root));
};
const descendantListLimit = 16;
const descendantList = (root, kind, name) => {
    if (!isNode(root))
        return createCollection(HTMLCollection.prototype, collectionKinds[kind], true, root, name);
    const data = state(root);
    const lists = data.descendantLists ??= { tagName: new Map(), className: new Map() };
    const known = lists[kind];
    let list = known.get(name);
    if (list === undefined) {
        list = createCollection(HTMLCollection.prototype, collectionKinds[kind], true, root, name);
        if (known.size >= descendantListLimit)
            known.clear();
        known.set(name, list);
    }
    return list;
};
const allDescendantElements = (root) => mh.queryAll(root, "*");
const asciiLower = value => {
    const lowered = value.toLowerCase();
    return lowered === value || !/[^\0-\x7f]/.test(value) ? lowered : value.replace(/[A-Z]/g, letter => letter.toLowerCase());
};

const namedControls = (elements, name) => name ? elements.filter(element => mh.getAttribute(element, "id") === name || mh.getAttribute(element, "name") === name) : [];
const radioList = (read, name) => collectionProxy(new RadioNodeList(collectionToken), () => namedControls(read(), name));
const isRadio = element => controlTag(element) === "input" && formControlType(element, "input") === "radio";
class RadioNodeList {
    constructor(token) {
        if (token !== collectionToken) throw new TypeError("Illegal constructor.");
    }
    get length() { return collectionReader(this)().length; }
    item(index) { return collectionReader(this)()[index >>> 0] ?? null; }
    [Symbol.iterator]() { return collectionReader(this)().values(); }
    get value() {
        const radio = collectionReader(this)().find(element => isRadio(element) && mh.controlChecked(element));
        return radio ? inputValue(radio) : "";
    }
    set value(value) {
        value = `${value}`;
        const radio = collectionReader(this)().find(element => isRadio(element) && inputValue(element) === value);
        if (radio) setChecked(radio, true);
    }
}
class HTMLFormControlsCollection {
    constructor(token) {
        if (token !== collectionToken) throw new TypeError("Illegal constructor.");
    }
    get length() { return collectionReader(this)().length; }
    item(index) { return collectionReader(this)()[index >>> 0] ?? null; }
    namedItem(name) {
        const read = collectionReader(this);
        return getNamedControl(read, read(), `${name}`);
    }
    [Symbol.iterator]() { return collectionReader(this)().values(); }
}
const getNamedControl = (read, elements, name) => {
    const matches = namedControls(elements, name);
    return matches.length > 1 ? radioList(read, name) : matches[0] ?? null;
};
const formControls = read => collectionProxy(new HTMLFormControlsCollection(collectionToken), read, (elements, name) => getNamedControl(read, elements, name));
Object.setPrototypeOf(HTMLFormControlsCollection.prototype, HTMLCollection.prototype);
Object.setPrototypeOf(RadioNodeList.prototype, NodeList.prototype);
const optionLists = new WeakMap();
const optionList = options => {
    const select = optionLists.get(options);
    if (!select)
        throw illegalInvocation();
    return select;
};
class HTMLOptionsCollection extends HTMLCollection {
    get length() { return selectOptions(optionList(this)).length; }
    set length(value) { resizeOptions(optionList(this), value); }
    get selectedIndex() { return optionList(this).selectedIndex; }
    set selectedIndex(index) { optionList(this).selectedIndex = index; }
    add(option, before) { addOption(optionList(this), option, before); }
    remove(index) {
        const select = optionList(this);
        if (!arguments.length)
            throw new TypeError("An index is required.");
        removeOption(select, index);
    }
}
Object.defineProperty(HTMLOptionsCollection.prototype, Symbol.toStringTag, { value: "HTMLOptionsCollection", configurable: true });
const optionsCollection = select => {
    const data = state(select);
    if (!data.options) {
        data.options = createCollection(HTMLOptionsCollection.prototype, collectionKinds.cachedReader, true,
            () => selectOptions(select), (index, option) => replaceOption(select, index, option));
        optionLists.set(data.options, select);
    }
    return data.options;
};
mh.registerFormHooks((form, name) => {
    const data = state(form);
    const lists = data.namedControls || (data.namedControls = new Map());
    if (!lists.has(name))
        lists.set(name, radioList(() => {
            const matching = kind => namedControls(kind, name);
            const listed = matching(formElements(form));
            return listed.length ? listed : matching(mh.formControls(form, true));
        }, name));
    return lists.get(name);
}, replaceOption);
const fieldsetElements = fieldset => {
    if (!formAssociatedDefined)
        return mh.queryAll(fieldset, listedFormElements);
    const listed = new Set(mh.queryAll(fieldset, listedFormElements));
    return allDescendantElements(fieldset).filter(element => listed.has(element) || isFormAssociated(element));
};
const formElements = form => ownedFormControls(form).filter(element => !(controlTag(element) === "input" && formControlType(element, "input") === "image"));
defineElementClass("HTMLFieldSetElement", ["fieldset"], (base) => class extends base {
    get form() { return formOwner(this); }
    get type() { return "fieldset"; }
    get elements() {
        const data = state(this);
        return data.formElements || (data.formElements = formControls(() => fieldsetElements(this)));
    }
});
reflect(htmlClasses.HTMLFieldSetElement.prototype, "disabled", "disabled", "boolean");
reflect(htmlClasses.HTMLFieldSetElement.prototype, "name");
mixin(htmlClasses.HTMLFieldSetElement.prototype, constraintValidation);

const namedKeyCodes = { Backspace: 8, Tab: 9, Enter: 13, Escape: 27, PageUp: 33, PageDown: 34, End: 35, Home: 36, ArrowLeft: 37, ArrowUp: 38, ArrowRight: 39, ArrowDown: 40, Delete: 46 };
const punctuationKeys = [["Backquote", 192, "`~"], ["Minus", 189, "-_"], ["Equal", 187, "=+"], ["BracketLeft", 219, "[{"], ["BracketRight", 221, "]}"], ["Backslash", 220, "\\|"],
    ["Semicolon", 186, ";:"], ["Quote", 222, "'\""], ["Comma", 188, ",<"], ["Period", 190, ".>"], ["Slash", 191, "/?"], ["Space", 32, " "]];
const physicalKey = key => {
    if (namedKeyCodes[key] !== undefined)
        return [key, namedKeyCodes[key]];
    if (/^[a-z]$/i.test(key))
        return [`Key${key.toUpperCase()}`, key.toUpperCase().charCodeAt(0)];
    const digit = key.length === 1 ? Math.max("0123456789".indexOf(key), ")!@#$%^&*(".indexOf(key)) : -1;
    if (digit >= 0)
        return [`Digit${digit}`, 48 + digit];
    const found = punctuationKeys.find(entry => entry[2].includes(key));
    return found ? [found[0], found[1]] : ["", 0];
};
const keyEvent = (type, key, init) => {
    const [code, keyCode] = physicalKey(key);
    const charCode = type === "keypress" ? key === "Enter" ? 13 : key.codePointAt(0) : 0;
    return trustEvent(new KeyboardEvent(type, { key, code, bubbles: true, composed: true, view: global, keyCode: charCode || keyCode, charCode, ...init }));
};
const pressKey = (element, key) => {
    const target = activeElement && !frameFocused ? activeElement : element;
    if (!dispatch(target, keyEvent("keydown", key, { cancelable: true })))
        return false;
    if (key !== "Enter" && namedKeyCodes[key] !== undefined || activeElement !== target)
        return activeElement === target;
    return dispatch(target, keyEvent("keypress", key, { cancelable: true }));
};
const blocksImplicitSubmission = control => controlTag(control) === "input"
    && ["text", "search", "url", "tel", "email", "password", "date", "month", "week", "time", "datetime-local", "number"].includes(formControlType(control, "input"));
const submitImplicitly = form => {
    const controls = ownedFormControls(form);
    const button = controls.find(isSubmitter);
    if (button) {
        if (!mh.controlDisabled(button))
            clickActivation(button, trustEvent(new PointerEvent("click", syntheticClickInit)), false);
    } else if (controls.filter(blocksImplicitSubmission).length < 2)
        requestFormSubmission(form, null);
};
const requestFormSubmission = (form, submitter) => {
    const data = state(form);
    if (!isInDocument(form) || nodeDocument(form) !== document || !mh.allowsForms() || data.submittingFromEvent)
        return;
    data.submittingFromEvent = true;
    try {
        if (mh.getAttribute(form, "novalidate") === null && !(submitter && mh.getAttribute(submitter, "formnovalidate") !== null)
            && !validateControls(ownedFormControls(form), true, form))
            return;
        if (!dispatch(form, trustEvent(new SubmitEvent("submit", { bubbles: true, cancelable: true, submitter }))))
            return;
    } finally {
        data.submittingFromEvent = false;
    }
    submitForm(form, submitter);
};
const textContentSetter = Object.getOwnPropertyDescriptor(Node.prototype, "textContent").set;
const setNodeText = (node, text) => textContentSetter.call(node, text);
const resetForm = form => {
    if (!dispatch(form, trustEvent(new Event("reset", { bubbles: true, cancelable: true }))))
        return;
    for (const element of ownedFormControls(form)) {
        if (isFormAssociated(element)) {
            const callback = state(element).customDefinition.callbacks.formResetCallback;
            if (callback && reactionQueue)
                enqueueReaction(element, callback, []);
            else if (callback) {
                (state(element).customReactions ??= []).push([callback, []]);
                queueMicrotask(() => runReactions(element));
            }
            continue;
        }
        const tag = controlTag(element);
        if (tag === "output") {
            setNodeText(element, outputDefaults.get(element) ?? mh.getText(element));
            outputDefaults.delete(element);
            continue;
        }
        if (tag === "input" && formControlType(element, "input") === "file")
            setInputValue(element, "");
        mh.resetControl(element);
        if (tag === "select") {
            for (const option of selectOptions(element))
                mh.resetControl(option);
        }
    }
};
defineElementClass("HTMLFormElement", ["form"], (base) => class extends base {
    get elements() {
        const data = state(this);
        return data.formElements || (data.formElements = formControls(() => formElements(this)));
    }
    get length() { return formElements(this).length; }
    submit() { submitForm(tagBrand(this, "form"), null); }
    requestSubmit(submitter = null) {
        validateSubmitter(tagBrand(this, "form"), submitter);
        requestFormSubmission(this, submitter);
    }
    reset() {
        tagBrand(this, "form");
        withReactions(() => resetForm(this));
    }
    checkValidity() { return validateControls(ownedFormControls(this), false, this); }
    reportValidity() { return validateControls(ownedFormControls(this), true, this); }
});
for (const [property, attribute, kind] of [["name"], ["target"], ["rel"], ["acceptCharset", "accept-charset"], ["action", "action", "action"], ["noValidate", "novalidate", "boolean"]])
    reflect(htmlClasses.HTMLFormElement.prototype, property, attribute, kind);
defineTokenList(htmlClasses.HTMLFormElement.prototype, "relList", "rel");
Object.defineProperty(htmlClasses.HTMLFormElement.prototype, Symbol.iterator, { value: Array.prototype.values, writable: true, configurable: true });
for (const property of ["enctype", "encoding"])
    reflect(htmlClasses.HTMLFormElement.prototype, property, "enctype", "enumerated", { values: encodings, missing: encodings[0] });
reflect(htmlClasses.HTMLFormElement.prototype, "method", "method", "enumerated", { values: ["get", "post", "dialog"], missing: "get" });
reflect(htmlClasses.HTMLFormElement.prototype, "autocomplete", "autocomplete", "enumerated", { values: ["on", "off"], missing: "on" });

const elementDirection = element => mh.matches(element, ":dir(rtl)") ? "rtl" : "ltr";
const directionTypes = new Set(["hidden", "text", "search", "tel", "url", "email", "password", "submit", "reset", "button"]);
const wrapLines = (text, width) => text.split("\n").map(line => {
    const characters = Array.from(line), lines = [];
    let start = 0;
    while (characters.length - start > width) {
        let end = start + width;
        if (characters[end] !== " ") {
            const space = characters.lastIndexOf(" ", end - 1);
            if (space >= start)
                end = space + 1;
        }
        lines.push(characters.slice(start, end).join(""));
        start = end;
    }
    lines.push(characters.slice(start).join(""));
    return lines.join("\n");
}).join("\n");
const formPairs = (form, submitter, encoding = "UTF-8") => {
    const pairs = [];
    for (const element of ownedFormControls(form)) {
        const name = mh.getAttribute(element, "name");
        const tag = controlTag(element);
        if (tag === "output" || tag === "object" || tag === "fieldset" || mh.controlDisabled(element) || closestControlAncestor(element, "datalist"))
            continue;
        if (isFormAssociated(element)) {
            const value = internalsByElement.get(element)?.value ?? null;
            if (Array.isArray(value))
                pairs.push(...value);
            else if (value !== null && name)
                pairs.push([name, value]);
            continue;
        }
        const type = tag === "input" || tag === "button" ? formControlType(element, tag) : tag;
        if (type === "image") {
            if (element === submitter) {
                const prefix = name ? name + "." : "";
                const [x, y] = activationPoints.get(element) ?? [0, 0];
                pairs.push([prefix + "x", `${x}`], [prefix + "y", `${y}`]);
            }
            continue;
        }
        if (/^(submit|button|reset)$/.test(type) && element !== submitter)
            continue;
        if ((type === "checkbox" || type === "radio") && !mh.controlChecked(element))
            continue;
        if (!name)
            continue;
        if (type === "select") {
            for (const option of chosenOptions(element)) {
                if (!mh.controlDisabled(option))
                    pairs.push([name, optionValue(option)]);
            }
            continue;
        }
        if (type === "file") {
            const { files } = element;
            for (const file of files)
                pairs.push([name, file]);
            if (!files.length)
                pairs.push([name, new File([], "", { type: "application/octet-stream" })]);
            continue;
        }
        pairs.push([name, type === "hidden" && asciiLower(name) === "_charset_" ? encoding
            : tag === "textarea" && asciiLower(element.wrap) === "hard" ? wrapLines(element.value, element.cols) : element.value]);
        const direction = tag === "textarea" || (tag === "input" && directionTypes.has(type)) ? mh.getAttribute(element, "dirname") : null;
        if (direction)
            pairs.push([direction, elementDirection(element)]);
    }
    return pairs;
};
const formEncoding = form => {
    const labels = (mh.getAttribute(form, "accept-charset") ?? "").split(/[\t\n\f\r ]+/);
    for (const label of labels) {
        const name = label && mh.outputEncoding(label);
        if (name && (name !== "UTF-8" || /^(unicode-1-1-utf-8|unicode11utf8|unicode20utf8|utf-?8|x-unicode20utf8)$/i.test(label)))
            return name;
    }
    return mh.outputEncoding("");
};
const encodeFormBytes = (text, encoding) => {
    if (encoding === "UTF-8")
        return encodeFormComponent(text);
    let output = "";
    for (const byte of new Uint8Array(mh.encodeText(text, encoding))) {
        const character = String.fromCharCode(byte);
        output += byte === 0x20 ? "+" : /[A-Za-z0-9*._-]/.test(character) ? character : "%" + byte.toString(16).toUpperCase().padStart(2, "0");
    }
    return output;
};
const submitForm = (form, submitter) => {
    if (!isInDocument(form) || nodeDocument(form) !== document || !mh.allowsForms() || constructingForms.has(form))
        return;
    const encoding = formEncoding(form);
    const pairs = collectForm(form, submitter, encoding);
    if (!isInDocument(form) || nodeDocument(form) !== document)
        return;
    const own = (attribute, fallback) => (submitter && mh.getAttribute(submitter, attribute)) ?? mh.getAttribute(form, fallback);
    const chosen = (values, value, missing) => values.includes(value = asciiLower(value ?? "")) ? value : missing;
    const method = chosen(["get", "post", "dialog"], own("formmethod", "method"), "get");
    if (method === "dialog") {
        const dialog = closestControlAncestor(form, "dialog");
        if (dialog && isOpen(dialog))
            closeDialog(dialog, submitter ? controlTag(submitter) === "input" && formControlType(submitter, "input") === "image"
                ? (activationPoints.get(submitter) ?? [0, 0]).join(",") : mh.getAttribute(submitter, "value") ?? undefined : undefined);
        return;
    }
    const address = mh.resolve(own("formaction", "action") || document.URL);
    if (address === null)
        return;
    const [target, noopener, noreferrer] = chosenTarget(form, submitter && mh.getAttribute(submitter, "formtarget") || mh.getAttribute(form, "target"));
    const navigate = (href, body, type) => {
        const start = () => mh.submit(href, target, noreferrer ? "no-referrer" : "", noopener, body, type);
        if (!heldSubmissions.has(form)) {
            start();
        } else if (submitter) {
            heldSubmissions.set(form, null);
            start();
        } else {
            heldSubmissions.set(form, start);
        }
    };
    const enctype = chosen(encodings, own("formenctype", "enctype"), encodings[0]);
    const lines = () => pairs.map(([name, value]) => [name, fileState.has(value) ? value.name : value].map(multipartNewlines));
    const urlencoded = () => lines().map(pair => pair.map(text => encodeFormBytes(text, encoding)).join("=")).join("&");
    const plain = () => lines().map(pair => pair.join("=") + "\r\n").join("");
    const scheme = urlParts(address)[1];
    if (scheme === "javascript") {
        navigate(address, null, "");
        return;
    }
    if (method === "get") {
        navigate(/^(https?|file|mailto)$/.test(scheme) ? mh.setUrlPart(address, urlPart.search, urlencoded())[0] : address, null, "");
        return;
    }
    if (enctype === "multipart/form-data") {
        const encoded = encodeMultipart(pairs, encoding);
        navigate(address, encoded.body, encoded.type);
    } else if (enctype === "text/plain") {
        navigate(address, mh.encodeText(plain(), encoding), "text/plain");
    } else {
        navigate(address, urlencoded(), "application/x-www-form-urlencoded");
    }
};

defineElementClass("HTMLScriptElement", ["script"], (base) => class extends base {
    static supports(type) { return ["classic", "module", "importmap"].includes(String(type)); }
    get text() { return mh.getText(this); }
    set text(value) { this.textContent = value; }
});
for (const [property, attribute, kind] of [["src", "src", "url"], ["type"], ["charset"], ["integrity"], ["event"], ["htmlFor", "for"], ["async", "async", "boolean"], ["defer", "defer", "boolean"], ["noModule", "nomodule", "boolean"]])
    reflect(htmlClasses.HTMLScriptElement.prototype, property, attribute, kind);
const cssomKey = Symbol();
const pendingStyleSheets = new Set();
const stylesheetLists = new WeakMap();
const activeStylesheetLists = new Map();
const adoptedSheetCounts = new WeakMap();
const changedAdoptedRoots = new Set();
let adoptedSheetsDirty = false;
let adoptedSheetTextsDirty = false;
let stylesheetSequence = 0;
let styleFlushScheduled = false;
const scheduleStyleFlush = () => {
    if (!styleFlushScheduled) {
        styleFlushScheduled = true;
        mh.mutationFlag(mutationFlags.styles, true);
        Promise.resolve().then(flushStyleSheets);
    }
};
const adoptionChanged = root => {
    if (root === undefined)
        adoptedSheetTextsDirty = true;
    else
        changedAdoptedRoots.add(root);
    adoptedSheetsDirty = true;
    scheduleStyleFlush();
};
const sendAdoptedSheets = (root, withTexts) => {
    const sheets = [], ids = [];
    for (const sheet of activeStylesheetLists.get(root) ?? sheets) {
        if (!sheet.disabled) {
            sheets.push(sheet);
            ids.push(sheet._id);
        }
    }
    if (withTexts || !mh.adoptStyleSheets(root, ids))
        mh.adoptStyleSheets(root, ids, sheets.map(sheet => sheet._source));
};
const flushStyleSheets = () => {
    styleFlushScheduled = false;
    for (const sheet of pendingStyleSheets) {
        pendingStyleSheets.delete(sheet);
        sheet._flush();
    }
    if (adoptedSheetsDirty) {
        adoptedSheetsDirty = false;
        for (const root of changedAdoptedRoots)
            sendAdoptedSheets(root, false);
        changedAdoptedRoots.clear();
        if (adoptedSheetTextsDirty) {
            adoptedSheetTextsDirty = false;
            for (const root of activeStylesheetLists.keys())
                sendAdoptedSheets(root, true);
        }
        mh.applyAdoptedSheets();
    }
    mh.mutationFlag(mutationFlags.styles, stylesPending());
};
class CSSRule {
    constructor(key, sheet, text) {
        if (key !== cssomKey)
            throw new TypeError("Illegal constructor");
        this._sheet = sheet;
        this._text = text;
    }
    get cssText() { return this._text; }
    get parentStyleSheet() { return this._sheet; }
    get parentRule() { return null; }
    get type() {
        if (!this._text.startsWith("@"))
            return 1;
        const name = /^@([\w-]+)/.exec(this._text);
        return name ? ({ import: 3, media: 4, 'font-face': 5, page: 6, keyframes: 7, '-webkit-keyframes': 7, namespace: 10, supports: 12, layer: 18, container: 0 })[name[1].toLowerCase()] || 0 : 0;
    }
}
class RuleStyleDeclaration extends CSSStyleDeclaration {
    _rule;
    constructor(rule) { super(null); this._rule = rule; }
    _read() {
        const source = this._rule._text;
        if (this._parsed === null || source !== this._parsedText) {
            this._parsed = parseDeclarations(source.slice(source.indexOf("{") + 1, source.lastIndexOf("}")));
            this._parsedText = source;
        }
        return this._parsed;
    }
    _write(list) {
        const rule = this._rule;
        const declarations = serializeDeclarations(list);
        const text = (rule instanceof CSSKeyframeRule ? rule.keyText : rule.selectorText) + " { " + declarations + " }";
        if (rule instanceof CSSKeyframeRule)
            rule._replaceText(text);
        else
            rule._sheet._replace(rule, text);
    }
    get parentRule() { return this._rule; }
}
class CSSStyleRule extends CSSRule {
    get selectorText() { return this._text.slice(0, this._text.indexOf("{")).trim(); }
    set selectorText(value) { this._sheet._replace(this, String(value) + " " + this._text.slice(this._text.indexOf("{"))); }
    get style() { return this._style || (this._style = new RuleStyleDeclaration(this)); }
}
const keyframeCssOffsets = text => {
    const offsets = mh.keyframeSelectors(text);
    return offsets?.map(value => Number(value.toPrecision(7)) + "%").join(", ") ?? null;
};
class CSSKeyframeRule extends CSSRule {
    constructor(key, parent, text, offsets) {
        super(key, parent.parentStyleSheet, text);
        this._parent = parent;
        this._offsets = offsets;
    }
    get type() { return 8; }
    get parentRule() { return this._parent; }
    get keyText() { return this._offsets; }
    set keyText(value) {
        const offsets = keyframeCssOffsets(`${value}`);
        if (offsets === null)
            throw domException("Invalid CSS keyframe selector.", "SyntaxError");
        this._offsets = offsets;
        this._replaceText(offsets + " " + this._text.slice(this._text.indexOf("{")));
    }
    _replaceText(text) {
        this._text = text;
        this._parent?._sheet?._changed();
    }
    get cssText() {
        const style = this.style.cssText;
        return this._offsets + " {" + (style ? " " + style + " " : " ") + "}";
    }
    get style() { return this._style ??= new RuleStyleDeclaration(this); }
}
class CSSKeyframesRule extends CSSRule {
    constructor(key, sheet, text) {
        super(key, sheet, text);
        this._name = mh.keyframesName(text);
        this._nameText = text.slice(/^@(?:-webkit-)?keyframes/i.exec(text)[0].length, text.indexOf("{")).trim();
        this._keyframes = nodeList([]);
        const start = text.indexOf("{");
        for (const rule of mh.cssRuleTexts(text.slice(start + 1, text.lastIndexOf("}"))))
            this._append(rule);
    }
    _append(rule) {
        const start = rule.indexOf("{");
        if (start < 0) return false;
        const offsets = keyframeCssOffsets(rule.slice(0, start));
        if (offsets === null) return false;
        this._keyframes.push(new CSSKeyframeRule(cssomKey, this, rule, offsets));
        return true;
    }
    get cssText() {
        const contents = this._keyframes.map(rule => "  " + rule.cssText + "\n").join("");
        return "@keyframes " + this._nameText + " {\n" + contents + "}";
    }
    get name() { return this._name; }
    set name(value) {
        this._name = `${value}`;
        this._nameText = CSS.escape(this._name);
        this._sheet?._changed();
    }
    get cssRules() { return this._keyframes; }
    get length() { return this._keyframes.length; }
    appendRule(value) {
        const rules = mh.cssRuleTexts(`${value}`);
        if (rules.length === 1 && this._append(rules[0])) this._sheet?._changed();
    }
    _index(key) {
        const offsets = keyframeCssOffsets(`${key}`);
        for (let i = this._keyframes.length - 1; i >= 0; --i)
            if (this._keyframes[i].keyText === offsets) return i;
        return -1;
    }
    findRule(key) { return this._keyframes[this._index(key)] ?? null; }
    deleteRule(key) {
        const index = this._index(key);
        if (index !== -1) {
            const [removed] = this._keyframes.splice(index, 1);
            removed._parent = removed._sheet = null;
            this._sheet?._changed();
        }
    }
}
const cssRuleClass = text => /^@(?:-webkit-)?keyframes(?:[\s"'\/])/i.test(text) && mh.keyframesName(text) !== null
    ? CSSKeyframesRule : text.startsWith("@") ? CSSRule : CSSStyleRule;
class CSSStyleSheet {
    constructor(options, owner, source) {
        Object.defineProperty(this, "_id", { value: ++stylesheetSequence });
        this._owner = options === cssomKey ? owner : null;
        this._source = options === cssomKey ? source : "";
        this._dirty = false;
        this._rules = nodeList([]);
        this._disabled = options !== cssomKey && !!(options && options.disabled);
        if (this._owner instanceof ProcessingInstruction) {
            const attributes = mh.piAttributes(this._owner) ?? {};
            this._ownerMetadata = { title: attributes.title ?? "", href: new URL(attributes.href ?? "", this._owner.baseURI).href };
            this._disabled = mh.sheetState(this._owner)[1];
        }
        this._setRules(typeof this._source === "string" ? this._source : "");
    }
    _setRules(text) {
        const rules = mh.cssRuleTexts(text);
        this._rules.length = 0;
        for (const rule of rules)
            this._rules.push(new (cssRuleClass(rule))(cssomKey, this, rule));
    }
    _checkOwner() {
        if (this._owner instanceof ProcessingInstruction && this._nativeIdentity
            && mh.sheetState(this._owner)[0] !== this._nativeIdentity) this._owner = null;
    }
    _refresh() {
        this._checkOwner();
        if (this._owner && !this._dirty) {
            const source = this._owner.ownerDocument.defaultView === null && this._owner instanceof Element
                ? this._owner.textContent : mh.styleSheet(this._owner);
            if (source !== null && source !== this._source) {
                this._source = source;
                this._setRules(typeof source === "string" ? source : "");
            }
        }
        if (this._source === false)
            throw domException("Cannot access cross-origin stylesheet rules.", "SecurityError");
    }
    _changed() {
        this._checkOwner();
        this._dirty = true;
        if (!this._owner && !adoptedSheetCounts.has(this))
            return;
        pendingStyleSheets.add(this);
        scheduleStyleFlush();
    }
    _flush() {
        this._checkOwner();
        if (!this._dirty)
            return;
        this._source = this._rules.map((rule) => rule.cssText).join("\n");
        if (this._owner && mh.styleSheet(this._owner, this._source) === false)
            throw domException("Cannot modify a cross-origin stylesheet.", "SecurityError");
        this._dirty = false;
        if (!this._owner && adoptedSheetCounts.has(this))
            adoptionChanged();
    }
    _replace(rule, text) {
        this._refresh();
        if (mh.cssRuleTexts(text).length !== 1)
            throw domException("Invalid CSS rule.", "SyntaxError");
        rule._text = text;
        this._changed();
    }
    get cssRules() { this._refresh(); return this._rules; }
    get rules() { return this.cssRules; }
    get ownerNode() { this._checkOwner(); return this._owner; }
    get ownerRule() { return null; }
    get parentStyleSheet() { return null; }
    get href() {
        this._checkOwner();
        if (this._ownerMetadata) return this._ownerMetadata.href;
        return this._owner && this._owner.localName === "link" ? this._owner.href : null;
    }
    get type() { return "text/css"; }
    get title() { this._checkOwner(); return this._ownerMetadata?.title ?? (this._owner ? this._owner.getAttribute("title") || "" : ""); }
    get disabled() {
        this._checkOwner();
        return this._owner instanceof ProcessingInstruction ? mh.sheetState(this._owner)[1]
            : this._owner instanceof Element ? this._owner.hasAttribute("disabled") : !!this._disabled;
    }
    set disabled(value) {
        this._checkOwner();
        this._disabled = !!value;
        if (this._owner instanceof ProcessingInstruction) mh.sheetState(this._owner, !!value);
        else if (this._owner)
            this._owner.toggleAttribute("disabled", !!value);
        else {
            this._disabled = !!value;
            if (adoptedSheetCounts.has(this))
                adoptionChanged();
        }
    }
    insertRule(text, index) {
        this._refresh();
        index = index === undefined ? 0 : Number(index) >>> 0;
        if (index > this._rules.length)
            throw domException("The rule index is out of range.", "IndexSizeError");
        const rules = mh.cssRuleTexts(String(text));
        if (rules.length !== 1)
            throw domException("A single CSS rule is required.", "SyntaxError");
        const rule = new (cssRuleClass(rules[0]))(cssomKey, this, rules[0]);
        this._rules.splice(index, 0, rule);
        this._changed();
        return index;
    }
    deleteRule(index) {
        this._refresh();
        index = Number(index) >>> 0;
        if (index >= this._rules.length)
            throw domException("The rule index is out of range.", "IndexSizeError");
        this._rules.splice(index, 1);
        this._changed();
    }
    addRule(selector, style, index) { this.insertRule(String(selector) + " { " + String(style) + " }", index === undefined ? this.cssRules.length : index); return -1; }
    removeRule(index) { this.deleteRule(index === undefined ? 0 : index); }
    replaceSync(text) {
        if (this._owner)
            throw domException("Only constructed stylesheets can be replaced.", "NotAllowedError");
        this._setRules(String(text));
        for (let index = this._rules.length - 1; index >= 0; --index) {
            if (this._rules[index].type === CSSRule.IMPORT_RULE)
                this._rules.splice(index, 1);
        }
        this._source = this._rules.map((rule) => rule.cssText).join("\n");
        this._dirty = false;
        if (adoptedSheetCounts.has(this))
            adoptionChanged();
    }
    replace(text) { return Promise.resolve().then(() => { this.replaceSync(text); return this; }); }
}
Object.defineProperty(CSSStyleSheet.prototype, Symbol.toStringTag, { configurable: true, value: "CSSStyleSheet" });
const validateAdoptedSheet = (sheet) => {
    if (!(sheet instanceof CSSStyleSheet))
        throw new TypeError("The value is not a CSSStyleSheet.");
    if (sheet.ownerNode)
        throw domException("Only constructed stylesheets can be adopted.", "NotAllowedError");
    if (sheet._dirty)
        sheet._flush();
    return sheet;
};
const trackAdopted = (sheet, delta) => {
    if (!sheet)
        return;
    const count = (adoptedSheetCounts.get(sheet) || 0) + delta;
    if (count)
        adoptedSheetCounts.set(sheet, count);
    else
        adoptedSheetCounts.delete(sheet);
};
const stylesheetList = owner => {
    let list = stylesheetLists.get(owner);
    if (!list) {
        list = { target: [], proxy: null };
        stylesheetLists.set(owner, list);
    }
    return list;
};
const activateStylesheets = (owner, target) => {
    if (nodeDocument(owner) !== document)
        return undefined;
    const root = owner === document ? null : owner;
    if (target.length)
        activeStylesheetLists.set(root, target);
    else
        activeStylesheetLists.delete(root);
    return root;
};
const adoptedStylesheets = owner => {
    const list = stylesheetList(owner);
    if (list.proxy)
        return list.proxy;
    const { target } = list;
    const changed = () => {
        const root = activateStylesheets(owner, target);
        if (root !== undefined)
            adoptionChanged(root);
    };
    return list.proxy = new Proxy(target, {
    set(target, property, value) {
        if (property === "length") {
            const length = Number(value);
            if (!Number.isInteger(length) || length < 0 || length > target.length)
                return false;
            for (let index = length; index < target.length; ++index)
                trackAdopted(target[index], -1);
            target.length = length;
            changed();
            return true;
        }
        if (typeof property === "string" && /^(0|[1-9]\d*)$/.test(property)) {
            const index = Number(property);
            if (index > target.length)
                return false;
            const sheet = validateAdoptedSheet(value);
            trackAdopted(target[index], -1);
            target[index] = sheet;
            trackAdopted(sheet, 1);
            changed();
            return true;
        }
        return Reflect.set(target, property, value);
    },
    deleteProperty(target, property) {
        if (typeof property === "string" && /^(0|[1-9]\d*)$/.test(property)) {
            if (Number(property) + 1 !== target.length)
                return false;
            trackAdopted(target.pop(), -1);
            changed();
            return true;
        }
        return Reflect.deleteProperty(target, property);
    },
    });
};
const setAdoptedStyleSheets = (owner, value) => {
    const next = Array.isArray(value) ? [...value] : Array.from(value);
    for (const sheet of next)
        validateAdoptedSheet(sheet);
    const { target } = stylesheetList(owner);
    for (const sheet of target)
        trackAdopted(sheet, -1);
    target.length = 0;
    for (const sheet of next) {
        target.push(sheet);
        trackAdopted(sheet, 1);
    }
    const root = activateStylesheets(owner, target);
    if (root === undefined)
        return;
    if (stylesPending())
        adoptionChanged(root);
    else {
        sendAdoptedSheets(root, false);
        mh.applyAdoptedSheets();
    }
};
for (const [name, value] of [["STYLE_RULE", 1], ["IMPORT_RULE", 3], ["MEDIA_RULE", 4], ["FONT_FACE_RULE", 5], ["PAGE_RULE", 6], ["KEYFRAMES_RULE", 7], ["NAMESPACE_RULE", 10], ["SUPPORTS_RULE", 12]]) {
    Object.defineProperty(CSSRule, name, { value, enumerable: true });
    Object.defineProperty(CSSRule.prototype, name, { value, enumerable: true });
}
const elementSheet = owner => {
    const inert = owner instanceof Element && owner.ownerDocument.defaultView === null;
    if (inert && (owner.localName !== "style" || (owner.getAttribute("type") && !/^text\/css$/i.test(owner.getAttribute("type"))))) return null;
    const source = inert ? owner.textContent : mh.styleSheet(owner);
    if (source === null) return null;
    const data = state(owner);
    const identity = inert ? 0 : mh.sheetState(owner)[0];
    if (!data.sheet || data.sheetIdentity !== identity) {
        data.sheet = new CSSStyleSheet(cssomKey, owner, source);
        data.sheet._nativeIdentity = identity;
        data.sheetIdentity = identity;
    }
    return data.sheet;
};
const stylesPending = () => styleFlushScheduled || adoptedSheetsDirty || pendingStyleSheets.size;
for (const name of ["rect", "clientRects", "textClientRects", "svgBounds", "svgTransform", "caretPosition", "elementFromPoint", "elementsFromPoint", "offsetParent", "reveal", "computedStyle",
    "elementScrollPosition", "elementScrollTo", "renderedText"]) {
    const operation = mh[name];
    mh[name] = (...arguments_) => { if (stylesPending()) flushStyleSheets(); return operation(...arguments_); };
}
{
    const { boundingRect, elementMetric, setText, setInnerHtml, insert, remove } = mh;
    mh.boundingRect = element => { if (stylesPending()) flushStyleSheets(); return boundingRect(element); };
    mh.elementMetric = (element, metric) => { if (stylesPending()) flushStyleSheets(); return elementMetric(element, metric); };
    mh.setText = (node, value) => { if (stylesPending()) flushStyleSheets(); return setText(node, value); };
    mh.setInnerHtml = (node, value) => { if (stylesPending()) flushStyleSheets(); return setInnerHtml(node, value); };
    mh.insert = (parent, node, reference, followUpDeferred) => { if (stylesPending()) flushStyleSheets(); return insert(parent, node, reference, followUpDeferred); };
    mh.remove = node => { if (stylesPending()) flushStyleSheets(); return remove(node); };
}
defineElementClass("HTMLLinkElement", ["link"], (base) => class extends base {
    get sheet() { return elementSheet(this); }
});
defineTokenList(htmlClasses.HTMLLinkElement.prototype, "relList", "rel");
defineTokenList(htmlClasses.HTMLLinkElement.prototype, "sizes", "sizes");
for (const [property, attribute, kind] of [["href", "href", "url"], ["rel"], ["type"], ["media"], ["integrity"], ["disabled", "disabled", "boolean"]])
    reflect(htmlClasses.HTMLLinkElement.prototype, property, attribute, kind);
defineElementClass("HTMLStyleElement", ["style"], (base) => class extends base {
    get sheet() { return elementSheet(this); }
});
reflect(htmlClasses.HTMLStyleElement.prototype, "media");
reflect(htmlClasses.HTMLStyleElement.prototype, "type");
reflect(htmlClasses.HTMLStyleElement.prototype, "disabled", "disabled", "boolean");
defineElementClass("HTMLMetaElement", ["meta"]);
for (const property of ["name", "content", "media", "scheme"])
    reflect(htmlClasses.HTMLMetaElement.prototype, property);
reflect(htmlClasses.HTMLMetaElement.prototype, "httpEquiv", "http-equiv");
const iframeWindow = id => mh.windowProxy(id);
const frameSecurityError = () => domException("Access to this window is restricted by its origin.", "SecurityError");
defineElementClass("HTMLIFrameElement", ["iframe"], (base) => class extends base {
    get contentWindow() {
        const id = mh.frameId(this);
        return id ? iframeWindow(id) : null;
    }
    get contentDocument() {
        const id = mh.frameId(this);
        return id ? mh.frameDocument(id) ?? null : null;
    }
});
for (const [property, attribute, kind] of [["src", "src", "url"], ["name"], ["width"], ["height"], ["allow"], ["srcdoc"]])
    reflect(htmlClasses.HTMLIFrameElement.prototype, property, attribute, kind);
defineTokenList(htmlClasses.HTMLIFrameElement.prototype, "sandbox", "sandbox");
defineElementClass("HTMLFrameElement", ["frame"], (base) => class extends base {
    get contentWindow() {
        const id = mh.frameId(this);
        return id ? iframeWindow(id) : null;
    }
    get contentDocument() {
        const id = mh.frameId(this);
        return id ? mh.frameDocument(id) ?? null : null;
    }
});
for (const [property, attribute, kind] of [["name"], ["scrolling"], ["src", "src", "url"], ["frameBorder", "frameborder"], ["longDesc", "longdesc", "url"], ["noResize", "noresize", "boolean"], ["marginHeight", "marginheight", "legacyString"], ["marginWidth", "marginwidth", "legacyString"]])
    reflect(htmlClasses.HTMLFrameElement.prototype, property, attribute, kind);
defineElementClass("HTMLFrameSetElement", ["frameset"]);
reflect(htmlClasses.HTMLFrameSetElement.prototype, "cols");
reflect(htmlClasses.HTMLFrameSetElement.prototype, "rows");
defineElementClass("HTMLTemplateElement", ["template"], (base) => class extends base {
    get shadowRootMode() {
        const value = (this.getAttribute("shadowrootmode") || "").toLowerCase();
        return value === "open" || value === "closed" ? value : "";
    }
    set shadowRootMode(value) { this.setAttribute("shadowrootmode", String(value)); }
    get content() {
        const data = state(this);
        if (!data.content) {
            data.content = mh.templateContent(this) || this.ownerDocument.createDocumentFragment();
            for (const child of children(this))
                mh.insert(data.content, child, null);
        }
        return data.content;
    }
});
for (const [property, attribute, kind] of [["shadowRootDelegatesFocus", "shadowrootdelegatesfocus", "boolean"], ["shadowRootClonable", "shadowrootclonable", "boolean"], ["shadowRootSerializable", "shadowrootserializable", "boolean"]])
    reflect(htmlClasses.HTMLTemplateElement.prototype, property, attribute, kind);
defineElementClass("HTMLLabelElement", ["label"], (base) => class extends base {
    get control() { return labeledControl(this); }
    get form() {
        const control = labeledControl(this);
        return control && formOwner(control);
    }
});
reflect(htmlClasses.HTMLLabelElement.prototype, "htmlFor", "for");
const mediaElements = new WeakMap();
let attachMediaSource, detachMediaSource, mediaSourceReadiness;
const isMediaSourceUrl = source => /^blob:.*\/matterhorn-mse-/.test(source || "");
const mediaErrorState = new WeakMap();
const mediaErrorToken = {};
class MediaError {
    constructor(token, code, message) {
        if (token !== mediaErrorToken)
            throw new TypeError("Illegal constructor");
        mediaErrorState.set(this, { code, message });
    }
    get code() { return mediaErrorState.get(this).code; }
    get message() { return mediaErrorState.get(this).message; }
}
["ABORTED", "NETWORK", "DECODE", "SRC_NOT_SUPPORTED"].forEach((name, index) => {
    for (const target of [MediaError, MediaError.prototype])
        Object.defineProperty(target, `MEDIA_ERR_${name}`, { value: index + 1, enumerable: true });
});
for (const name of ["code", "message"])
    Object.defineProperty(MediaError.prototype, name, { enumerable: true });
Object.defineProperty(MediaError.prototype, Symbol.toStringTag, { value: "MediaError", configurable: true });
Object.defineProperty(global, "MediaError", { value: MediaError, writable: true, configurable: true });
const mediaFailure = (code, message) => new MediaError(mediaErrorToken, code, message);
const mediaFailures = { 2: "The media resource could not be loaded because of a network error.", 3: "The media resource could not be decoded.",
    4: "The media resource could not be loaded or its format is not supported." };
const mediaElementState = element => {
    let state = mediaElements.get(element);
    if (!state) {
        state = { source: "", url: "", paused: true, ready: 0, network: 0, time: 0,
            duration: NaN, width: 0, height: 0, ended: false, volume: 1, rate: 1, defaultRate: 1,
            seeking: false, pending: [], timer: 0, error: null, maximumRate: Infinity };
        mediaElements.set(element, state);
    }
    return state;
};
const mediaDispatch = (element, type) => dispatch(element, trustEvent(new Event(type)));
const mediaQueue = (element, type, after) => {
    const state = mediaElementState(element);
    const { generation } = state;
    setTimeout(() => {
        if (state.generation !== generation)
            return;
        after?.();
        mediaDispatch(element, type);
    }, 0);
};
const applyMediaVolume = element => {
    const state = mediaElementState(element);
    if (state.url)
        mh.media(element, 5, +element.muted, state.volume);
};
const changeMediaVolume = element => {
    applyMediaVolume(element);
    mediaQueue(element, "volumechange");
};
const defaultMutedChanged = element => {
    const state = mediaElements.get(element);
    if (!state || state.muted !== undefined)
        return;
    applyMediaVolume(element);
    if (mediaControls.has(element))
        paintMediaControls(element, mediaControls.get(element));
};
const mediaReject = (state, name, detail) => {
    for (const operation of state.pending.splice(0))
        operation.reject(domException(detail, name));
};
const mediaStop = (element, state) => {
    if (state.timer) clearTimeout(state.timer);
    state.timer = 0;
    mh.media(element, 6);
};
const mediaMilestones = [[1, "loadedmetadata"], [2, "loadeddata"], [3, "canplay"], [4, "canplaythrough"]];
const mediaPoll = element => {
    const state = mediaElementState(element);
    state.timer = 0;
    const generation = state.generation;
    const native = mh.media(element, 0);
    if (!native) return;
    const [status, time, duration, width, height, playing, ended, relocating, layered, maximumRate] = native;
    let delay = state.paused ? 60 : layered ? 100 : 16;
    if (status >= 2) {
        const code = !state.ready ? 4 : status === 3 ? 2 : 3;
        state.network = code === 4 ? 3 : 1;
        state.paused = true;
        state.error = mediaFailure(code, mediaFailures[code]);
        mediaStop(element, state);
        mediaReject(state, "NotSupportedError", state.error.message);
        mediaDispatch(element, "error");
        return;
    }
    if (status === 1) {
        const { seeking } = state;
        if (!ended)
            state.ended = false;
        state.maximumRate = maximumRate || Infinity;
        if (state.rate > state.maximumRate) {
            state.rate = state.maximumRate;
            mh.media(element, 8, state.rate);
            mediaQueue(element, "ratechange");
        }
        if (!Object.is(state.duration, duration)) {
            state.duration = duration;
            mediaDispatch(element, "durationchange");
            if (state.generation !== generation) return;
        }
        if (width !== state.width || height !== state.height) {
            state.width = width;
            state.height = height;
            mediaDispatch(element, "resize");
            if (state.generation !== generation) return;
        }
        const supplied = mediaSourceReadiness?.(element, time) ?? 4;
        state.starved = supplied === 3 && !state.paused && !relocating && !playing && !ended && time === state.time && (state.playing || state.starved);
        const readiness = state.starved ? 2 : state.ready < 2 && textTracks?.loading(element) ? 1 : supplied;
        if (!state.ready)
            state.network = 1;
        if (readiness < state.ready) {
            const interrupted = state.ready >= 3 && readiness < 3 && !state.paused && !state.seeking && !ended;
            state.ready = readiness;
            if (interrupted) {
                state.playing = false;
                mediaDispatch(element, "timeupdate");
                mediaDispatch(element, "waiting");
                if (state.generation !== generation) return;
            }
        }
        for (const [level, event] of mediaMilestones) {
            if (level > readiness || level <= state.ready) continue;
            state.ready = level;
            if (level <= state.announced && level < 3) continue;
            state.announced = Math.max(state.announced, level);
            mediaDispatch(element, event);
            if (state.generation !== generation) return;
        }
        if (state.seeking && !seeking) return;
        if (state.ready && !state.tracked) {
            state.tracked = true;
            textTracks?.metadata(element);
        }
        const moved = time !== state.time;
        state.time = time;
        if (textTracks) {
            textTracks.moved(element, !state.paused && !state.seeking);
            if (state.generation !== generation) return;
            if (!state.paused)
                delay = Math.max(4, Math.min(delay, textTracks.delay(element, time, state.rate)));
        }
        if (state.seeking && !relocating && !state.seekQueued) {
            state.seeking = false;
            mediaDispatch(element, "seeked");
            if (state.generation !== generation) return;
        }
        if (!state.paused && playing && !state.playing && state.ready >= 3) {
            state.playing = true;
            mediaDispatch(element, "playing");
            for (const operation of state.pending.splice(0))
                operation.resolve();
        }
        if (moved && (state.lastUpdate === undefined || Math.abs(time - state.lastUpdate) >= .2)) {
            state.lastUpdate = time;
            mediaDispatch(element, "timeupdate");
        }
        if (ended && !state.paused) {
            if (element.loop) {
                mh.media(element, 4, 0);
                mh.media(element, 2);
            } else {
                state.ended = state.paused = true;
                state.playing = false;
                mediaDispatch(element, "timeupdate");
                mediaDispatch(element, "pause");
                mediaDispatch(element, "ended");
            }
        }
    }
    if (state.generation !== generation || state.timer) return;
    if (state.url && (state.network === 2 || !state.paused || state.seeking || (element.localName === "video" && state.posterPoll++ < 60)))
        state.timer = setTimeout(() => mediaPoll(element), state.paused ? 60 : delay);
};
const mediaSchedule = (element, state) => {
    if (!state.timer)
        state.timer = setTimeout(() => mediaPoll(element), 0);
};
const impliedMediaCodecs = { __proto__: null, "audio/mpeg": /^mp3$/i, "audio/mp3": /^mp3$/i, "audio/wav": /^1$/, "audio/x-wav": /^1$/ };
const mediaLoad = (element, force) => {
    const state = mediaElementState(element);
    const direct = element.getAttribute("src");
    const source = state.objectSource ?? (direct === null ? Array.from(element.children).find(child => child.localName === "source"
        && child.getAttribute("src") && (!child.type || element.canPlayType(child.type)))?.getAttribute("src") || "" : direct);
    if (!force && state.source === source) return state;
    adoptTextTracks(element);
    const { network } = state;
    state.generation = (state.generation || 0) + 1;
    mediaStop(element, state);
    detachMediaSource?.(element);
    mediaReject(state, "AbortError", "The media source changed.");
    Object.assign(state, { source, url: "", paused: true, playing: false, seeking: false, ready: 0, network: 0,
        time: 0, duration: NaN, width: 0, height: 0, ended: false, posterPoll: 0, error: null, lastUpdate: undefined, announced: 0, tracked: false, started: false, seekQueued: false, maximumRate: Infinity });
    if (network === 1 || network === 2)
        mediaQueue(element, "abort");
    if (network)
        mediaQueue(element, "emptied");
    textTracks?.reset(element);
    if (!source && direct !== "") return state;
    const mse = isMediaSourceUrl(source);
    const attach = source && mse && attachMediaSource?.(element, source, state.objectSource != null);
    if (source && (!mse || attach))
        state.url = mh.media(element, 1, source) || "";
    if (attach && state.url)
        attach();
    if (state.url) {
        state.network = 2;
        mh.media(element, 5, +element.muted, state.volume);
        if (state.rate !== 1) mh.media(element, 8, state.rate);
        mediaSchedule(element, state);
        mediaQueue(element, "loadstart");
    } else {
        state.network = 3;
        const { generation } = state;
        setTimeout(() => {
            if (state.generation !== generation)
                return;
            state.error = mediaFailure(4, source ? mediaFailures[4] : "The media element has an empty src attribute.");
            mediaDispatch(element, "error");
        }, 0);
    }
    return state;
};
defineElementClass("HTMLMediaElement", [], (base) => class extends base {
    get paused() { return mediaElementState(this).paused; }
    get ended() { return mediaElementState(this).ended; }
    get seeking() { return mediaElementState(this).seeking; }
    get currentSrc() { return mediaElementState(this).url; }
    get currentTime() {
        const state = mediaElementState(this);
        const native = state.url && mh.media(this, 7);
        return native?.[0] === 1 ? native[1] : state.time;
    }
    set currentTime(value) {
        const time = Number(value);
        if (!Number.isFinite(time)) throw new TypeError("Expected a finite playback position.");
        const state = mediaLoad(this, false);
        if (!state.url) return;
        state.started = true;
        state.time = Math.max(0, time);
        state.ended = false;
        state.seeking = true;
        state.posterPoll = 0;
        mh.media(this, 4, state.time);
        state.seekQueued = true;
        mediaQueue(this, "seeking", () => { state.seekQueued = false; });
        mediaSchedule(this, state);
    }
    get duration() { return mediaElementState(this).duration; }
    get readyState() { return mediaElementState(this).ready; }
    get networkState() { return mediaElementState(this).network; }
    get error() { return mediaElementState(this).error; }
    get playbackRate() { return mediaElementState(this).rate; }
    set playbackRate(value) {
        const r = Number(value);
        const state = mediaElementState(this);
        if (!Number.isFinite(r) || r <= 0 || r > Math.min(16, state.maximumRate))
            throw domException("Unsupported playbackRate.", "NotSupportedError");
        if (state.rate !== r) {
            state.rate = r;
            if (state.url) mh.media(this, 8, r);
            mediaQueue(this, "ratechange");
        }
    }
    get defaultPlaybackRate() { return mediaElementState(this).defaultRate; }
    set defaultPlaybackRate(value) {
        const r = Number(value);
        if (!Number.isFinite(r)) throw new TypeError("Expected finite defaultPlaybackRate.");
        mediaElementState(this).defaultRate = r;
    }
    get volume() { return mediaElementState(this).volume; }
    get muted() {
        const state = mediaElementState(this);
        return state.muted ?? mh.getAttribute(this, "muted") !== null;
    }
    set muted(value) {
        const muted = !!value, changed = this.muted !== muted;
        mediaElementState(this).muted = muted;
        if (changed)
            changeMediaVolume(this);
    }
    set volume(value) {
        const volume = Number(value);
        if (!Number.isFinite(volume) || volume < 0 || volume > 1)
            throw domException("Volume is outside the interval [0, 1].", "IndexSizeError");
        const state = mediaElementState(this);
        if (state.volume === volume)
            return;
        state.volume = volume;
        changeMediaVolume(this);
    }
    play() {
        const state = mediaLoad(this, false);
        if (!state.url || state.error?.code === 4) return Promise.reject(domException("The media source is unsupported.", "NotSupportedError"));
        if (state.playing) return Promise.resolve();
        state.started = true;
        if (state.ended) mh.media(this, 4, 0);
        state.ended = false;
        if (state.paused) {
            state.paused = false;
            mh.media(this, 2);
            mediaQueue(this, "play");
        }
        mediaSchedule(this, state);
        if (state.ready >= 3) {
            state.playing = true;
            mediaQueue(this, "playing");
            return Promise.resolve();
        }
        return new Promise((resolve, reject) => state.pending.push({ resolve, reject }));
    }
    pause() {
        const state = mediaElementState(this);
        if (state.paused) return;
        state.paused = true;
        state.playing = false;
        mh.media(this, 3);
        const native = mh.media(this, 7);
        if (native?.[0] === 1) state.time = native[1];
        mediaReject(state, "AbortError", "Playback was paused.");
        mediaQueue(this, "pause");
    }
    load() { mediaLoad(this, true); }
    canPlayType(type) {
        const [mime, ...parameters] = `${type}`.split(";");
        const name = asciiLower(mime.trim());
        const match = /(?:^|;)\s*codecs\s*=\s*(?:"([^"]*)"|'([^']*)'|([^;]+))/i.exec(parameters.join(";"));
        const codecs = match ? (match[1] ?? match[2] ?? match[3]).trim() : "";
        const implied = impliedMediaCodecs[name]?.test(codecs);
        if (!mh.mediaPlays(name, implied ? "" : codecs))
            return "";
        return codecs ? "probably" : "maybe";
    }
});
for (const [k, v] of [["NETWORK_EMPTY", 0], ["NETWORK_IDLE", 1], ["NETWORK_LOADING", 2], ["NETWORK_NO_SOURCE", 3],
    ["HAVE_NOTHING", 0], ["HAVE_METADATA", 1], ["HAVE_CURRENT_DATA", 2], ["HAVE_FUTURE_DATA", 3], ["HAVE_ENOUGH_DATA", 4]]) {
    Object.defineProperty(htmlClasses.HTMLMediaElement, k, { value: v, enumerable: true });
    Object.defineProperty(htmlClasses.HTMLMediaElement.prototype, k, { value: v, enumerable: true });
}
for (const [property, attribute, kind, options] of [["src", "src", "url"], ["autoplay", "autoplay", "boolean"], ["loop", "loop", "boolean"],
    ["defaultMuted", "muted", "boolean"], ["controls", "controls", "boolean"],
    ["preload", "preload", "enumerated", { values: ["none", "metadata", "auto"], missing: "metadata", aliases: { "": "auto" } }]])
    reflect(htmlClasses.HTMLMediaElement.prototype, property, attribute, kind, options);
const reflectedMediaSource = Object.getOwnPropertyDescriptor(htmlClasses.HTMLMediaElement.prototype, "src");
Object.defineProperty(htmlClasses.HTMLMediaElement.prototype, "src", {
    ...reflectedMediaSource,
    set(value) {
        reflectedMediaSource.set.call(this, value);
        if (!this.isConnected && mediaElements.get(this)?.source)
            mediaLoad(this, false);
    },
});
defineElementClass("HTMLVideoElement", ["video"], (base) => class extends base {
    get videoWidth() { return mediaElementState(this).width; }
    get videoHeight() { return mediaElementState(this).height; }
    get webkitDecodedFrameCount() {
        const m = mh.media(this, 9);
        return m ? (m[0] | 0) : 0;
    }
    get webkitDroppedFrameCount() {
        const m = mh.media(this, 9);
        return m ? (m[1] | 0) : 0;
    }
    getVideoPlaybackQuality() {
        const m = mh.media(this, 9);
        return {
            creationTime: performance.now(),
            totalVideoFrames: m ? (m[0] | 0) : 0,
            droppedVideoFrames: m ? (m[1] | 0) : 0,
            corruptedVideoFrames: 0
        };
    }
}, htmlClasses.HTMLMediaElement);
defineElementClass("HTMLAudioElement", ["audio"], null, htmlClasses.HTMLMediaElement);
global.Audio = function Audio(source) {
    if (!new.target)
        throw new TypeError("The constructor requires 'new'.");
    const audio = document.createElement("audio");
    audio.setAttribute("preload", "auto");
    if (source !== undefined)
        audio.setAttribute("src", `${source}`);
    return audio;
};
global.Audio.prototype = htmlClasses.HTMLAudioElement.prototype;
global.Image.prototype = htmlClasses.HTMLImageElement.prototype;
const mediaInitialize = element => {
    adoptTextTracks(element);
    if (mediaControls.has(element) !== mediaControlsWanted(element))
        updateMediaControls(element);
    const rawSrc = element.getAttribute("src") || "";
    const isBlobMse = /^blob:/i.test(rawSrc);
    if (!element.isConnected && !isBlobMse) return;
    if (!isBlobMse && !element.autoplay && element.preload === "none") return;
    mediaLoad(element, false);
    if (element.autoplay && element.muted && element.paused)
        element.play().catch(() => {});
};
const mediaVisit = (node, callback) => {
    if (node.localName === "audio" || node.localName === "video") callback(node);
    if (node.querySelectorAll) Array.from(node.querySelectorAll("audio, video"), callback);
};
const mediaObserve = () => {
    mediaVisit(document, mediaInitialize);
    new MutationObserver(records => {
        for (const record of records) {
            const element = record.target.closest?.("audio, video");
            if (element) {
                mediaInitialize(element);
            }
            for (const node of record.addedNodes) mediaVisit(node, mediaInitialize);
            for (const node of record.removedNodes) mediaVisit(node, removed => {
                const state = mediaElements.get(removed);
                if (!removed.isConnected && mediaControls.has(removed))
                    updateMediaControls(removed);
                if (removed.isConnected || !state?.url) return;
                mediaStop(removed, state);
                detachMediaSource?.(removed);
                mediaReject(state, "AbortError", "The media element was removed.");
                state.source = state.url = "";
                state.paused = true;
                state.playing = false;
            });
        }
    }).observe(document, { childList: true, subtree: true, attributeFilter: ["src", "type", "autoplay", "preload", "controls"] });
};
)js"
#include "script/track_owner.inc"
#include "script/media_controls_prelude.inc"
R"js(defineElementClass("HTMLSourceElement", ["source"]);
for (const [property, attribute, kind] of [["src", "src", "url"], ["srcset"], ["sizes"], ["type"], ["media"], ["width", "width", "unsigned"], ["height", "height", "unsigned"]])
    reflect(htmlClasses.HTMLSourceElement.prototype, property, attribute, kind);
)js"
#include "script/image_data_prelude.inc"
#include "script/canvas_prelude.inc"
R"js(const htmlChildrenWithNames = (parent, names) =>
    elementChildren(parent).filter(child => mh.isHtml(child) && names.includes(child.localName));
const tableSections = ["thead", "tbody", "tfoot"];
const tableRows = table => {
    const header = [], body = [], footer = [];
    for (const child of elementChildren(table)) {
        if (!mh.isHtml(child)) continue;
        const name = child.localName;
        if (name === "tr") body.push(child);
        if (tableSections.includes(name)) {
            const target = name === "thead" ? header : name === "tfoot" ? footer : body;
            for (const row of htmlChildrenWithNames(child, ["tr"])) target.push(row);
        }
    }
    return header.concat(body, footer);
};
const tableIndex = (index, length, insertion) => {
    index = index >> 0;
    if (index < -1 || index > length || (!insertion && index === length))
        throw domException("The index is outside the collection.", "IndexSizeError");
    return index === -1 ? length - (insertion ? 0 : 1) : index;
};
const tableInsert = (parent, tag, reference = null) => {
    const node = parent.ownerDocument.createElementNS("http://www.w3.org/1999/xhtml", tag);
    parent.insertBefore(node, reference);
    return node;
};
const insertRowOrCell = (parent, tag, members, index) => tableInsert(parent, tag, members[tableIndex(index, members.length, true)] || null);
const deleteRowOrCell = (members, index, argumentCount) => {
    if (!argumentCount)
        throw new TypeError("An index is required.");
    const child = members[tableIndex(index, members.length, false)];
    if (child) child.remove();
};
const memberOfTable = (table, name) => htmlChildrenWithNames(table, [name])[0] || null;
const replaceTablePart = (table, node, name) => {
    if (node === undefined) node = null;
    const expected = name === "caption" ? htmlClasses.HTMLTableCaptionElement : htmlClasses.HTMLTableSectionElement;
    if (node !== null && !(node instanceof expected)) throw new TypeError("Invalid table element.");
    if (node !== null && node.localName !== name)
        throw domException("The element is not a " + name + ".", "HierarchyRequestError");
    const old = memberOfTable(table, name);
    if (old) old.remove();
    if (!node) return;
    if (name === "caption") table.prepend(node);
    else if (name === "tfoot") table.append(node);
    else {
        const reference = elementChildren(table).find(child => !mh.isHtml(child) || !["caption", "colgroup"].includes(child.localName));
        table.insertBefore(node, reference || null);
    }
};
defineElementClass("HTMLTableElement", ["table"], (base) => class extends base {
    get rows() { return sameNodeCollection(this, "tableRows", () => tableRows(this), true); }
    get tBodies() { return sameNodeCollection(this, "tableBodies", () => htmlChildrenWithNames(this, ["tbody"]), true); }
    get tHead() { return memberOfTable(this, "thead"); }
    set tHead(node) { replaceTablePart(this, node, "thead"); }
    get tFoot() { return memberOfTable(this, "tfoot"); }
    set tFoot(node) { replaceTablePart(this, node, "tfoot"); }
    get caption() { return memberOfTable(this, "caption"); }
    set caption(node) { replaceTablePart(this, node, "caption"); }
    createCaption() { return this.caption || tableInsert(this, "caption", this.firstChild); }
    deleteCaption() { this.caption?.remove(); }
    createTHead() {
        if (this.tHead) return this.tHead;
        const head = this.ownerDocument.createElementNS("http://www.w3.org/1999/xhtml", "thead");
        this.tHead = head;
        return head;
    }
    deleteTHead() { this.tHead?.remove(); }
    createTFoot() { return this.tFoot || tableInsert(this, "tfoot"); }
    deleteTFoot() { this.tFoot?.remove(); }
    createTBody() {
        const bodies = this.tBodies;
        return tableInsert(this, "tbody", bodies.length ? bodies[bodies.length - 1].nextSibling : null);
    }
    insertRow(index = -1) {
        const rows = this.rows;
        index = tableIndex(index, rows.length, true);
        if (!rows.length) return tableInsert(this.tBodies[this.tBodies.length - 1] || this.createTBody(), "tr");
        if (index === rows.length) return tableInsert(rows[index - 1].parentNode, "tr");
        return tableInsert(rows[index].parentNode, "tr", rows[index]);
    }
    deleteRow(index) { deleteRowOrCell(this.rows, index, arguments.length); }
});
defineElementClass("HTMLTableRowElement", ["tr"], (base) => class extends base {
    get cells() { return sameNodeCollection(this, "tableCells", () => htmlChildrenWithNames(this, ["td", "th"]), true); }
    get rowIndex() {
        let table = this.parentElement;
        if (table && mh.isHtml(table) && tableSections.includes(table.localName)) table = table.parentElement;
        return table instanceof htmlClasses.HTMLTableElement ? Array.prototype.indexOf.call(table.rows, this) : -1;
    }
    get sectionRowIndex() {
        const section = this.parentElement;
        if (!(section instanceof htmlClasses.HTMLTableSectionElement) && !(section instanceof htmlClasses.HTMLTableElement)) return -1;
        return Array.prototype.indexOf.call(section.rows, this);
    }
    insertCell(index = -1) { return insertRowOrCell(this, "td", this.cells, index); }
    deleteCell(index) { deleteRowOrCell(this.cells, index, arguments.length); }
});
defineElementClass("HTMLTableSectionElement", ["tbody", "thead", "tfoot"], (base) => class extends base {
    get rows() { return sameNodeCollection(this, "sectionRows", () => htmlChildrenWithNames(this, ["tr"]), true); }
    insertRow(index = -1) { return insertRowOrCell(this, "tr", this.rows, index); }
    deleteRow(index) { deleteRowOrCell(this.rows, index, arguments.length); }
});
defineElementClass("HTMLTableCellElement", ["td", "th"], (base) => class extends base {
    get cellIndex() {
        const row = this.parentElement;
        return row instanceof htmlClasses.HTMLTableRowElement ? Array.prototype.indexOf.call(row.cells, this) : -1;
    }
});
const toggleTasks = new WeakMap();
const queueToggle = (element, oldState, newState, source = null) => {
    const pending = toggleTasks.get(element);
    if (pending) {
        clearTimeout(pending.timer);
        oldState = pending.oldState;
    }
    const timer = setTimeout(() => {
        toggleTasks.delete(element);
        dispatch(element, trustEvent(new ToggleEvent("toggle", { oldState, newState, source })));
    }, 0);
    toggleTasks.set(element, { oldState, timer });
};
const summaryDetails = element => {
    const isSummary = child => mh.localName(child) === "summary";
    if (mh.localName(element) === "details")
        return isOpen(element) || children(element).some(isSummary) ? null : element;
    const details = isSummary(element) ? mh.parent(element) : null;
    return details && mh.localName(details) === "details" && children(details).find(isSummary) === element ? details : null;
};
const setDetailsOpen = (details, open) => {
    if (open)
        setAttribute(details, "open", "");
    else
        removeAttribute(details, "open");
};
const repeatedDetails = details => {
    const name = mh.getAttribute(details, "name");
    if (!name || !isOpen(details))
        return [];
    return mh.queryAll(mh.composedRoot(details, false), "details[open][name]")
        .filter(other => other !== details && mh.getAttribute(other, "name") === name);
};
const closeRepeatedDetails = details => {
    if (repeatedDetails(details).length)
        setDetailsOpen(details, false);
};
let groupsDetails = false;
const settleParsedDetails = () => {
    const parsed = mh.parsedDetails();
    for (const details of parsed) {
        if (details.open && !toggleTasks.has(details))
            queueToggle(details, "closed", "open");
    }
    closeGroupedDetails(parsed.filter(details => details.hasAttribute("name")));
};
const settleDetails = (added) => {
    settleParsedDetails();
    const inserted = [];
    for (const root of added) {
        if (root.localName === "details" && root.hasAttribute("name"))
            inserted.push(root);
        if (root.nodeType === 1)
            inserted.push(...root.querySelectorAll("details[name]"));
    }
    closeGroupedDetails(inserted);
};
const closeGroupedDetails = (inserted) => {
    if (!inserted.length)
        return;
    groupDetails();
    const following = new Set(inserted);
    for (const details of inserted) {
        following.delete(details);
        if (repeatedDetails(details).some(other => !following.has(other)))
            setDetailsOpen(details, false);
    }
};
const groupDetails = () => {
    if (!groupsDetails)
        mh.mutationFlag(mutationFlags.details, groupsDetails = true);
};
const detailsToggled = (details, open) => {
    queueToggle(details, open ? "closed" : "open", open ? "open" : "closed");
    for (const other of repeatedDetails(details))
        setDetailsOpen(other, false);
};
defineElementClass("HTMLDetailsElement", ["details"]);
mh.parsedDetails(settleParsedDetails);
reflect(htmlClasses.HTMLDetailsElement.prototype, "open", "open", "boolean");
reflect(htmlClasses.HTMLDetailsElement.prototype, "name");
const modalDialogs = [];
const openPopovers = new Map();
const popoverTargets = new WeakMap();
const topLayerOccupied = () => modalDialogs.length > 0 || openPopovers.size > 0 || fullscreenElements.length > 0;
const noteTopLayer = () => mh.mutationFlag(mutationFlags.dialogs, topLayerOccupied());
const flatParent = (node) => mh.assignedSlot(node) || mh.parent(node) || mh.shadowHost(node);
const dialogInert = (node) => {
    const modal = modalDialogs[modalDialogs.length - 1];
    for (let current = node; current; current = flatParent(current)) {
        if (mh.nodeType(current) === 1 && mh.getAttribute(current, "inert") !== null)
            return true;
        if (current === modal)
            return false;
    }
    return !!modal;
};
const forgetModal = (dialog) => {
    const index = modalDialogs.indexOf(dialog);
    if (index < 0)
        return;
    modalDialogs.splice(index, 1);
    noteTopLayer();
    mh.setModal(dialog, false);
    delete state(dialog).dialogPrevious;
};
const focusableKind = element => {
    if (!Number.isNaN(parseInteger(mh.getAttribute(element, "tabindex"))))
        return true;
    if (mh.isHtml(element)) {
        switch (mh.localName(element)) {
        case "a": case "area":
            return mh.getAttribute(element, "href") !== null;
        case "input":
            return formControlType(element, "input") !== "hidden";
        case "button": case "select": case "textarea": case "iframe": case "frame": case "dialog":
            return true;
        case "summary":
            return summaryDetails(element) !== null;
        case "audio": case "video":
            if (mh.getAttribute(element, "controls") !== null)
                return true;
        }
        return /^(true|plaintext-only|)$/i.test(mh.getAttribute(element, "contenteditable") ?? "false");
    }
    return element.localName === "a" && (element.hasAttribute("href") || element.hasAttributeNS("http://www.w3.org/1999/xlink", "href"));
};
const isShown = (element, checksVisibility, checksOpacity) => {
    if (nodeDocument(element) !== document || !isInDocument(element) || mh.computedStyle(element, "display") === "contents")
        return false;
    if (checksVisibility && mh.computedStyle(element, "visibility") !== "visible")
        return false;
    for (let current = element; current && mh.nodeType(current) !== 9; current = flatParent(current)) {
        if (mh.nodeType(current) !== 1)
            continue;
        if (mh.computedStyle(current, "display") === "none" || (current !== element && mh.computedStyle(current, "content-visibility") === "hidden"))
            return false;
        if (checksOpacity && mh.computedStyle(current, "opacity") === "0")
            return false;
    }
    return true;
};
const focusable = element => {
    if (dialogInert(element) || mh.controlDisabled(element) || !focusableKind(element))
        return false;
    if (controlTag(element) === "area")
        return true;
    return isShown(element, true, false);
};
const focusTarget = element => {
    const root = mh.shadowRoot(element);
    if (!root || !rootState(root).delegatesFocus)
        return focusable(element) ? element : null;
    if (dialogInert(element) || (activeElement && !frameFocused && withinShadow(activeElement, root)))
        return null;
    const candidates = [];
    const collect = parent => {
        for (const child of parent.children) {
            const inner = mh.shadowRoot(child);
            const target = inner && rootState(inner).delegatesFocus ? focusTarget(child) : focusable(child) ? child : null;
            if (target)
                candidates.push([child, target]);
            collect(child);
        }
    };
    collect(root);
    const chosen = candidates.find(([child]) => child.hasAttribute("autofocus")) ?? candidates[0];
    return chosen ? chosen[1] : null;
};
const dialogFocusable = (element) => isInDocument(element) && mh.localName(element) !== "dialog" && focusable(element);
const dialogCandidates = (dialog) => Array.from(shadowIncludingElements(dialog)).filter(element => element !== dialog && dialogFocusable(element));
const hasAutofocus = element => mh.getAttribute(element, "autofocus") !== null;
const focusDialog = (dialog) => {
    const candidates = dialogCandidates(dialog);
    const target = hasAutofocus(dialog) ? dialog : candidates.find(hasAutofocus) || candidates[0] || dialog;
    focusElement(target);
};
const announceToggle = (element, opens, source = null) => dispatch(element, trustEvent(new ToggleEvent("beforetoggle", {
    cancelable: opens, oldState: opens ? "closed" : "open", newState: opens ? "open" : "closed", source,
})));
const isOpen = element => mh.getAttribute(element, "open") !== null;
const openDialog = (dialog, modal) => {
    if (isOpen(dialog)) {
        if (modalDialogs.includes(dialog) !== modal)
            throw domException("Dialog is already open in a different mode.", "InvalidStateError");
        return;
    }
    if (modal && !isInDocument(dialog))
        throw domException("Dialog is not connected.", "InvalidStateError");
    if (modal && openPopovers.has(dialog))
        throw domException("Dialog is already open as a popover.", "InvalidStateError");
    if (!announceToggle(dialog, true) || isOpen(dialog) || (modal && (!isInDocument(dialog) || openPopovers.has(dialog))))
        return;
    queueToggle(dialog, "closed", "open");
    setAttribute(dialog, "open", "");
    if (modal) {
        modalDialogs.push(dialog);
        noteTopLayer();
        mh.setModal(dialog, true);
    }
    state(dialog).dialogPrevious = activeElement;
    hidePopoversAbove(enclosingPopover(flatParent(dialog), dismissiblePopovers()), false, true);
    if (isOpen(dialog))
        focusDialog(dialog);
};
const popoverKind = value => {
    if (value === null)
        return null;
    const kind = asciiLower(value);
    return kind === "" || kind === "auto" ? "auto" : kind === "hint" ? "hint" : "manual";
};
const popoverMode = element => mh.isHtml(element) ? popoverKind(mh.getAttribute(element, "popover")) : null;
const dismissiblePopovers = kind => Array.from(openPopovers).filter(([, shown]) => kind ? shown.mode === kind : shown.mode !== "manual").map(([popover]) => popover);
const popoverShowable = (element, throws) => {
    const refuse = (message, name) => {
        if (throws)
            throw domException(message, name);
        return false;
    };
    if (popoverMode(element) === null)
        return refuse("The element is not a popover.", "NotSupportedError");
    if (openPopovers.has(element))
        return false;
    if (!element.isConnected || element.ownerDocument !== document)
        return refuse("The popover is not connected.", "InvalidStateError");
    if (modalDialogs.includes(element))
        return refuse("The dialog is already open as modal.", "InvalidStateError");
    if (fullscreenElements.includes(element))
        return refuse("The element is shown in fullscreen.", "InvalidStateError");
    return true;
};
const popoverInvoker = element => {
    if (mh.getAttribute(element, "popovertarget") === null)
        return null;
    if (!/^(button|input)$/.test(element.localName) || mh.controlDisabled(element)
        || (element.localName === "input" && !["button", "submit", "reset", "image"].includes(element.type)))
        return null;
    const chosen = popoverTargets.get(element)?.deref();
    const target = chosen ? chosen.getRootNode({ composed: true }) === element.getRootNode({ composed: true }) ? chosen : null
        : element.getRootNode().getElementById?.(mh.getAttribute(element, "popovertarget"));
    return target && popoverMode(target) !== null ? target : null;
};
const enclosingPopover = (node, list) => {
    for (let current = node; current; current = flatParent(current)) {
        if (list.includes(current))
            return current;
    }
    return null;
};
const laterPopover = (list, first, second) => list.indexOf(first) > list.indexOf(second) ? first : second;
const pressedPopover = node => {
    const list = dismissiblePopovers();
    let invoked = null;
    for (let current = node; current && !invoked; current = flatParent(current)) {
        const target = current.nodeType === 1 ? popoverInvoker(current) : null;
        if (list.includes(target))
            invoked = target;
    }
    return laterPopover(list, enclosingPopover(node, list), invoked);
};
const hidePopoversAbove = (boundary, restoresFocus, notifies, kind) => {
    for (;;) {
        const list = dismissiblePopovers(kind);
        const last = list[list.length - 1];
        if (!last || last === boundary || (boundary && !list.includes(boundary)))
            return;
        hidePopover(last, restoresFocus, notifies);
    }
};
const hidePopover = (popover, restoresFocus, notifies, source = null) => {
    const shown = openPopovers.get(popover);
    if (!shown || shown.hiding)
        return;
    source = source && retarget(source, popover);
    shown.hiding = notifies;
    if (shown.mode !== "manual") {
        const list = dismissiblePopovers();
        for (const above of list.slice(list.indexOf(popover) + 1).reverse()) {
            if (openPopovers.get(above)?.ancestor === popover || shown.mode === openPopovers.get(above)?.mode)
                hidePopover(above, restoresFocus, notifies);
        }
    }
    if (notifies) {
        announceToggle(popover, false, source);
        if (openPopovers.get(popover) !== shown)
            return;
    }
    openPopovers.delete(popover);
    mh.setPopover(popover, false);
    noteTopLayer();
    if (notifies)
        queueToggle(popover, "open", "closed", source);
    const previous = shown.previousFocus;
    if (restoresFocus && previous && isInDocument(previous)) {
        let focused = activeElement;
        while (focused && focused !== popover)
            focused = flatParent(focused);
        if (focused === popover)
            focusElement(previous);
    }
};
const showPopover = (popover, throws, source = null) => {
    if (!popoverShowable(popover, throws))
        return;
    const mode = popoverMode(popover);
    if (mode !== "manual" && Array.from(openPopovers.values()).some(shown => shown.hiding && shown.mode !== "manual")) {
        if (throws)
            throw domException("Another popover is being hidden.", "InvalidStateError");
        return;
    }
    const announcedSource = source && retarget(source, popover);
    if (!announceToggle(popover, true, announcedSource))
        return;
    if (!popoverShowable(popover, throws))
        return;
    let ancestor = null, restoresFocus = false, shownMode = mode;
    if (mode !== "manual") {
        const list = dismissiblePopovers();
        ancestor = laterPopover(list, enclosingPopover(flatParent(popover), list), enclosingPopover(source, list));
        if (openPopovers.get(ancestor)?.mode === "hint")
            shownMode = "hint";
        if (shownMode === "auto") {
            hidePopoversAbove(null, false, true, "hint");
            hidePopoversAbove(ancestor, false, true, "auto");
        } else {
            hidePopoversAbove(openPopovers.get(ancestor)?.mode === "hint" ? ancestor : null, false, true, "hint");
        }
        if (popoverMode(popover) !== mode) {
            if (throws)
                throw domException("The popover changed while it was being shown.", "InvalidStateError");
            return;
        }
        if (!popoverShowable(popover, throws))
            return;
        restoresFocus = !dismissiblePopovers().length;
    }
    const previousFocus = activeElement;
    openPopovers.set(popover, { mode: shownMode, ancestor, previousFocus: null, hiding: false });
    noteTopLayer();
    mh.setPopover(popover, true);
    const target = hasAutofocus(popover) ? popover : dialogCandidates(popover).find(hasAutofocus);
    if (target)
        focusElement(target);
    else if (popover.localName === "dialog")
        focusDialog(popover);
    if (openPopovers.has(popover)) {
        if (restoresFocus)
            openPopovers.get(popover).previousFocus = previousFocus;
        queueToggle(popover, "closed", "open", announcedSource);
    }
};
const popoverAttributeChanged = (popover, previous) => {
    if (openPopovers.has(popover) && popoverKind(previous) !== popoverMode(popover))
        hidePopover(popover, true, true);
};
const popoverAction = element => {
    const action = asciiLower(mh.getAttribute(element, "popovertargetaction") ?? "");
    return action === "show" || action === "hide" ? action : "toggle";
};
const activatePopoverTarget = (invoker, pressed) => {
    const popover = popoverInvoker(invoker);
    if (popover !== invoker && enclosingPopover(pressed, [popover]) && enclosingPopover(popover, [invoker]))
        return;
    const action = popoverAction(invoker);
    if (openPopovers.has(popover)) {
        if (action !== "show")
            hidePopover(popover, true, true, invoker);
    } else if (action !== "hide") {
        showPopover(popover, false, invoker);
    }
};
const popoverSource = options => {
    const source = options?.source;
    if (source !== undefined && !(source instanceof HTMLElement))
        throw new TypeError("The popover source must be an HTML element.");
    return source ?? null;
};
method(HTMLElement.prototype, "showPopover", function (options) { showPopover(this, true, popoverSource(options)); });
method(HTMLElement.prototype, "hidePopover", function () {
    if (popoverMode(this) === null)
        throw domException("The element is not a popover.", "NotSupportedError");
    hidePopover(this, true, true);
});
method(HTMLElement.prototype, "togglePopover", function (options) {
    const force = typeof options === "object" ? options?.force : options;
    if (popoverMode(this) === null)
        throw domException("The element is not a popover.", "NotSupportedError");
    if (openPopovers.has(this) && !force)
        this.hidePopover();
    else if (!openPopovers.has(this) && (force === undefined || force))
        showPopover(this, true, popoverSource(typeof options === "object" ? options : null));
    else if (!this.isConnected)
        throw domException("The popover is not connected.", "InvalidStateError");
    return openPopovers.has(this);
});
getter(HTMLElement.prototype, "popover", function () { return popoverMode(this); }, function (value) {
    if (value === null || value === undefined)
        removeAttribute(this, "popover");
    else
        setAttribute(this, "popover", String(value));
});
for (const name of ["HTMLButtonElement", "HTMLInputElement"]) {
    const { prototype } = htmlClasses[name];
    getter(prototype, "popoverTargetElement", function () {
        const chosen = popoverTargets.get(this)?.deref();
        if (chosen)
            return chosen.getRootNode({ composed: true }) === this.getRootNode({ composed: true }) ? chosen : null;
        const identifier = mh.getAttribute(this, "popovertarget");
        return identifier === null ? null : this.getRootNode().getElementById?.(identifier) ?? null;
    }, function (value) {
        if (value === null || value === undefined) {
            removeAttribute(this, "popovertarget");
            popoverTargets.delete(this);
            return;
        }
        if (!(value instanceof Element))
            throw new TypeError("The popover target must be an element.");
        setAttribute(this, "popovertarget", "");
        popoverTargets.set(this, new WeakRef(value));
    });
    getter(prototype, "popoverTargetAction", function () { return popoverAction(this); }, function (value) {
        setAttribute(this, "popovertargetaction", String(value));
    });
}
const closeDialog = (dialog, value) => {
    if (!isOpen(dialog))
        return;
    announceToggle(dialog, false);
    if (!isOpen(dialog))
        return;
    if (value !== undefined)
        state(dialog).dialogReturnValue = String(value);
    queueToggle(dialog, "open", "closed");
    const previous = state(dialog).dialogPrevious;
    const wasModal = modalDialogs.includes(dialog);
    const top = modalDialogs[modalDialogs.length - 1] === dialog;
    removeAttribute(dialog, "open");
    if ((!wasModal || top) && previous && isInDocument(previous) && !dialogInert(previous))
        focusElement(previous);
    else if (top && modalDialogs.length)
        focusDialog(modalDialogs[modalDialogs.length - 1]);
    else if (activeElement && (dialog === activeElement || mh.contains(dialog, activeElement)))
        blurElement(activeElement);
    delete state(dialog).dialogPrevious;
    setTimeout(() => dispatch(dialog, trustEvent(new Event("close"))), 0);
};
const requestDialogClose = (dialog, value) => {
    if (isOpen(dialog) && dispatch(dialog, trustEvent(new Event("cancel", { cancelable: true }))))
        closeDialog(dialog, value);
};
defineElementClass("HTMLDialogElement", ["dialog"], (base) => class extends base {
    get returnValue() { return state(this).dialogReturnValue ?? ""; }
    set returnValue(value) { state(this).dialogReturnValue = String(value); }
    show() { openDialog(tagBrand(this, "dialog"), false); }
    showModal() { openDialog(tagBrand(this, "dialog"), true); }
    close(value) { closeDialog(tagBrand(this, "dialog"), value); }
    requestClose(value) {
        requestDialogClose(tagBrand(this, "dialog"), value);
    }
});
reflect(htmlClasses.HTMLDialogElement.prototype, "open", "open", "boolean");
for (const [name, tags] of [["HTMLHtmlElement", ["html"]], ["HTMLHeadElement", ["head"]], ["HTMLTitleElement", ["title"]], ["HTMLBaseElement", ["base"]], ["HTMLDivElement", ["div"]], ["HTMLSpanElement", ["span"]], ["HTMLParagraphElement", ["p"]], ["HTMLHeadingElement", ["h1", "h2", "h3", "h4", "h5", "h6"]], ["HTMLUListElement", ["ul"]], ["HTMLOListElement", ["ol"]], ["HTMLLIElement", ["li"]], ["HTMLDListElement", ["dl"]], ["HTMLPreElement", ["pre", "listing", "xmp"]], ["HTMLQuoteElement", ["blockquote", "q"]], ["HTMLHRElement", ["hr"]], ["HTMLBRElement", ["br"]], ["HTMLPictureElement", ["picture"]], ["HTMLLegendElement", ["legend"]], ["HTMLOutputElement", ["output"]], ["HTMLProgressElement", ["progress"]], ["HTMLMeterElement", ["meter"]], ["HTMLDataListElement", ["datalist"]], ["HTMLOptGroupElement", ["optgroup"]], ["HTMLTimeElement", ["time"]], ["HTMLDataElement", ["data"]], ["HTMLEmbedElement", ["embed"]], ["HTMLObjectElement", ["object"]], ["HTMLMapElement", ["map"]], ["HTMLModElement", ["ins", "del"]], ["HTMLTableCaptionElement", ["caption"]], ["HTMLTableColElement", ["col", "colgroup"]], ["HTMLMenuElement", ["menu"]], ["HTMLUnknownElement", []]]) {
    if (!htmlClasses[name])
        defineElementClass(name, tags);
}
defineTokenList(htmlClasses.HTMLOutputElement.prototype, "htmlFor", "for");
defineElementClass("HTMLSlotElement", ["slot"], (base) => class extends base {
    assign(...nodes) {
        if (!(this instanceof htmlClasses.HTMLSlotElement) || nodes.some(node => !(node instanceof Element) && !(node instanceof Text)))
            throw new TypeError("Slot assignment requires Element or Text nodes.");
        const roots = rootsForSlotChanges(this);
        const unique = Array.from(new Set(nodes));
        for (const node of unique) {
            const previous = mh.manualSlot(node);
            if (previous && previous !== this)
                roots.push(...rootsForSlotChanges(previous));
        }
        mh.assignSlotNodes(this, ...unique);
        updateSlots(roots);
    }
    assignedNodes(options) {
        const nodes = mh.assignedNodes(this);
        if (!options || !options.flatten || !(this.getRootNode() instanceof ShadowRoot))
            return nodes;
        const candidates = nodes.length ? nodes : children(this).filter((node) => node.nodeType === 1 || node.nodeType === 3);
        return candidates.flatMap((node) => node instanceof htmlClasses.HTMLSlotElement && node.getRootNode() instanceof ShadowRoot ? node.assignedNodes({ flatten: true }) : [node]);
    }
    assignedElements(options) { return this.assignedNodes(options).filter((node) => node.nodeType === 1); }
});
reflect(htmlClasses.HTMLSlotElement.prototype, "name");
defineElementClass("HTMLBodyElement", ["body"]);
defineElementClass("HTMLParamElement", ["param"]);
defineElementClass("HTMLFontElement", ["font"]);
defineElementClass("HTMLDirectoryElement", ["dir"]);
const outputDefaults = new WeakMap();
Object.defineProperties(htmlClasses.HTMLOutputElement.prototype, Object.getOwnPropertyDescriptors({
    get type() { return "output"; },
    get form() { return formOwner(this); },
    get defaultValue() { return outputDefaults.get(this) ?? mh.getText(this); },
    set defaultValue(value) {
        value = `${value}`;
        if (outputDefaults.has(this))
            outputDefaults.set(this, value);
        else
            this.textContent = value;
    },
    get value() { return mh.getText(this); },
    set value(value) {
        value = `${value}`;
        outputDefaults.set(this, this.defaultValue);
        this.textContent = value;
    },
}));
const progressMaximum = element => {
    const maximum = parseDecimal(mh.getAttribute(element, "max"));
    return maximum > 0 ? maximum : 1;
};
Object.defineProperties(htmlClasses.HTMLProgressElement.prototype, Object.getOwnPropertyDescriptors({
    get value() {
        const value = parseDecimal(mh.getAttribute(this, "value"));
        return value > 0 ? Math.min(value, progressMaximum(this)) : 0;
    },
    set value(value) { setAttribute(this, "value", `${finiteNumber(value)}`); },
    get max() { return progressMaximum(this); },
    set max(value) {
        value = finiteNumber(value);
        if (value > 0)
            setAttribute(this, "max", `${value}`);
    },
    get position() { return mh.getAttribute(this, "value") === null ? -1 : this.value / progressMaximum(this); },
}));
const meterState = element => {
    const read = (name, fallback) => {
        const value = parseDecimal(mh.getAttribute(element, name));
        return Number.isNaN(value) ? fallback : value;
    };
    const clamp = (value, low, high) => Math.min(high, Math.max(low, value));
    const min = read("min", 0), max = Math.max(min, read("max", 1));
    const low = clamp(read("low", min), min, max), high = clamp(read("high", max), low, max);
    return { min, max, low, high, value: clamp(read("value", 0), min, max), optimum: clamp(read("optimum", min + (max - min) / 2), min, max) };
};
for (const name of ["value", "min", "max", "low", "high", "optimum"])
    getter(htmlClasses.HTMLMeterElement.prototype, name, function () { return meterState(this)[name]; },
        function (value) { setAttribute(this, name, `${finiteNumber(value)}`); });
for (const name of ["Meter", "Output", "Progress"])
    mixin(htmlClasses[`HTML${name}Element`].prototype, labelable);
for (const name of ["Object", "Output"])
    mixin(htmlClasses[`HTML${name}Element`].prototype, constraintValidation);
getter(htmlClasses.HTMLObjectElement.prototype, "form", function () { return formOwner(this); });
getter(htmlClasses.HTMLLegendElement.prototype, "form", function () {
    const parent = mh.parent(this);
    return parent && controlTag(parent) === "fieldset" ? formOwner(parent) : null;
});
getter(htmlClasses.HTMLDataListElement.prototype, "options", function () { return sameNodeCollection(this, "options", () => mh.queryAll(this, "option"), true); });
getter(htmlClasses.HTMLMapElement.prototype, "areas", function () { return sameNodeCollection(this, "areas", () => mh.queryAll(this, "area"), true); });
getter(htmlClasses.HTMLTitleElement.prototype, "text", function () { return mh.getText(this); }, function (value) { this.textContent = value; });
getter(htmlClasses.HTMLBaseElement.prototype, "href", function () {
    const value = mh.getAttribute(this, "href") ?? "";
    return urlParts(value, this.ownerDocument.URL)?.[0] ?? value;
}, function (value) { setAttribute(this, "href", usvString(value)); });
const reflections = {
    Anchor: { string: "charset coords name ping rev shape" },
    Area: { string: "alt coords ping shape", boolean: "noHref" },
    BR: { string: "clear" },
    Base: { string: "target" },
    Body: { legacyString: "text link vLink aLink bgColor", string: "background" },
    DList: { boolean: "compact" },
    Data: { string: "value" },
    Directory: { boolean: "compact" },
    Div: { string: "align" },
    Embed: { string: "align height name type width", url: "src" },
    Font: { legacyString: "color", string: "face size" },
    HR: { string: "align color size width", boolean: "noShade" },
    Heading: { string: "align" },
    Html: { string: "version" },
    IFrame: { string: "align frameBorder scrolling", url: "longDesc", boolean: "allowFullscreen", legacyString: "marginHeight marginWidth" },
    Image: { string: "align name", url: "longDesc lowsrc", unsigned: "hspace vspace", legacyString: "border" },
    LI: { string: "type", long: "value" },
    Legend: { string: "align" },
    Link: { string: "charset hreflang rev target" },
    Map: { string: "name" },
    Menu: { boolean: "compact" },
    Mod: { string: "dateTime", url: "cite" },
    OList: { string: "type", boolean: "compact reversed" },
    Object: { string: "align archive code codeType height name standby type useMap width", url: "codeBase data", boolean: "declare", unsigned: "hspace vspace", legacyString: "border" },
    OptGroup: { string: "label", boolean: "disabled" },
    Output: { string: "name" },
    Paragraph: { string: "align" },
    Param: { string: "name type value valueType" },
    Pre: { long: "width" },
    Quote: { url: "cite" },
    Table: { string: "align border frame rules summary width", legacyString: "bgColor cellPadding cellSpacing" },
    TableCaption: { string: "align" },
    TableCell: { string: "abbr align axis ch:char chOff:charoff headers height vAlign width", legacyString: "bgColor", boolean: "noWrap" },
    TableCol: { string: "align ch:char chOff:charoff vAlign width" },
    TableRow: { string: "align ch:char chOff:charoff vAlign", legacyString: "bgColor" },
    TableSection: { string: "align ch:char chOff:charoff vAlign" },
    Time: { string: "dateTime" },
    UList: { string: "type", boolean: "compact" },
    Video: { unsigned: "width height", url: "poster", boolean: "playsInline" },
};
for (const [name, kinds] of Object.entries(reflections))
    reflectAll(htmlClasses[`HTML${name}Element`].prototype, kinds);
reflect(htmlClasses.HTMLOListElement.prototype, "start", "start", "long", { fallback: 1 });
reflect(htmlClasses.HTMLTableColElement.prototype, "span", "span", "clamped", { fallback: 1, minimum: 1, maximum: 1000 });
reflect(htmlClasses.HTMLTableCellElement.prototype, "colSpan", "colspan", "clamped", { fallback: 1, minimum: 1, maximum: 1000 });
reflect(htmlClasses.HTMLTableCellElement.prototype, "rowSpan", "rowspan", "clamped", { fallback: 1, minimum: 0, maximum: 65534 });
reflect(htmlClasses.HTMLTableCellElement.prototype, "scope", "scope", "enumerated", { values: ["row", "col", "rowgroup", "colgroup"] });
reflect(htmlClasses.HTMLImageElement.prototype, "decoding", "decoding", "enumerated", { values: ["sync", "async", "auto"], missing: "auto" });
reflect(htmlClasses.HTMLLinkElement.prototype, "as", "as", "enumerated", { values: ["fetch", "audio", "document", "embed", "font", "image", "manifest",
    "object", "report", "script", "sharedworker", "style", "track", "video", "worker", "xslt"] });
for (const name of ["Image", "IFrame"])
    reflect(htmlClasses[`HTML${name}Element`].prototype, "loading", "loading", "enumerated", { values: ["lazy", "eager"], missing: "eager" });
for (const name of ["Image", "Link", "Media", "Script"])
    reflect(htmlClasses[`HTML${name}Element`].prototype, "crossOrigin", "crossorigin", "enumerated",
        { values: ["anonymous", "use-credentials"], missing: null, invalid: "anonymous" });
for (const name of ["Anchor", "Area", "IFrame", "Image", "Link", "Script"])
    reflect(htmlClasses[`HTML${name}Element`].prototype, "referrerPolicy", "referrerpolicy", "enumerated", { values: ["", "no-referrer", "no-referrer-when-downgrade",
        "same-origin", "origin", "strict-origin", "origin-when-cross-origin", "strict-origin-when-cross-origin", "unsafe-url"] });
global.HTMLElement = HTMLElement;
global.SVGElement = SVGElement;
global.SVGGraphicsElement = SVGGraphicsElement;
global.SVGSVGElement = SVGSVGElement;

const knownHtmlTags = new Set(["a", "abbr", "address", "area", "article", "aside", "audio", "b", "base", "bdi", "bdo", "blockquote", "body", "br", "button", "canvas", "caption", "cite", "code", "col", "colgroup", "data", "datalist", "dd", "del", "details", "dfn", "dialog", "div", "dl", "dt", "em", "embed", "fieldset", "figcaption", "figure", "footer", "form", "h1", "h2", "h3", "h4", "h5", "h6", "head", "header", "hgroup", "hr", "html", "i", "iframe", "img", "input", "ins", "kbd", "label", "legend", "li", "link", "main", "map", "mark", "menu", "meta", "meter", "nav", "noscript", "object", "ol", "optgroup", "option", "output", "p", "picture", "pre", "progress", "q", "rp", "rt", "ruby", "s", "samp", "script", "search", "section", "select", "slot", "small", "source", "span", "strong", "style", "sub", "summary", "sup", "table", "tbody", "td", "template", "textarea", "tfoot", "th", "thead", "time", "title", "tr", "track", "u", "ul", "var", "video", "wbr", "acronym", "basefont", "noembed", "noframes", "plaintext", "rb", "rtc", "center", "font", "nobr", "marquee", "tt", "big", "strike", "listing", "xmp"]);

const ordinaryElementTags = new Map();
const legacyEventInterfaces = {
    __proto__: null,
    beforeunloadevent: () => new BeforeUnloadEvent(beforeUnloadKey, ""),
    compositionevent: () => new CompositionEvent(""),
    customevent: () => new CustomEvent(""),
    event: () => new Event(""),
    events: () => new Event(""),
    focusevent: () => new FocusEvent(""),
    hashchangeevent: () => new HashChangeEvent(""),
    htmlevents: () => new Event(""),
    keyboardevent: () => new KeyboardEvent(""),
    messageevent: () => new MessageEvent(""),
    mouseevent: () => new MouseEvent(""),
    mouseevents: () => new MouseEvent(""),
    storageevent: () => new StorageEvent(""),
    svgevents: () => new Event(""),
    touchevent: () => new TouchEvent(""),
    uievent: () => new UIEvent(""),
    uievents: () => new UIEvent(""),
    devicemotionevent: () => createDeviceEvent("DeviceMotionEvent"),
    deviceorientationevent: () => createDeviceEvent("DeviceOrientationEvent"),
};
class Document extends Node {
    constructor() {
        const node = mh.createXmlDocument();
        Object.setPrototypeOf(node, new.target.prototype);
        state(node).documentType = "application/xml";
        state(node).documentURL = "about:blank";
        return node;
    }
    get documentElement() { return elementChildren(this)[0] || null; }
    get rootElement() {
        const root = this.documentElement;
        return root && root.localName === "svg" && root.namespaceURI === "http://www.w3.org/2000/svg" ? root : null;
    }
    get head() { return mh.query(this, "html > head"); }
    get body() { return mh.query(this, "html > body") || mh.query(this, "html > frameset"); }
    set body(value) {
        const html = this.documentElement;
        const current = this.body;
        if (current)
            html.replaceChild(value, current);
        else
            html.appendChild(value);
    }
    get title() {
        const title = mh.query(this, "title");
        return title ? mh.getText(title).replace(/[\t\n\f\r ]+/g, " ").trim() : "";
    }
    set title(value) {
        let title = mh.query(this, "title");
        if (!title) {
            title = this.createElement("title");
            const head = this.head;
            if (!head)
                return;
            head.appendChild(title);
        }
        title.textContent = value;
    }
    get URL() { return this === document ? mh.href() : state(this).documentURL || "about:blank"; }
    get documentURI() { return this.URL; }
    get baseURI() {
        if (this === document) return mh.baseHref();
        const base = this.querySelector("base[href]");
        if (base) {
            const parts = urlParts(base.getAttribute("href"), this.URL);
            if (parts && parts[1] !== "data" && parts[1] !== "javascript")
                return parts[0];
        }
        return this.URL;
    }
    get location() { return this === document ? location : null; }
    set location(value) { if (this === document) location.href = value; }
    get cookie() { return this === document ? mh.cookie() : ""; }
    set cookie(value) { if (this === document) mh.setCookie(String(value)); }
    get domain() { return this === document && !mh.opaqueOrigin() ? location.hostname : ""; }
    set domain(value) {
        value = asciiLower(`${value}`);
        if (this !== document || !mh.domainSettable(value))
            throw domException("The domain cannot be set to this value.", "SecurityError");
    }
    get referrer() { return this === document ? mh.documentReferrer() : ""; }
    get lastModified() {
        const stored = this === document ? mh.documentLastModified() : NaN;
        const date = new Date(Number.isNaN(stored) ? Date.now() : stored);
        const pad = (value, width) => String(value).padStart(width, "0");
        return pad(date.getMonth() + 1, 2) + "/" + pad(date.getDate(), 2) + "/" + pad(date.getFullYear(), 4) + " " +
            pad(date.getHours(), 2) + ":" + pad(date.getMinutes(), 2) + ":" + pad(date.getSeconds(), 2);
    }
    get readyState() { return this === document ? readyState : mh.inertDocumentLoading(this) ? "loading" : "complete"; }
    get characterSet() { const encoding = this === document ? mh.documentEncoding() : state(this).characterSet; return !encoding || encoding.toLowerCase() === "utf-8" ? "UTF-8" : encoding; }
    get charset() { return this.characterSet; }
    get inputEncoding() { return this.characterSet; }
    get contentType() { return this === document ? mh.documentContentType() : state(this).documentType || "text/html"; }
    get compatMode() { return mh.documentMode(this) ? "BackCompat" : "CSS1Compat"; }
    get defaultView() { return this === document && mh.currentFrameId() !== undefined ? homeWindow : null; }
    get activeElement() { return this === document ? (activeElement && isInDocument(activeElement) ? retarget(activeElement, this) : this.body) : null; }
    get visibilityState() { return this === document && mh.documentVisible() ? "visible" : "hidden"; }
    get hidden() { return this === document ? !mh.documentVisible() : true; }
    get doctype() { return children(this).find((node) => mh.nodeType(node) === 10) || null; }
    get scrollingElement() {
        if (!mh.documentMode(this))
            return this.documentElement;
        const body = this.body;
        if (!body || body.localName !== "body" || this !== document)
            return body;
        const scrolls = element => ["overflow-x", "overflow-y"].every(property => !/^(visible|clip)$/.test(mh.computedStyle(element, property)));
        return mh.computedStyle(body, "display") !== "none" && scrolls(body) && scrolls(this.documentElement) ? null : body;
    }
    getSelection() { return documentSelection(this); }
    get forms() { return sameNodeCollection(this, "forms", () => mh.queryAll(this, "form"), true); }
    get images() { return sameNodeCollection(this, "images", () => mh.queryAll(this, "img"), true); }
    get links() { return sameNodeCollection(this, "links", () => mh.queryAll(this, "a[href], area[href]"), true); }
    get embeds() { return sameNodeCollection(this, "embeds", () => mh.queryAll(this, "embed"), true); }
    get plugins() { return this.embeds; }
    get anchors() { return sameNodeCollection(this, "anchors", () => mh.queryAll(this, "a[name]"), true); }
    get applets() { return sameNodeCollection(this, "applets", () => [], true); }
    get dir() {
        const html = this.documentElement;
        return html && controlTag(html) === "html" ? html.dir : "";
    }
    set dir(value) {
        const html = this.documentElement;
        if (html && controlTag(html) === "html")
            html.dir = value;
    }
    get scripts() { return sameNodeCollection(this, "scripts", () => mh.queryAll(this, "script"), true); }
    get currentScript() { return this === document ? currentScript : null; }
    get fonts() { return fontFaceSet; }
    get implementation() {
        const data = state(this);
        if (!data.implementation)
            data.implementation = new DOMImplementation(domImplementationKey, this);
        return data.implementation;
    }
    get styleSheets() {
        const owners = Array.from(this.querySelectorAll("style,link[rel~='stylesheet']"));
        for (const child of this.childNodes)
            if (child instanceof ProcessingInstruction && child.target === "xml-stylesheet") owners.unshift(child);
        return nodeList(owners.map(owner => owner.sheet).filter(sheet => sheet !== null));
    }
    get adoptedStyleSheets() { return adoptedStylesheets(this); }
    set adoptedStyleSheets(value) { setAdoptedStyleSheets(this, value); }
    createElement(name, options) {
        name = String(name);
        const ordinary = options === undefined && this === document;
        const tag = ordinary ? ordinaryElementTags.get(name) : undefined;
        if (tag !== undefined)
            return tag === 0 ? mh.createElement(name, this) : mh.createTagged(tag);
        const html = this instanceof HTMLDocument;
        if (ordinary && html && customElementRegistry.has(name)) {
            const cls = customElementRegistry.get(name), definition = customElementDefinitions.get(cls);
            if (definition.localName === name)
                return constructCustomElement(mh.createElement(name, this, definition.prototype), definition);
        }
        if (!validElementName.test(name))
            throw domException("The tag name provided ('" + name + "') is not a valid name.", "InvalidCharacterError");
        if (html)
            name = asciiLower(name);
        else if (this.contentType !== "application/xhtml+xml")
            return mh.createElementNS(name, null, null, this);
        const customName = options && options.is !== undefined ? String(options.is) : name;
        const create = () => html ? mh.createElement(name, this) : mh.createElementNS(name, xhtmlNamespace, null, this);
        const cls = customElementRegistry.get(customName);
        const definition = cls && customElementDefinitions.get(cls);
        if (this === document && definition && definition.localName === name) {
            const element = constructCustomElement(html && customName === name ? mh.createElement(name, this, definition.prototype) : create(), definition);
            if (customName !== name)
                setAttribute(element, "is", customName);
            return element;
        }
        if (ordinary && html && !name.includes("-") && ordinaryElementTags.size < 512)
            ordinaryElementTags.set(name, mh.elementTag(name));
        const element = create();
        if (customName !== name)
            mh.setAttribute(element, "is", customName);
        return element;
    }
    createElementNS(namespace, name, options) {
        if (arguments.length < 2)
            throw new TypeError("Namespace and qualified name are required.");
        namespace = namespace == null ? null : `${namespace}` || null;
        const qualifiedName = `${name}`;
        const [prefix, localName] = validateQualifiedName(namespace, qualifiedName);
        if (this instanceof HTMLDocument && namespace === "http://www.w3.org/1999/xhtml" && !prefix && localName === localName.toLowerCase())
            return this.createElement(localName, options);
        return mh.createElementNS(localName, namespace, prefix, this);
    }
    createAttribute(name) {
        if (!arguments.length) throw new TypeError("An attribute name is required.");
        const qualified = this instanceof HTMLDocument ? asciiLower(`${name}`) : `${name}`;
        if (!validAttributeName.test(qualified))
            throw domException("Invalid attribute name.", "InvalidCharacterError");
        return mh.createAttribute(this, qualified);
    }
    createAttributeNS(namespace, name) {
        if (arguments.length < 2) throw new TypeError("A namespace and a name are required.");
        const ns = optionalNamespace(namespace);
        const qualified = `${name}`;
        validateQualifiedName(ns, qualified, true);
        return mh.createAttribute(this, qualified, ns);
    }
    createTextNode(text) { return mh.createText(String(text), this); }
    createComment(text) { return mh.createComment(String(text), this); }
    createCDATASection(data) {
        if (!arguments.length) throw new TypeError("Data is required.");
        return mh.createCDATA(`${data}`, this);
    }
    createProcessingInstruction(target, data) {
        if (arguments.length < 2) throw new TypeError("A target and data are required.");
        return mh.createProcessingInstruction(`${target}`, `${data}`, this);
    }
    createDocumentFragment() { return mh.createFragment(this); }
    createEvent(type) {
        if (!arguments.length)
            throw new TypeError("An event interface is required.");
        const create = legacyEventInterfaces[asciiLower(`${type}`)];
        if (!create)
            throw domException("The event interface is not supported.", "NotSupportedError");
        const event = create();
        if (!event)
            throw domException("The event interface is not supported.", "NotSupportedError");
        eventSlot(event).uninitialized = true;
        return event;
    }
    createRange() { return initializeRange(new Range(), this); }
    createTreeWalker(root, whatToShow = 0xFFFFFFFF, filter = null) {
        return new TreeWalker(traversalKey, traversalNode(root), whatToShow >>> 0, traversalFilter(filter));
    }
    createNodeIterator(root, whatToShow = 0xFFFFFFFF, filter = null) {
        return new NodeIterator(traversalKey, traversalNode(root), whatToShow >>> 0, traversalFilter(filter));
    }
    getElementById(id) {
        if (!arguments.length) throw new TypeError("An identifier is required.");
        return mh.byId(`${id}`, this);
    }
    getElementsByName(name) {
        if (!arguments.length) throw new TypeError("A name is required.");
        const expected = `${name}`;
        return cachedNodeCollection(() => allDescendantElements(this).filter(element => collectionName(element) === expected));
    }
    hasFocus() {
        if (this !== document)
            return false;
        if (frameFocused)
            return true;
        if (windowFocus !== null)
            return windowFocus;
        const relations = mh.frameRelations();
        return !relations || relations[0] === mh.currentFrameId();
    }
    elementFromPoint(x, y) { return elementAtPoint(this, arguments); }
    elementsFromPoint(x, y) { return elementsAtPoint(this, arguments); }
    caretRangeFromPoint(x = 0, y = 0) {
        const caret = this === document ? mh.caretPosition(Number(x), Number(y)) : null;
        if (!caret) return null;
        let [node, offset] = caret;
        for (let root = node.getRootNode(); root instanceof ShadowRoot; root = node.getRootNode()) {
            node = root.host.parentNode;
            offset = rangeIndex(root.host);
        }
        const range = new Range();
        range.setStart(node, offset);
        range.collapse(true);
        return range;
    }
    importNode(node, deep) {
        if (!isNode(node)) throw new TypeError("A Node is required.");
        if (node.nodeType === 9 || mh.shadowHost(node)) throw domException("Cannot import this node.", "NotSupportedError");
        const copy = isOwnNode(node) ? mh.clone(node, !!deep, this) : mh.importForeign(this, node, !!deep);
        connected(copy, true);
        return copy;
    }
    adoptNode(node) {
        if (!isNode(node)) throw new TypeError("A Node is required.");
        if (node.nodeType === 9 || mh.shadowHost(node)) throw domException("Cannot adopt this node.", "NotSupportedError");
        if (!isOwnNode(node))
            return receiveNode(node, this);
        if (node instanceof Attr && node.ownerElement)
            node.ownerElement.removeAttributeNode(node);
        else
            removeNode(node);
        const former = nodeDocument(node);
        mh.adoptNode(this, node);
        if (former !== this)
            withReactions(() => adopted(node, former, this));
        return node;
    }
    open(...args) {
        if (args.length >= 3) {
            if (!this.defaultView)
                throw domException("The document has no associated window.", "InvalidAccessError");
            return this.defaultView.open(args[0], args[1], args[2]);
        }
        documentOpen(this);
        return this;
    }
    close() { settleParsed(mh.closeMarkup(this)); }
    write(...parts) {
        documentWrite(this, parts.join(""));
    }
    writeln(...parts) { this.write(parts.join("") + "\n"); }
    execCommand(command) { return this === document && `${command}`.toLowerCase() === "copy" && copySelection(); }
    queryCommandSupported(command) { return `${command}`.toLowerCase() === "copy"; }
    queryCommandEnabled(command) { return this === document && `${command}`.toLowerCase() === "copy" && selectedText() !== ""; }
}
mixin(Document.prototype, parentNodeMixin);
for (const [interface_, names] of [
    [Element, ["slot", "prepend", "append", "replaceChildren", "before", "after", "replaceWith", "remove"]],
    [Document, ["prepend", "append", "replaceChildren"]],
    [DocumentFragment, ["prepend", "append", "replaceChildren"]],
    [CharacterData, ["before", "after", "replaceWith", "remove"]],
    [DocumentType, ["before", "after", "replaceWith", "remove"]],
])
    Object.defineProperty(interface_.prototype, Symbol.unscopables, { configurable: true, value: Object.assign(Object.create(null), Object.fromEntries(names.map(name => [name, true]))) });
installHandlers(Document.prototype);
for (const [property, attribute] of [["fgColor", "text"], ["linkColor", "link"], ["vlinkColor", "vlink"], ["alinkColor", "alink"], ["bgColor", "bgcolor"]]) {
    const body = page => {
        const { body } = page;
        return body && controlTag(body) === "body" ? body : null;
    };
    getter(Document.prototype, property, function () {
        const element = body(this);
        return element ? mh.getAttribute(element, attribute) ?? "" : "";
    }, function (value) {
        const element = body(this);
        if (element)
            setAttribute(element, attribute, value === null ? "" : `${value}`);
    });
}
const HTMLDocument = interfaceObject("HTMLDocument", Document);
class XMLDocument extends Document {}

const domImplementationKey = Symbol();
const domImplementationDocuments = new WeakMap();
class DOMImplementation {
    constructor(key, owner) {
        if (key !== domImplementationKey)
            throw new TypeError("Illegal constructor");
        domImplementationDocuments.set(this, owner);
    }
    hasFeature() {
        if (!domImplementationDocuments.has(this)) throw new TypeError("Illegal invocation.");
        return true;
    }
    createDocumentType(name, publicId, systemId) {
        const owner = domImplementationDocuments.get(this);
        if (!owner || arguments.length < 3) throw new TypeError("A name and identifiers are required.");
        name = `${name}`;
        if (/[\t\n\f\r >\0]/.test(name))
            throw domException("Invalid document type name.", "InvalidCharacterError");
        return mh.createDocumentType(name, `${publicId}`, `${systemId}`, owner);
    }
    createDocument(namespace, qualifiedName, doctype = null) {
        if (!domImplementationDocuments.has(this) || arguments.length < 2 || (doctype !== null && !(doctype instanceof DocumentType)))
            throw new TypeError("A namespace and qualified name are required.");
        const ns = optionalNamespace(namespace);
        const name = qualifiedName === null ? "" : `${qualifiedName}`;
        if (name) validateQualifiedName(ns, name);
        const result = mh.createXmlDocument();
        state(result).documentType = ns === "http://www.w3.org/1999/xhtml" ? "application/xhtml+xml"
            : ns === "http://www.w3.org/2000/svg" ? "image/svg+xml" : "application/xml";
        const root = name ? result.createElementNS(ns, name) : null;
        if (doctype) result.appendChild(doctype);
        if (root) result.appendChild(root);
        return result;
    }
    createHTMLDocument(title) {
        if (!domImplementationDocuments.has(this)) throw new TypeError("Illegal invocation.");
        const result = mh.parseHtml("<!doctype html><html><head></head><body></body></html>");
        if (title !== undefined)
            result.head.appendChild(result.createElement("title")).appendChild(result.createTextNode(`${title}`));
        return result;
    }
}

const domParsers = new WeakSet();
class DOMParser {
    constructor() { domParsers.add(this); }
    parseFromString(source, type) {
        if (!domParsers.has(this)) throw new TypeError("Illegal invocation.");
        if (arguments.length < 2) throw new TypeError("Source and MIME type are required.");
        source = `${source}`;
        type = `${type}`;
        if (!["text/html", "text/xml", "application/xml", "application/xhtml+xml", "image/svg+xml"].includes(type))
            throw new TypeError("Unsupported DOMParser MIME type: " + type);
        const result = type === "text/html" ? mh.parseHtml(source) : mh.parseXml(source.toWellFormed());
        state(result).documentURL = document.URL;
        state(result).documentType = type;
        return result;
    }
}

const documentOpen = targetDocument => {
    const roots = children(targetDocument);
    if (!mh.openMarkup(targetDocument)) return;
    for (let index = roots.length - 1; index >= 0; --index)
        adjustRemovedRange({ node: roots[index], parent: targetDocument, index });
    const clear = target => {
        const eventTypes = listeners.get(target);
        if (eventTypes)
            for (const entries of eventTypes.values())
                for (const entry of entries) entry.removed = true;
        listeners.delete(target);
        handlers.delete(target);
        inlineHandlers.delete(target);
    };
    if (targetDocument === document) {
        windowHandlerElements.clear();
        clear(global);
        if (homeWindow !== global) clear(homeWindow);
    }
    clear(targetDocument);
    const nodes = roots.slice();
    while (nodes.length) {
        const node = nodes.pop();
        clear(node);
        for (const child of children(node)) nodes.push(child);
        const shadow = node instanceof Element ? mh.shadowRoot(node) : null;
        if (shadow) nodes.push(shadow);
    }
    if (roots.length)
        recordMutation(mutationRecord("childList", targetDocument, { removedNodes: roots }));
    for (const root of roots) disconnected(root);
    if (targetDocument === document) {
        activeElement = null;
        frameFocused = false;
        replaceDocumentSelection(targetDocument);
        activeTouches.clear();
        readyState = "loading";
    }
};
const recordParsedSubtree = root => {
    const pending = [root];
    while (pending.length) {
        const node = pending.pop();
        recordMutation(mutationRecord("childList", mh.parent(node), { addedNodes: [node], previousSibling: mh.previousSibling(node), nextSibling: null }));
        pending.push(...children(node).reverse());
    }
};
const settleParsed = changes => {
    if (!Array.isArray(changes) || !changes.length)
        return;
    withReactions(() => {
        for (let index = 0; index < changes.length; index += 2) {
            const node = changes[index], oldValue = changes[index + 1];
            if (oldValue !== null) {
                if (observers.length)
                    recordMutation(mutationRecord("characterData", node, { oldValue }));
                continue;
            }
            const roots = rootsForSlotChanges(mh.parent(node), node);
            if (roots.length)
                updateSlots(roots);
            if (observers.length)
                recordParsedSubtree(node);
            if (groupsDetails)
                settleDetails([node]);
            connected(node);
        }
        mh.runInsertedElements();
    });
};
const documentWrite = (targetDocument, html) => {
    let parsed = mh.writeMarkup(targetDocument, html);
    if (!parsed) {
        documentOpen(targetDocument);
        parsed = mh.writeMarkup(targetDocument, html);
    }
    settleParsed(parsed);
};

const traversalNode = value => {
    if (!isNode(value))
        throw new TypeError("A root node is required.");
    return value;
};
const traversalFilter = value => {
    if (value === undefined || value === null)
        return null;
    if (typeof value !== "object" && typeof value !== "function")
        throw new TypeError("The filter must be an object or a function.");
    return value;
};
const lastDescendant = node => {
    for (let child = mh.lastChild(node); child; child = mh.lastChild(child))
        node = child;
    return node;
};
const filterNode = (traversal, node) => {
    if (traversal.active)
        throw domException("The node filter is already running.", "InvalidStateError");
    if (!(traversal.whatToShow & (1 << (mh.nodeType(node) - 1))))
        return 3;
    const { filter } = traversal;
    if (!filter)
        return 1;
    traversal.active = true;
    try {
        if (typeof filter === "function")
            return filter(node) & 0xffff;
        const { acceptNode } = filter;
        if (typeof acceptNode !== "function")
            throw new TypeError("The node filter has no callable acceptNode member.");
        return Reflect.apply(acceptNode, filter, [node]) & 0xffff;
    } finally {
        traversal.active = false;
    }
};
const traversalKey = Symbol();
class TreeWalker {
    #state;
    #current;
    constructor(key, root, whatToShow, filter) {
        if (key !== traversalKey)
            throw new TypeError("Illegal constructor");
        this.#state = { root, whatToShow, filter, active: false };
        this.#current = root;
    }
    get root() { return this.#state.root; }
    get whatToShow() { return this.#state.whatToShow; }
    get filter() { return this.#state.filter; }
    get currentNode() { return this.#current; }
    set currentNode(node) { this.#current = traversalNode(node); }
    #accept(node) {
        const result = filterNode(this.#state, node);
        if (result === 1)
            this.#current = node;
        return result;
    }
    nextNode() {
        const { root, whatToShow, filter } = this.#state;
        let node = this.#current;
        for (;;) {
            node = mh.nextShown(root, node, whatToShow);
            if (!node)
                return null;
            const result = filter ? this.#accept(node) : 1;
            if (result === 1)
                return this.#current = node;
            if (result === 2)
                node = lastDescendant(node);
        }
    }
    previousNode() {
        const { root } = this.#state;
        let node = this.#current;
        while (node !== root) {
            for (let sibling = mh.previousSibling(node); sibling; sibling = mh.previousSibling(node)) {
                node = sibling;
                let result = this.#accept(node);
                for (let child = mh.lastChild(node); result !== 2 && child; child = mh.lastChild(node)) {
                    node = child;
                    result = this.#accept(node);
                }
                if (result === 1)
                    return node;
            }
            const parent = node === root ? null : mh.parent(node);
            if (!parent)
                return null;
            node = parent;
            if (this.#accept(node) === 1)
                return node;
        }
        return null;
    }
    parentNode() {
        const { root } = this.#state;
        for (let node = this.#current; node && node !== root;) {
            node = mh.parent(node);
            if (node && this.#accept(node) === 1)
                return node;
        }
        return null;
    }
    #child(first) {
        const { root } = this.#state;
        const edge = first ? mh.firstChild : mh.lastChild;
        const next = first ? mh.nextSibling : mh.previousSibling;
        for (let node = edge(this.#current); node;) {
            const result = this.#accept(node);
            if (result === 1)
                return node;
            const child = result === 3 ? edge(node) : null;
            if (child) {
                node = child;
                continue;
            }
            while (node) {
                const sibling = next(node);
                if (sibling) {
                    node = sibling;
                    break;
                }
                const parent = mh.parent(node);
                if (!parent || parent === root || parent === this.#current)
                    return null;
                node = parent;
            }
        }
        return null;
    }
    #sibling(forward) {
        const { root } = this.#state;
        const edge = forward ? mh.firstChild : mh.lastChild;
        const next = forward ? mh.nextSibling : mh.previousSibling;
        let node = this.#current;
        if (node === root)
            return null;
        for (;;) {
            for (let sibling = next(node); sibling;) {
                node = sibling;
                const result = this.#accept(node);
                if (result === 1)
                    return node;
                sibling = result === 2 ? null : edge(node);
                if (!sibling)
                    sibling = next(node);
            }
            node = mh.parent(node);
            if (!node || node === root || filterNode(this.#state, node) === 1)
                return null;
        }
    }
    firstChild() { return this.#child(true); }
    lastChild() { return this.#child(false); }
    nextSibling() { return this.#sibling(true); }
    previousSibling() { return this.#sibling(false); }
}
Object.defineProperty(TreeWalker.prototype, Symbol.toStringTag, { configurable: true, value: "TreeWalker" });
const liveIterators = new Set();
const iteratorStates = new WeakMap();
const forgetIterator = reference => {
    liveIterators.delete(reference);
    noteIterators();
};
const iteratorFinalizer = new FinalizationRegistry(forgetIterator);
const detachIterators = (first, last) => {
    const parent = liveIterators.size ? mh.parent(first) : null;
    if (!parent)
        return;
    const removed = [];
    for (let node = first; node; node = node === last ? null : mh.nextSibling(node))
        removed.push(node);
    for (const reference of liveIterators) {
        const iterator = reference.deref();
        if (!iterator) {
            forgetIterator(reference);
            continue;
        }
        const state = iteratorStates.get(iterator);
        if (removed.some(node => mh.contains(node, state.root) || node === state.root)
            || !removed.some(node => node === state.reference || mh.contains(node, state.reference)))
            continue;
        if (state.before) {
            const following = mh.nextShown(state.root, lastDescendant(last), 0xffffffff);
            if (following) {
                state.reference = following;
                continue;
            }
            state.before = false;
        }
        const previous = mh.previousSibling(first);
        state.reference = previous ? lastDescendant(previous) : parent;
    }
};
const iteratorState = iterator => {
    const state = iteratorStates.get(iterator);
    if (!state)
        throw illegalInvocation();
    return state;
};
const precedingNode = (root, node) => {
    if (node === root)
        return null;
    const previous = mh.previousSibling(node);
    return previous ? lastDescendant(previous) : mh.parent(node);
};
class NodeIterator {
    constructor(key, root, whatToShow, filter) {
        if (key !== traversalKey)
            throw new TypeError("Illegal constructor");
        iteratorStates.set(this, { root, whatToShow, filter, active: false, reference: root, before: true });
        const reference = new WeakRef(this);
        liveIterators.add(reference);
        iteratorFinalizer.register(this, reference);
        noteIterators();
    }
    get root() { return iteratorState(this).root; }
    get whatToShow() { return iteratorState(this).whatToShow; }
    get filter() { return iteratorState(this).filter; }
    get referenceNode() { return iteratorState(this).reference; }
    get pointerBeforeReferenceNode() { return iteratorState(this).before; }
    nextNode() {
        const state = iteratorState(this);
        let node = state.reference, before = state.before;
        for (;;) {
            if (before)
                before = false;
            else {
                node = mh.nextShown(state.root, node, 0xffffffff);
                if (!node)
                    return null;
            }
            if (filterNode(state, node) === 1)
                break;
        }
        state.reference = node;
        state.before = before;
        return node;
    }
    previousNode() {
        const state = iteratorState(this);
        let node = state.reference, before = state.before;
        for (;;) {
            if (!before)
                before = true;
            else {
                node = precedingNode(state.root, node);
                if (!node)
                    return null;
            }
            if (filterNode(state, node) === 1)
                break;
        }
        state.reference = node;
        state.before = before;
        return node;
    }
    detach() {}
}
Object.defineProperty(NodeIterator.prototype, Symbol.toStringTag, { configurable: true, value: "NodeIterator" });
const NodeFilter = function NodeFilter() { throw new TypeError("Illegal constructor"); };
for (const [name, value] of [["FILTER_ACCEPT", 1], ["FILTER_REJECT", 2], ["FILTER_SKIP", 3], ["SHOW_ALL", 0xFFFFFFFF], ["SHOW_ELEMENT", 1],
    ["SHOW_ATTRIBUTE", 2], ["SHOW_TEXT", 4], ["SHOW_CDATA_SECTION", 8], ["SHOW_ENTITY_REFERENCE", 16], ["SHOW_ENTITY", 32],
    ["SHOW_PROCESSING_INSTRUCTION", 64], ["SHOW_COMMENT", 128], ["SHOW_DOCUMENT", 256], ["SHOW_DOCUMENT_TYPE", 512],
    ["SHOW_DOCUMENT_FRAGMENT", 1024], ["SHOW_NOTATION", 2048]])
    Object.defineProperty(NodeFilter, name, { value, enumerable: true });

const accelerateMembers = (prototype, names) => {
    for (const name of names) {
        const descriptor = Object.getOwnPropertyDescriptor(prototype, name);
        if (descriptor.value)
            descriptor.value = mh.member(name, descriptor.value);
        else {
            descriptor.get = mh.member("get " + name, descriptor.get);
            if (descriptor.set)
                descriptor.set = mh.member("set " + name, descriptor.set);
        }
        Object.defineProperty(prototype, name, descriptor);
    }
};
accelerateMembers(Node.prototype, ["appendChild", "insertBefore", "removeChild", "contains", "textContent", "nodeValue", "isConnected", "parentElement"]);
accelerateMembers(CharacterData.prototype, ["data"]);
accelerateMembers(Element.prototype, ["remove", "getAttribute", "setAttribute", "hasAttribute", "removeAttribute", "matches", "closest",
    "querySelector", "id", "className", "tagName", "localName"]);
accelerateMembers(Document.prototype, ["querySelector", "createElementNS"]);
accelerateMembers(DocumentFragment.prototype, ["querySelector"]);
accelerateMembers(htmlClasses.HTMLInputElement.prototype, ["value", "checked"]);

const rangeStates = new WeakMap();
const selectedRanges = new WeakMap();
const liveRanges = new Set();
const forgetRange = ref => {
    liveRanges.delete(ref);
    mh.mutationFlag(mutationFlags.ranges, liveRanges.size > 0);
};
const rangeFinalizer = new FinalizationRegistry(forgetRange);
const initializeRange = (range, owner) => {
    const point = { node: owner, offset: 0 };
    if (!rangeStates.has(range)) {
        const ref = new WeakRef(range);
        liveRanges.add(ref);
        mh.mutationFlag(mutationFlags.ranges, true);
        rangeFinalizer.register(range, ref);
    }
    rangeStates.set(range, { start: point, end: point });
    return range;
};
const updateRangePoints = (range, start, end) => {
    const record = rangeStates.get(range);
    if (start.node === record.start.node && start.offset === record.start.offset
        && end.node === record.end.node && end.offset === record.end.offset)
        return;
    record.start = start;
    record.end = end;
    const selected = selectedRanges.get(range);
    if (selected)
        selectionChanged(selected);
};
const updateLiveRanges = map => {
    for (const ref of liveRanges) {
        const range = ref.deref();
        if (!range) {
            forgetRange(ref);
            continue;
        }
        const {start, end} = rangeStates.get(range);
        updateRangePoints(range, map(start), map(end));
    }
};
const reachesRange = (parent, root) => {
    if (!liveRanges.size)
        return false;
    const reaches = ({ node }) => node === parent || mh.contains(root, node);
    for (const ref of liveRanges) {
        const range = ref.deref();
        if (!range)
            continue;
        const { start, end } = rangeStates.get(range);
        if (reaches(start) || (end.node !== start.node && reaches(end)))
            return true;
    }
    return false;
};
const rangeRemoval = (parent, node) => reachesRange(parent, node) ? { node, parent, index: rangeIndex(node) } : null;
const adjustRemovedRange = ({node, parent, index}) => {
    updateLiveRanges(point => {
        if (node.contains(point.node))
            return { node: parent, offset: index };
        if (point.node === parent && point.offset > index)
            return { node: parent, offset: point.offset - 1 };
        return point;
    });
};
const adjustInsertedRange = (parent, first, count) => {
    let index = -1;
    updateLiveRanges(point => {
        if (point.node !== parent)
            return point;
        if (index < 0)
            index = rangeIndex(first);
        return point.offset > index ? { node: parent, offset: point.offset + count } : point;
    });
};
const adjustCharacterRange = (node, offset, removed, inserted) => updateLiveRanges(point => {
    if (point.node !== node || point.offset <= offset)
        return point;
    return { node, offset: point.offset <= offset + removed ? offset : point.offset + inserted - removed };
});
const rangeIndex = node => {
    let index = 0;
    for (let child = mh.previousSibling(node); child; child = mh.previousSibling(child)) ++index;
    return index;
};
const rangeLength = node => node instanceof CharacterData ? node.length : node.childNodes.length;
const rangeChild = (ancestor, node) => {
    if (ancestor === node) return null;
    while (node && mh.parent(node) !== ancestor) node = mh.parent(node);
    return node;
};
const compareRange = (left, right) => {
    if (left.node === right.node) return left.offset - right.offset;
    const child = rangeChild(left.node, right.node);
    if (child) return left.offset <= rangeIndex(child) ? -1 : 1;
    const parent = rangeChild(right.node, left.node);
    if (parent) return rangeIndex(parent) < right.offset ? -1 : 1;
    return left.node.compareDocumentPosition(right.node) & Node.DOCUMENT_POSITION_FOLLOWING ? -1 : 1;
};
const setRangePoint = (range, start, node, offset) => {
    if (!(node instanceof Node)) throw new TypeError("Expected a node");
    if (node.nodeType === 10) throw domException("A doctype cannot be a range boundary", "InvalidNodeTypeError");
    offset >>>= 0;
    if (offset > rangeLength(node)) throw domException("Boundary exceeds the node length", "IndexSizeError");
    const record = rangeStates.get(range), point = { node, offset };
    const opposite = start ? record.end : record.start;
    const unaligned = node.getRootNode() !== opposite.node.getRootNode();
    if (start)
        updateRangePoints(range, point, unaligned || compareRange(point, opposite) > 0 ? point : opposite);
    else
        updateRangePoints(range, unaligned || compareRange(opposite, point) > 0 ? point : opposite, point);
};
const aroundNode = (range, start, node, after) => {
    if (!(node instanceof Node)) throw new TypeError("Expected a node");
    const parent = mh.parent(node);
    if (!parent) throw domException("The node has no parent", "InvalidNodeTypeError");
    setRangePoint(range, start, parent, rangeIndex(node) + Number(after));
};
const rangeAncestor = (start, end) => {
    let node = start.node;
    while (node && !node.contains(end.node)) node = mh.parent(node);
    return node;
};
const forRangeChildren = (node, start, end, visit) => {
    const first = rangeChild(node, start.node);
    const last = rangeChild(node, end.node);
    const siblings = children(node);
    let child = first || siblings[start.offset];
    const stop = last ? mh.nextSibling(last) : siblings[end.offset];
    while (child && child !== stop) {
        const next = mh.nextSibling(child);
        if (child === first || child === last) {
            const begin = child === first ? start : { node: child, offset: 0 };
            const finish = child === last ? end : { node: child, offset: rangeLength(child) };
            visit(child, begin, finish);
        } else {
            visit(child, null, null);
        }
        child = next;
    }
};
const transferRange = (node, start, end, destination, removes) => {
    if (node instanceof CharacterData) {
        if (destination) {
            const copy = node.cloneNode(false);
            copy.data = node.data.slice(start.offset, end.offset);
            destination.appendChild(copy);
        }
        if (removes)
            node.deleteData(start.offset, end.offset - start.offset);
        return;
    }
    forRangeChildren(node, start, end, (child, begin, finish) => {
        if (begin) {
            if (!destination || child instanceof CharacterData) {
                transferRange(child, begin, finish, destination, removes);
            } else {
                const copy = child.cloneNode(false);
                destination.appendChild(copy);
                transferRange(child, begin, finish, copy, removes);
            }
        } else if (destination) {
            destination.appendChild(removes ? child : child.cloneNode(true));
        } else {
            removeNode(child);
        }
    });
};
const rangeFragment = (range, removes) => {
    const { start, end } = rangeStates.get(range);
    const fragment = (start.node.ownerDocument || start.node).createDocumentFragment();
    const ancestor = rangeAncestor(start, end);
    if (!ancestor || range.collapsed)
        return fragment;
    if (!(ancestor instanceof CharacterData)) {
        forRangeChildren(ancestor, start, end, child => {
            if (child.nodeType === 10)
                throw domException("A doctype cannot be placed into a fragment", "HierarchyRequestError");
        });
    }
    if (removes)
        removeRange(range, fragment);
    else
        transferRange(ancestor, start, end, fragment, false);
    return fragment;
};
const removeRange = (range, destination) => {
    const { start, end } = rangeStates.get(range);
    const ancestor = rangeAncestor(start, end);
    const first = rangeChild(ancestor, start.node);
    const point = first ? { node: ancestor, offset: rangeIndex(first) + 1 } : start;
    transferRange(ancestor, start, end, destination, true);
    updateRangePoints(range, point, point);
};
const comparePointToRange = (range, node, offset) => {
    if (node.nodeType === 10)
        throw domException("A doctype cannot be a range boundary", "InvalidNodeTypeError");
    const point = { node, offset: offset >>> 0 };
    if (point.offset > rangeLength(node))
        throw domException("Boundary exceeds the node length", "IndexSizeError");
    const { start, end } = rangeStates.get(range);
    return compareRange(point, start) < 0 ? -1 : compareRange(point, end) > 0 ? 1 : 0;
};
const requireNode = node => {
    if (!(node instanceof Node))
        throw new TypeError("Expected a node");
    return node;
};
const rangeText = (node, start, end, output) => {
    if (node instanceof Text) output.push(node.data.slice(start.offset, end.offset));
    else if (!(node instanceof CharacterData)) {
        forRangeChildren(node, start, end, (child, begin, finish) => {
            if (begin) rangeText(child, begin, finish, output);
            else if (child.nodeType === 1 || child instanceof Text) output.push(child.textContent);
        });
    }
};

const collectRangeRects = (node, start, end, rects, enclosed) => {
    if (node instanceof Text) {
        appendClientRects(rects, mh.textClientRects(node, start?.offset ?? 0, end?.offset ?? node.length));
        return;
    }
    if (node instanceof CharacterData)
        return;
    if (start) {
        forRangeChildren(node, start, end, (child, begin, finish) => collectRangeRects(child, begin, finish, rects, enclosed));
        return;
    }
    if (!enclosed && node instanceof Element) {
        const values = mh.clientRects(node);
        appendClientRects(rects, values);
        enclosed = values.length !== 0;
    }
    for (let child = mh.firstChild(node); child; child = mh.nextSibling(child))
        collectRangeRects(child, null, null, rects, enclosed);
};
const rangeRects = range => {
    const { start, end } = rangeStates.get(range);
    const ancestor = rangeAncestor(start, end), rects = [];
    if (ancestor?.isConnected)
        collectRangeRects(ancestor, start, end, rects, false);
    return rects;
};

const staticRanges = new WeakMap();
class AbstractRange {
    constructor() {
        if (new.target === AbstractRange)
            throw new TypeError("Illegal constructor");
    }
}
class StaticRange extends AbstractRange {
    constructor(init) {
        super();
        if (!init || !(init.startContainer instanceof Node) || !(init.endContainer instanceof Node)
            || init.startOffset === undefined || init.endOffset === undefined)
            throw new TypeError("Both range boundaries are required.");
        if ([2, 10].includes(init.startContainer.nodeType) || [2, 10].includes(init.endContainer.nodeType))
            throw domException("Invalid range node.", "InvalidNodeTypeError");
        staticRanges.set(this, [init.startContainer, init.startOffset >>> 0, init.endContainer, init.endOffset >>> 0]);
    }
    get startContainer() { return staticRanges.get(this)[0]; }
    get startOffset() { return staticRanges.get(this)[1]; }
    get endContainer() { return staticRanges.get(this)[2]; }
    get endOffset() { return staticRanges.get(this)[3]; }
    get collapsed() { return this.startContainer === this.endContainer && this.startOffset === this.endOffset; }
}
class Range extends AbstractRange {
    constructor() {
        super();
        initializeRange(this, document);
    }
    get startContainer() { return rangeStates.get(this).start.node; }
    get startOffset() { return rangeStates.get(this).start.offset; }
    get endContainer() { return rangeStates.get(this).end.node; }
    get endOffset() { return rangeStates.get(this).end.offset; }
    get collapsed() { return compareRange(rangeStates.get(this).start, rangeStates.get(this).end) === 0; }
    get commonAncestorContainer() { const { start, end } = rangeStates.get(this); return rangeAncestor(start, end); }
    setStart(node, offset) { setRangePoint(this, true, node, offset); }
    setEnd(node, offset) { setRangePoint(this, false, node, offset); }
    setStartBefore(node) { aroundNode(this, true, node, false); }
    setStartAfter(node) { aroundNode(this, true, node, true); }
    setEndBefore(node) { aroundNode(this, false, node, false); }
    setEndAfter(node) { aroundNode(this, false, node, true); }
    selectNode(node) { this.setStartBefore(node); this.setEndAfter(node); }
    selectNodeContents(node) {
        this.setStart(node, 0);
        this.setEnd(node, rangeLength(node));
    }
    collapse(toStart = false) {
        const points = rangeStates.get(this);
        const point = toStart ? points.start : points.end;
        updateRangePoints(this, point, point);
    }
    cloneRange() {
        const range = new Range();
        rangeStates.set(range, Object.assign({}, rangeStates.get(this)));
        return range;
    }
    cloneContents() { return rangeFragment(this, false); }
    extractContents() { return rangeFragment(this, true); }
    deleteContents() {
        if (!this.collapsed)
            removeRange(this, null);
    }
    insertNode(node) {
        requireNode(node);
        const { start } = rangeStates.get(this);
        const text = start.node instanceof Text;
        if (start.node === node || (text ? !mh.parent(start.node) : start.node instanceof CharacterData))
            throw domException("The node cannot be inserted at the start of the range", "HierarchyRequestError");
        const parent = text ? mh.parent(start.node) : start.node;
        let reference = text ? start.node : children(parent)[start.offset] || null;
        mh.checkInsertion(parent, node, reference);
        if (text)
            reference = start.node.splitText(start.offset);
        if (reference === node)
            reference = mh.nextSibling(node);
        removeNode(node);
        const offset = (reference ? rangeIndex(reference) : rangeLength(parent)) + (node.nodeType === 11 ? rangeLength(node) : 1);
        parent.insertBefore(node, reference);
        if (this.collapsed)
            setRangePoint(this, false, parent, offset);
    }
    surroundContents(parent) {
        requireNode(parent);
        const { start, end } = rangeStates.get(this);
        const holder = point => point.node instanceof Text ? mh.parent(point.node) : point.node;
        if (start.node !== end.node && holder(start) !== holder(end))
            throw domException("The range partially contains a node that is not text", "InvalidStateError");
        if ([9, 10, 11].includes(parent.nodeType))
            throw domException("The node cannot surround a range", "InvalidNodeTypeError");
        const fragment = this.extractContents();
        if (parent.hasChildNodes())
            parent.replaceChildren();
        this.insertNode(parent);
        parent.appendChild(fragment);
        this.selectNode(parent);
    }
    compareBoundaryPoints(how, source) {
        if (!(source instanceof Range))
            throw new TypeError("Expected a range");
        const comparison = [["start", "start"], ["end", "start"], ["end", "end"], ["start", "end"]][how & 0xffff];
        if (!comparison)
            throw domException("The comparison method is not supported", "NotSupportedError");
        const own = rangeStates.get(this)[comparison[0]], other = rangeStates.get(source)[comparison[1]];
        if (own.node.getRootNode() !== other.node.getRootNode())
            throw domException("The ranges belong to different trees", "WrongDocumentError");
        return Math.sign(compareRange(own, other));
    }
    comparePoint(node, offset) {
        if (requireNode(node).getRootNode() !== this.startContainer.getRootNode())
            throw domException("The point belongs to a different tree", "WrongDocumentError");
        return comparePointToRange(this, node, offset);
    }
    isPointInRange(node, offset) {
        return requireNode(node).getRootNode() === this.startContainer.getRootNode() && comparePointToRange(this, node, offset) === 0;
    }
    intersectsNode(node) {
        if (requireNode(node).getRootNode() !== this.startContainer.getRootNode())
            return false;
        const parent = mh.parent(node);
        if (!parent)
            return true;
        const { start, end } = rangeStates.get(this), offset = rangeIndex(node);
        return compareRange({ node: parent, offset }, end) < 0 && compareRange({ node: parent, offset: offset + 1 }, start) > 0;
    }
    detach() {}
    toString() {
        const { start, end } = rangeStates.get(this), output = [];
        const ancestor = rangeAncestor(start, end);
        if (ancestor && !this.collapsed) rangeText(ancestor, start, end, output);
        return output.join("");
    }
    getBoundingClientRect() { return boundingClientRect(rangeRects(this)); }
    getClientRects() { return new DOMRectList(rectListToken, rangeRects(this)); }
    createContextualFragment(html) {
        if (!arguments.length) throw new TypeError("Failed to execute 'createContextualFragment' on 'Range': 1 argument required, but only 0 present.");
        const owner = this.startContainer.ownerDocument || this.startContainer;
        let context = this.startContainer instanceof Element ? this.startContainer : this.startContainer.parentElement;
        if (!context || mh.isHtml(context) && context.localName === "html")
            context = owner.createElement("body");
        const fragment = parseContextFragment(context, String(html), true);
        connected(fragment, true);
        return fragment;
    }
}

for (const [name, value] of [["START_TO_START", 0], ["START_TO_END", 1], ["END_TO_END", 2], ["END_TO_START", 3]]) {
    Object.defineProperty(Range, name, { value, enumerable: true });
    Object.defineProperty(Range.prototype, name, { value, enumerable: true });
}

const selectionStates = new WeakMap();
const selections = new WeakMap();
const selectionKey = Symbol();
const selectionPoint = (node, offset) => {
    if (!(node instanceof Node))
        throw new TypeError("Expected a node");
    if (node.nodeType === Node.DOCUMENT_TYPE_NODE)
        throw domException("A doctype cannot be a selection boundary", "InvalidNodeTypeError");
    if (offset > rangeLength(node))
        throw domException("Boundary exceeds the node length", "IndexSizeError");
    return { node, offset };
};
const selectionChanged = data => {
    const bounds = data.range && rangeStates.get(data.range);
    if (bounds && (bounds.start.node !== bounds.end.node || bounds.start.offset !== bounds.end.offset))
        mh.setPageSelection(bounds.start.node, bounds.start.offset, bounds.end.node, bounds.end.offset);
    else
        mh.setPageSelection();
    if (data.pending)
        return;
    data.pending = true;
    setTimeout(() => {
        data.pending = false;
        if (selections.get(data.owner) !== data.selection)
            return;
        const event = new Event("selectionchange");
        trustEvent(event);
        dispatch(data.owner, event);
    }, 0);
};
const changeSelection = (data, range, direction) => {
    if (data.range === range && data.direction === direction)
        return;
    if (data.range)
        selectedRanges.delete(data.range);
    data.range = range;
    data.direction = direction;
    if (range)
        selectedRanges.set(range, data);
    selectionChanged(data);
};
const setSelectionPoints = (data, anchor, focus, direction = null) => {
    const range = new Range();
    const record = rangeStates.get(range);
    const backward = compareRange(anchor, focus) > 0;
    record.start = backward ? focus : anchor;
    record.end = backward ? anchor : focus;
    changeSelection(data, range, direction ?? (backward ? "backward" : "forward"));
};
const selectionRoot = (node, owner) => mh.composedRoot(node, true) === owner;
const selectionEndpoint = (data, focus) => {
    if (!data.range)
        return null;
    const {start, end} = rangeStates.get(data.range);
    return (data.direction === "backward") !== focus ? end : start;
};

const selectableText = node => {
    if (!(node instanceof Text) || !node.length || !node.parentElement) return false;
    for (let owner = node.parentElement; owner; owner = owner.parentElement) {
        const style = getComputedStyle(owner);
        if (style.display === "none" || style.visibility !== "visible" || style.userSelect === "none") return false;
    }
    return !!mh.textClientRects(node, 0, node.length).length;
};
const selectionTreeStep = (point, forward, boundary = false) => {
    const root = point.node.getRootNode();
    let node = boundary ? root : point.node;
    const edge = node => forward ? node.firstChild : node.lastChild;
    const sibling = node => forward ? node.nextSibling : node.previousSibling;
    const children = !(node instanceof CharacterData);
    if (boundary || children) {
        node = boundary ? edge(root) : node.childNodes[point.offset - (forward ? 0 : 1)] ?? null;
        if (node) {
            while (edge(node)) node = edge(node);
            if (selectableText(node)) return node;
        }
    }
    if (!node && boundary) return null;
    node ??= point.node;
    while (node !== root) {
        let next = sibling(node);
        if (!next) {
            node = node.parentNode;
            continue;
        }
        while (edge(next)) next = edge(next);
        node = next;
        if (selectableText(node)) return node;
    }
    return null;
};
const selectionCaretRect = point => {
    const range = new Range();
    range.setStart(point.node, point.offset);
    range.collapse(true);
    return range.getClientRects()[0] ?? null;
};
const visualSelectionStep = (point, forward, boundary) => {
    const target = mh.selectionLine(point.node, point.offset, forward, boundary);
    return target ? { node: target[0], offset: target[1] } : null;
};
const selectionNavigationPoint = (point, forward, granularity) => {
    if (granularity === "line" || granularity === "lineboundary")
        return visualSelectionStep(point, forward, granularity === "lineboundary");
    if (granularity === "documentboundary") {
        const node = selectionTreeStep(point, !forward, true);
        return node ? { node, offset: forward ? node.length : 0 } : null;
    }
    if (point.node instanceof Text) {
        if (granularity === "paragraph" || granularity === "paragraphboundary") {
            const text = point.node.data;
            const boundary = forward ? text.indexOf("\n", point.offset) : text.lastIndexOf("\n", point.offset - 1);
            const offset = boundary < 0 ? (forward ? text.length : 0) : boundary + Number(!forward);
            if (offset !== point.offset) return { node: point.node, offset };
        } else if (granularity === "sentence" || granularity === "sentenceboundary") {
            const text = point.node.data;
            const ends = Array.from(text.matchAll(/[.!?。！？]+(?:["'’”)\]]+)?\s*/gu), match => match.index + match[0].length);
            const offset = forward ? ends.find(end => end > point.offset) ?? text.length : ends.reverse().find(end => end < point.offset) ?? 0;
            if (offset !== point.offset) return { node: point.node, offset };
        } else {
            const word = granularity === "word";
            let offset = mh.selectionBoundary(point.node, point.offset, forward, word);
            if (word) {
                const text = point.node.data;
                while (forward ? offset < text.length && /\s/u.test(text[offset]) : offset > 0 && /\s/u.test(text[offset]))
                    offset = mh.selectionBoundary(point.node, offset, forward, true);
            }
            if (offset !== point.offset) return { node: point.node, offset };
        }
    }
    const adjacent = selectionTreeStep(point, forward);
    if (!adjacent) return null;
    const offset = forward ? 0 : adjacent.length;
    return { node: adjacent, offset: granularity === "character" || granularity === "word"
        ? mh.selectionBoundary(adjacent, offset, forward, granularity === "word") : offset };
};


class Selection {
    constructor(key, owner) {
        if (key !== selectionKey)
            throw new TypeError("Illegal constructor");
        selectionStates.set(this, { owner, selection: this, range: null, direction: "none", pending: false });
    }
    get anchorNode() { return selectionEndpoint(selectionStates.get(this), false)?.node ?? null; }
    get anchorOffset() { return selectionEndpoint(selectionStates.get(this), false)?.offset ?? 0; }
    get focusNode() { return selectionEndpoint(selectionStates.get(this), true)?.node ?? null; }
    get focusOffset() { return selectionEndpoint(selectionStates.get(this), true)?.offset ?? 0; }
    get baseNode() { return this.anchorNode; }
    get baseOffset() { return this.anchorOffset; }
    get extentNode() { return this.focusNode; }
    get extentOffset() { return this.focusOffset; }
    get isCollapsed() { return selectionStates.get(this).range?.collapsed ?? true; }
    get rangeCount() { return Number(!!selectionStates.get(this).range); }
    get type() { return this.rangeCount ? this.isCollapsed ? "Caret" : "Range" : "None"; }
    get direction() { return selectionStates.get(this).direction; }
    getRangeAt(index) {
        if (!arguments.length)
            throw new TypeError("An index is required");
        const range = selectionStates.get(this).range;
        if (index >>> 0 || !range)
            throw domException("The index is outside the selection", "IndexSizeError");
        return range;
    }
    getComposedRanges(options = {}) {
        const allowed = Array.from(options?.shadowRoots ?? []);
        if (allowed.some(root => !(root instanceof ShadowRoot)))
            throw new TypeError("Expected shadow roots.");
        const range = selectionStates.get(this).range;
        if (!range) return [];
        const bounds = rangeStates.get(range);
        const rescope = (point, end) => {
            let {node, offset} = point;
            for (;;) {
                const root = node.getRootNode();
                if (!(root instanceof ShadowRoot) || allowed.some(shadow => {
                    while (shadow instanceof ShadowRoot) {
                        if (shadow === root) return true;
                        shadow = shadow.host.getRootNode();
                    }
                    return false;
                })) return [node, offset];
                const host = root.host;
                node = host.parentNode;
                offset = rangeIndex(host) + Number(end);
            }
        };
        const [startContainer, startOffset] = rescope(bounds.start, false);
        const [endContainer, endOffset] = rescope(bounds.end, true);
        return [new StaticRange({startContainer, startOffset, endContainer, endOffset})];
    }
    addRange(range) {
        const bounds = rangeStates.get(range);
        if (!bounds)
            throw new TypeError("Expected a range");
        const data = selectionStates.get(this);
        if (!data.range && selectionRoot(bounds.start.node, data.owner) && selectionRoot(bounds.end.node, data.owner))
            changeSelection(data, range, "forward");
    }
    removeRange(range) {
        if (!rangeStates.has(range))
            throw new TypeError("Expected a range");
        const data = selectionStates.get(this);
        if (data.range !== range)
            throw domException("The range is not in this selection", "NotFoundError");
        changeSelection(data, null, "none");
    }
    removeAllRanges() { changeSelection(selectionStates.get(this), null, "none"); }
    empty() { this.removeAllRanges(); }
    collapse(node, offset = 0) {
        if (!arguments.length)
            throw new TypeError("A node or null is required");
        if (node == null) {
            this.removeAllRanges();
            return;
        }
        offset >>>= 0;
        const point = selectionPoint(node, offset);
        const data = selectionStates.get(this);
        if (selectionRoot(node, data.owner))
            setSelectionPoints(data, point, point, "none");
    }
    setPosition(...arguments_) { this.collapse(...arguments_); }
    collapseToStart() { this._collapseBoundary("start"); }
    collapseToEnd() { this._collapseBoundary("end"); }
    _collapseBoundary(boundary) {
        const data = selectionStates.get(this);
        if (!data.range)
            throw domException("The selection is empty", "InvalidStateError");
        const point = rangeStates.get(data.range)[boundary];
        setSelectionPoints(data, point, point, "none");
    }
    extend(node, offset = 0) {
        if (!(node instanceof Node))
            throw new TypeError("Expected a node");
        offset >>>= 0;
        const data = selectionStates.get(this);
        if (!selectionRoot(node, data.owner))
            return;
        if (!data.range)
            throw domException("The selection is empty", "InvalidStateError");
        const focus = selectionPoint(node, offset);
        const anchor = selectionEndpoint(data, false);
        setSelectionPoints(data, mh.composedRoot(anchor.node, false) === mh.composedRoot(node, false) ? anchor : focus, focus);
    }
    setBaseAndExtent(anchorNode, anchorOffset, focusNode, focusOffset) {
        if (arguments.length < 4 || !(anchorNode instanceof Node) || !(focusNode instanceof Node))
            throw new TypeError("Two nodes and offsets are required");
        anchorOffset >>>= 0;
        focusOffset >>>= 0;
        const anchor = selectionPoint(anchorNode, anchorOffset);
        const focus = selectionPoint(focusNode, focusOffset);
        const data = selectionStates.get(this);
        if (selectionRoot(anchorNode, data.owner) && selectionRoot(focusNode, data.owner)
            && mh.composedRoot(anchorNode, false) === mh.composedRoot(focusNode, false))
            setSelectionPoints(data, anchor, focus);
    }
    modify(alter = "", direction = "", granularity = "") {
        const data = selectionStates.get(this);
        alter = asciiLower(`${alter}`);
        direction = asciiLower(`${direction}`);
        granularity = asciiLower(`${granularity}`);
        if (!data.range || !["move", "extend"].includes(alter) || !["forward", "backward", "left", "right"].includes(direction)
            || !["character", "word", "sentence", "line", "paragraph", "lineboundary", "sentenceboundary",
                "paragraphboundary", "documentboundary"].includes(granularity)) return;
        const focus = selectionEndpoint(data, true);
        const rtl = focus.node.parentElement && getComputedStyle(focus.node.parentElement).direction === "rtl";
        const forward = direction === "forward" || (direction === "right" && !rtl) || (direction === "left" && rtl);
        if (alter === "move" && !data.range.collapsed && granularity === "character") {
            const point = rangeStates.get(data.range)[forward ? "end" : "start"];
            setSelectionPoints(data, point, point, forward ? "forward" : "backward");
            return;
        }
        const visual = granularity === "character" && (direction === "left" || direction === "right")
            ? mh.selectionLine(focus.node, focus.offset, direction === "right", 2) : null;
        const next = visual ? {node: visual[0], offset: visual[1]} : selectionNavigationPoint(focus, forward, granularity);
        if (next) setSelectionPoints(data, alter === "move" ? next : selectionEndpoint(data, false), next,
            alter === "move" ? forward ? "forward" : "backward" : null);
    }
    selectAllChildren(node) {
        const start = selectionPoint(node, 0);
        const end = { node, offset: children(node).length };
        const data = selectionStates.get(this);
        if (selectionRoot(node, data.owner))
            setSelectionPoints(data, start, end);
    }
    containsNode(node, partial = false) {
        if (!(node instanceof Node))
            throw new TypeError("Expected a node");
        const data = selectionStates.get(this);
        if (!data.range || !selectionRoot(node, data.owner))
            return false;
        const {start, end} = rangeStates.get(data.range);
        if (mh.composedRoot(node, false) !== mh.composedRoot(start.node, false))
            return false;
        const parent = mh.parent(node);
        const index = parent ? rangeIndex(node) : 0;
        const before = parent ? { node: parent, offset: index } : { node, offset: 0 };
        const after = parent ? { node: parent, offset: index + 1 } : { node, offset: rangeLength(node) };
        return partial || node instanceof Text ? compareRange(start, after) < 0 && compareRange(before, end) < 0
            : compareRange(start, before) <= 0 && compareRange(after, end) <= 0;
    }
    deleteFromDocument() { selectionStates.get(this).range?.deleteContents(); }
    toString() { return selectionStates.get(this).range?.toString() ?? ""; }
}
const documentSelection = owner => {
    if (owner !== document)
        return null;
    let selection = selections.get(owner);
    if (!selection) {
        selection = new Selection(selectionKey, owner);
        selections.set(owner, selection);
    }
    return selection;
};
const replaceDocumentSelection = owner => {
    const selection = selections.get(owner);
    if (selection) {
        changeSelection(selectionStates.get(selection), null, "none");
        selections.delete(owner);
    }
};

const prototypeFor = (type, name, namespace) => {
    switch (type) {
    case 1: {
        if (namespace === 1)
            return name === "svg" ? SVGSVGElement.prototype
                : svgGraphicsTags.has(name.toLowerCase()) ? SVGGraphicsElement.prototype : SVGElement.prototype;
        if (namespace === 2)
            return Element.prototype;
        const cls = tagClasses[name];
        if (cls)
            return cls.prototype;
        if (name.indexOf("-") > 0)
            return HTMLElement.prototype;
        return knownHtmlTags.has(name) ? HTMLElement.prototype : htmlClasses.HTMLUnknownElement.prototype;
    }
    case 2:
        return Attr.prototype;
    case 3:
        return Text.prototype;
    case 4:
        return CDATASection.prototype;
    case 7:
        return ProcessingInstruction.prototype;
    case 8:
        return Comment.prototype;
    case 9:
        return name === "xml" ? XMLDocument.prototype : HTMLDocument.prototype;
    case 10:
        return DocumentType.prototype;
    case 11:
        return name === "#shadow-root" ? ShadowRoot.prototype : DocumentFragment.prototype;
    default:
        return Node.prototype;
    }
};

const customElementRegistry = new Map();
let customElementsPresent = false;
const customElementWaiters = new Map();
const customElementDefinitions = new Map();
const internalsByElement = new WeakMap();
const internalsState = new WeakMap();
const formReferrers = new Set();
let formAssociatedDefined = false;
const isFormAssociated = element => formAssociatedDefined && applyFormIntrinsic(formStringIndexOf, controlTag(element), ["-"]) > 0
    && state(element).customState === "custom" && !!state(element).customDefinition.formAssociated;
const internalsOf = internals => {
    const internal = internalsState.get(internals);
    if (!internal)
        throw illegalInvocation();
    return internal;
};
const formInternals = internals => {
    const internal = internalsOf(internals);
    if (!state(internal.element).customDefinition?.formAssociated)
        throw domException("The custom element is not associated with forms.", "NotSupportedError");
    return internal;
};
const normalizeMessage = message => message.replace(/\r\n?/g, "\n");
class ElementInternals {
    constructor(key, element) {
        if (key !== validityKey)
            throw new TypeError("Illegal constructor");
        const internal = { element, value: null, flags: null, message: "", states: null };
        internalsState.set(this, internal);
        internalsByElement.set(element, internal);
    }
    get shadowRoot() {
        const root = mh.shadowRoot(internalsOf(this).element);
        return root && (rootState(root).internal || mh.shadowFlags(root) & 16) ? root : null;
    }
    get states() {
        const internal = internalsOf(this);
        return internal.states ??= new CustomStateSet(validityKey, internal.element);
    }
    get form() { return formOwner(formInternals(this).element); }
    get labels() { return labelsOf(formInternals(this).element); }
    get willValidate() { return willValidateControl(formInternals(this).element); }
    get validity() {
        const data = state(formInternals(this).element);
        return data.validity ||= new ValidityState(validityKey, internalsOf(this).element);
    }
    get validationMessage() { return formInternals(this).message; }
    setFormValue(value) {
        if (!arguments.length)
            throw new TypeError("A form value is required.");
        const internal = formInternals(this);
        if (value == null)
            internal.value = null;
        else if (formStates.has(value))
            internal.value = formState(value).list.map(pair => pair.slice());
        else
            internal.value = blobState.has(value) ? formEntry(value) : formString(value);
    }
    setValidity(flags = {}, message = "", anchor = undefined) {
        const internal = formInternals(this);
        const next = {};
        for (const name of validityFlags)
            next[name] = !!flags?.[name];
        message = `${message}`;
        const invalid = invalidFlags(next);
        if (invalid && !message)
            throw new TypeError("A validation message is required.");
        if (anchor !== undefined) {
            if (!(anchor instanceof HTMLElement))
                throw new TypeError("The anchor must be an HTML element.");
            let node = anchor;
            while (node && node !== internal.element)
                node = mh.parent(node) ?? mh.shadowHost(node);
            if (!node)
                throw domException("The anchor is outside the custom element.", "NotFoundError");
        }
        internal.flags = invalid ? next : null;
        internal.message = invalid ? normalizeMessage(message) : "";
        mh.formValidationChanged(internal.element);
    }
    checkValidity() { return validateControls([formInternals(this).element], false); }
    reportValidity() { return validateControls([formInternals(this).element], true); }
}
Object.defineProperty(ElementInternals.prototype, Symbol.toStringTag, { value: "ElementInternals", configurable: true });
const customStateSets = new WeakMap();
const statesOf = set => {
    const states = customStateSets.get(set);
    if (!states)
        throw illegalInvocation();
    return states;
};
const statesChanged = ({ element, values }) => mh.setCustomStates(element, Array.from(values));
class CustomStateSet {
    constructor(key, element) {
        if (key !== validityKey)
            throw new TypeError("Illegal constructor");
        customStateSets.set(this, { element, values: new Set() });
    }
    get size() { return statesOf(this).values.size; }
    has(name) { return statesOf(this).values.has(`${name}`); }
    add(name) {
        const states = statesOf(this);
        name = `${name}`;
        if (!states.values.has(name)) {
            states.values.add(name);
            statesChanged(states);
        }
        return this;
    }
    delete(name) {
        const states = statesOf(this);
        const removed = states.values.delete(`${name}`);
        if (removed)
            statesChanged(states);
        return removed;
    }
    clear() {
        const states = statesOf(this);
        if (!states.values.size)
            return;
        states.values.clear();
        statesChanged(states);
    }
    forEach(callback, self) { statesOf(this).values.forEach(value => callback.call(self, value, value, this)); }
    keys() { return statesOf(this).values.values(); }
    values() { return statesOf(this).values.values(); }
    entries() { return statesOf(this).values.entries(); }
}
Object.defineProperty(CustomStateSet.prototype, Symbol.iterator, { value: CustomStateSet.prototype.values, writable: true, configurable: true });
Object.defineProperty(CustomStateSet.prototype, Symbol.toStringTag, { value: "CustomStateSet", configurable: true });
const customNameValid = (name) => /^[a-z][.0-9_a-z\-\u00b7\u00c0-\u00d6\u00d8-\u00f6\u00f8-\u037d\u037f-\u1fff\u200c-\u200d\u203f-\u2040\u2070-\u218f\u2c00-\u2fef\u3001-\ud7ff\uf900-\ufdcf\ufdf0-\ufffd\u{10000}-\u{effff}]*$/u.test(name) && name.includes("-") && !["annotation-xml", "color-profile", "font-face", "font-face-src", "font-face-uri", "font-face-format", "font-face-name", "missing-glyph"].includes(name);
let reactionQueue = null;
let reactionsDeferred = false;
const deferReactions = active => {
    reactionsDeferred = active;
    mh.mutationFlag(mutationFlags.reactions, active);
};
const runReactions = element => {
    const { customReactions } = state(element);
    while (customReactions.length) {
        const [callback, arguments_] = customReactions.shift();
        try { Reflect.apply(callback, element, arguments_); } catch (error) { reportError(error); }
    }
};
const withReactions = operation => {
    if (!customElementsPresent)
        return operation();
    const outer = reactionQueue, deferred = reactionsDeferred;
    const queue = reactionQueue = { first: null, elements: null };
    if (!deferred)
        deferReactions(true);
    try {
        return operation();
    } finally {
        reactionQueue = outer;
        try {
            if (queue.elements !== null) {
                for (const element of queue.elements)
                    runReactions(element);
            } else if (queue.first !== null)
                runReactions(queue.first);
        } finally {
            if (!deferred)
                deferReactions(false);
        }
    }
};
const enqueueReaction = (element, callback, arguments_) => {
    const data = state(element);
    const pending = data.customReactions;
    if (reactionQueue === null && !pending?.length) {
        try { Reflect.apply(callback, element, arguments_); } catch (error) { reportError(error); }
        return;
    }
    if (pending)
        pending.push([callback, arguments_]);
    else
        data.customReactions = [[callback, arguments_]];
    if (reactionQueue === null)
        runReactions(element);
    else if (reactionQueue.first === null)
        reactionQueue.first = element;
    else if (reactionQueue.elements !== null)
        reactionQueue.elements.add(element);
    else if (reactionQueue.first !== element)
        reactionQueue.elements = new Set([reactionQueue.first, element]);
};
const noArguments = [];
const customCallback = (element, name, arguments_ = noArguments) => {
    const callback = state(element).customDefinition?.callbacks[name];
    if (callback)
        enqueueReaction(element, callback, arguments_);
};
const customAttributeChanged = (element, name, oldValue, value, namespace = null) => {
    const realm = customNodesLeft && mh.foreignRealm(element);
    if (realm)
        return realm.attributeChanged(element, name, oldValue, value, namespace);
    const data = state(element), definition = data.customDefinition;
    if (definition && data.customState === "custom" && definition.observed.includes(name))
        enqueueReaction(element, definition.callbacks.attributeChangedCallback, [name, oldValue, value, namespace]);
    if (!formAssociatedDefined || namespace !== null)
        return;
    if (name === "disabled" && controlTag(element) === "fieldset") {
        for (const control of mh.customElements(element, true, false) || [])
            syncFormAssociation(control);
    } else if (name === "form" || name === "disabled")
        syncFormAssociation(element);
    else if (name === "id")
        syncFormReferrers();
};
const customized = (element, data = state(element)) => {
    data.customState = "custom";
    mh.setCustomElement(element, data.customDefinition.formAssociated, data.customDefinition.reactions);
};
const syncFormAssociation = element => {
    const data = state(element);
    if (!data.customDefinition?.formAssociated || data.customState !== "custom")
        return;
    if (element.isConnected && mh.getAttribute(element, "form") !== null)
        formReferrers.add(element);
    else
        formReferrers.delete(element);
    mh.mutationFlag(mutationFlags.formReferrers, formReferrers.size > 0);
    const owner = formOwner(element);
    if (owner !== (data.associatedForm ?? null)) {
        data.associatedForm = owner;
        customCallback(element, "formAssociatedCallback", [owner]);
    }
    const disabled = mh.controlDisabled(element);
    if (disabled !== !!data.associatedDisabled) {
        data.associatedDisabled = disabled;
        customCallback(element, "formDisabledCallback", [disabled]);
    }
};
const syncFormReferrers = () => {
    for (const element of Array.from(formReferrers))
        syncFormAssociation(element);
};
const customDefinitionFor = (element, is = mh.getAttribute(element, "is")) => {
    if (!mh.isHtml(element))
        return null;
    const localName = mh.localName(element);
    const cls = customElementRegistry.get(localName.includes("-") ? localName : state(element).customIsValue ?? is);
    const definition = cls && customElementDefinitions.get(cls);
    return definition && definition.localName === localName ? definition : null;
};
const constructCustomElement = (element, definition, parsing = false) => {
    const data = state(element);
    data.customState = "precustomized";
    data.customDefinition = definition;
    const owner = mh.ownerDocument(element);
    const entry = { element, used: false };
    definition.stack.push(entry);
    try {
        const result = Reflect.construct(definition.cls, []);
        if (result !== element || !entry.used)
            throw new TypeError("The custom element constructor returned a different object.");
        if (definition.name === definition.localName && !mh.untouchedElement(element, owner, definition.localName))
            throw domException("The constructor returned an invalid element.", "NotSupportedError");
        customized(element, data);
        if (parsing)
            data.parserAttributes = new Map(mh.attributes(element).filter(attr => mh.attributeNamespace(attr) === null)
                .map(attr => [mh.attributeLocalName(attr), mh.getText(attr)]));
        return element;
    } catch (error) {
        data.customState = "failed";
        reportError(error);
        if (definition.name !== definition.localName)
            return element;
        const failed = mh.createElement(definition.localName, owner);
        Object.setPrototypeOf(failed, htmlClasses.HTMLUnknownElement.prototype);
        state(failed).customState = "failed";
        return failed;
    } finally {
        definition.stack.pop();
    }
};
const reportConnection = (element, definition) => {
    if (mh.connectionChanged(element, true) && definition.callbacks.connectedCallback)
        enqueueReaction(element, definition.callbacks.connectedCallback, noArguments);
    if (definition.formAssociated)
        syncFormAssociation(element);
};
const upgrade = (element) => {
    const data = state(element);
    const definition = data.customDefinition || customDefinitionFor(element);
    if (!definition || data.customState === "failed" || data.customState === "precustomized")
        return;
    if (data.customState !== "custom") {
        data.customState = "precustomized";
        data.customDefinition = definition;
        const reactions = [];
        for (const attr of mh.attributes(element)) {
            const name = mh.attributeLocalName(attr);
            if (definition.observed.includes(name))
                reactions.push([name, null, mh.getText(attr), mh.attributeNamespace(attr)]);
        }
        const entry = { element, used: false };
        definition.stack.push(entry);
        try {
            const result = Reflect.construct(definition.cls, []);
            if (result !== element || !entry.used)
                throw new TypeError("The custom element constructor returned a different object.");
            customized(element, data);
        } catch (error) {
            data.customState = "failed";
            reportError(error);
        } finally {
            definition.stack.pop();
        }
        if (data.customState !== "custom")
            return;
        for (const arguments_ of reactions)
            customCallback(element, "attributeChangedCallback", arguments_);
    }
    reportConnection(element, definition);
};
function* shadowIncludingElements(node) {
    const candidates = (mh.nodeType(node) === 1 ? [node] : []).concat(mh.queryAll(node, "*"));
    for (const element of candidates) {
        yield element;
        const root = mh.shadowRoot(element);
        if (root)
            yield* shadowIncludingElements(root);
    }
}

const upgradeAll = elements => {
    if (!elements)
        return;
    for (const element of elements) {
        const rendered = mh.shadowRoot(element);
        upgrade(element);
        const root = rendered ? null : mh.shadowRoot(element);
        if (root)
            upgradeAll(mh.customElements(root, true, extendsBuiltInElements));
    }
};
const connected = (node, upgradeDetached = false) => {
    if (!node || !customElementsPresent)
        return;
    if (formReferrers.size)
        syncFormReferrers();
    if (!upgradeDetached && !node.isConnected) {
        if (formAssociatedDefined) {
            for (const element of mh.customElements(node, false, false) || [])
                syncFormAssociation(element);
        }
        return;
    }
    const elements = mh.customElements(node, false, extendsBuiltInElements);
    if (!elements)
        return;
    if (mh.ownerDocument(node) === document) {
        if (reactionQueue) {
            for (const element of elements) {
                const { customState, customDefinition } = state(element);
                if (customState === "custom")
                    reportConnection(element, customDefinition);
                else
                    enqueueReaction(element, upgradeAll, [[element]]);
            }
        } else
            upgradeAll(elements);
        return;
    }
    for (const element of elements) {
        if (state(element).customState === "custom")
            upgrade(element);
    }
};
const adopted = (node, former, destination) => {
    if (!customElementsPresent)
        return;
    for (const element of mh.customElements(node, false, extendsBuiltInElements) || []) {
        if (state(element).customState === "custom")
            customCallback(element, "adoptedCallback", [former, destination]);
    }
};
const disconnected = (node) => {
    if (topLayerOccupied()) {
        for (const dialog of modalDialogs.slice()) {
            if (!dialog.isConnected || node === dialog || node && node.contains(dialog))
                forgetModal(dialog);
        }
        for (const popover of Array.from(openPopovers.keys())) {
            if (!popover.isConnected || node === popover || node && node.contains(popover))
                hidePopover(popover, false, false);
        }
        if (fullscreenElements.length)
            removeFullscreen(node);
    }
    if (!node || !customElementsPresent)
        return;
    for (const element of mh.customElements(node, false, extendsBuiltInElements) || []) {
        if (mh.connectionChanged(element, false))
            customCallback(element, "disconnectedCallback");
        if (formAssociatedDefined)
            syncFormAssociation(element);
    }
    if (formReferrers.size)
        syncFormReferrers();
};
const constructorProbe = { construct: () => ({}) };
const noteCustomDefinition = ({ name, localName, observed, formAssociated }) => {
    customElementsPresent = true;
    extendsBuiltInElements ||= localName !== name;
    mh.mutationFlag(mutationFlags.builtInElements, extendsBuiltInElements);
    mh.mutationFlag(mutationFlags.customElements, true);
    if (observed.includes("style"))
        mh.mutationFlag(mutationFlags.styleAttribute, true);
    if (formAssociated) {
        formAssociatedDefined = true;
        mh.mutationFlag(mutationFlags.formAssociated, true);
    }
};
const customElements = {
    define(name, cls, options) {
        name = String(name);
        if (!customNameValid(name))
            throw domException("Invalid custom element name.", "SyntaxError");
        new (new Proxy(cls, constructorProbe));
        if (customElementRegistry.has(name) || customElementDefinitions.has(cls))
            throw domException("'" + name + "' has already been defined as a custom element", "NotSupportedError");
        const localName = options && options.extends !== undefined ? String(options.extends) : name;
        if (localName !== name && (!knownHtmlTags.has(localName) || localName.includes("-")))
            throw domException("The extended element is not supported.", "NotSupportedError");
        const { prototype } = cls;
        const callbacks = {};
        for (const callback of ["connectedCallback", "disconnectedCallback", "attributeChangedCallback", "adoptedCallback"]) {
            const value = prototype[callback];
            if (value !== undefined && typeof value !== "function")
                throw new TypeError("Custom element callbacks must be functions.");
            callbacks[callback] = value;
        }
        const observedValue = callbacks.attributeChangedCallback ? cls.observedAttributes : undefined;
        const observed = observedValue === undefined ? [] : Array.from(observedValue, String);
        const disabledValue = cls.disabledFeatures;
        const disabledFeatures = disabledValue === undefined ? [] : Array.from(disabledValue, String);
        const formAssociated = !!cls.formAssociated;
        if (formAssociated) {
            for (const callback of ["formAssociatedCallback", "formResetCallback", "formDisabledCallback"]) {
                const value = prototype[callback];
                if (value !== undefined && typeof value !== "function")
                    throw new TypeError("Custom element callbacks must be functions.");
                callbacks[callback] = value;
            }
        }
        const definition = {
            name, localName, cls, prototype, callbacks, observed, formAssociated, stack: [], reactions: mh.defineReactions(observed, callbacks.attributeChangedCallback, callbacks.connectedCallback, callbacks.disconnectedCallback),
            disableInternals: disabledFeatures.includes("internals"), disableShadow: disabledFeatures.includes("shadow"),
        };
        customElementRegistry.set(name, cls);
        noteCustomDefinition(definition);
        customElementDefinitions.set(cls, definition);
        for (const element of mh.customElements(document, true, extendsBuiltInElements) || []) {
            if (customDefinitionFor(element)?.name === name)
                upgrade(element);
        }
        const waiters = customElementWaiters.get(name);
        if (waiters) {
            customElementWaiters.delete(name);
            waiters.forEach((resolve) => resolve(cls));
        }
    },
    get(name) { return customElementRegistry.get(String(name)); },
    whenDefined(name) {
        name = String(name);
        if (!customNameValid(name))
            return Promise.reject(domException("Invalid custom element name.", "SyntaxError"));
        if (customElementRegistry.has(name))
            return Promise.resolve(customElementRegistry.get(name));
        return new Promise((resolve) => {
            const list = customElementWaiters.get(name) || [];
            list.push(resolve);
            customElementWaiters.set(name, list);
        });
    },
    upgrade(root) { upgradeAll(mh.customElements(root, false, extendsBuiltInElements)); },
    getName(cls) { const definition = customElementDefinitions.get(cls); return definition ? definition.name : null; },
};

mh.registerCustomElements((element, is, phase, names) => {
    if (phase === 2) {
        connected(element);
    } else if (phase === 0) {
        state(element).customIsValue = is || null;
        if (is)
            mh.noteCustomElement(element);
        const definition = customDefinitionFor(element, is);
        if (definition)
            return constructCustomElement(element, definition, true);
    } else {
        const data = state(element), definition = data.customDefinition;
        const existing = data.parserAttributes;
        delete data.parserAttributes;
        if (data.customState === "custom") {
            const reactions = [];
            for (const name of new Set(names)) {
                const attribute = mh.attributeSnapshot(element, name, null);
                if (attribute && definition.observed.includes(attribute[0]))
                    reactions.push([attribute[0], existing?.get(attribute[0]) ?? null, attribute[2], attribute[1]]);
            }
            for (const arguments_ of reactions)
                customCallback(element, "attributeChangedCallback", arguments_);
        }
    }
    return element;
}, customAttributeChanged, reportError);

let readyState = "loading";
let activeElement = null;
let frameFocused = false;
let windowFocus = null;
const unfocusElement = (element, related) => {
    activeElement = null;
    mh.focusControl(element, false);
    dispatch(element, trustEvent(new FocusEvent("blur", { composed: true, view: global, relatedTarget: related })));
    dispatch(element, trustEvent(new FocusEvent("focusout", { bubbles: true, composed: true, view: global, relatedTarget: related })));
};
let currentScript = null;
let document = null;
const baseAddress = () => document.baseURI;
const resolveAddress = address => mh.resolve(address);

)js"
#include "script/data_prelude.inc"
R"js(class DOMStringList {
    constructor(key, values) {
        if (key !== stringListKey)
            throw new TypeError("Illegal constructor");
        values.forEach((value, index) => Object.defineProperty(this, index, { value, enumerable: true, configurable: true }));
        stringLists.set(this, values);
    }
    get length() { return stringListValues(this).length; }
    item(index) { return stringListValues(this)[index >>> 0] ?? null; }
    contains(value) { return stringListValues(this).includes(`${value}`); }
}
const stringListKey = Symbol();
const stringLists = new WeakMap();
const stringListValues = list => {
    const values = stringLists.get(list);
    if (!values)
        throw illegalInvocation();
    return values;
};
Object.defineProperty(DOMStringList.prototype, Symbol.iterator, { value: Array.prototype.values, writable: true, configurable: true });
let ancestorOriginList = null;
const ancestorOrigins = () => {
    const origins = mh.ancestorOrigins();
    if (!ancestorOriginList || ancestorOriginList.length !== origins.length)
        ancestorOriginList = new DOMStringList(stringListKey, origins);
    return ancestorOriginList;
};
const Location = interfaceObject("Location");
const location = Object.create(Location.prototype);
const navigateLocation = (value, replace = false) => {
    if (!mh.frameNavigate(mh.currentFrameId(), `${value}`, replace))
        throw frameSecurityError();
};
const locationURL = (receiver) => {
    if (receiver !== location)
        throw illegalInvocation();
    return new URL(mh.href());
};
let currentLocation = null;
let currentHref = null;
const readLocation = (receiver) => {
    if (receiver !== location)
        throw illegalInvocation();
    const href = mh.href();
    if (href !== currentHref) {
        currentLocation = new URL(href);
        currentHref = href;
    }
    return currentLocation;
};
const locationPart = (receiver, part, value) => {
    const url = locationURL(receiver);
    url[part] = value;
    navigateLocation(url.href);
};
Object.defineProperties(location, Object.fromEntries(Object.entries(Object.getOwnPropertyDescriptors({
    valueOf: Object.prototype.valueOf,
    get ancestorOrigins() {
        if (this !== location)
            throw illegalInvocation();
        mh.href();
        return ancestorOrigins();
    },
    get href() { return readLocation(this).href; },
    set href(value) { locationURL(this); navigateLocation(value); },
    get origin() { return readLocation(this).origin; },
    get protocol() { return readLocation(this).protocol; },
    set protocol(value) {
        const url = locationURL(this);
        const scheme = `${value}`.replace(/[\t\n\r]/g, "").split(":", 1)[0];
        if (!/^[a-z][a-z0-9+.-]*$/i.test(scheme))
            throw domException("The protocol is not valid.", "SyntaxError");
        url.protocol = scheme;
        if (/^https?:$/.test(url.protocol))
            navigateLocation(url.href);
    },
    get host() { return readLocation(this).host; },
    set host(value) { locationPart(this, "host", value); },
    get hostname() { return readLocation(this).hostname; },
    set hostname(value) { locationPart(this, "hostname", value); },
    get port() { return readLocation(this).port; },
    set port(value) { locationPart(this, "port", value); },
    get pathname() { return readLocation(this).pathname; },
    set pathname(value) { locationPart(this, "pathname", value); },
    get search() { return readLocation(this).search; },
    set search(value) { locationPart(this, "search", value); },
    get hash() { return readLocation(this).hash; },
    set hash(value) {
        const url = locationURL(this);
        const previous = url.hash;
        url.hash = value;
        if (url.hash === previous)
            return;
        navigateLocation(url.hash ? url.href : `${url.href}#`);
    },
    assign(url) { locationURL(this); navigateLocation(url); },
    reload() { locationURL(this); mh.reload(); },
    replace(url) { locationURL(this); navigateLocation(url, true); },
    toString() { return readLocation(this).href; },
})).map(([name, descriptor]) => [name, Object.assign(descriptor, { enumerable: name !== "valueOf", configurable: false }, "value" in descriptor ? { writable: false } : {})])));
Object.defineProperty(location, Symbol.toPrimitive, { value: undefined, writable: false, enumerable: false, configurable: false });

let historyState = null;
let historyVersion = -1;
const readHistoryState = () => {
    const version = mh.historyState();
    if (historyVersion !== version) {
        const graph = mh.historyState(true);
        historyState = graph === undefined ? null : unpackPortMessage(graph, []).data;
        historyVersion = version;
    }
    return historyState;
};
const changeHistory = (count, data, url, replace) => {
    if (count < 2)
        throw new TypeError("The history state and its title are required.");
    const { graph } = preparePortMessage(data, [], DOMException);
    url = url === undefined || url === null ? "" : `${url}`;
    mh.pushState(url === "" ? null : url, replace, graph);
};
const history = {
    get length() { return mh.history(); },
    get state() { return readHistoryState(); },
    get scrollRestoration() { return mh.scrollRestoration() ? "manual" : "auto"; },
    set scrollRestoration(value) {
        value = `${value}`;
        if (value === "auto" || value === "manual")
            mh.scrollRestoration(value === "manual");
    },
    pushState(data, unused, url = null) { changeHistory(arguments.length, data, url, false); },
    replaceState(data, unused, url = null) { changeHistory(arguments.length, data, url, true); },
    back() { mh.history(-1); },
    forward() { mh.history(1); },
    go(delta) { mh.history(Number(delta) || 0); },
};
class History { constructor() { throw new TypeError("Illegal constructor"); } }
Object.defineProperties(History.prototype, Object.getOwnPropertyDescriptors(history));
for (const name of Object.keys(history))
    delete history[name];
Object.setPrototypeOf(history, History.prototype);
Object.defineProperty(History.prototype, Symbol.toStringTag, { configurable: true, value: "History" });

const platformInstances = new WeakSet();
const platformReceiver = (receiver) => {
    if (!platformInstances.has(receiver))
        throw illegalInvocation();
};
const platformInstance = (constructor) => {
    const instance = Object.create(constructor.prototype);
    platformInstances.add(instance);
    return instance;
};
const definePlatformMembers = (target, members) => {
    for (const [name, descriptor] of Object.entries(Object.getOwnPropertyDescriptors(members)))
        Object.defineProperty(target, name, Object.assign(descriptor, { enumerable: true, configurable: true }));
};
const emptyArrayInterface = (name) => {
    const constructor = interfaceObject(name);
    definePlatformMembers(constructor.prototype, {
        get length() { platformReceiver(this); return 0; },
        item(index) {
            platformReceiver(this);
            if (!arguments.length)
                throw new TypeError(`Failed to execute 'item' on '${name}': 1 argument required, but only 0 present.`);
            return null;
        },
        namedItem(itemName) {
            platformReceiver(this);
            if (!arguments.length)
                throw new TypeError(`Failed to execute 'namedItem' on '${name}': 1 argument required, but only 0 present.`);
            return null;
        },
    });
    Object.defineProperty(constructor.prototype, Symbol.iterator, { value: Array.prototype.values, writable: true, configurable: true });
    return constructor;
};
const PluginArray = emptyArrayInterface("PluginArray");
definePlatformMembers(PluginArray.prototype, { refresh() { platformReceiver(this); } });
const MimeTypeArray = emptyArrayInterface("MimeTypeArray");

const userAgent = mh.userAgent();
const navigatorLanguages = Object.freeze(mh.acceptLanguage().split(",").map(range => range.split(";")[0].trim()));
const navigatorPlugins = platformInstance(PluginArray);
const navigatorMimeTypes = platformInstance(MimeTypeArray);
const Navigator = interfaceObject("Navigator");
definePlatformMembers(Navigator.prototype, {
    get userAgent() { platformReceiver(this); return userAgent; },
    get appVersion() { platformReceiver(this); return userAgent.replace(/^Mozilla\//, ""); },
    get appName() { platformReceiver(this); return "Netscape"; },
    get appCodeName() { platformReceiver(this); return "Mozilla"; },
    get product() { platformReceiver(this); return "Gecko"; },
    get productSub() { platformReceiver(this); return "20030107"; },
    get vendor() { platformReceiver(this); return /Chrome\//.test(userAgent) ? "Google Inc." : "Apple Computer, Inc."; },
    get vendorSub() { platformReceiver(this); return ""; },
    get platform() { platformReceiver(this); return userAgent.match(/X11; ([^);]+)/)?.[1] ?? (/iPad/.test(userAgent) ? "iPad" : "iPhone"); },
    get language() { platformReceiver(this); return navigatorLanguages[0]; },
    get languages() { platformReceiver(this); return navigatorLanguages; },
    get onLine() { platformReceiver(this); return true; },
    get cookieEnabled() { platformReceiver(this); return true; },
    get doNotTrack() { platformReceiver(this); return null; },
    get hardwareConcurrency() { platformReceiver(this); return 1; },
    get maxTouchPoints() { platformReceiver(this); return 5; },
    get webdriver() { platformReceiver(this); return false; },
    get pdfViewerEnabled() { platformReceiver(this); return false; },
    get plugins() { platformReceiver(this); return navigatorPlugins; },
    get mimeTypes() { platformReceiver(this); return navigatorMimeTypes; },
    javaEnabled() { platformReceiver(this); return false; },
    sendBeacon(url, data) {
        platformReceiver(this);
        if (!arguments.length)
            throw new TypeError("Failed to execute 'sendBeacon' on 'Navigator': 1 argument required, but only 0 present.");
        const address = new URL(`${url}`, document.baseURI);
        if (address.protocol !== "http:" && address.protocol !== "https:")
            throw new TypeError("Beacons are only supported over HTTP(S).");
        if (data instanceof ReadableStream)
            throw new TypeError("A beacon cannot have a stream body.");
        const init = { method: "POST", body: data ?? null, keepalive: true, credentials: "include" };
        const request = new Request(address, init);
        const type = request.headers.get("content-type");
        const { source } = bodyState(request);
        const size = source === null ? 0 : typeof source === "string" ? utf8Encode(source).byteLength : source.byteLength;
        if (keepaliveBytes + size > keepaliveQuota)
            return false;
        const plain = type === null || /^(?:application\/x-www-form-urlencoded|multipart\/form-data|text\/plain) *(?:;|$)/i.test(type);
        fetchResource(plain ? new Request(request, { mode: "no-cors" }) : request, undefined, "").catch(() => {});
        return true;
    },
});
const navigator = platformInstance(Navigator);
const platformPromise = (receiver, action) => {
    try {
        platformReceiver(receiver);
        return Promise.resolve(action());
    } catch (error) {
        return Promise.reject(error);
    }
};
const StorageManager = interfaceObject("StorageManager");
definePlatformMembers(StorageManager.prototype, {
    estimate() {
        return platformPromise(this, () => {
            const estimate = mh.storageEstimate();
            if (estimate === null)
                throw new TypeError("The origin of the document is opaque.");
            return { quota: estimate[1], usage: estimate[0] };
        });
    },
    persisted() { return platformPromise(this, () => false); },
    persist() { return platformPromise(this, () => false); },
});
const storageManager = platformInstance(StorageManager);
const permissionNames = ["accelerometer", "background-fetch", "bluetooth", "camera", "display-capture", "geolocation", "gyroscope", "magnetometer",
    "microphone", "midi", "nfc", "notifications", "push", "screen-wake-lock", "speaker-selection", "storage-access"];
const permissionStatusState = new WeakMap();
const PermissionStatus = interfaceObject("PermissionStatus", EventTarget);
const permissionStatusBrand = value => {
    const state = permissionStatusState.get(value);
    if (!state)
        throw illegalInvocation();
    return state;
};
definePlatformMembers(PermissionStatus.prototype, {
    get state() { return permissionStatusBrand(this).state; },
    get name() { return permissionStatusBrand(this).name; },
    get onchange() { return permissionStatusBrand(this).handler; },
    set onchange(value) {
        const state = permissionStatusBrand(this);
        if (state.handler)
            removeListener.call(this, "change", state.handler);
        state.handler = typeof value === "function" ? value : null;
        if (state.handler)
            addListener.call(this, "change", state.handler);
    },
});
const Permissions = interfaceObject("Permissions");
definePlatformMembers(Permissions.prototype, {
    query(descriptor) {
        return platformPromise(this, () => {
            if (!arguments.length)
                throw new TypeError("Failed to execute 'query' on 'Permissions': 1 argument required, but only 0 present.");
            if (descriptor !== undefined && descriptor !== null && typeof descriptor !== "object" && typeof descriptor !== "function")
                throw new TypeError("Failed to execute 'query' on 'Permissions': The provided value is not of type 'PermissionDescriptor'.");
            const value = descriptor?.name;
            if (value === undefined)
                throw new TypeError("Failed to execute 'query' on 'Permissions': required member name is undefined.");
            const name = String(value);
            if (!permissionNames.includes(name))
                throw new TypeError(`Failed to execute 'query' on 'Permissions': The provided value '${name}' is not a valid enum value of type PermissionName.`);
            if (devicePermissions.has(name))
                return queryDevicePermission(name);
            throw domException("Permissions::query does not support this API", "NotSupportedError");
        });
    },
});
const permissions = platformInstance(Permissions);
definePlatformMembers(Navigator.prototype, {
    get permissions() { platformReceiver(this); return permissions; },
    getGamepads() { platformReceiver(this); return []; },
});
if (windowSecureContext)
    definePlatformMembers(Navigator.prototype, { get storage() { platformReceiver(this); return storageManager; } });

const clipboardItemState = new WeakMap();
const clipboardItemData = item => {
    const data = clipboardItemState.get(item);
    if (!data)
        throw illegalInvocation();
    return data;
};
class ClipboardItem {
    constructor(items, options) {
        const entries = new Map(Object.entries(items ?? {}));
        if (!entries.size)
            throw new TypeError("Failed to construct 'ClipboardItem': Empty dictionary argument");
        clipboardItemState.set(this, {
            entries,
            types: Object.freeze([...entries.keys()]),
            presentationStyle: options?.presentationStyle === undefined ? "unspecified" : `${options.presentationStyle}`,
        });
    }
    static supports(type) { return `${type}`.toLowerCase() === "text/plain"; }
    get types() { return clipboardItemData(this).types; }
    get presentationStyle() { return clipboardItemData(this).presentationStyle; }
    getType(type) {
        const { entries } = clipboardItemData(this);
        type = `${type}`;
        if (!entries.has(type))
            return Promise.reject(domException(`The type '${type}' was not found.`, "NotFoundError"));
        return Promise.resolve(entries.get(type)).then(value => blobState.has(value) ? value : new Blob([`${value}`], { type }));
    }
}
const writeClipboardText = text => {
    if (!mh.dialog(clipboardDialog.write, text, ""))
        throw domException("Write permission denied.", "NotAllowedError");
};
const readClipboardText = () => {
    const text = mh.dialog(clipboardDialog.read, "", "");
    if (text === null)
        throw domException("Read permission denied.", "NotAllowedError");
    return text;
};
const Clipboard = interfaceObject("Clipboard", EventTarget);
definePlatformMembers(Clipboard.prototype, {
    writeText(data) {
        return platformPromise(this, () => {
            if (!arguments.length)
                throw new TypeError("Failed to execute 'writeText' on 'Clipboard': 1 argument required, but only 0 present.");
            writeClipboardText(`${data}`);
        });
    },
    readText() { return platformPromise(this, readClipboardText); },
    write(data) {
        return platformPromise(this, () => {
            const [item] = Array.from(data ?? []);
            if (!(item instanceof ClipboardItem))
                throw new TypeError("Failed to execute 'write' on 'Clipboard': The provided value is not a sequence of 'ClipboardItem'.");
            if (!item.types.includes("text/plain"))
                throw domException(`Type ${item.types[0]} not supported on write.`, "NotAllowedError");
            return item.getType("text/plain").then(blob => blob.text()).then(writeClipboardText);
        });
    },
    read() {
        return platformPromise(this, () => [new ClipboardItem({ "text/plain": new Blob([readClipboardText()], { type: "text/plain" }) })]);
    },
});
const clipboard = platformInstance(Clipboard);
if (windowSecureContext)
    definePlatformMembers(Navigator.prototype, { get clipboard() { platformReceiver(this); return clipboard; } });

const viewport = () => mh.viewport();
const ScreenOrientation = interfaceObject("ScreenOrientation", EventTarget);
const screenOrientation = platformInstance(ScreenOrientation);
let screenOrientationHandler = null;
const screenOrientationTypes = ["portrait-primary", "landscape-primary", "portrait-secondary", "landscape-secondary"];
definePlatformMembers(ScreenOrientation.prototype, {
    get type() { platformReceiver(this); return screenOrientationTypes[viewport()[5]]; },
    get angle() { platformReceiver(this); return viewport()[6]; },
    get onchange() { platformReceiver(this); return screenOrientationHandler; },
    set onchange(value) {
        platformReceiver(this);
        if (screenOrientationHandler)
            removeListener.call(this, "change", screenOrientationHandler);
        screenOrientationHandler = typeof value === "function" ? value : null;
        if (screenOrientationHandler)
            addListener.call(this, "change", screenOrientationHandler);
    },
    lock(orientation) {
        try {
            platformReceiver(this);
        } catch (error) {
            return Promise.reject(error);
        }
        return Promise.reject(domException("Screen orientation locking is not supported.", "NotSupportedError"));
    },
    unlock() { platformReceiver(this); },
});
const VisualViewport = interfaceObject("VisualViewport", EventTarget);
const visualViewport = platformInstance(VisualViewport);
const visualViewportHandlers = new Map();
const visualViewportMembers = {
    get offsetLeft() { platformReceiver(this); return 0; },
    get offsetTop() { platformReceiver(this); return 0; },
    get pageLeft() { platformReceiver(this); return mh.scrollPosition()[0]; },
    get pageTop() { platformReceiver(this); return mh.scrollPosition()[1]; },
    get width() { platformReceiver(this); return mh.visualViewport()[1]; },
    get height() { platformReceiver(this); return mh.visualViewport()[2]; },
    get scale() { platformReceiver(this); return mh.visualViewport()[0]; },
};
for (const type of ["resize", "scroll", "scrollend"]) {
    Object.defineProperty(visualViewportMembers, "on" + type, {
        enumerable: true,
        get() { platformReceiver(this); return visualViewportHandlers.get(type) ?? null; },
        set(value) {
            platformReceiver(this);
            const previous = visualViewportHandlers.get(type);
            if (previous)
                removeListener.call(this, type, previous);
            visualViewportHandlers.set(type, typeof value === "function" ? value : null);
            if (typeof value === "function")
                addListener.call(this, type, value);
        },
    });
}
definePlatformMembers(VisualViewport.prototype, visualViewportMembers);
let observedVisualViewport = null;
const observeVisualViewport = () => {
    observedVisualViewport ??= mh.visualViewport();
    return visualViewport;
};
const notifyVisualViewport = () => {
    if (!observedVisualViewport)
        return;
    const current = mh.visualViewport();
    if (current.every((value, index) => value === observedVisualViewport[index]))
        return;
    observedVisualViewport = current;
    const event = new Event("resize");
    trustEvent(event);
    dispatch(visualViewport, event);
};
const Screen = interfaceObject("Screen");
definePlatformMembers(Screen.prototype, {
    get width() { platformReceiver(this); return viewport()[3]; },
    get height() { platformReceiver(this); return viewport()[4]; },
    get availWidth() { platformReceiver(this); return viewport()[3]; },
    get availHeight() { platformReceiver(this); return viewport()[4]; },
    get colorDepth() { platformReceiver(this); return 24; },
    get pixelDepth() { platformReceiver(this); return 24; },
    get orientation() { platformReceiver(this); return screenOrientation; },
});
const screen = platformInstance(Screen);
class BarProp { constructor() { throw new TypeError("Illegal constructor"); } }
Object.defineProperty(BarProp.prototype, Symbol.toStringTag, { configurable: true, value: "BarProp" });
definePlatformMembers(BarProp.prototype, { get visible() { platformReceiver(this); return !mh.isPopup(); } });

const storageAreas = new WeakMap();
const storageToken = Symbol();
const storageArea = storage => {
    if (!storageAreas.has(storage))
        throw new TypeError("Invalid Storage receiver.");
    return storageAreas.get(storage);
};
const storageString = value => `${value}`;
const storageChange = (session, command, key, value) => {
    let oldValue;
    try {
        oldValue = mh.storage(session, command, key, value);
    } catch (error) {
        throw error.name === "QuotaExceededError" ? new QuotaExceededError(error.message) : error;
    }
    if (oldValue !== undefined)
        mh.storageNotify(session, key, oldValue, value);
};
class Storage {
    constructor(token) {
        if (token !== storageToken)
            throw new TypeError("Illegal constructor.");
    }
    get length() { return mh.storage(storageArea(this), 0); }
    key(index) {
        if (!arguments.length) throw new TypeError("Expected an index.");
        const session = storageArea(this);
        return mh.storage(session, 1, index >>> 0);
    }
    getItem(key) {
        if (!arguments.length) throw new TypeError("Expected a storage key.");
        const session = storageArea(this);
        return mh.storage(session, 2, storageString(key));
    }
    setItem(key, value) {
        if (arguments.length < 2) throw new TypeError("Expected a storage key and value.");
        const session = storageArea(this);
        storageChange(session, 3, storageString(key), storageString(value));
    }
    removeItem(key) {
        if (!arguments.length) throw new TypeError("Expected a storage key.");
        const session = storageArea(this);
        storageChange(session, 4, storageString(key), null);
    }
    clear() { storageChange(storageArea(this), 5, null, null); }
}
const storageProxy = session => {
    const target = new Storage(storageToken);
    const named = key => typeof key === "string" && !(key in target);
    const proxy = new Proxy(target, {
        get(target, key, receiver) {
            return named(key) ? Storage.prototype.getItem.call(receiver, key) ?? undefined : Reflect.get(target, key, receiver);
        },
        set(target, key, value, receiver) {
            if (!named(key))
                return Reflect.set(target, key, value, receiver);
            Storage.prototype.setItem.call(proxy, key, value);
            return true;
        },
        deleteProperty(target, key) {
            if (!named(key))
                return Reflect.deleteProperty(target, key);
            Storage.prototype.removeItem.call(proxy, key);
            return true;
        },
        has(target, key) {
            return Reflect.has(target, key) || named(key) && Storage.prototype.getItem.call(proxy, key) !== null;
        },
        ownKeys(target) {
            const keys = Reflect.ownKeys(target);
            return keys.concat(mh.storage(session, 6).filter(named));
        },
        getOwnPropertyDescriptor(target, key) {
            if (!named(key))
                return Reflect.getOwnPropertyDescriptor(target, key);
            const value = Storage.prototype.getItem.call(proxy, key);
            return value === null ? undefined : { value, writable: true, enumerable: true, configurable: true };
        },
        defineProperty(target, key, descriptor) {
            if (!named(key))
                return Reflect.defineProperty(target, key, descriptor);
            if (!("value" in descriptor))
                return false;
            Storage.prototype.setItem.call(proxy, key, descriptor.value);
            return true;
        },
        preventExtensions() { return false; }
    });
    storageAreas.set(proxy, session);
    return proxy;
};
const localStorage = storageProxy(false);
const sessionStorage = storageProxy(true);
class StorageEvent extends Event {
    constructor(type, init = undefined) {
        if (!arguments.length)
            throw new TypeError("The event type is required.");
        super(type, init);
        init ||= {};
        eventInit(this, {
            key: init.key == null ? null : String(init.key), oldValue: init.oldValue == null ? null : String(init.oldValue),
            newValue: init.newValue == null ? null : String(init.newValue), url: init.url === undefined ? "" : String(init.url),
            storageArea: init.storageArea ?? null,
        });
    }
    initStorageEvent(type, bubbles = false, cancelable = false, key = null, oldValue = null, newValue = null, url = "", storageArea = null) {
        if (!arguments.length)
            throw new TypeError("The event type is required.");
        if (eventSlot(this).dispatching)
            return;
        initializeEvent(this, `${type}`, bubbles, cancelable);
        const text = value => value === null || value === undefined ? null : `${value}`;
        eventInit(this, { key: text(key), oldValue: text(oldValue), newValue: text(newValue), url: `${url}`, storageArea });
    }
}
eventFields(StorageEvent, ["key", "oldValue", "newValue", "url", "storageArea"]);
const scheduleStorageEvent = (session, key, oldValue, newValue, url) => {
    mh.setTimer(() => {
        const event = new StorageEvent("storage", { key, oldValue, newValue, url, storageArea: session ? sessionStorage : localStorage });
        trustEvent(event);
        dispatch(global, event);
    }, 0, false);
};
mh.storageRegister(scheduleStorageEvent);

const fileListKey = Symbol();
const fileListState = new WeakMap();
class FileList {
    constructor(key, files) {
        if (key !== fileListKey)
            throw new TypeError("Illegal constructor");
        fileListState.set(this, files);
        for (let index = 0; index < files.length; ++index)
            Object.defineProperty(this, index, { configurable: true, enumerable: true, value: files[index] });
    }
    get length() { return fileListState.get(this).length; }
    item(index) {
        if (!arguments.length)
            throw new TypeError("A file index is required");
        return fileListState.get(this)[index >>> 0] ?? null;
    }
    [Symbol.iterator]() { return fileListState.get(this).values(); }
}
Object.defineProperty(FileList.prototype, Symbol.toStringTag, { configurable: true, value: "FileList" });

const dataTransferState = new WeakMap();
const dataTransferItemState = new WeakMap();
const dataTransferKey = Symbol();
const dataTransferBrand = value => {
    const state = dataTransferState.get(value);
    if (!state)
        throw illegalInvocation();
    return state;
};
const dataTransferItemBrand = value => {
    const state = dataTransferItemState.get(value);
    if (!state)
        throw illegalInvocation();
    return state;
};
const dataTransferFormat = format => {
    format = String(format).toLowerCase();
    return format === "text" ? "text/plain" : format === "url" ? "text/uri-list" : format;
};
const dataTransferChanged = store => {
    store.types = null;
    store.files = null;
    const list = store.list;
    for (let index = 0; index < Math.max(store.indexed, store.items.length); ++index) {
        if (index < store.items.length)
            Object.defineProperty(list, index, { configurable: true, enumerable: true, value: store.items[index] });
        else
            delete list[index];
    }
    store.indexed = store.items.length;
};
const removeDataTransferItem = (store, index) => {
    const [item] = store.items.splice(index, 1);
    dataTransferItemState.get(item).store = null;
};
class DataTransferItem {
    constructor(key) {
        if (key !== dataTransferKey)
            throw new TypeError("Illegal constructor");
    }
    get kind() {
        const state = dataTransferItemBrand(this);
        return state.store ? state.kind : "";
    }
    get type() {
        const state = dataTransferItemBrand(this);
        return state.store ? state.type : "";
    }
    getAsString(callback) {
        const state = dataTransferItemBrand(this);
        if (callback === null || callback === undefined || !state.store || state.kind !== "string")
            return;
        if (typeof callback !== "function")
            throw new TypeError("Failed to execute 'getAsString' on 'DataTransferItem': parameter 1 is not of type 'Function'.");
        const data = state.data;
        setTimeout(() => callback(data), 0);
    }
    getAsFile() {
        const state = dataTransferItemBrand(this);
        return state.store && state.kind === "file" ? state.data : null;
    }
    webkitGetAsEntry() {
        dataTransferItemBrand(this);
        return null;
    }
}
const createDataTransferItem = (store, kind, type, data) => {
    const item = new DataTransferItem(dataTransferKey);
    dataTransferItemState.set(item, { store, kind, type, data });
    store.items.push(item);
    dataTransferChanged(store);
    return item;
};
class DataTransferItemList {
    constructor(key) {
        if (key !== dataTransferKey)
            throw new TypeError("Illegal constructor");
    }
    get length() { return dataTransferBrand(this).items.length; }
    add(data, type) {
        const store = dataTransferBrand(this);
        if (!arguments.length)
            throw new TypeError("Failed to execute 'add' on 'DataTransferItemList': 1 argument required, but only 0 present.");
        if (fileState.has(data))
            return createDataTransferItem(store, "file", data.type.toLowerCase(), data);
        if (arguments.length < 2)
            throw new TypeError("Failed to execute 'add' on 'DataTransferItemList': parameter 1 is not of type 'File'.");
        data = String(data);
        type = String(type).toLowerCase();
        if (store.items.some(item => dataTransferItemState.get(item).kind === "string" && dataTransferItemState.get(item).type === type))
            throw domException(`An item already exists for type '${type}'.`, "NotSupportedError");
        return createDataTransferItem(store, "string", type, data);
    }
    remove(index) {
        const store = dataTransferBrand(this);
        if (!arguments.length)
            throw new TypeError("Failed to execute 'remove' on 'DataTransferItemList': 1 argument required, but only 0 present.");
        index >>>= 0;
        if (index < store.items.length) {
            removeDataTransferItem(store, index);
            dataTransferChanged(store);
        }
    }
    clear() {
        const store = dataTransferBrand(this);
        while (store.items.length)
            removeDataTransferItem(store, store.items.length - 1);
        dataTransferChanged(store);
    }
    [Symbol.iterator]() { return dataTransferBrand(this).items.slice().values(); }
}
const dropEffects = ["none", "copy", "link", "move"];
const effectsAllowed = ["none", "copy", "copyLink", "copyMove", "link", "linkMove", "move", "all", "uninitialized"];
class DataTransfer {
    constructor() {
        const store = { items: [], indexed: 0, types: null, files: null, dropEffect: "none", effectAllowed: "none", list: new DataTransferItemList(dataTransferKey) };
        dataTransferState.set(this, store);
        dataTransferState.set(store.list, store);
    }
    get dropEffect() { return dataTransferBrand(this).dropEffect; }
    set dropEffect(value) {
        const store = dataTransferBrand(this);
        value = String(value);
        if (dropEffects.includes(value))
            store.dropEffect = value;
    }
    get effectAllowed() { return dataTransferBrand(this).effectAllowed; }
    set effectAllowed(value) {
        const store = dataTransferBrand(this);
        value = String(value);
        if (effectsAllowed.includes(value))
            store.effectAllowed = value;
    }
    get items() { return dataTransferBrand(this).list; }
    setDragImage(image, x, y) {
        dataTransferBrand(this);
        if (arguments.length < 3)
            throw new TypeError(`Failed to execute 'setDragImage' on 'DataTransfer': 3 arguments required, but only ${arguments.length} present.`);
        if (!(image instanceof Element))
            throw new TypeError("Failed to execute 'setDragImage' on 'DataTransfer': parameter 1 is not of type 'Element'.");
    }
    get types() {
        const store = dataTransferBrand(this);
        if (!store.types) {
            const types = [];
            let files = false;
            for (const item of store.items) {
                const state = dataTransferItemState.get(item);
                if (state.kind === "string")
                    types.push(state.type);
                else
                    files = true;
            }
            if (files)
                types.push("Files");
            store.types = Object.freeze(types);
        }
        return store.types;
    }
    getData(format) {
        const store = dataTransferBrand(this);
        if (!arguments.length)
            throw new TypeError("Failed to execute 'getData' on 'DataTransfer': 1 argument required, but only 0 present.");
        const raw = String(format).toLowerCase();
        const type = dataTransferFormat(raw);
        const item = store.items.find(entry => dataTransferItemState.get(entry).kind === "string" && dataTransferItemState.get(entry).type === type);
        if (!item)
            return "";
        const data = dataTransferItemState.get(item).data;
        if (raw !== "url")
            return data;
        return data.split(/\r?\n/).find(line => line && !line.startsWith("#")) ?? "";
    }
    setData(format, data) {
        const store = dataTransferBrand(this);
        if (arguments.length < 2)
            throw new TypeError(`Failed to execute 'setData' on 'DataTransfer': 2 arguments required, but only ${arguments.length} present.`);
        const type = dataTransferFormat(format);
        const index = store.items.findIndex(entry => dataTransferItemState.get(entry).kind === "string" && dataTransferItemState.get(entry).type === type);
        if (index >= 0)
            removeDataTransferItem(store, index);
        createDataTransferItem(store, "string", type, String(data));
    }
    clearData(format) {
        const store = dataTransferBrand(this);
        const type = format === undefined ? null : dataTransferFormat(format);
        for (let index = store.items.length - 1; index >= 0; --index) {
            const state = dataTransferItemState.get(store.items[index]);
            if (state.kind === "string" && (type === null || state.type === type))
                removeDataTransferItem(store, index);
        }
        dataTransferChanged(store);
    }
    get files() {
        const store = dataTransferBrand(this);
        if (!store.files)
            store.files = new FileList(fileListKey, store.items.map(item => dataTransferItemState.get(item)).filter(state => state.kind === "file").map(state => state.data));
        return store.files;
    }
}
class ClipboardEvent extends Event {
    constructor(type, init) {
        super(type, init);
        const clipboardData = init?.clipboardData ?? null;
        if (clipboardData !== null && !(clipboardData instanceof DataTransfer))
            throw new TypeError("Failed to construct 'ClipboardEvent': member clipboardData is not of type 'DataTransfer'.");
        eventInit(this, { clipboardData });
    }
}
eventFields(ClipboardEvent, ["clipboardData"]);
const clipboardDialog = { write: 3, read: 4, offer: 5 };
const controlSelectedText = control => {
    if (!control?.isConnected || (control.localName !== "input" && control.localName !== "textarea")
        || !selectionSupported(control) || control.type === "password")
        return "";
    const [start, end] = mh.controlSelection(control);
    return control.value.slice(start, end);
};
const selectedText = () => controlSelectedText(activeElement)
    || documentSelection(document).toString()
    || controlSelectedText(selectedControl);
const copySelection = () => {
    const text = selectedText();
    const clipboardData = new DataTransfer();
    const event = trustEvent(new ClipboardEvent("copy", { bubbles: true, cancelable: true, composed: true, clipboardData }));
    const target = activeElement || documentSelection(document).focusNode?.parentElement || document.body || document;
    const content = dispatch(target, event) ? text : clipboardData.getData("text/plain");
    return content !== "" && mh.dialog(clipboardDialog.write, content, "");
};
const offerSelectionCopy = () => {
    const text = documentSelection(document).toString();
    if (text.trim() !== "")
        mh.dialog(clipboardDialog.offer, text, "");
};

const constructingForms = new WeakSet();
const isHtmlForm = value => isNode(value) && mh.nodeType(value) === 1 && mh.isHtml(value) && mh.localName(value) === "form";
const formSource = (form, submitter) => {
    if (form !== undefined && !isHtmlForm(form))
        throw new TypeError("Expected an HTML form");
    validateSubmitter(form, submitter);
    return form ? collectForm(form, submitter) : [];
};
const collectForm = (form, submitter, encoding) => {
    if (constructingForms.has(form))
        throw domException("Form entries are already being constructed", "InvalidStateError");
    constructingForms.add(form);
    try {
        const formData = new FormData();
        formState(formData).list = formPairs(form, submitter, encoding).map(([name, value]) => [formString(name), typeof value === "string" ? formString(value) : value]);
        dispatch(form, trustEvent(new FormDataEvent("formdata", { bubbles: true, formData })));
        return formState(formData).list.map(pair => pair.slice());
    } finally {
        constructingForms.delete(form);
    }
};
class FormDataEvent extends Event {
    constructor(type, init) {
        super(type, init);
        if (!init || !formStates.has(init.formData)) throw new TypeError("Expected FormData");
        eventInit(this, { formData: init.formData });
    }
}
eventFields(FormDataEvent, ["formData"]);

const documentBody = source => {
    if (xmlDocument(source))
        return new XMLSerializer().serializeToString(source);
    return Array.from(source.childNodes, node => mh.nodeType(node) === 1 ? node.outerHTML : new XMLSerializer().serializeToString(node)).join("");
};
const responseDocuments = {
    serialize(body) {
        return isNode(body) && mh.nodeType(body) === 9
            ? { body: documentBody(body), type: !xmlDocument(body) ? "text/html;charset=UTF-8" : "application/xml;charset=UTF-8" } : null;
    },
    parse(bytes, contentType, override, html, address) {
        const parsed = mh.parseHtmlResponse(bytes, contentType, override, html);
        if (!parsed)
            return null;
        const [result, encoding, type] = parsed;
        const data = state(result);
        data.documentType = type;
        data.documentURL = address;
        data.characterSet = encoding.toLowerCase() === "utf-8" ? "UTF-8" : encoding;
        return result;
    },
};
)js"
#include "script/request_prelude.inc"
R"js(let frameCallbacks = [];
let frameTimer = 0;
let nextFrameId = 1;
let runningFrame = false;
const requestPresentation = () => {
    if (!runningFrame)
        ensureFrame();
};
const ensureFrame = () => {
    if (frameTimer)
        return;
    frameTimer = mh.setTimer(() => {
        frameTimer = 0;
        const now = mh.renderingTick();
        if (fullscreenEvents.length)
            dispatchFullscreenEvents();
        const callbacks = frameCallbacks;
        frameCallbacks = [];
        runningFrame = true;
        for (const entry of callbacks) {
            try {
                entry.callback(now);
            } catch (error) {
                reportError(error);
            }
            mh.runMicrotasks();
        }
        if (resizeObservers.size)
            deliverResizeObservers();
        if (geometryQueued)
            deliverIntersectionObservers();
        runningFrame = false;
        graphicsLibrary?.present();
    }, mh.documentVisible() ? 0 : 1000, false, false, true);
};
const rescheduleFrame = () => {
    if (!frameTimer)
        return;
    clearTimeout(frameTimer);
    frameTimer = 0;
    ensureFrame();
};
const requestAnimationFrame = (callback) => {
    const id = nextFrameId++;
    frameCallbacks.push({ id, callback });
    ensureFrame();
    return id;
};
const cancelAnimationFrame = (id) => { frameCallbacks = frameCallbacks.filter((entry) => entry.id !== id); };
const requestIdleCallback = (callback, options) => setTimeout(() => {
    const deadline = performance.now() + 15;
    callback({ didTimeout: false, timeRemaining: () => Math.max(0, deadline - performance.now()) });
}, options && options.timeout ? Math.min(options.timeout, 50) : 1);

const animationObjects = new Map();
const effectStates = new WeakMap();
const timelineOrigins = new WeakMap();
const nativeAnimationKey = {};
const animationOperations = Object.freeze({
    seek: 1, start: 2, rate: 3, play: 4, pause: 5, finish: 6, cancel: 7, timeline: 8, target: 9, retain: 10, release: 11, ready: 12, persist: 13,
});
const animationFinalizers = new FinalizationRegistry(({ id, key }) => {
    if (animationObjects.get(id)?.key === key) {
        animationObjects.delete(id);
        mh.animation(id, animationOperations.release);
    }
});
const animationState = (animation) => {
    const state = animationStates.get(animation);
    if (!state) throw new TypeError("Invalid Animation receiver.");
    return state;
};
const effectState = (effect) => {
    const state = effectStates.get(effect);
    if (!state) throw new TypeError("Invalid AnimationEffect receiver.");
    return state;
};
const nativeAnimationInfo = animation => mh.animation(animationState(animation).nativeId);
const animationNumber = value => {
    const number = +value;
    if (!Number.isFinite(number)) throw new TypeError("An animation time must be finite.");
    return number;
};
const animationChoice = (value, options) => {
    const result = `${value}`;
    if (!options.includes(result)) throw new TypeError("Invalid animation option.");
    return result;
};
class AnimationTimeline {
    constructor(key) {
        if (key !== nativeAnimationKey) throw new TypeError("Illegal constructor.");
    }
}
class DocumentTimeline extends AnimationTimeline {
    constructor(options = {}) {
        super(nativeAnimationKey);
        timelineOrigins.set(this, animationNumber(options?.originTime ?? 0));
    }
    get currentTime() {
        if (!timelineOrigins.has(this)) throw new TypeError("Invalid DocumentTimeline receiver.");
        return document.defaultView ? mh.now(true) - timelineOrigins.get(this) : null;
    }
    get duration() { return null; }
}
const documentTimeline = new DocumentTimeline();
const normalizeAnimationTiming = (options, previous = {}) => {
    if (typeof options === "number") options = { duration: options };
    options = options ?? {};
    const result = { delay: 0, endDelay: 0, fill: "auto", iterationStart: 0, iterations: 1,
        duration: "auto", direction: "normal", easing: "linear", ...previous };
    for (const key of ["delay", "endDelay"])
        if (options[key] !== undefined) result[key] = animationNumber(options[key]);
    for (const key of ["iterationStart", "iterations"])
        if (options[key] !== undefined) {
            const value = +options[key];
            if (value < 0 || Number.isNaN(value) || (key === "iterationStart" && !Number.isFinite(value)))
                throw new TypeError("Invalid iteration count.");
            result[key] = value;
        }
    if (options.duration !== undefined) {
        const value = options.duration === "auto" ? "auto" : +options.duration;
        if (typeof value === "number" && (value < 0 || Number.isNaN(value)))
            throw new TypeError("Invalid animation duration.");
        result.duration = value;
    }
    if (options.fill !== undefined) result.fill = animationChoice(options.fill, ["auto", "none", "forwards", "backwards", "both"]);
    if (options.direction !== undefined) result.direction = animationChoice(options.direction, ["normal", "reverse", "alternate", "alternate-reverse"]);
    if (options.easing !== undefined) {
        result.easing = animationEasing(options.easing);
    }
    return result;
};
const animationEasing = value => {
    const serialized = mh.animationValue("animation-timing-function", `${value}`, true);
    if (serialized === null) throw new TypeError("Invalid easing.");
    return serialized;
};
const animationProperty = key => key === "cssFloat" ? "float" : key.startsWith("--") ? key : camelToKebab(key);
const keyframeDeclaration = (properties, easing) => {
    let result = "";
    for (const [key, value] of Object.entries(properties)) {
        const property = animationProperty(key);
        if (/^(--[\w-]+|-?[a-z][a-z0-9-]*)$/.test(property) && CSS.supports(property, value))
            result += property + ":" + value + ";";
    }
    return result + "animation-timing-function:" + easing + ";";
};
const normalizeKeyframes = (value) => {
    if (value == null) return [];
    if (typeof value !== "object" && typeof value !== "function") throw new TypeError("Invalid keyframes.");
    let frames;
    if (typeof value[Symbol.iterator] === "function") {
        frames = Array.from(value, frame => {
            if (frame !== null && typeof frame !== "object" && typeof frame !== "function") throw new TypeError("Expected a keyframe dictionary.");
            const { offset = null, easing = "linear", composite = "auto", ...properties } = frame ?? {};
            for (const key of Object.keys(properties)) properties[key] = `${properties[key]}`;
            return { offset: offset === null ? null : mh.animationOffset(offset), easing: `${easing}`, composite: `${composite}`, properties };
        });
    } else {
        const { offset, easing, composite, ...properties } = value;
        const byOffset = new Map();
        for (const key of Object.keys(properties).sort()) {
            const values = Array.isArray(properties[key]) ? properties[key] : [properties[key]];
            values.forEach((item, index) => {
                const fraction = values.length === 1 ? 1 : index / (values.length - 1);
                if (!byOffset.has(fraction)) byOffset.set(fraction, {});
                byOffset.get(fraction)[key] = `${item}`;
            });
        }
        frames = Array.from(byOffset).sort((a, b) => a[0] - b[0]).map(([fraction, values]) => ({
            offset: null,
            computedOffset: fraction, easing: "linear", composite: "auto", properties: values,
        }));
        const pick = (item, index, fallback) => Array.isArray(item) ? (item.length ? item[index % item.length] : fallback) : item ?? fallback;
        for (const item of Array.isArray(easing) ? easing : [easing === undefined ? "linear" : easing]) animationEasing(item);
        for (const item of Array.isArray(composite) ? composite : [composite === undefined ? "auto" : composite])
            animationChoice(item, ["auto", "replace", "add", "accumulate"]);
        frames.forEach((frame, index) => {
            if (offset !== undefined) delete frame.computedOffset;
            frame.offset = Array.isArray(offset) ? (offset[index] == null ? null : mh.animationOffset(offset[index])) : index === 0 && offset != null ? mh.animationOffset(offset) : null;
            frame.easing = `${pick(easing, index, "linear")}`;
            frame.composite = `${pick(composite, index, "auto")}`;
        });
    }
    let previous = 0;
    for (const frame of frames) {
        if (frame.offset !== null) {
            if (!(frame.offset >= previous && frame.offset <= 1)) throw new TypeError("Invalid keyframe offset.");
            previous = frame.offset;
        }
        frame.easing = animationEasing(frame.easing);
        animationChoice(frame.composite, ["auto", "replace", "add", "accumulate"]);
        for (const key of Object.keys(frame.properties)) {
            const serialized = mh.animationValue(animationProperty(key), frame.properties[key]);
            if (serialized === null) delete frame.properties[key];
            else frame.properties[key] = serialized;
        }
    }
    if (frames.length) {
        const explicit = { offset: 0, computedOffset: 0 };
        let before = -1;
        for (let index = 0; index < frames.length; ++index) {
            const frame = frames[index];
            if (frame.offset == null && frame.computedOffset == null && index !== 0 && index !== frames.length - 1) continue;
            const from = before < 0 ? explicit.computedOffset : frames[before].computedOffset;
            const to = frame.offset ?? frame.computedOffset ?? (index === frames.length - 1 ? 1 : 0);
            for (let j = before + 1; j < index; ++j) frames[j].computedOffset = from + (to - from) * (j - before) / (index - before);
            frame.computedOffset = to;
            before = index;
        }
    }
    return frames;
};
const configureEffect = (state, replaceFrames) => {
    if (!state.animation) return;
    const timing = state.timing;
    const frames = replaceFrames ? state.frames.map(frame => [frame.computedOffset, keyframeDeclaration(frame.properties, frame.easing), frame.composite]) : null;
    if (!mh.configureAnimation(animationState(state.animation).nativeId, state.target, timing.duration === "auto" ? 0 : timing.duration,
        timing.delay, timing.endDelay, timing.iterations, timing.iterationStart, timing.direction,
        timing.fill === "auto" ? "none" : timing.fill, timing.easing, state.composite, state.pseudo ?? "", frames, state.iterationComposite === "accumulate"))
        throw new TypeError("Invalid keyframe effect.");
};
class AnimationEffect {
    constructor(key) {
        if (key !== nativeAnimationKey) throw new TypeError("Illegal constructor.");
    }
    getTiming() {
        const state = effectState(this);
        if (state.css && !state.updated) {
            const info = nativeAnimationInfo(state.animation);
            return { delay: info[9], endDelay: info[10], fill: info[14], iterationStart: info[12], iterations: info[11],
                duration: info[8], direction: info[13], easing: "linear" };
        }
        return { ...state.timing };
    }
    updateTiming(timing) {
        const state = effectState(this);
        state.timing = normalizeAnimationTiming(timing, this.getTiming());
        state.updated = true;
        configureEffect(state, false);
        if (state.animation) refreshAnimationFinished(state.animation, true);
    }
    getComputedTiming() {
        const state = effectState(this);
        const timing = this.getTiming();
        const duration = timing.duration === "auto" ? 0 : timing.duration;
        const activeDuration = duration === 0 || timing.iterations === 0 ? 0 : duration * timing.iterations;
        const endTime = Math.max(0, timing.delay + activeDuration + timing.endDelay);
        const info = state.animation ? nativeAnimationInfo(state.animation) : null;
        return { ...timing, duration, fill: timing.fill === "auto" ? "none" : timing.fill,
            activeDuration, endTime, localTime: info?.[2] ?? null, progress: info?.[17] ?? null, currentIteration: info?.[18] ?? null };
    }
}
class KeyframeEffect extends AnimationEffect {
    constructor(target, keyframes = null, options = {}) {
        super(nativeAnimationKey);
        if (target instanceof KeyframeEffect && arguments.length === 1) {
            const old = effectState(target);
            effectStates.set(this, { ...old, animation: null, css: false, timing: target.getTiming(), frames: normalizeKeyframes(target.getKeyframes()) });
            return;
        }
        if (target !== null && mh.nodeType(target) !== 1) throw new TypeError("Invalid animation target.");
        const composite = animationChoice(options?.composite === undefined ? "replace" : options.composite, ["replace", "add", "accumulate"]);
        const pseudo = options?.pseudoElement == null ? null : checkAnimationPseudo(options.pseudoElement);
        effectStates.set(this, { target, pseudo, composite, timing: normalizeAnimationTiming(options),
            frames: normalizeKeyframes(keyframes), css: false, animation: null,
            iterationComposite: animationChoice(options?.iterationComposite === undefined ? "replace" : options.iterationComposite, ["replace", "accumulate"]) });
    }
    get iterationComposite() { return effectState(this).iterationComposite ?? "replace"; }
    set iterationComposite(value) {
        const state = effectState(this);
        state.iterationComposite = animationChoice(value, ["replace", "accumulate"]);
        state.timing = this.getTiming();
        configureEffect(state, false);
    }
    get target() { return effectState(this).target; }
    set target(value) {
        if (value !== null && mh.nodeType(value) !== 1) throw new TypeError("Invalid animation target.");
        const state = effectState(this);
        state.target = value;
        state.timing = this.getTiming();
        configureEffect(state, !!state.frames);
    }
    get pseudoElement() { return effectState(this).pseudo; }
    set pseudoElement(value) {
        const state = effectState(this);
        state.pseudo = value == null ? null : checkAnimationPseudo(value);
        state.timing = this.getTiming();
        configureEffect(state, false);
    }
    get composite() { return effectState(this).composite; }
    set composite(value) {
        const state = effectState(this);
        state.composite = animationChoice(value, ["replace", "add", "accumulate"]);
        state.timing = this.getTiming();
        configureEffect(state, false);
    }
    setKeyframes(value) {
        const state = effectState(this);
        state.frames = normalizeKeyframes(value);
        state.timing = this.getTiming();
        state.css = false;
        configureEffect(state, true);
    }
    getKeyframes() {
        const state = effectState(this);
        if (!state.frames && state.animation) {
            return mh.animationKeyframes(animationState(state.animation).nativeId).map(([offset, declarations]) => {
                const style = document.createElement("span").style;
                style.cssText = declarations;
                const values = { offset, computedOffset: offset, easing: "ease", composite: "auto" };
                for (let i = 0; i < style.length; ++i) {
                    const name = style.item(i);
                    if (name === "animation-timing-function") values.easing = style.getPropertyValue(name);
                    else values[name.replace(/-([a-z])/g, (_, c) => c.toUpperCase())] = style.getPropertyValue(name);
                }
                return values;
            }).sort((a, b) => a.computedOffset - b.computedOffset);
        }
        return (state.frames ?? []).map(frame => ({ ...frame.properties, offset: frame.offset,
            computedOffset: frame.computedOffset, easing: frame.easing, composite: frame.composite }));
    }
}
const checkAnimationPseudo = value => {
    const result = mh.animationPseudo(`${value}`);
    if (result === null) throw domException("The pseudo-element selector is invalid.", "SyntaxError");
    return result;
};
const attachAnimationObject = (object, id, timeline) => {
    const key = {};
    if (!mh.animation(id, animationOperations.retain)) throw domException("Animation is unavailable.", "InvalidStateError");
    animationObjects.set(id, { key, ref: new WeakRef(object) });
    animationFinalizers.register(object, { id, key });
    animationStates.set(object, { nativeId: id, timeline, effect: null, id: "", ready: null,
        pending: false, finished: null, handlers: new Map() });
};
const animationById = (id) => {
    const known = animationObjects.get(id)?.ref.deref();
    if (known) return known;
    const info = mh.animation(id);
    if (!info) return null;
    const object = new (info[16] ? CSSTransition : CSSAnimation)(nativeAnimationKey, id);
    if (info[7]) {
        const effect = Object.create(KeyframeEffect.prototype);
        effectStates.set(effect, { target: info[1], pseudo: info[15] || null, composite: "replace",
            animation: object, frames: null, css: true });
        animationState(object).effect = effect;
    }
    return object;
};
const animationCommand = (animation, command, value = null, target = null) => {
    if (!mh.animation(animationState(animation).nativeId, command, value, target))
        throw domException("The animation operation cannot be performed in this state.", "InvalidStateError");
    refreshAnimationRetention(animation);
};
const refreshAnimationFinished = (animation, wasFinished) => {
    const state = animationState(animation);
    const finished = animation.playState === "finished";
    if (!finished && wasFinished && state.finished?.settled) state.finished = null;
    if (finished && state.finished && !state.finished.scheduled) {
        const promise = state.finished;
        promise.scheduled = true;
        queueMicrotask(() => {
            promise.scheduled = false;
            if (state.finished === promise && animation.playState === "finished" && !state.pending) {
                promise.settled = true;
                promise.resolve(animation);
            }
        });
    }
};
const settleAnimationReady = (animation, cancelled = false) => {
    const state = animationState(animation);
    const pending = state.pending;
    if (state.readyFrame) cancelAnimationFrame(state.readyFrame);
    state.readyFrame = 0;
    if (state.pending) {
        state.pending = false;
        state.pendingTask = null;
        if (cancelled) state.readyDeferred.reject(domException("The animation was cancelled.", "AbortError"));
        else state.readyDeferred.resolve(animation);
    }
    if (cancelled && pending) state.ready = Promise.resolve(animation);
};
const runAnimationReady = animation => {
    const state = animationState(animation);
    if (state.readyFrame || !state.pending || animation.timeline === null) return;
    state.readyFrame = requestAnimationFrame(() => {
        state.readyFrame = 0;
        if (!state.pending || animation.timeline === null) return;
        applyPendingAnimationRate(animation);
        animationCommand(animation, state.pendingTask === "pause" ? animationOperations.pause : animationOperations.ready);
        settleAnimationReady(animation);
        refreshAnimationFinished(animation, false);
    });
};
const scheduleAnimationReady = (animation, task) => {
    const state = animationState(animation);
    if (!state.pending) {
        const deferred = {};
        state.ready = new Promise((resolve, reject) => Object.assign(deferred, {resolve, reject}));
        state.ready.catch(() => {});
        state.readyDeferred = deferred;
        state.pending = true;
    }
    state.pendingTask = task;
    refreshAnimationRetention(animation);
    runAnimationReady(animation);
};
const applyPendingAnimationRate = animation => {
    const state = animationState(animation);
    if (state.pendingRate === undefined) return;
    const rate = state.pendingRate;
    state.pendingRate = undefined;
    animationCommand(animation, animationOperations.rate, rate);
};
const playAnimation = (animation, autoRewind) => {
    const state = animationState(animation);
    const rate = state.pendingRate ?? animation.playbackRate;
    const end = animation.effect?.getComputedTiming().endTime ?? 0;
    let time = animation.currentTime;
    if (rate >= 0 && (time === null || autoRewind && (time < 0 || time >= end))) time = 0;
    else if (rate < 0 && (time === null || autoRewind && (time <= 0 || time > end))) {
        if (!Number.isFinite(end)) throw domException("The animation has no finite playback boundary.", "InvalidStateError");
        time = end;
    }
    const wasFinished = animation.playState === "finished";
    const start = nativeAnimationInfo(animation)[3];
    const changed = time !== animation.currentTime;
    if (changed) {
        animationCommand(animation, animationOperations.seek, time);
        animationCommand(animation, animationOperations.pause);
    }
    if (state.pendingTask === "play" || !changed && start !== null && state.pendingTask !== "pause" && state.pendingRate === undefined)
        return;
    scheduleAnimationReady(animation, "play");
    refreshAnimationFinished(animation, wasFinished);
};
class AnimationPlaybackEvent extends Event {
    constructor(type, init) {
        if (!arguments.length) throw new TypeError("An event type is required.");
        super(type, init);
        eventInit(this, {
            currentTime: init?.currentTime == null ? null : animationNumber(init.currentTime),
            timelineTime: init?.timelineTime == null ? null : animationNumber(init.timelineTime),
        });
    }
}
eventFields(AnimationPlaybackEvent, ["currentTime", "timelineTime"]);
class Animation extends EventTarget {
    constructor(effect = null, timeline = documentTimeline) {
        super();
        if (effect === nativeAnimationKey) {
            attachAnimationObject(this, timeline, documentTimeline);
        } else {
            attachAnimationObject(this, mh.createAnimation(), documentTimeline);
            this.timeline = timeline;
            this.effect = effect;
        }
    }
    get replaceState() { return ["active", "removed", "persisted"][nativeAnimationInfo(this)[19]]; }
    persist() { animationCommand(this, animationOperations.persist); }
    commitStyles() {
        flushStyleSheets();
        const properties = mh.commitAnimation(animationState(this).nativeId);
        const target = this.effect?.target;
        if (!target || !properties.length) return;
        const style = document.createElement("span").style;
        style.cssText = target.style.cssText;
        for (const [name, value] of properties) style.setProperty(name, value);
        if (style.cssText !== target.style.cssText) target.style.cssText = style.cssText;
    }
    get id() { return animationState(this).id; }
    set id(value) { animationState(this).id = `${value}`; }
    get effect() { return animationState(this).effect; }
    set effect(value) {
        const state = animationState(this);
        if (value !== null && !effectStates.has(value)) throw new TypeError("Invalid AnimationEffect.");
        if (state.effect === value) return;
        if (state.effect) {
            const previous = effectState(state.effect);
            previous.timing = state.effect.getTiming();
            if (previous.css) previous.frames = normalizeKeyframes(state.effect.getKeyframes());
            previous.css = false;
            previous.animation = null;
        }
        state.effect = value;
        if (value === null) {
            animationCommand(this, animationOperations.target, 0);
        } else {
            const next = effectState(value);
            if (next.animation && next.animation !== this) next.animation.effect = null;
            next.animation = this;
            configureEffect(next, true);
        }
    }
    get timeline() { return animationState(this).timeline; }
    set timeline(value) {
        if (value !== null && !timelineOrigins.has(value)) throw new TypeError("Invalid AnimationTimeline.");
        const state = animationState(this);
        if (state.timeline === value) return;
        const wasFinished = this.playState === "finished";
        animationCommand(this, animationOperations.timeline, value === null ? null : timelineOrigins.get(value));
        state.timeline = value;
        runAnimationReady(this);
        refreshAnimationFinished(this, wasFinished);
    }
    get currentTime() { return nativeAnimationInfo(this)[2]; }
    set currentTime(value) {
        if (value === null && this.currentTime !== null) throw new TypeError("Cannot make a resolved current time unresolved.");
        const wasFinished = this.playState === "finished";
        animationCommand(this, animationOperations.seek, value === null ? null : animationNumber(value));
        if (animationState(this).pendingTask === "pause") {
            applyPendingAnimationRate(this);
            animationCommand(this, animationOperations.pause);
            settleAnimationReady(this);
        }
        refreshAnimationFinished(this, wasFinished);
    }
    get startTime() {
        const state = animationState(this);
        const time = nativeAnimationInfo(this)[3];
        return time === null ? null : time - (timelineOrigins.get(state.timeline) ?? 0);
    }
    set startTime(value) {
        const wasFinished = this.playState === "finished";
        applyPendingAnimationRate(this);
        animationCommand(this, animationOperations.start, value === null ? null : animationNumber(value) + (timelineOrigins.get(this.timeline) ?? 0));
        settleAnimationReady(this);
        refreshAnimationFinished(this, wasFinished);
    }
    get playbackRate() { return nativeAnimationInfo(this)[4]; }
    set playbackRate(value) {
        const rate = animationNumber(value);
        const wasFinished = this.playState === "finished";
        animationState(this).pendingRate = undefined;
        animationCommand(this, animationOperations.rate, rate);
        refreshAnimationFinished(this, wasFinished);
    }
    get playState() {
        const state = animationState(this);
        const info = nativeAnimationInfo(this);
        if (info[2] === null && info[3] === null && !state.pending) return "idle";
        if (state.pendingTask === "pause" || info[3] === null && state.pendingTask !== "play") return "paused";
        const rate = state.pendingRate ?? info[4];
        const end = Math.max(0, info[9] + (info[8] === 0 ? 0 : info[8] * info[11]) + info[10]);
        if (info[2] !== null && (rate > 0 && info[2] >= end || rate < 0 && info[2] <= 0)) return "finished";
        return "running";
    }

    get pending() { return animationState(this).pending; }
    get overallProgress() {
        const current = this.currentTime;
        const timing = this.effect?.getComputedTiming();
        if (current === null || !timing) return null;
        return timing.endTime === 0 ? current < 0 ? 0 : 1 : Math.min(1, Math.max(0, current / timing.endTime));
    }
    get ready() { return animationState(this).ready ??= Promise.resolve(this); }
    get finished() {
        const state = animationState(this);
        if (!state.finished) {
            const finished = {};
            finished.promise = new Promise((resolve, reject) => Object.assign(finished, { resolve, reject }));
            finished.promise.catch(() => {});
            finished.promise.then(() => { void this; }, () => { void this; });
            state.finished = finished;
            refreshAnimationFinished(this, false);
        }
        return state.finished.promise;
    }
    play() { playAnimation(this, true); }
    pause() {
        const state = animationState(this);
        const before = this.playState;
        if (before === "paused" && (!state.pending || state.pendingTask === "pause")) return;
        if (this.currentTime === null) {
            const end = this.effect?.getComputedTiming().endTime ?? 0;
            const rate = state.pendingRate ?? this.playbackRate;
            if (rate < 0 && !Number.isFinite(end)) throw domException("The animation has no finite playback boundary.", "InvalidStateError");
            animationCommand(this, animationOperations.seek, rate < 0 ? end : 0);
        }
        scheduleAnimationReady(this, "pause");
        refreshAnimationFinished(this, before === "finished");
    }

    finish() {
        const rate = animationState(this).pendingRate ?? this.playbackRate;
        const end = this.effect?.getComputedTiming().endTime ?? 0;
        if (!rate || rate > 0 && !Number.isFinite(end)) throw domException("The animation cannot be finished.", "InvalidStateError");
        void this.finished;
        applyPendingAnimationRate(this);
        animationCommand(this, animationOperations.finish);
        settleAnimationReady(this);
        const state = animationState(this);
        state.finished.settled = true;
        state.finished.resolve(this);
    }
    cancel() {
        const state = animationState(this);
        const idle = this.playState === "idle";
        state.explicitlyCancelled = !idle;
        animationCommand(this, animationOperations.cancel);
        applyPendingAnimationRate(this);
        settleAnimationReady(this, true);
        if (!idle && state.finished) state.finished.reject(domException("The animation was cancelled.", "AbortError"));
        state.finished = null;
    }
    reverse() {
        if (this.timeline?.currentTime == null) throw domException("The timeline is inactive.", "InvalidStateError");
        const state = animationState(this);
        const previous = state.pendingRate;
        state.pendingRate = (previous ?? this.playbackRate) === 0 ? 0 : -(previous ?? this.playbackRate);
        try { playAnimation(this, true); } catch (error) { state.pendingRate = previous; throw error; }
    }
    updatePlaybackRate(value) {
        const rate = animationNumber(value);
        const before = this.playState;
        const state = animationState(this);
        state.pendingRate = rate;
        if (state.pending) return;
        if (before === "idle" || before === "paused" || this.currentTime === null) {
            applyPendingAnimationRate(this);
        } else if (before === "finished") {
            const info = nativeAnimationInfo(this);
            const timelineTime = this.timeline?.currentTime;
            const unconstrained = timelineTime === null || info[3] === null ? null
                : (timelineTime - this.startTime) * info[4];
            applyPendingAnimationRate(this);
            this.startTime = timelineTime === null || unconstrained === null ? null : timelineTime - (rate ? unconstrained / rate : 0);
            refreshAnimationFinished(this, true);
        } else {
            playAnimation(this, false);
        }
    }
}
class CSSAnimation extends Animation {
    constructor(key, id) {
        if (key !== nativeAnimationKey) throw new TypeError("Illegal constructor.");
        super(key, id);
    }
    get animationName() { return nativeAnimationInfo(this)[0]; }
}
class CSSTransition extends Animation {
    constructor(key, id) {
        if (key !== nativeAnimationKey) throw new TypeError("Illegal constructor.");
        super(key, id);
    }
    get transitionProperty() { return nativeAnimationInfo(this)[0]; }
}
for (const type of ["finish", "cancel", "remove"]) {
    getter(Animation.prototype, "on" + type, function () { return animationState(this).handlers.get(type) ?? null; }, function (callback) {
        const state = animationState(this);
        if (state.handlers.has(type)) removeListener.call(this, type, state.handlers.get(type));
        state.handlers.delete(type);
        if (typeof callback === "function") {
            state.handlers.set(type, callback);
            addListener.call(this, type, callback);
        }
    });
}
for (const constructor of [AnimationTimeline, DocumentTimeline, AnimationEffect, KeyframeEffect, Animation, CSSAnimation, CSSTransition]) {
    for (const name of Object.getOwnPropertyNames(constructor.prototype)) {
        if (name !== "constructor") Object.defineProperty(constructor.prototype, name, { enumerable: true });
    }
}
Object.defineProperty(Document.prototype, "timeline", {
    configurable: true, enumerable: true, get() { return this === document ? documentTimeline : null; },
});
define(Document.prototype, "getAnimations", { configurable: true, writable: true,
    value() { return mh.animations(this, true).map(animationById); },
});
define(ShadowRoot.prototype, "getAnimations", { configurable: true, writable: true,
    value() { return mh.animations(this, true).map(animationById); },
});
define(Element.prototype, "getAnimations", { configurable: true, writable: true,
    value(options) { return mh.animations(this, !!options?.subtree).map(animationById); },
});
define(Element.prototype, "animate", { configurable: true, writable: true,
    value(keyframes, options) {
        const effect = new KeyframeEffect(this, keyframes, options);
        const animation = new Animation(effect, options?.timeline === undefined ? documentTimeline : options.timeline);
        if (options?.id !== undefined) animation.id = options.id;
        animation.play();
        return animation;
    },
});

const mediaQueryLists = new Set();
const mediaQueryFinalizers = new FinalizationRegistry(ref => mediaQueryLists.delete(ref));
const mediaQueryState = new WeakMap();
const notifyMediaQueryLists = () => {
    if (!mediaQueryLists.size)
        return;
    for (const ref of Array.from(mediaQueryLists)) {
        const list = ref.deref();
        if (!list) continue;
        const state = mediaQueryState.get(list);
        const matches = mh.matchMedia(state.media);
        if (matches !== state.matches) {
            state.matches = matches;
            const event = new MediaQueryListEvent("change", { matches, media: state.media });
            trustEvent(event);
            dispatch(list, event);
        }
    }
};
const mediaQueryReceiver = (list, given) => {
    if (!mediaQueryState.has(list))
        throw illegalInvocation();
    if (!given.length)
        throw new TypeError("A listener is required.");
};
class MediaQueryList extends EventTarget {
    constructor(media) {
        super();
        media = String(media);
        mediaQueryState.set(this, { media, matches: mh.matchMedia(media), callback: null });
        const ref = new WeakRef(this);
        mediaQueryLists.add(ref);
        mediaQueryFinalizers.register(this, ref);
    }
    get media() { return mediaQueryState.get(this).media; }
    get matches() { return mh.matchMedia(this.media); }
    get onchange() { return mediaQueryState.get(this).callback; }
    set onchange(value) {
        const state = mediaQueryState.get(this);
        if (state.callback) removeListener.call(this, "change", state.callback);
        state.callback = typeof value === "function" ? value : null;
        if (state.callback) addListener.call(this, "change", state.callback);
    }
    addListener(callback) {
        mediaQueryReceiver(this, arguments);
        addListener.call(this, "change", callback);
    }
    removeListener(callback) {
        mediaQueryReceiver(this, arguments);
        removeListener.call(this, "change", callback);
    }
}

const geometryObservers = new Set();
let geometryQueued = false;
const foreignResizeWakes = new Set();
const wakeResizeObservers = () => {
    if (resizeObservers.size && !deliveringResize)
        ensureFrame();
};
const resizeWake = new WeakRef(wakeResizeObservers);
const scheduleGeometry = () => {
    wakeResizeObservers();
    for (const reference of foreignResizeWakes) {
        const wake = reference.deref();
        if (wake)
            wake();
        else
            foreignResizeWakes.delete(reference);
    }
    if (geometryQueued || !geometryObservers.size)
        return;
    geometryQueued = true;
    ensureFrame();
};
const deliverIntersectionObservers = () => {
    geometryQueued = false;
    for (const observer of Array.from(geometryObservers))
        observer._check(false);
};
const parseMargin = (text) => {
    const parts = String(text || "0px").trim().split(/\s+/).map((part) => ({ value: parseFloat(part) || 0, percent: /%$/.test(part) }));
    while (parts.length < 4)
        parts.push(parts[parts.length === 3 ? 1 : parts.length === 2 ? 0 : 0]);
    return parts;
};
const intersectionEntries = new WeakMap();
const intersectionValue = (entry, name) => {
    const values = intersectionEntries.get(entry);
    if (!values)
        throw illegalInvocation();
    return values[name];
};
class IntersectionObserverEntry {
    constructor(init) {
        if (!arguments.length)
            throw new TypeError("Failed to construct 'IntersectionObserverEntry': 1 argument required, but only 0 present.");
        for (const name of ["time", "boundingClientRect", "intersectionRect", "isIntersecting", "isVisible", "intersectionRatio", "target"]) {
            if (init?.[name] === undefined)
                throw new TypeError(`Failed to construct 'IntersectionObserverEntry': Failed to read the '${name}' property from 'IntersectionObserverEntryInit': Required member is undefined.`);
        }
        const rectangle = value => value instanceof DOMRectReadOnly ? value : DOMRectReadOnly.fromRect(value);
        intersectionEntries.set(this, {
            time: Number(init.time),
            rootBounds: init.rootBounds ? rectangle(init.rootBounds) : null,
            boundingClientRect: rectangle(init.boundingClientRect),
            intersectionRect: rectangle(init.intersectionRect),
            isIntersecting: Boolean(init.isIntersecting),
            isVisible: Boolean(init.isVisible),
            intersectionRatio: Number(init.intersectionRatio),
            target: init.target
        });
    }
    get time() { return intersectionValue(this, "time"); }
    get rootBounds() { return intersectionValue(this, "rootBounds"); }
    get boundingClientRect() { return intersectionValue(this, "boundingClientRect"); }
    get intersectionRect() { return intersectionValue(this, "intersectionRect"); }
    get isIntersecting() { return intersectionValue(this, "isIntersecting"); }
    get isVisible() { return intersectionValue(this, "isVisible"); }
    get intersectionRatio() { return intersectionValue(this, "intersectionRatio"); }
    get target() { return intersectionValue(this, "target"); }
}
const intersectionEntry = values => {
    const entry = Object.create(IntersectionObserverEntry.prototype);
    intersectionEntries.set(entry, values);
    return entry;
};
class IntersectionObserver {
    constructor(callback, options) {
        if (typeof callback !== "function")
            throw new TypeError("Failed to construct 'IntersectionObserver': parameter 1 is not of type 'Function'.");
        options = options || {};
        this._callback = callback;
        this._targets = new Map();
        this.root = options.root || null;
        this.rootMargin = options.rootMargin || "0px";
        this._margin = parseMargin(this.rootMargin);
        const threshold = options.threshold === undefined ? [0] : [].concat(options.threshold);
        this.thresholds = threshold.map(Number).sort((a, b) => a - b);
        this._records = [];
    }
    _rootBounds() {
        let left;
        let top;
        let width;
        let height;
        if (this.root && this.root !== document) {
            const rect = mh.rect(this.root);
            left = rect[0];
            top = rect[1];
            width = rect[2];
            height = rect[3];
        } else {
            const position = mh.scrollPosition();
            const metrics = viewport();
            left = position[0];
            top = position[1];
            width = metrics[0];
            height = metrics[1];
        }
        const margin = this._margin;
        const resolve = (entry, basis) => entry.percent ? entry.value * basis / 100 : entry.value;
        const marginTop = resolve(margin[0], height);
        const marginRight = resolve(margin[1], width);
        const marginBottom = resolve(margin[2], height);
        const marginLeft = resolve(margin[3], width);
        return { left: left - marginLeft, top: top - marginTop, right: left + width + marginRight, bottom: top + height + marginBottom };
    }
    _check(initial) {
        const bounds = this._rootBounds();
        const position = mh.scrollPosition();
        const now = performance.now();
        for (const [target, previous] of this._targets) {
            const rect = mh.rect(target);
            const connected = target.isConnected;
            const rendered = rect[2] > 0 || rect[3] > 0 || rect[0] !== 0 || rect[1] !== 0 || mh.clientRects(target).length > 0;
            const left = Math.max(rect[0], bounds.left);
            const top = Math.max(rect[1], bounds.top);
            const right = Math.min(rect[0] + rect[2], bounds.right);
            const bottom = Math.min(rect[1] + rect[3], bounds.bottom);
            const intersecting = rendered && connected && right >= left && bottom >= top && (rect[2] > 0 || rect[3] > 0 || (right > left || bottom > top) || (rect[0] >= bounds.left && rect[0] <= bounds.right && rect[1] >= bounds.top && rect[1] <= bounds.bottom));
            const area = rect[2] * rect[3];
            const visible = intersecting ? Math.max(0, right - left) * Math.max(0, bottom - top) : 0;
            const ratio = intersecting ? (area > 0 ? Math.min(1, visible / area) : 1) : 0;
            let index = -1;
            for (let position = 0; position < this.thresholds.length; ++position) {
                if (this.thresholds[position] <= ratio && (intersecting || this.thresholds[position] > 0))
                    index = position;
            }
            const state = intersecting ? index : -2;
            if (!initial && previous === state)
                continue;
            this._targets.set(target, state);
            const toClient = (x, y, width, height) => new DOMRect(x - position[0], y - position[1], width, height);
            this._records.push(intersectionEntry({
                target,
                time: now,
                isIntersecting: intersecting,
                isVisible: intersecting,
                intersectionRatio: ratio,
                boundingClientRect: toClient(rect[0], rect[1], rect[2], rect[3]),
                intersectionRect: intersecting ? toClient(left, top, Math.max(0, right - left), Math.max(0, bottom - top)) : new DOMRect(),
                rootBounds: toClient(bounds.left, bounds.top, bounds.right - bounds.left, bounds.bottom - bounds.top),
            }));
        }
        const records = this.takeRecords();
        if (records.length) {
            try {
                this._callback.call(this, records, this);
            } catch (error) {
                reportError(error);
            }
        }
    }
    observe(target) {
        if (!(target instanceof Element))
            throw new TypeError("Failed to execute 'observe' on 'IntersectionObserver': parameter 1 is not of type 'Element'.");
        if (this._targets.has(target))
            return;
        this._targets.set(target, -3);
        geometryObservers.add(this);
        scheduleGeometry();
    }
    unobserve(target) {
        this._targets.delete(target);
        if (!this._targets.size)
            geometryObservers.delete(this);
    }
    disconnect() {
        this._targets.clear();
        geometryObservers.delete(this);
    }
    takeRecords() {
        const records = this._records;
        this._records = [];
        return records;
    }
}
const resizeObservers = new Set();
let deliveringResize = false;
const resizeDepth = (target) => {
    let depth = 0;
    for (let node = target; node; node = mh.assignedSlot(node) || (node instanceof ShadowRoot ? node.host : node.parentNode))
        ++depth;
    return depth;
};
const resizePair = (geometry, offset) => geometry[8]
    ? [geometry[offset + 1], geometry[offset]] : [geometry[offset], geometry[offset + 1]];
const resizeSizeKey = {};
class ResizeObserverSize {
    constructor(key, pair) {
        if (key !== resizeSizeKey)
            throw new TypeError("Illegal constructor");
        Object.defineProperties(this, { inlineSize: { value: pair[0], enumerable: true }, blockSize: { value: pair[1], enumerable: true } });
    }
}
class ResizeObserverEntry {
    constructor(key, target, geometry) {
        if (key !== resizeSizeKey)
            throw new TypeError("Illegal constructor");
        const size = (offset) => Object.freeze([new ResizeObserverSize(resizeSizeKey, resizePair(geometry, offset))]);
        Object.defineProperties(this, {
            target: { value: target, enumerable: true },
            contentRect: { value: Object.freeze(new DOMRectReadOnly(geometry[0], geometry[1], geometry[2], geometry[3])), enumerable: true },
            contentBoxSize: { value: size(2), enumerable: true },
            borderBoxSize: { value: size(4), enumerable: true },
            devicePixelContentBoxSize: { value: size(6), enumerable: true }
        });
    }
}
const resizeStates = new WeakMap();
const forgetResizeTarget = (observer, target) => {
    const { targets } = resizeStates.get(observer);
    targets.delete(target);
    if (!targets.size)
        resizeObservers.delete(observer);
};
const deliverResizeObservers = () => {
    if (deliveringResize)
        return;
    deliveringResize = true;
    try {
        let depth = 0;
        for (;;) {
            const groups = [];
            const geometries = new Map();
            let skipped = false;
            for (const observer of resizeObservers) {
                const state = resizeStates.get(observer);
                const active = [];
                for (const [target, observation] of state.targets) {
                    let geometry = geometries.get(target);
                    if (!geometry) {
                        const realm = mh.foreignRealm(target);
                        if (realm === undefined) {
                            forgetResizeTarget(observer, target);
                            continue;
                        }
                        geometry = (realm ?? mh).resizeGeometry(target);
                        geometries.set(target, geometry);
                    }
                    const pair = resizePair(geometry, observation.offset);
                    if (observation.last && observation.last[0] === pair[0] && observation.last[1] === pair[1])
                        continue;
                    const targetDepth = resizeDepth(target);
                    if (targetDepth > depth)
                        active.push({ target, observation, geometry, pair, depth: targetDepth });
                    else
                        skipped = true;
                }
                if (active.length)
                    groups.push({ observer, state, active });
            }
            if (!groups.length) {
                if (skipped) {
                    const event = new ErrorEvent("error", { message: "ResizeObserver loop completed with undelivered notifications.", cancelable: true });
                    trustEvent(event);
                    if (dispatch(global, event))
                        mh.log(2, [event.message]);
                    ensureFrame();
                }
                break;
            }
            let shallowest = Infinity;
            for (const { observer, state, active } of groups) {
                const entries = [];
                for (const item of active) {
                    if (state.targets.get(item.target) !== item.observation)
                        continue;
                    item.observation.last = item.pair;
                    shallowest = Math.min(shallowest, item.depth);
                    entries.push(new ResizeObserverEntry(resizeSizeKey, item.target, item.geometry));
                }
                if (entries.length) {
                    try {
                        state.callback.call(observer, entries, observer);
                    } catch (error) {
                        reportError(error);
                    }
                }
            }
            if (shallowest === Infinity)
                break;
            depth = shallowest;
        }
    } finally {
        deliveringResize = false;
    }
};
class ResizeObserver {
    constructor(callback) {
        if (typeof callback !== "function")
            throw new TypeError("Failed to construct 'ResizeObserver': parameter 1 is not of type 'Function'.");
        resizeStates.set(this, { callback, targets: new Map() });
    }
    observe(target, options) {
        if (!isElementNode(target))
            throw new TypeError("Failed to execute 'observe' on 'ResizeObserver': parameter 1 is not of type 'Element'.");
        mh.foreignRealm(target)?.watchResize(resizeWake);
        if (options != null && typeof options !== "object" && typeof options !== "function")
            throw new TypeError("Invalid ResizeObserverOptions");
        const value = options == null ? undefined : options.box;
        const box = value === undefined ? "content-box" : String(value);
        const offset = box === "content-box" ? 2 : box === "border-box" ? 4 : box === "device-pixel-content-box" ? 6 : 0;
        if (!offset)
            throw new TypeError("Invalid ResizeObserver box");
        const state = resizeStates.get(this);
        state.targets.delete(target);
        state.targets.set(target, { offset, last: null });
        resizeObservers.add(this);
        if (!deliveringResize)
            ensureFrame();
    }
    unobserve(target) {
        if (!isElementNode(target))
            throw new TypeError("Failed to execute 'unobserve' on 'ResizeObserver': parameter 1 is not of type 'Element'.");
        forgetResizeTarget(this, target);
    }
    disconnect() {
        resizeStates.get(this).targets.clear();
        resizeObservers.delete(this);
    }
}

const fontFaceStatuses = ["unloaded", "loading", "loaded", "error"];
const fontFaceDefaults = { style: "normal", weight: "normal", stretch: "normal", unicodeRange: "U+0-10FFFF", featureSettings: "normal", display: "auto", sizeAdjust: "100%" };
const fontFaceDescriptorOrder = ["display", "featureSettings", "sizeAdjust", "stretch", "style", "unicodeRange", "weight"];
const fontFaceApplyOrder = ["style", "weight", "stretch", "unicodeRange", "featureSettings", "display", "sizeAdjust"];
const fontFaceState = new WeakMap();
const fontFaceObjects = new Map();
const fontFaceFinalizers = new FinalizationRegistry(id => {
    fontFaceObjects.delete(id);
    mh.fontFace(7, id);
});
const fontFaceBrand = value => {
    const state = fontFaceState.get(value);
    if (!state)
        throw illegalInvocation();
    return state;
};
const settleFontFace = (face, state, status) => {
    if (status < 0)
        status = 3;
    state.status = status;
    if (state.settled || status < 2)
        return;
    state.settled = true;
    if (status === 2)
        state.resolve(face);
    else if (state.syntaxError)
        state.reject(domException("The string did not match the expected pattern.", "SyntaxError"));
    else
        state.reject(domException("A network error occurred.", "NetworkError"));
};
const refreshFontFace = (face, state) => {
    if (state.status < 2)
        settleFontFace(face, state, mh.fontFace(4, state.id));
    return state.status;
};
class FontFace {
    constructor(family, source, descriptors = {}) {
        if (arguments.length < 2)
            throw new TypeError(`Failed to construct 'FontFace': 2 arguments required, but only ${arguments.length} present.`);
        family = String(family);
        const binary = mh.isBuffer(source) || ArrayBuffer.isView(source);
        if (!binary)
            source = String(source);
        if (descriptors !== undefined && descriptors !== null && typeof descriptors !== "object" && typeof descriptors !== "function")
            throw new TypeError("Failed to construct 'FontFace': parameter 3 is not of type 'FontFaceDescriptors'.");
        const values = { ...fontFaceDefaults };
        for (const name of fontFaceDescriptorOrder) {
            const value = descriptors?.[name];
            if (value !== undefined)
                values[name] = String(value);
        }
        const id = mh.fontFace(0, 0, family);
        let resolve, reject;
        const loaded = new Promise((fulfill, fail) => {
            resolve = fulfill;
            reject = fail;
        });
        const state = { id, family, values, status: 0, settled: false, syntaxError: false, resolve, reject, loaded };
        fontFaceState.set(this, state);
        fontFaceObjects.set(id, new WeakRef(this));
        fontFaceFinalizers.register(this, id);
        let valid = true;
        for (const name of fontFaceApplyOrder) {
            if (mh.fontFace(1, id, name, values[name]) !== 1)
                valid = false;
        }
        if (!valid) {
            state.syntaxError = true;
            settleFontFace(this, state, mh.fontFace(3, id));
            return;
        }
        if (binary) {
            const bytes = ArrayBuffer.isView(source) ? source.buffer.slice(source.byteOffset, source.byteOffset + source.byteLength) : source.slice(0);
            state.syntaxError = true;
            settleFontFace(this, state, mh.fontFace(2, id, undefined, bytes));
            return;
        }
        const status = mh.fontFace(2, id, undefined, source);
        state.syntaxError = status === 3;
        settleFontFace(this, state, status);
    }
    get family() { return fontFaceBrand(this).family; }
    set family(value) {
        const state = fontFaceBrand(this);
        state.family = String(value);
        mh.fontFace(1, state.id, "family", state.family);
    }
    get status() {
        const state = fontFaceBrand(this);
        return fontFaceStatuses[refreshFontFace(this, state)];
    }
    get loaded() { return fontFaceBrand(this).loaded; }
    load() {
        const state = fontFaceBrand(this);
        if (state.status === 0)
            settleFontFace(this, state, mh.fontFace(5, state.id));
        else
            refreshFontFace(this, state);
        return state.loaded;
    }
}
for (const name of fontFaceApplyOrder) {
    Object.defineProperty(FontFace.prototype, name, {
        configurable: true,
        enumerable: true,
        get: function () { return fontFaceBrand(this).values[name]; },
        set: function (value) {
            const state = fontFaceBrand(this);
            value = String(value);
            if (mh.fontFace(1, state.id, name, value) !== 1)
                throw domException("The string did not match the expected pattern.", "SyntaxError");
            state.values[name] = value;
        },
    });
}
mh.registerFontFaces(changes => {
    for (let index = 0; index + 1 < changes.length; index += 2) {
        const face = fontFaceObjects.get(changes[index])?.deref();
        if (face)
            settleFontFace(face, fontFaceState.get(face), changes[index + 1]);
    }
});

const fontFaceSetState = new WeakMap();
const fontFaceSetKey = Symbol();
const fontFaceSetBrand = value => {
    const state = fontFaceSetState.get(value);
    if (!state)
        throw illegalInvocation();
    return state;
};
const fontFaceArgument = (method, value) => {
    if (!fontFaceState.has(value))
        throw new TypeError(`Failed to execute '${method}' on 'FontFaceSet': parameter 1 is not of type 'FontFace'.`);
    return value;
};
const fontFaceSetLoading = set => {
    const state = fontFaceSetBrand(set);
    if (state.document && mh.fontsLoading())
        return true;
    for (const face of state.faces) {
        if (refreshFontFace(face, fontFaceState.get(face)) === 1)
            return true;
    }
    return false;
};
class FontFaceSet extends EventTarget {
    constructor(initialFaces) {
        super();
        const document = initialFaces === fontFaceSetKey;
        if (!document && !arguments.length)
            throw new TypeError("Failed to construct 'FontFaceSet': 1 argument required, but only 0 present.");
        fontFaceSetState.set(this, { faces: new Set(), document, ready: null, pending: null });
        if (!document) {
            if (initialFaces === null || initialFaces === undefined || typeof initialFaces[Symbol.iterator] !== "function")
                throw new TypeError("Failed to construct 'FontFaceSet': The provided value cannot be converted to a sequence.");
            for (const face of Array.from(initialFaces, value => fontFaceArgument("constructor", value)))
                this.add(face);
        }
    }
    get size() { return fontFaceSetBrand(this).faces.size; }
    has(face) {
        const state = fontFaceSetBrand(this);
        return state.faces.has(fontFaceArgument("has", face));
    }
    add(face) {
        const state = fontFaceSetBrand(this);
        fontFaceArgument("add", face);
        if (!state.faces.has(face)) {
            state.faces.add(face);
            if (state.document)
                mh.fontFace(6, fontFaceState.get(face).id, "1");
        }
        return this;
    }
    delete(face) {
        const state = fontFaceSetBrand(this);
        fontFaceArgument("delete", face);
        if (!state.faces.delete(face))
            return false;
        if (state.document)
            mh.fontFace(6, fontFaceState.get(face).id, "");
        return true;
    }
    clear() {
        const state = fontFaceSetBrand(this);
        for (const face of Array.from(state.faces))
            this.delete(face);
    }
    forEach(callback, thisArg = undefined) {
        const state = fontFaceSetBrand(this);
        if (typeof callback !== "function")
            throw new TypeError("Failed to execute 'forEach' on 'FontFaceSet': The callback provided as parameter 1 is not a function.");
        for (const face of Array.from(state.faces))
            callback.call(thisArg, face, face, this);
    }
    keys() { return fontFaceSetBrand(this).faces.keys(); }
    values() { return fontFaceSetBrand(this).faces.values(); }
    entries() { return fontFaceSetBrand(this).faces.entries(); }
    [Symbol.iterator]() { return fontFaceSetBrand(this).faces.values(); }
    get status() { return fontFaceSetLoading(this) ? "loading" : "loaded"; }
    get ready() {
        const state = fontFaceSetBrand(this);
        if (state.pending)
            return state.pending;
        if (!fontFaceSetLoading(this))
            return state.ready || (state.ready = Promise.resolve(this));
        state.pending = new Promise(resolve => {
            const poll = () => {
                if (fontFaceSetLoading(this)) {
                    setTimeout(poll, 16);
                    return;
                }
                state.ready = state.pending;
                state.pending = null;
                resolve(this);
            };
            setTimeout(poll, 16);
        });
        return state.pending;
    }
    check(font, text = " ") {
        fontFaceSetBrand(this);
        const status = mh.fontCheck(`${font}`, `${text}`, false);
        if (status < 0) throw domException("Invalid font shorthand.", "SyntaxError");
        return status === 1;
    }
    async load(font, text = " ") {
        fontFaceSetBrand(this);
        const shorthand = `${font}`, sample = `${text}`;
        let status = mh.fontCheck(shorthand, sample, true);
        if (status === 0) {
            await this.ready;
            status = mh.fontCheck(shorthand, sample, false);
        }
        if (status < 0) throw domException("Invalid font shorthand.", "SyntaxError");
        if (status === 2) throw domException("A matching font failed to load.", "NetworkError");
        return [];
    }
}
const fontFaceSet = new FontFaceSet(fontFaceSetKey);

const CSS = {
    escape(value) {
        const text = String(value);
        let result = "";
        for (let index = 0; index < text.length; ++index) {
            const code = text.charCodeAt(index);
            const character = text.charAt(index);
            if (code === 0)
                result += "�";
            else if ((code >= 1 && code <= 31) || code === 127 || (index === 0 && code >= 48 && code <= 57) || (index === 1 && code >= 48 && code <= 57 && text.charCodeAt(0) === 45))
                result += "\\" + code.toString(16) + " ";
            else if (index === 0 && character === "-" && text.length === 1)
                result += "\\-";
            else if (code >= 128 || character === "-" || character === "_" || /[0-9a-zA-Z]/.test(character))
                result += character;
            else
                result += "\\" + character;
        }
        return result;
    },
    supports(property, value) {
        if (value !== undefined)
            return mh.supports("(" + String(property) + ": " + String(value) + ")");
        const condition = String(property);
        return mh.supports(condition) || mh.supports("(" + condition + ")");
    },
    registerProperty(definition) {
        if (definition === null || typeof definition !== "object" && typeof definition !== "function")
            throw new TypeError("Failed to execute 'registerProperty' on 'CSS': parameter 1 is not of type 'PropertyDefinition'.");
        const { inherits = true, initialValue, name, syntax = "*" } = definition;
        if (name === undefined)
            throw new TypeError("Failed to execute 'registerProperty' on 'CSS': Required member 'name' is undefined.");
        const result = mh.registerProperty(`${name}`, `${syntax}`, Boolean(inherits), initialValue === undefined ? null : `${initialValue}`);
        if (result === 1)
            throw new DOMException("The definition of the custom property is not valid.", "SyntaxError");
        if (result === 2)
            throw new DOMException("The custom property has already been registered.", "InvalidModificationError");
    },
};

let sortedStyleNames;
const computedNames = () => sortedStyleNames ??= mh.styleNames().sort((first, second) => first.startsWith("-") - second.startsWith("-") || (first < second ? -1 : 1));
const arrayIndex = /^(?:0|[1-9]\d*)$/;
const namesOfComputed = ({ _element: element, _pseudo: pseudo }) => {
    const known = !pseudo || /^::[-a-z]+$/.test(pseudo) && mh.supports("selector(" + pseudo + ")");
    return known && element.isConnected ? computedNames() : [];
};
class ComputedStyleDeclaration {
    constructor(element, pseudo) {
        define(this, "_element", { value: element, enumerable: false });
        define(this, "_pseudo", { value: pseudo, enumerable: false });
    }
    getPropertyValue(name) {
        name = String(name);
        return mh.computedStyle(this._element, name.startsWith("--") ? name : name.toLowerCase(), this._pseudo);
    }
    getPropertyPriority() { return ""; }
    get parentRule() { return null; }
    setProperty() { throw domException("Failed to execute 'setProperty': These styles are computed, and therefore read-only.", "NoModificationAllowedError"); }
    removeProperty() { throw domException("Failed to execute 'removeProperty': These styles are computed, and therefore read-only.", "NoModificationAllowedError"); }
    get cssText() { return ""; }
    get length() { return namesOfComputed(this).length; }
    item(index) { return namesOfComputed(this)[index >>> 0] ?? ""; }
}
Object.defineProperty(ComputedStyleDeclaration.prototype, Symbol.iterator, { value: Array.prototype[Symbol.iterator], writable: true, configurable: true });
const computedProxy = (declaration) => new Proxy(declaration, {
    get(target, property) {
        if (typeof property !== "string" || property in target)
            return Reflect.get(target, property);
        if (arrayIndex.test(property))
            return namesOfComputed(target)[property];
        const name = camelToKebab(property);
        return target.getPropertyValue(name) || (styleProperty(name) && !name.startsWith("--") ? "" : undefined);
    },
    set(target, property) {
        if (property === "cssText" || typeof property === "string" && !property.startsWith("--") && styleProperty(camelToKebab(property)))
            throw domException("Failed to set the '" + property + "' property on 'CSSStyleDeclaration': These styles are computed, and therefore read-only.", "NoModificationAllowedError");
        return true;
    },
    has(target, property) {
        return property in target || (typeof property === "string"
            && (arrayIndex.test(property) ? property < namesOfComputed(target).length : !property.startsWith("--") && !!styleProperty(camelToKebab(property))));
    },
});
const getComputedStyle = (element, pseudo = "") => {
    if (!(element instanceof Element)) {
        const realm = mh.foreignRealm(element);
        if (realm && mh.nodeType(element) === 1)
            return realm.computedStyle(element, pseudo);
        throw new TypeError("Failed to execute 'getComputedStyle' on 'Window': parameter 1 is not of type 'Element'.");
    }
    pseudo = pseudo === null ? "" : `${pseudo}`;
    if (!pseudo.startsWith(":")) pseudo = "";
    if (/^::?(?:part|slotted)\(/i.test(pseudo)) throw new TypeError("This pseudo-element cannot be queried.");
    if (/^:(before|after|first-line|first-letter)$/i.test(pseudo)) pseudo = ":" + pseudo;
    return computedProxy(new ComputedStyleDeclaration(element, pseudo.toLowerCase()));
};

const consoleMethod = (level) => (...parts) => mh.log(level, parts);
const counters = new Map();
const timers = new Map();
const console = {
    log: consoleMethod(0),
    info: consoleMethod(0),
    debug: consoleMethod(0),
    warn: consoleMethod(1),
    error: consoleMethod(2),
    trace: consoleMethod(0),
    dir: consoleMethod(0),
    dirxml: consoleMethod(0),
    table: consoleMethod(0),
    group: consoleMethod(0),
    groupCollapsed: consoleMethod(0),
    groupEnd() {},
    assert(condition, ...parts) { if (!condition) consoleMethod(2)("Assertion failed:", ...parts); },
    count(label) {
        label = label === undefined ? "default" : String(label);
        const value = (counters.get(label) || 0) + 1;
        counters.set(label, value);
        consoleMethod(0)(label + ": " + value);
    },
    countReset(label) { counters.delete(label === undefined ? "default" : String(label)); },
    time(label) { timers.set(label === undefined ? "default" : String(label), performance.now()); },
    timeEnd(label) {
        label = label === undefined ? "default" : String(label);
        if (timers.has(label)) {
            consoleMethod(0)(label + ": " + (performance.now() - timers.get(label)).toFixed(3) + " ms");
            timers.delete(label);
        }
    },
    timeLog(label) {
        label = label === undefined ? "default" : String(label);
        if (timers.has(label))
            consoleMethod(0)(label + ": " + (performance.now() - timers.get(label)).toFixed(3) + " ms");
    },
};

const scrollTarget = (x, y, relative) => {
    let behavior = 0;
    if (typeof x === "object" && x) {
        behavior = scrollBehavior(x.behavior);
        y = x.top;
        x = x.left;
    }
    const position = mh.scrollPosition();
    let left = x === undefined ? position[0] : scrollCoordinate(x);
    let top = y === undefined ? position[1] : scrollCoordinate(y);
    if (relative) {
        left = position[0] + (x === undefined ? 0 : scrollCoordinate(x));
        top = position[1] + (y === undefined ? 0 : scrollCoordinate(y));
    }
    mh.scrollTo(left, top, behavior, relative);
};
const trustedEvent = (type, bubbles, cancelable) => {
    if (type === "beforeunload") return new BeforeUnloadEvent(beforeUnloadKey);
    if (type === "pagehide" || type === "pageshow") return new PageTransitionEvent(type);
    switch (type) {
    case "click":
    case "mousedown":
    case "mouseup":
        return new MouseEvent(type, { bubbles, cancelable, composed: true, view: global, detail: 1 });
    case "popstate":
        return new PopStateEvent(type, { bubbles, cancelable, state: readHistoryState() });
    case "focus":
    case "blur":
        windowFocus = type === "focus";
        return new FocusEvent(type, { bubbles, cancelable, view: global });
    default:
        return new Event(type, { bubbles, cancelable });
    }
};
const moduleRecords = new Map();
const moduleBases = new Map();
const moduleElements = new WeakMap();
const modulePreloads = new WeakMap();
let moduleSequence = 0;
let moduleImportMap = null;
const moduleURL = (specifier, base) => {
    if (!/^(?:[a-zA-Z][a-zA-Z\d+.-]*:|\/|\.\.?\/)/.test(specifier))
        return null;
    return new URL(specifier, base).href;
};
const readImportMap = () => {
    if (moduleImportMap)
        return moduleImportMap;
    const imports = new Map(), scopes = new Map();
    const addEntries = (target, entries, base) => {
        if (!entries || typeof entries !== "object" || Array.isArray(entries))
            return;
        for (const [key, value] of Object.entries(entries)) {
            const normalized = moduleURL(key, base) || key;
            if (!normalized || target.has(normalized))
                continue;
            let address = null;
            if (typeof value === "string") {
                try { address = moduleURL(value, base); } catch (error) {}
            }
            target.set(normalized, address);
        }
    };
    for (const script of document.querySelectorAll("script[type='importmap']")) {
        try {
            const map = JSON.parse(script.textContent), base = document.baseURI;
            addEntries(imports, map.imports, base);
            if (map.scopes && typeof map.scopes === "object") {
                for (const [scope, entries] of Object.entries(map.scopes)) {
                    const prefix = new URL(scope, base).href;
                    if (!scopes.has(prefix))
                        scopes.set(prefix, new Map());
                    addEntries(scopes.get(prefix), entries, base);
                }
            }
        } catch (error) { reportError(error); }
    }
    moduleImportMap = { imports, scopes };
    return moduleImportMap;
};
const resolveModuleAddress = (identifier, specifier) => {
    const base = moduleBases.get(identifier) || identifier || document.baseURI;
    specifier = String(specifier);
    const address = moduleURL(specifier, base);
    const normalized = address || specifier;
    const match = (entries) => {
        let key = entries.has(normalized) ? normalized : null;
        if (key === null) {
            for (const candidate of entries.keys()) {
                if (candidate.endsWith("/") && normalized.startsWith(candidate) && (key === null || candidate.length > key.length))
                    key = candidate;
            }
        }
        if (key === null)
            return null;
        const target = entries.get(key);
        if (target === null || key.endsWith("/") && !target.endsWith("/"))
            throw new TypeError("Import map blocks module: " + specifier);
        if (key === normalized)
            return target;
        const resolved = new URL(normalized.slice(key.length), target).href;
        if (!resolved.startsWith(target))
            throw new TypeError("Module specifier escapes its import map prefix.");
        return resolved;
    };
    const map = readImportMap();
    const scopes = Array.from(map.scopes.keys()).filter((prefix) => prefix === base || prefix.endsWith("/") && base.startsWith(prefix)).sort((first, second) => second.length - first.length);
    for (const scope of scopes) {
        const mapped = match(map.scopes.get(scope));
        if (mapped !== null)
            return mapped;
    }
    const mapped = match(map.imports);
    if (mapped !== null)
        return mapped;
    if (address !== null)
        return address;
    throw new TypeError("Unmapped module specifier: " + specifier);
};
const moduleType = (attributes, UnknownAttribute) => {
    if (!attributes)
        return "";
    for (const name of Object.keys(attributes)) {
        if (name !== "type")
            throw new UnknownAttribute(`The import attribute "${name}" is not supported.`);
    }
    const { type = "" } = attributes;
    if (type !== "" && type !== "json" && type !== "css")
        throw new TypeError(`"${type}" is not a valid module type.`);
    return type;
};
const resolveModule = (identifier, specifier, attributes) => {
    const type = moduleType(attributes, SyntaxError);
    const address = resolveModuleAddress(identifier, specifier);
    return type ? `${address}\n${type}` : address;
};
const parseModuleJson = JSON.parse;
const moduleValues = {
    json: { destination: "", accepts: essence => /^(?:application|text)\/json$|\+json$/.test(essence), read: parseModuleJson },
    css: { destination: "style", accepts: essence => essence === "text/css", read: text => {
        const sheet = new CSSStyleSheet();
        sheet.replaceSync(text);
        return sheet;
    } },
};
const prepareModuleSource = (identifier, source, cacheable) => new Promise((resolve) => {
    if (!mh.modulePrepare(identifier, source, cacheable, resolve))
        resolve();
});
const getModule = (identifier, credentials, source, base, cacheable = false) => {
    if (moduleRecords.has(identifier))
        return moduleRecords.get(identifier);
    const record = { identifier, credentials, base: base || identifier, dependencies: [], evaluation: null };
    moduleRecords.set(identifier, record);
    const [address, type] = identifier.split("\n");
    record.prepared = Promise.resolve().then(async () => {
        if (type) {
            const kind = moduleValues[type];
            const response = await fetchResource(address, { mode: "cors", credentials }, kind.destination);
            const mime = (response.headers.get("content-type") ?? "").split(";")[0].trim().toLowerCase();
            if (!response.ok || !kind.accepts(mime))
                throw new TypeError(`Module request failed: ${address}`);
            mh.moduleValue(identifier, kind.read(await response.text()));
            return record;
        }
        if (source === undefined) {
            const response = await fetchResource(identifier, { mode: "cors", credentials }, "script");
            if (!response.ok)
                throw new TypeError("Module request failed: " + identifier);
            const mime = response.headers.get("content-type") || "";
            if (!mh.javaScriptMime(mime))
                throw new TypeError("Module response has a non-JavaScript MIME type: " + mime);
            source = await response.text();
            record.base = response.url || identifier;
            const policy = response.headers.get("cache-control") || "";
            cacheable = response.status === 200 && record.base.startsWith("https://") && !/\bno-store\b/i.test(policy) && /\b(?:max-age|immutable)\b/i.test(policy);
        }
        moduleBases.set(identifier, record.base);
        await prepareModuleSource(identifier, source, cacheable);
        record.dependencies = mh.moduleCompile(identifier, source, record.base);
        return record;
    });
    return record;
};
const prepareModuleGraph = root => {
    if (root.preparation)
        return root.preparation;
    const seen = new Set([root.identifier]);
    const visit = async record => {
        await record.prepared;
        if (record.linkError)
            throw record.linkError;
        const dependencies = [];
        for (const request of record.dependencies) {
            const identifier = resolveModule(record.identifier, request.specifier, request.attributes);
            if (!seen.has(identifier)) {
                seen.add(identifier);
                dependencies.push(identifier);
            }
        }
        if (dependencies.length)
            await Promise.all(dependencies.map(identifier => visit(getModule(identifier, root.credentials))));
    };
    root.preparation = visit(root).then(() => {
        try { mh.moduleLink(root.identifier); }
        catch (error) { root.linkError = error; throw error; }
    });
    return root.preparation;
};
const evaluateModuleRecord = (record) => {
    if (!record.evaluation) {
        try { record.evaluation = Promise.resolve(mh.moduleEvaluate(record.identifier)).then(() => mh.moduleNamespace(record.identifier)); }
        catch (error) { record.evaluation = Promise.reject(error); }
    }
    return record.evaluation;
};
const importModule = async (base, specifier, attributes) => {
    moduleType(attributes, TypeError);
    const identifier = resolveModule(base, specifier, attributes);
    const referrer = moduleRecords.get(base);
    const record = getModule(identifier, referrer ? referrer.credentials : "same-origin");
    await prepareModuleGraph(record);
    return evaluateModuleRecord(record);
};
const preloadModule = (element, identifier, credentials) => {
    if (modulePreloads.get(element) === identifier)
        return;
    modulePreloads.set(element, identifier);
    const finish = (type) => {
        if (modulePreloads.get(element) !== identifier || !element.isConnected)
            return;
        const event = new Event(type);
        trustEvent(event);
        dispatch(element, event);
    };
    const record = getModule(identifier, credentials);
    record.prepared.then(() => finish("load"), () => {
        if (moduleRecords.get(identifier) === record)
            moduleRecords.delete(identifier);
        finish("error");
    });
};
const moduleControl = (action, element, source, identifier, base, credentials, cacheable) => {
    if (action === "preload") {
        preloadModule(element, identifier, credentials ? "include" : "same-origin");
        return 0;
    }
    if (action === "prepare") {
        if (!identifier)
            identifier = base.replace(/#.*$/, "") + "#matterhorn-module-" + (++moduleSequence);
        const record = getModule(identifier, credentials ? "include" : "same-origin", source, base, cacheable);
        const state = { record, status: 0 };
        moduleElements.set(element, state);
        prepareModuleGraph(record).then(() => { state.status = 1; mh.moduleChanged(); }, (error) => { reportError(error); state.status = -1; mh.moduleChanged(); });
        return 0;
    }
    const state = moduleElements.get(element);
    if (!state)
        return -1;
    if (action === "evaluate" && state.status === 1) {
        state.status = 2;
        evaluateModuleRecord(state.record).catch(reportError);
    }
    return state.status;
};

)js"
#include "script/fullscreen_prelude.inc"
R"js(
mh.register((target, type, bubbles, cancelable, animationName, elapsedTime, pseudoElement, animationId, animationEventKind, animationTimelineTime) => {
    if (type === "matterhorn:visual-viewport") {
        notifyVisualViewport();
        return true;
    }
    if (type === "matterhorn:screen-orientation") {
        dispatch(screenOrientation, trustEvent(new Event("change")));
        return true;
    }
    if (type === "colorschemechange" && !target) {
        notifyMediaQueryLists();
        return true;
    }
    if (type === "matterhorn:interactive") {
        windowHandlerNames.forEach(adoptBodyHandler);
        setReady("interactive");
        return true;
    }
    if (type === "matterhorn:stopped") {
        setReady("complete");
        return true;
    }
    if (type === "visibilitychange")
        rescheduleFrame();
    if (type === "load" && !target)
        setReady("complete");
    else if (type === "DOMContentLoaded" && mh.mediaAvailable())
        mh.watchMediaElements(mediaObserve);
    const animation = animationId ? animationById(animationId) : null;
    if (type === "matterhorn:animation-finished") {
        if (animation?.playState === "finished") {
            const finished = animationState(animation).finished;
            if (finished) { finished.settled = true; finished.resolve(animation); }
        }
        return true;
    }
    if (animationEventKind === 4 && animation) {
        const event = new AnimationPlaybackEvent("remove", { currentTime: elapsedTime * 1000,
            timelineTime: animation.timeline === null ? null : animationTimelineTime - timelineOrigins.get(animation.timeline) });
        trustEvent(event);
        const proceed = dispatch(animation, event);
        refreshAnimationRetention(animation, true);
        return proceed;
    }
    if (animationEventKind === 3 && animation) {
        const event = new AnimationPlaybackEvent("finish", { currentTime: elapsedTime * 1000,
            timelineTime: animation.timeline === null ? null : animationTimelineTime - timelineOrigins.get(animation.timeline) });
        trustEvent(event);
        const proceed = dispatch(animation, event);
        refreshAnimationRetention(animation, true);
        return proceed;
    }
    if (animationEventKind === 2 && animation) {
        const state = animationState(animation);
        if (state.finished && !state.explicitlyCancelled) {
            state.finished.reject(domException("The animation was cancelled.", "AbortError"));
            state.finished = null;
        }
        state.explicitlyCancelled = false;
        const event = new AnimationPlaybackEvent("cancel", { timelineTime: animation.timeline === null ? null : animationTimelineTime - timelineOrigins.get(animation.timeline) });
        trustEvent(event);
        const proceed = dispatch(animation, event);
        refreshAnimationRetention(animation, true);
        return proceed;
    }
    const event = animationName === undefined ? trustedEvent(type, bubbles, cancelable)
        : type === "hashchange" ? new HashChangeEvent(type, { oldURL: animationName, newURL: pseudoElement })
        : animationEventKind === 1
        ? new TransitionEvent(type, { bubbles, cancelable, propertyName: animationName, elapsedTime, pseudoElement, transition: animation })
        : ((created) => (animationEventState.get(created).elapsed = elapsedTime, created))(new AnimationEvent(type, { bubbles, cancelable, animationName, pseudoElement, animation }));
    trustEvent(event);
    if (type === "mousedown")
        keyboardFocus = false;
    const release = type === "click" ? holdSubmission(target) : null;
    const revert = type === "click" ? legacyPreActivation(target) : null;
    const proceed = dispatch(target || global, event) && !(event instanceof BeforeUnloadEvent && event.returnValue !== "");
    if (type === "click" && proceed && target instanceof Element)
        activateControl(target);
    else if (revert)
        revert();
    release?.();
    if (type === "load" && !target) {
        const show = new PageTransitionEvent("pageshow");
        dispatch(global, show);
    }
    if (type === "resize" && !target) {
        notifyMediaQueryLists();
        notifyVisualViewport();
    }
    if (type === "scroll" || type === "resize")
        scheduleGeometry();
    return proceed;
}, prototypeFor, (element) => {
    const previous = currentScript;
    currentScript = element;
    return previous;
}, scheduleGeometry, function controlAction(element, action, value) {
    if (action === "focusFragment") {
        const target = focusTarget(element);
        if (target)
            focusElement(target, true);
        else if (activeElement && !frameFocused)
            unfocusElement(activeElement, null);
    } else if (action === "frameFocus") {
        if (activeElement !== element || !frameFocused) {
            if (activeElement && !frameFocused && activeElement !== document.body)
                unfocusElement(activeElement, null);
            activeElement = element;
            frameFocused = true;
        }
    } else if (action === "leaveFrame") {
        if (frameFocused) {
            activeElement = null;
            frameFocused = false;
        }
    } else if (action === "choose") {
        finishChoices(value ? value.split(",").map(Number) : []);
    } else if (action === "dismissChoices") {
        finishChoices(null);
    } else if (action === "files") {
        finishFiles(value);
    } else if (fullscreenActions[action]) {
        return fullscreenActions[action](element);
    } else if (action === "revealDetails") {
        setDetailsOpen(element, true);
    } else if (action === "focus") {
        focusByPointer(element);
    } else if (action === "blur") {
        keyboardFocus = false;
        blurElement(element);
    } else if (action === "keydown") {
        keyboardFocus = true;
        return pressKey(element, value);
    } else if (action === "keyup") {
        dispatch(activeElement && !frameFocused ? activeElement : element, keyEvent("keyup", value, { cancelable: true }));
    } else if (action === "beforeinput" || action === "input") {
        const separator = value.indexOf("\n");
        const inputType = separator < 0 ? value : value.slice(0, separator);
        return dispatch(element, trustEvent(new InputEvent(action, { bubbles: true, cancelable: action === "beforeinput", composed: true, view: global,
            inputType, data: separator < 0 ? null : value.slice(separator + 1), isComposing: inputType === "insertCompositionText" })));
    } else if (action === "change") {
        const event = new Event("change", { bubbles: true });
        trustEvent(event);
        dispatch(element, event);
    } else if (action === "selectionKey") {
        keyboardFocus = true;
        const parts = value.split("+");
        const key = parts.pop();
        const shiftKey = parts.includes("Shift"), ctrlKey = parts.includes("Control"), metaKey = parts.includes("Meta");
        const target = activeElement || document.body || element;
        const event = keyEvent("keydown", key, { shiftKey, ctrlKey, metaKey, cancelable: true });
        if (dispatch(target, event) && !target.closest?.("input, textarea, select, [contenteditable]")) {
            const selection = documentSelection(document);
            const startsAt = selection.focusNode?.parentElement ?? target;
            const begin = () => {
                const event = new Event("selectstart", { bubbles: true, cancelable: true });
                trustEvent(event);
                return dispatch(startsAt, event);
            };
            if ((ctrlKey || metaKey) && key.toLowerCase() === "a") {
                if (!selection.isCollapsed || begin()) selection.selectAllChildren(document.body || element);
            } else {
                const towardsEnd = ["ArrowDown", "ArrowRight", "End"].includes(key);
                const horizontal = key === "ArrowLeft" || key === "ArrowRight";
                const edge = key === "Home" || key === "End";
                const arrow = horizontal || key === "ArrowUp" || key === "ArrowDown";
                const direction = horizontal ? towardsEnd ? "right" : "left" : towardsEnd ? "forward" : "backward";
                const granularity = edge ? ctrlKey || metaKey ? "documentboundary" : "lineboundary"
                    : horizontal ? ctrlKey || metaKey ? "word" : "character" : "line";
                if ((arrow || edge) && selection.rangeCount && (!shiftKey || !selection.isCollapsed || begin()))
                    selection.modify(shiftKey ? "extend" : "move", direction, granularity);
            }
        }
        dispatch(activeElement || target, keyEvent("keyup", key, { shiftKey, ctrlKey, metaKey, cancelable: true }));
    } else if (action === "dialogKey") {
        keyboardFocus = true;
        const dialog = modalDialogs[modalDialogs.length - 1];
        const popover = value === "Escape" ? dismissiblePopovers().pop() : null;
        if (!dialog && !popover)
            return controlAction(document.documentElement, "selectionKey", value);
        if (popover) {
            if (dispatch(activeElement || popover, keyEvent("keydown", value, { cancelable: true })))
                hidePopover(popover, true, true);
            dispatch(activeElement || document.body || popover, keyEvent("keyup", value, { cancelable: true }));
            return true;
        }
        const target = activeElement && !dialogInert(activeElement) ? activeElement : dialog;
        const shift = value === "ShiftTab";
        const key = shift ? "Tab" : value;
        const event = keyEvent("keydown", key, { shiftKey: shift, cancelable: true });
        if (dispatch(target, event) && modalDialogs[modalDialogs.length - 1] === dialog) {
            if (key === "Escape")
                requestDialogClose(dialog);
            else if (key === "Tab") {
                const candidates = dialogCandidates(dialog).filter(element => element.tabIndex >= 0);
                candidates.sort((a, b) => (a.tabIndex || 32768) - (b.tabIndex || 32768));
                const index = candidates.indexOf(activeElement);
                const next = index < 0 ? (shift ? candidates.length - 1 : 0) : (index + (shift ? -1 : 1) + candidates.length) % candidates.length;
                focusElement(candidates[next] || dialog);
            }
        }
        dispatch(activeElement || dialog, keyEvent("keyup", key, { shiftKey: shift, cancelable: true }));
    } else if (action === "submit") {
        const form = formOwner(element);
        if (form)
            submitImplicitly(form);
    }
    return true;
}, moduleControl, resolveModule, importModule, () => {
    document = mh.document();
    activeElement = null;
    frameFocused = false;
    windowFocus = null;
    mouseHover = null;
    currentScript = null;
    activeTouches.clear();
    readyState = "loading";
});
document = mh.document();

)js"
#include "script/idb_prelude.inc"
#include "script/worker_owner.inc"
#include "script/lock_prelude.inc"
R"js(const lockOperations = {
    check() {
        if (!mh.broadcastActive())
            throw domException("The document is not fully active.", "InvalidStateError");
        if (mh.origin() === "null")
            throw domException("Locks are not available for this origin.", "SecurityError");
    },
    request(...values) { mh.lockRequest(0, ...values); },
    release(id) { mh.lockRelease(0, id); },
    query(callback) { callback(mh.lockQuery()); },
};
mh.registerLocks((worker, id, status) => {
    if (worker)
        mh.workerSend(worker, ["lock", "notice", id, status], true);
    else
        receiveLock(id, status);
});
if (windowSecureContext)
    definePlatformMembers(Navigator.prototype, { get locks() { platformReceiver(this); return lockManager; } });
let cryptoKeys = null;
const platformTypes = { DOMPoint, DOMPointReadOnly, DOMRect, DOMRectReadOnly, DOMMatrix, DOMMatrixReadOnly, DOMQuad };
const windowPlatform = {
    describe(source) {
        if (fileListState.has(source))
            return ["FileList", ...fileListState.get(source)];
        if (pointState.has(source)) {
            const { x, y, z, w } = pointState.get(source);
            return [source instanceof DOMPoint ? "DOMPoint" : "DOMPointReadOnly", x, y, z, w];
        }
        if (isRect(source))
            return [source instanceof DOMRect ? "DOMRect" : "DOMRectReadOnly", source.x, source.y, source.width, source.height];
        if (matrixState.has(source)) {
            const { m, is2D } = matrixState.get(source);
            return [source instanceof DOMMatrix ? "DOMMatrix" : "DOMMatrixReadOnly", is2D, ...m];
        }
        if (isQuad(source))
            return ["DOMQuad", source.p1, source.p2, source.p3, source.p4];
        return null;
    },
    revive(type, values) {
        switch (type) {
        case "FileList":
            return new FileList(fileListKey, values);
        case "DOMMatrix": case "DOMMatrixReadOnly": {
            const [is2D, ...m] = values;
            return new platformTypes[type](is2D ? [m[0], m[1], m[4], m[5], m[12], m[13]] : m);
        }
        default:
            return new platformTypes[type](...values);
        }
    },
};
)js"
#include "script/clone_prelude.inc"
#include "script/broadcast_prelude.inc"
#include "script/device_owner.inc"
R"js(const popupRequested = features => {
    if (!Object.keys(features).length)
        return false;
    return !(features.location || features.toolbar) || !features.menubar || !(features.resizable ?? true) || !features.scrollbars || !features.status;
};
const windowProperties = {
    window: global,
    self: global,
    top: global,
    parent: global,
    frames: global,
    opener: null,
    frameElement: null,
    closed: false,
    status: "",
    length: 0,
    origin: mh.origin(),
    isSecureContext: windowSecureContext,
    originAgentCluster: true,
    crossOriginIsolated: false,
    document,
    history,
    navigator,
    clientInformation: navigator,
    Navigator,
    Permissions,
    PermissionStatus,
    FontFace,
    FontFaceSet,
    DataTransfer,
    ClipboardEvent,
    DataTransferItem,
    DataTransferItemList,
    Gamepad,
    GamepadButton,
    GamepadEvent,
    ...(windowSecureContext ? { StorageManager, Clipboard, ClipboardItem, Lock, LockManager } : {}),
    PluginArray,
    MimeTypeArray,
    screen,
    Screen,
    VisualViewport,
    ScreenOrientation,
    Location,
    localStorage,
    sessionStorage,
    StorageEvent,
    QuotaExceededError,
    console,
    customElements,
    EventTarget,
    Event,
    CustomEvent,
    AnimationTimeline,
    DocumentTimeline,
    AnimationEffect,
    KeyframeEffect,
    Animation,
    AnimationPlaybackEvent,
    BeforeUnloadEvent,
    PageTransitionEvent,
    CSSAnimation,
    CSSTransition,
    AnimationEvent,
    TransitionEvent,
    MessageEvent,
    MessageChannel,
    MessagePort,
    BroadcastChannel,
    UIEvent,
    MouseEvent,
    PointerEvent,
    FocusEvent,
    KeyboardEvent,
    InputEvent,
    CompositionEvent,
    SubmitEvent,
    ToggleEvent,
    ValidityState,
    ElementInternals,
    CustomStateSet,
    ProgressEvent,
    PopStateEvent,
    ErrorEvent,
    MediaQueryListEvent,
    PromiseRejectionEvent,
    HashChangeEvent,
    Touch,
    TouchList,
    TouchEvent,
    WheelEvent,
    Node,
    CharacterData,
    Text,
    Comment,
    DocumentType,
    DocumentFragment,
    ShadowRoot,
    CanvasRenderingContext2D,
    TextMetrics,
    CanvasGradient,
    CanvasPattern,
    Path2D,
    indexedDB,
    Worker,
    IDBFactory,
    IDBDatabase,
    IDBRequest,
    IDBOpenDBRequest,
    IDBTransaction,
    IDBObjectStore,
    IDBIndex,
    IDBCursor,
    IDBCursorWithValue,
    IDBKeyRange,
    IDBVersionChangeEvent,
    ImageData,
    ImageBitmap,
    createImageBitmap,
    Element,
    Document,
    HTMLDocument,
    XMLDocument,
    CDATASection,
    ProcessingInstruction,
    DOMParser,
    XMLSerializer,
    DOMImplementation,
    Attr,
    NamedNodeMap,
    DOMTokenList,
    DOMRect,
    DOMRectReadOnly,
    DOMQuad,
    DOMPoint,
    DOMPointReadOnly,
    DOMMatrix,
    DOMMatrixReadOnly,
    WebKitCSSMatrix: DOMMatrix,
    DOMRectList,
    CSSStyleDeclaration,
    CSSRule,
    CSSKeyframesRule,
    CSSKeyframeRule,
    CSSStyleRule,
    CSSStyleSheet,
    NodeList,
    HTMLCollection,
    HTMLFormControlsCollection,
    HTMLOptionsCollection,
    RadioNodeList,
    NodeFilter,
    TreeWalker,
    NodeIterator,
    Range,
    StaticRange,
    AbstractRange,
    Selection,
    MutationObserver,
    MutationRecord,
    WebKitMutationObserver: MutationObserver,
    IntersectionObserver,
    IntersectionObserverEntry,
    ResizeObserver,
    ResizeObserverEntry,
    ResizeObserverSize,
    MediaQueryList,
    URL,
    webkitURL: URL,
    URLSearchParams,
    Headers,
    Request,
    Response,
    FormData,
    FormDataEvent,
    AbortController,
    AbortSignal,
    XMLHttpRequest,
    XMLHttpRequestEventTarget,
    XMLHttpRequestUpload,
    TextEncoder,
    TextDecoder,
    Window,
    BarProp,
    DOMStringList,
    History,
    performance,
    Performance,
    PerformanceEntry,
    PerformanceNavigation,
    PerformanceNavigationTiming,
    PerformanceTiming,
    PerformanceResourceTiming,
    ...(windowSecureContext ? { PerformanceServerTiming } : {}),
    PerformanceObserver,
    PerformanceObserverEntryList,
    PerformanceMark,
    PerformanceMeasure,
    Blob,
    File,
    FileList,
    FileReader,
    Storage,
    CSS,
    fetch,
    setTimeout: timer(false, true),
    setInterval: timer(true, true),
    clearTimeout,
    clearInterval: clearTimeout,
    requestAnimationFrame,
    cancelAnimationFrame,
    webkitRequestAnimationFrame: requestAnimationFrame,
    webkitCancelAnimationFrame: cancelAnimationFrame,
    requestIdleCallback,
    cancelIdleCallback: clearTimeout,
    getComputedStyle,
    matchMedia: (media) => new MediaQueryList(media),
    scrollTo(x, y) { scrollTarget(x, y, false); },
    scrollBy(x, y) { scrollTarget(x, y, true); },
    alert(message) { mh.dialog(0, message === undefined ? "" : String(message), ""); },
    confirm(message) { return mh.dialog(1, message === undefined ? "" : String(message), ""); },
    prompt(message, value) { return mh.dialog(2, message === undefined ? "" : String(message), value === undefined ? "" : String(value)); },
    print() {},
    focus() { mh.windowAction(mh.currentFrameId(), 1); },
    moveTo(x, y) {},
    moveBy(x, y) {},
    resizeTo(width, height) {},
    resizeBy(x, y) {},
    blur() { mh.windowAction(mh.currentFrameId(), 2); },
    stop() {
    mh.stopLoading();
    setTimeout(activity => {
    for (const cancel of activity) {
    if (networkActivity.has(cancel))
    cancel();
    }
    }, 0, Array.from(networkActivity));
    },
    open(url = "", target = "_blank", features = "") {
    url = `${url}`;
    target = `${target}`;
    features = asciiLower(`${features}`);
    const separator = value => /[\t\n\f\r =,]/.test(value);
    let noopener = false, noreferrer = false, popup, bars = {}, index = 0;
    while (index < features.length) {
    while (index < features.length && separator(features[index])) ++index;
    const start = index;
    while (index < features.length && !separator(features[index])) ++index;
    const name = features.slice(start, index);
    while (index < features.length && features[index] !== "=" && features[index] !== "," && separator(features[index])) ++index;
    let value = "";
    if (index < features.length && separator(features[index])) {
    while (index < features.length && features[index] !== "," && separator(features[index])) ++index;
    const start = index;
    while (index < features.length && !separator(features[index])) ++index;
    value = features.slice(start, index);
    }
    const enabled = value === "" || value === "yes" || value === "true" || !!parseInt(value, 10);
    if (name === "noopener") noopener = enabled;
    if (name === "noreferrer") noreferrer = enabled;
    if (name === "popup") popup ??= enabled;
    if (name !== "" && name !== "noopener" && name !== "noreferrer") bars[name] ??= enabled;
    }
    const opened = mh.openWindow(url, target, false, noreferrer ? "no-referrer" : "", noopener || noreferrer,
    popup ?? popupRequested(bars));
    return opened;
    },
    close() { mh.windowAction(mh.currentFrameId(), 0); },
    postMessage: mh.framePostMessage(),
    getSelection() { return documentSelection(document); },
    reportError,
    structuredClone(value, options) { return cloneStructured(value, options); },
};
for (const name of Object.keys(windowProperties)) {
    const value = windowProperties[name];
    const enumerable = name !== "console" && !/^[A-Z]/.test(name) && !(typeof value === "function" && /^[A-Z]/.test(value.name));
    Object.defineProperty(global, name, { configurable: true, writable: true, enumerable, value });
}
if (graphicsAvailable) {
    for (const name of ["WebGLRenderingContext", "WebGLObject", "WebGLBuffer", "WebGLFramebuffer", "WebGLProgram", "WebGLRenderbuffer", "WebGLShader", "WebGLTexture",
        "WebGLUniformLocation", "WebGLActiveInfo", "WebGLShaderPrecisionFormat", "WebGLContextEvent"]) {
        const define = (value) => { Object.defineProperty(global, name, { configurable: true, writable: true, enumerable: false, value }); };
        Object.defineProperty(global, name, {
            configurable: true,
            get() {
                const value = loadGraphics().interfaces[name];
                define(value);
                return value;
            },
            set: define,
        });
    }
}
const windowMember = (name, read) => function () {
    if (this === undefined || this === null || this === global || this === homeWindow)
        return read();
    const owner = mh.windowTarget(this);
    if (owner === undefined)
        throw new TypeError("Illegal invocation");
    return owner[name];
};
Object.defineProperty(global, "document", { enumerable: true, get: windowMember("document", () => document) });
Object.defineProperty(global, "location", { enumerable: true, get: () => location, set: value => navigateLocation(value) });
getter(global, "opener", () => {
    const id = mh.windowOpener(mh.currentFrameId());
    return id === null ? null : iframeWindow(id);
}, value => {
    if (value === null) mh.windowOpener(mh.currentFrameId(), true);
    else Object.defineProperty(global, "opener", { value, writable: true, configurable: true, enumerable: true });
});
getter(global, "closed", () => mh.windowClosed(mh.currentFrameId()));
getter(global, "name", () => mh.windowName(), value => { mh.windowName(`${value}`); });
const replaceable = (name, get) => getter(global, name, get, value => {
    Object.defineProperty(global, name, { value, writable: true, enumerable: true, configurable: true });
});
for (const [name, value] of [["innerWidth", 0], ["innerHeight", 1], ["outerWidth", 0], ["outerHeight", 1], ["devicePixelRatio", 2]])
    replaceable(name, () => viewport()[value]);
for (const name of ["screenX", "screenY", "screenLeft", "screenTop"])
    replaceable(name, () => 0);
getter(global, "visualViewport", observeVisualViewport);
for (const name of ["scrollX", "pageXOffset"])
    replaceable(name, () => mh.scrollPosition()[0]);
for (const name of ["scrollY", "pageYOffset"])
    replaceable(name, () => mh.scrollPosition()[1]);
for (const name of ["locationbar", "menubar", "personalbar", "scrollbars", "statusbar", "toolbar"]) {
    const bar = platformInstance(BarProp);
    replaceable(name, () => bar);
}
if (mh.opaqueOrigin()) {
    const opaqueStorage = () => { throw domException("The document has an opaque origin.", "SecurityError"); };
    getter(global, "localStorage", opaqueStorage);
    getter(global, "sessionStorage", opaqueStorage);
    getter(global, "indexedDB", opaqueStorage);
}
replaceable("length", () => mh.frameRelations(mh.currentFrameId())?.length - 1 || 0);
replaceable("event", () => currentEvent);
global.scroll = global.scrollTo;
for (const property of Object.getOwnPropertyNames(EventTarget.prototype)) {
    if (property !== "constructor") {
        const operation = EventTarget.prototype[property];
        method(global, property, function (...arguments_) {
            return operation.apply(this === undefined || this === null || this === homeWindow ? global : this, arguments_);
        });
    }
}
installHandlers(global);
if (windowSecureContext)
    installHandlers(global, deviceEventTypes);
const portLinks = new Map();
const portLink = peer => {
    let link = portLinks.get(peer);
    if (!link)
        portLinks.set(peer, link = createPortRelay(mh.documentSerial() < peer ? 1 : 2, packet => mh.sendPortPacket(peer, packet)));
    return link;
};
const departPorts = (peer, endpoints) => {
    const link = portLink(peer), ids = link.reserve(endpoints.length);
    link.depart(ids, endpoints);
    return ids;
};
const receivePortPacket = (peer, packet) => portLink(peer).deliver(packet);
const receiveWindowMessage = (failed, graph, origin, source, endpoints, peer) => {
    let message = { data: null, ports: [] };
    if (!failed) {
        try { message = unpackPortMessage(graph, peer === undefined ? endpoints : portLink(peer).arrivals(endpoints)); }
        catch { failed = true; }
    }
    const event = new MessageEvent(failed ? "messageerror" : "message", { ...message, origin, source });
    trustEvent(event);
    dispatch(global, event);
};
const prepareWindowMessage = (message, targetOrigin, transfer, self, Exception) => {
    const options = targetOrigin && typeof targetOrigin === "object" ? targetOrigin : null;
    const value = options ? options.targetOrigin : targetOrigin;
    const target = value === undefined ? "/" : `${value}`;
    const origin = mh.origin();
    let expected = target;
    if (target !== "*" && target !== "/") {
        try { expected = new URL(target).origin; }
        catch { throw new Exception("Invalid target origin.", "SyntaxError"); }
        if (expected === "null")
            expected = "";
    }
    const items = options ? options.transfer : transfer;
    const transfers = items === undefined ? [] : Array.from(items);
    const packet = preparePortMessage(message, transfers, Exception);
    if (self) {
        packet.commit();
        setTimeout(() => {
            if (expected === "*" || expected === "/" || expected === mh.origin())
                receiveWindowMessage(false, packet.graph, origin, homeWindow, packet.endpoints);
        }, 0);
        return;
    }
    return [expected, packet.graph, packet.commit, packet.endpoints];
};

const fixedWindow = mh.keepsWindows();
const relations = { parent: null, top: null, frameElement: null };
const bindFrame = (parent, top, frameElement) => {
    const bound = relations.parent !== null;
    relations.parent = parent;
    relations.top = top === undefined ? parent : top;
    relations.frameElement = frameElement;
    if (bound)
        return;
    const related = name => () => {
        const id = mh.currentFrameId();
        return mh.windowClosed(id) && !mh.frameRelations(id) ? null : relations[name];
    };
    for (const key of ["window", "document", "location"]) {
        const descriptor = Object.getOwnPropertyDescriptor(global, key) ?? { value: global, writable: false, enumerable: true };
        Object.defineProperty(global, key, { ...descriptor, configurable: false });
    }
    Object.defineProperty(global, "top", { enumerable: true, configurable: false, get: related("top") });
    replaceable("parent", related("parent"));
    getter(global, "frameElement", related("frameElement"));
    for (const key of ["self", "frames"])
        Object.defineProperty(global, key, { value: global, writable: true, enumerable: true, configurable: true });
    mh.fixPrototype(global);
    mh.fixPrototype(Window.prototype);
};
mh.registerFrame(iframeWindow, (window, parent, top, frameElement) => {
    homeWindow = window;
    if (fixedWindow)
        return bindFrame(parent, top, frameElement);
    const properties = { window, self: window, frames: window, globalThis: window, parent, top: top === undefined ? parent : top, frameElement };
    for (const key of ["close", "focus", "blur"])
        properties[key] = window[key];
    for (const key of Object.keys(properties))
        Object.defineProperty(global, key, { configurable: true, writable: true, value: properties[key] });
}, prepareWindowMessage, receiveWindowMessage, DOMException, departPorts, receivePortPacket);

const ownWindowDescriptor = Reflect.getOwnPropertyDescriptor;
const getWindowPrototype = Reflect.getPrototypeOf;
const windowNamedLookup = name => {
    if (!name) return undefined;
    const frame = mh.windowNamedFrame(name);
    const elements = frame === undefined ? mh.windowNamedElements(name) : undefined;
    if (frame === undefined && !elements)
        return undefined;
    for (let prototype = EventTarget.prototype; prototype; prototype = getWindowPrototype(prototype)) {
        if (ownWindowDescriptor(prototype, name)) return undefined;
    }
    if (frame !== undefined)
        return frame;
    if (elements.length === 1)
        return elements[0];
    return nodeCollection(() => mh.windowNamedElements(name) || [], true);
};
const namedWindowProperties = mh.createWindowProperties(EventTarget.prototype, windowNamedLookup, Symbol.toStringTag);
Object.setPrototypeOf(Window.prototype, namedWindowProperties);
mh.installWindowIndices(index => {
    const relations = mh.frameRelations();
    if (index === undefined) return relations ? relations.length - 1 : 0;
    const child = relations?.[index + 1];
    return child === undefined ? undefined : iframeWindow(child);
});
for (const name of Object.getOwnPropertyNames(global)) {
    if (intrinsicGlobals.has(name))
        continue;
    const value = Object.getOwnPropertyDescriptor(global, name).value;
    if (typeof value === "function" && !value.name && Object.getOwnPropertyDescriptor(value, "name")?.configurable)
        Object.defineProperty(value, "name", { value: name });
    if (!/^[A-Z]/.test(name))
        continue;
    if (typeof value !== "function" || value.name !== name || !value.prototype || typeof value.prototype !== "object")
        continue;
    const prototype = value.prototype;
    if (!Object.prototype.hasOwnProperty.call(prototype, Symbol.toStringTag))
        Object.defineProperty(prototype, Symbol.toStringTag, { value: name, configurable: true });
    for (const key of Object.getOwnPropertyNames(prototype)) {
        const member = Object.getOwnPropertyDescriptor(prototype, key);
        if (key !== "constructor" && key[0] !== "_" && !member.enumerable && member.configurable)
            Object.defineProperty(prototype, key, { enumerable: true });
    }
}

for (const name of streamInterfaces)
    mh.defineLazy(global, name, () => webStreams()[name]);
for (const name of textTrackInterfaces)
    mh.defineLazy(global, name, () => loadTextTracks().interfaces[name]);
for (const name of deviceInterfaces)
    mh.defineLazy(global, name, () => loadDevices().interfaces[name]);

const setReady = (value) => {
    readyState = value;
    dispatch(document, trustEvent(new Event("readystatechange")));
};

return {
    fetchEventStream,
    ...responseStorage,
    registerCryptoKeys(operations) { cryptoKeys = operations; },
    mediaSourceOrigin: () => mh.origin(),
    registerMediaSourceHooks(attach, detach, readiness) {
        attachMediaSource = attach;
        detachMediaSource = detach;
        mediaSourceReadiness = readiness;
        mediaSourceAttributeChanged = (element, previous, value) => {
            if ((element.localName === "audio" || element.localName === "video")
                && (isMediaSourceUrl(previous) || isMediaSourceUrl(value)))
                mediaLoad(element, false);
        };
    },
    mediaSourceChanged(element) {
        const state = mediaElementState(element);
        state.posterPoll = 0;
        if (state.url)
            mediaSchedule(element, state);
    },
    setMediaObjectSource(element, source) {
        mediaElementState(element).objectSource = source;
        mediaLoad(element, true);
    },
    dispatchTrusted(target, event) {
        trustEvent(event);
        dispatch(target, event);
    },
    serializeMessage,
    installHandlers,
    createSockets(native) { return socketOperations = native; },
};
})(globalThis);
)js";

const usize kPreludeLength = sizeof(kPrelude) - 1;

const char kStreamLibrary[] = R"js((function (AbortController, DOMException, module, exports) {
)js"
#include "../../third_party/web_streams/ponyfill.inc"
R"js(
})
)js";

}
