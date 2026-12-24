# Web Streams ponyfill

Matterhorn uses web-streams-polyfill 4.2.0 under the MIT license. The embedded bytes come from `dist/ponyfill.js` in the published npm package.

```sh
npm pack web-streams-polyfill@4.2.0
tar -xzf web-streams-polyfill-4.2.0.tgz
python3 -c 'from pathlib import Path; s = Path("package/dist/ponyfill.js").read_bytes(); q = bytes([34]); assert b")webstreams" + q not in s; Path("ponyfill.inc").write_bytes(b"R" + q + b"webstreams(\n" + s + b"\n)webstreams" + q + b"\n")'
```

The npm tarball integrity is `sha512-0rYDzGOh9EZpig92umN5g5D/9A1Kff7k0/mzPSSCY8jEQeYkgRMoY7LhbXtUCWzLCMX0TUE9aoHkjFNB7D9pfA==`.
