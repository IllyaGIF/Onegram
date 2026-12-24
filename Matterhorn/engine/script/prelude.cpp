#include "script/prelude.h"

namespace mh::script {

const char kPrelude[] = R"js((function (global) {
"use strict";
const mh = global.__mh;
delete global.__mh;
const intrinsicGlobals = new Set(Object.getOwnPropertyNames(global));
let homeWindow = global;
let intlInstance = null;
let canonicalLocales = null;
let installIntlCore = null;
let formatjsConstructor = null;
let formatjsLocaleMethod = null;
if (!("Intl" in global)) {
    const intlRegistry = new Map();
    const intlRegistryKey = description => {
        description = String(description);
        let key = intlRegistry.get(description);
        if (key === undefined)
            intlRegistry.set(description, key = mh.intlRegistryKey(description));
        return key;
    };
    const defineIntlValue = (target, name, value) => Object.defineProperty(target, name, { value, configurable: true, writable: true });
    const formatjsBundles = ["PluralRules", "NumberFormat", "DateTimeFormat", "RelativeTimeFormat", "ListFormat", "DisplayNames"];
    const localeMethodTargets = {
        NumberFormat: [[Number.prototype, "toLocaleString"], [BigInt.prototype, "toLocaleString"]],
        DateTimeFormat: [[Date.prototype, "toLocaleString"], [Date.prototype, "toLocaleDateString"], [Date.prototype, "toLocaleTimeString"]]
    };
    const formatjsConstructors = new Map();
    const formatjsMethods = [];
    const lazyLocaleMethods = [];
    let coreInstalling = false;
    installIntlCore = () => {
        if (canonicalLocales !== null)
            return true;
        if (coreInstalling)
            return false;
        if (intlInstance === null)
            void global.Intl;
        if (intlInstance === null)
            throw new TypeError("Intl was replaced before it was initialized");
        coreInstalling = true;
        try {
            mh.installIntl(0, intlRegistryKey);
        } finally {
            coreInstalling = false;
        }
        canonicalLocales = intlInstance.getCanonicalLocales;
        return true;
    };
    formatjsLocaleMethod = (target, key) => formatjsMethods.find(entry => entry[0] === target && entry[1] === key)?.[2];
    formatjsConstructor = name => {
        let constructor = formatjsConstructors.get(name);
        if (constructor !== undefined)
            return constructor;
        installIntlCore();
        if (name === "DateTimeFormat" || name === "RelativeTimeFormat")
            formatjsConstructor("NumberFormat");
        if (name === "RelativeTimeFormat")
            formatjsConstructor("PluralRules");
        const intl = intlInstance;
        const targets = localeMethodTargets[name] ?? [];
        const preserved = nativeIntlConstructor(name) === undefined ? []
            : [[intl, name], ...targets].map(([target, key]) => [target, key, Object.getOwnPropertyDescriptor(target, key)]);
        try {
            mh.installIntl(formatjsBundles.indexOf(name) + 1, intlRegistryKey);
            constructor = Object.getOwnPropertyDescriptor(intl, name)?.value;
            for (const [target, key] of targets)
                formatjsMethods.push([target, key, Object.getOwnPropertyDescriptor(target, key)?.value]);
            const zone = name === "DateTimeFormat" ? mh.timeZone() : null;
            if (zone !== null) {
                try {
                    constructor.__setDefaultTimeZone(zone);
                } catch (error) {
                    if (!(error instanceof RangeError))
                        throw error;
                }
            }
        } finally {
            for (const [target, key, descriptor] of preserved) {
                if (descriptor)
                    Object.defineProperty(target, key, descriptor);
                else
                    delete target[key];
            }
        }
        formatjsConstructors.set(name, constructor);
        return constructor;
    };
    const installNativeLocaleMethods = name => {
        for (const [prototype, key, lazy, group] of lazyLocaleMethods) {
            if (group === name && Object.getOwnPropertyDescriptor(prototype, key)?.value === lazy)
                defineIntlValue(prototype, key, nativeLocaleMethod(prototype, key));
        }
    };
    Object.defineProperty(global, "Intl", {
        configurable: true,
        get() {
            const intl = {};
            intlInstance = intl;
            Object.defineProperty(intl, Symbol.toStringTag, { value: "Intl", configurable: true });
            Object.defineProperty(intl, intlRegistryKey("@formatjs/intlHostDefaultLocale"), { value: navigatorLanguages[0], configurable: true });
            defineIntlValue(global, "Intl", intl);
            for (const name of ["getCanonicalLocales", "Locale"]) {
                Object.defineProperty(intl, name, {
                    configurable: true,
                    get() {
                        if (!installIntlCore())
                            return undefined;
                        const descriptor = Object.getOwnPropertyDescriptor(intl, name);
                        return descriptor && "value" in descriptor ? descriptor.value : undefined;
                    },
                    set(value) { defineIntlValue(intl, name, value); }
                });
            }
            if (collatorLocaleSet() !== null)
                defineIntlValue(intl, "Collator", IntlCollator);
            for (const name of formatjsBundles) {
                let installing = false;
                const descriptor = {
                    configurable: true,
                    get() {
                        if (installing)
                            return undefined;
                        installing = true;
                        try {
                            const native = nativeIntlConstructor(name);
                            if (native !== undefined) {
                                defineIntlValue(intl, name, native);
                                installNativeLocaleMethods(name);
                                return native;
                            }
                            formatjsConstructor(name);
                            return Object.getOwnPropertyDescriptor(intl, name)?.value;
                        } catch (error) {
                            if (Object.getOwnPropertyDescriptor(intl, name)?.configurable)
                                Object.defineProperty(intl, name, descriptor);
                            throw error;
                        } finally {
                            installing = false;
                        }
                    },
                    set(value) { defineIntlValue(intl, name, value); }
                };
                Object.defineProperty(intl, name, descriptor);
            }
            for (const [group, targets] of Object.entries(localeMethodTargets)) {
                for (const [prototype, name] of targets) {
                    const original = prototype[name];
                    const lazy = {
                        [name](...args) {
                            void intl[group];
                            const method = prototype[name];
                            return Reflect.apply(method === lazy ? original : method, this, args);
                        }
                    }[name];
                    lazyLocaleMethods.push([prototype, name, lazy, group]);
                    defineIntlValue(prototype, name, lazy);
                }
            }
            return intl;
        },
        set(value) { defineIntlValue(global, "Intl", value); }
    });
}

const listeners = new WeakMap();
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
const broadcastState = new WeakMap();
const broadcastRetained = new Set();
const refreshBroadcastRetention = target => {
    const state = broadcastState.get(target);
    if (!state)
        return;
    const listening = !state.closed && state.id && ["message", "messageerror"].some(type => listeners.get(target)?.get(type)?.length || handlers.get(target)?.has(type));
    if (listening)
        broadcastRetained.add(target);
    else
        broadcastRetained.delete(target);
};
const passiveByDefault = (target, type) => (type === "touchstart" || type === "touchmove" || type === "wheel" || type === "mousewheel")
    && (target === global || target === homeWindow || target === document || target === document?.body || target === document?.documentElement);
const touchBlockers = new WeakSet();
const refreshTouchBlocking = (target, type) => {
    if (type !== "touchstart" && type !== "touchmove")
        return;
    const map = listeners.get(target);
    const inline = handlers.get(target);
    const blocking = ["touchstart", "touchmove"].some(name => map?.get(name)?.some(entry => !entry.passive) || (inline?.has(name) && !passiveByDefault(target, name)));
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
const dispatchingEvents = new WeakSet();
const eventPaths = new WeakMap();
const uninitializedEvents = new WeakSet();
const passiveEvents = new WeakSet();
const eventSlots = new WeakMap();
const eventSlot = event => {
    const state = eventSlots.get(event);
    if (!state)
        throw new TypeError("Illegal invocation");
    return state;
};
const trustedAccessor = () => Object.getOwnPropertyDescriptor({ get isTrusted() { return eventSlot(this).trusted; } }, "isTrusted").get;
const trustEvent = (event, timeStamp) => {
    const state = eventSlot(event);
    state.trusted = true;
    if (timeStamp !== undefined)
        eventSlot(state).timeStamp = timeStamp;
    return event;
};
const eventFields = (constructor, names) => {
    for (const name of names) {
        const get = Object.getOwnPropertyDescriptor({ get [name]() {
            const state = eventSlot(this);
            if (!(name in state))
                throw new TypeError("Illegal invocation");
            return state[name];
        } }, name).get;
        Object.defineProperty(constructor.prototype, name, { get, enumerable: true, configurable: true });
    }
};
const eventInit = (event, values) => Object.assign(eventSlot(event), values);
const modifierState = (state, key) => {
    key = `${key}`;
    if (key === "Control") return state.ctrlKey;
    if (key === "Shift") return state.shiftKey;
    if (key === "Alt") return state.altKey;
    if (key === "Meta") return state.metaKey;
    return !!state.modifiers?.[key];
};
const modifierInit = init => ({
    ctrlKey: !!init.ctrlKey, shiftKey: !!init.shiftKey, altKey: !!init.altKey, metaKey: !!init.metaKey,
    modifiers: Object.fromEntries(["AltGraph", "CapsLock", "Fn", "FnLock", "Hyper", "NumLock", "ScrollLock", "Super", "Symbol", "SymbolLock"]
        .map(key => [key, !!init["modifier" + key]])),
});
const handlers = new WeakMap();
const inlineHandlers = new WeakMap();
const nodeState = new WeakMap();
const shadowState = new WeakMap();
const define = (target, name, descriptor) => Object.defineProperty(target, name, Object.assign({ configurable: true, enumerable: true }, descriptor));
const getter = (target, name, get, set) => define(target, name, set ? { get, set } : { get });
const method = (target, name, value) => Object.defineProperty(target, name, { configurable: true, writable: true, enumerable: false, value });
const illegalInvocation = () => new TypeError("Illegal invocation");
const windowSecureContext = /^(?:https:|http:\/\/(?:localhost|[a-z0-9.-]+\.localhost|127(?:\.\d+){3}|\[::1\])(?::\d+)?(?:[/?#]|$))/i.test(mh.href());
let collatorLocales;
const collatorLocaleSet = () => {
    if (collatorLocales === undefined) {
        const locales = mh.collatorLocales();
        collatorLocales = locales === null ? null : new Set(locales.map(locale => locale.replace(/_/g, "-")));
    }
    return collatorLocales;
};
const unicodeExtension = tag => {
    const privateUse = tag.indexOf("-x-");
    const match = /-u((?:-[a-z0-9]{2,8})+)/.exec(privateUse < 0 ? tag : tag.slice(0, privateUse));
    return match ? { start: match.index, text: match[0], subtags: match[1].slice(1).split("-") } : null;
};
const withoutUnicodeExtension = tag => {
    const extension = unicodeExtension(tag);
    return extension ? tag.slice(0, extension.start) + tag.slice(extension.start + extension.text.length) : tag;
};
const bestAvailableLocale = (available, tag) => {
    let candidate = tag;
    while (candidate) {
        if (available.has(candidate))
            return candidate;
        let position = candidate.lastIndexOf("-");
        if (position < 0)
            return undefined;
        if (position >= 2 && candidate[position - 2] === "-")
            position -= 2;
        candidate = candidate.slice(0, position);
    }
    return undefined;
};
const bestCollatorLocale = tag => bestAvailableLocale(collatorLocaleSet(), tag);
const intlOption = (options, property, type, values, fallback) => {
    let value = options[property];
    if (value === undefined)
        return fallback;
    value = type === "boolean" ? Boolean(value) : String(value);
    if (values !== undefined && !values.includes(value))
        throw new RangeError(`Value ${value} out of range for Intl.Collator options property ${property}`);
    return value;
};
const collatorState = new WeakMap();
const collatorStrengths = { base: [0, 0], accent: [1, 0], case: [0, 1], variant: [2, 0] };
const collatorCaseFirst = { false: 0, upper: 1, lower: 2 };
const collatorHandle = (locale, usage, sensitivity, ignorePunctuation, numeric, caseFirst) => {
    const icuLocale = withoutUnicodeExtension(locale).replace(/-/g, "_") + (usage === "search" ? "@collation=search" : "");
    const [strength, caseLevel] = collatorStrengths[sensitivity];
    const handle = mh.collator(icuLocale, strength, caseLevel, ignorePunctuation ? 1 : 0, numeric ? 1 : 0, collatorCaseFirst[caseFirst]);
    if (handle === null)
        throw new RangeError("Unable to create a collator for this locale");
    return handle;
};
const collatorDefaultLocale = () => bestCollatorLocale(navigatorLanguages[0]) ?? bestCollatorLocale(navigatorLanguages[1]) ?? "en";
const resolveCollatorLocale = requested => {
    for (const tag of requested) {
        const extension = unicodeExtension(tag);
        const locale = bestCollatorLocale(extension ? withoutUnicodeExtension(tag) : tag);
        if (locale !== undefined)
            return { locale, extension };
    }
    return { locale: collatorDefaultLocale(), extension: null };
};
const extensionKeyword = (extension, key) => {
    if (!extension)
        return undefined;
    const subtags = extension.subtags;
    for (let index = 0; index < subtags.length; ++index) {
        if (subtags[index].length !== 2)
            continue;
        if (subtags[index] === key) {
            const values = [];
            for (let next = index + 1; next < subtags.length && subtags[next].length > 2; ++next)
                values.push(subtags[next]);
            return values.length ? values.join("-") : "true";
        }
    }
    return undefined;
};
const IntlCollator = function Collator(locales, options) {
    if (new.target === undefined)
        return new IntlCollator(locales, options);
    const requested = canonicalizeLocaleList(locales);
    if (options === undefined)
        options = Object.create(null);
    else if (options === null)
        throw new TypeError("Cannot convert null to object");
    else
        options = Object(options);
    const usage = intlOption(options, "usage", "string", ["sort", "search"], "sort");
    intlOption(options, "localeMatcher", "string", ["lookup", "best fit"], "best fit");
    const collation = intlOption(options, "collation", "string", undefined, undefined);
    if (collation !== undefined && !/^[a-z0-9]{3,8}(?:-[a-z0-9]{3,8})*$/i.test(collation))
        throw new RangeError(`Invalid collation: ${collation}`);
    const numericOption = intlOption(options, "numeric", "boolean", undefined, undefined);
    const caseFirstOption = intlOption(options, "caseFirst", "string", ["upper", "lower", "false"], undefined);
    const { locale, extension } = resolveCollatorLocale(requested);
    const keywords = [];
    let numeric = false;
    const numericKeyword = extensionKeyword(extension, "kn");
    if (numericKeyword === "true" || numericKeyword === "false") {
        numeric = numericKeyword === "true";
        if (numericOption === undefined || numericOption === numeric)
            keywords.push(numeric ? "kn" : "kn-false");
    }
    if (numericOption !== undefined)
        numeric = numericOption;
    let caseFirst = "false";
    const caseFirstKeyword = extensionKeyword(extension, "kf");
    if (caseFirstKeyword === "upper" || caseFirstKeyword === "lower" || caseFirstKeyword === "false") {
        caseFirst = caseFirstKeyword;
        if (caseFirstOption === undefined || caseFirstOption === caseFirst)
            keywords.unshift(`kf-${caseFirst}`);
    }
    if (caseFirstOption !== undefined)
        caseFirst = caseFirstOption;
    const sensitivity = intlOption(options, "sensitivity", "string", ["base", "accent", "case", "variant"], "variant");
    const ignorePunctuation = intlOption(options, "ignorePunctuation", "boolean", undefined, false);
    const resolvedLocale = keywords.length ? `${locale}-u-${keywords.join("-")}` : locale;
    collatorState.set(this, {
        locale: resolvedLocale, usage, sensitivity, ignorePunctuation, numeric, caseFirst,
        handle: collatorHandle(locale, usage, sensitivity, ignorePunctuation, numeric, caseFirst), compare: undefined
    });
};
const collatorBrand = (value, name) => {
    const state = collatorState.get(value);
    if (!state)
        throw new TypeError(`Method Intl.Collator.prototype.${name} called on incompatible receiver`);
    return state;
};
Object.defineProperty(IntlCollator, "length", { value: 0 });
Object.defineProperty(IntlCollator, "prototype", { writable: false });
method(IntlCollator, "supportedLocalesOf", {
    supportedLocalesOf(locales, options) {
        const requested = canonicalizeLocaleList(locales);
        if (options !== undefined) {
            if (options === null)
                throw new TypeError("Cannot convert null to object");
            intlOption(Object(options), "localeMatcher", "string", ["lookup", "best fit"], "best fit");
        }
        return requested.filter(tag => bestCollatorLocale(withoutUnicodeExtension(tag)) !== undefined);
    }
}.supportedLocalesOf);
Object.defineProperty(IntlCollator.prototype, "compare", {
    configurable: true,
    enumerable: false,
    get: {
        get compare() {
            const state = collatorBrand(this, "compare");
            if (!state.compare) {
                const handle = state.handle;
                state.compare = (x, y) => mh.collatorCompare(handle, String(x), String(y));
            }
            return state.compare;
        }
    }.__lookupGetter__("compare")
});
method(IntlCollator.prototype, "resolvedOptions", {
    resolvedOptions() {
        const state = collatorBrand(this, "resolvedOptions");
        return {
            locale: state.locale, usage: state.usage, sensitivity: state.sensitivity, ignorePunctuation: state.ignorePunctuation,
            collation: "default", numeric: state.numeric, caseFirst: state.caseFirst
        };
    }
}.resolvedOptions);
Object.defineProperty(IntlCollator.prototype, Symbol.toStringTag, { value: "Intl.Collator", configurable: true });
let defaultCollatorHandle;
const nativeLocaleCompare = String.prototype.localeCompare;
method(String.prototype, "localeCompare", {
    localeCompare(that, locales = undefined, options = undefined) {
        if (this === undefined || this === null)
            throw new TypeError("String.prototype.localeCompare called on null or undefined");
        if (collatorLocaleSet() === null)
            return Reflect.apply(nativeLocaleCompare, this, [that]);
        const string = String(this);
        that = String(that);
        if (locales !== undefined || options !== undefined)
            return mh.collatorCompare(collatorState.get(new IntlCollator(locales, options)).handle, string, that);
        if (defaultCollatorHandle === undefined)
            defaultCollatorHandle = collatorHandle(collatorDefaultLocale(), "sort", "variant", false, false, "false");
        return mh.collatorCompare(defaultCollatorHandle, string, that);
    }
}.localeCompare);
const deprecatedLanguages = new Set(["bh", "in", "iw", "ji", "jw", "mo", "sh", "tl", "tw"]);
const deprecatedRegions = new Set(["AN", "BU", "CS", "CT", "DD", "DY", "FQ", "FX", "HV", "JT", "MI", "NH", "NQ", "NT", "PC", "PU", "PZ", "QU", "RH", "SU", "TP", "UK", "VD", "WK", "YD", "YU", "ZR"]);
const simpleLanguageTag = tag => {
    const match = /^([a-z]{2})(?:-([a-z]{4}))?(?:-([a-z]{2}))?$/i.exec(tag);
    if (!match)
        return undefined;
    const language = match[1].toLowerCase();
    const script = match[2] === undefined ? undefined : match[2][0].toUpperCase() + match[2].slice(1).toLowerCase();
    const region = match[3]?.toUpperCase();
    if (deprecatedLanguages.has(language) || script === "Qaai" || region !== undefined && deprecatedRegions.has(region))
        return undefined;
    return language + (script === undefined ? "" : "-" + script) + (region === undefined ? "" : "-" + region);
};
const arrayLikeValues = locales => {
    const object = Object(locales);
    const length = Math.min(Math.max(Math.trunc(Number(object.length)) || 0, 0), Number.MAX_SAFE_INTEGER);
    const values = [];
    for (let index = 0; index < length; ++index) {
        if (index in object)
            values.push(object[index]);
    }
    return values;
};
const canonicalizeLocaleList = locales => {
    if (locales === undefined)
        return [];
    if (typeof locales !== "string" && canonicalLocales !== null)
        return Reflect.apply(canonicalLocales, undefined, [locales]);
    if (locales === null)
        throw new TypeError("Cannot convert null to object");
    const values = typeof locales === "string" ? [locales] : arrayLikeValues(locales);
    const result = [];
    for (const value of values) {
        const tag = typeof value === "string" ? simpleLanguageTag(value) : undefined;
        if (tag === undefined) {
            if (installIntlCore === null || !installIntlCore())
                throw new TypeError("Intl locale canonicalization is unavailable");
            return Reflect.apply(canonicalLocales, undefined, [values]);
        }
        if (!result.includes(tag))
            result.push(tag);
    }
    return result;
};
const intlPrototype = (newTarget, fallback) => {
    const prototype = newTarget.prototype;
    return prototype !== null && (typeof prototype === "object" || typeof prototype === "function") ? prototype : fallback;
};
const intlOptionsObject = options => {
    if (options === undefined)
        return Object.create(null);
    if (options === null)
        throw new TypeError("Cannot convert null to object");
    return Object(options);
};
const intlOptionReader = (options, owner) => {
    const snapshot = Object.create(null);
    const read = (property, type, values, fallback) => {
        let value = options[property];
        if (value === undefined)
            return fallback;
        value = type === "boolean" ? Boolean(value) : `${value}`;
        if (values !== undefined && !values.includes(value))
            throw new RangeError(`Value ${value} out of range for ${owner} options property ${property}`);
        snapshot[property] = value;
        return value;
    };
    const raw = property => {
        const value = options[property];
        if (value !== undefined)
            snapshot[property] = value;
        return value;
    };
    const number = (property, value, minimum, maximum, fallback) => {
        if (value === undefined)
            return fallback;
        value = +value;
        if (Number.isNaN(value) || value < minimum || value > maximum)
            throw new RangeError(`${property} value is out of range`);
        value = Math.floor(value);
        snapshot[property] = value;
        return value;
    };
    return { read, raw, number, snapshot };
};
const unicodeTypePattern = /^[a-z0-9]{3,8}(?:-[a-z0-9]{3,8})*$/i;
const localeListSet = command => {
    const locales = mh.intlData(command);
    return locales === null ? null : new Set(locales.map(locale => locale.replace(/_/g, "-")));
};
let numberLocales;
let dateLocales;
const numberLocaleSet = () => numberLocales === undefined ? numberLocales = localeListSet(0) : numberLocales;
const dateLocaleSet = () => dateLocales === undefined ? dateLocales = localeListSet(1) : dateLocales;
let intlLibraryVersion;
const intlVersion = () => intlLibraryVersion === undefined ? intlLibraryVersion = mh.intlData(7) : intlLibraryVersion;
const lookupLocale = (available, requested) => {
    for (const tag of requested) {
        const locale = bestAvailableLocale(available, withoutUnicodeExtension(tag));
        if (locale !== undefined)
            return { locale, extension: unicodeExtension(tag) };
    }
    return { locale: bestAvailableLocale(available, navigatorLanguages[0]) ?? bestAvailableLocale(available, navigatorLanguages[1]) ?? "en", extension: null };
};
const supportedLocales = (available, locales, options) => {
    const requested = canonicalizeLocaleList(locales);
    if (options !== undefined) {
        if (options === null)
            throw new TypeError("Cannot convert null to object");
        intlOption(Object(options), "localeMatcher", "string", ["lookup", "best fit"], "best fit");
    }
    return requested.filter(tag => bestAvailableLocale(available, withoutUnicodeExtension(tag)) !== undefined);
};
const icuLocaleId = locale => locale.replace(/-/g, "_");
const localeNumberingSystems = new Map();
const localeNumberingSystem = locale => {
    let system = localeNumberingSystems.get(locale);
    if (system === undefined)
        localeNumberingSystems.set(locale, system = mh.intlData(2, icuLocaleId(locale)) ?? "latn");
    return system;
};
const nativeIntlConstructor = name => {
    if (name === "NumberFormat")
        return numberLocaleSet() === null ? undefined : NativeNumberFormat;
    if (name === "DateTimeFormat")
        return dateLocaleSet() === null ? undefined : NativeDateTimeFormat;
    return undefined;
};
const intlMethod = (target, name, value) => Object.defineProperty(target, name, { configurable: true, writable: true, enumerable: false, value });
const sanctionedUnits = new Set(["acre", "bit", "byte", "celsius", "centimeter", "day", "degree", "fahrenheit", "fluid-ounce", "foot", "gallon",
    "gigabit", "gigabyte", "gram", "hectare", "hour", "inch", "kilobit", "kilobyte", "kilogram", "kilometer", "liter", "megabit", "megabyte",
    "meter", "microsecond", "mile", "mile-scandinavian", "milliliter", "millimeter", "millisecond", "minute", "month", "nanosecond", "ounce",
    "percent", "petabyte", "pound", "second", "stone", "terabit", "terabyte", "week", "yard", "year"]);
const wellFormedUnit = unit => {
    if (sanctionedUnits.has(unit))
        return true;
    const separator = unit.indexOf("-per-");
    return separator > 0 && sanctionedUnits.has(unit.slice(0, separator)) && sanctionedUnits.has(unit.slice(separator + 5));
};
const roundingModes = ["ceil", "floor", "expand", "trunc", "halfCeil", "halfFloor", "halfExpand", "halfTrunc", "halfEven"];
const roundingIncrements = [1, 2, 5, 10, 20, 25, 50, 100, 200, 250, 500, 1000, 2000, 2500, 5000];
const numberGroupings = ["auto", "always", "false", "min2"];
const numberPartTypes = ["integer", "fraction", "decimal", "exponentSeparator", "exponentMinusSign", "exponentInteger", "group", "currency", "percentSign", "unknown", "minusSign"];
const currencyStyles = { symbol: 2, code: 3, name: 4 };
const numberFormatState = new WeakMap();
const currencyFractionDigits = currency => {
    const digits = mh.intlData(3, currency);
    return digits >= 0 ? digits : 2;
};
const createNumberFormat = (locales, options) => {
    const requested = canonicalizeLocaleList(locales);
    const reader = intlOptionReader(intlOptionsObject(options), "Intl.NumberFormat");
    const { read, raw, number } = reader;
    read("localeMatcher", "string", ["lookup", "best fit"], "best fit");
    const numberingSystem = read("numberingSystem", "string", undefined, undefined);
    if (numberingSystem !== undefined && !unicodeTypePattern.test(numberingSystem))
        throw new RangeError(`Invalid numberingSystem: ${numberingSystem}`);
    const { locale, extension } = lookupLocale(numberLocaleSet(), requested);
    const defaultSystem = localeNumberingSystem(locale);
    const systemKeyword = extensionKeyword(extension, "nu");
    let supported = (systemKeyword === undefined || systemKeyword === defaultSystem)
        && (numberingSystem === undefined || numberingSystem.toLowerCase() === defaultSystem);
    const style = read("style", "string", ["decimal", "percent", "currency", "unit"], "decimal");
    let currency = read("currency", "string", undefined, undefined);
    if (currency === undefined) {
        if (style === "currency")
            throw new TypeError("Currency code is required with currency style.");
    } else if (!/^[a-z]{3}$/i.test(currency))
        throw new RangeError(`Invalid currency code : ${currency}`);
    const currencyDisplay = read("currencyDisplay", "string", ["code", "symbol", "narrowSymbol", "name"], "symbol");
    const currencySign = read("currencySign", "string", ["standard", "accounting"], "standard");
    const unit = read("unit", "string", undefined, undefined);
    if (unit === undefined) {
        if (style === "unit")
            throw new TypeError("Unit is required with unit style.");
    } else if (!wellFormedUnit(unit))
        throw new RangeError(`Invalid unit argument for Intl.NumberFormat() '${unit}'`);
    read("unitDisplay", "string", ["short", "narrow", "long"], "short");
    if (style === "currency")
        currency = currency.toUpperCase();
    const notation = read("notation", "string", ["standard", "scientific", "engineering", "compact"], "standard");
    let minimumFractionDefault = 0;
    let maximumFractionDefault = style === "percent" ? 0 : 3;
    if (style === "currency" && notation === "standard")
        minimumFractionDefault = maximumFractionDefault = currencyFractionDigits(currency);
    const minimumIntegerDigits = number("minimumIntegerDigits", raw("minimumIntegerDigits"), 1, 21, 1);
    let minimumFractionDigits = raw("minimumFractionDigits");
    let maximumFractionDigits = raw("maximumFractionDigits");
    let minimumSignificantDigits = raw("minimumSignificantDigits");
    let maximumSignificantDigits = raw("maximumSignificantDigits");
    const roundingIncrement = number("roundingIncrement", raw("roundingIncrement"), 1, 5000, 1);
    if (!roundingIncrements.includes(roundingIncrement))
        throw new RangeError(`Invalid rounding increment ${roundingIncrement}`);
    const roundingMode = read("roundingMode", "string", roundingModes, "halfExpand");
    const roundingPriority = read("roundingPriority", "string", ["auto", "morePrecision", "lessPrecision"], "auto");
    const trailingZeroDisplay = read("trailingZeroDisplay", "string", ["auto", "stripIfInteger"], "auto");
    if (roundingIncrement !== 1)
        maximumFractionDefault = minimumFractionDefault;
    const hasSignificant = minimumSignificantDigits !== undefined || maximumSignificantDigits !== undefined;
    const hasFraction = minimumFractionDigits !== undefined || maximumFractionDigits !== undefined;
    let needSignificant = true;
    let needFraction = true;
    if (roundingPriority === "auto") {
        needSignificant = hasSignificant;
        if (needSignificant || !hasFraction && notation === "compact")
            needFraction = false;
    }
    if (needSignificant) {
        if (hasSignificant) {
            minimumSignificantDigits = number("minimumSignificantDigits", minimumSignificantDigits, 1, 21, 1);
            maximumSignificantDigits = number("maximumSignificantDigits", maximumSignificantDigits, minimumSignificantDigits, 21, 21);
        } else {
            minimumSignificantDigits = 1;
            maximumSignificantDigits = 21;
        }
    }
    if (needFraction) {
        if (hasFraction) {
            minimumFractionDigits = number("minimumFractionDigits", minimumFractionDigits, 0, 100, undefined);
            maximumFractionDigits = number("maximumFractionDigits", maximumFractionDigits, 0, 100, undefined);
            if (minimumFractionDigits === undefined)
                minimumFractionDigits = Math.min(minimumFractionDefault, maximumFractionDigits);
            else if (maximumFractionDigits === undefined)
                maximumFractionDigits = Math.max(maximumFractionDefault, minimumFractionDigits);
            else if (minimumFractionDigits > maximumFractionDigits)
                throw new RangeError("maximumFractionDigits value is out of range");
        } else {
            minimumFractionDigits = minimumFractionDefault;
            maximumFractionDigits = maximumFractionDefault;
        }
    }
    let roundingType;
    if (!needSignificant && !needFraction)
        roundingType = "morePrecision";
    else if (roundingPriority === "auto")
        roundingType = needSignificant ? "significantDigits" : "fractionDigits";
    else
        roundingType = roundingPriority;
    if (roundingIncrement !== 1) {
        if (roundingType !== "fractionDigits")
            throw new TypeError("roundingIncrement requires fraction digit rounding");
        if (maximumFractionDigits !== minimumFractionDigits)
            throw new RangeError("maximumFractionDigits must equal minimumFractionDigits with roundingIncrement");
    }
    read("compactDisplay", "string", ["short", "long"], "short");
    let useGrouping = raw("useGrouping");
    const defaultGrouping = notation === "compact" ? "min2" : "auto";
    if (useGrouping === undefined)
        useGrouping = defaultGrouping;
    else if (useGrouping === true)
        useGrouping = "always";
    else if (!useGrouping)
        useGrouping = false;
    else {
        useGrouping = `${useGrouping}`;
        if (useGrouping === "true" || useGrouping === "false")
            useGrouping = defaultGrouping;
        else if (!["min2", "auto", "always"].includes(useGrouping))
            throw new RangeError(`Value ${useGrouping} out of range for Intl.NumberFormat options property useGrouping`);
    }
    if (reader.snapshot.useGrouping !== undefined)
        reader.snapshot.useGrouping = useGrouping;
    const signDisplay = read("signDisplay", "string", ["auto", "never", "always", "exceptZero", "negative"], "auto");
    const nativeStyle = style === "decimal" ? 0 : style === "percent" ? 1 : style !== "currency" ? -1
        : currencySign === "accounting" ? (currencyDisplay === "symbol" ? 5 : -1) : currencyStyles[currencyDisplay] ?? -1;
    supported = supported && nativeStyle >= 0 && notation === "standard" && roundingIncrement === 1 && trailingZeroDisplay === "auto"
        && signDisplay === "auto" && (roundingType === "fractionDigits" || roundingType === "significantDigits");
    const fractionRounding = roundingType === "fractionDigits";
    const handle = supported ? mh.numberFormat(icuLocaleId(locale), nativeStyle, style === "currency" ? currency : undefined, minimumIntegerDigits,
        fractionRounding ? minimumFractionDigits : 0, fractionRounding ? maximumFractionDigits : 0,
        fractionRounding ? 0 : minimumSignificantDigits, fractionRounding ? 0 : maximumSignificantDigits,
        numberGroupings.indexOf(String(useGrouping)), roundingModes.indexOf(roundingMode)) : null;
    const resolved = { locale: systemKeyword === undefined ? locale : `${locale}-u-nu-${systemKeyword}`, numberingSystem: defaultSystem, style };
    if (style === "currency")
        Object.assign(resolved, { currency, currencyDisplay, currencySign });
    resolved.minimumIntegerDigits = minimumIntegerDigits;
    if (fractionRounding)
        Object.assign(resolved, { minimumFractionDigits, maximumFractionDigits });
    else
        Object.assign(resolved, { minimumSignificantDigits, maximumSignificantDigits });
    Object.assign(resolved, { useGrouping, notation, signDisplay, roundingIncrement, roundingMode, roundingPriority, trailingZeroDisplay });
    return { requested, snapshot: reader.snapshot, handle, resolved, delegate: undefined, format: undefined };
};
const numberDelegate = state => {
    if (state.delegate === undefined)
        state.delegate = new (formatjsConstructor("NumberFormat"))(state.requested, state.snapshot);
    return state.delegate;
};
const toNumericPrimitive = value => {
    if (value === null || typeof value !== "object" && typeof value !== "function")
        return value;
    const exotic = value[Symbol.toPrimitive];
    if (exotic !== undefined && exotic !== null) {
        if (typeof exotic !== "function")
            throw new TypeError("Symbol.toPrimitive is not a function");
        const result = Reflect.apply(exotic, value, ["number"]);
        if (result !== null && (typeof result === "object" || typeof result === "function"))
            throw new TypeError("Cannot convert object to primitive value");
        return result;
    }
    for (const name of ["valueOf", "toString"]) {
        const method = value[name];
        if (typeof method === "function") {
            const result = Reflect.apply(method, value, []);
            if (result === null || typeof result !== "object" && typeof result !== "function")
                return result;
        }
    }
    throw new TypeError("Cannot convert object to primitive value");
};
const decimalLiteralPattern = /^[+-]?(?:\d+\.?\d*|\.\d+)(?:e[+-]?\d+)?$/i;
const intlMathematicalValue = value => {
    const primitive = toNumericPrimitive(value);
    if (typeof primitive === "bigint")
        return String(primitive);
    if (typeof primitive === "string") {
        const text = primitive.trim();
        return decimalLiteralPattern.test(text) ? text : Number(primitive);
    }
    return +primitive;
};
const numberParts = (result, integerType) => {
    const text = result[0];
    const spans = [];
    for (let index = 1; index + 2 < result.length; index += 3)
        spans.push([result[index], result[index + 1], result[index + 2]]);
    const pieces = [];
    for (const [field, begin, end] of spans) {
        if (field === 6)
            continue;
        if (field !== 0 || integerType !== "integer") {
            pieces.push([begin, end, field === 0 ? integerType : numberPartTypes[field]]);
            continue;
        }
        let cursor = begin;
        for (const [groupField, groupBegin, groupEnd] of spans) {
            if (groupField !== 6 || groupBegin < cursor || groupEnd > end)
                continue;
            if (groupBegin > cursor)
                pieces.push([cursor, groupBegin, "integer"]);
            pieces.push([groupBegin, groupEnd, "group"]);
            cursor = groupEnd;
        }
        if (cursor < end)
            pieces.push([cursor, end, "integer"]);
    }
    pieces.sort((first, second) => first[0] - second[0]);
    const parts = [];
    let cursor = 0;
    for (const [begin, end, type] of pieces) {
        if (begin < cursor)
            continue;
        if (begin > cursor)
            parts.push({ type: "literal", value: text.slice(cursor, begin) });
        parts.push({ type, value: text.slice(begin, end) });
        cursor = end;
    }
    if (cursor < text.length)
        parts.push({ type: "literal", value: text.slice(cursor) });
    return parts;
};
const formatNumberValue = (state, value, parts) => {
    if (state.handle === null) {
        const delegate = numberDelegate(state);
        return parts ? delegate.formatToParts(value) : delegate.format(value);
    }
    const number = intlMathematicalValue(value);
    const result = mh.formatNumber(state.handle, number, parts);
    if (!parts)
        return result;
    return numberParts(result, typeof number !== "number" || Number.isFinite(number) ? "integer" : Number.isNaN(number) ? "nan" : "infinity");
};
const numberFormatBrand = (value, name) => {
    const state = numberFormatState.get(value);
    if (!state)
        throw new TypeError(`Method Intl.NumberFormat.prototype.${name} called on incompatible receiver`);
    return state;
};
const NativeNumberFormat = function NumberFormat(locales = undefined, options = undefined) {
    const instance = Object.create(new.target === undefined ? NativeNumberFormat.prototype : intlPrototype(new.target, NativeNumberFormat.prototype));
    numberFormatState.set(instance, createNumberFormat(locales, options));
    return instance;
};
Object.defineProperty(NativeNumberFormat, "prototype", { writable: false });
intlMethod(NativeNumberFormat, "supportedLocalesOf", {
    supportedLocalesOf(locales, options) {
        return supportedLocales(numberLocaleSet(), locales, options);
    }
}.supportedLocalesOf);
Object.defineProperty(NativeNumberFormat.prototype, "format", {
    configurable: true,
    enumerable: false,
    get: {
        get format() {
            const state = numberFormatBrand(this, "format");
            if (state.format === undefined)
                state.format = (0, value => formatNumberValue(state, value, false));
            return state.format;
        }
    }.__lookupGetter__("format")
});
intlMethod(NativeNumberFormat.prototype, "formatToParts", {
    formatToParts(value) {
        return formatNumberValue(numberFormatBrand(this, "formatToParts"), value, true);
    }
}.formatToParts);
for (const name of ["formatRange", "formatRangeToParts"]) {
    intlMethod(NativeNumberFormat.prototype, name, {
        [name](start, end) {
            const delegate = numberDelegate(numberFormatBrand(this, name));
            if (typeof delegate[name] !== "function")
                throw new TypeError(`Intl.NumberFormat.prototype.${name} is not supported`);
            return Reflect.apply(delegate[name], delegate, [start, end]);
        }
    }[name]);
}
intlMethod(NativeNumberFormat.prototype, "resolvedOptions", {
    resolvedOptions() {
        const state = numberFormatBrand(this, "resolvedOptions");
        return state.handle === null ? numberDelegate(state).resolvedOptions() : { ...state.resolved };
    }
}.resolvedOptions);
Object.defineProperty(NativeNumberFormat.prototype, Symbol.toStringTag, { value: "Intl.NumberFormat", configurable: true });
let defaultNumberFormat;
const numberLocaleString = (value, locales, options) => {
    if (locales === undefined && options === undefined) {
        if (defaultNumberFormat === undefined)
            defaultNumberFormat = createNumberFormat(undefined, undefined);
        return formatNumberValue(defaultNumberFormat, value, false);
    }
    return formatNumberValue(createNumberFormat(locales, options), value, false);
};
const numberValueOf = Number.prototype.valueOf;
const bigintValueOf = BigInt.prototype.valueOf;
const nativeNumberMethods = {
    toLocaleString(locales = undefined, options = undefined) {
        return numberLocaleString(Reflect.apply(numberValueOf, this, []), locales, options);
    }
};
const nativeBigIntMethods = {
    toLocaleString(locales = undefined, options = undefined) {
        return numberLocaleString(Reflect.apply(bigintValueOf, this, []), locales, options);
    }
};
const dateComponentOptions = [
    ["weekday", ["narrow", "short", "long"]],
    ["era", ["narrow", "short", "long"]],
    ["year", ["2-digit", "numeric"]],
    ["month", ["2-digit", "numeric", "narrow", "short", "long"]],
    ["day", ["2-digit", "numeric"]],
    ["dayPeriod", ["narrow", "short", "long"]],
    ["hour", ["2-digit", "numeric"]],
    ["minute", ["2-digit", "numeric"]],
    ["second", ["2-digit", "numeric"]],
    ["fractionalSecondDigits", null],
    ["timeZoneName", ["short", "long", "shortOffset", "longOffset", "shortGeneric", "longGeneric"]]
];
const dateSkeletonFields = {
    weekday: { narrow: "EEEEE", short: "EEE", long: "EEEE" },
    era: { narrow: "GGGGG", short: "G", long: "GGGG" },
    year: { "2-digit": "yy", numeric: "y" },
    month: { "2-digit": "MM", numeric: "M", narrow: "MMMMM", short: "MMM", long: "MMMM" },
    day: { "2-digit": "dd", numeric: "d" },
    minute: { "2-digit": "mm", numeric: "m" },
    second: { "2-digit": "ss", numeric: "s" },
    timeZoneName: { short: "z", long: "zzzz", shortOffset: "O", longOffset: "OOOO", shortGeneric: "v", longGeneric: "vvvv" }
};
const hourCycleLetters = { h11: "K", h12: "h", h23: "H", h24: "k" };
const dateStyles = ["full", "long", "medium", "short"];
const datePartTypes = {
    G: "era", y: "year", Y: "year", u: "year", U: "yearName", r: "relatedYear", M: "month", L: "month", d: "day", E: "weekday", c: "weekday",
    e: "weekday", a: "dayPeriod", b: "dayPeriod", B: "dayPeriod", h: "hour", H: "hour", k: "hour", K: "hour", m: "minute", s: "second",
    S: "fractionalSecond", z: "timeZoneName", Z: "timeZoneName", O: "timeZoneName", v: "timeZoneName", V: "timeZoneName", X: "timeZoneName",
    x: "timeZoneName"
};
const dateFieldIds = {
    G: 0, y: 1, M: 2, d: 3, k: 4, H: 5, m: 6, s: 7, S: 8, E: 9, a: 14, h: 15, K: 16, z: 17, Y: 18, e: 19, u: 20, Z: 23, v: 24, c: 25, L: 26,
    V: 29, U: 30, O: 31, X: 32, x: 33, r: 34, b: 35, B: 36
};
const dateFieldTypes = Object.fromEntries(Object.entries(dateFieldIds).map(([letter, id]) => [id, datePartTypes[letter]]));
const utcTimeZones = new Set(["etc/utc", "etc/gmt", "gmt", "utc", "etc/uct", "uct", "etc/universal", "universal", "etc/zulu", "zulu", "etc/gmt0",
    "gmt0", "gmt+0", "gmt-0", "etc/gmt+0", "etc/gmt-0", "etc/greenwich", "greenwich"]);
const timeZoneIdentifiers = new Map();
const canonicalTimeZone = name => {
    if (utcTimeZones.has(name.toLowerCase()))
        return "UTC";
    let identifier = timeZoneIdentifiers.get(name);
    if (identifier === undefined)
        timeZoneIdentifiers.set(name, identifier = mh.intlData(6, name));
    return identifier;
};
let defaultTimeZoneName;
const defaultTimeZone = () => {
    if (defaultTimeZoneName === undefined) {
        const zone = mh.timeZone();
        defaultTimeZoneName = zone === null ? "UTC" : canonicalTimeZone(zone) ?? "UTC";
    }
    return defaultTimeZoneName;
};
const localeCalendars = new Map();
const localeCalendar = locale => {
    let calendar = localeCalendars.get(locale);
    if (calendar === undefined) {
        const type = mh.intlData(8, icuLocaleId(locale));
        calendar = type === "gregorian" ? "gregory" : type === "ethiopic-amete-alem" ? "ethioaa" : type ?? "gregory";
        localeCalendars.set(locale, calendar);
    }
    return calendar;
};
const datePatterns = new Map();
const datePattern = (locale, key, produce) => {
    const cacheKey = `${locale}\u0000${key}`;
    let pattern = datePatterns.get(cacheKey);
    if (pattern === undefined)
        datePatterns.set(cacheKey, pattern = produce());
    return pattern;
};
const patternFields = pattern => {
    const fields = [];
    for (let index = 0; index < pattern.length;) {
        const character = pattern[index];
        if (character === "'") {
            const end = pattern.indexOf("'", index + 1);
            index = end < 0 ? pattern.length : end + 1;
            continue;
        }
        if (character >= "A" && character <= "Z" || character >= "a" && character <= "z") {
            let end = index + 1;
            while (pattern[end] === character)
                ++end;
            fields.push([character, end - index]);
            index = end;
            continue;
        }
        ++index;
    }
    return fields;
};
const patternComponents = fields => {
    const components = {};
    for (const [letter, count] of fields) {
        switch (letter) {
        case "G":
            components.era = count === 4 ? "long" : count === 5 ? "narrow" : "short";
            break;
        case "y":
        case "Y":
        case "u":
            components.year = count === 2 ? "2-digit" : "numeric";
            break;
        case "M":
        case "L":
            components.month = ["numeric", "2-digit", "short", "long", "narrow"][Math.min(count, 5) - 1];
            break;
        case "d":
            components.day = count === 2 ? "2-digit" : "numeric";
            break;
        case "E":
        case "c":
        case "e":
            if (letter === "E" || count >= 3)
                components.weekday = count === 4 ? "long" : count === 5 ? "narrow" : "short";
            break;
        case "h":
        case "H":
        case "k":
        case "K":
            components.hour = count === 2 ? "2-digit" : "numeric";
            components.hourCycle = { h: "h12", H: "h23", k: "h24", K: "h11" }[letter];
            break;
        case "m":
            components.minute = count === 2 ? "2-digit" : "numeric";
            break;
        case "s":
            components.second = count === 2 ? "2-digit" : "numeric";
            break;
        case "S":
            components.fractionalSecondDigits = Math.min(count, 3);
            break;
        case "z":
            components.timeZoneName = count === 4 ? "long" : "short";
            break;
        case "O":
            components.timeZoneName = count === 4 ? "longOffset" : "shortOffset";
            break;
        case "v":
            components.timeZoneName = count === 4 ? "longGeneric" : "shortGeneric";
            break;
        }
    }
    return components;
};
const dateTimeFormatState = new WeakMap();
const createDateTimeFormat = (locales, options, required, defaults) => {
    const requested = canonicalizeLocaleList(locales);
    const reader = intlOptionReader(intlOptionsObject(options), "Intl.DateTimeFormat");
    const { read, raw, number } = reader;
    read("localeMatcher", "string", ["lookup", "best fit"], "best fit");
    const calendar = read("calendar", "string", undefined, undefined);
    if (calendar !== undefined && !unicodeTypePattern.test(calendar))
        throw new RangeError(`Invalid calendar: ${calendar}`);
    const numberingSystem = read("numberingSystem", "string", undefined, undefined);
    if (numberingSystem !== undefined && !unicodeTypePattern.test(numberingSystem))
        throw new RangeError(`Invalid numberingSystem: ${numberingSystem}`);
    const hour12 = read("hour12", "boolean", undefined, undefined);
    const hourCycle = read("hourCycle", "string", ["h11", "h12", "h23", "h24"], undefined);
    const { locale, extension } = lookupLocale(dateLocaleSet(), requested);
    const defaultSystem = localeNumberingSystem(locale);
    const systemKeyword = extensionKeyword(extension, "nu");
    const calendarKeyword = extensionKeyword(extension, "ca");
    const resolvedCalendar = calendar?.toLowerCase() ?? calendarKeyword ?? localeCalendar(locale);
    let supported = extensionKeyword(extension, "hc") === undefined && resolvedCalendar === "gregory"
        && (calendarKeyword === undefined || calendarKeyword === "gregory")
        && (systemKeyword === undefined || systemKeyword === defaultSystem)
        && (numberingSystem === undefined || numberingSystem.toLowerCase() === defaultSystem);
    let timeZone = raw("timeZone");
    if (timeZone === undefined)
        timeZone = defaultTimeZone();
    else {
        timeZone = `${timeZone}`;
        reader.snapshot.timeZone = timeZone;
        const identifier = canonicalTimeZone(timeZone);
        if (identifier === null)
            supported = false;
        else
            timeZone = identifier;
    }
    const components = {};
    for (const [property, values] of dateComponentOptions)
        components[property] = values === null ? number(property, raw(property), 1, 3, undefined) : read(property, "string", values, undefined);
    read("formatMatcher", "string", ["basic", "best fit"], "best fit");
    const dateStyle = read("dateStyle", "string", dateStyles, undefined);
    const timeStyle = read("timeStyle", "string", dateStyles, undefined);
    const dateLocale = `${icuLocaleId(locale)}@calendar=gregorian`;
    let pattern = null;
    if (dateStyle !== undefined || timeStyle !== undefined) {
        const explicit = dateComponentOptions.find(([property]) => components[property] !== undefined);
        if (explicit)
            throw new TypeError(`Can't set option ${explicit[0]} when ${dateStyle !== undefined ? "dateStyle" : "timeStyle"} is used`);
        if (required === "date" && timeStyle !== undefined)
            throw new TypeError("Invalid option : timeStyle");
        if (required === "time" && dateStyle !== undefined)
            throw new TypeError("Invalid option : dateStyle");
        supported = supported && hour12 === undefined && hourCycle === undefined;
        if (supported) {
            const dateIndex = dateStyle === undefined ? -1 : dateStyles.indexOf(dateStyle);
            const timeIndex = timeStyle === undefined ? -1 : dateStyles.indexOf(timeStyle);
            pattern = datePattern(dateLocale, `${dateIndex},${timeIndex}`, () => mh.intlData(5, dateLocale, dateIndex, timeIndex));
        }
    } else {
        let needDefaults = true;
        if (required === "date" || required === "any")
            needDefaults = !["weekday", "year", "month", "day"].some(property => components[property] !== undefined);
        if (needDefaults && (required === "time" || required === "any"))
            needDefaults = !["dayPeriod", "hour", "minute", "second", "fractionalSecondDigits"].some(property => components[property] !== undefined);
        if (needDefaults && (defaults === "date" || defaults === "all"))
            components.year = components.month = components.day = "numeric";
        if (needDefaults && (defaults === "time" || defaults === "all"))
            components.hour = components.minute = components.second = "numeric";
        const zoneName = components.timeZoneName;
        supported = supported && components.dayPeriod === undefined && (zoneName === undefined || zoneName === "short" || zoneName === "long" || intlVersion() >= 51);
        if (supported) {
            let skeleton = "";
            for (const property of ["era", "year", "month", "weekday", "day"]) {
                if (components[property] !== undefined)
                    skeleton += dateSkeletonFields[property][components[property]];
            }
            if (components.hour !== undefined) {
                const letter = hour12 === true ? "h" : hour12 === false ? "H" : hourCycle !== undefined ? hourCycleLetters[hourCycle] : "j";
                skeleton += components.hour === "2-digit" ? letter + letter : letter;
            }
            for (const property of ["minute", "second"]) {
                if (components[property] !== undefined)
                    skeleton += dateSkeletonFields[property][components[property]];
            }
            if (components.fractionalSecondDigits !== undefined)
                skeleton += "S".repeat(components.fractionalSecondDigits);
            if (zoneName !== undefined)
                skeleton += dateSkeletonFields.timeZoneName[zoneName];
            pattern = datePattern(dateLocale, skeleton, () => mh.intlData(4, dateLocale, skeleton));
        }
    }
    const handle = pattern === null ? null : mh.dateFormat(dateLocale, pattern, timeZone);
    if (handle === null)
        return { requested, snapshot: reader.snapshot, handle, delegate: undefined, format: undefined };
    const fields = patternFields(pattern);
    const found = patternComponents(fields);
    const keywords = [];
    if (calendarKeyword !== undefined && (calendar === undefined || calendar.toLowerCase() === calendarKeyword))
        keywords.push(`ca-${calendarKeyword}`);
    if (systemKeyword !== undefined)
        keywords.push(`nu-${systemKeyword}`);
    const resolved = { locale: keywords.length ? `${locale}-u-${keywords.join("-")}` : locale, calendar: "gregory", numberingSystem: defaultSystem, timeZone };
    if (found.hourCycle !== undefined)
        Object.assign(resolved, { hourCycle: found.hourCycle, hour12: found.hourCycle === "h11" || found.hourCycle === "h12" });
    if (dateStyle === undefined && timeStyle === undefined) {
        for (const property of ["weekday", "era", "year", "month", "day", "hour", "minute", "second", "fractionalSecondDigits", "timeZoneName"]) {
            if (found[property] !== undefined)
                resolved[property] = found[property];
        }
    } else {
        if (dateStyle !== undefined)
            resolved.dateStyle = dateStyle;
        if (timeStyle !== undefined)
            resolved.timeStyle = timeStyle;
    }
    const fieldIds = [...new Set(fields.map(([letter]) => dateFieldIds[letter]).filter(id => id !== undefined && dateFieldTypes[id] !== undefined))];
    return { requested, snapshot: reader.snapshot, handle, resolved, fieldIds, delegate: undefined, format: undefined };
};
const dateDelegate = state => {
    if (state.delegate === undefined)
        state.delegate = new (formatjsConstructor("DateTimeFormat"))(state.requested, state.snapshot);
    return state.delegate;
};
const timeClip = time => {
    if (!Number.isFinite(time) || Math.abs(time) > 8.64e15)
        throw new RangeError("Invalid time value");
    return Math.trunc(time) + 0;
};
const datePartsFromResult = result => {
    const text = result[0];
    const pieces = [];
    for (let index = 1; index + 2 < result.length; index += 3)
        pieces.push([result[index + 1], result[index + 2], dateFieldTypes[result[index]]]);
    pieces.sort((first, second) => first[0] - second[0]);
    const parts = [];
    let cursor = 0;
    for (const [begin, end, type] of pieces) {
        if (begin < cursor || type === undefined)
            continue;
        if (begin > cursor)
            parts.push({ type: "literal", value: text.slice(cursor, begin) });
        parts.push({ type, value: text.slice(begin, end) });
        cursor = end;
    }
    if (cursor < text.length)
        parts.push({ type: "literal", value: text.slice(cursor) });
    return parts;
};
const formatDateValue = (state, date, parts) => {
    if (state.handle === null) {
        const delegate = dateDelegate(state);
        return parts ? delegate.formatToParts(date) : delegate.format(date);
    }
    const time = timeClip(date === undefined ? Date.now() : +date);
    if (!parts)
        return mh.formatDate(state.handle, time);
    return datePartsFromResult(mh.formatDate(state.handle, time, state.fieldIds));
};
const dateTimeFormatBrand = (value, name) => {
    const state = dateTimeFormatState.get(value);
    if (!state)
        throw new TypeError(`Method Intl.DateTimeFormat.prototype.${name} called on incompatible receiver`);
    return state;
};
const NativeDateTimeFormat = function DateTimeFormat(locales = undefined, options = undefined) {
    const instance = Object.create(new.target === undefined ? NativeDateTimeFormat.prototype : intlPrototype(new.target, NativeDateTimeFormat.prototype));
    dateTimeFormatState.set(instance, createDateTimeFormat(locales, options, "any", "date"));
    return instance;
};
Object.defineProperty(NativeDateTimeFormat, "prototype", { writable: false });
intlMethod(NativeDateTimeFormat, "supportedLocalesOf", {
    supportedLocalesOf(locales, options) {
        return supportedLocales(dateLocaleSet(), locales, options);
    }
}.supportedLocalesOf);
Object.defineProperty(NativeDateTimeFormat.prototype, "format", {
    configurable: true,
    enumerable: false,
    get: {
        get format() {
            const state = dateTimeFormatBrand(this, "format");
            if (state.format === undefined)
                state.format = (0, date => formatDateValue(state, date, false));
            return state.format;
        }
    }.__lookupGetter__("format")
});
intlMethod(NativeDateTimeFormat.prototype, "formatToParts", {
    formatToParts(date) {
        return formatDateValue(dateTimeFormatBrand(this, "formatToParts"), date, true);
    }
}.formatToParts);
for (const name of ["formatRange", "formatRangeToParts"]) {
    intlMethod(NativeDateTimeFormat.prototype, name, {
        [name](start, end) {
            const delegate = dateDelegate(dateTimeFormatBrand(this, name));
            if (typeof delegate[name] !== "function")
                throw new TypeError(`Intl.DateTimeFormat.prototype.${name} is not supported`);
            return Reflect.apply(delegate[name], delegate, [start, end]);
        }
    }[name]);
}
intlMethod(NativeDateTimeFormat.prototype, "resolvedOptions", {
    resolvedOptions() {
        const state = dateTimeFormatBrand(this, "resolvedOptions");
        return state.handle === null ? dateDelegate(state).resolvedOptions() : { ...state.resolved };
    }
}.resolvedOptions);
Object.defineProperty(NativeDateTimeFormat.prototype, Symbol.toStringTag, { value: "Intl.DateTimeFormat", configurable: true });
const dateGetTime = Date.prototype.getTime;
const defaultDateFormats = new Map();
const dateLocaleString = (date, name, locales, options, required, defaults) => {
    const time = Reflect.apply(dateGetTime, date, []);
    if (Number.isNaN(time))
        return "Invalid Date";
    let state;
    if (locales === undefined && options === undefined) {
        state = defaultDateFormats.get(required);
        if (state === undefined)
            defaultDateFormats.set(required, state = createDateTimeFormat(undefined, undefined, required, defaults));
    } else
        state = createDateTimeFormat(locales, options, required, defaults);
    if (state.handle === null) {
        formatjsConstructor("DateTimeFormat");
        return Reflect.apply(formatjsLocaleMethod(Date.prototype, name), date, [state.requested, state.snapshot]);
    }
    return formatDateValue(state, time, false);
};
const nativeDateMethods = {
    toLocaleString(locales = undefined, options = undefined) {
        return dateLocaleString(this, "toLocaleString", locales, options, "any", "all");
    },
    toLocaleDateString(locales = undefined, options = undefined) {
        return dateLocaleString(this, "toLocaleDateString", locales, options, "date", "date");
    },
    toLocaleTimeString(locales = undefined, options = undefined) {
        return dateLocaleString(this, "toLocaleTimeString", locales, options, "time", "time");
    }
};
const nativeLocaleMethod = (prototype, name) => prototype === Number.prototype ? nativeNumberMethods[name]
    : prototype === Date.prototype ? nativeDateMethods[name] : nativeBigIntMethods[name];
const interfaceObject = (name, base) => {
    const constructor = {
        [name]: function () { throw new TypeError("Illegal constructor"); }
    }[name];
    if (base) {
        Object.setPrototypeOf(constructor, base);
        Object.setPrototypeOf(constructor.prototype, base.prototype);
    }
    Object.defineProperty(constructor, "prototype", { writable: false, enumerable: false, configurable: false });
    return constructor;
};
const state = (node) => {
    let value = nodeState.get(node);
    if (!value) {
        value = {};
        nodeState.set(node, value);
    }
    return value;
};
const reportError = (error) => mh.log(2, [error]);
const domException = (message, name) => new DOMException(message, name);

class EventTarget {
    addEventListener(type, callback, options) {
        type = String(type);
        if (callback === null || callback === undefined)
            return;
        if (typeof callback !== "function" && typeof callback !== "object")
            throw new TypeError("The listener must be an object");
        const capture = typeof options === "boolean" ? options : !!(options && options.capture);
        const once = !!(options && typeof options === "object" && options.once);
        const signal = options && typeof options === "object" ? options.signal : null;
        if (signal && signal.aborted)
            return;
        let map = listeners.get(this);
        if (!map) {
            map = new Map();
            listeners.set(this, map);
        }
        let list = map.get(type);
        if (!list) {
            list = [];
            map.set(type, list);
        }
        if (list.some((entry) => entry.callback === callback && entry.capture === capture))
            return;
        const passive = options && typeof options === "object" && Reflect.has(options, "passive") ? !!options.passive : passiveByDefault(this, type);
        const entry = { callback, capture, once, passive, removed: false };
        list.push(entry);
        refreshBroadcastRetention(this);
        refreshAnimationRetention(this);
        refreshTouchBlocking(this, type);
        if (signal)
            signal.addEventListener("abort", () => this.removeEventListener(type, callback, capture));
    }
    removeEventListener(type, callback, options) {
        const capture = typeof options === "boolean" ? options : !!(options && options.capture);
        const map = listeners.get(this);
        const list = map && map.get(String(type));
        if (!list)
            return;
        const index = list.findIndex((entry) => entry.callback === callback && entry.capture === capture);
        if (index >= 0) {
            list[index].removed = true;
            list.splice(index, 1);
            refreshBroadcastRetention(this);
            refreshAnimationRetention(this);
            refreshTouchBlocking(this, String(type));
        }
    }
    dispatchEvent(event) {
        if (!(event instanceof Event))
            throw new TypeError("parameter 1 is not of type 'Event'");
        if (dispatchingEvents.has(event) || uninitializedEvents.has(event))
            throw domException("The event is already being dispatched or has not been initialized.", "InvalidStateError");
        eventSlot(event).trusted = false;
        return dispatch(this, event);
    }
}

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
    get fetchStart() { return 0; }
    toJSON() {
        const result = super.toJSON();
        for (const name of ["type", "redirectCount", "fetchStart", ...Object.keys(navigationFields)])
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
const navigationFields = { responseStart: 2, responseEnd: 3, domInteractive: 4, domContentLoadedEventStart: 5, domContentLoadedEventEnd: 6, domComplete: 7, loadEventStart: 8, loadEventEnd: 9 };
for (const [name, index] of Object.entries(navigationFields))
    getter(PerformanceNavigationTiming.prototype, name, () => Math.max(0, mh.navigationTiming()[index]));
class PerformanceMark extends PerformanceEntry {
    constructor(name, options) {
        if (!arguments.length)
            throw new TypeError("A mark name is required.");
        const start = options && options.startTime !== undefined ? Number(options.startTime) : mh.now();
        if (!Number.isFinite(start) || start < 0)
            throw new TypeError("Invalid mark start time.");
        super(performanceKey, String(name), "mark", start, 0);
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
        performanceState.set(this, { entries: [], resources: [], resourceLimit: 250, overflow: [], overflowTask: 0,
            navigation: new PerformanceNavigationTiming(performanceKey, mh.href(), "navigation", 0, 0) });
        const timing = {};
        getter(timing, "navigationStart", () => this.timeOrigin);
        for (const [name, index] of Object.entries(navigationFields))
            getter(timing, name, () => { const data = mh.navigationTiming(); return data[index] < 0 ? 0 : data[0] + data[index]; });
        Object.defineProperty(this, "timing", { value: timing, enumerable: true });
    }
    now() { return mh.now(); }
    get timeOrigin() { return mh.navigationTiming()[0]; }
    getEntries() {
        const state = performanceState.get(this);
        return sortedEntries([state.navigation, ...state.entries, ...state.resources]);
    }
    getEntriesByType(type) { return matchingEntries(this.getEntries(), undefined, String(type)); }
    getEntriesByName(name, type) { return matchingEntries(this.getEntries(), String(name), type === undefined ? undefined : String(type)); }
    clearMarks(name) { const state = performanceState.get(this); state.entries = state.entries.filter(entry => entry.entryType !== "mark" || name !== undefined && entry.name !== String(name)); }
    clearMeasures(name) { const state = performanceState.get(this); state.entries = state.entries.filter(entry => entry.entryType !== "measure" || name !== undefined && entry.name !== String(name)); }
    clearResourceTimings() { performanceState.get(this).resources = []; }
    setResourceTimingBufferSize(size) {
        if (!arguments.length) throw new TypeError("Buffer size required");
        performanceState.get(this).resourceLimit = Number(size) >>> 0;
    }
    mark(name, options) {
        if (!arguments.length) throw new TypeError("A mark name is required");
        const entry = new PerformanceMark(name, options);
        addPerformanceEntry(entry);
        return entry;
    }
    measure(name, startOrOptions, endMark) {
        if (!arguments.length) throw new TypeError("A measure name is required");
        const options = startOrOptions && typeof startOrOptions === "object" ? startOrOptions : null;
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
            const marks = performanceState.get(this).entries.filter(entry => entry.entryType === "mark" && entry.name === name);
            if (!marks.length)
                throw domException("The named mark does not exist.", "SyntaxError");
            return marks[marks.length - 1].startTime;
        };
        if (options && endMark !== undefined)
            throw new TypeError("An end mark cannot be combined with options.");
        if (options && options.start !== undefined && options.end !== undefined && options.duration !== undefined)
            throw new TypeError("A measure cannot specify start, end and duration together.");
        let start = resolve(options ? options.start : startOrOptions, 0);
        let end = resolve(options ? options.end : endMark, this.now());
        if (options && options.duration !== undefined) {
            const duration = Number(options.duration);
            if (!Number.isFinite(duration) || duration < 0 || options.start === undefined && options.end === undefined)
                throw new TypeError("Invalid measure duration.");
            if (options.start !== undefined)
                end = start + duration;
            else
                start = end - duration;
        }
        const entry = new PerformanceMeasure(performanceKey, String(name), "measure", start, end - start);
        entry.detail = options && options.detail !== undefined ? global.structuredClone(options.detail) : null;
        addPerformanceEntry(entry);
        return entry;
    }
    toJSON() { return { timeOrigin: this.timeOrigin }; }
}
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

class Event {
    constructor(type, init) {
        if (arguments.length === 0)
            throw new TypeError("Failed to construct 'Event': 1 argument required");
        init = init || {};
        eventSlots.set(this, {
            type: String(type), bubbles: !!init.bubbles, cancelable: !!init.cancelable, composed: !!init.composed,
            defaultPrevented: false, target: null, currentTarget: null, eventPhase: 0, trusted: false,
            timeStamp: performance.now(), stopped: false, immediate: false,
        });
        Object.defineProperty(this, "isTrusted", { get: trustedAccessor(), enumerable: true, configurable: false });
    }
    get type() { return eventSlot(this).type; }
    get target() { return eventSlot(this).target; }
    get currentTarget() { return eventSlot(this).currentTarget; }
    get eventPhase() { return eventSlot(this).eventPhase; }
    get bubbles() { return eventSlot(this).bubbles; }
    get cancelable() { return eventSlot(this).cancelable; }
    get defaultPrevented() { return eventSlot(this).defaultPrevented; }
    get composed() { return eventSlot(this).composed; }
    get timeStamp() { return eventSlot(this).timeStamp; }
    get srcElement() { return eventSlot(this).target; }
    get returnValue() { return !eventSlot(this).defaultPrevented; }
    set returnValue(value) { if (!value) this.preventDefault(); }
    get cancelBubble() { return eventSlot(this).stopped; }
    set cancelBubble(value) { if (value) eventSlot(this).stopped = true; }
    preventDefault() {
        const state = eventSlot(this);
        if (state.cancelable && !passiveEvents.has(this))
            state.defaultPrevented = true;
    }
    stopPropagation() { eventSlot(this).stopped = true; }
    stopImmediatePropagation() {
        const state = eventSlot(this);
        state.stopped = true;
        state.immediate = true;
    }
    composedPath() {
        const path = eventPaths.get(this);
        const current = eventSlot(this).currentTarget;
        if (!path)
            return [];
        return current && path.some((node) => node instanceof ShadowRoot)
            ? path.filter((node) => !shadowHidden(node, current))
            : path.slice();
    }
    initEvent(type, bubbles, cancelable) {
        if (!arguments.length)
            throw new TypeError("An event type is required");
        const name = String(type);
        if (!dispatchingEvents.has(this))
            initializeEvent(this, name, bubbles, cancelable);
    }
}
for (const [name, value] of [["NONE", 0], ["CAPTURING_PHASE", 1], ["AT_TARGET", 2], ["BUBBLING_PHASE", 3]]) {
    const descriptor = { value, enumerable: true };
    Object.defineProperty(Event, name, descriptor);
    Object.defineProperty(Event.prototype, name, descriptor);
}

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

const initializeEvent = (event, type, bubbles, cancelable) => {
    uninitializedEvents.delete(event);
    eventInit(event, {
        type, bubbles: !!bubbles, cancelable: !!cancelable, defaultPrevented: false, trusted: false,
        target: null, stopped: false, immediate: false,
    });
};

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
    constructor(key) {
        if (key !== beforeUnloadKey) throw new TypeError("Illegal constructor.");
        super("beforeunload", {cancelable: true});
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

class CustomEvent extends Event {
    constructor(type, init) {
        super(type, init);
        eventInit(this, { detail: init && init.detail !== undefined ? init.detail : null });
    }
    initCustomEvent(type, bubbles, cancelable, detail = null) {
        if (!arguments.length)
            throw new TypeError("An event type is required");
        const name = String(type);
        if (dispatchingEvents.has(this))
            return;
        initializeEvent(this, name, bubbles, cancelable);
        eventSlot(this).detail = detail;
    }
}
eventFields(CustomEvent, ["detail"]);
class MessageEvent extends Event {
    constructor(type, init) {
        super(type, init);
        init = init || {};
        eventInit(this, {
            data: init.data === undefined ? null : init.data,
            origin: init.origin === undefined ? "" : String(init.origin),
            lastEventId: init.lastEventId === undefined ? "" : String(init.lastEventId),
            source: init.source || null,
            ports: Object.freeze(init.ports ? Array.from(init.ports) : []),
        });
    }
    initMessageEvent(type, bubbles = false, cancelable = false, data = null, origin = "", lastEventId = "", source = null, ports = []) {
        if (!arguments.length)
            throw new TypeError("An event type is required");
        if (dispatchingEvents.has(this))
            return;
        initializeEvent(this, String(type), bubbles, cancelable);
        eventInit(this, { data, origin: `${origin}`, lastEventId: `${lastEventId}`, source, ports: Object.freeze(Array.from(ports || [])) });
    }
}
eventFields(MessageEvent, ["data", "origin", "lastEventId", "source", "ports"]);
class UIEvent extends Event {
    constructor(type, init) {
        super(type, init);
        eventInit(this, { view: (init && init.view) || null, detail: (init && init.detail) | 0 });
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
        if (dispatchingEvents.has(this))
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
    constructor(type, init) {
        super(type, init);
        init = init || {};
        eventInit(this, {
            screenX: Number(init.screenX) || 0, screenY: Number(init.screenY) || 0,
            clientX: Number(init.clientX) || 0, clientY: Number(init.clientY) || 0,
            movementX: Number(init.movementX) || 0, movementY: Number(init.movementY) || 0,
            button: init.button << 16 >> 16, buttons: init.buttons & 0xffff,
            relatedTarget: init.relatedTarget || null, ...modifierInit(init),
        });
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
        if (dispatchingEvents.has(this))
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
    constructor(type, init = {}) {
        super(type, init);
        init ||= {};
        const defaults = {
            pointerId: 0, width: 1, height: 1, pressure: 0, tangentialPressure: 0,
            tiltX: 0, tiltY: 0, twist: 0, altitudeAngle: Math.PI / 2, azimuthAngle: 0, persistentDeviceId: 0,
        };
        const values = {};
        for (const name of pointerFields)
            values[name] = init[name] === undefined ? defaults[name] : Number(init[name]);
        values.pointerType = init.pointerType === undefined ? "" : `${init.pointerType}`;
        values.isPrimary = !!init.isPrimary;
        if (init.button === undefined)
            values.button = 0;
        eventInit(this, values);
        pointerSequences.set(this, [Array.from(init.coalescedEvents || []), Array.from(init.predictedEvents || [])]);
    }
    getCoalescedEvents() { return pointerSequences.get(this)[0].slice(); }
    getPredictedEvents() { return pointerSequences.get(this)[1].slice(); }
}
eventFields(PointerEvent, [...pointerFields, "pointerType", "isPrimary"]);
const pointerSequences = new WeakMap();
const trustedPointerSamples = new WeakMap();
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
const touchEventLists = new WeakMap();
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
        touchEventLists.set(this, { original: lists, visible: lists });
        eventInit(this, modifierInit(init));
    }
    get touches() { return touchEventLists.get(this).visible[0]; }
    get targetTouches() { return touchEventLists.get(this).visible[1]; }
    get changedTouches() { return touchEventLists.get(this).visible[2]; }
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
        eventInit(this, { relatedTarget: (init && init.relatedTarget) || null });
    }
}
eventFields(FocusEvent, ["relatedTarget"]);
class KeyboardEvent extends UIEvent {
    constructor(type, init) {
        super(type, init);
        init = init || {};
        eventInit(this, {
            key: init.key === undefined ? "" : `${init.key}`, code: init.code === undefined ? "" : `${init.code}`,
            location: init.location >>> 0, repeat: !!init.repeat, isComposing: !!init.isComposing,
            keyCode: init.keyCode >>> 0, charCode: init.charCode >>> 0, ...modifierInit(init),
        });
    }
    getModifierState(key) {
        if (!arguments.length)
            throw new TypeError("A modifier key is required.");
        return modifierState(eventSlot(this), key);
    }
    initKeyboardEvent(type, bubbles = false, cancelable = false, view = null, key = "", location = 0, ctrlKey = false, altKey = false, shiftKey = false, metaKey = false) {
        if (!arguments.length)
            throw new TypeError("An event type is required");
        if (dispatchingEvents.has(this))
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
        eventInit(this, {
            data: init && init.data != null ? `${init.data}` : null,
            inputType: init && init.inputType !== undefined ? `${init.inputType}` : "",
            isComposing: !!(init && init.isComposing),
            dataTransfer: (init && init.dataTransfer) || null,
        });
    }
    getTargetRanges() { eventSlot(this); return []; }
}
eventFields(InputEvent, ["data", "inputType", "isComposing", "dataTransfer"]);
class ProgressEvent extends Event {
    constructor(type, init) {
        super(type, init);
        init = init || {};
        eventInit(this, { lengthComputable: !!init.lengthComputable, loaded: Number(init.loaded) || 0, total: Number(init.total) || 0 });
    }
}
eventFields(ProgressEvent, ["lengthComputable", "loaded", "total"]);
class PopStateEvent extends Event {
    constructor(type, init) {
        super(type, init);
        eventInit(this, { state: init && init.state !== undefined ? init.state : null, hasUAVisualTransition: !!(init && init.hasUAVisualTransition) });
    }
}
eventFields(PopStateEvent, ["state", "hasUAVisualTransition"]);
class PromiseRejectionEvent extends Event {
    constructor(type, init) {
        super(type, init);
        if (!init || !init.promise || typeof init.promise.then !== "function")
            throw new TypeError("Expected a promise.");
        eventInit(this, { promise: init.promise, reason: init.reason });
    }
}
eventFields(PromiseRejectionEvent, ["promise", "reason"]);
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
mh.registerRejection((promise, reason, handled) => {
    if (handled && !notifiedRejections.delete(promise)) return;
    if (!handled) notifiedRejections.add(promise);
    const event = new PromiseRejectionEvent(handled ? "rejectionhandled" : "unhandledrejection", { promise, reason, cancelable: !handled });
    trustEvent(event);
    if (dispatch(global, event) && !handled) reportError(reason);
});

class ErrorEvent extends Event {
    constructor(type, init) {
        super(type, init);
        init = init || {};
        eventInit(this, {
            message: init.message === undefined ? "" : `${init.message}`,
            filename: init.filename === undefined ? "" : `${init.filename}`,
            lineno: init.lineno >>> 0, colno: init.colno >>> 0,
            error: init.error === undefined ? null : init.error,
        });
    }
}
eventFields(ErrorEvent, ["message", "filename", "lineno", "colno", "error"]);

const parentTarget = (target, event, originRoot) => {
    if (!(target instanceof Node))
        return event.type === "error" || event.type === "abort" ? idbEvents.get(target) || null : null;
    if (target instanceof ShadowRoot)
        return event.composed || target !== originRoot ? target.host : null;
    return mh.assignedSlot(target) || mh.parent(target) || (target === document ? global : null);
};

const withinShadow = (target, root) => {
    for (let current = target; current instanceof Node;) {
        const tree = Node.prototype.getRootNode.call(current);
        if (tree === root)
            return true;
        current = tree instanceof ShadowRoot ? tree.host : null;
    }
    return false;
};

const retarget = (target, against) => {
    while (target instanceof Node) {
        const root = Node.prototype.getRootNode.call(target);
        if (!(root instanceof ShadowRoot) || withinShadow(against, root))
            break;
        target = root.host;
    }
    return target;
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
        const root = Node.prototype.getRootNode.call(node);
        if (!(root instanceof ShadowRoot) || withinShadow(against, root))
            return false;
        if (rootState(root).mode === "closed")
            return true;
        node = root.host;
    }
    return false;
};

const handlerFor = (target, type) => {
    const map = handlers.get(target);
    if (map && map.has(type))
        return map.get(type);
    if (target instanceof Element && target.ownerDocument === document && mh.allowsAuthorCode()) {
        const code = mh.getAttribute(target, "on" + type);
        if (code !== null) {
            let cache = inlineHandlers.get(target);
            if (!cache) {
                cache = new Map();
                inlineHandlers.set(target, cache);
            }
            const cached = cache.get(type);
            if (cached && cached.code === code)
                return cached.fn;
            let fn = null;
            try {
                fn = new Function("event", code);
            } catch (error) {
                reportError(error);
            }
            cache.set(type, { code, fn });
            return fn;
        }
    }
    return null;
};

let currentEvent;
const invoke = (target, event, phase, capture) => {
    const receiver = target === global ? homeWindow : target;
    const state = eventSlot(event);
    state.currentTarget = receiver;
    state.eventPhase = phase;
    const map = listeners.get(target);
    const list = map && map.get(event.type);
    if (list) {
        for (const entry of list.slice()) {
            if (entry.removed || entry.capture !== capture)
                continue;
            if (entry.once)
                target.removeEventListener(event.type, entry.callback, entry.capture);
            if (entry.passive)
                passiveEvents.add(event);
            try {
                if (typeof entry.callback === "function")
                    entry.callback.call(receiver, event);
                else if (entry.callback && typeof entry.callback.handleEvent === "function")
                    entry.callback.handleEvent(event);
            } catch (error) {
                idbListenerFailed(event);
                reportError(error);
            } finally {
                passiveEvents.delete(event);
            }
            if (state.immediate)
                return;
        }
    }
    if (!capture) {
        const handler = handlerFor(target, event.type);
        if (typeof handler === "function") {
            if (passiveByDefault(target, event.type))
                passiveEvents.add(event);
            try {
                const result = handler.call(receiver, event);
                if (event instanceof BeforeUnloadEvent && result !== null && result !== undefined && !event.returnValue)
                    event.returnValue = `${result}`;
                else if (result === false)
                    event.preventDefault();
            } catch (error) {
                idbListenerFailed(event);
                reportError(error);
            } finally {
                passiveEvents.delete(event);
            }
        }
    }
};

const dispatch = (target, event) => {
    const state = eventSlot(event);
    const outerEvent = currentEvent;
    const path = [target];
    const lists = event.isTrusted ? touchEventLists.get(event) : null;
    const shadowTouches = lists && lists.original.some(list => Array.prototype.some.call(list, touch => {
        const item = touchState.get(touch);
        return item instanceof Node && Node.prototype.getRootNode.call(item) instanceof ShadowRoot;
    }));
    const samples = trustedPointerSamples.get(event);
    const related = event instanceof PointerEvent ? event.relatedTarget : null;
    if (related && retarget(related, target) === target)
        return !event.defaultPrevented;
    const root = target instanceof Node ? Node.prototype.getRootNode.call(target) : null;
    const boundaryType = state.type;
    const boundary = !state.bubbles && state.trusted && (boundaryType === "mouseenter" || boundaryType === "mouseleave"
        || boundaryType === "pointerenter" || boundaryType === "pointerleave");
    for (let node = boundary ? null : parentTarget(target, event, root); node; node = parentTarget(node, event, root)) {
        if (related && retarget(related, node) === retarget(target, node)) break;
        path.push(node);
    }
    const includesShadow = path.some((node) => node instanceof ShadowRoot);
    const targets = includesShadow ? path.map((node) => retarget(target, node)) : null;
    const invokeAt = (index, capture) => {
        const adjusted = targets ? targets[index] : target;
        const atTarget = index === 0 || (targets && adjusted !== targets[index - 1]);
        if (capture || atTarget || event.bubbles) {
            state.target = adjusted === global ? homeWindow : adjusted;
            if (samples) for (const sample of samples) eventSlot(sample).target = state.target;
            if (related) state.relatedTarget = retarget(related, path[index]);
            if (shadowTouches) {
                const listTarget = path[index] instanceof Node ? Node.prototype.getRootNode.call(path[index]) : document;
                if (lists.root !== listTarget) {
                    adjustTouchLists(lists, listTarget);
                    lists.root = listTarget;
                }
            }
            invoke(path[index], event, atTarget ? Event.AT_TARGET : capture ? Event.CAPTURING_PHASE : Event.BUBBLING_PHASE, capture);
        }
    };
    dispatchingEvents.add(event);
    currentEvent = event;
    try {
        state.target = target === global ? homeWindow : target;
        eventPaths.set(event, path);
        for (let index = path.length - 1; index >= 0 && !state.stopped; --index)
            invokeAt(index, true);
        for (let index = 0; index < path.length && !state.stopped; ++index)
            invokeAt(index, false);
        return !state.defaultPrevented;
    } finally {
        currentEvent = outerEvent;
        dispatchingEvents.delete(event);
        state.currentTarget = null;
        const outerTarget = path[path.length - 1];
        if (related) state.relatedTarget = retarget(related, outerTarget);
        if (shadowTouches) {
            adjustTouchLists(lists, outerTarget);
            lists.root = null;
        }
        if (targets) {
            const last = targets[targets.length - 1];
            state.target = !(last instanceof Node) ? (last === global ? homeWindow : last) :
                Node.prototype.getRootNode.call(last) instanceof ShadowRoot ? null : last;
        }
        if (samples) for (const sample of samples) eventSlot(sample).target = state.target;
        state.eventPhase = Event.NONE;
        eventPaths.delete(event);
        state.stopped = false;
        state.immediate = false;
    }
};

const eventHandlerNames = ["cancel", "close", "beforeinput", "focusin", "focusout", "compositionstart", "compositionupdate", "compositionend", "copy", "cut", "paste", "abort", "blur", "change", "click", "contextmenu", "dblclick", "error", "focus", "input", "invalid", "keydown", "keypress", "keyup", "load", "mousedown", "mousemove", "mouseout", "mouseover", "mouseup", "reset", "resize", "scroll", "scrollend", "select", "selectstart", "selectionchange", "submit", "touchstart", "touchmove", "touchend", "touchcancel", "transitionrun", "transitionstart", "transitionend", "transitioncancel", "animationstart", "animationiteration", "animationend", "animationcancel", "pointerdown", "pointerup", "pointermove", "pointerrawupdate", "pointercancel", "pointerover", "pointerout", "pointerenter", "pointerleave", "gotpointercapture", "lostpointercapture", "wheel", "unload", "beforeunload", "hashchange", "popstate", "readystatechange", "slotchange", "storage", "message", "messageerror", "pageshow", "pagehide", "visibilitychange", "webkitvisibilitychange", "loadend", "progress", "timeout", "loadstart", "formdata", "unhandledrejection", "rejectionhandled"];
const installHandlers = (target, names = eventHandlerNames) => {
    for (const name of names) {
        getter(target, "on" + name, function () {
            const map = handlers.get(this);
            return map && map.has(name) ? map.get(name) : null;
        }, function (value) {
            let map = handlers.get(this);
            if (!map) {
                map = new Map();
                handlers.set(this, map);
            }
            if (typeof value === "function")
                map.set(name, value);
            else
                map.delete(name);
            refreshTouchBlocking(this, name);
        });
    }
};

installHandlers(Performance.prototype, ["resourcetimingbufferfull"]);

const portKey = Symbol();
const portState = new WeakMap();
const portRealm = {};
const schedulePort = (port, state) => {
    if (portState.get(port) !== state || !state.active || state.scheduled || !state.queue.length || !mh.portDocumentActive())
        return;
    state.scheduled = true;
    setTimeout(() => {
        if (portState.get(port) !== state)
            return;
        state.scheduled = false;
        if (!state.active || !state.queue.length)
            return;
        const packet = state.queue.shift();
        let event;
        try {
            const graph = packet.realm === portRealm ? packet.graph : mh.clonePortData(packet.graph);
            const message = unpackPortMessage(graph, packet.endpoints);
            event = new MessageEvent("message", message);
        } catch {
            event = new MessageEvent("messageerror");
        }
        trustEvent(event);
        dispatch(port, event);
        schedulePort(port, state);
    }, 0);
};
const attachPort = (port, state) => {
    portState.set(port, state);
    state.wake = () => schedulePort(port, state);
    state.acceptsMessages = mh.portDocumentActive;
};
const detachPort = (port, state) => {
    portState.set(port, { detached: true });
    state.active = false;
    state.scheduled = false;
    state.wake = null;
    state.acceptsMessages = null;
};
class MessagePort extends EventTarget {
    constructor(key) {
        super();
        if (key !== portKey)
            throw new TypeError("Illegal constructor");
        attachPort(this, { peer: null, active: false, closed: false, scheduled: false, queue: [], wake: null });
    }
    postMessage(message, options) {
        const source = portState.get(this);
        if (!source || !arguments.length)
            throw new TypeError("Invalid MessagePort or missing message.");
        const transfer = Array.isArray(options) ? Array.from(options) : options && options.transfer !== undefined ? Array.from(options.transfer) : [];
        if (transfer.includes(this))
            throw domException("A port cannot transfer itself in a message.", "DataCloneError");
        const packet = preparePortMessage(message, transfer, DOMException);
        const target = source.peer;
        const lost = packet.endpoints.includes(target);
        packet.commit();
        if (!target || target.closed || lost || (target.acceptsMessages && !target.acceptsMessages()))
            return;
        target.queue.push({ graph: packet.graph, endpoints: packet.endpoints, realm: portRealm });
        if (target.wake)
            target.wake();
    }
    start() {
        const state = portState.get(this);
        if (!state)
            throw new TypeError("The object is not a MessagePort.");
        if (state.closed || state.detached)
            return;
        state.active = true;
        schedulePort(this, state);
    }
    close() {
        const state = portState.get(this);
        if (!state)
            throw new TypeError("The object is not a MessagePort.");
        if (state.detached)
            return;
        if (state.peer)
            state.peer.peer = null;
        state.closed = true;
        state.active = false;
        state.peer = null;
        state.queue.length = 0;
    }
}
installHandlers(MessagePort.prototype);
const portMessageHandler = Object.getOwnPropertyDescriptor(MessagePort.prototype, "onmessage");
Object.defineProperty(MessagePort.prototype, "onmessage", {
    configurable: true,
    enumerable: true,
    get: portMessageHandler.get,
    set(value) { portMessageHandler.set.call(this, value); if (typeof value === "function") this.start(); },
});
class MessageChannel {
    constructor() {
        const first = new MessagePort(portKey), second = new MessagePort(portKey);
        const left = portState.get(first), right = portState.get(second);
        left.peer = right;
        right.peer = left;
        Object.defineProperties(this, { port1: { value: first, enumerable: true }, port2: { value: second, enumerable: true } });
    }
}
Object.defineProperty(MessagePort.prototype, Symbol.toStringTag, { configurable: true, value: "MessagePort" });
Object.defineProperty(MessageChannel.prototype, Symbol.toStringTag, { configurable: true, value: "MessageChannel" });

const nodeList = (array) => {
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
const toNode = (value, owner = document) => value instanceof Node ? value : owner.createTextNode(String(value));
const toFragment = (nodes, owner = document) => {
    if (nodes.length === 1)
        return toNode(nodes[0], owner);
    const fragment = owner.createDocumentFragment();
    for (const value of nodes)
        mh.insert(fragment, toNode(value, owner), null);
    return fragment;
};

const observers = [];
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
            const records = observer.takeRecords();
            if (records.length) {
                try {
                    observer._callback.call(observer, records, observer);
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
const recordMutation = (record) => {
    if (!observers.length)
        return;
    for (const observer of observers) {
        for (const registration of observer._targets) {
            const options = registration.options;
            const target = registration.target;
            const inScope = record.target === target || (options.subtree && target.contains(record.target));
            if (!inScope)
                continue;
            if (record.type === "childList" && !options.childList)
                continue;
            if (record.type === "attributes" && !(options.attributes || options.attributeFilter || options.attributeOldValue))
                continue;
            if (record.type === "attributes" && options.attributeFilter && (record.attributeNamespace !== null || options.attributeFilter.indexOf(record.attributeName) < 0))
                continue;
            if (record.type === "characterData" && !(options.characterData || options.characterDataOldValue))
                continue;
            observer._records.push(record);
            break;
        }
    }
    queueMutationObservers();
};
const mutationRecord = (type, target, extra) => {
    const { addedNodes = [], removedNodes = [], ...fields } = extra || {};
    return Object.assign({
        type, target, addedNodes: nodeCollection(() => addedNodes), removedNodes: nodeCollection(() => removedNodes),
        previousSibling: null, nextSibling: null, attributeName: null, attributeNamespace: null, oldValue: null
    }, fields);
};

class MutationObserver {
    constructor(callback) {
        if (typeof callback !== "function")
            throw new TypeError("callback is not a function");
        this._callback = callback;
        this._targets = [];
        this._records = [];
    }
    observe(target, options) {
        options = Object.assign({}, options || {});
        if (options.attributeFilter || options.attributeOldValue)
            options.attributes = true;
        if (options.characterDataOldValue)
            options.characterData = true;
        this._targets = this._targets.filter((entry) => entry.target !== target);
        this._targets.push({ target, options });
        if (observers.indexOf(this) < 0)
            observers.push(this);
    }
    disconnect() {
        this._targets = [];
        this._records = [];
        const index = observers.indexOf(this);
        if (index >= 0)
            observers.splice(index, 1);
    }
    takeRecords() {
        const records = this._records;
        this._records = [];
        return records;
    }
}

const rootState = (root) => {
    let data = shadowState.get(root);
    if (!data) {
        const flags = mh.shadowFlags(root);
        data = { mode: flags & 1 ? "closed" : "open", delegatesFocus: !!(flags & 2), clonable: !!(flags & 4), serializable: !!(flags & 8), slots: new Map() };
        shadowState.set(root, data);
        if (flags & 16) {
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
const rootsForSlotChanges = (node) => {
    if (!node || !mh.hasShadowRoots())
        return [];
    const own = mh.shadowRoot(node);
    const containing = node.getRootNode();
    const roots = containing instanceof ShadowRoot ? [containing] : [];
    if (own)
        roots.push(own);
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

const insertNode = (parent, node, reference) => {
    const fragment = mh.nodeType(node) === 11;
    const added = fragment ? children(node) : [node];
    const previous = reference ? mh.previousSibling(reference) : mh.lastChild(parent);
    const moved = added.filter((child) => child.isConnected);
    const slotRoots = rootsForSlotChanges(mh.parent(node)).concat(rootsForSlotChanges(parent));
    const former = reference === node ? [] : added.map(rangeRemoval).filter(Boolean);
    mh.insert(parent, node, reference || null);
    if (liveRanges.size && added.length && reference !== node) {
        for (let i = former.length; i > 0;)
            adjustRemovedRange(former[--i]);
        const index = rangeIndex(added[0]);
        adjustInsertedRange(parent, index, added.length);
    }
    if (slotRoots.length)
        updateSlots(slotRoots);
    for (const child of moved)
        disconnected(child);
    if (observers.length)
        recordMutation(mutationRecord("childList", parent, { addedNodes: added, previousSibling: previous, nextSibling: reference || null }));
    for (const child of added)
        connected(child);
    return node;
};
const removeNode = (node) => {
    const parent = mh.parent(node);
    if (!parent)
        return node;
    const previous = mh.previousSibling(node);
    const next = mh.nextSibling(node);
    const roots = rootsForSlotChanges(parent);
    const former = rangeRemoval(node);
    mh.remove(node);
    if (former)
        adjustRemovedRange(former);
    updateSlots(roots);
    disconnected(node);
    if (observers.length)
        recordMutation(mutationRecord("childList", parent, { removedNodes: [node], previousSibling: previous, nextSibling: next }));
    return node;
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
    get nodeType() { return mh.nodeType(this); }
    get nodeName() { return mh.nodeName(this); }
    get baseURI() { return this.ownerDocument ? this.ownerDocument.baseURI : null; }
    get parentNode() { return mh.parent(this); }
    get parentElement() {
        const parent = mh.parent(this);
        return parent && mh.nodeType(parent) === 1 ? parent : null;
    }
    get childNodes() { return sameNodeCollection(this, "childNodes", () => children(this)); }
    get firstChild() { return mh.firstChild(this); }
    get lastChild() { return mh.lastChild(this); }
    get nextSibling() { return mh.nextSibling(this); }
    get previousSibling() { return mh.previousSibling(this); }
    get ownerDocument() { return mh.ownerDocument(this); }
    get isConnected() { return mh.nodeType(mh.composedRoot(this)) === 9; }
    get textContent() {
        const type = mh.nodeType(this);
        return type === 9 || type === 10 ? null : mh.getText(this);
    }
    set textContent(value) {
        const type = mh.nodeType(this);
        if (type === 9 || type === 10)
            return;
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
        if (observers.length && removed.length)
            recordMutation(mutationRecord("childList", this, { removedNodes: removed, addedNodes: children(this) }));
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
        if (!(node instanceof Node))
            throw new TypeError("parameter 1 is not of type 'Node'");
        return insertNode(this, node, null);
    }
    insertBefore(node, reference) {
        if (!(node instanceof Node))
            throw new TypeError("parameter 1 is not of type 'Node'");
        if (reference && mh.parent(reference) !== this)
            throw domException("The node before which the new node is to be inserted is not a child of this node.", "NotFoundError");
        return insertNode(this, node, reference || null);
    }
    removeChild(node) {
        if (!(node instanceof Node) || mh.parent(node) !== this)
            throw domException("The node to be removed is not a child of this node.", "NotFoundError");
        return removeNode(node);
    }
    replaceChild(node, old) {
        if (!(old instanceof Node) || mh.parent(old) !== this)
            throw domException("The node to be replaced is not a child of this node.", "NotFoundError");
        if (node !== old) {
            const next = mh.nextSibling(old);
            removeNode(old);
            insertNode(this, node, next === node ? mh.nextSibling(node) : next);
        }
        return old;
    }
    cloneNode(deep) { const copy = mh.clone(this, !!deep); if (this.nodeType === 9) state(copy).documentURL = this.URL; connected(copy, true); return copy; }
    contains(other) {
        return other === this || mh.contains(this, other);
    }
    getRootNode(options) { return mh.composedRoot(this, !!(options && options.composed)); }
    isSameNode(other) { return this === other; }
    isEqualNode(other) {
        if (!arguments.length || (other != null && !(other instanceof Node) && !(other instanceof Attr)))
            throw new TypeError("A node or null is required.");
        return mh.nodesEqual(this, other);
    }
    compareDocumentPosition(other) {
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
        const mine = ancestors(this);
        const theirs = ancestors(other);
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
        for (let child = mh.firstChild(this); child;) {
            if (child.nodeType === 3) {
                if (!child.length) {
                    const next = child.nextSibling;
                    removeNode(child);
                    child = next;
                    continue;
                }
                while (child.nextSibling?.nodeType === 3) {
                    const next = child.nextSibling;
                    const offset = child.length;
                    const index = rangeIndex(next);
                    child.appendData(next.data);
                    updateLiveRanges(point => {
                        if (point.node === next) return { node: child, offset: offset + point.offset };
                        if (point.node === this && point.offset === index) return { node: child, offset };
                        return point;
                    });
                    removeNode(next);
                }
            } else if (child.nodeType === 1) {
                child.normalize();
            }
            child = child.nextSibling;
        }
    }
}
for (const [name, value] of [["ELEMENT_NODE", 1], ["ATTRIBUTE_NODE", 2], ["TEXT_NODE", 3], ["CDATA_SECTION_NODE", 4], ["ENTITY_REFERENCE_NODE", 5], ["ENTITY_NODE", 6], ["PROCESSING_INSTRUCTION_NODE", 7], ["COMMENT_NODE", 8], ["DOCUMENT_NODE", 9], ["DOCUMENT_TYPE_NODE", 10], ["DOCUMENT_FRAGMENT_NODE", 11], ["NOTATION_NODE", 12], ["DOCUMENT_POSITION_DISCONNECTED", 1], ["DOCUMENT_POSITION_PRECEDING", 2], ["DOCUMENT_POSITION_FOLLOWING", 4], ["DOCUMENT_POSITION_CONTAINS", 8], ["DOCUMENT_POSITION_CONTAINED_BY", 16], ["DOCUMENT_POSITION_IMPLEMENTATION_SPECIFIC", 32]]) {
    Object.defineProperty(Node, name, { value, writable: false, enumerable: true, configurable: false });
    Object.defineProperty(Node.prototype, name, { value, writable: false, enumerable: true, configurable: false });
}

const parentNodeMixin = {
    get children() { return sameNodeCollection(this, "children", () => elementChildren(this), true); },
    get firstElementChild() { return elementChildren(this)[0] || null; },
    get lastElementChild() {
        const list = elementChildren(this);
        return list[list.length - 1] || null;
    },
    get childElementCount() { return elementChildren(this).length; },
    append(...nodes) { if (nodes.length) insertNode(this, toFragment(nodes, this.ownerDocument || this), null); },
    prepend(...nodes) { if (nodes.length) insertNode(this, toFragment(nodes, this.ownerDocument || this), mh.firstChild(this)); },
    replaceChildren(...nodes) {
        for (const child of children(this))
            removeNode(child);
        if (nodes.length)
            insertNode(this, toFragment(nodes, this.ownerDocument || this), null);
    },
    querySelector(selector) { return mh.query(this, String(selector)); },
    querySelectorAll(selector) {
        if (!arguments.length) throw new TypeError("A selector is required.");
        const matches = mh.queryAll(this, `${selector}`);
        return nodeCollection(() => matches);
    },
    getElementsByTagName(name) {
        if (!arguments.length) throw new TypeError("A tag name is required.");
        const qualifiedName = `${name}`;
        return descendantCollection(key => mh.elementsByTagName(this, qualifiedName, key));
    },
    getElementsByTagNameNS(namespace, name) {
        if (arguments.length < 2) throw new TypeError("A namespace and a local name are required.");
        const ns = namespace == null ? null : `${namespace}` || null;
        const localName = `${name}`;
        return descendantCollection(key => mh.elementsByTagNameNS(this, localName, key, ns));
    },
    getElementsByClassName(names) {
        if (!arguments.length) throw new TypeError("A class name is required.");
        const classes = `${names}`;
        return descendantCollection(key => mh.elementsByClassName(this, classes, key));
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
            parent.replaceChild(node, this);
        else
            insertNode(parent, node, next);
    },
    get nextElementSibling() {
        for (let node = mh.nextSibling(this); node; node = mh.nextSibling(node)) {
            if (mh.nodeType(node) === 1)
                return node;
        }
        return null;
    },
    get previousElementSibling() {
        for (let node = mh.previousSibling(this); node; node = mh.previousSibling(node)) {
            if (mh.nodeType(node) === 1)
                return node;
        }
        return null;
    },
};
const mixin = (target, source) => Object.defineProperties(target, Object.getOwnPropertyDescriptors(source));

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
    set data(value) { replaceCharacterData(this, 0, this.length, `${value}`); }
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
    get wholeText() { return this.data; }
    splitText(offset) {
        if (!arguments.length)
            throw new TypeError("An offset is required");
        const start = offset >>> 0;
        const data = this.data;
        checkDataOffset(data, start);
        const tail = this.nodeType === 4 ? this.ownerDocument.createCDATASection(data.slice(start)) : this.ownerDocument.createTextNode(data.slice(start));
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
mixin(DocumentType.prototype, { remove: childNodeMixin.remove });
class DocumentFragment extends Node {
    constructor() { return mh.createFragment(document); }
    getElementById(id) { return mh.query(this, "#" + CSS.escape(String(id))); }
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
const xmlDocument = node => (node.ownerDocument ?? node).contentType !== "text/html";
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
        if (!(node instanceof Node)) throw new TypeError("Expected a Node.");
        return serializeXml(node);
    }
}
const parseContextFragment = (context, value) => {
    if (!xmlDocument(context)) return mh.parseFragment(context, value);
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
    get activeElement() { return activeElement && activeElement.isConnected && withinShadow(activeElement, this) ? retarget(activeElement, this) : null; }
    get innerHTML() { return xmlDocument(this) ? serializeXml(this, true, true) : mh.innerHtml(this); }
    set innerHTML(value) { replaceInnerHTML(this, value); }
    get adoptedStyleSheets() { return stylesheetList(this).proxy; }
    set adoptedStyleSheets(value) { setAdoptedStyleSheets(this, value); }
}
installHandlers(ShadowRoot.prototype);

const exposedSlot = (node) => {
    const slot = mh.assignedSlot(node);
    return slot && rootState(slot.getRootNode()).mode === "open" ? slot : null;
};
getter(Text.prototype, "assignedSlot", function () { return exposedSlot(this); });

const supportedTokens = {
    rel: ["alternate", "modulepreload", "preload", "stylesheet"],
    sandbox: ["allow-same-origin", "allow-scripts", "allow-forms", "allow-modals", "allow-popups", "allow-popups-to-escape-sandbox", "allow-top-navigation", "allow-top-navigation-by-user-activation"],
};
class DOMTokenList {
    constructor(element, attribute) {
        this._element = element;
        this._attribute = attribute;
    }
    supports(token) {
        const tokens = supportedTokens[this._attribute];
        if (!tokens)
            throw new TypeError(`Failed to execute 'supports' on 'DOMTokenList': the '${this._attribute}' attribute has no supported tokens.`);
        return tokens.includes(String(token).toLowerCase());
    }
    _tokens() {
        const value = mh.getAttribute(this._element, this._attribute);
        return value ? value.trim().split(/\s+/).filter(Boolean) : [];
    }
    _write(tokens) { setAttribute(this._element, this._attribute, tokens.join(" ")); }
    get length() { return this._tokens().length; }
    get value() { return mh.getAttribute(this._element, this._attribute) || ""; }
    set value(value) { setAttribute(this._element, this._attribute, String(value)); }
    item(index) { return this._tokens()[index] || null; }
    contains(token) { return this._tokens().indexOf(String(token)) >= 0; }
    add(...tokens) {
        const list = this._tokens();
        let changed = false;
        for (const token of tokens.map(String)) {
            if (!token || /\s/.test(token))
                throw domException("The token provided contains whitespace or is empty.", "InvalidCharacterError");
            if (list.indexOf(token) < 0) {
                list.push(token);
                changed = true;
            }
        }
        if (changed || mh.getAttribute(this._element, this._attribute) === null)
            this._write(list);
    }
    remove(...tokens) {
        const remove = tokens.map(String);
        const list = this._tokens();
        const kept = list.filter((token) => remove.indexOf(token) < 0);
        if (kept.length !== list.length)
            this._write(kept);
    }
    toggle(token, force) {
        token = String(token);
        const has = this.contains(token);
        const wanted = force === undefined ? !has : !!force;
        if (wanted && !has)
            this.add(token);
        else if (!wanted && has)
            this.remove(token);
        return wanted;
    }
    replace(token, replacement) {
        const list = this._tokens();
        const index = list.indexOf(String(token));
        if (index < 0)
            return false;
        list[index] = String(replacement);
        this._write(list.filter((value, position) => list.indexOf(value) === position));
        return true;
    }
    forEach(callback, self) { this._tokens().forEach((token, index) => callback.call(self, token, index, this)); }
    entries() { return this._tokens().entries(); }
    keys() { return this._tokens().keys(); }
    values() { return this._tokens().values(); }
    toString() { return this.value; }
    [Symbol.iterator]() { return this._tokens()[Symbol.iterator](); }
}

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

const parseDeclarations = (text) => text ? mh.styleDeclarations(text) : [];

class CSSStyleDeclaration {
    constructor(element, readOnlyValues) {
        this._element = element;
        this._values = readOnlyValues || null;
        this._parsedText = "";
        this._parsed = [];
    }
    _read() {
        if (this._values)
            return this._values;
        const text = (this._element && mh.getAttribute(this._element, "style")) || "";
        if (text !== this._parsedText) {
            this._parsed = parseDeclarations(text);
            this._parsedText = text;
        }
        return this._parsed.slice();
    }
    _write(list) {
        if (this._values || !this._element)
            return;
        const text = list.map((entry) => entry.name + ": " + entry.value + (entry.priority ? " !important" : "") + ";").join(" ");
        if (text)
            setAttribute(this._element, "style", text);
        else if (mh.getAttribute(this._element, "style") !== null)
            removeAttribute(this._element, "style");
    }
    get cssText() { return this._read().map((entry) => entry.name + ": " + entry.value + (entry.priority ? " !important" : "") + ";").join(" "); }
    set cssText(value) { this._write(parseDeclarations(String(value))); }
    get length() { return this._read().length; }
    item(index) { const entry = this._read()[index]; return entry ? entry.name : ""; }
    getPropertyValue(name) {
        name = String(name);
        const key = name.startsWith("--") ? name : name.toLowerCase();
        const entry = this._read().reverse().find((item) => item.name === key);
        return entry ? entry.value : "";
    }
    getPropertyPriority(name) {
        const entry = this._read().find((item) => item.name === String(name).toLowerCase());
        return entry ? entry.priority : "";
    }
    setProperty(name, value, priority) {
        name = String(name);
        const key = name.startsWith("--") ? name : name.toLowerCase();
        const list = this._read().filter((entry) => entry.name !== key);
        if (value !== null && value !== undefined && String(value) !== "")
            list.push({ name: key, value: String(value), priority: priority === "important" ? "important" : "" });
        this._write(list);
    }
    removeProperty(name) {
        const key = String(name).toLowerCase();
        const list = this._read();
        const entry = list.find((item) => item.name === key);
        this._write(list.filter((item) => item.name !== key));
        return entry ? entry.value : "";
    }
}
const styleProxy = (declaration) => new Proxy(declaration, {
    get(target, property) {
        if (typeof property !== "string" || property in target)
            return Reflect.get(target, property);
        if (/^\d+$/.test(property))
            return target.item(Number(property));
        return target.getPropertyValue(camelToKebab(property));
    },
    set(target, property, value) {
        if (typeof property !== "string" || property in target)
            return Reflect.set(target, property, value);
        target.setProperty(camelToKebab(property), value);
        return true;
    },
});

const optionalNamespace = value => value == null ? null : `${value}` || null;
const attributePublicName = (element, name) => mh.isHtml(element) && !(element.ownerDocument instanceof XMLDocument) ? asciiLower(name) : name;
const validQualifiedNamePart = /^[A-Z_a-z\u00c0-\u00d6\u00d8-\u00f6\u00f8-\u02ff\u0370-\u037d\u037f-\u1fff\u200c-\u200d\u2070-\u218f\u2c00-\u2fef\u3001-\ud7ff\uf900-\ufdcf\ufdf0-\ufffd\u{10000}-\u{effff}][A-Z_a-z0-9.\-\u00b7\u00c0-\u00d6\u00d8-\u00f6\u00f8-\u037d\u037f-\u1fff\u200c-\u200d\u203f-\u2040\u2070-\u218f\u2c00-\u2fef\u3001-\ud7ff\uf900-\ufdcf\ufdf0-\ufffd\u{10000}-\u{effff}]*$/u;
const validAttributeName = /^[^\t\n\f\r >\/=\0]+$/;
const validNamespacePrefix = /^[^\t\n\f\r >\/\0]+$/;
const validateQualifiedName = (namespace, qualified, attribute = false) => {
    const colon = qualified.indexOf(":");
    const prefix = colon < 0 ? null : qualified.slice(0, colon);
    const local = colon < 0 ? qualified : qualified.slice(colon + 1);
    const validPrefix = attribute ? validNamespacePrefix : validQualifiedNamePart;
    const validLocal = attribute ? validAttributeName : validQualifiedNamePart;
    if ((prefix !== null && !validPrefix.test(prefix)) || !validLocal.test(local))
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
        if ((name === "width" || name === "height") && canvasContexts.has(element))
            canvasReset(element);
        updateSlots(roots);
        if (input)
            updateInputValue(element, name, oldType, oldInputValue);
    }
    customAttributeChanged(element, name, old, value, namespace);
    if (namespace === null && name === "src")
        mediaSourceAttributeChanged?.(element, old, value);
    return result;
};
const changeAttribute = (element, qualified, value, namespace, local) => {
    const lookup = namespace === undefined ? [qualified] : [local, namespace];
    const existing = mh.attributeSnapshot(element, ...lookup);
    if (!existing && value === null)
        return;
    const actualNamespace = existing ? existing[1] : namespace ?? null;
    return withAttributeChange(element, existing?.[0] ?? local ?? qualified, actualNamespace,
        existing?.[2] ?? null, value, () => {
            if (value === null)
                mh.removeAttribute(element, ...lookup);
            else if (namespace === undefined)
                mh.setAttribute(element, qualified, value);
            else
                mh.setAttribute(element, qualified, value, namespace);
        });
};
const setAttribute = (element, name, value) => changeAttribute(element, name, value);
const removeAttribute = (element, name) => changeAttribute(element, name, null);

class DOMRect {
    constructor(x, y, width, height) {
        this.x = x || 0;
        this.y = y || 0;
        this.width = width || 0;
        this.height = height || 0;
    }
    get left() { return Math.min(this.x, this.x + this.width); }
    get top() { return Math.min(this.y, this.y + this.height); }
    get right() { return Math.max(this.x, this.x + this.width); }
    get bottom() { return Math.max(this.y, this.y + this.height); }
    toJSON() { return { x: this.x, y: this.y, width: this.width, height: this.height, top: this.top, left: this.left, right: this.right, bottom: this.bottom }; }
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
        if (!rect.width && !rect.height) continue;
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
const scrollAlignment = (mode, start, end, edgeStart, edgeEnd) => {
    if (mode === "start") return start - edgeStart;
    if (mode === "end") return end - edgeEnd;
    if (mode === "center") return (start + end - edgeStart - edgeEnd) / 2;
    if (start >= edgeStart && end <= edgeEnd || start < edgeStart && end > edgeEnd)
        return 0;
    const larger = end - start > edgeEnd - edgeStart;
    return (start < edgeStart) !== larger ? start - edgeStart : end - edgeEnd;
};
const scrollStyleLength = (style, property, basis) => {
    const value = style.getPropertyValue(property);
    const number = parseFloat(value) || 0;
    return value.endsWith("%") ? number * basis / 100 : number;
};
const scrollParent = node => {
    if (node.assignedSlot) return node.assignedSlot;
    const parent = node.parentNode;
    return parent instanceof ShadowRoot ? parent.host : parent;
};
const scrollLogicalAxis = (style, block, inline, horizontal) => {
    const mode = style.getPropertyValue("writing-mode");
    const vertical = mode.startsWith("vertical") || mode.startsWith("sideways");
    const blockAxis = horizontal === vertical;
    const reverse = blockAxis ? horizontal && mode.endsWith("-rl") :
        (style.direction === "rtl") !== (!horizontal && mode === "sideways-lr");
    const align = blockAxis ? block : inline;
    return reverse && align === "start" ? "end" : reverse && align === "end" ? "start" : align;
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
        return data.classList || (data.classList = new DOMTokenList(this, "class"));
    }
    set classList(value) { this.className = value; }
    get slot() { return mh.getAttribute(this, "slot") || ""; }
    set slot(value) { setAttribute(this, "slot", `${value}`); }
    getAttribute(name) {
        if (!arguments.length) throw new TypeError("An attribute name is required.");
        return mh.getAttribute(this, attributePublicName(this, `${name}`));
    }
    getAttributeNS(namespace, name) {
        if (arguments.length < 2) throw new TypeError("A namespace and a local name are required.");
        return mh.getAttribute(this, `${name}`, optionalNamespace(namespace));
    }
    setAttribute(name, value) {
        if (arguments.length < 2) throw new TypeError("An attribute name and value are required.");
        const attribute = attributePublicName(this, `${name}`);
        const data = `${value}`;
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
        const holder = xmlDocument(this) ? parseContextFragment(parent, value === null ? "" : `${value}`)
            : this.ownerDocument.createElement("div");
        if (!xmlDocument(this))
            holder.innerHTML = value;
        const next = mh.nextSibling(this);
        removeNode(this);
        for (const child of children(holder))
            insertNode(parent, child, next);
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
        if (arguments.length < 2 || !(element instanceof Element))
            throw new TypeError("Position and an Element are required.");
        const point = adjacentInsertionPoint(this, String(position).toLowerCase());
        if (!point.parent)
            return null;
        return insertNode(point.parent, element, point.reference);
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
    matches(selector) { return mh.matches(this, String(selector)); }
    webkitMatchesSelector(selector) { return this.matches(selector); }
    closest(selector) {
        selector = String(selector);
        for (let node = this; node && mh.nodeType(node) === 1; node = mh.parent(node)) {
            if (mh.matches(node, selector))
                return node;
        }
        return null;
    }
    getBoundingClientRect() { return boundingClientRect(this.getClientRects()); }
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
        const alignment = (value, fallback) => {
            if (value === undefined) return fallback;
            const mode = `${value}`;
            if (!["start", "center", "end", "nearest"].includes(mode)) throw new TypeError("Invalid scroll alignment.");
            return mode;
        };
        const block = alignment(dictionary?.block, options === false ? "end" : "start");
        const rawContainer = dictionary?.container;
        const container = rawContainer === undefined ? "all" : `${rawContainer}`;
        if (container !== "all" && container !== "nearest") throw new TypeError("Invalid scroll container.");
        const inline = alignment(dictionary?.inline, "nearest");
        if (this.ownerDocument !== document || !this.isConnected || !this.getClientRects().length) return;
        const closest = container === "nearest";
        const targetStyle = getComputedStyle(this);
        const root = document.scrollingElement;
        const fixed = mh.fixedScrollScope(this);
        if (fixed === this) return;
        const boundary = fixed && scrollParent(fixed);
        let exposure = this.getBoundingClientRect();
        for (let parent = scrollParent(this); parent; parent = scrollParent(parent)) {
            if (parent === boundary) break;
            if (!(parent instanceof Element)) continue;
            const style = getComputedStyle(parent);
            const viewportScroll = parent === root;
            const scrollable = axis => ["hidden", "scroll", "auto", "overlay"].includes(style.getPropertyValue("overflow-" + axis));
            const xScrollable = viewportScroll || scrollable("x");
            const yScrollable = viewportScroll || scrollable("y");
            if (!xScrollable && !yScrollable) continue;
            const mapRect = (rect, toLocal) => {
                const values = mh.scrollPortRect(parent, rect.x, rect.y, rect.width, rect.height, toLocal);
                return values ? new DOMRect(...values) : null;
            };
            const target = viewportScroll ? exposure : mapRect(exposure, true);
            if (!target) continue;
            const left = viewportScroll ? 0 : parent.clientLeft;
            const top = viewportScroll ? 0 : parent.clientTop;
            const width = parent.clientWidth, height = parent.clientHeight;
            const margin = side => scrollStyleLength(targetStyle, "scroll-margin-" + side, 0);
            const padding = (side, basis) => scrollStyleLength(style, "scroll-padding-" + side, basis);
            const x = xScrollable ? scrollAlignment(scrollLogicalAxis(style, block, inline, true),
                target.left - margin("left"), target.right + margin("right"), left + padding("left", width),
                left + width - padding("right", width)) : 0;
            const y = yScrollable ? scrollAlignment(scrollLogicalAxis(style, block, inline, false),
                target.top - margin("top"), target.bottom + margin("bottom"), top + padding("top", height),
                top + height - padding("bottom", height)) : 0;
            if (x || y) {
                const [previousX, previousY] = mh.elementScrollPosition(parent);
                const [nextX, nextY] = mh.elementScrollTo(parent, Math.round(previousX + x), Math.round(previousY + y), behavior, true);
                if (!viewportScroll && !closest) {
                    const moved = new DOMRect(target.x - (nextX - previousX), target.y - (nextY - previousY), target.width, target.height);
                    const clipLeft = Math.max(left, moved.left), clipTop = Math.max(top, moved.top);
                    const clipRight = Math.min(left + width, moved.right), clipBottom = Math.min(top + height, moved.bottom);
                    const clipped = clipRight > clipLeft && clipBottom > clipTop ?
                        new DOMRect(clipLeft, clipTop, clipRight - clipLeft, clipBottom - clipTop) : moved;
                    exposure = mapRect(clipped, false) || exposure;
                }
            }
            if (closest || viewportScroll) break;
        }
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
        mh.elementScrollTo(this, left + scrollCoordinate(x), top + scrollCoordinate(y), behavior);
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
        const name = this.localName;
        if (!mh.isHtml(this) || (!shadowHostNames.has(name) && !customNameValid(name)))
            throw domException("This element cannot host a shadow root.", "NotSupportedError");
        const existing = mh.shadowRoot(this);
        if (existing)
            rootState(existing);
        const flags = (mode === "closed" ? 1 : 0) | (delegatesFocus ? 2 : 0) | (init.clonable ? 4 : 0) | (init.serializable ? 8 : 0) | (slotAssignment === "manual" ? 32 : 0);
        const root = mh.attachShadow(this, flags);
        if (!root)
            throw domException("This element already has a shadow root.", "NotSupportedError");
        rootState(root);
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
const shadowHostNames = new Set(["article", "aside", "blockquote", "body", "div", "footer", "h1", "h2", "h3", "h4", "h5", "h6", "header", "main", "nav", "p", "section", "span"]);
mixin(Element.prototype, parentNodeMixin);
mixin(Element.prototype, childNodeMixin);

const reflect = (prototype, property, attribute, kind) => {
    attribute = attribute || property.toLowerCase();
    if (kind === "boolean") {
        getter(prototype, property, function () { return mh.getAttribute(this, attribute) !== null; }, function (value) {
            if (value)
                setAttribute(this, attribute, "");
            else
                removeAttribute(this, attribute);
        });
    } else if (kind === "url") {
        getter(prototype, property, function () {
            const value = mh.getAttribute(this, attribute);
            if (value === null)
                return "";
            if (this.ownerDocument !== document) {
                try { return new URL(value, this.ownerDocument.baseURI).href; } catch (_) { return value; }
            }
            const resolved = mh.resolve(value);
            return resolved === null ? value : resolved;
        }, function (value) { setAttribute(this, attribute, String(value)); });
    } else if (kind === "number") {
        getter(prototype, property, function () {
            const value = parseInt(mh.getAttribute(this, attribute), 10);
            return isNaN(value) ? 0 : value;
        }, function (value) { setAttribute(this, attribute, String(Math.floor(Number(value)) || 0)); });
    } else {
        getter(prototype, property, function () { return mh.getAttribute(this, attribute) || ""; }, function (value) { setAttribute(this, attribute, String(value)); });
    }
};

class DOMStringMap {
    constructor() { throw new TypeError("Illegal constructor"); }
}
Object.defineProperty(DOMStringMap.prototype, Symbol.toStringTag, { configurable: true, value: "DOMStringMap" });
global.DOMStringMap = DOMStringMap;
const datasetAttribute = (property) => {
    if (/-[a-z]/.test(property))
        throw domException("Invalid dataset property name", "SyntaxError");
    return "data-" + property.replace(/[A-Z]/g, (letter) => "-" + letter.toLowerCase());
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
            Object.setPrototypeOf(entry.element, new.target.prototype);
            return entry.element;
        }
        const element = mh.createElement(definition.localName);
        Object.setPrototypeOf(element, new.target.prototype);
        const data = state(element);
        data.customDefinition = definition;
        data.customState = "custom";
        if (definition.localName !== definition.name)
            mh.setAttribute(element, "is", definition.name);
        return element;
    }
    get innerText() { return mh.getText(this); }
    set innerText(value) { this.textContent = value; }
    get outerText() { return this.innerText; }
    get style() {
        const data = state(this);
        return data.style || (data.style = styleProxy(new CSSStyleDeclaration(this)));
    }
    set style(value) { this.style.cssText = value; }
    get dataset() {
        const element = this;
        const data = state(this);
        return data.dataset || (data.dataset = new Proxy(Object.create(DOMStringMap.prototype), {
            get(target, property) {
                if (typeof property !== "string")
                    return Reflect.get(target, property);
                const value = mh.getAttribute(element, "data-" + property.replace(/[A-Z]/g, (letter) => "-" + letter.toLowerCase()));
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
            has(target, property) { return Reflect.has(target, property) || typeof property === "string" && mh.getAttribute(element, "data-" + property.replace(/[A-Z]/g, (letter) => "-" + letter.toLowerCase())) !== null; },
            ownKeys(target) { return element.getAttributeNames().filter((name) => name.startsWith("data-") && !/[A-Z]/.test(name)).map((name) => name.slice(5).replace(/-([a-z])/g, (_, letter) => letter.toUpperCase())).concat(Reflect.ownKeys(target)); },
            getOwnPropertyDescriptor(target, property) {
                if (typeof property !== "string")
                    return Reflect.getOwnPropertyDescriptor(target, property);
                const value = mh.getAttribute(element, "data-" + property.replace(/[A-Z]/g, (letter) => "-" + letter.toLowerCase()));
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
    get offsetWidth() { return Math.round(mh.rect(this)[2]); }
    get offsetHeight() { return Math.round(mh.rect(this)[3]); }
    get offsetTop() {
        const parent = this.offsetParent;
        return Math.round(mh.rect(this)[1] - (parent && parent !== document.body ? mh.rect(parent)[1] : 0));
    }
    get offsetLeft() {
        const parent = this.offsetParent;
        return Math.round(mh.rect(this)[0] - (parent && parent !== document.body ? mh.rect(parent)[0] : 0));
    }
    get offsetParent() {
        if (this.ownerDocument !== document || !this.isConnected || this === document.body || this === document.documentElement)
            return null;
        if (mh.computedStyle(this, "display") === "none" || mh.computedStyle(this, "position") === "fixed")
            return null;
        for (let node = this.parentElement; node; node = node.parentElement) {
            if (node === document.body)
                return node;
            if (mh.computedStyle(node, "position") !== "static")
                return node;
            if (/^(td|th|table)$/.test(mh.localName(node)) && mh.computedStyle(this, "position") === "static")
                return node;
        }
        return document.body;
    }
    get tabIndex() {
        const value = parseInt(mh.getAttribute(this, "tabindex"), 10);
        return isNaN(value) ? (/^(a|button|input|select|textarea)$/.test(this.localName) ? 0 : -1) : value;
    }
    set tabIndex(value) { setAttribute(this, "tabindex", String(value)); }
    focus() {
        if (this.ownerDocument !== document || !this.isConnected || dialogInert(this) || mh.controlDisabled(this))
            return;
        if (activeElement === this && !frameFocused)
            return;
        const previous = frameFocused ? null : activeElement;
        if (frameFocused) {
            activeElement = null;
            frameFocused = false;
        } else if (previous && previous !== document.body) {
            unfocusElement(previous, this);
        }
        activeElement = this;
        mh.focusControl(this, true);
        if (activeElement !== this)
            return;
        const related = previous && previous !== document.body ? previous : null;
        dispatch(this, trustEvent(new FocusEvent("focus", { composed: true, view: global, relatedTarget: related })));
        dispatch(this, trustEvent(new FocusEvent("focusin", { bubbles: true, composed: true, view: global, relatedTarget: related })));
    }
    blur() {
        if (activeElement !== this)
            return;
        if (frameFocused) {
            activeElement = null;
            frameFocused = false;
            return;
        }
        unfocusElement(this, null);
    }
    click() {
        if (mh.controlDisabled(this))
            return;
        if (clickInProgress.has(this))
            return;
        clickInProgress.add(this);
        try {
            const event = new PointerEvent("click", { bubbles: true, cancelable: true, composed: true, view: global, pointerId: -1 });
            clickActivation(this, event, false);
        } finally {
            clickInProgress.delete(this);
        }
    }
}
reflect(HTMLElement.prototype, "title");
reflect(HTMLElement.prototype, "lang");
reflect(HTMLElement.prototype, "dir");
reflect(HTMLElement.prototype, "accessKey", "accesskey");
reflect(HTMLElement.prototype, "hidden", "hidden", "boolean");
reflect(HTMLElement.prototype, "draggable");
reflect(HTMLElement.prototype, "contentEditable", "contenteditable");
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
        return data.style || (data.style = styleProxy(new CSSStyleDeclaration(this)));
    }
    get dataset() { return Object.getOwnPropertyDescriptor(HTMLElement.prototype, "dataset").get.call(this); }
    get ownerSVGElement() { return this.closest("svg"); }
}
getter(SVGElement.prototype, "nonce", ...nonceAccessors);
installHandlers(SVGElement.prototype);

const activate = (element, userActivated = false, preActivated = false) => {
    if (element.ownerDocument !== document) return;
    const anchor = element.closest("a[href], area[href]");
    if (anchor) {
        let target = mh.getAttribute(anchor, "target") ?? document.querySelector("base[target]")?.getAttribute("target") ?? "";
        const rel = asciiLower(mh.getAttribute(anchor, "rel") || "").split(/[\t\n\f\r ]+/);
        const noreferrer = rel.includes("noreferrer");
        if (target && !target.startsWith("_") && (noreferrer || rel.includes("noopener")))
            target = "_blank";
        const address = mh.resolve(mh.getAttribute(anchor, "href"));
        if (address !== null)
            mh.openWindow(address, target || "_self", userActivated, noreferrer ? "no-referrer" : mh.getAttribute(anchor, "referrerpolicy") || "");
        return;
    }
    activateControl(element, preActivated);
};
const clickInProgress = new WeakSet();
const legacyPreActivation = target => {
    if (!(target instanceof Element) || target.localName !== "input" || mh.controlDisabled(target))
        return null;
    const type = (mh.getAttribute(target, "type") || "").toLowerCase();
    if (type === "checkbox") {
        const checked = target.checked, indeterminate = target.indeterminate;
        target.checked = !checked;
        target.indeterminate = false;
        return () => {
            target.checked = checked;
            target.indeterminate = indeterminate;
        };
    }
    if (type === "radio") {
        const name = target.name;
        const scope = target.form ?? Node.prototype.getRootNode.call(target);
        const previous = target.checked ? target : name && scope.querySelectorAll
            ? Array.prototype.find.call(scope.querySelectorAll("input"), input => input !== target && input.checked
                && input.name === name && input.form === target.form && (mh.getAttribute(input, "type") || "").toLowerCase() === "radio") ?? null
            : null;
        target.checked = true;
        return () => {
            if (previous)
                previous.checked = true;
            else
                target.checked = false;
        };
    }
    return null;
};
const clickActivation = (target, event, userActivated) => {
    const revert = legacyPreActivation(target);
    const proceed = dispatch(target, event);
    if (proceed)
        activate(target, userActivated, revert !== null);
    else if (revert)
        revert();
    return proceed;
};
const activateControl = (element, preActivated = false) => {
    const control = element.closest("button, input, label");
    if (!control && mh.mediaAvailable()) {
        const media = element.closest("audio[controls], video[controls]");
        if (media) {
            if (media.paused) media.play().catch(() => {});
            else media.pause();
            return;
        }
    }
    if (control && control.localName === "label") {
        const target = control.control;
        if (target && target !== element && !target.contains(element))
            target.click();
        return;
    }
    if (control) {
        if (mh.controlDisabled(control))
            return;
        const type = (mh.getAttribute(control, "type") || (control.localName === "button" ? "submit" : "text")).toLowerCase();
        const form = control.form;
        if (!preActivated && type === "checkbox")
            control.checked = !control.checked;
        else if (!preActivated && type === "radio")
            control.checked = true;
        if ((type === "checkbox" || type === "radio") && control.isConnected) {
            dispatch(control, trustEvent(new Event("input", { bubbles: true, composed: true })));
            dispatch(control, trustEvent(new Event("change", { bubbles: true })));
        }
        if (form && (type === "submit" || type === "image"))
            form.requestSubmit(control);
        else if (form && type === "reset")
            form.reset();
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
    if (samples) trustedPointerSamples.set(event, samples);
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
    const previous = mouseHover && mouseHover.isConnected ? mouseHover : null;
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
const activateTouch = (contact, target) => {
    if (!(target instanceof Element) || !target.isConnected || target.closest("button, input, select, textarea")?.matches(":disabled"))
        return;
    if (!contact.suppressMouse) {
        mouseBoundary(contact, target);
        dispatchTouchMouse(contact, target, "mousemove");
        if (dispatchTouchMouse(contact, target, "mousedown")) {
            const control = target.closest("button, input, select, textarea, [tabindex]");
            if (control) control.focus();
            else if (activeElement) activeElement.blur();
        }
        dispatchTouchMouse(contact, target, "mouseup");
    }
    const revert = legacyPreActivation(target);
    if (pointerEventFor(contact, target, "click", 0))
        activate(target, true, revert !== null);
    else if (revert)
        revert();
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
    toString() { return this.href; }
});
defineElementClass("HTMLAreaElement", ["area"]);
for (const prototype of [htmlClasses.HTMLAnchorElement.prototype, htmlClasses.HTMLAreaElement.prototype]) {
    reflect(prototype, "href", "href", "url");
    reflect(prototype, "target");
    reflect(prototype, "rel");
    reflect(prototype, "download");
    reflect(prototype, "hreflang");
    reflect(prototype, "type");
    for (const part of ["protocol", "host", "hostname", "port", "pathname", "search", "hash", "origin", "username", "password"])
        getter(prototype, part, function () {
            const href = this.href;
            if (!href)
                return "";
            try {
                return new URL(href)[part];
            } catch (error) {
                return "";
            }
        });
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
    set width(value) { setAttribute(this, "width", String(value)); }
    get height() {
        const rect = mh.rect(this);
        if (rect[2] || rect[3])
            return Math.round(rect[3]);
        const value = parseInt(mh.getAttribute(this, "height"), 10);
        return isNaN(value) ? mh.imageState(this)[1] : value;
    }
    set height(value) { setAttribute(this, "height", String(value)); }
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
                this.removeEventListener("load", done);
                this.removeEventListener("error", fail);
                resolve();
            };
            const fail = () => {
                this.removeEventListener("load", done);
                this.removeEventListener("error", fail);
                reject(domException("The source image cannot be decoded.", "EncodingError"));
            };
            this.addEventListener("load", done);
            this.addEventListener("error", fail);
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
reflect(htmlClasses.HTMLImageElement.prototype, "loading");
reflect(htmlClasses.HTMLImageElement.prototype, "decoding");
reflect(htmlClasses.HTMLImageElement.prototype, "crossOrigin", "crossorigin");
reflect(htmlClasses.HTMLImageElement.prototype, "useMap", "usemap");
reflect(htmlClasses.HTMLImageElement.prototype, "isMap", "ismap", "boolean");

const listedFormElements = "button, fieldset, input, object, output, select, textarea";
const applyFormIntrinsic = Reflect.apply;
const formSetHas = Set.prototype.has;
const formMapGet = Map.prototype.get;
const formWeakMapGet = WeakMap.prototype.get;
const formRegExpExec = RegExp.prototype.exec;
const formStringSplit = String.prototype.split;
const formStringPadEnd = String.prototype.padEnd;
const formStringPadStart = String.prototype.padStart;
const formStringSlice = String.prototype.slice;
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
const formTypeIn = (types, type) => applyFormIntrinsic(formSetHas, types, [type]);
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
const closestControlAncestor = (element, tag) => {
    for (let node = mh.parent(element); node; node = mh.parent(node)) {
        if (controlTag(node) === tag) return node;
    }
    return null;
};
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
const formInputTypes = new Set(["hidden", "text", "search", "tel", "url", "email", "password", "date", "month",
    "week", "time", "datetime-local", "number", "range", "color", "checkbox", "radio", "file", "submit", "image", "reset", "button"]);
const inputDefaultTypes = new Set(["hidden", "submit", "image", "reset", "button", "checkbox", "radio"]);
const inputValueMode = type => type === "file" ? 2 : formTypeIn(inputDefaultTypes, type) ? 1 : 0;
const formControlType = (element, tag) => {
    const type = formAsciiLower(mh.getAttribute(element, "type") ?? "");
    if (tag === "input") return formTypeIn(formInputTypes, type) ? type : "text";
    if (tag === "button") return type === "button" || type === "reset" ? type : "submit";
    return tag;
};
const formOwner = (element) => {
    const id = mh.getAttribute(element, "form");
    if (id === null)
        return closestControlAncestor(element, "form");
    if (!id)
        return null;
    const root = mh.composedRoot(element, false);
    const match = mh.getAttribute(root, "id") === id ? root : mh.byId(id, root);
    return match && controlTag(match) === "form" ? match : null;
};
const isSubmitter = element => element instanceof htmlClasses.HTMLButtonElement && element.type === "submit" ||
    element instanceof htmlClasses.HTMLInputElement && (element.type === "submit" || element.type === "image");
const validateSubmitter = (form, element) => {
    if (element == null) return;
    if (!isSubmitter(element)) throw new TypeError("Expected a submit button.");
    if (element.form !== form) throw domException("Submitter is not owned by the form.", "NotFoundError");
};
const ownedFormControls = form => mh.queryAll(form.getRootNode(), listedFormElements).filter(element => element.form === form);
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
const requiredTypes = new Set([...readOnlyTypes, "checkbox", "radio", "file"]);
const patternTypes = new Set(["text", "search", "tel", "url", "email", "password"]);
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
const numericTypes = new Map([
    ["number", [1, 1, 0]], ["range", [1, 1, 0]], ["date", [1, dayMilliseconds, 0]],
    ["month", [1, 1, 0]], ["week", [1, 7 * dayMilliseconds, -3 * dayMilliseconds]],
    ["time", [60, 1000, 0]], ["datetime-local", [60, 1000, 0]],
]);
const numericConstraints = type => applyFormIntrinsic(formMapGet, numericTypes, [type]);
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
const willValidateControl = control => {
    if (mh.controlDisabled(control) || closestControlAncestor(control, "datalist"))
        return false;
    const tag = controlTag(control);
    const type = formControlType(control, tag);
    const readOnly = mh.getAttribute(control, "readonly") !== null;
    if (tag === "input")
        return type !== "hidden" && type !== "button" && type !== "reset" && !(formTypeIn(readOnlyTypes, type) && readOnly);
    if (tag === "button") return type === "submit";
    if (tag === "textarea") return !readOnly;
    return tag === "select";
};
const formEmail = /^[A-Za-z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)*$/;
const isAbsoluteURL = value => {
    return mh.resolve(value, null) !== null;
};
const sanitizeInputValue = (value, type, multiple, control) => {
    if (formTypeIn(patternTypes, type)) {
        let stripped = "";
        for (let index = 0; index < value.length; ++index) {
            if (value[index] !== "\r" && value[index] !== "\n") stripped += value[index];
        }
        value = stripped;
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
    if (!willValidateControl(control))
        return flags;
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
    if (tag === "input" && type === "radio") {
        const group = radioGroup(control);
        let groupRequired = false, groupChecked = false;
        for (let i = 0; i < group.length; ++i) {
            groupRequired ||= mh.getAttribute(group[i], "required") !== null;
            groupChecked ||= mh.controlChecked(group[i]);
        }
        flags.valueMissing = groupRequired && !groupChecked;
    } else if (required && (tag === "textarea" || formTypeIn(requiredTypes, type))) {
        flags.valueMissing = type === "checkbox" ? !mh.controlChecked(control) :
            type === "file" ? !formWeakGet(fileListState, formWeakGet(controlFiles, control))?.length : !value;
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
for (const flag of ["badInput", "customError", "patternMismatch", "rangeOverflow", "rangeUnderflow", "stepMismatch", "tooLong", "tooShort", "typeMismatch", "valueMissing"]) {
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
        if (form && control.form !== form || !willValidateControl(control) || !hasValidationError(control)) continue;
        valid = false;
        const event = new Event("invalid", { cancelable: true });
        trustEvent(event);
        if (dispatch(control, event))
            unhandled.push(control);
    }
    if (interactive) {
        for (const control of unhandled) {
            if (!control.isConnected || !willValidateControl(control) || !control.getClientRects().length ||
                getComputedStyle(control).visibility === "hidden") continue;
            control.focus();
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
const selectionSupported = (control) => control.localName === "textarea" || /^(text|search|tel|url|password)$/.test(control.type);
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
const textSelection = {
    get selectionStart() { return selectionSupported(this) ? mh.controlSelection(this)[0] : null; },
    set selectionStart(value) {
        const start = value >>> 0;
        requireSelection(this);
        const [, end, direction] = mh.controlSelection(this);
        setSelection(this, start, Math.max(start, end), selectionDirections[direction]);
    },
    get selectionEnd() { return selectionSupported(this) ? mh.controlSelection(this)[1] : null; },
    set selectionEnd(value) {
        const end = value >>> 0;
        requireSelection(this);
        const [start, , direction] = mh.controlSelection(this);
        setSelection(this, start, end, selectionDirections[direction]);
    },
    get selectionDirection() { return selectionSupported(this) ? selectionDirections[mh.controlSelection(this)[2]] : null; },
    set selectionDirection(value) {
        const direction = value == null ? "none" : `${value}`;
        requireSelection(this);
        const [start, end] = mh.controlSelection(this);
        setSelection(this, start, end, direction);
    },
    setSelectionRange(start, end, direction = "none") {
        if (arguments.length < 2)
            throw new TypeError("Two selection endpoints are required.");
        start = start >>> 0;
        end = end >>> 0;
        direction = `${direction}`;
        requireSelection(this);
        setSelection(this, start, end, direction);
    },
    select() {
        if (selectionSupported(this))
            setSelection(this, 0, this.value.length, "none");
    }
};
defineElementClass("HTMLInputElement", ["input"], (base) => class extends base {
    get value() {
        const type = formControlType(this, "input");
        if (type === "file") {
            const file = this.files.item(0);
            return file ? "C:\\fakepath\\" + file.name : "";
        }
        return sanitizeInputValue(mh.controlValue(this), type, mh.getAttribute(this, "multiple") !== null, this);
    }
    set value(value) {
        value = value === null ? "" : String(value);
        const type = formControlType(this, "input");
        if (type === "file") {
            if (value !== "")
                throw domException("The filename may only be set to the empty string.", "InvalidStateError");
            if (formWeakGet(fileListState, formWeakGet(controlFiles, this))?.length) {
                controlFiles.delete(this);
                mh.formValidationChanged(this);
            }
            return;
        }
        if (inputValueMode(type) === 1)
            setAttribute(this, "value", value);
        else
            mh.setControlValue(this, sanitizeInputValue(value, type, mh.getAttribute(this, "multiple") !== null, this));
    }
    get defaultValue() { return mh.getAttribute(this, "value") || ""; }
    set defaultValue(value) { setAttribute(this, "value", String(value)); }
    get checked() { return mh.controlChecked(this); }
    set checked(value) {
        value = !!value;
        mh.setControlChecked(this, value);
        if (value && this.type === "radio" && this.name) {
            for (const other of radioGroup(this)) {
                if (other !== this)
                    mh.setControlChecked(other, false);
            }
        }
    }
    get defaultChecked() { return mh.getAttribute(this, "checked") !== null; }
    set defaultChecked(value) { if (value) setAttribute(this, "checked", ""); else removeAttribute(this, "checked"); }
    get type() {
        return formControlType(this, "input");
    }
    set type(value) { setAttribute(this, "type", String(value)); }
    get form() { return formOwner(this); }
    get valueAsNumber() { return numericValue(formControlType(this, "input"), this.value); }
    set valueAsNumber(value) {
        value = +value;
        if (value === Infinity || value === -Infinity) throw new TypeError("The number must be finite or NaN.");
        const type = formControlType(this, "input");
        if (!numericConstraints(type))
            throw domException("This input type does not support a numeric value.", "InvalidStateError");
        this.value = serializeInputNumber(type, value);
    }
    get files() {
        if (this.type !== "file")
            return null;
        let files = formWeakGet(controlFiles, this);
        if (!files) {
            files = new FileList(fileListKey, []);
            controlFiles.set(this, files);
        }
        return files;
    }
    set files(value) {
        if (value !== null && value !== undefined && !fileListState.has(value))
            throw new TypeError("The selected files must be a FileList.");
        if (this.type === "file" && value) {
            controlFiles.set(this, value);
            mh.formValidationChanged(this);
        }
    }
});
for (const [property, attribute, kind] of [["name"], ["placeholder"], ["autocomplete"], ["min"], ["max"], ["step"], ["pattern"], ["accept"], ["inputMode", "inputmode"], ["src", "src", "url"], ["alt"], ["disabled", "disabled", "boolean"], ["required", "required", "boolean"], ["readOnly", "readonly", "boolean"], ["multiple", "multiple", "boolean"], ["autofocus", "autofocus", "boolean"], ["maxLength", "maxlength", "number"], ["size", "size", "number"]])
    reflect(htmlClasses.HTMLInputElement.prototype, property, attribute, kind);
mixin(htmlClasses.HTMLInputElement.prototype, textSelection);
mixin(htmlClasses.HTMLInputElement.prototype, constraintValidation);
reflect(htmlClasses.HTMLInputElement.prototype, "formNoValidate", "formnovalidate", "boolean");
reflect(htmlClasses.HTMLInputElement.prototype, "minLength", "minlength", "number");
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
    get defaultValue() { return mh.getText(this); }
    set defaultValue(value) { this.textContent = value; }
    get form() { return formOwner(this); }
    get type() { return "textarea"; }
});
for (const [property, attribute, kind] of [["name"], ["placeholder"], ["disabled", "disabled", "boolean"], ["required", "required", "boolean"], ["readOnly", "readonly", "boolean"], ["rows", "rows", "number"], ["cols", "cols", "number"], ["maxLength", "maxlength", "number"]])
    reflect(htmlClasses.HTMLTextAreaElement.prototype, property, attribute, kind);
mixin(htmlClasses.HTMLTextAreaElement.prototype, textSelection);
mixin(htmlClasses.HTMLTextAreaElement.prototype, constraintValidation);
reflect(htmlClasses.HTMLTextAreaElement.prototype, "minLength", "minlength", "number");
reflect(htmlClasses.HTMLTextAreaElement.prototype, "dirName", "dirname");
defineElementClass("HTMLOptionElement", ["option"], (base) => class extends base {
    get value() {
        const value = mh.getAttribute(this, "value");
        return value === null ? mh.getText(this).trim().replace(/\s+/g, " ") : value;
    }
    set value(value) { setAttribute(this, "value", String(value)); }
    get text() { return mh.getText(this).trim().replace(/\s+/g, " "); }
    set text(value) { this.textContent = value; }
    get label() { return mh.getAttribute(this, "label") || this.text; }
    get selected() { return mh.controlChecked(this); }
    set selected(value) {
        const select = this.closest("select");
        if (value && select && !select.multiple) {
            for (const option of select.options)
                mh.setControlChecked(option, false);
        }
        mh.setControlChecked(this, !!value);
    }
    get defaultSelected() { return mh.getAttribute(this, "selected") !== null; }
    get index() {
        const select = this.closest("select");
        return select ? Array.prototype.indexOf.call(select.options, this) : 0;
    }
    get form() { return formOwner(this); }
});
reflect(htmlClasses.HTMLOptionElement.prototype, "disabled", "disabled", "boolean");
global.Option = function Option(text, value, defaultSelected, selected) {
    const option = document.createElement("option");
    if (text !== undefined)
        option.text = text;
    if (value !== undefined)
        option.value = value;
    if (defaultSelected)
        option.setAttribute("selected", "");
    if (selected)
        option.selected = true;
    return option;
};
defineElementClass("HTMLSelectElement", ["select"], (base) => class extends base {
    get options() {
        const list = nodeList(Array.from(this.querySelectorAll("option")));
        method(list, "add", (option, before) => this.add(option, before));
        return list;
    }
    get selectedOptions() { return this.options.filter((option) => option.selected); }
    get selectedIndex() {
        const options = this.options;
        for (let index = 0; index < options.length; ++index) {
            if (options[index].selected)
                return index;
        }
        return -1;
    }
    set selectedIndex(index) {
        const options = this.options;
        options.forEach((option, position) => mh.setControlChecked(option, position === Number(index)));
    }
    get value() {
        const option = this.options[this.selectedIndex];
        return option ? option.value : "";
    }
    set value(value) {
        value = String(value);
        let matched = false;
        for (const option of this.options) {
            const selected = !matched && option.value === value;
            mh.setControlChecked(option, selected);
            matched = matched || selected;
        }
    }
    get length() { return this.options.length; }
    get type() { return this.multiple ? "select-multiple" : "select-one"; }
    get form() { return formOwner(this); }
    add(option, before) { this.insertBefore(option, typeof before === "number" ? this.options[before] || null : before || null); }
    remove(index) {
        if (index === undefined)
            return childNodeMixin.remove.call(this);
        const option = this.options[index];
        if (option)
            removeNode(option);
    }
    item(index) { return this.options[index] || null; }
});
for (const [property, attribute, kind] of [["name"], ["disabled", "disabled", "boolean"], ["required", "required", "boolean"], ["multiple", "multiple", "boolean"], ["size", "size", "number"]])
    reflect(htmlClasses.HTMLSelectElement.prototype, property, attribute, kind);
mixin(htmlClasses.HTMLSelectElement.prototype, constraintValidation);
defineElementClass("HTMLButtonElement", ["button"], (base) => class extends base {
    get type() {
        return formControlType(this, "button");
    }
    set type(value) { setAttribute(this, "type", String(value)); }
    get form() { return formOwner(this); }
});
for (const [property, attribute, kind] of [["name"], ["value"], ["disabled", "disabled", "boolean"]])
    reflect(htmlClasses.HTMLButtonElement.prototype, property, attribute, kind);
mixin(htmlClasses.HTMLButtonElement.prototype, constraintValidation);
reflect(htmlClasses.HTMLButtonElement.prototype, "formNoValidate", "formnovalidate", "boolean");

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
const readNodeCollection = new WeakMap();
const indexedProperty = key => typeof key === "string" && collectionIndex(key);
const readCollection = (collection, key) => {
    const read = readNodeCollection.get(collection);
    if (!read) throw new TypeError("Invalid collection receiver.");
    return read(key);
};
const collectionItem = (collection, index) => readCollection(collection, index >>> 0) ?? null;
const collectionName = (element) => mh.isHtml(element) ? element.getAttribute("name") : null;
const namedElement = (elements, name) => name ? elements.find(element => element.id === name || collectionName(element) === name) ?? null : null;

class NodeList {
    constructor(key) {
        if (key !== nodeCollectionToken) throw new TypeError("Illegal constructor");
    }
    get length() { return readCollection(this, "length"); }
    item(index) {
        if (!arguments.length) throw new TypeError("An index is required.");
        return collectionItem(this, index);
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
    get length() { return readCollection(this, "length"); }
    item(index) {
        if (!arguments.length) throw new TypeError("An index is required.");
        return collectionItem(this, index);
    }
    namedItem(name) {
        if (!arguments.length) throw new TypeError("A name is required.");
        return namedElement(readCollection(this), `${name}`);
    }
}
Object.defineProperty(HTMLCollection.prototype, Symbol.iterator, { value: Array.prototype.values, writable: true, configurable: true });
Object.defineProperty(HTMLCollection.prototype, Symbol.toStringTag, { value: "HTMLCollection", configurable: true });

const nodeCollection = (read, named = false, lookup = key => read()[key]) => {
    const target = named ? new HTMLCollection(nodeCollectionToken) : new NodeList(nodeCollectionToken);
    const namedValue = (key) => named && typeof key === "string" && !(key in target) && !indexedProperty(key)
        ? namedElement(read(), key) ?? undefined : undefined;
    const descriptor = (key) => {
        const value = indexedProperty(key) ? lookup(Number(key)) : namedValue(key);
        return value === undefined ? undefined : { value, writable: false, enumerable: indexedProperty(key), configurable: true };
    };
    const result = new Proxy(target, {
        get(target, key, receiver) {
            if (indexedProperty(key))
                return lookup(Number(key));
            return key in target ? Reflect.get(target, key, receiver) : namedValue(key);
        },
        has(target, key) { return key in target || descriptor(key) !== undefined; },
        getOwnPropertyDescriptor(target, key) { return Reflect.getOwnPropertyDescriptor(target, key) || descriptor(key); },
        set(target, key, value, receiver) {
            return !indexedProperty(key) && !namedValue(key) && Reflect.set(target, key, value, receiver);
        },
        defineProperty(target, key, value) {
            if (indexedProperty(key) || namedValue(key)) return false;
            return Reflect.defineProperty(target, key, value);
        },
        deleteProperty(target, key) { return descriptor(key) === undefined && Reflect.deleteProperty(target, key); },
        ownKeys(target) {
            const elements = read();
            const keys = elements.map((_, index) => String(index));
            if (named) {
                const seen = new Set();
                for (const element of elements) {
                    for (const key of [element.id, collectionName(element)]) {
                        if (key && !indexedProperty(key) && !(key in target) && !seen.has(key)) {
                            seen.add(key);
                            keys.push(key);
                        }
                    }
                }
            }
            return keys.concat(Reflect.ownKeys(target));
        },
        preventExtensions() { return false; }
    });
    readNodeCollection.set(result, key => key === undefined ? read() : lookup(key));
    return result;
};
const sameNodeCollection = (root, key, read, named = false) => {
    const data = state(root);
    return data[key] || (data[key] = nodeCollection(read, named));
};
const allDescendantElements = (root) => mh.queryAll(root, "*");
const asciiLower = value => value.replace(/[A-Z]/g, letter => letter.toLowerCase());
const descendantCollection = read => nodeCollection(read, true, read);

const namedControls = (elements, name) => name ? elements.filter(element => element.id === name || element.getAttribute("name") === name) : [];
const radioList = (read, name) => collectionProxy(new RadioNodeList(collectionToken), () => namedControls(read(), name));
class RadioNodeList {
    constructor(token) {
        if (token !== collectionToken) throw new TypeError("Illegal constructor.");
    }
    get length() { return collectionReader(this)().length; }
    item(index) { return collectionReader(this)()[index >>> 0] ?? null; }
    [Symbol.iterator]() { return collectionReader(this)().values(); }
    get value() { return collectionReader(this)().find(element => element.type === "radio" && element.checked)?.value ?? ""; }
    set value(value) {
        const radio = collectionReader(this)().find(element => element.type === "radio" && element.value === `${value}`);
        if (radio) radio.checked = true;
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
defineElementClass("HTMLFieldSetElement", ["fieldset"], (base) => class extends base {
    get form() { return formOwner(this); }
    get type() { return "fieldset"; }
    get elements() {
        const data = state(this);
        return data.formElements || (data.formElements = formControls(() => mh.queryAll(this, listedFormElements)));
    }
});
reflect(htmlClasses.HTMLFieldSetElement.prototype, "disabled", "disabled", "boolean");
reflect(htmlClasses.HTMLFieldSetElement.prototype, "name");
mixin(htmlClasses.HTMLFieldSetElement.prototype, constraintValidation);

const encodeForm = (pairs) => pairs.map(([name, value]) => encodeURIComponent(name).replace(/%20/g, "+") + "=" + encodeURIComponent(value).replace(/%20/g, "+")).join("&");
defineElementClass("HTMLFormElement", ["form"], (base) => class extends base {
    get elements() {
        const data = state(this);
        return data.formElements || (data.formElements = formControls(() => ownedFormControls(this)
            .filter(element => !(element.localName === "input" && element.type === "image"))));
    }
    get length() { return this.elements.length; }
    submit() { submitForm(this, null); }
    requestSubmit(submitter = null) {
        validateSubmitter(this, submitter);
        const data = state(this);
        if (!this.isConnected || this.ownerDocument !== document || !mh.allowsForms() || data.submittingFromEvent)
            return;
        data.submittingFromEvent = true;
        try {
            if (!this.noValidate && !submitter?.formNoValidate && !validateControls(ownedFormControls(this), true, this))
                return;
            const event = new SubmitEvent("submit", { bubbles: true, cancelable: true, submitter });
            trustEvent(event);
            if (!dispatch(this, event))
                return;
        } finally {
            data.submittingFromEvent = false;
        }
        submitForm(this, submitter);
    }
    reset() {
        if (!dispatch(this, new Event("reset", { bubbles: true, cancelable: true })))
            return;
        for (const element of this.elements) {
            if (element.localName === "input" && element.type === "file")
                element.value = "";
            mh.resetControl(element);
            if (element.localName === "select") {
                for (const option of element.options)
                    mh.resetControl(option);
            }
        }
    }
    checkValidity() { return validateControls(ownedFormControls(this), false, this); }
    reportValidity() { return validateControls(ownedFormControls(this), true, this); }
});
for (const [property, attribute, kind] of [["name"], ["method"], ["enctype"], ["target"], ["acceptCharset", "accept-charset"], ["action", "action", "url"], ["noValidate", "novalidate", "boolean"], ["autocomplete"]])
    reflect(htmlClasses.HTMLFormElement.prototype, property, attribute, kind);

const formPairs = (form, submitter) => {
    const pairs = [];
    for (const element of ownedFormControls(form)) {
        const name = mh.getAttribute(element, "name");
        if (mh.controlDisabled(element) || element.closest("datalist"))
            continue;
        const tag = element.localName;
        if (tag === "input" && element.type === "image") {
            if (element === submitter) {
                const prefix = name ? name + "." : "";
                pairs.push([prefix + "x", "0"], [prefix + "y", "0"]);
            }
            continue;
        }
        if (!name)
            continue;
        if (tag === "button" || (tag === "input" && /^(submit|image|button|reset)$/.test(element.type))) {
            if (element === submitter && element.type !== "reset" && element.type !== "button")
                pairs.push([name, element.value]);
            continue;
        }
        if (tag === "input" && (element.type === "checkbox" || element.type === "radio")) {
            if (element.checked)
                pairs.push([name, element.value]);
            continue;
        }
        if (tag === "input" && element.type === "file") {
            const files = element.files;
            if (files.length) {
                for (const file of files)
                    pairs.push([name, file]);
            } else {
                pairs.push([name, new File([], "", { type: "application/octet-stream" })]);
            }
            continue;
        }
        if (tag === "select") {
            for (const option of element.options) {
                if (option.selected && !mh.controlDisabled(option))
                    pairs.push([name, option.value]);
            }
            continue;
        }
        if (tag === "input" || tag === "textarea")
            pairs.push([name, element.value]);
    }
    return pairs;
};
const submitForm = (form, submitter) => {
    if (!form.isConnected || form.ownerDocument !== document || !mh.allowsForms() || constructingForms.has(form))
        return;
    const pairs = new FormData(form, submitter)._list;
    const action = (submitter && mh.getAttribute(submitter, "formaction")) || mh.getAttribute(form, "action") || location.href;
    const methodName = ((submitter && mh.getAttribute(submitter, "formmethod")) || mh.getAttribute(form, "method") || "get").toLowerCase();
    if (methodName === "dialog") {
        const dialog = form.closest("dialog");
        if (dialog)
            dialog.close(submitter ? submitter.value : undefined);
        return;
    }
    const target = new URL(action, document.baseURI);
    if (target.protocol === "javascript:")
        return;
    const textPairs = () => pairs.map(([name, value]) => [name, fileState.has(value) ? value.name : value]);
    if (methodName !== "post") {
        target.search = encodeForm(textPairs());
        mh.navigate(target.href, false);
        return;
    }
    const enctype = ((submitter && mh.getAttribute(submitter, "formenctype")) || mh.getAttribute(form, "enctype") || "").toLowerCase();
    if (enctype === "multipart/form-data") {
        const encoded = encodeMultipart(pairs);
        mh.submit(target.href, encoded.body, encoded.type);
    } else if (enctype === "text/plain") {
        mh.submit(target.href, textPairs().map(([name, value]) => name + "=" + value + "\r\n").join(""), "text/plain");
    } else {
        mh.submit(target.href, encodeForm(textPairs()), "application/x-www-form-urlencoded");
    }
};

defineElementClass("HTMLScriptElement", ["script"], (base) => class extends base {
    static supports(type) { return ["classic", "module", "importmap"].includes(String(type)); }
    get text() { return mh.getText(this); }
    set text(value) { this.textContent = value; }
});
for (const [property, attribute, kind] of [["src", "src", "url"], ["type"], ["charset"], ["crossOrigin", "crossorigin"], ["integrity"], ["referrerPolicy", "referrerpolicy"], ["async", "async", "boolean"], ["defer", "defer", "boolean"], ["noModule", "nomodule", "boolean"]])
    reflect(htmlClasses.HTMLScriptElement.prototype, property, attribute, kind);
const cssomKey = Symbol();
const pendingStyleSheets = new Set();
const stylesheetLists = new WeakMap();
const activeStylesheetLists = new Map();
const adoptedSheetCounts = new WeakMap();
let adoptedSheetsDirty = false;
let stylesheetSequence = 0;
let styleFlushScheduled = false;
const scheduleStyleFlush = () => {
    if (!styleFlushScheduled) {
        styleFlushScheduled = true;
        Promise.resolve().then(flushStyleSheets);
    }
};
const adoptionChanged = () => {
    adoptedSheetsDirty = true;
    scheduleStyleFlush();
};
const flushStyleSheets = () => {
    styleFlushScheduled = false;
    for (const sheet of pendingStyleSheets) {
        pendingStyleSheets.delete(sheet);
        sheet._flush();
    }
    if (adoptedSheetsDirty) {
        adoptedSheetsDirty = false;
        const entries = [];
        for (const [root, sheets] of activeStylesheetLists) {
            for (const sheet of sheets) {
                if (!sheet.disabled)
                    entries.push([sheet._id, sheet._source, root]);
            }
        }
        mh.adoptStyleSheets(entries);
    }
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
    constructor(rule) { super(null); this._rule = rule; }
    _read() { return parseDeclarations(this._rule._text.slice(this._rule._text.indexOf("{") + 1, this._rule._text.lastIndexOf("}"))); }
    _write(list) {
        const rule = this._rule;
        const declarations = list.map((entry) => entry.name + ": " + entry.value + (entry.priority ? " !important" : "") + ";").join(" ");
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
    get style() { return this._style || (this._style = styleProxy(new RuleStyleDeclaration(this))); }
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
    get style() { return this._style ??= styleProxy(new RuleStyleDeclaration(this)); }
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
            adoptedSheetsDirty = true;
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
const stylesheetList = (owner) => {
    let list = stylesheetLists.get(owner);
    if (list)
        return list;
    const target = [];
    const root = owner instanceof ShadowRoot ? owner : null;
    const changed = () => {
        if ((owner.ownerDocument || owner) !== document)
            return;
        if (target.length)
            activeStylesheetLists.set(root, target);
        else
            activeStylesheetLists.delete(root);
        adoptionChanged();
    };
    const proxy = new Proxy(target, {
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
    list = { target, proxy, changed };
    stylesheetLists.set(owner, list);
    return list;
};
const setAdoptedStyleSheets = (owner, value) => {
    const next = Array.from(value, validateAdoptedSheet);
    const { target, changed } = stylesheetList(owner);
    for (const sheet of target)
        trackAdopted(sheet, -1);
    target.length = 0;
    for (const sheet of next) {
        target.push(sheet);
        trackAdopted(sheet, 1);
    }
    changed();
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
for (const name of ["rect", "elementFromPoint", "elementsFromPoint", "elementMetric", "computedStyle", "setText", "setInnerHtml", "insert", "remove"]) {
    const operation = mh[name];
    mh[name] = (...arguments_) => { flushStyleSheets(); return operation(...arguments_); };
}
defineElementClass("HTMLLinkElement", ["link"], (base) => class extends base {
    get relList() {
        const data = state(this);
        return data.relList || (data.relList = new DOMTokenList(this, "rel"));
    }
    get sheet() { return elementSheet(this); }
});
for (const [property, attribute, kind] of [["href", "href", "url"], ["rel"], ["type"], ["media"], ["as"], ["crossOrigin", "crossorigin"], ["integrity"], ["disabled", "disabled", "boolean"]])
    reflect(htmlClasses.HTMLLinkElement.prototype, property, attribute, kind);
defineElementClass("HTMLStyleElement", ["style"], (base) => class extends base {
    get sheet() { return elementSheet(this); }
});
reflect(htmlClasses.HTMLStyleElement.prototype, "media");
reflect(htmlClasses.HTMLStyleElement.prototype, "type");
reflect(htmlClasses.HTMLStyleElement.prototype, "disabled", "disabled", "boolean");
defineElementClass("HTMLMetaElement", ["meta"]);
for (const property of ["name", "content", "charset"])
    reflect(htmlClasses.HTMLMetaElement.prototype, property);
reflect(htmlClasses.HTMLMetaElement.prototype, "httpEquiv", "http-equiv");
const iframeWindow = id => mh.windowProxy(id);
const frameSecurityError = () => domException("Access to this window is restricted by its origin.", "SecurityError");
defineElementClass("HTMLIFrameElement", ["iframe"], (base) => class extends base {
    get sandbox() {
        const data = state(this);
        return data.sandbox || (data.sandbox = new DOMTokenList(this, "sandbox"));
    }
    set sandbox(value) { this.setAttribute("sandbox", value); }
    get contentWindow() {
        const id = mh.frameId(this);
        return id ? iframeWindow(id) : null;
    }
    get contentDocument() {
        const id = mh.frameId(this);
        return id ? mh.frameDocument(id) ?? null : null;
    }
});
for (const [property, attribute, kind] of [["src", "src", "url"], ["name"], ["width"], ["height"], ["allow"], ["loading"], ["srcdoc"], ["referrerPolicy", "referrerpolicy"]])
    reflect(htmlClasses.HTMLIFrameElement.prototype, property, attribute, kind);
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
for (const [property, attribute, kind] of [["name"], ["scrolling"], ["src", "src", "url"], ["frameBorder", "frameborder"], ["longDesc", "longdesc", "url"], ["noResize", "noresize", "boolean"], ["marginHeight", "marginheight"], ["marginWidth", "marginwidth"]])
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
    get control() {
        const target = mh.getAttribute(this, "for");
        return target ? this.ownerDocument.getElementById(target) : this.querySelector("input, select, textarea, button");
    }
    get form() { return formOwner(this); }
});
reflect(htmlClasses.HTMLLabelElement.prototype, "htmlFor", "for");
const mediaElements = new WeakMap();
let attachMediaSource, detachMediaSource;
const isMediaSourceUrl = source => /^blob:.*\/matterhorn-mse-/.test(source || "");
const mediaElementState = element => {
    let state = mediaElements.get(element);
    if (!state) {
        state = { source: "", url: "", paused: true, ready: 0, network: 0, time: 0,
            duration: NaN, width: 0, height: 0, ended: false, volume: 1, rate: 1, defaultRate: 1,
            seeking: false, pending: [], timer: 0, error: null };
        mediaElements.set(element, state);
    }
    return state;
};
const mediaDispatch = (element, type) => dispatch(element, new Event(type));
const mediaReject = (state, name, detail) => {
    for (const operation of state.pending.splice(0))
        operation.reject(domException(detail, name));
};
const mediaStop = (element, state) => {
    if (state.timer) clearTimeout(state.timer);
    state.timer = 0;
    mh.media(element, 6);
};
const mediaPoll = element => {
    const state = mediaElementState(element);
    state.timer = 0;
    const generation = state.generation;
    const native = mh.media(element, 0);
    if (!native) return;
    const [status, time, duration, width, height, playing, ended] = native;
    if (status >= 2) {
        state.network = status === 2 ? 3 : 1;
        state.paused = true;
        const code = status === 3 ? 2 : status === 4 ? 3 : 4;
        state.error = { code, message: "Unable to decode or load the media resource." };
        mediaStop(element, state);
        mediaReject(state, "NotSupportedError", state.error.message);
        mediaDispatch(element, "error");
        return;
    }
    if (status === 1) {
        if (!ended)
            state.ended = false;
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
        if (!state.ready) {
            state.ready = 1;
            state.network = 1;
            mediaDispatch(element, "loadedmetadata");
            if (state.generation !== generation) return;
            state.ready = 2;
            mediaDispatch(element, "loadeddata");
            if (state.generation !== generation) return;
            state.ready = 3;
            mediaDispatch(element, "canplay");
            if (state.generation !== generation) return;
            state.ready = 4;
            mediaDispatch(element, "canplaythrough");
            if (state.generation !== generation) return;
        }
        if (state.seeking) {
            state.seeking = false;
            mediaDispatch(element, "seeked");
            if (state.generation !== generation) return;
        }
        if (!state.paused && playing && !state.playing) {
            state.playing = true;
            mediaDispatch(element, "playing");
            for (const operation of state.pending.splice(0))
                operation.resolve();
        }
        if (time !== state.time) {
            state.time = time;
            if (state.lastUpdate === undefined || Math.abs(time - state.lastUpdate) >= .2) {
                state.lastUpdate = time;
                mediaDispatch(element, "timeupdate");
            }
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
        state.timer = setTimeout(() => mediaPoll(element), state.paused ? 60 : 16);
};
const mediaSchedule = (element, state) => {
    if (!state.timer)
        state.timer = setTimeout(() => mediaPoll(element), 0);
};
const mediaLoad = (element, force) => {
    const state = mediaElementState(element);
    const direct = element.getAttribute("src");
    const source = state.objectSource ?? (direct === null ? Array.from(element.children).find(child => child.localName === "source"
        && child.getAttribute("src") && (!child.type || element.canPlayType(child.type)))?.getAttribute("src") || "" : direct);
    if (!force && state.source === source) return state;
    state.generation = (state.generation || 0) + 1;
    mediaStop(element, state);
    detachMediaSource?.(element);
    mediaReject(state, "AbortError", "The media source changed.");
    Object.assign(state, { source, url: "", paused: true, playing: false, seeking: false, ready: 0, network: 0,
        time: 0, duration: NaN, width: 0, height: 0, ended: false, posterPoll: 0, error: null, lastUpdate: undefined });
    if (!source) return state;
    const mse = isMediaSourceUrl(source);
    const attach = mse && attachMediaSource?.(element, source, state.objectSource != null);
    if (!mse || attach)
        state.url = mh.media(element, 1, source) || "";
    if (attach && state.url)
        attach();
    if (state.url) {
        state.network = 2;
        mh.media(element, 5, +element.muted, state.volume);
        if (state.rate !== 1) mh.media(element, 8, state.rate);
        mediaSchedule(element, state);
        setTimeout(() => mediaDispatch(element, "loadstart"), 0);
    } else {
        state.network = 3;
        state.error = { code: 4, message: "The media source is unsupported." };
        setTimeout(() => mediaDispatch(element, "error"), 0);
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
        state.time = Math.max(0, time);
        state.ended = false;
        state.seeking = true;
        state.posterPoll = 0;
        mh.media(this, 4, state.time);
        mediaDispatch(this, "seeking");
        mediaSchedule(this, state);
    }
    get duration() { return mediaElementState(this).duration; }
    get readyState() { return mediaElementState(this).ready; }
    get networkState() { return mediaElementState(this).network; }
    get error() { return mediaElementState(this).error; }
    get playbackRate() { return mediaElementState(this).rate; }
    set playbackRate(value) {
        const r = Number(value);
        if (!Number.isFinite(r) || r <= 0 || r > 16)
            throw domException("Unsupported playbackRate.", "NotSupportedError");
        const state = mediaElementState(this);
        if (state.rate !== r) {
            state.rate = r;
            if (state.url) mh.media(this, 8, r);
            mediaDispatch(this, "ratechange");
        }
    }
    get defaultPlaybackRate() { return mediaElementState(this).defaultRate; }
    set defaultPlaybackRate(value) {
        const r = Number(value);
        if (!Number.isFinite(r)) throw new TypeError("Expected finite defaultPlaybackRate.");
        mediaElementState(this).defaultRate = r;
    }
    get volume() { return mediaElementState(this).volume; }
    set volume(value) {
        const volume = Number(value);
        if (!Number.isFinite(volume) || volume < 0 || volume > 1)
            throw domException("Volume is outside the interval [0, 1].", "IndexSizeError");
        const state = mediaElementState(this);
        state.volume = volume;
        mh.media(this, 5, +this.muted, volume);
        mediaDispatch(this, "volumechange");
    }
    play() {
        const state = mediaLoad(this, false);
        if (!state.url) return Promise.reject(domException("The media source is unsupported.", "NotSupportedError"));
        if (state.playing) return Promise.resolve();
        if (state.ended) mh.media(this, 4, 0);
        state.ended = false;
        if (state.paused) {
            state.paused = false;
            mh.media(this, 2);
            setTimeout(() => mediaDispatch(this, "play"), 0);
        }
        mediaSchedule(this, state);
        if (state.ready >= 3) {
            state.playing = true;
            setTimeout(() => mediaDispatch(this, "playing"), 0);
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
        setTimeout(() => mediaDispatch(this, "pause"), 0);
    }
    load() { mediaLoad(this, true); }
    canPlayType(type) {
        if (!mh.mediaAvailable()) return "";
        const [mime, ...parameters] = String(type).toLowerCase().split(";");
        const trimmedMime = mime.trim();
        if (!["audio/mpeg", "audio/mp3", "audio/aac", "audio/mp4", "audio/webm", "audio/ogg", "audio/wav", "audio/x-wav",
            "video/mp4", "video/webm", "video/3gpp", "video/quicktime", "application/vnd.apple.mpegurl", "application/x-mpegurl"].includes(trimmedMime))
            return "";
        const codecs = parameters.join(";").match(/(?:^|[;\s])codecs\s*=\s*["']?([^"';]+)/);
        if (codecs && !codecs[1].split(",").every(codec => /^(?:avc1|avc3|hev1|hvc1|vp8|vp9|vp09|av01|mp4a|opus|vorbis|flac|aac|mp3)(?:\.[0-9a-z.\-]+)*$/i.test(codec.trim())))
            return "";
        return codecs ? "probably" : "maybe";
    }
});
for (const [k, v] of [["NETWORK_EMPTY", 0], ["NETWORK_IDLE", 1], ["NETWORK_LOADING", 2], ["NETWORK_NO_SOURCE", 3],
    ["HAVE_NOTHING", 0], ["HAVE_METADATA", 1], ["HAVE_CURRENT_DATA", 2], ["HAVE_FUTURE_DATA", 3], ["HAVE_ENOUGH_DATA", 4]]) {
    Object.defineProperty(htmlClasses.HTMLMediaElement, k, { value: v, enumerable: true });
    Object.defineProperty(htmlClasses.HTMLMediaElement.prototype, k, { value: v, enumerable: true });
}
for (const [property, attribute, kind] of [["src", "src", "url"], ["autoplay", "autoplay", "boolean"], ["loop", "loop", "boolean"],
    ["muted", "muted", "boolean"], ["defaultMuted", "muted", "boolean"], ["controls", "controls", "boolean"],
    ["playsInline", "playsinline", "boolean"], ["crossOrigin", "crossorigin"], ["preload"], ["poster", "poster", "url"]])
    reflect(htmlClasses.HTMLMediaElement.prototype, property, attribute, kind);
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
const mediaInitialize = element => {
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
    if (!mh.mediaAvailable()) return;
    mediaVisit(document, mediaInitialize);
    new MutationObserver(records => {
        for (const record of records) {
            const element = record.target.closest?.("audio, video");
            if (element) {
                if (record.attributeName === "muted") {
                    const state = mediaElements.get(element);
                    if (state?.url) mh.media(element, 5, +element.muted, state.volume);
                }
                mediaInitialize(element);
            }
            for (const node of record.addedNodes) mediaVisit(node, mediaInitialize);
            for (const node of record.removedNodes) mediaVisit(node, removed => {
                const state = mediaElements.get(removed);
                if (removed.isConnected || !state?.url) return;
                mediaStop(removed, state);
                detachMediaSource?.(removed);
                mediaReject(state, "AbortError", "The media element was removed.");
                state.source = state.url = "";
                state.paused = true;
                state.playing = false;
            });
        }
    }).observe(document, { childList: true, subtree: true, attributeFilter: ["src", "type", "muted", "autoplay", "preload"] });
};
defineElementClass("HTMLSourceElement", ["source"]);
for (const [property, attribute, kind] of [["src", "src", "url"], ["srcset"], ["sizes"], ["type"], ["media"]])
    reflect(htmlClasses.HTMLSourceElement.prototype, property, attribute, kind);
)js"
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
const spanReflection = (prototype, property, attribute, minimum, maximum) => {
    Object.defineProperty(prototype, property, {
        enumerable: true, configurable: true,
        get() {
            const value = this.getAttribute(attribute);
            const match = value && /^[\t\n\f\r ]*\+?([0-9]+)/.exec(value);
            if (!match) return 1;
            const number = Number(match[1]);
            return number < minimum ? 1 : Math.min(number, maximum);
        },
        set(value) {
            const count = value >>> 0;
            this.setAttribute(attribute, String(Math.min(maximum, Math.max(minimum, count))));
        }
    });
};
spanReflection(htmlClasses.HTMLTableCellElement.prototype, "colSpan", "colspan", 1, 1000);
spanReflection(htmlClasses.HTMLTableCellElement.prototype, "rowSpan", "rowspan", 0, 65534);
defineElementClass("HTMLDetailsElement", ["details"]);
reflect(htmlClasses.HTMLDetailsElement.prototype, "open", "open", "boolean");
const modalDialogs = [];
const flatParent = (node) => mh.assignedSlot(node) || mh.parent(node) || mh.shadowHost(node);
const dialogInert = (node) => {
    const modal = modalDialogs[modalDialogs.length - 1];
    for (let current = node; current; current = flatParent(current)) {
        if (current.nodeType === 1 && current.hasAttribute("inert"))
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
    mh.setModal(dialog, false);
    delete state(dialog).dialogPrevious;
};
const dialogFocusable = (element) => element.isConnected && !dialogInert(element) && !mh.controlDisabled(element) &&
    element.getClientRects().length && mh.computedStyle(element, "visibility") !== "hidden" &&
    (element.hasAttribute("tabindex") || /^(button|select|textarea)$/.test(element.localName) ||
    element.localName === "input" && element.type !== "hidden" || element.localName === "a" && element.hasAttribute("href"));
const dialogCandidates = (dialog) => Array.from(shadowIncludingElements(dialog)).filter(element => element !== dialog && dialogFocusable(element));
const focusDialog = (dialog) => {
    const candidates = dialogCandidates(dialog);
    const target = dialog.hasAttribute("autofocus") ? dialog : candidates.find(element => element.hasAttribute("autofocus")) || candidates[0] || dialog;
    target.focus();
};
const openDialog = (dialog, modal) => {
    if (dialog.open) {
        if (modalDialogs.includes(dialog) !== modal)
            throw domException("Dialog is already open in a different mode.", "InvalidStateError");
        return;
    }
    if (modal && !dialog.isConnected)
        throw domException("Dialog is not connected.", "InvalidStateError");
    state(dialog).dialogPrevious = activeElement;
    dialog.setAttribute("open", "");
    if (modal) {
        modalDialogs.push(dialog);
        mh.setModal(dialog, true);
    }
    focusDialog(dialog);
};
defineElementClass("HTMLDialogElement", ["dialog"], (base) => class extends base {
    get returnValue() { return state(this).dialogReturnValue ?? ""; }
    set returnValue(value) { state(this).dialogReturnValue = String(value); }
    show() { openDialog(this, false); }
    showModal() { openDialog(this, true); }
    close(value) {
        if (!this.open)
            return;
        if (value !== undefined)
            this.returnValue = value;
        const previous = state(this).dialogPrevious;
        const wasModal = modalDialogs.includes(this);
        const top = modalDialogs[modalDialogs.length - 1] === this;
        this.removeAttribute("open");
        if ((!wasModal || top) && previous && previous.isConnected && !dialogInert(previous))
            previous.focus();
        else if (top && modalDialogs.length)
            focusDialog(modalDialogs[modalDialogs.length - 1]);
        else if (activeElement && this.contains(activeElement))
            activeElement.blur();
        delete state(this).dialogPrevious;
        setTimeout(() => dispatch(this, new Event("close")), 0);
    }
    requestClose(value) {
        if (this.open && dispatch(this, new Event("cancel", { cancelable: true })))
            this.close(value);
    }
});
reflect(htmlClasses.HTMLDialogElement.prototype, "open", "open", "boolean");
for (const [name, tags] of [["HTMLHtmlElement", ["html"]], ["HTMLHeadElement", ["head"]], ["HTMLTitleElement", ["title"]], ["HTMLBaseElement", ["base"]], ["HTMLDivElement", ["div"]], ["HTMLSpanElement", ["span"]], ["HTMLParagraphElement", ["p"]], ["HTMLHeadingElement", ["h1", "h2", "h3", "h4", "h5", "h6"]], ["HTMLUListElement", ["ul"]], ["HTMLOListElement", ["ol"]], ["HTMLLIElement", ["li"]], ["HTMLDListElement", ["dl"]], ["HTMLPreElement", ["pre", "listing", "xmp"]], ["HTMLQuoteElement", ["blockquote", "q"]], ["HTMLHRElement", ["hr"]], ["HTMLBRElement", ["br"]], ["HTMLPictureElement", ["picture"]], ["HTMLLegendElement", ["legend"]], ["HTMLOutputElement", ["output"]], ["HTMLProgressElement", ["progress"]], ["HTMLMeterElement", ["meter"]], ["HTMLDataListElement", ["datalist"]], ["HTMLOptGroupElement", ["optgroup"]], ["HTMLTimeElement", ["time"]], ["HTMLDataElement", ["data"]], ["HTMLEmbedElement", ["embed"]], ["HTMLObjectElement", ["object"]], ["HTMLMapElement", ["map"]], ["HTMLModElement", ["ins", "del"]], ["HTMLTableCaptionElement", ["caption"]], ["HTMLTableColElement", ["col", "colgroup"]], ["HTMLMenuElement", ["menu"]], ["HTMLUnknownElement", []]]) {
    if (!htmlClasses[name])
        defineElementClass(name, tags);
}
spanReflection(htmlClasses.HTMLTableColElement.prototype, "span", "span", 1, 1000);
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
global.HTMLElement = HTMLElement;
global.SVGElement = SVGElement;
global.SVGSVGElement = class SVGSVGElement extends SVGElement {};
global.SVGGraphicsElement = class SVGGraphicsElement extends SVGElement {};

const knownHtmlTags = new Set(["a", "abbr", "address", "area", "article", "aside", "audio", "b", "base", "bdi", "bdo", "blockquote", "body", "br", "button", "canvas", "caption", "cite", "code", "col", "colgroup", "data", "datalist", "dd", "del", "details", "dfn", "dialog", "div", "dl", "dt", "em", "embed", "fieldset", "figcaption", "figure", "footer", "form", "h1", "h2", "h3", "h4", "h5", "h6", "head", "header", "hgroup", "hr", "html", "i", "iframe", "img", "input", "ins", "kbd", "label", "legend", "li", "link", "main", "map", "mark", "menu", "meta", "meter", "nav", "noscript", "object", "ol", "optgroup", "option", "output", "p", "picture", "pre", "progress", "q", "rp", "rt", "ruby", "s", "samp", "script", "search", "section", "select", "slot", "small", "source", "span", "strong", "style", "sub", "summary", "sup", "table", "tbody", "td", "template", "textarea", "tfoot", "th", "thead", "time", "title", "tr", "track", "u", "ul", "var", "video", "wbr", "center", "font", "nobr", "marquee", "tt", "big", "strike", "listing", "xmp"]);

class Document extends Node {
    constructor() {
        const node = mh.createXmlDocument();
        Object.setPrototypeOf(node, new.target.prototype);
        state(node).documentType = "application/xml";
        state(node).documentURL = "about:blank";
        return node;
    }
    get documentElement() { return elementChildren(this)[0] || null; }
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
            try { return new URL(base.getAttribute("href"), this.URL).href; } catch (_) {}
        }
        return this.URL;
    }
    get location() { return this === document ? location : null; }
    set location(value) { if (this === document) location.href = value; }
    get cookie() { return this === document ? mh.cookie() : ""; }
    set cookie(value) { if (this === document) mh.setCookie(String(value)); }
    get domain() { return this === document && !mh.opaqueOrigin() ? location.hostname : ""; }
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
    get defaultView() { return this === document ? homeWindow : null; }
    get activeElement() { return this === document ? (activeElement && activeElement.isConnected ? retarget(activeElement, this) : this.body) : null; }
    get visibilityState() { return this === document && mh.documentVisible() ? "visible" : "hidden"; }
    get hidden() { return this === document ? !mh.documentVisible() : true; }
    get doctype() { return children(this).find((node) => mh.nodeType(node) === 10) || null; }
    get scrollingElement() { return this.documentElement; }
    getSelection() { return documentSelection(this); }
    get forms() { return sameNodeCollection(this, "forms", () => mh.queryAll(this, "form"), true); }
    get images() { return sameNodeCollection(this, "images", () => mh.queryAll(this, "img"), true); }
    get links() { return sameNodeCollection(this, "links", () => mh.queryAll(this, "a[href], area[href]"), true); }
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
    get adoptedStyleSheets() { return stylesheetList(this).proxy; }
    set adoptedStyleSheets(value) { setAdoptedStyleSheets(this, value); }
    createElement(name, options) {
        name = String(name);
        if (!/^[a-zA-Z][^\s"'>\/=]*$/.test(name))
            throw domException("The tag name provided ('" + name + "') is not a valid name.", "InvalidCharacterError");
        if (!(this instanceof XMLDocument)) name = name.toLowerCase();
        const customName = options && options.is !== undefined ? String(options.is) : name;
        const cls = customElementRegistry.get(customName);
        const definition = cls && customElementDefinitions.get(cls);
        if (this === document && definition && definition.localName === name) {
            const element = constructCustomElement(mh.createElement(name, this), definition);
            if (customName !== name)
                setAttribute(element, "is", customName);
            return element;
        }
        const element = mh.createElement(name, this);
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
        if (!(this instanceof XMLDocument) && namespace === "http://www.w3.org/1999/xhtml" && !prefix && localName === localName.toLowerCase())
            return this.createElement(localName, options);
        return mh.createElementNS(localName, namespace, prefix, this);
    }
    createAttribute(name) {
        if (!arguments.length) throw new TypeError("An attribute name is required.");
        const qualified = asciiLower(`${name}`);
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
        const name = String(type).toLowerCase();
        const event = name.indexOf("mouse") === 0 ? new MouseEvent("") : name.indexOf("custom") === 0 ? new CustomEvent("") : name.indexOf("keyboard") === 0 ? new KeyboardEvent("") : new Event("");
        uninitializedEvents.add(event);
        return event;
    }
    createRange() { return initializeRange(new Range(), this); }
    createTreeWalker(root, whatToShow, filter) { return new TreeWalker(root, whatToShow === undefined ? 0xFFFFFFFF : whatToShow, filter || null); }
    createNodeIterator(root, whatToShow, filter) { return new TreeWalker(root, whatToShow === undefined ? 0xFFFFFFFF : whatToShow, filter || null); }
    getElementById(id) { return mh.byId(String(id), this); }
    getElementsByName(name) {
        if (!arguments.length) throw new TypeError("A name is required.");
        const expected = `${name}`;
        return nodeCollection(() => allDescendantElements(this).filter(element => collectionName(element) === expected));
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
    elementFromPoint(x, y) {
        if (arguments.length < 2)
            throw new TypeError("Two coordinates are required.");
        return this === document ? retarget(mh.elementFromPoint(Number(x), Number(y)), this) : null;
    }
    elementsFromPoint(x, y) {
        if (arguments.length < 2)
            throw new TypeError("Two coordinates are required.");
        if (this !== document)
            return [];
        const result = [];
        for (const element of mh.elementsFromPoint(Number(x), Number(y))) {
            const target = retarget(element, this);
            if (!result.includes(target))
                result.push(target);
        }
        return result;
    }
    importNode(node, deep) {
        if (!(node instanceof Node)) throw new TypeError("A Node is required.");
        if (node.nodeType === 9 || node instanceof ShadowRoot) throw domException("Cannot import this node.", "NotSupportedError");
        const copy = mh.clone(node, !!deep, this);
        connected(copy, true);
        return copy;
    }
    adoptNode(node) {
        if (!(node instanceof Node)) throw new TypeError("A Node is required.");
        if (node.nodeType === 9 || node instanceof ShadowRoot) throw domException("Cannot adopt this node.", "NotSupportedError");
        if (node instanceof Attr && node.ownerElement)
            node.ownerElement.removeAttributeNode(node);
        else
            removeNode(node);
        return mh.adoptNode(this, node);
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
    close() { mh.closeMarkup(this); }
    write(...parts) {
        documentWrite(this, parts.join(""));
    }
    writeln(...parts) { this.write(parts.join("") + "\n"); }
    execCommand(command) { return this === document && `${command}`.toLowerCase() === "copy" && copySelection(); }
    queryCommandSupported(command) { return `${command}`.toLowerCase() === "copy"; }
    queryCommandEnabled(command) { return this === document && `${command}`.toLowerCase() === "copy" && selectedText() !== ""; }
}
mixin(Document.prototype, parentNodeMixin);
installHandlers(Document.prototype);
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
        return mh.createDocumentType(`${name}`, `${publicId}`, `${systemId}`, owner);
    }
    createDocument(namespace, qualifiedName, doctype = null) {
        if (!domImplementationDocuments.has(this) || arguments.length < 2 || (doctype !== null && !(doctype instanceof DocumentType)))
            throw new TypeError("A namespace and qualified name are required.");
        const ns = optionalNamespace(namespace);
        const name = qualifiedName == null ? "" : `${qualifiedName}`;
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
        if (title !== undefined) result.title = `${title}`;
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
const documentWrite = (targetDocument, html) => {
    if (!mh.writeMarkup(targetDocument, html)) {
        documentOpen(targetDocument);
        mh.writeMarkup(targetDocument, html);
    }
};

class TreeWalker {
    constructor(root, whatToShow, filter) {
        this.root = root;
        this.whatToShow = whatToShow;
        this.filter = filter;
        this.currentNode = root;
    }
    _accept(node) {
        const type = mh.nodeType(node);
        if (!(this.whatToShow & (1 << (type - 1))))
            return 3;
        if (!this.filter)
            return 1;
        const result = typeof this.filter === "function" ? this.filter(node) : this.filter.acceptNode(node);
        return result;
    }
    _following(node) {
        const first = mh.firstChild(node);
        if (first)
            return first;
        for (let current = node; current && current !== this.root; current = mh.parent(current)) {
            const next = mh.nextSibling(current);
            if (next)
                return next;
        }
        return null;
    }
    nextNode() {
        for (let node = this._following(this.currentNode); node; node = this._following(node)) {
            if (this._accept(node) === 1) {
                this.currentNode = node;
                return node;
            }
        }
        return null;
    }
    parentNode() {
        for (let node = mh.parent(this.currentNode); node && node !== mh.parent(this.root); node = mh.parent(node)) {
            if (this._accept(node) === 1) {
                this.currentNode = node;
                return node;
            }
        }
        return null;
    }
    firstChild() {
        for (let node = mh.firstChild(this.currentNode); node; node = mh.nextSibling(node)) {
            if (this._accept(node) === 1) {
                this.currentNode = node;
                return node;
            }
        }
        return null;
    }
    nextSibling() {
        for (let node = mh.nextSibling(this.currentNode); node; node = mh.nextSibling(node)) {
            if (this._accept(node) === 1) {
                this.currentNode = node;
                return node;
            }
        }
        return null;
    }
    previousSibling() {
        for (let node = mh.previousSibling(this.currentNode); node; node = mh.previousSibling(node)) {
            if (this._accept(node) === 1) {
                this.currentNode = node;
                return node;
            }
        }
        return null;
    }
}
const NodeFilter = { FILTER_ACCEPT: 1, FILTER_REJECT: 2, FILTER_SKIP: 3, SHOW_ALL: 0xFFFFFFFF, SHOW_ELEMENT: 1, SHOW_TEXT: 4, SHOW_COMMENT: 128, SHOW_DOCUMENT: 256, SHOW_DOCUMENT_FRAGMENT: 1024 };

const rangeStates = new WeakMap();
const selectedRanges = new WeakMap();
const liveRanges = new Set();
const rangeFinalizer = new FinalizationRegistry(ref => liveRanges.delete(ref));
const initializeRange = (range, owner) => {
    const point = { node: owner, offset: 0 };
    if (!rangeStates.has(range)) {
        const ref = new WeakRef(range);
        liveRanges.add(ref);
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
            liveRanges.delete(ref);
            continue;
        }
        const {start, end} = rangeStates.get(range);
        updateRangePoints(range, map(start), map(end));
    }
};
const rangeRemoval = node => {
    const parent = mh.parent(node);
    if (!parent || !liveRanges.size)
        return null;
    return { node, parent, index: rangeIndex(node) };
};
const adjustRemovedRange = ({node, parent, index}) => {
    updateLiveRanges(point => {
        if (node.contains(point.node))
            return { node: parent, offset: index };
        if (point.node === parent && point.offset > index)
            return { node: parent, offset: point.offset - 1 };
        return point;
    });
};
const adjustInsertedRange = (parent, index, count) => updateLiveRanges(point =>
    point.node === parent && point.offset > index ? { node: parent, offset: point.offset + count } : point);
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
const copyRange = (node, start, end, destination) => {
    if (node instanceof CharacterData) {
        if (destination) {
            const copy = node.cloneNode(false);
            copy.data = node.data.slice(start.offset, end.offset);
            destination.appendChild(copy);
        } else {
            node.deleteData(start.offset, end.offset - start.offset);
        }
        return;
    }
    forRangeChildren(node, start, end, (child, begin, finish) => {
        if (begin) {
            if (!destination || child instanceof CharacterData) {
                copyRange(child, begin, finish, destination);
            } else {
                const copy = child.cloneNode(false);
                destination.appendChild(copy);
                copyRange(child, begin, finish, copy);
            }
        } else if (destination) {
            if (child.nodeType === 10) throw domException("A doctype cannot be cloned into a fragment", "HierarchyRequestError");
            destination.appendChild(child.cloneNode(true));
        } else {
            removeNode(child);
        }
    });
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

const staticRanges = new WeakMap();
class StaticRange {
    constructor(init) {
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
class Range {
    constructor() { initializeRange(this, document); }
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
    cloneContents() {
        const { start, end } = rangeStates.get(this);
        const fragment = (start.node.ownerDocument || start.node).createDocumentFragment();
        const ancestor = rangeAncestor(start, end);
        if (ancestor && !this.collapsed) copyRange(ancestor, start, end, fragment);
        return fragment;
    }
    deleteContents() {
        if (this.collapsed) return;
        const record = rangeStates.get(this), { start, end } = record;
        const ancestor = rangeAncestor(start, end);
        if (!ancestor) return;
        const first = rangeChild(ancestor, start.node);
        const point = first ? { node: ancestor, offset: rangeIndex(first) + 1 } : start;
        copyRange(ancestor, start, end, null);
        updateRangePoints(this, point, point);
    }
    toString() {
        const { start, end } = rangeStates.get(this), output = [];
        const ancestor = rangeAncestor(start, end);
        if (ancestor && !this.collapsed) rangeText(ancestor, start, end, output);
        return output.join("");
    }
    getBoundingClientRect() { return boundingClientRect(this.getClientRects()); }
    getClientRects() {
        const { start, end } = rangeStates.get(this);
        const ancestor = rangeAncestor(start, end);
        const rects = [];
        if (ancestor?.isConnected)
            collectRangeRects(ancestor, start, end, rects, false);
        return new DOMRectList(rectListToken, rects);
    }
    createContextualFragment(html) {
        const owner = this.startContainer.ownerDocument || this.startContainer;
        let context = this.startContainer instanceof Element ? this.startContainer : this.startContainer.parentElement;
        if (!context || mh.isHtml(context) && context.localName === "html")
            context = owner.createElement("body");
        const fragment = parseContextFragment(context, String(html));
        connected(fragment, true);
        return fragment;
    }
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
            return name === "svg" ? global.SVGSVGElement.prototype : global.SVGElement.prototype;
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
const customElementWaiters = new Map();
const customElementDefinitions = new Map();
const customNameValid = (name) => /^[a-z][.0-9_a-z\-\u00b7\u00c0-\u00d6\u00d8-\u00f6\u00f8-\u037d\u037f-\u1fff\u200c-\u200d\u203f-\u2040\u2070-\u218f\u2c00-\u2fef\u3001-\ud7ff\uf900-\ufdcf\ufdf0-\ufffd\u{10000}-\u{effff}]*$/u.test(name) && name.includes("-") && !["annotation-xml", "color-profile", "font-face", "font-face-src", "font-face-uri", "font-face-format", "font-face-name", "missing-glyph"].includes(name);
const reportCustomError = error => {
    const event = new ErrorEvent("error", { cancelable: true, message: String(error), error });
    trustEvent(event);
    if (dispatch(global, event))
        reportError(error);
};
const customCallback = (element, name, arguments_) => {
    const data = state(element), definition = data.customDefinition;
    const callback = definition && definition.callbacks[name];
    if (!callback)
        return;
    try { callback.apply(element, arguments_ || []); } catch (error) { reportCustomError(error); }
};
const customAttributeChanged = (element, name, oldValue, value, namespace = null) => {
    const data = state(element), definition = data.customDefinition;
    if (!definition || !definition.observed.includes(name))
        return;
    if (data.customState === "custom")
        customCallback(element, "attributeChangedCallback", [name, oldValue, value, namespace]);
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
    data.customReactions = [];
    const owner = mh.ownerDocument(element);
    const entry = { element, used: false };
    definition.stack.push(entry);
    try {
        const result = Reflect.construct(definition.cls, []);
        if (result !== element || !entry.used)
            throw new TypeError("The custom element constructor returned a different object.");
        if (definition.name === definition.localName && (mh.attributes(element, true).length || mh.firstChild(element)
            || mh.parent(element) || mh.ownerDocument(element) !== owner || !mh.isHtml(element)
            || mh.localName(element) !== definition.localName))
            throw domException("The constructor returned an invalid element.", "NotSupportedError");
        data.customState = "custom";
        if (parsing)
            data.parserAttributes = new Map(mh.attributes(element).filter(attr => mh.attributeNamespace(attr) === null)
                .map(attr => [mh.attributeLocalName(attr), mh.getText(attr)]));
        return element;
    } catch (error) {
        data.customState = "failed";
        reportCustomError(error);
        if (definition.name !== definition.localName)
            return element;
        const failed = mh.createElement(definition.localName, owner);
        Object.setPrototypeOf(failed, htmlClasses.HTMLUnknownElement.prototype);
        state(failed).customState = "failed";
        return failed;
    } finally {
        definition.stack.pop();
        delete data.customReactions;
    }
};
const upgrade = (element) => {
    const data = state(element);
    const definition = data.customDefinition || customDefinitionFor(element);
    if (!definition || data.customState === "failed" || data.customState === "precustomized")
        return;
    if (data.customState !== "custom") {
        data.customState = "precustomized";
        data.customDefinition = definition;
        data.customReactions = [];
        for (const attr of mh.attributes(element)) {
            const name = mh.attributeLocalName(attr);
            if (definition.observed.includes(name))
                data.customReactions.push([name, null, mh.getText(attr), mh.attributeNamespace(attr)]);
        }
        const entry = { element, used: false };
        definition.stack.push(entry);
        try {
            const result = Reflect.construct(definition.cls, []);
            if (result !== element || !entry.used)
                throw new TypeError("The custom element constructor returned a different object.");
            data.customState = "custom";
        } catch (error) {
            data.customState = "failed";
            reportCustomError(error);
        } finally {
            definition.stack.pop();
        }
        const reactions = data.customReactions;
        delete data.customReactions;
        if (data.customState !== "custom")
            return;
        for (const arguments_ of reactions)
            customCallback(element, "attributeChangedCallback", arguments_);
    }
    if (element.isConnected && !data.customConnected) {
        data.customConnected = true;
        customCallback(element, "connectedCallback");
    }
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

const connected = (node, upgradeDetached = false) => {
    if (!node || !customElementRegistry.size || (node.ownerDocument || node) !== document || (!upgradeDetached && !node.isConnected))
        return;
    for (const element of shadowIncludingElements(node)) {
        if (mh.localName(element).indexOf("-") > 0 || mh.getAttribute(element, "is") || state(element).customIsValue || state(element).customDefinition)
            upgrade(element);
    }
};
const disconnected = (node) => {
    for (const dialog of modalDialogs.slice()) {
        if (!dialog.isConnected || node === dialog || node && node.contains(dialog))
            forgetModal(dialog);
    }
    if (!node || !customElementRegistry.size)
        return;
    for (const element of shadowIncludingElements(node)) {
        const data = state(element);
        if (data.customConnected) {
            data.customConnected = false;
            customCallback(element, "disconnectedCallback");
        }
    }
};
const customElements = {
    define(name, cls, options) {
        name = String(name);
        if (!customNameValid(name))
            throw domException("Invalid custom element name.", "SyntaxError");
        Reflect.construct(Object, [], cls);
        if (customElementRegistry.has(name) || customElementDefinitions.has(cls))
            throw domException("'" + name + "' has already been defined as a custom element", "NotSupportedError");
        const localName = options && options.extends !== undefined ? String(options.extends) : name;
        if (localName !== name && (!knownHtmlTags.has(localName) || localName.includes("-")))
            throw domException("The extended element is not supported.", "NotSupportedError");
        const callbacks = {};
        for (const callback of ["connectedCallback", "disconnectedCallback", "attributeChangedCallback", "adoptedCallback"]) {
            const value = cls.prototype[callback];
            if (value !== undefined && typeof value !== "function")
                throw new TypeError("Custom element callbacks must be functions.");
            callbacks[callback] = value;
        }
        const observedValue = callbacks.attributeChangedCallback ? cls.observedAttributes : undefined;
        const observed = observedValue === undefined ? [] : Array.from(observedValue, String);
        const definition = { name, localName, cls, callbacks, observed, stack: [] };
        customElementRegistry.set(name, cls);
        customElementDefinitions.set(cls, definition);
        for (const element of shadowIncludingElements(document)) {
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
    upgrade(root) { for (const element of shadowIncludingElements(root)) upgrade(element); },
    getName(cls) { const definition = customElementDefinitions.get(cls); return definition ? definition.name : null; },
};

mh.registerCustomElements((element, is, phase, names) => {
    if (phase === 2) {
        connected(element);
    } else if (phase === 0) {
        state(element).customIsValue = is || null;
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
});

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

const parseUrl = (input, base) => {
    const parts = mh.urlParts(String(input), base === undefined ? undefined : String(base));
    if (!parts)
        throw new TypeError("Failed to construct 'URL': Invalid URL");
    return parts;
};

class URLSearchParams {
    constructor(init) {
        this._list = [];
        this._url = null;
        if (init === undefined || init === null)
            return;
        if (typeof init === "object") {
            const entries = typeof init[Symbol.iterator] === "function" ? init : Object.entries(init);
            for (const pair of entries)
                this._list.push([String(pair[0]), String(pair[1])]);
            return;
        }
        this._parse(String(init));
    }
    _parse(text) {
        this._list = [];
        if (text.charAt(0) === "?")
            text = text.slice(1);
        for (const part of text.split("&")) {
            if (!part)
                continue;
            const index = part.indexOf("=");
            const decode = (value) => {
                try {
                    return decodeURIComponent(value.replace(/\+/g, " "));
                } catch (error) {
                    return value;
                }
            };
            this._list.push(index < 0 ? [decode(part), ""] : [decode(part.slice(0, index)), decode(part.slice(index + 1))]);
        }
    }
    _update() {
        if (this._url)
            this._url._setSearch(this.toString());
    }
    get size() { return this._list.length; }
    append(name, value) { this._list.push([String(name), String(value)]); this._update(); }
    delete(name, value) {
        this._list = this._list.filter((pair) => !(pair[0] === String(name) && (value === undefined || pair[1] === String(value))));
        this._update();
    }
    get(name) {
        const pair = this._list.find((entry) => entry[0] === String(name));
        return pair ? pair[1] : null;
    }
    getAll(name) { return this._list.filter((pair) => pair[0] === String(name)).map((pair) => pair[1]); }
    has(name, value) { return this._list.some((pair) => pair[0] === String(name) && (value === undefined || pair[1] === String(value))); }
    set(name, value) {
        const index = this._list.findIndex((pair) => pair[0] === String(name));
        if (index < 0) {
            this._list.push([String(name), String(value)]);
        } else {
            this._list[index][1] = String(value);
            this._list = this._list.filter((pair, position) => position <= index || pair[0] !== String(name));
        }
        this._update();
    }
    sort() { this._list.sort((a, b) => (a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0)); this._update(); }
    forEach(callback, self) { this._list.forEach((pair) => callback.call(self, pair[1], pair[0], this)); }
    keys() { return this._list.map((pair) => pair[0])[Symbol.iterator](); }
    values() { return this._list.map((pair) => pair[1])[Symbol.iterator](); }
    entries() { return this._list.map((pair) => [pair[0], pair[1]])[Symbol.iterator](); }
    [Symbol.iterator]() { return this.entries(); }
    toString() { return encodeForm(this._list); }
}

class URL {
    constructor(input, base) {
        this._set(parseUrl(input, base));
    }
    _set(parts) {
        this._parts = parts;
        if (this._params)
            this._params._parse(parts[6]);
    }
    _rebuild(changes) {
        const parts = this._parts;
        const value = (index, key) => (key in changes ? changes[key] : parts[index]);
        const protocol = value(1, "scheme");
        const credentials = value(2, "username") ? value(2, "username") + (value(3, "password") ? ":" + value(3, "password") : "") + "@" : "";
        const host = "host" in changes ? changes.host : parts[8];
        let href = protocol + ":" + (host || protocol === "file" ? "//" + credentials + host : "") + value(5, "pathname");
        let search = value(6, "search");
        if (search && search.charAt(0) !== "?")
            search = "?" + search;
        let hash = value(7, "hash");
        if (hash && hash.charAt(0) !== "#")
            hash = "#" + hash;
        href += (search === "?" ? "" : search) + (hash === "#" ? "" : hash);
        this._set(parseUrl(href));
    }
    _setSearch(search) { this._rebuild({ search }); }
    get href() { return this._parts[0]; }
    set href(value) { this._set(parseUrl(value)); }
    get protocol() { return this._parts[1] + ":"; }
    set protocol(value) { this._rebuild({ scheme: String(value).replace(/:.*$/, "") }); }
    get username() { return this._parts[2]; }
    set username(value) { this._rebuild({ username: String(value) }); }
    get password() { return this._parts[3]; }
    set password(value) { this._rebuild({ password: String(value) }); }
    get hostname() { return this._parts[4]; }
    set hostname(value) { this._rebuild({ host: String(value) + (this.port ? ":" + this.port : "") }); }
    get host() { return this._parts[8]; }
    set host(value) { this._rebuild({ host: String(value) }); }
    get port() { return String(this._parts[9]); }
    set port(value) { this._rebuild({ host: this.hostname + (String(value) ? ":" + String(value) : "") }); }
    get pathname() { return this._parts[5]; }
    set pathname(value) {
        value = String(value);
        this._rebuild({ pathname: value.charAt(0) === "/" ? value : "/" + value });
    }
    get search() { return this._parts[6].length > 1 ? this._parts[6] : ""; }
    set search(value) { this._rebuild({ search: String(value) }); }
    get hash() { return this._parts[7].length > 1 ? this._parts[7] : ""; }
    set hash(value) { this._rebuild({ hash: String(value) }); }
    get origin() {
        const scheme = this._parts[1];
        if (scheme === "blob")
            return this._parts[10];
        return scheme === "http" || scheme === "https" || scheme === "ws" || scheme === "wss" || scheme === "ftp" ? scheme + "://" + this.host : "null";
    }
    get searchParams() {
        if (!this._params) {
            this._params = new URLSearchParams(this.search);
            this._params._url = this;
        }
        return this._params;
    }
    toString() { return this.href; }
    toJSON() { return this.href; }
    static canParse(input, base) { return mh.urlParts(String(input), base === undefined ? undefined : String(base)) !== null; }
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
const locationPart = (receiver, part, value) => {
    const url = locationURL(receiver);
    url[part] = value;
    navigateLocation(url.href);
};
Object.defineProperties(location, Object.fromEntries(Object.entries(Object.getOwnPropertyDescriptors({
    valueOf: Object.prototype.valueOf,
    get ancestorOrigins() { locationURL(this); return []; },
    get href() { return locationURL(this).href; },
    set href(value) { locationURL(this); navigateLocation(value); },
    get origin() { return locationURL(this).origin; },
    get protocol() { return locationURL(this).protocol; },
    set protocol(value) { locationPart(this, "protocol", value); },
    get host() { return locationURL(this).host; },
    set host(value) { locationPart(this, "host", value); },
    get hostname() { return locationURL(this).hostname; },
    set hostname(value) { locationPart(this, "hostname", value); },
    get port() { return locationURL(this).port; },
    set port(value) { locationPart(this, "port", value); },
    get pathname() { return locationURL(this).pathname; },
    set pathname(value) { locationPart(this, "pathname", value); },
    get search() { return locationURL(this).search; },
    set search(value) { locationPart(this, "search", value); },
    get hash() { return locationURL(this).hash; },
    set hash(value) { locationPart(this, "hash", value); },
    assign(url) { locationURL(this); navigateLocation(url); },
    reload() { locationURL(this); mh.reload(); },
    replace(url) { locationURL(this); navigateLocation(url, true); },
    toString() { return locationURL(this).href; },
})).map(([name, descriptor]) => [name, Object.assign(descriptor, { enumerable: name !== "valueOf", configurable: false }, "value" in descriptor ? { writable: false } : {})])));
Object.defineProperty(location, Symbol.toPrimitive, { value: undefined, writable: false, enumerable: false, configurable: false });

let historyState = null;
let historyURL = null;
const history = {
    get length() { return mh.history(); },
    get state() { return historyState; },
    get scrollRestoration() { return "auto"; },
    set scrollRestoration(value) {},
    pushState(data, title, url) {
        const copy = global.structuredClone(data);
        if (url !== undefined && url !== null && !mh.pushState(String(url), false))
            throw domException("The history URL is not allowed.", "SecurityError");
        historyState = copy;
        historyURL = location.href;
    },
    replaceState(data, title, url) {
        const copy = global.structuredClone(data);
        if (url !== undefined && url !== null && !mh.pushState(String(url), true))
            throw domException("The history URL is not allowed.", "SecurityError");
        historyState = copy;
        historyURL = location.href;
    },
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
const navigatorLanguages = Object.freeze(["en-US", "en"]);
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
    get platform() { platformReceiver(this); return /iPad/.test(userAgent) ? "iPad" : "iPhone"; },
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
        return !!mh.request("POST", String(url), [], data === undefined ? null : typeof data === "string" ? data : data instanceof ArrayBuffer ? data : String(data), () => {}, { mode: "no-cors", credentials: "include", cache: "no-store" });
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
            this.removeEventListener("change", state.handler);
        state.handler = typeof value === "function" ? value : null;
        if (state.handler)
            this.addEventListener("change", state.handler);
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
            if (name === "geolocation")
                throw domException("The Document does not have a Geolocation object", "InvalidStateError");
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
        return Promise.resolve(entries.get(type)).then(value => value instanceof Blob ? value : new Blob([`${value}`], { type }));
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
definePlatformMembers(ScreenOrientation.prototype, {
    get type() { platformReceiver(this); return "portrait-primary"; },
    get angle() { platformReceiver(this); return 0; },
    get onchange() { platformReceiver(this); return screenOrientationHandler; },
    set onchange(value) {
        platformReceiver(this);
        if (screenOrientationHandler)
            this.removeEventListener("change", screenOrientationHandler);
        screenOrientationHandler = typeof value === "function" ? value : null;
        if (screenOrientationHandler)
            this.addEventListener("change", screenOrientationHandler);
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

const storageAreas = new WeakMap();
const storageToken = Symbol();
const storageArea = storage => {
    if (!storageAreas.has(storage))
        throw new TypeError("Invalid Storage receiver.");
    return storageAreas.get(storage);
};
const storageString = value => `${value}`;
const storageChange = (session, command, key, value) => {
    const oldValue = mh.storage(session, command, key, value);
    if (session && oldValue !== undefined)
        mh.storageNotify(true, key, oldValue, value);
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
        preventExtensions() { return false; }
    });
    storageAreas.set(proxy, session);
    return proxy;
};
const localStorage = storageProxy(false);
const sessionStorage = storageProxy(true);
class StorageEvent extends Event {
    constructor(type, init = {}) {
        super(type, init);
        init ||= {};
        eventInit(this, {
            key: init.key == null ? null : String(init.key), oldValue: init.oldValue == null ? null : String(init.oldValue),
            newValue: init.newValue == null ? null : String(init.newValue), url: init.url === undefined ? "" : String(init.url),
            storageArea: init.storageArea ?? null,
        });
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
if (mh.origin() !== "null") {
    let storageRevision = mh.storage(false, 7);
    function pollStorageEvents() {
        try {
            const changes = mh.storage(false, 8, storageRevision);
            if (changes !== undefined) {
                storageRevision = changes[0];
                for (let index = 1; index < changes.length; index += 4)
                    scheduleStorageEvent(false, changes[index], changes[index + 1], changes[index + 2], changes[index + 3]);
            }
        } finally {
            mh.setTimer(pollStorageEvents, 100, false);
        }
    }
    mh.setTimer(pollStorageEvents, 100, false);
}

class Headers {
    constructor(init) {
        this._list = [];
        if (!init)
            return;
        if (init instanceof Headers)
            init = init._list;
        const entries = Array.isArray(init) || typeof init[Symbol.iterator] === "function" ? init : Object.entries(init);
        for (const pair of entries)
            this.append(pair[0], pair[1]);
    }
    append(name, value) { this._list.push([String(name).toLowerCase(), String(value).trim()]); }
    set(name, value) { this.delete(name); this.append(name, value); }
    delete(name) { const key = String(name).toLowerCase(); this._list = this._list.filter((pair) => pair[0] !== key); }
    get(name) {
        const key = String(name).toLowerCase();
        const values = this._list.filter((pair) => pair[0] === key).map((pair) => pair[1]);
        return values.length ? values.join(", ") : null;
    }
    has(name) { const key = String(name).toLowerCase(); return this._list.some((pair) => pair[0] === key); }
    forEach(callback, self) { for (const [name, value] of this.entries()) callback.call(self, value, name, this); }
    entries() {
        const names = Array.from(new Set(this._list.map((pair) => pair[0]))).sort();
        return names.map((name) => [name, this.get(name)])[Symbol.iterator]();
    }
    keys() { return Array.from(this.entries(), (pair) => pair[0])[Symbol.iterator](); }
    values() { return Array.from(this.entries(), (pair) => pair[1])[Symbol.iterator](); }
    getSetCookie() { return []; }
    [Symbol.iterator]() { return this.entries(); }
}
Object.defineProperty(Headers.prototype, Symbol.toStringTag, { value: "Headers", configurable: true });

const parseHeaders = (text) => {
    const headers = new Headers();
    for (const line of text.split("\r\n")) {
        const index = line.indexOf(":");
        if (index > 0 && line.slice(0, index).toLowerCase() !== "set-cookie")
            headers.append(line.slice(0, index), line.slice(index + 1));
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

class TextDecoder {
    #tail = null;
    #bomSeen = false;
    #fatal;
    #ignoreBOM;
    constructor(label, options) {
        const name = String(label === undefined ? "utf-8" : label).replace(/^[\t\n\f\r ]+|[\t\n\f\r ]+$/g, "").toLowerCase();
        if (name !== "utf-8" && name !== "utf8" && name !== "unicode-1-1-utf-8" &&
            name !== "unicode11utf8" && name !== "unicode20utf8" && name !== "x-unicode20utf8")
            throw new RangeError("The encoding '" + name + "' is not supported.");
        this.#fatal = Boolean(options?.fatal);
        this.#ignoreBOM = Boolean(options?.ignoreBOM);
    }
    get encoding() { return "utf-8"; }
    get fatal() { return this.#fatal; }
    get ignoreBOM() { return this.#ignoreBOM; }
    decode(input, options) {
        const stream = Boolean(options?.stream);
        let bytes;
        if (input === undefined || input instanceof ArrayBuffer)
            bytes = new Uint8Array(input);
        else if (ArrayBuffer.isView(input))
            bytes = new Uint8Array(input.buffer, input.byteOffset, input.byteLength);
        else
            throw new TypeError("The input must be an ArrayBuffer or ArrayBufferView.");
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

class AbortSignal extends EventTarget {
    constructor() {
        super();
        this.aborted = false;
        this.reason = undefined;
        this.onabort = null;
    }
    throwIfAborted() { if (this.aborted) throw this.reason; }
    static abort(reason) {
        const controller = new AbortController();
        controller.abort(reason);
        return controller.signal;
    }
    static timeout(milliseconds) {
        const controller = new AbortController();
        setTimeout(() => controller.abort(domException("signal timed out", "TimeoutError")), milliseconds);
        return controller.signal;
    }
}
class AbortController {
    constructor() { this.signal = new AbortSignal(); }
    abort(reason) {
        const signal = this.signal;
        if (signal.aborted)
            return;
        signal.aborted = true;
        signal.reason = reason === undefined ? domException("signal is aborted without reason", "AbortError") : reason;
        const event = new Event("abort");
        if (typeof signal.onabort === "function")
            signal.onabort(event);
        dispatch(signal, event);
    }
}

const blobState = new WeakMap();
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
    constructor(parts, options) {
        options = options || {};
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
                    if (part instanceof ArrayBuffer)
                        bytes = new Uint8Array(part).slice();
                    else if (ArrayBuffer.isView(part))
                        bytes = new Uint8Array(part.buffer, part.byteOffset, part.byteLength).slice();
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
            const number = Math.trunc(Number(value)) || 0;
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
    arrayBuffer() { return Promise.resolve().then(() => blobBuffer(this)); }
    bytes() { return this.arrayBuffer().then((buffer) => new Uint8Array(buffer)); }
    text() { return this.arrayBuffer().then((buffer) => utf8Decode(new Uint8Array(buffer))); }
}
Object.defineProperty(Blob.prototype, Symbol.toStringTag, { configurable: true, value: "Blob" });
const fileState = new WeakMap();
class File extends Blob {
    constructor(parts, name, options) {
        if (arguments.length < 2)
            throw new TypeError("File requires parts and a name.");
        super(parts, options);
        const modified = options && options.lastModified !== undefined ? Number(options.lastModified) : Date.now();
        fileState.set(this, { name: String(name), modified: Number.isFinite(modified) ? Math.trunc(modified) : 0 });
    }
    get name() { return fileState.get(this).name; }
    get lastModified() { return fileState.get(this).modified; }
    get webkitRelativePath() { return ""; }
}
Object.defineProperty(File.prototype, Symbol.toStringTag, { configurable: true, value: "File" });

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
        if (data instanceof File)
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
class FileReader extends EventTarget {
    constructor() {
        super();
        this.readyState = 0;
        this.result = null;
        this.error = null;
        this._generation = 0;
    }
    _read(blob, kind, label) {
        blobData(blob);
        if (this.readyState === 1)
            throw domException("A read is already in progress.", "InvalidStateError");
        this.readyState = 1;
        this.result = this.error = null;
        const generation = ++this._generation;
        setTimeout(() => {
            if (generation !== this._generation)
                return;
            dispatch(this, new ProgressEvent("loadstart"));
            if (generation !== this._generation)
                return;
            try {
                const bytes = new Uint8Array(blobBuffer(blob));
                if (kind === "buffer")
                    this.result = bytes.buffer;
                else if (kind === "url")
                    this.result = "data:" + (blob.type || "application/octet-stream") + ";base64," + binaryBase64(bytes);
                else if (kind === "binary") {
                    const chunks = [];
                    for (let offset = 0; offset < bytes.length; offset += 8192)
                        chunks.push(String.fromCharCode(...bytes.subarray(offset, offset + 8192)));
                    this.result = chunks.join("");
                } else
                    this.result = new TextDecoder(label).decode(bytes);
                dispatch(this, new ProgressEvent("progress", { lengthComputable: true, loaded: bytes.length, total: bytes.length }));
                if (generation !== this._generation)
                    return;
                this.readyState = 2;
                dispatch(this, new ProgressEvent("load", { lengthComputable: true, loaded: bytes.length, total: bytes.length }));
            } catch (error) {
                this.result = null;
                this.error = error;
                this.readyState = 2;
                dispatch(this, new ProgressEvent("error"));
            }
            if (generation === this._generation && this.readyState !== 1)
                dispatch(this, new ProgressEvent("loadend"));
        }, 0);
    }
    readAsArrayBuffer(blob) { this._read(blob, "buffer"); }
    readAsText(blob, label) { this._read(blob, "text", label); }
    readAsDataURL(blob) { this._read(blob, "url"); }
    readAsBinaryString(blob) { this._read(blob, "binary"); }
    abort() {
        this.result = null;
        if (this.readyState !== 1)
            return;
        ++this._generation;
        this.readyState = 2;
        dispatch(this, new ProgressEvent("abort"));
        if (this.readyState !== 1)
            dispatch(this, new ProgressEvent("loadend"));
    }
}
for (const [name, value] of [["EMPTY", 0], ["LOADING", 1], ["DONE", 2]]) {
    Object.defineProperty(FileReader, name, { value, enumerable: true });
    Object.defineProperty(FileReader.prototype, name, { value, enumerable: true });
}
installHandlers(FileReader.prototype);

const bodyToText = (body) => {
    if (body === undefined || body === null)
        return null;
    if (body instanceof ArrayBuffer)
        return body;
    if (blobState.has(body))
        return blobBuffer(body);
    if (ArrayBuffer.isView(body))
        return body.buffer.slice(body.byteOffset, body.byteOffset + body.byteLength);
    if (body instanceof URLSearchParams)
        return body.toString();
    return String(body);
};

const formString = value => String(value).replace(/[\uD800-\uDFFF]/gu, "\uFFFD");
const constructingForms = new WeakSet();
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
class FormData {
    constructor(form, submitter) {
        if (form !== undefined && !(form instanceof htmlClasses.HTMLFormElement))
            throw new TypeError("Expected an HTML form");
        validateSubmitter(form, submitter);
        this._list = [];
        if (form) {
            if (constructingForms.has(form)) throw domException("Form entries are already being constructed", "InvalidStateError");
            constructingForms.add(form);
            try {
                const eventData = new FormData();
                eventData._list = formPairs(form, submitter);
                dispatch(form, new FormDataEvent("formdata", { bubbles: true, formData: eventData }));
                this._list = eventData._list.map(pair => pair.slice());
            } finally { constructingForms.delete(form); }
        }
    }
    append(name, value, filename) { this._list.push([formString(name), formEntry(value, filename)]); }
    set(name, value, filename) {
        name = formString(name);
        const entry = [name, formEntry(value, filename)];
        const index = this._list.findIndex(pair => pair[0] === name);
        if (index < 0) this._list.push(entry);
        else {
            this._list[index] = entry;
            this._list = this._list.filter((pair, position) => position <= index || pair[0] !== name);
        }
    }
    delete(name) { name = formString(name); this._list = this._list.filter(pair => pair[0] !== name); }
    get(name) { name = formString(name); const pair = this._list.find(entry => entry[0] === name); return pair ? pair[1] : null; }
    getAll(name) { name = formString(name); return this._list.filter(pair => pair[0] === name).map(pair => pair[1]); }
    has(name) { name = formString(name); return this._list.some(pair => pair[0] === name); }
    forEach(callback, self) { for (const [name, value] of this) callback.call(self, value, name, this); }
    *entries() { for (let i = 0; i < this._list.length; ++i) yield this._list[i].slice(); }
    *keys() { for (const [name] of this) yield name; }
    *values() { for (const [, value] of this) yield value; }
    [Symbol.iterator]() { return this.entries(); }
}
Object.defineProperty(FormData.prototype, Symbol.toStringTag, { configurable: true, value: "FormData" });
class FormDataEvent extends Event {
    constructor(type, init) {
        super(type, init);
        if (!init || !(init.formData instanceof FormData)) throw new TypeError("Expected FormData");
        eventInit(this, { formData: init.formData });
    }
}
eventFields(FormDataEvent, ["formData"]);

const multipartLimit = 0x7fffffff;
const multipartNewlines = value => value.replace(/\r\n|\r|\n/g, "\r\n");
const multipartEscape = value => value.replace(/\r/g, "%0D").replace(/\n/g, "%0A").replace(/"/g, "%22");
const encodeMultipart = pairs => {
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
    const text = value => add(utf8Encode(value));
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
    if (body instanceof FormData) return encodeMultipart(body._list);
    const payload = bodyToText(body);
    return { body: payload, type: blobState.has(body) ? body.type : body instanceof URLSearchParams ? "application/x-www-form-urlencoded;charset=UTF-8" : typeof payload === "string" ? "text/plain;charset=UTF-8" : "" };
};
const multipartError = () => new TypeError("Invalid multipart form data");
const multipartParameters = (value, disposition = false) => {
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
                if (!disposition && ch === "\\" && pos < value.length) parameter += value[pos++];
                else parameter += ch;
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
        const disposition = multipartParameters(headers.get("content-disposition") || "", true);
        if (disposition.essence !== "form-data" || !disposition.parameters.has("name")) throw multipartError();
        const start = end + 4;
        line = next(start);
        const payload = bytes.subarray(start, line.pos);
        const name = disposition.parameters.get("name");
        if (disposition.parameters.has("filename")) {
            const file = new File([payload], disposition.parameters.get("filename"), { type: headers.has("content-type") ? headers.get("content-type") : "text/plain" });
            data._list.push([name, file]);
        } else {
            data._list.push([name, decodeFormUtf8(payload)]);
        }
    }
    return data;
};
const decodeFormUtf8 = bytes => (bytes[0] === 239 && bytes[1] === 187 && bytes[2] === 191 ? "\uFEFF" : "") + utf8Decode(bytes);
const decodeFormBody = (buffer, type) => {
    const bytes = new Uint8Array(buffer);
    const mime = multipartParameters(type || "");
    if (mime.essence === "multipart/form-data") return decodeMultipart(bytes, mime.parameters.get("boundary"));
    if (mime.essence !== "application/x-www-form-urlencoded") throw new TypeError("Body is not form data");
    const data = new FormData();
    const decode = (start, end) => {
        const result = new Uint8Array(end - start);
        let length = 0;
        const hex = value => value >= 48 && value <= 57 ? value - 48 : (value | 32) >= 97 && (value | 32) <= 102 ? (value | 32) - 87 : -1;
        for (let i = start; i < end; ++i) {
            const value = bytes[i];
            if (value === 37 && i + 2 < end && hex(bytes[i + 1]) >= 0 && hex(bytes[i + 2]) >= 0) {
                result[length++] = hex(bytes[i + 1]) * 16 + hex(bytes[i + 2]);
                i += 2;
            } else result[length++] = value === 43 ? 32 : value;
        }
        return decodeFormUtf8(result.subarray(0, length));
    };
    for (let start = 0; start < bytes.length;) {
        let end = bytes.indexOf(38, start);
        if (end < 0) end = bytes.length;
        if (end > start) {
            let equal = bytes.indexOf(61, start);
            if (equal < 0 || equal > end) equal = end;
            data._list.push([decode(start, equal), decode(Math.min(equal + 1, end), end)]);
        }
        start = end + 1;
    }
    return data;
};

const statusTexts = { 200: "OK", 201: "Created", 204: "No Content", 301: "Moved Permanently", 302: "Found", 304: "Not Modified", 400: "Bad Request", 401: "Unauthorized", 403: "Forbidden", 404: "Not Found", 500: "Internal Server Error", 502: "Bad Gateway", 503: "Service Unavailable" };

const webStreams = (() => {
    const exports = {}, module = { exports };
)js"
#include "../../third_party/web_streams/ponyfill.inc"
R"js(
    return exports;
})();

const streamStates = new WeakMap();
const readerStates = new WeakMap();
const responseBodies = new WeakMap();
const deferredStream = () => {
    let resolve, reject;
    const promise = new Promise((yes, no) => { resolve = yes; reject = no; });
    return { promise, resolve, reject };
};
const streamState = stream => {
    const state = streamStates.get(stream);
    if (!state) throw new TypeError("Invalid ReadableStream");
    return state;
};
const readerState = reader => {
    const state = readerStates.get(reader);
    if (!state) throw new TypeError("Invalid reader");
    return state;
};
const transferByteBuffer = Function.call.bind(ArrayBuffer.prototype.transferToFixedLength);
const byteViewInfo = view => {
    if (!ArrayBuffer.isView(view)) throw new TypeError("Expected an ArrayBuffer view");
    const buffer = view.buffer;
    if (!(buffer instanceof ArrayBuffer)) throw new TypeError("Expected an ArrayBuffer");
    const offset = view.byteOffset, length = view.byteLength;
    if (!length || !buffer.byteLength) throw new TypeError("Empty or detached view");
    const tag = Object.prototype.toString.call(view).slice(8, -1);
    const ctor = tag === "DataView" ? DataView : global[tag];
    const element = tag === "DataView" ? 1 : ctor.BYTES_PER_ELEMENT;
    return { buffer, capacity: buffer.byteLength, offset, length, ctor, element };
};
const readView = (read, length) => new read.ctor(read.buffer, read.offset, length / read.element);
const invalidateByteRequest = state => {
    if (!state.request) return;
    const request = byteRequests.get(state.request);
    request.state = null;
    request.view = null;
    state.request = null;
};
const pendingByteRead = state => state.orphan || state.reads[0];
const renewReadBuffer = (state, read) => {
    if (state.request) {
        read.buffer = transferByteBuffer(read.buffer);
        invalidateByteRequest(state);
    }
};
const completeByteRead = (state, read, done) => {
    renewReadBuffer(state, read);
    state.reads.shift();
    read.resolve({ value: read.auto && done ? undefined : readView(read, read.filled), done });
};
const queueStream = (state, value) => {
    state.queue.push(value);
    state.bytes += state.group.byteMode ? value.byteLength : 1;
};
const flushOrphan = state => {
    const read = state.orphan;
    if (!read) return;
    renewReadBuffer(state, read);
    state.orphan = null;
    if (read.filled) {
        state.queue.unshift(new Uint8Array(read.buffer, read.offset, read.filled).slice());
        state.bytes += read.filled;
    }
};
const drainByteReads = state => {
    if (state.orphan) return;
    while (state.reads.length && state.queue.length) {
        const read = state.reads[0];
        if (!read.buffer) {
            const value = state.queue.shift();
            state.bytes -= value.byteLength;
            state.reads.shift().resolve({ value, done: false });
            continue;
        }
        renewReadBuffer(state, read);
        const available = Math.min(state.bytes, read.length - read.filled);
        const aligned = Math.floor((read.filled + available) / read.element) * read.element;
        let remaining = aligned >= read.minimum ? aligned - read.filled : available;
        while (remaining) {
            const chunk = state.queue[0];
            const count = Math.min(remaining, chunk.byteLength);
            new Uint8Array(read.buffer, read.offset + read.filled, count).set(chunk.subarray(0, count));
            read.filled += count;
            remaining -= count;
            state.bytes -= count;
            if (count === chunk.byteLength) state.queue.shift();
            else state.queue[0] = chunk.subarray(count);
        }
        if (read.filled >= read.minimum && read.filled % read.element === 0)
            completeByteRead(state, read, false);
        else break;
    }
};
const settleStream = (state, error, failed, canceled = false) => {
    if (state.status !== "readable") return;
    if (!failed && !canceled && state.reads.some(read => read.buffer && read.filled % read.element)) {
        error = new TypeError("Incomplete typed array element");
        failed = true;
    }
    state.status = failed ? "errored" : "closed";
    state.error = error;
    state.queue = [];
    state.bytes = 0;
    if (!failed && !canceled && state.group.sourceBytes && state.reads.some(read => read.buffer)) {
        if (state.reader) readerState(state.reader).closed.resolve();
        return;
    }
    invalidateByteRequest(state);
    state.orphan = null;
    for (const read of state.reads.splice(0)) {
        if (failed) read.reject(error);
        else if (read.buffer && !read.auto && !canceled) read.resolve({ value: readView(read, read.filled), done: true });
        else read.resolve({ value: undefined, done: true });
    }
    if (state.reader) {
        const reader = readerState(state.reader);
        if (failed) reader.closed.reject(error);
        else reader.closed.resolve();
    }
};
const closeStream = state => {
    state.closing = true;
    if (state.orphan) {
        flushOrphan(state);
        drainByteReads(state);
    }
    if (!state.queue.length) settleStream(state, undefined, false);
};
const pushStream = (state, value) => {
    if (state.status !== "readable" || state.closing) return;
    if (state.orphan) {
        flushOrphan(state);
        drainByteReads(state);
    }
    if (state.reads.length && !state.reads[0].buffer) state.reads.shift().resolve({ value, done: false });
    else {
        queueStream(state, value);
        if (state.group.byteMode) drainByteReads(state);
        if (state.bytes > state.group.peak) state.group.peak = state.bytes;
    }
};
const refreshStream = state => {
    if (state.closing && !state.queue.length) settleStream(state, undefined, false);
    state.group.refresh();
};
class StreamGroup {
    constructor(byteMode, highWater, pause, cancel) {
        this.byteMode = byteMode;
        this.highWater = highWater;
        this.pause = pause;
        this.cancel = cancel;
        this.branches = new Set();
        this.cancellations = [];
        this.ended = false;
        this.peak = 0;
    }
    refresh() {
        const active = Array.from(this.branches).filter(s => s.status === "readable");
        if (this.ended) {
            if (!active.length && this.onDrained) this.onDrained();
            return;
        }
        if (active.length) this.pause(active.every(s => s.bytes >= this.highWater && !s.reads.length), this.peak);
    }
    enqueue(value) {
        if (this.ended) return;
        const active = Array.from(this.branches).filter(s => s.status === "readable" && !s.closing);
        if (this.network && active.reduce((total, state) => total + state.bytes + value.byteLength, 0) > 8 * 1024 * 1024) {
            this.pause(true, this.peak);
            this.finish(new TypeError("Response stream queue limit exceeded"), true);
            this.cancel();
            return;
        }
        for (let i = 0; i < active.length; i++)
            pushStream(active[i], this.byteMode && i + 1 < active.length ? value.slice() : active[i].cloneChunk ? global.structuredClone(value) : value);
        this.refresh();
    }
    finish(error, failed) {
        if (this.ended && !failed) return;
        this.ended = true;
        for (const state of this.branches) {
            if (failed) settleStream(state, error, true);
            else closeStream(state);
        }
        for (const cancellation of this.cancellations.splice(0)) cancellation.resolve();
        this.refresh();
    }
    cancelBranch(state, reason) {
        state.disturbed = true;
        if (state.status === "errored") return Promise.reject(state.error);
        if (state.status === "closed") {
            invalidateByteRequest(state);
            for (const read of state.reads.splice(0)) read.resolve({ value: undefined, done: true });
            return Promise.resolve();
        }
        settleStream(state, undefined, false, true);
        this.branches.delete(state);
        if (this.ended) { this.refresh(); return Promise.resolve(); }
        if (!this.branches.size) {
            this.finish(undefined, false);
            try { return Promise.resolve(this.cancel(reason)); }
            catch (error) { return Promise.reject(error); }
        }
        const cancellation = deferredStream();
        this.cancellations.push(cancellation);
        this.refresh();
        return cancellation.promise;
    }
}
const attachStream = (stream, group) => {
    const state = { group, status: "readable", error: undefined, closing: false, reader: null, disturbed: false, queue: [], bytes: 0, reads: [] };
    streamStates.set(stream, state);
    group.branches.add(state);
    return state;
};
const makeStream = group => {
    const stream = Object.create(ReadableStream.prototype);
    attachStream(stream, group);
    return stream;
};
const forkStream = (stream, cloneChunks = false) => {
    const state = streamState(stream);
    if (state.reader || state.disturbed) throw new TypeError("Stream is unusable");
    const group = state.group;
    if (group.byteMode && !group.sourceBytes && Array.from(group.branches).reduce((sum, branch) => sum + branch.bytes, state.bytes) > 8 * 1024 * 1024)
        throw new TypeError("Response clone queue limit exceeded");
    if (group.branches.size >= 32) throw new TypeError("Too many stream branches");
    const first = makeStream(group), second = makeStream(group);
    for (const branch of [first, second]) {
        const next = streamState(branch);
        next.status = state.status;
        next.error = state.error;
        next.closing = state.closing;
        next.cloneChunk = state.cloneChunk || (branch === second && cloneChunks && !group.byteMode);
        next.queue = branch === first ? state.queue : state.queue.map(chunk => group.byteMode ? chunk.slice() : cloneChunks ? global.structuredClone(chunk) : chunk);
        next.bytes = state.bytes;
    }
    group.branches.delete(state);
    state.queue = [];
    state.bytes = 0;
    state.reader = new ReadableStreamDefaultReader(stream);
    return [first, second];
};
const byteControllers = new WeakMap();
const byteRequests = new WeakMap();
const byteControllerKey = {};
const controllerGroup = controller => {
    const group = byteControllers.get(controller);
    if (!group) throw new TypeError("Invalid byte controller");
    return group;
};
const requestState = request => {
    const entry = byteRequests.get(request);
    if (!entry) throw new TypeError("Invalid BYOB request");
    return entry;
};
const controllerBranch = group => Array.from(group.branches).find(state => pendingByteRead(state) && pendingByteRead(state).buffer) || group.branches.values().next().value;
const respondBytes = (entry, count, replacement) => {
    const state = entry.state;
    if (!state) throw new TypeError("Invalidated BYOB request");
    const read = pendingByteRead(state);
    if (state.status === "errored" || (state.status === "closed" ? count !== 0 : count === 0))
        throw new TypeError("Invalid response size for stream state");
    if (count > read.length - read.filled) throw new RangeError("Response exceeds view");
    const oldBuffer = read.buffer;
    const next = transferByteBuffer(replacement || oldBuffer);
    if (replacement && replacement !== oldBuffer && oldBuffer.byteLength) transferByteBuffer(oldBuffer);
    read.buffer = next;
    invalidateByteRequest(state);
    if (state.status === "closed") {
        while (state.reads.length) {
            const pending = state.reads[0];
            if (!pending.buffer) state.reads.shift().resolve({ value: undefined, done: true });
            else completeByteRead(state, pending, true);
        }
        return;
    }
    const chunk = new Uint8Array(next, read.offset + read.filled, count);
    for (const branch of state.group.branches) {
        if (branch === state) continue;
        pushStream(branch, chunk.slice());
    }
    read.filled += count;
    if (state.orphan) {
        flushOrphan(state);
        drainByteReads(state);
        state.group.refresh();
        return;
    }
    if (read.filled >= read.minimum) {
        const remainder = read.filled % read.element;
        if (remainder) {
            const tail = new Uint8Array(read.buffer, read.offset + read.filled - remainder, remainder).slice();
            read.filled -= remainder;
            state.queue.unshift(tail);
            state.bytes += remainder;
        }
        completeByteRead(state, read, false);
        drainByteReads(state);
    }
    state.group.refresh();
};
class ReadableStreamBYOBRequest {
    constructor(key, state, view) {
        if (key !== byteControllerKey) throw new TypeError("Illegal constructor");
        byteRequests.set(this, { state, view });
    }
    get view() { return requestState(this).view; }
    respond(bytesWritten) {
        const entry = requestState(this);
        const count = Number(bytesWritten);
        if (!Number.isFinite(count) || count < 0 || count > Number.MAX_SAFE_INTEGER) throw new TypeError("Invalid bytesWritten");
        if (!entry.state || !entry.view.buffer.byteLength) throw new TypeError("Invalid BYOB request");
        respondBytes(entry, Math.trunc(count));
    }
    respondWithNewView(view) {
        const entry = requestState(this), state = entry.state;
        if (!state || !ArrayBuffer.isView(view) || !(view.buffer instanceof ArrayBuffer) || !view.buffer.byteLength)
            throw new TypeError("Invalid BYOB view");
        const read = pendingByteRead(state);
        if (view.byteOffset !== read.offset + read.filled || view.buffer.byteLength !== read.capacity || view.byteLength > read.length - read.filled)
            throw new RangeError("Invalid BYOB view bounds");
        respondBytes(entry, view.byteLength, view.buffer);
    }
}
class ReadableByteStreamController {
    constructor(key, group) {
        if (key !== byteControllerKey) throw new TypeError("Illegal constructor");
        byteControllers.set(this, group);
    }
    get byobRequest() {
        const state = controllerBranch(controllerGroup(this));
        if (!state || !pendingByteRead(state) || !pendingByteRead(state).buffer) return null;
        const read = pendingByteRead(state);
        if (!state.request) state.request = new ReadableStreamBYOBRequest(byteControllerKey, state, new Uint8Array(read.buffer, read.offset + read.filled, read.length - read.filled));
        return state.request;
    }
    get desiredSize() {
        const group = controllerGroup(this), state = controllerBranch(group);
        return !state || state.status === "closed" ? 0 : state.status === "errored" ? null : group.highWater - state.bytes;
    }
    enqueue(view) {
        const group = controllerGroup(this);
        if (group.ended) throw new TypeError("Stream is closed");
        const info = byteViewInfo(view);
        const state = controllerBranch(group);
        if (state && state.request && pendingByteRead(state).buffer === info.buffer) {
            const read = pendingByteRead(state);
            const buffer = transferByteBuffer(info.buffer);
            read.buffer = buffer;
            invalidateByteRequest(state);
            group.enqueue(new Uint8Array(buffer, info.offset, info.length).slice());
        } else group.enqueue(new Uint8Array(transferByteBuffer(info.buffer), info.offset, info.length));
    }
    close() {
        const group = controllerGroup(this);
        if (group.ended) throw new TypeError("Stream is closed");
        const invalid = Array.from(group.branches).some(state => !state.bytes && state.reads.some(read => read.buffer && read.filled % read.element));
        if (invalid) {
            const error = new TypeError("Incomplete typed array element");
            group.finish(error, true);
            throw error;
        }
        group.finish(undefined, false);
    }
    error(error) { controllerGroup(this).finish(error, true); }
}
const writableLocked = Object.getOwnPropertyDescriptor(webStreams.WritableStream.prototype, "locked").get;
const pipeOptions = options => {
    const preventAbort = !!options?.preventAbort;
    const preventCancel = !!options?.preventCancel;
    const preventClose = !!options?.preventClose;
    const signal = options?.signal;
    if (signal !== undefined && !(signal instanceof AbortSignal)) throw new TypeError("Invalid abort signal");
    return { preventAbort, preventCancel, preventClose, signal };
};
const readerSource = (reader, release) => {
    let reading = false, closed = false, stopped = false;
    const end = (controller, error, failed) => {
        if (stopped) return;
        stopped = true;
        if (failed) controller.error(error);
        else controller.close();
        if (release) reader.releaseLock();
    };
    return {
        start(controller) {
            reader.closed.then(() => {
                closed = true;
                if (!reading) end(controller);
            }, error => end(controller, error, true));
        },
        async pull(controller) {
            if (stopped) return;
            reading = true;
            try {
                const { value, done } = await reader.read();
                if (stopped) return;
                if (!done) controller.enqueue(value);
                if (done || closed) end(controller);
            } catch (error) {
                end(controller, error, true);
            } finally {
                reading = false;
            }
        },
        async cancel(reason) {
            stopped = true;
            try { return await reader.cancel(reason); }
            finally { if (release) reader.releaseLock(); }
        }
    };
};
const pipeReadable = (source, destination, options) => {
    if (writableLocked.call(destination) || streamState(source).reader) throw new TypeError("A stream is locked");
    const reader = new ReadableStreamDefaultReader(source);
    try {
        const bridge = new webStreams.ReadableStream(readerSource(reader, false), { highWaterMark: 0 });
        return bridge.pipeTo(destination, options).finally(() => reader.releaseLock());
    } catch (error) {
        reader.releaseLock();
        throw error;
    }
};
const transformReadables = new WeakMap();
class TransformStream extends webStreams.TransformStream {
    constructor(transformer, writableStrategy, readableStrategy) {
        super(transformer, writableStrategy, readableStrategy);
        const reader = super.readable.getReader();
        transformReadables.set(this, new ReadableStream(readerSource(reader, true), { highWaterMark: 0 }));
    }
    get readable() {
        const stream = transformReadables.get(this);
        if (!stream) throw new TypeError("Invalid transform stream");
        return stream;
    }
}

class ReadableStream {
    constructor(source = {}, strategy = {}) {
        const type = source.type;
        if (type !== undefined && String(type) !== "bytes") throw new TypeError("Invalid stream source type");
        const bytes = type !== undefined;
        if (bytes && strategy.size !== undefined) throw new RangeError("Byte streams do not support size algorithms");
        const highWater = strategy.highWaterMark === undefined ? bytes ? 0 : 1 : Number(strategy.highWaterMark);
        if (!(highWater >= 0)) throw new RangeError("Invalid highWaterMark");
        const auto = bytes && source.autoAllocateChunkSize !== undefined ? Number(source.autoAllocateChunkSize) : 0;
        if (bytes && source.autoAllocateChunkSize !== undefined && (!Number.isSafeInteger(auto) || auto <= 0)) throw new TypeError("Invalid autoAllocateChunkSize");
        let pulling = false, again = false, started = false;
        let group, controller;
        const pull = paused => {
            if (paused || !started || group.ended || typeof source.pull !== "function") return;
            if (pulling) { again = true; return; }
            pulling = true;
            Promise.resolve().then(() => source.pull(controller)).then(() => {
                pulling = false;
                if (again) { again = false; group.refresh(); }
            }, error => group.finish(error, true));
        };
        group = new StreamGroup(bytes, highWater, pull, reason => typeof source.cancel === "function" ? source.cancel(reason) : undefined);
        group.sourceBytes = bytes;
        group.auto = auto;
        const state = attachStream(this, group);
        controller = bytes ? new ReadableByteStreamController(byteControllerKey, group) : {
            get desiredSize() { return state.status === "errored" ? null : state.status === "closed" ? 0 : highWater - state.bytes; },
            enqueue(value) { if (group.ended) throw new TypeError("Stream is closed"); group.enqueue(value); },
            close() { if (group.ended) throw new TypeError("Stream is closed"); group.finish(undefined, false); },
            error(error) { group.finish(error, true); }
        };
        const start = typeof source.start === "function" ? source.start(controller) : undefined;
        Promise.resolve(start).then(() => { started = true; group.refresh(); }, error => group.finish(error, true));
    }
    get locked() { return !!streamState(this).reader; }
    getReader(options) {
        const mode = options == null ? undefined : options.mode;
        if (mode !== undefined) {
            if (`${mode}` !== "byob") throw new TypeError("Invalid reader mode");
            return new ReadableStreamBYOBReader(this);
        }
        return new ReadableStreamDefaultReader(this);
    }
    cancel(reason) {
        const state = streamState(this);
        if (state.reader) return Promise.reject(new TypeError("Stream is locked"));
        return state.group.cancelBranch(state, reason);
    }
    tee() { return forkStream(this); }
    pipeTo(destination, options) {
        try { return pipeReadable(this, destination, pipeOptions(options)); }
        catch (error) { return Promise.reject(error); }
    }
    pipeThrough(transform, options) {
        const readable = transform?.readable;
        const writable = transform?.writable;
        streamState(readable);
        pipeReadable(this, writable, pipeOptions(options)).catch(() => {});
        return readable;
    }
}
const initStreamReader = (reader, stream, byob) => {
    const state = streamState(stream);
    if (state.reader || (byob && !state.group.byteMode)) throw new TypeError("Cannot acquire reader");
    const closed = deferredStream();
    closed.promise.catch(() => {});
    readerStates.set(reader, { state, closed, byob });
    state.reader = reader;
    if (state.status === "closed") closed.resolve();
    if (state.status === "errored") closed.reject(state.error);
};
const typedReaderState = (reader, byob) => {
    const entry = readerState(reader);
    if (entry.byob !== byob) throw new TypeError("Invalid reader type");
    return entry;
};
const releaseStreamReader = reader => {
    const state = reader.state;
    if (!state) return;
    const error = new TypeError("Reader was released");
    if (state.status !== "readable") {
        reader.closed = deferredStream();
        reader.closed.promise.catch(() => {});
    }
    reader.closed.reject(error);
    if (state.status === "readable" && state.reads.length && state.reads[0].buffer && !state.orphan) {
        const read = state.reads[0];
        if (state.request) state.orphan = read;
        else if (read.filled) {
            state.queue.unshift(new Uint8Array(read.buffer, read.offset, read.filled).slice());
            state.bytes += read.filled;
        }
    }
    if (!state.orphan) invalidateByteRequest(state);
    for (const read of state.reads.splice(0)) read.reject(error);
    state.reader = null;
    reader.state = null;
    refreshStream(state);
};
class ReadableStreamDefaultReader {
    constructor(stream) { initStreamReader(this, stream, false); }
    get closed() { return typedReaderState(this, false).closed.promise; }
    read() {
        let state;
        try { state = typedReaderState(this, false).state; } catch (error) { return Promise.reject(error); }
        if (!state) return Promise.reject(new TypeError("Reader was released"));
        state.disturbed = true;
        if (state.status === "errored") return Promise.reject(state.error);
        if (state.queue.length) {
            const value = state.queue.shift();
            state.bytes -= state.group.byteMode ? value.byteLength : 1;
            refreshStream(state);
            return Promise.resolve({ value, done: false });
        }
        if (state.status === "closed") return Promise.resolve({ value: undefined, done: true });
        const read = deferredStream();
        if (state.group.auto) {
            try { Object.assign(read, { buffer: new ArrayBuffer(state.group.auto), offset: 0, capacity: state.group.auto, length: state.group.auto, ctor: Uint8Array, element: 1, minimum: 1, filled: 0, auto: true }); }
            catch (error) { return Promise.reject(error); }
        }
        state.reads.push(read);
        state.group.refresh();
        return read.promise;
    }
    cancel(reason) {
        try {
            const state = typedReaderState(this, false).state;
            return state ? state.group.cancelBranch(state, reason) : Promise.reject(new TypeError("Reader was released"));
        } catch (error) { return Promise.reject(error); }
    }
    releaseLock() { releaseStreamReader(typedReaderState(this, false)); }
}
class ReadableStreamBYOBReader {
    constructor(stream) { initStreamReader(this, stream, true); }
    get closed() { return typedReaderState(this, true).closed.promise; }
    read(view, options = {}) {
        try {
            const state = typedReaderState(this, true).state;
            const info = byteViewInfo(view);
            const min = options == null || options.min === undefined ? 1 : Number(options.min);
            if (!Number.isFinite(min) || min < 0 || min > Number.MAX_SAFE_INTEGER) throw new TypeError("Invalid minimum");
            const minimum = Math.trunc(min) * info.element;
            if (!minimum) throw new TypeError("Minimum must be positive");
            if (minimum > info.length) throw new RangeError("Minimum exceeds view");
            if (!state) throw new TypeError("Reader was released");
            state.disturbed = true;
            if (state.status === "errored") throw state.error;
            const read = Object.assign(deferredStream(), info, { buffer: transferByteBuffer(info.buffer), minimum, filled: 0 });
            if (state.status === "closed") return Promise.resolve({ value: readView(read, 0), done: true });
            state.reads.push(read);
            drainByteReads(state);
            refreshStream(state);
            return read.promise;
        } catch (error) { return Promise.reject(error); }
    }
    cancel(reason) {
        try {
            const state = typedReaderState(this, true).state;
            return state ? state.group.cancelBranch(state, reason) : Promise.reject(new TypeError("Reader was released"));
        } catch (error) { return Promise.reject(error); }
    }
    releaseLock() { releaseStreamReader(typedReaderState(this, true)); }
}
const fixedBody = body => {
    const group = new StreamGroup(true, 65536, () => {}, () => {});
    const stream = makeStream(group);
    const bytes = body instanceof ArrayBuffer ? new Uint8Array(body.slice(0)) : utf8Encode(body);
    if (bytes.length) pushStream(streamState(stream), bytes);
    group.finish(undefined, false);
    return stream;
};
const consumeResponse = async (response, quota) => {
    const stream = responseBodies.get(response);
    if (!stream) return new ArrayBuffer(0);
    const state = streamState(stream);
    if (state.reader || state.disturbed) throw new TypeError("Response body is unusable");
    const reader = stream.getReader();
    const chunks = [];
    let size = 0;
    try {
        for (;;) {
            const part = await reader.read();
            if (part.done) break;
            if (!(part.value instanceof Uint8Array)) throw new TypeError("Response stream must contain Uint8Array chunks");
            size += part.value.byteLength;
            if (quota !== undefined && size > quota)
                throw domException("CacheStorage quota exceeded", "QuotaExceededError");
            if (size > 0x7fffffff) throw new RangeError("Response is too large");
            chunks.push(part.value);
        }
        const result = new Uint8Array(size);
        let offset = 0;
        for (const chunk of chunks) { result.set(chunk, offset); offset += chunk.byteLength; }
        return result.buffer;
    } catch (error) {
        reader.cancel(error).catch(() => {});
        throw error;
    } finally {
        if (quota === undefined)
            reader.releaseLock();
    }
};

class Response {
    constructor(body, init) {
        init = init || {};
        this.status = init.status === undefined ? 200 : init.status;
        this.statusText = init.statusText === undefined ? "" : String(init.statusText);
        this.headers = init.headers instanceof Headers ? init.headers : new Headers(init.headers);
        this.url = init.url || "";
        this.redirected = false;
        this.type = "default";
        const extraction = body instanceof ReadableStream ? { body, type: "" } : extractBody(body);
        const extracted = extraction.body;
        if (extracted !== null && [204, 205, 304].includes(this.status))
            throw new TypeError("Response status does not allow a body");
        if (extracted instanceof ReadableStream) {
            if (extracted.locked || streamState(extracted).disturbed) throw new TypeError("Response stream is unusable");
            responseBodies.set(this, extracted);
        } else {
            responseBodies.set(this, extracted === null ? null : fixedBody(extracted));
        }
        if (!this.headers.has("content-type")) {
            if (extraction.type)
                this.headers.set("content-type", extraction.type);
        }
    }
    get ok() { return this.status >= 200 && this.status < 300; }
    get body() { return responseBodies.get(this); }
    get bodyUsed() { return this.body !== null && streamState(this.body).disturbed; }
    text() { return consumeResponse(this).then(buffer => utf8Decode(new Uint8Array(buffer))); }
    json() { return this.text().then(text => JSON.parse(text)); }
    arrayBuffer() { return consumeResponse(this); }
    blob() { return consumeResponse(this).then(buffer => new Blob([buffer], { type: this.headers.get("content-type") || "" })); }
    formData() { return consumeResponse(this).then(buffer => decodeFormBody(buffer, this.headers.get("content-type"))); }
    clone() {
        const copy = new Response(null, { status: this.status, statusText: this.statusText, headers: new Headers(this.headers), url: this.url });
        copy.type = this.type;
        copy.redirected = this.redirected;
        if (this.body) {
            const [first, second] = forkStream(this.body, true);
            responseBodies.set(this, first);
            responseBodies.set(copy, second);
        }
        return copy;
    }
    static json(data, init) {
        const headers = new Headers(init && init.headers);
        headers.set("content-type", "application/json");
        return new Response(JSON.stringify(data), Object.assign({}, init, { headers }));
    }
    static error() { const response = new Response(null, { status: 0, statusText: "" }); response.type = "error"; return response; }
    static redirect(url, status) { return new Response(null, { status: status || 302, headers: { location: String(url) } }); }
}
Object.defineProperty(Response.prototype, Symbol.toStringTag, { value: "Response", configurable: true });
const requestBlobEntries = new WeakMap();
class Request {
    constructor(input, init) {
        init = init || {};
        if (input instanceof Request) {
            this.url = input.url;
            this.method = input.method;
            this.headers = new Headers(input.headers);
            this._body = input._body;
            requestBlobEntries.set(this, requestBlobEntries.get(input));
        } else {
            this.url = new URL(String(input), document.baseURI).href;
            if (this.url.startsWith("blob:"))
                requestBlobEntries.set(this, mh.captureBlobUrl(this.url));
            this.method = "GET";
            this.headers = new Headers();
            this._body = null;
        }
        if (init.method)
            this.method = String(init.method).toUpperCase();
        if (init.headers)
            this.headers = new Headers(init.headers);
        if (init.body !== undefined) {
            const extraction = extractBody(init.body);
            this._body = extraction.body;
            this._bodyType = extraction.type;
        } else if (input instanceof Request) {
            this._bodyType = input._bodyType;
        }
        if (!this.headers.has("content-type") && this._bodyType)
            this.headers.set("content-type", this._bodyType);
        this.signal = init.signal || (input instanceof Request ? input.signal : null);
        this.credentials = init.credentials === undefined ? input instanceof Request ? input.credentials : "same-origin" : String(init.credentials);
        this.mode = init.mode === undefined ? input instanceof Request ? input.mode : "cors" : String(init.mode);
        this.cache = init.cache === undefined ? input instanceof Request ? input.cache : "default" : String(init.cache);
        this.redirect = init.redirect === undefined ? input instanceof Request ? input.redirect : "follow" : String(init.redirect);
        this.referrer = "about:client";
    }
    clone() { return new Request(this); }
}

Object.defineProperty(Request.prototype, Symbol.toStringTag, { value: "Request", configurable: true });

const fetchResource = (input, init, destination, lastEventId) => new Promise((resolve, reject) => {
    let request;
    try {
        request = new Request(input, init);
    } catch (error) {
        reject(error);
        return;
    }
    const signal = request.signal;
    if (signal && signal.aborted) {
        reject(signal.reason);
        return;
    }
    const headers = [];
    for (const [name, value] of request.headers)
        headers.push(name, value);
    let id = 0, settled = false, ended = false, group = null;
    const cleanup = () => { if (signal) signal.removeEventListener("abort", abort); };
    const stop = () => {
        if (ended) return;
        ended = true;
        cleanup();
        if (id) mh.abort(id);
    };
    const abort = () => {
        if (ended && !group) return;
        if (!settled) reject(signal.reason);
        if (group) group.finish(signal.reason, true);
        stop();
    };
    const callback = (event, status, headerText, url, buffer, type, redirected) => {
        if (ended) return;
        if (event === 0) {
            const opaque = type === 2 || type === 3;
            const response = new Response(null, { status: opaque ? 0 : status, statusText: opaque ? "" : statusTexts[status] || "", headers: parseHeaders(headerText), url });
            response.type = type === 2 ? "opaque" : type === 3 ? "opaqueredirect" : type === 1 ? "cors" : "basic";
            response.redirected = !opaque && redirected;
            if (!opaque && request.method !== "HEAD" && ![101, 103, 204, 205, 304].includes(status)) {
                group = new StreamGroup(true, 65536, (paused, peak) => { if (id && !ended) mh.requestPause(id, paused, peak); }, () => Promise.resolve().then(stop));
                group.network = true;
                group.onDrained = cleanup;
                responseBodies.set(response, makeStream(group));
            }
            settled = true;
            resolve(response);
        } else if (event === 1) {
            if (group) group.enqueue(new Uint8Array(buffer));
        } else {
            const error = status ? new TypeError("Failed to fetch response body") : undefined;
            if (!settled) reject(error || new TypeError("Failed to fetch"));
            if (group) group.finish(error, !!error);
            ended = true;
            if (!group) cleanup();
        }
    };
    if (signal) signal.addEventListener("abort", abort);
    try {
        id = mh.request(request.method, request.url, headers, request._body, callback, { mode: request.mode, credentials: request.credentials, cache: request.cache, redirect: request.redirect, destination }, true, requestBlobEntries.get(request), false, false, lastEventId);
        if (!id && !ended) { stop(); reject(new TypeError("Failed to start request")); }
    } catch (error) { stop(); reject(error); }

});

const fetch = (input, init) => fetchResource(input, init, "");

class XMLHttpRequestEventTarget extends EventTarget {}
installHandlers(XMLHttpRequestEventTarget.prototype);
class XMLHttpRequest extends XMLHttpRequestEventTarget {
    constructor() {
        super();
        this.readyState = 0;
        this.status = 0;
        this.statusText = "";
        this._responseType = "";
        this.responseURL = "";
        this._timeout = 0;
        this._synchronous = false;
        this.withCredentials = false;
        this._mimeOverride = "";
        this.upload = new XMLHttpRequestEventTarget();
        this._headers = [];
        this._responseHeaders = new Headers();
        this._text = "";
        this._buffer = null;
        this._blob = null;
        this._id = 0;
        this._timer = 0;
        this._generation = 0;
        this._sending = false;
    }
    _fire(type, loaded) {
        const event = new ProgressEvent(type, { lengthComputable: loaded !== undefined, loaded: loaded || 0, total: loaded || 0 });
        dispatch(this, event);
    }
    _state(value) {
        this.readyState = value;
        dispatch(this, new Event("readystatechange"));
    }
    get timeout() { return this._timeout; }
    set timeout(value) {
        value = (+value) >>> 0;
        if (this._synchronous)
            throw domException("Timeout is unavailable for synchronous requests.", "InvalidAccessError");
        this._timeout = value;
    }
    get responseType() { return this._responseType; }
    set responseType(value) {
        value = String(value);
        if (!["", "arraybuffer", "blob", "document", "json", "text"].includes(value))
            return;
        if (this.readyState === 3 || this.readyState === 4)
            throw domException("The response has started loading.", "InvalidStateError");
        if (this._synchronous)
            throw domException("A response type is unavailable for synchronous requests.", "InvalidAccessError");
        this._responseType = value;
    }
    _resetResponse() {
        this.status = 0;
        this.statusText = "";
        this.responseURL = "";
        this._responseHeaders = new Headers();
        this._text = "";
        this._buffer = this._blob = null;
        this._document = undefined;
    }
    open(methodName, url, async = true, username = null, password = null) {
        const method = String(methodName);
        if (!/^[!#$%&'*+.^_`|~0-9A-Za-z-]+$/.test(method))
            throw domException("Invalid HTTP method.", "SyntaxError");
        const upper = method.toUpperCase();
        if (upper === "CONNECT" || upper === "TRACE" || upper === "TRACK")
            throw domException("Forbidden HTTP method.", "SecurityError");
        let target;
        try {
            target = new URL(String(url), document.baseURI);
        } catch (error) {
            throw domException("Invalid request URL.", "SyntaxError");
        }
        if (username !== null) target.username = String(username);
        if (password !== null) target.password = String(password);
        if (this._id) mh.abort(this._id);
        clearTimeout(this._timer);
        this._id = this._timer = 0;
        this._sending = false;
        ++this._generation;
        if (!async && (this.timeout !== 0 || this.responseType !== "")) {
            this.readyState = 0;
            this._resetResponse();
            throw domException("Timeout and response type are unavailable for synchronous requests.", "InvalidAccessError");
        }
        this._synchronous = !async;
        this._method = ["DELETE", "GET", "HEAD", "OPTIONS", "POST", "PUT"].includes(upper) ? upper : method;
        this._url = target.href;
        requestBlobEntries.set(this, this._url.startsWith("blob:") ? mh.captureBlobUrl(this._url) : undefined);
        this._headers = [];
        this._resetResponse();
        if (this.readyState !== 1)
            this._state(1);
    }
    setRequestHeader(name, value) {
        if (this.readyState !== 1 || this._sending)
            throw domException("The request is not open for setting headers.", "InvalidStateError");
        name = String(name).toLowerCase();
        value = String(value).replace(/^[\t\r\n ]+|[\t\r\n ]+$/g, "");
        if (!/^[!#$%&'*+.^_`|~0-9a-z-]+$/.test(name) || /[\r\n\0]/.test(value))
            throw domException("Invalid HTTP header.", "SyntaxError");
        const index = this._headers.findIndex((entry, offset) => offset % 2 === 0 && entry === name);
        if (index < 0)
            this._headers.push(name, value);
        else
            this._headers[index + 1] += ", " + value;
    }
    overrideMimeType(value) {
        value = String(value);
        if (this.readyState === 3 || this.readyState === 4)
            throw domException("The response has started loading.", "InvalidStateError");
        this._mimeOverride = value || "application/octet-stream";
    }
    send(body) {
        if (this.readyState !== 1 || this._sending)
            throw domException("The object's state must be OPENED.", "InvalidStateError");
        const extraction = this._method === "GET" || this._method === "HEAD" ? { body: null, type: "" } : extractBody(body);
        const payload = extraction.body;
        if (extraction.type && !this._headers.some((value, index) => index % 2 === 0 && value.toLowerCase() === "content-type"))
            this._headers.push("Content-Type", extraction.type);
        const generation = this._generation;
        const options = { mode: "cors", credentials: this.withCredentials ? "include" : "same-origin" };
        this._sending = true;
        if (this._synchronous) {
            let response;
            try {
                response = mh.request(this._method, this._url, this._headers, payload, undefined, options, false, requestBlobEntries.get(this), true, true);
            } finally {
                this._sending = false;
            }
            if (!response || !response[0]) {
                this.readyState = 4;
                throw domException("The request failed.", "NetworkError");
            }
            this._acceptResponse(response[0], response[1], response[2], response[3], response[4]);
            this._finishResponse(generation);
            return;
        }
        this._fire("loadstart", 0);
        if (generation !== this._generation || this.readyState !== 1)
            return;
        if (this.timeout > 0) {
            this._timer = setTimeout(() => {
                if (this.readyState === 4 || !this._id)
                    return;
                mh.abort(this._id);
                this._id = 0;
                this._sending = false;
                this._state(4);
                this._fire("timeout");
                this._fire("loadend");
            }, this.timeout);
        }
        this._id = mh.request(this._method, this._url, this._headers, payload, (status, headerText, statusText, url, buffer) => {
            if (!this._sending || generation !== this._generation)
                return;
            this._id = 0;
            clearTimeout(this._timer);
            if (!status) {
                this._sending = false;
                this._state(4);
                this._fire("error");
                this._fire("loadend");
                return;
            }
            this._acceptResponse(status, headerText, statusText, url, buffer);
            this._state(2);
            if (generation !== this._generation || this.readyState !== 2)
                return;
            if (buffer.byteLength) {
                this._state(3);
                if (generation !== this._generation || this.readyState !== 3)
                    return;
                this._fire("progress", buffer.byteLength);
                if (generation !== this._generation || this.readyState !== 3)
                    return;
            }
            this._finishResponse(generation);
        }, options, false, requestBlobEntries.get(this), true);
        if (!this._id && this._sending && generation === this._generation) {
            clearTimeout(this._timer);
            setTimeout(() => {
                if (this.readyState !== 1 || generation !== this._generation)
                    return;
                this._sending = false;
                this._state(4);
                this._fire("error");
                this._fire("loadend");
            }, 0);
        }
    }
    _acceptResponse(status, headerText, statusText, url, buffer) {
        this.status = status;
        this.statusText = statusText;
        this.responseURL = url.split("#", 1)[0];
        this._responseHeaders = parseHeaders(headerText);
        this._text = null;
        this._buffer = buffer;
    }
    _finishResponse(generation) {
        const loaded = this._buffer.byteLength;
        this._sending = false;
        this._state(4);
        if (generation !== this._generation || this.readyState !== 4)
            return;
        this._fire("load", loaded);
        if (generation === this._generation && this.readyState === 4)
            this._fire("loadend", loaded);
    }
    abort() {
        const generation = ++this._generation;
        if (this._id) mh.abort(this._id);
        clearTimeout(this._timer);
        this._id = this._timer = 0;
        if (this._sending) {
            this._sending = false;
            this._resetResponse();
            this._state(4);
            if (generation !== this._generation || this.readyState !== 4)
                return;
            this._fire("abort");
            if (generation === this._generation && this.readyState === 4)
                this._fire("loadend");
        }
        if (generation === this._generation && this.readyState === 4) {
            this._resetResponse();
            this.readyState = 0;
        }
    }
    getResponseHeader(name) { return this._responseHeaders.get(name); }
    getAllResponseHeaders() {
        let result = "";
        for (const [name, value] of this._responseHeaders)
            result += name + ": " + value + "\r\n";
        return result;
    }
    _responseText() {
        if (this._text === null)
            this._text = this._buffer ? mh.decodeResponseText(this._buffer, this.getResponseHeader("content-type") || "", this._mimeOverride) : "";
        return this._text;
    }
    get responseText() {
        if (this.responseType !== "" && this.responseType !== "text")
            throw domException("The response type is not text.", "InvalidStateError");
        return this.readyState < 3 ? "" : this._responseText();
    }
    get responseXML() {
        if (this.responseType !== "" && this.responseType !== "document")
            throw domException("The response type is neither empty nor document.", "InvalidStateError");
        if (this.readyState !== 4 || !this._buffer)
            return null;
        if (this._document === undefined) {
            const parsed = mh.parseHtmlResponse(this._buffer, this.getResponseHeader("content-type") || "", this._mimeOverride, this.responseType === "document");
            if (parsed) {
                const [responseDocument, encoding, type] = parsed;
                state(responseDocument).documentType = type;
                const data = state(responseDocument);
                data.documentURL = this.responseURL;
                data.characterSet = encoding.toLowerCase() === "utf-8" ? "UTF-8" : encoding;
                this._document = responseDocument;
            } else {
                this._document = null;
            }
        }
        return this._document;
    }
    get response() {
        if (this.readyState !== 4)
            return this.responseType === "" || this.responseType === "text" ? this.responseText : null;
        switch (this.responseType) {
        case "json":
            try {
                return this._buffer ? JSON.parse(utf8Decode(new Uint8Array(this._buffer))) : null;
            } catch (error) {
                return null;
            }
        case "arraybuffer":
            return this._buffer;
        case "document":
            return this.responseXML;
        case "blob":
            return this._blob || (this._blob = new Blob([this._buffer || new ArrayBuffer(0)], { type: this._responseHeaders.get("content-type") || "" }));
        default:
            return this._responseText();
        }
    }
}
for (const [name, value] of [["UNSENT", 0], ["OPENED", 1], ["HEADERS_RECEIVED", 2], ["LOADING", 3], ["DONE", 4]]) {
    XMLHttpRequest[name] = value;
    XMLHttpRequest.prototype[name] = value;
}

const timer = (repeat) => function (callback, delay, ...args) {
    const fn = typeof callback === "function" ? () => callback.apply(global, args) : new Function(String(callback));
    return mh.setTimer(fn, Math.max(0, Number(delay) || 0), repeat);
};
const setTimeout = timer(false);
const setInterval = timer(true);
const clearTimeout = (id) => { if (id) mh.clearTimer(id); };
let frameCallbacks = [];
let frameTimer = 0;
let nextFrameId = 1;
const ensureFrame = () => {
    if (frameTimer)
        return;
    frameTimer = setTimeout(() => {
        frameTimer = 0;
        mh.renderingTick();
        const callbacks = frameCallbacks;
        frameCallbacks = [];
        const now = performance.now();
        for (const entry of callbacks) {
            try {
                entry.callback(now);
            } catch (error) {
                reportError(error);
            }
        }
        if (resizeObservers.size)
            deliverResizeObservers();
    }, mh.documentVisible() ? 16 : 1000);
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
        if (state.handlers.has(type)) this.removeEventListener(type, state.handlers.get(type));
        state.handlers.delete(type);
        if (typeof callback === "function") {
            state.handlers.set(type, callback);
            this.addEventListener(type, callback);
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
        if (state.callback) this.removeEventListener("change", state.callback);
        state.callback = typeof value === "function" ? value : null;
        if (state.callback) this.addEventListener("change", state.callback);
    }
    addListener(callback) { this.addEventListener("change", callback); }
    removeListener(callback) { this.removeEventListener("change", callback); }
}

const geometryObservers = new Set();
let geometryQueued = false;
const scheduleGeometry = () => {
    if (resizeObservers.size && !deliveringResize)
        ensureFrame();
    if (geometryQueued || !geometryObservers.size)
        return;
    geometryQueued = true;
    setTimeout(() => {
        geometryQueued = false;
        for (const observer of Array.from(geometryObservers))
            observer._check(false);
    }, 0);
};
const parseMargin = (text) => {
    const parts = String(text || "0px").trim().split(/\s+/).map((part) => ({ value: parseFloat(part) || 0, percent: /%$/.test(part) }));
    while (parts.length < 4)
        parts.push(parts[parts.length === 3 ? 1 : parts.length === 2 ? 0 : 0]);
    return parts;
};
class IntersectionObserverEntry {
    constructor(init) { Object.assign(this, init); }
}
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
            const left = Math.max(rect[0], bounds.left);
            const top = Math.max(rect[1], bounds.top);
            const right = Math.min(rect[0] + rect[2], bounds.right);
            const bottom = Math.min(rect[1] + rect[3], bounds.bottom);
            const intersecting = connected && right >= left && bottom >= top && (rect[2] > 0 || rect[3] > 0 || (right > left || bottom > top) || (rect[0] >= bounds.left && rect[0] <= bounds.right && rect[1] >= bounds.top && rect[1] <= bounds.bottom));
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
            this._records.push(new IntersectionObserverEntry({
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
            contentRect: { value: Object.freeze(new DOMRect(geometry[0], geometry[1], geometry[2], geometry[3])), enumerable: true },
            contentBoxSize: { value: size(2), enumerable: true },
            borderBoxSize: { value: size(4), enumerable: true },
            devicePixelContentBoxSize: { value: size(6), enumerable: true }
        });
    }
}
const resizeStates = new WeakMap();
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
                        geometry = mh.resizeGeometry(target);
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
                        reportError(event.message);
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
        if (!(target instanceof Element))
            throw new TypeError("Failed to execute 'observe' on 'ResizeObserver': parameter 1 is not of type 'Element'.");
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
        if (!(target instanceof Element))
            throw new TypeError("Failed to execute 'unobserve' on 'ResizeObserver': parameter 1 is not of type 'Element'.");
        const state = resizeStates.get(this);
        state.targets.delete(target);
        if (!state.targets.size)
            resizeObservers.delete(this);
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
        const binary = source instanceof ArrayBuffer || ArrayBuffer.isView(source);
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
    setProperty() { throw domException("Failed to execute 'setProperty': These styles are computed, and therefore read-only.", "NoModificationAllowedError"); }
    removeProperty() { throw domException("Failed to execute 'removeProperty': These styles are computed, and therefore read-only.", "NoModificationAllowedError"); }
    get cssText() { return ""; }
    get length() { return 0; }
    item() { return ""; }
}
const computedProxy = (declaration) => new Proxy(declaration, {
    get(target, property) {
        if (typeof property !== "string" || property in target)
            return Reflect.get(target, property);
        return target.getPropertyValue(camelToKebab(property));
    },
    set() { return true; },
});
const getComputedStyle = (element, pseudo = "") => {
    if (!(element instanceof Element))
        throw new TypeError("Failed to execute 'getComputedStyle' on 'Window': parameter 1 is not of type 'Element'.");
        pseudo = pseudo === null ? "" : `${pseudo}`;
    if (/^::?(?:part|slotted)\(/i.test(pseudo)) throw new TypeError("This pseudo-element cannot be queried.");
    if (/^:(before|after|first-line|first-letter)$/i.test(pseudo)) pseudo = ":" + pseudo;
    return computedProxy(new ComputedStyleDeclaration(element, pseudo.toLowerCase()));
};

const crypto = {
    getRandomValues(array) {
        if (!(array instanceof Int8Array || array instanceof Uint8Array || array instanceof Uint8ClampedArray || array instanceof Int16Array || array instanceof Uint16Array || array instanceof Int32Array || array instanceof Uint32Array || array instanceof BigInt64Array || array instanceof BigUint64Array))
            throw domException("Expected an integer TypedArray.", "TypeMismatchError");
        if (array.byteLength > 65536)
            throw domException("The requested length exceeds 65536 bytes.", "QuotaExceededError");
        mh.randomValues(array.buffer, array.byteOffset, array.byteLength);
        return array;
    },
};
if (/^https:/.test(mh.href())) {
    method(crypto, "randomUUID", () => {
        const bytes = crypto.getRandomValues(new Uint8Array(16));
        bytes[6] = (bytes[6] & 15) | 64;
        bytes[8] = (bytes[8] & 63) | 128;
        const hex = Array.from(bytes, (value) => value.toString(16).padStart(2, "0")).join("");
        return hex.slice(0, 8) + "-" + hex.slice(8, 12) + "-" + hex.slice(12, 16) + "-" + hex.slice(16, 20) + "-" + hex.slice(20);
    });
}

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
    mh.scrollTo(left, top, behavior);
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
        return new PopStateEvent(type, { bubbles, cancelable, state: historyState });
    case "focus":
    case "blur":
        windowFocus = type === "focus";
        return new FocusEvent(type, { bubbles, cancelable, view: global });
    case "hashchange": {
        const oldURL = historyURL ?? location.href;
        historyURL = location.href;
        return new HashChangeEvent(type, { bubbles, cancelable, oldURL, newURL: historyURL });
    }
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
const resolveModule = (identifier, specifier) => {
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
const checkModuleAttributes = (attributes) => {
    if (attributes && Object.keys(attributes).length)
        throw new TypeError("This module import type is not supported.");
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
    record.prepared = Promise.resolve().then(async () => {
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
            checkModuleAttributes(request.attributes);
            const identifier = resolveModule(record.identifier, request.specifier);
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
    checkModuleAttributes(attributes);
    const identifier = resolveModule(base, specifier);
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

mh.register((target, type, bubbles, cancelable, animationName, elapsedTime, pseudoElement, animationId, animationEventKind, animationTimelineTime) => {
    if (type === "colorschemechange" && !target) {
        notifyMediaQueryLists();
        return true;
    }
    if (type === "matterhorn:interactive") {
        setReady("interactive");
        return true;
    }
    if (type === "visibilitychange")
        rescheduleFrame();
    if (type === "DOMContentLoaded")
        mediaObserve();
    else if (type === "load" && !target)
        setReady("complete");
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
        : animationEventKind === 1
        ? new TransitionEvent(type, { bubbles, cancelable, propertyName: animationName, elapsedTime, pseudoElement, transition: animation })
        : new AnimationEvent(type, { bubbles, cancelable, animationName, elapsedTime, pseudoElement, animation });
    trustEvent(event);
    const revert = type === "click" ? legacyPreActivation(target) : null;
    const proceed = dispatch(target || global, event) && !(event instanceof BeforeUnloadEvent && event.returnValue !== "");
    if (type === "click" && proceed && target instanceof Element)
        activateControl(target, revert !== null);
    else if (revert)
        revert();
    if (type === "load" && !target) {
        const show = new PageTransitionEvent("pageshow");
        dispatch(global, show);
    }
    if (type === "resize" && !target)
        notifyMediaQueryLists();
    if (type === "scroll" || type === "resize")
        scheduleGeometry();
    return proceed;
}, prototypeFor, (element) => {
    const previous = currentScript;
    currentScript = element;
    return previous;
}, scheduleGeometry, (element, action, value) => {
    if (action === "frameFocus") {
        if (activeElement !== element || !frameFocused) {
            if (activeElement && !frameFocused && activeElement !== document.body)
                unfocusElement(activeElement, null);
            activeElement = element;
            frameFocused = true;
        }
    } else if (action === "focus") {
        HTMLElement.prototype.focus.call(element);
    } else if (action === "blur") {
        HTMLElement.prototype.blur.call(element);
    } else if (action === "beforeinput" || action === "input") {
        const event = new InputEvent(action, { bubbles: true, cancelable: action === "beforeinput", inputType: "insertReplacementText", data: action === "beforeinput" ? value : null });
        trustEvent(event);
        return dispatch(element, event);
    } else if (action === "change") {
        const event = new Event("change", { bubbles: true });
        trustEvent(event);
        dispatch(element, event);
    } else if (action === "selectionKey") {
        const parts = value.split("+");
        const key = parts.pop();
        const shiftKey = parts.includes("Shift"), ctrlKey = parts.includes("Control"), metaKey = parts.includes("Meta");
        const target = activeElement || document.body || element;
        const event = new KeyboardEvent("keydown", { key, code: key, shiftKey, ctrlKey, metaKey,
            bubbles: true, cancelable: true, composed: true });
        trustEvent(event);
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
        const up = new KeyboardEvent("keyup", { key, code: key, shiftKey, ctrlKey, metaKey, bubbles: true, composed: true });
        trustEvent(up);
        dispatch(activeElement || target, up);
    } else if (action === "dialogKey") {
        const dialog = modalDialogs[modalDialogs.length - 1];
        if (!dialog)
            return true;
        const target = activeElement && !dialogInert(activeElement) ? activeElement : dialog;
        const shift = value === "ShiftTab";
        const key = shift ? "Tab" : value;
        const event = new KeyboardEvent("keydown", { key, code: key, shiftKey: shift, bubbles: true, cancelable: true, composed: true });
        trustEvent(event);
        if (dispatch(target, event) && modalDialogs[modalDialogs.length - 1] === dialog) {
            if (key === "Escape")
                dialog.requestClose();
            else if (key === "Tab") {
                const candidates = dialogCandidates(dialog).filter(element => element.tabIndex >= 0);
                candidates.sort((a, b) => (a.tabIndex || 32768) - (b.tabIndex || 32768));
                const index = candidates.indexOf(activeElement);
                const next = index < 0 ? (shift ? candidates.length - 1 : 0) : (index + (shift ? -1 : 1) + candidates.length) % candidates.length;
                (candidates[next] || dialog).focus();
            }
        }
        const up = new KeyboardEvent("keyup", { key, code: key, shiftKey: shift, bubbles: true, composed: true });
        trustEvent(up);
        dispatch(activeElement || dialog, up);
    } else if (action === "submit") {
        const key = new KeyboardEvent("keydown", { key: "Enter", code: "Enter", bubbles: true, cancelable: true });
        trustEvent(key);
        if (dispatch(element, key) && element.form) {
            const submitter = Array.from(element.form.elements).find((control) => !mh.controlDisabled(control) && control.type === "submit");
            element.form.requestSubmit(submitter || undefined);
        }
        const up = new KeyboardEvent("keyup", { key: "Enter", code: "Enter", bubbles: true });
        trustEvent(up);
        dispatch(element, up);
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
R"js(const cloneStructured = (value, options, Exception = DOMException, packet) => {
    const seen = new Map();
    const transfer = options && options.transfer !== undefined ? Array.from(options.transfer) : [];
    const transferred = new Set();
    const transferredPorts = new Map();
    const fail = () => { throw new Exception("The value could not be cloned.", "DataCloneError"); };
    for (const buffer of transfer) {
        if (transferred.has(buffer))
            fail();
        if (portState.has(buffer)) {
            if (portState.get(buffer).detached)
                fail();
            transferredPorts.set(buffer, packet ? {} : new MessagePort(portKey));
        } else {
            if (!mh.detachBuffer(buffer, false))
                fail();
        }
        transferred.add(buffer);
    }
    const clone = (source) => {
        if (typeof source === "function" || typeof source === "symbol")
            return fail();
        if (source === null || typeof source !== "object")
            return source;
        if (seen.has(source))
            return seen.get(source);
        if (transferredPorts.has(source))
            return transferredPorts.get(source);
        if (packet?.replacements?.has(source))
            return packet.replacements.get(source);
        let result;
        if (packet?.blobs && blobState.has(source)) {
            result = {};
            const data = blobState.get(source);
            const file = fileState.has(source) ? [source.name, source.lastModified] : null;
            packet.blobs.push([result, data.parts, data.type, file]);
        } else if (packet?.views && source instanceof DataView) {
            result = {};
            packet.views.push([result, clone(source.buffer), source.byteOffset, source.byteLength]);
        } else if (source instanceof ArrayBuffer) {
            try { result = ArrayBuffer.prototype.slice.call(source, 0); } catch (error) { fail(); }
        } else if (ArrayBuffer.isView(source)) {
            const buffer = clone(source.buffer);
            const tag = Object.prototype.toString.call(source).slice(8, -1);
            const constructor = { Int8Array, Uint8Array, Uint8ClampedArray, Int16Array, Uint16Array, Int32Array, Uint32Array, Float32Array, Float64Array, BigInt64Array, BigUint64Array }[tag];
            result = source instanceof DataView ? new DataView(buffer, source.byteOffset, source.byteLength) : new constructor(buffer, source.byteOffset, source.length);
        } else if (source instanceof Date)
            result = new Date(source.getTime());
        else if (source instanceof RegExp)
            result = new RegExp(source.source, source.flags);
        else if (fileState.has(source))
            result = new File([source], source.name, { type: source.type, lastModified: source.lastModified });
        else if (blobState.has(source))
            result = source.slice(0, source.size, source.type);
        else if (source instanceof Map) {
            result = new Map();
            seen.set(source, result);
            for (const [key, entry] of Map.prototype.entries.call(source))
                result.set(clone(key), clone(entry));
        } else if (source instanceof Set) {
            result = new Set();
            seen.set(source, result);
            for (const entry of Set.prototype.values.call(source))
                result.add(clone(entry));
        } else if (source instanceof Error) {
            const constructors = { Error, EvalError, RangeError, ReferenceError, SyntaxError, TypeError, URIError };
            const constructor = constructors[source.name] || Error;
            result = new constructor(source.message);
            seen.set(source, result);
            if ("stack" in source)
                result.stack = String(source.stack);
            if (Object.prototype.hasOwnProperty.call(source, "cause"))
                result.cause = clone(source.cause);
        } else {
            const tag = Object.prototype.toString.call(source);
            if (tag === "[object Boolean]" || tag === "[object Number]" || tag === "[object String]" || tag === "[object BigInt]")
                result = Object(source.valueOf());
            else {
                if (tag !== "[object Object]" && tag !== "[object Array]")
                    return fail();
                if (source instanceof Node || source instanceof EventTarget)
                    return fail();
                result = Array.isArray(source) ? new Array(source.length) : {};
                seen.set(source, result);
                for (const key of Object.keys(source))
                    Object.defineProperty(result, key, { value: clone(source[key]), writable: true, enumerable: true, configurable: true });
            }
        }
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
        try { new Uint8Array(buffer); } catch (error) { fail(); }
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
    const blobs = [], views = [];
    const { result, transferredPorts, commit } = cloneStructured(message, { transfer }, Exception, { blobs, views });
    const placeholders = [];
    const endpoints = [];
    for (const [port, placeholder] of transferredPorts) {
        placeholders.push(placeholder);
        endpoints.push(portState.get(port));
    }
    return { graph: [result, placeholders, blobs, views], endpoints, commit };
};
const unpackPortMessage = (graph, endpoints) => {
    const [data, placeholders, blobs, views] = graph;
    if (!endpoints.length && !blobs.length && !views.length)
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
    const result = cloneStructured(data, undefined, DOMException, { replacements });
    return { data: result.result, ports };
};
const broadcastFinalizers = new FinalizationRegistry(id => mh.broadcastClose(id));
const broadcastBrand = target => {
    const state = broadcastState.get(target);
    if (!state)
        throw new TypeError("The object is not a BroadcastChannel.");
    return state;
};
const broadcastReceiver = weak => (failed, graph, origin) => {
    const target = weak.deref();
    if (!target || broadcastState.get(target).closed)
        return;
    let data = null;
    if (!failed) {
        try { data = unpackPortMessage(graph, []).data; }
        catch { failed = true; }
    }
    const event = new MessageEvent(failed ? "messageerror" : "message", { data, origin });
    trustEvent(event);
    dispatch(target, event);
};
class BroadcastChannel extends EventTarget {
    constructor(name) {
        super();
        if (!arguments.length)
            throw new TypeError("BroadcastChannel requires a name.");
        name = `${name}`;
        const state = { name, closed: false, id: 0 };
        broadcastState.set(this, state);
        state.id = mh.broadcastOpen(name, broadcastReceiver(new WeakRef(this)));
        if (state.id)
            broadcastFinalizers.register(this, state.id, this);
    }
    get name() { return broadcastBrand(this).name; }
    postMessage(message) {
        const state = broadcastBrand(this);
        if (!arguments.length)
            throw new TypeError("BroadcastChannel.postMessage requires a message.");
        if (!mh.broadcastActive())
            return;
        if (state.closed)
            throw domException("The broadcast channel is closed.", "InvalidStateError");
        const id = state.id;
        const packet = preparePortMessage(message, [], DOMException);
        if (mh.broadcastActive())
            mh.broadcastPost(id, state.name, packet.graph);
    }
    close() {
        const state = broadcastBrand(this);
        if (state.closed)
            return;
        state.closed = true;
        if (state.id) {
            broadcastFinalizers.unregister(this);
            mh.broadcastClose(state.id);
        }
        state.id = 0;
        refreshBroadcastRetention(this);
    }
}
Object.defineProperty(BroadcastChannel.prototype, Symbol.toStringTag, { configurable: true, value: "BroadcastChannel" });
for (const type of ["message", "messageerror"]) {
    getter(BroadcastChannel.prototype, "on" + type, function () {
        broadcastBrand(this);
        return handlers.get(this)?.get(type) || null;
    }, function (value) {
        broadcastBrand(this);
        let map = handlers.get(this);
        if (!map) {
            map = new Map();
            handlers.set(this, map);
        }
        if (typeof value === "function")
            map.set(type, value);
        else
            map.delete(type);
        refreshBroadcastRetention(this);
    });
}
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
    ...(windowSecureContext ? { StorageManager, Clipboard, ClipboardItem } : {}),
    PluginArray,
    MimeTypeArray,
    screen,
    Screen,
    ScreenOrientation,
    Location,
    localStorage,
    sessionStorage,
    StorageEvent,
    console,
    crypto,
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
    SubmitEvent,
    ValidityState,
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
    DOMRectReadOnly: DOMRect,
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
    RadioNodeList,
    NodeFilter,
    TreeWalker,
    NodeIterator: TreeWalker,
    Range,
    StaticRange,
    Selection,
    MutationObserver,
    WebKitMutationObserver: MutationObserver,
    IntersectionObserver,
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
    ReadableStream,
    ReadableStreamDefaultReader,
    WritableStream: webStreams.WritableStream,
    WritableStreamDefaultWriter: webStreams.WritableStreamDefaultWriter,
    WritableStreamDefaultController: webStreams.WritableStreamDefaultController,
    TransformStream,
    TransformStreamDefaultController: webStreams.TransformStreamDefaultController,
    ByteLengthQueuingStrategy: webStreams.ByteLengthQueuingStrategy,
    CountQueuingStrategy: webStreams.CountQueuingStrategy,
    ReadableStreamBYOBReader,
    ReadableStreamBYOBRequest,
    ReadableByteStreamController,
    FormData,
    FormDataEvent,
    AbortController,
    AbortSignal,
    XMLHttpRequest,
    XMLHttpRequestEventTarget,
    TextEncoder,
    TextDecoder,
    Window,
    History,
    performance,
    Performance,
    PerformanceEntry,
    PerformanceNavigationTiming,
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
    setTimeout,
    setInterval,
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
    blur() {},
    stop() {},
    open(url = "", target = "_blank", features = "") {
        url = `${url}`;
        target = `${target}`;
        features = asciiLower(`${features}`);
        const separator = value => /[\t\n\f\r =,]/.test(value);
        let noopener = false, noreferrer = false, index = 0;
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
        }
        const opened = mh.openWindow(url, target, false, noreferrer ? "no-referrer" : "", noopener || noreferrer);
        return noopener || noreferrer ? null : opened;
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
Object.defineProperty(global, "document", { enumerable: true, get: () => document });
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
for (const [name, value] of [["innerWidth", 0], ["innerHeight", 1], ["outerWidth", 0], ["outerHeight", 1], ["devicePixelRatio", 2]])
    getter(global, name, () => viewport()[value]);
for (const name of ["scrollX", "pageXOffset"])
    getter(global, name, () => mh.scrollPosition()[0]);
for (const name of ["scrollY", "pageYOffset"])
    getter(global, name, () => mh.scrollPosition()[1]);
if (mh.opaqueOrigin()) {
    const opaqueStorage = () => { throw domException("The document has an opaque origin.", "SecurityError"); };
    getter(global, "localStorage", opaqueStorage);
    getter(global, "sessionStorage", opaqueStorage);
    getter(global, "indexedDB", opaqueStorage);
}
getter(global, "length", () => mh.frameRelations(mh.currentFrameId())?.length - 1 || 0);
getter(global, "event", () => currentEvent);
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
const receiveWindowMessage = (failed, graph, origin, source, endpoints) => {
    let message = { data: null, ports: [] };
    if (!failed) {
        try { message = unpackPortMessage(graph, endpoints); }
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

mh.registerFrame(iframeWindow, (window, parent, top, frameElement) => {
    homeWindow = window;
    const properties = { window, self: window, frames: window, globalThis: window, parent, top: top === undefined ? parent : top, frameElement };
    for (const key of ["close", "focus", "blur"])
        properties[key] = window[key];
    for (const key of Object.keys(properties))
        Object.defineProperty(global, key, { configurable: true, writable: true, value: properties[key] });
}, prepareWindowMessage, receiveWindowMessage, DOMException);

const ownWindowDescriptor = Reflect.getOwnPropertyDescriptor;
const getWindowPrototype = Reflect.getPrototypeOf;
const windowNamedLookup = name => {
    if (!name) return undefined;
    for (let prototype = EventTarget.prototype; prototype; prototype = getWindowPrototype(prototype)) {
        if (ownWindowDescriptor(prototype, name)) return undefined;
    }
    const frame = mh.windowNamedFrame(name);
    if (frame !== undefined)
        return frame;
    const elements = mh.windowNamedElements(name);
    if (!elements || elements.length === 1)
        return elements?.[0];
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

const setReady = (value) => {
    readyState = value;
    dispatch(document, new Event("readystatechange"));
};

return {
    fetchEventStream: (input, init, lastEventId) => fetchResource(input, init, "", lastEventId),
    cacheResponseBytes: consumeResponse,
    mediaSourceOrigin: () => mh.origin(),
    registerMediaSourceHooks(attach, detach) {
        attachMediaSource = attach;
        detachMediaSource = detach;
        mediaSourceAttributeChanged = (element, previous, value) => {
            if ((element.localName === "audio" || element.localName === "video")
                && (isMediaSourceUrl(previous) || isMediaSourceUrl(value)))
                mediaLoad(element, false);
        };
    },
    setMediaObjectSource(element, source) {
        mediaElementState(element).objectSource = source;
        mediaLoad(element, true);
    },
    dispatchTrusted(target, event) {
        trustEvent(event);
        dispatch(target, event);
    },
    serializeMessage(data, open) {
        if (blobState.has(data))
            return open ? blobBuffer(data) : blobData(data).size;
        if (data instanceof ArrayBuffer)
            return open ? new Uint8Array(data) : data.byteLength;
        if (ArrayBuffer.isView(data))
            return open ? new Uint8Array(data.buffer, data.byteOffset, data.byteLength) : data.byteLength;
        const text = String(data).toWellFormed();
        return open ? text : utf8Encode(text).length;
    }
};
})(globalThis);
)js";

const usize kPreludeLength = sizeof(kPrelude) - 1;

}
