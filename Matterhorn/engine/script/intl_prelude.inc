R"js(let intlInstance = null;
let canonicalLocales = null;
let installIntlCore = null;
let formatjsConstructor = null;
let formatjsLocaleMethod = null;
let loadUnitCatalog = null;
if (!("Intl" in global)) {
    const intlRegistry = new Map();
    const intlRegistryKey = description => {
        description = String(description);
        let key = intlRegistry.get(description);
        if (key === undefined)
            intlRegistry.set(description, key = mh.privateKey(description));
        return key;
    };
    const defineIntlValue = (target, name, value) => Object.defineProperty(target, name, { value, configurable: true, writable: true });
    const formatjsBundles = ["PluralRules", "NumberFormat", "DateTimeFormat", "RelativeTimeFormat", "ListFormat", "DisplayNames"];
    const localeMethodTargets = {
        NumberFormat: [[Number.prototype, "toLocaleString"], [BigInt.prototype, "toLocaleString"]],
        DateTimeFormat: [[Date.prototype, "toLocaleString"], [Date.prototype, "toLocaleDateString"], [Date.prototype, "toLocaleTimeString"]]
    };
    const formatjsConstructors = new Map();
    let intlScope = null;
    loadUnitCatalog = () => mh.installIntl(formatjsBundles.length + 1, intlRegistryKey, intlScope);
    const formatjsMethods = [];
    const lazyLocaleMethods = [];
    let coreInstalling = false;
    installIntlCore = () => {
        if (canonicalLocales !== null)
            return true;
        if (coreInstalling)
            return false;
        intlObject();
        coreInstalling = true;
        try {
            mh.installIntl(0, intlRegistryKey, intlScope);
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
            mh.installIntl(formatjsBundles.indexOf(name) + 1, intlRegistryKey, intlScope);
            constructor = Object.getOwnPropertyDescriptor(intl, name)?.value;
            for (const [target, key] of targets)
                formatjsMethods.push([target, key, Object.getOwnPropertyDescriptor(target, key)?.value]);
            const zone = name === "DateTimeFormat" ? mh.timeZone() : null;
            if (zone !== null) {
                try {
                    intl[intlRegistryKey("@formatjs/DateTimeFormat")].__setDefaultTimeZone(zone);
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
    const intlObject = () => {
        if (intlInstance !== null)
            return intlInstance;
        const intl = {};
        intlInstance = intl;
        intlScope = { __proto__: global, Intl: intl };
        Object.defineProperty(intl, Symbol.toStringTag, { value: "Intl", configurable: true });
        Object.defineProperty(intl, intlRegistryKey("@formatjs/intlHostDefaultLocale"), { value: navigatorLanguages[0], configurable: true });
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
        if (collatorLocaleSet() !== null) {
            defineIntlValue(intl, "Collator", IntlCollator);
            defineIntlValue(intl, "Segmenter", createSegmenter());
        }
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
        return intl;
    };
    for (const [group, targets] of Object.entries(localeMethodTargets)) {
        for (const [prototype, name] of targets) {
            const original = prototype[name];
            const lazy = {
                [name](...args) {
                    void intlObject()[group];
                    const method = prototype[name];
                    return Reflect.apply(method === lazy ? original : method, this, args);
                }
            }[name];
            lazyLocaleMethods.push([prototype, name, lazy, group]);
            defineIntlValue(prototype, name, lazy);
        }
    }
    Object.defineProperty(global, "Intl", {
        configurable: true,
        get() {
            const intl = intlObject();
            defineIntlValue(global, "Intl", intl);
            return intl;
        },
        set(value) { defineIntlValue(global, "Intl", value); }
    });
}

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
const createSegmenter = () => {
    const granularities = ["grapheme", "word", "sentence"];
    const segmenters = new WeakMap(), segmentLists = new WeakMap(), iterators = new WeakMap();
    const stateOf = (states, value, name) => {
        const state = states.get(value);
        if (!state)
            throw new TypeError(`Method ${name} called on incompatible receiver`);
        return state;
    };
    const boundariesOf = state => state.boundaries ??= new Uint32Array(mh.intlData(9, state.input, granularities.indexOf(state.granularity),
        withoutUnicodeExtension(state.locale).replace(/-/g, "_")));
    const segmentAt = (state, position) => {
        const boundaries = boundariesOf(state);
        const index = position ? boundaries[position - 1] >>> 1 : 0;
        const data = { segment: state.input.slice(index, boundaries[position] >>> 1), index, input: state.input };
        if (state.granularity === "word")
            data.isWordLike = (boundaries[position] & 1) === 1;
        return data;
    };
    const Segmenter = function Segmenter(locales, options) {
        if (new.target === undefined)
            throw new TypeError("Constructor Intl.Segmenter requires 'new'");
        const requested = canonicalizeLocaleList(locales);
        if (options === undefined)
            options = Object.create(null);
        else if (options === null || typeof options !== "object" && typeof options !== "function")
            throw new TypeError("The options must be an object");
        intlOption(options, "localeMatcher", "string", ["lookup", "best fit"], "best fit");
        const { locale } = resolveCollatorLocale(requested);
        segmenters.set(this, { locale, granularity: intlOption(options, "granularity", "string", granularities, "grapheme") });
    };
    Object.defineProperty(Segmenter, "length", { value: 0 });
    Object.defineProperty(Segmenter, "prototype", { writable: false });
    const segments = {
        containing(index) {
            const state = stateOf(segmentLists, this, "%Segments.prototype%.containing");
            index = Math.trunc(Number(index)) || 0;
            if (index < 0 || index >= state.input.length)
                return undefined;
            const boundaries = boundariesOf(state);
            let low = 0, high = boundaries.length - 1;
            while (low < high) {
                const middle = low + high >> 1;
                if (boundaries[middle] >>> 1 > index)
                    high = middle;
                else
                    low = middle + 1;
            }
            return segmentAt(state, low);
        },
        [Symbol.iterator]() {
            const iterator = Object.create(iteratorPrototype);
            iterators.set(iterator, { state: stateOf(segmentLists, this, "%Segments.prototype%[Symbol.iterator]"), position: 0 });
            return iterator;
        }
    };
    const iteratorPrototype = Object.create(Object.getPrototypeOf(Object.getPrototypeOf([][Symbol.iterator]())));
    const methods = {
        segment(input) {
            const { locale, granularity } = stateOf(segmenters, this, "Intl.Segmenter.prototype.segment");
            const list = Object.create(segmentsPrototype);
            segmentLists.set(list, { locale, granularity, input: `${input}`, boundaries: null });
            return list;
        },
        resolvedOptions() {
            const { locale, granularity } = stateOf(segmenters, this, "Intl.Segmenter.prototype.resolvedOptions");
            return { locale, granularity };
        },
        next() {
            const iterator = stateOf(iterators, this, "%SegmentIterator.prototype%.next");
            if (iterator.position >= boundariesOf(iterator.state).length)
                return { value: undefined, done: true };
            return { value: segmentAt(iterator.state, iterator.position++), done: false };
        }
    };
    const segmentsPrototype = {};
    method(segmentsPrototype, "containing", segments.containing);
    method(segmentsPrototype, Symbol.iterator, segments[Symbol.iterator]);
    method(iteratorPrototype, "next", methods.next);
    Object.defineProperty(iteratorPrototype, Symbol.toStringTag, { value: "Segmenter String Iterator", configurable: true });
    method(Segmenter, "supportedLocalesOf", {
        supportedLocalesOf(locales, options) { return Reflect.apply(collatorSupportedLocales, undefined, [locales, options]); }
    }.supportedLocalesOf);
    Object.defineProperty(Segmenter.supportedLocalesOf, "length", { value: 1 });
    method(Segmenter.prototype, "segment", methods.segment);
    method(Segmenter.prototype, "resolvedOptions", methods.resolvedOptions);
    Object.defineProperty(Segmenter.prototype, Symbol.toStringTag, { value: "Intl.Segmenter", configurable: true });
    return Segmenter;
};
const collatorSupportedLocales = IntlCollator.supportedLocalesOf;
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
const unitCatalog = new Map();
const unitLocaleData = locale => {
    if (loadUnitCatalog === null)
        return undefined;
    if (!unitCatalog.size) {
        for (const [locales, load] of loadUnitCatalog()) {
            let data;
            for (const name of locales)
                unitCatalog.set(name, () => data ??= load());
        }
    }
    return unitCatalog.get(locale)?.();
};
const unitPatterns = (locale, unit, display) => {
    const data = unitLocaleData(locale);
    if (data === undefined)
        return null;
    const { units, per, plural } = data;
    let forms = units[unit]?.[display];
    if (forms === undefined) {
        const separator = unit.indexOf("-per-");
        const denominator = units[unit.slice(separator + 5)];
        const numerators = separator > 0 ? units[unit.slice(0, separator)]?.[display] : undefined;
        const single = denominator?.[display];
        if (numerators === undefined || single === undefined)
            return null;
        const pattern = denominator.perUnit?.[display]
            ?? per[display].replace("{1}", () => (single.one ?? single.other).replace("{0}", "").trim());
        forms = {};
        for (const category of Object.keys(numerators))
            forms[category] = pattern.replace("{0}", () => numerators[category]);
    }
    return { forms, plural: Object.keys(forms).length > 1 ? plural : null };
};
const unitPattern = ({ forms, plural }, pieces) => {
    if (plural === null)
        return forms.other;
    const digits = type => pieces.filter(piece => piece.type === type).map(piece => piece.value).join("");
    const integer = digits("integer"), fraction = digits("fraction");
    return integer === "" ? forms.other : forms[plural(integer + (fraction && "." + fraction))] ?? forms.other;
};
const splitUnitPattern = pattern => {
    const position = pattern.indexOf("{0}");
    const before = pattern.slice(0, position), after = pattern.slice(position + 3);
    const prefix = before.trimEnd(), suffix = after.trimStart();
    return [["unit", prefix], ["literal", before.slice(prefix.length)], null, ["literal", after.slice(0, after.length - suffix.length)], ["unit", suffix]];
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
    const unitDisplay = read("unitDisplay", "string", ["short", "narrow", "long"], "short");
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
    const nativeStyle = style === "decimal" ? 0 : style === "percent" ? 1 : style === "unit" ? 0
        : currencySign === "accounting" ? (currencyDisplay === "symbol" ? 5 : -1) : currencyStyles[currencyDisplay] ?? -1;
    supported = supported && nativeStyle >= 0 && notation === "standard" && roundingIncrement === 1 && trailingZeroDisplay === "auto"
        && signDisplay === "auto" && (roundingType === "fractionDigits" || roundingType === "significantDigits");
    const fractionRounding = roundingType === "fractionDigits";
    const patterns = supported && fractionRounding && style === "unit" ? unitPatterns(locale, unit, unitDisplay) : null;
    supported = supported && (style !== "unit" || patterns !== null);
    const handle = supported ? mh.numberFormat(icuLocaleId(locale), nativeStyle, style === "currency" ? currency : undefined, minimumIntegerDigits,
        fractionRounding ? minimumFractionDigits : 0, fractionRounding ? maximumFractionDigits : 0,
        fractionRounding ? 0 : minimumSignificantDigits, fractionRounding ? 0 : maximumSignificantDigits,
        numberGroupings.indexOf(String(useGrouping)), roundingModes.indexOf(roundingMode)) : null;
    const resolved = { locale: systemKeyword === undefined ? locale : `${locale}-u-nu-${systemKeyword}`, numberingSystem: defaultSystem, style };
    if (style === "currency")
        Object.assign(resolved, { currency, currencyDisplay, currencySign });
    else if (style === "unit")
        Object.assign(resolved, { unit, unitDisplay });
    resolved.minimumIntegerDigits = minimumIntegerDigits;
    if (fractionRounding)
        Object.assign(resolved, { minimumFractionDigits, maximumFractionDigits });
    else
        Object.assign(resolved, { minimumSignificantDigits, maximumSignificantDigits });
    Object.assign(resolved, { useGrouping, notation, signDisplay, roundingIncrement, roundingMode, roundingPriority, trailingZeroDisplay });
    return { requested, snapshot: reader.snapshot, handle, patterns, resolved, delegate: undefined, format: undefined };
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
    const { patterns } = state;
    if (patterns !== null && Number.isNaN(number)) {
        const delegate = numberDelegate(state);
        return parts ? delegate.formatToParts(number) : delegate.format(number);
    }
    const needsParts = parts || patterns !== null && patterns.plural !== null;
    const result = mh.formatNumber(state.handle, number, needsParts);
    const pieces = needsParts ? numberParts(result, typeof number !== "number" || Number.isFinite(number) ? "integer" : Number.isNaN(number) ? "nan" : "infinity") : null;
    if (patterns === null)
        return parts ? pieces : result;
    const pattern = unitPattern(patterns, pieces);
    if (!parts)
        return pattern.replace("{0}", () => needsParts ? result[0] : result);
    return splitUnitPattern(pattern).flatMap(piece => piece === null ? pieces : piece[1] === "" ? [] : [{ type: piece[0], value: piece[1] }]);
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
)js"
