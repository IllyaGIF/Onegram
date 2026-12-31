const statics = [
    "__addCalendarData", "__addCalendarLocaleData", "__addLocaleData", "__addTZData", "__addTemporalNamespace", "__addUnitData",
    "__defaultLocale", "__defaultTimeZone", "__formatTemporal", "__getLocaleBrandReaders", "__localeBrandRegistry",
    "__setDefaultTimeZone", "availableLocales", "getDefaultLocale", "getDefaultTimeZone", "localeData",
    "relevantExtensionKeys", "tzData",
];
const constructors = {
    core: "Locale", plural: "PluralRules", number: "NumberFormat", date: "DateTimeFormat", relative: "RelativeTimeFormat",
    list: "ListFormat", display: "DisplayNames",
};
const opening = "(function (__matterhornIntlKey, globalThis, Intl = globalThis.Intl) {\n";

export function hideStatics(name, source) {
    if (!source.startsWith(opening))
        throw new Error(`Review the wrapper of ${name}`);
    let body = source.slice(opening.length);
    const proxied = body.match(/(?<![\w$.])var ([\w$]+)=new Proxy\(function\(/)?.[1];
    const keys = [];
    const rewrite = (pattern, replacement, expected) => {
        let count = 0;
        body = body.replaceAll(pattern, (...found) => (++count, typeof replacement === "string" ? replacement : replacement(...found)));
        if (count < expected)
            throw new Error(`Review FormatJS statics in ${name}: ${pattern}`);
    };
    for (const property of statics) {
        const key = `__matterhornStatic${statics.indexOf(property)}`;
        if (body.includes(key))
            throw new Error(`Reserved static identifier in ${name}`);
        const replaced = body
            .replaceAll(new RegExp(`\\?\\.${property}(?![\\w$])`, "g"), `?.[${key}]`)
            .replaceAll(new RegExp(`\\.${property}(?![\\w$])`, "g"), `[${key}]`)
            .replaceAll(new RegExp(`static ${property}\\(`, "g"), `static[${key}](`)
            .replaceAll(new RegExp(`(?<=[{,])${property}:`, "g"), `[${key}]:`)
            .replaceAll(`"${property}"`, key);
        if (replaced === body)
            continue;
        body = replaced;
        keys.push(proxied ? `${key} = "${property}"` : `${key} = __matterhornIntlKey("@formatjs/${property}")`);
    }
    if (proxied) {
        const constructor = proxied.replaceAll("$", "\\$");
        rewrite(new RegExp(`(?<![\\w$.])${constructor}\\.polyfilled=!0`, "g"), () => `__matterhornRegister(${proxied}, __matterhornStatics)`, 1);
        rewrite(new RegExp(`(?<![\\w$.])${constructor}\\.calendarData(?![\\w$])`, "g"), () => "__matterhornStatics.calendarData", name === "date" ? 1 : 0);
        rewrite(new RegExp(`(?<![\\w$.])${constructor}(?=\\[__matterhornStatic\\d+\\]|,__matterhornStatic\\d+)`, "g"), () => "__matterhornStatics", 1);
        rewrite(new RegExp(`\\(${constructor}(?=,__matterhornIntlKey\\()`, "g"), () => "(__matterhornStatics", name === "date" ? 2 : 0);
        rewrite(new RegExp(`Intl\\.${constructors[name]}(?=\\[__matterhornStatic\\d+\\])`, "g"), () => "__matterhornStatics", 1);
    } else {
        rewrite(/this\.polyfilled=!0/g, "__matterhornRegister(this, this)", 1);
    }
    if (name === "core") {
        for (const field of ["availableCalendars", "hasTimeZone"]) {
            const key = body.match(new RegExp(`([\\w$]+)=__matterhornIntlKey\\("@formatjs/intl-datetimeformat/${field}"\\)`))?.[1].replaceAll("$", "\\$");
            rewrite(new RegExp(`(?<=\\()([\\w$]+)(?=,${key}\\))`, "g"), constructor => `__matterhornStaticsOf(${constructor})`, 1);
        }
    }
    rewrite(/[\w$]+\(([\w$]+),"polyfilled"\)/g, (_, constructor) => `__matterhornRegistered(${constructor})`, 1);
    const remaining = body.match(new RegExp(`(?<![\\w$/])(?:${statics.join("|")}|polyfilled)(?![\\w$" ])`, "g"));
    if (remaining)
        throw new Error(`Review FormatJS statics in ${name}: ${[...new Set(remaining)].join(", ")}`);
    keys.push(`__matterhornStatics = { __proto__: null }`, `__matterhornRegistry = __matterhornIntlKey("@formatjs/constructors")`);
    const defineStatics = proxied ? `Object.defineProperty(Intl, __matterhornIntlKey("@formatjs/${constructors[name]}"), { value: __matterhornStatics, configurable: true });\n` : "";
    return `${opening}const ${keys.join(", ")};
function __matterhornRegister(constructor, statics) {
    const known = Intl[__matterhornRegistry];
    Object.defineProperty(Intl, __matterhornRegistry, { value: { __proto__: null, constructor, statics, known }, configurable: true });
}
function __matterhornRegistered(constructor) {
    for (let entry = Intl[__matterhornRegistry]; entry; entry = entry.known) {
        if (entry.constructor === constructor)
            return { __proto__: null, value: entry.statics };
    }
}
function __matterhornStaticsOf(constructor) {
    return __matterhornRegistered(constructor)?.value ?? constructor;
}
${defineStatics}${body}`;
}
