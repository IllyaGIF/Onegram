# FormatJS

The embedded Intl libraries are used under their accompanying MIT licenses. The bundle includes locale data for English, Russian and Ukrainian, plus the full FormatJS time-zone data. Additional locales require their locale-data modules.

Formatter bundles are evaluated on first use, including locale methods on Date, Number and BigInt. The DateTimeFormat bundle indexes the full time-zone tables on load and unpacks a zone’s transitions when needed. It prepares localized date and time styles on demand.

To reproduce the checked-in bundle, run from this directory.

```sh
npm ci
node build.mjs
```
