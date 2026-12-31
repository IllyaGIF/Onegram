import { createContext, runInContext } from "node:vm";

const literal = value => JSON.stringify(value).replace(/[^\x20-\x7e]/g, character => `\\u${character.charCodeAt(0).toString(16).padStart(4, "0")}`);

export function unitBundle(sources) {
    const context = createContext({});
    for (const source of sources)
        runInContext(source, context)(description => Symbol.for(description), runInContext("globalThis", context));
    const { NumberFormat, PluralRules } = runInContext("Intl", context);
    const catalog = new Map();
    for (const [locale, { units }] of Object.entries(NumberFormat.localeData)) {
        const plural = PluralRules.localeData[locale] ?? PluralRules.localeData[locale.split("-")[0]];
        if (!units || typeof plural?.fn !== "function")
            throw new Error(`Review FormatJS unit data for ${locale}`);
        const entry = `() => ({ units: ${literal(units.simple)}, per: ${literal(units.compound.per)}, plural: ${plural.fn} })`;
        catalog.set(entry, [...catalog.get(entry) ?? [], locale]);
    }
    const entries = [...catalog].map(([entry, locales]) => `[${literal(locales)}, ${entry}]`);
    return `(function () {\nreturn [${entries.join(",\n")}];\n})`;
}
