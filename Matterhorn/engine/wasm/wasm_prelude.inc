R"JS(
(function(W) {
    function defineErrorConstructor(name) {
        const constructor = {
            [name]: function (message) {
                return Reflect.construct(Error, arguments, new.target || constructor);
            }
        }[name];
        Object.setPrototypeOf(constructor, Error);
        Object.defineProperty(constructor, 'prototype', {
            value: Object.create(Error.prototype, {
                constructor: { value: constructor, writable: true, configurable: true },
                name: { value: name, writable: true, configurable: true },
                message: { value: '', writable: true, configurable: true }
            }),
            writable: false,
            enumerable: false,
            configurable: false
        });
        Object.defineProperty(W, name, { value: constructor, writable: true, enumerable: false, configurable: true });
    }
    defineErrorConstructor('CompileError');
    defineErrorConstructor('LinkError');
    defineErrorConstructor('RuntimeError');

    async function readStreamingBytes(source) {
        const resp = await source;
        if (!resp || typeof resp.arrayBuffer !== 'function')
            throw new TypeError('WebAssembly streaming source must resolve to a Response');
        if ('ok' in resp && !resp.ok)
            throw new TypeError('HTTP status not OK for WebAssembly streaming response');
        if (resp.headers && typeof resp.headers.get === 'function') {
            const ct = resp.headers.get('content-type');
            if (ct && ct.toLowerCase().split(';')[0].trim() !== 'application/wasm')
                throw new TypeError('Invalid WebAssembly MIME type: ' + ct);
        }
        return await resp.arrayBuffer();
    }
    W.compileStreaming = async function compileStreaming(source) {
        const buf = await readStreamingBytes(source);
        return W.compile(buf);
    };
    W.instantiateStreaming = async function instantiateStreaming(source) {
        const importObject = arguments[1];
        const buf = await readStreamingBytes(source);
        return W.instantiate(buf, importObject);
    };
})(globalThis.WebAssembly);
)JS"
