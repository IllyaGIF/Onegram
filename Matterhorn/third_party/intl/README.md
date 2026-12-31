# FormatJS

The embedded Intl libraries are used under their accompanying MIT licenses. The bundle includes locale data for English, Russian and Ukrainian, plus the full FormatJS time-zone data. Additional locales require their locale-data modules.

Formatter bundles are evaluated on first use, including locale methods on Date, Number and BigInt. The units bundle holds only the unit patterns and plural rules taken from the NumberFormat and PluralRules bundles, so native number formatting can add units without loading either of them. The DateTimeFormat bundle indexes the full time-zone tables on load and unpacks a zone’s transitions when needed. It prepares localized date and time styles on demand. FormatJS keeps its locale data and loading functions on the constructors. `statics.mjs` moves them behind private keys, or into an object of their own for NumberFormat and DateTimeFormat, so pages see only the members the standard defines. Object spread drops private keys, and DateTimeFormat spreads its settings.

To reproduce the checked-in bundle, run from this directory.

```sh
npm ci
node build.mjs
```
