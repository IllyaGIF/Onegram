import { build } from "esbuild";
import { readFile, writeFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";
import { hideStatics } from "./statics.mjs";
import { unitBundle } from "./units.mjs";

const directory = fileURLToPath(new URL(".", import.meta.url));
const locales = ["en", "ru", "uk"];
const groups = {
    core: ["intl-getcanonicallocales/polyfill-force.js", "intl-locale/polyfill-force.js"],
    plural: formatter("intl-pluralrules"),
    number: formatter("intl-numberformat"),
    date: [...formatter("intl-datetimeformat"), "intl-datetimeformat/add-all-tz.js"],
    relative: formatter("intl-relativetimeformat"),
    list: formatter("intl-listformat"),
    display: formatter("intl-displaynames"),
};

function formatter(name) {
    return [`${name}/polyfill-force.js`, ...locales.map(locale => `${name}/locale-data/${locale}.js`)];
}

const lazyDateData = {
    name: "lazy-date-data",
    setup(build) {
        build.onLoad({ filter: /intl-datetimeformat[/\\]polyfill-force\.js$/ }, async ({ path }) => {
            let source = await readFile(path, "utf8");
            const before = 'const parts = packedZones[index].split("|"), zone = parts[0];';
            const after = 'zones[zone] = rows;\n\t\tif (data.future?.[zone]) zones[zone].future = data.future[zone];';
            if (!source.includes(before) || !source.includes(after))
                throw new Error("Review FormatJS time-zone unpacking before updating the dependency");
            source = source.replace(before, `const packed = packedZones[index];
            const zone = packed.slice(0, packed.indexOf("|"));
            Object.defineProperty(zones, zone, {
                configurable: true,
                enumerable: true,
                get() {
                    const parts = packed.split("|");`)
                .replace(after, `if (data.future?.[zone]) rows.future = data.future[zone];
                    Object.defineProperty(zones, zone, { value: rows, enumerable: true, configurable: true, writable: true });
                    return rows;
                }
            });`);
            const eagerStyles = `...parseDateTimeStyles({
			dateFormat,
			timeFormat,
			dateTimeFormat,
			dateTimeFormatAtTime,
			intervalFormats
		}),`;
            const stylesLocation = 'for (const calendar in formats) {';
            if (!source.includes(eagerStyles) || !source.includes(stylesLocation))
                throw new Error("Review FormatJS date styles before updating the dependency");
            source = source.replace(eagerStyles, "").replace(stylesLocation, `let styles;
            const styleKeys = ["dateFormat", "timeFormat", "dateTimeFormat"];
            if (dateTimeFormatAtTime) styleKeys.push("dateTimeFormatAtTime");
            for (const key of styleKeys) {
                Object.defineProperty(processedData, key, {
                    configurable: true,
                    enumerable: true,
                    get() {
                        styles ??= parseDateTimeStyles({ dateFormat, timeFormat, dateTimeFormat, dateTimeFormatAtTime, intervalFormats });
                        Object.defineProperty(processedData, key, { value: styles[key], configurable: true, enumerable: true, writable: true });
                        return styles[key];
                    }
                });
            }
            for (const calendar in formats) {`);
            const rangeLoop = '\t\tif (rangePatterns) {\n\t\t\tconst keys = skeletonKeys(rangePatterns);';
            const candidateRanges = 'parseDateTimeSkeleton(skeleton, pattern, findIntervalFormat(skeleton, calendarIntervals, pattern), calendarIntervals.intervalFormatFallback, true)';
            if (!source.includes(rangeLoop) || !source.includes(candidateRanges))
                throw new Error("Review FormatJS interval selection before updating the dependency");
            source = source.replace(rangeLoop, `\t\tif (typeof rangePatterns === "function") rangePatterns = rangePatterns();\n${rangeLoop}`)
                .replace(candidateRanges, 'parseDateTimeSkeleton(skeleton, pattern, () => findIntervalFormat(skeleton, calendarIntervals, pattern), calendarIntervals.intervalFormatFallback, true)');
            const intervalLookup = 'function findIntervalFormat(skeleton, intervalFormats, rawPattern = skeleton) {';
            const localeIntervals = 'd.intervalFormats = expandIntervalFormatTemplates(d.intervalFormats, d.intervalFormatTemplates);';
            const calendarIntervals = 'fields.intervalFormats = expandIntervalFormatTemplates(fields.intervalFormats, fields.intervalFormatTemplates);';
            if (![intervalLookup, localeIntervals, calendarIntervals].every(marker => source.includes(marker)))
                throw new Error("Review FormatJS interval templates before updating the dependency");
            source = source.replace(intervalLookup, `const deferredIntervals = new WeakMap();
                function deferIntervalTemplates(data, templates) {
                    if (!templates) return data;
                    const holder = { intervalFormatFallback: data.intervalFormatFallback };
                    let expanded;
                    deferredIntervals.set(holder, () => expanded ??= expandIntervalFormatTemplates(data, templates));
                    return holder;
                }
                ${intervalLookup}
                    intervalFormats = deferredIntervals.get(intervalFormats)?.() ?? intervalFormats;`)
                .replace(localeIntervals, localeIntervals.replace('expandIntervalFormatTemplates', 'deferIntervalTemplates'))
                .replace(calendarIntervals, calendarIntervals.replace('expandIntervalFormatTemplates', 'deferIntervalTemplates'));
            return { contents: source };
        });
    },
};

const sources = {};
for (const [name, modules] of Object.entries(groups)) {
    const result = await build({
        stdin: {
            contents: modules.map(module => `import "@formatjs/${module}";`).join("\n"),
            resolveDir: directory,
        },
        bundle: true,
        minify: true,
        format: "iife",
        legalComments: "inline",
        plugins: name === "date" ? [lazyDateData] : [],
        write: false,
    });
    const registryKey = 'Symbol.for("@formatjs/';
    if (result.outputFiles[0].text.includes("__matterhornIntlKey"))
        throw new Error(`Reserved registry identifier in ${name}`);
    let source = `(function (__matterhornIntlKey, globalThis, Intl = globalThis.Intl) {\n${result.outputFiles[0].text.replaceAll(registryKey, '__matterhornIntlKey("@formatjs/')}})`;
    if (source.includes(registryKey) || /Symbol\.for\(\s*["'`]@formatjs/.test(source))
        throw new Error(`Review FormatJS registry keys in ${name}`);
    if (name === "date") {
        const constructorFields = /(__matterhornIntlKey\("@formatjs\/intl-datetimeformat\/(?:availableCalendars|hasTimeZone)"\),\{(?:__proto__:null,)?)value\(/g;
        if (source.match(constructorFields)?.length !== 2)
            throw new Error("Review FormatJS hidden constructor fields before updating the dependency");
        source = source.replace(constructorFields, "$1enumerable:!1,value(");
    }
    if (source.includes(')formatjs"'))
        throw new Error(`Invalid raw string delimiter in ${name}`);
    sources[name] = source;
}
sources.units = unitBundle([sources.core, sources.plural, sources.number]);
for (const name of Object.keys(groups))
    sources[name] = hideStatics(name, sources[name]);
const bundles = Object.entries(sources).map(([name, source]) => `{ "matterhorn:intl-${name}", R"formatjs(\n${source})formatjs" },\n`);
await writeFile(new URL("./intl.inc", import.meta.url), bundles.join(""));
