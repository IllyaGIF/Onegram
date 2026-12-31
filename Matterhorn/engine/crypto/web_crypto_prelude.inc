R"JS(
(function(N, platform, secure) {
    const token = {};
    const keyStorage = new WeakMap();
    const { DOMException, QuotaExceededError, TypeError, Uint8Array, ArrayBuffer, String, Number, JSON, btoa, atob } = globalThis;
    const uncurry = Function.prototype.bind.bind(Function.prototype.call);
    const getter = (type, name) => uncurry(Object.getOwnPropertyDescriptor(type.prototype, name).get);
    const bufferLength = getter(ArrayBuffer, 'byteLength');
    const arrayBuffer = uncurry(Object.getOwnPropertyDescriptor(Object.getPrototypeOf(Uint8Array.prototype), 'buffer').get);
    const viewBuffer = getter(DataView, 'buffer');
    const arrayTag = uncurry(Object.getOwnPropertyDescriptor(Object.getPrototypeOf(Uint8Array.prototype), Symbol.toStringTag).get);
    const viewLength = uncurry(Object.getOwnPropertyDescriptor(Object.getPrototypeOf(Uint8Array.prototype), 'byteLength').get);
    const isView = ArrayBuffer.isView;
    const integerArrays = ['Int8Array', 'Uint8Array', 'Uint8ClampedArray', 'Int16Array', 'Uint16Array', 'Int32Array', 'Uint32Array', 'BigInt64Array', 'BigUint64Array'];
    const failure = (name, message) => new DOMException(message, name);

    const formats = ['raw', 'pkcs8', 'spki', 'jwk'];
    const usageNames = ['encrypt', 'decrypt', 'sign', 'verify', 'deriveKey', 'deriveBits', 'wrapKey', 'unwrapKey'];
    const cipherUsages = ['encrypt', 'decrypt', 'wrapKey', 'unwrapKey'];
    const derivationUsages = ['deriveKey', 'deriveBits'];
    const hashes = {
        'SHA-1': { id: 1, block: 512, suffix: '1' },
        'SHA-256': { id: 256, block: 512, suffix: '256' },
        'SHA-384': { id: 384, block: 1024, suffix: '384' },
        'SHA-512': { id: 512, block: 1024, suffix: '512' },
    };
    const curves = {
        'P-256': { id: 256, bytes: 32, signature: 'ES256', oid: [0x06, 0x08, 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x03, 0x01, 0x07] },
        'P-384': { id: 384, bytes: 48, signature: 'ES384', oid: [0x06, 0x05, 0x2b, 0x81, 0x04, 0x00, 0x22] },
        'P-521': { id: 521, bytes: 66, signature: 'ES512', oid: [0x06, 0x05, 0x2b, 0x81, 0x04, 0x00, 0x23] },
    };
    const montgomeryCurve = 25519;
    const montgomeryPublicHeader = [0x30, 0x2a, 0x30, 0x05, 0x06, 0x03, 0x2b, 0x65, 0x6e, 0x03, 0x21, 0x00];
    const montgomeryPrivateHeader = [0x30, 0x2e, 0x02, 0x01, 0x00, 0x30, 0x05, 0x06, 0x03, 0x2b, 0x65, 0x6e, 0x04, 0x22, 0x04, 0x20];
    const ellipticOid = [0x06, 0x07, 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x02, 0x01];
    const rsaIdentifier = [0x06, 0x09, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01, 0x05, 0x00];
    const rsaPrivateFields = ['d', 'p', 'q', 'dp', 'dq', 'qi'];

    const copyBytes = source => {
        let buffer = source;
        if (isView(source))
            buffer = arrayTag(source) === undefined ? viewBuffer(source) : arrayBuffer(source);
        let length;
        try { length = bufferLength(buffer); } catch { throw new TypeError('The value is not an ArrayBuffer or a view of one.'); }
        return length ? N.copyBytes(source) : new Uint8Array(0);
    };
    const isBufferSource = value => {
        if (isView(value))
            return true;
        try { bufferLength(value); return true; } catch { return false; }
    };
    const encodeText = text => {
        const bytes = new Uint8Array(text.length);
        for (let index = 0; index < text.length; ++index)
            bytes[index] = text.charCodeAt(index);
        return bytes;
    };
    const concatenate = parts => {
        let length = 0;
        for (const part of parts)
            length += part.length;
        const result = new Uint8Array(length);
        let offset = 0;
        for (const part of parts) {
            result.set(part, offset);
            offset += part.length;
        }
        return result;
    };
    const equalBytes = (first, second) => {
        if (first.length !== second.length)
            return false;
        let difference = 0;
        for (let index = 0; index < first.length; ++index)
            difference |= first[index] ^ second[index];
        return difference === 0;
    };
    const toUnsigned = (value, bits) => {
        const number = Number(value);
        if (!Number.isFinite(number) || Math.trunc(number) < 0 || Math.trunc(number) >= 2 ** bits)
            throw new TypeError('The number is outside of the supported range.');
        return Math.trunc(number);
    };
    const encodeUrl = bytes => {
        let text = '';
        for (let index = 0; index < bytes.length; ++index)
            text += String.fromCharCode(bytes[index]);
        return btoa(text).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
    };
    const decodeUrl = (jwk, name) => {
        const text = jwk[name];
        if (text === undefined || !/^[A-Za-z0-9_-]*$/.test(text) || text.length % 4 === 1)
            throw failure('DataError', `The JWK member "${name}" is missing or is not base64url data.`);
        const binary = atob(text.replace(/-/g, '+').replace(/_/g, '/'));
        const bytes = new Uint8Array(binary.length);
        for (let index = 0; index < binary.length; ++index)
            bytes[index] = binary.charCodeAt(index);
        return bytes;
    };
    const decodeFixed = (jwk, name, length) => {
        const bytes = decodeUrl(jwk, name);
        if (bytes.length !== length)
            throw failure('DataError', `The JWK member "${name}" has an invalid length.`);
        return bytes;
    };
    const decodeInteger = (jwk, name) => {
        const bytes = decodeUrl(jwk, name);
        if (!bytes.length || !bytes[0])
            throw failure('DataError', `The JWK member "${name}" is not a valid integer.`);
        return bytes;
    };

    const element = (tag, ...parts) => {
        const content = concatenate(parts);
        const size = [];
        if (content.length < 128) {
            size.push(content.length);
        } else {
            for (let rest = content.length; rest; rest >>= 8)
                size.unshift(rest & 255);
            size.unshift(128 | size.length);
        }
        return concatenate([[tag, ...size], content]);
    };
    const sequence = (...parts) => element(0x30, ...parts);
    const significant = bytes => {
        let start = 0;
        while (start < bytes.length - 1 && !bytes[start])
            ++start;
        return bytes.subarray(start);
    };
    const integer = bytes => {
        const digits = significant(bytes);
        return digits[0] & 128 ? element(2, [0], digits) : element(2, digits);
    };
    const smallInteger = value => element(2, [value]);

    const cipherMembers = {
        'AES-CBC': source => ({ iv: copyBytes(required(source, 'iv')) }),
        'AES-CTR': source => ({ counter: copyBytes(required(source, 'counter')), length: toUnsigned(required(source, 'length'), 8) }),
        'AES-GCM': source => ({
            additionalData: optional(source, 'additionalData', copyBytes), iv: copyBytes(required(source, 'iv')),
            tagLength: optional(source, 'tagLength', value => toUnsigned(value, 8)),
        }),
        'RSA-OAEP': source => ({ label: optional(source, 'label', copyBytes) }),
    };
    const required = (source, name) => {
        const value = source[name];
        if (value === undefined)
            throw new TypeError(`The algorithm member "${name}" is required.`);
        return value;
    };
    const optional = (source, name, convert) => {
        const value = source[name];
        return value === undefined ? undefined : convert(value);
    };
    const hashMember = source => normalize('digest', required(source, 'hash')).name;
    const hashOnly = source => ({ hash: hashMember(source) });
    const curveMember = source => ({ namedCurve: `${required(source, 'namedCurve')}` });
    const aesLength = source => ({ length: toUnsigned(required(source, 'length'), 16) });
    const macMembers = source => ({ hash: hashMember(source), length: optional(source, 'length', value => toUnsigned(value, 32)) });
    const agreementMembers = source => {
        const key = required(source, 'public');
        if (!keyStorage.has(key))
            throw new TypeError('The algorithm member "public" is not a CryptoKey.');
        return { public: keyStorage.get(key) };
    };
    const rsaMembers = source => {
        const modulusLength = toUnsigned(required(source, 'modulusLength'), 32);
        const publicExponent = required(source, 'publicExponent');
        if (!isView(publicExponent) || arrayTag(publicExponent) !== 'Uint8Array')
            throw new TypeError('The algorithm member "publicExponent" is not a Uint8Array.');
        return { modulusLength, publicExponent: copyBytes(publicExponent), hash: hashMember(source) };
    };
    const none = () => ({});
    const rsaSignature = { sign: none, verify: none, generateKey: rsaMembers, importKey: hashOnly, exportKey: none };
    const blockCipher = name => ({
        encrypt: cipherMembers[name], decrypt: cipherMembers[name],
        generateKey: aesLength, importKey: none, exportKey: none, keyLength: aesLength,
    });
    const derivation = members => ({ deriveBits: members, importKey: none, keyLength: none });
    const registry = {
        'SHA-1': { digest: none }, 'SHA-256': { digest: none }, 'SHA-384': { digest: none }, 'SHA-512': { digest: none },
        'AES-CBC': blockCipher('AES-CBC'), 'AES-CTR': blockCipher('AES-CTR'), 'AES-GCM': blockCipher('AES-GCM'),
        'AES-KW': { wrapKey: none, unwrapKey: none, generateKey: aesLength, importKey: none, exportKey: none, keyLength: aesLength },
        'HMAC': { sign: none, verify: none, generateKey: macMembers, importKey: macMembers, exportKey: none, keyLength: macMembers },
        'PBKDF2': derivation(source => ({
            hash: hashMember(source), iterations: toUnsigned(required(source, 'iterations'), 32), salt: copyBytes(required(source, 'salt')),
        })),
        'HKDF': derivation(source => ({
            hash: hashMember(source), info: copyBytes(required(source, 'info')), salt: copyBytes(required(source, 'salt')),
        })),
        'ECDSA': { sign: hashOnly, verify: hashOnly, generateKey: curveMember, importKey: curveMember, exportKey: none },
        'ECDH': { generateKey: curveMember, importKey: curveMember, exportKey: none, deriveBits: agreementMembers },
        'X25519': { generateKey: none, importKey: none, exportKey: none, deriveBits: agreementMembers },
        'RSASSA-PKCS1-v1_5': rsaSignature,
        'RSA-PSS': { ...rsaSignature, sign: source => ({ saltLength: toUnsigned(required(source, 'saltLength'), 32) }),
            verify: source => ({ saltLength: toUnsigned(required(source, 'saltLength'), 32) }) },
        'RSA-OAEP': { encrypt: cipherMembers['RSA-OAEP'], decrypt: cipherMembers['RSA-OAEP'], generateKey: rsaMembers, importKey: hashOnly, exportKey: none },
    };
    const upper = text => text.replace(/[a-z]+/g, letters => letters.toUpperCase());
    const registeredNames = new Map(Object.keys(registry).map(name => [upper(name), name]));

    const isObject = value => value !== null && (typeof value === 'object' || typeof value === 'function');
    const identifier = value => isObject(value) ? value : `${value}`;
    function normalize(operation, algorithm) {
        const source = isObject(algorithm) ? algorithm : { __proto__: null, name: `${algorithm}` };
        const requested = `${required(source, 'name')}`;
        const name = registeredNames.get(upper(requested));
        const members = name === undefined ? undefined : registry[name][operation];
        if (!members)
            throw failure('NotSupportedError', `The algorithm "${requested}" does not support this operation.`);
        return { name, ...members(source) };
    }

    const keyState = key => {
        const state = keyStorage.get(key);
        if (!state)
            throw new TypeError('The value is not a CryptoKey.');
        return state;
    };
    const convertFormat = value => {
        const format = `${value}`;
        if (!formats.includes(format))
            throw new TypeError(`"${format}" is not a valid key format.`);
        return format;
    };
    const convertUsages = value => {
        if (!isObject(value) || typeof value[Symbol.iterator] !== 'function')
            throw new TypeError('The key usages are not a sequence.');
        const requested = Array.from(value, String);
        for (const usage of requested) {
            if (!usageNames.includes(usage))
                throw new TypeError(`"${usage}" is not a valid key usage.`);
        }
        return usageNames.filter(usage => requested.includes(usage));
    };
    const jwkText = ['alg', 'crv', 'd', 'dp', 'dq', 'e', 'k', 'kty', 'n', 'p', 'q', 'qi', 'use', 'x', 'y'];
    const convertJwk = value => {
        if (value === undefined || value === null)
            return {};
        if (!isObject(value))
            throw new TypeError('The key data is not a JSON web key.');
        const result = {};
        for (const name of jwkText) {
            if (value[name] !== undefined)
                result[name] = `${value[name]}`;
        }
        if (value.ext !== undefined)
            result.ext = !!value.ext;
        if (value.key_ops !== undefined) {
            if (!isObject(value.key_ops) || typeof value.key_ops[Symbol.iterator] !== 'function')
                throw new TypeError('The JWK member "key_ops" is not a sequence.');
            result.key_ops = Array.from(value.key_ops, String);
        }
        result.multiplePrimes = value.oth !== undefined;
        return result;
    };
    const checkUsages = (usages, allowed) => {
        if (usages.some(usage => !allowed.includes(usage)))
            throw failure('SyntaxError', 'The key cannot be used for the requested operations.');
    };
    const requireUsages = usages => {
        if (!usages.length)
            throw failure('SyntaxError', 'The key usages cannot be empty.');
    };
    const checkJwk = (jwk, kty, use, algorithm, extractable, usages) => {
        if (jwk.kty !== kty)
            throw failure('DataError', `The JWK member "kty" is not "${kty}".`);
        if (usages.length && jwk.use !== undefined && jwk.use !== use)
            throw failure('DataError', 'The JWK member "use" does not permit the requested usages.');
        if (jwk.key_ops !== undefined && (new Set(jwk.key_ops).size !== jwk.key_ops.length || usages.some(usage => !jwk.key_ops.includes(usage))))
            throw failure('DataError', 'The JWK member "key_ops" does not permit the requested usages.');
        if (jwk.ext === false && extractable)
            throw failure('DataError', 'The JWK does not permit an extractable key.');
        if (algorithm !== undefined && jwk.alg !== undefined && jwk.alg !== algorithm)
            throw failure('DataError', `The JWK member "alg" is not "${algorithm}".`);
    };

    class CryptoKey {
        constructor(access, state) {
            if (access !== token)
                throw new TypeError('Illegal constructor');
            keyStorage.set(this, state);
        }
        get type() { return keyState(this).type; }
        get extractable() { return keyState(this).extractable; }
        get algorithm() {
            const state = keyState(this);
            if (!state.algorithmObject) {
                const { hash, publicExponent, ...rest } = state.algorithm;
                state.algorithmObject = rest;
                if (publicExponent !== undefined)
                    rest.publicExponent = N.copyBytes(publicExponent);
                if (hash !== undefined)
                    rest.hash = { name: hash };
            }
            return state.algorithmObject;
        }
        get usages() {
            const state = keyState(this);
            return state.usagesObject ??= state.usages.slice();
        }
    }
    const createKey = (type, extractable, algorithm, usages, data) =>
        new CryptoKey(token, { type, extractable, algorithm, usages, data, algorithmObject: null, usagesObject: null });
    const createPair = (publicUsages, privateUsages, usages, extractable, algorithm, publicData, privateData) => ({
        publicKey: createKey('public', true, algorithm, usages.filter(usage => publicUsages.includes(usage)), publicData),
        privateKey: createKey('private', extractable, algorithm, usages.filter(usage => privateUsages.includes(usage)), privateData),
    });
    const checkPairUsages = (usages, publicUsages, privateUsages) => {
        checkUsages(usages, [...publicUsages, ...privateUsages]);
        requireUsages(usages.filter(usage => privateUsages.includes(usage)));
    };

    const symmetric = usages => ({
        generate(algorithm, extractable, requested) {
            checkUsages(requested, usages);
            requireUsages(requested);
            checkAesLength(algorithm.length);
            const raw = N.randomBytes(new Uint8Array(algorithm.length / 8));
            return createKey('secret', extractable, algorithm, requested, { raw });
        },
        import(format, data, algorithm, extractable, requested) {
            if (format !== 'raw' && format !== 'jwk')
                throw failure('NotSupportedError', 'This key format is not supported for the algorithm.');
            checkUsages(requested, usages);
            let raw = data;
            if (format === 'jwk') {
                if (data.kty !== 'oct')
                    throw failure('DataError', 'The JWK member "kty" is not "oct".');
                raw = decodeUrl(data, 'k');
            }
            const length = raw.length * 8;
            if (length !== 128 && length !== 192 && length !== 256)
                throw failure('DataError', 'The length of an AES key must be 128, 192 or 256 bits.');
            if (format === 'jwk')
                checkJwk(data, 'oct', 'enc', `A${length}${algorithm.name.slice(4)}`, extractable, requested);
            return createKey('secret', extractable, { name: algorithm.name, length }, requested, { raw });
        },
        export(format, key) {
            if (format === 'raw')
                return N.copyBytes(key.data.raw).buffer;
            if (format === 'jwk')
                return { alg: `A${key.algorithm.length}${key.algorithm.name.slice(4)}`, ext: key.extractable, k: encodeUrl(key.data.raw), key_ops: key.usages.slice(), kty: 'oct' };
            throw failure('NotSupportedError', 'This key format is not supported for the algorithm.');
        },
    });
    const checkAesLength = length => {
        if (length !== 128 && length !== 192 && length !== 256)
            throw failure('OperationError', 'The length of an AES key must be 128, 192 or 256 bits.');
        return length;
    };
    const clearTail = (raw, length) => {
        if (length % 8)
            raw[raw.length - 1] &= 0xff << (8 - length % 8);
        return raw;
    };
    const mac = {
        generate(algorithm, extractable, usages) {
            checkUsages(usages, ['sign', 'verify']);
            requireUsages(usages);
            const { hash, length = hashes[hash].block } = algorithm;
            if (!length)
                throw failure('OperationError', 'The length of an HMAC key cannot be zero.');
            if (length > 65536 * 8)
                throw failure('OperationError', 'The length of the HMAC key is too large.');
            const raw = clearTail(N.randomBytes(new Uint8Array(Math.ceil(length / 8))), length);
            return createKey('secret', extractable, { name: 'HMAC', length, hash }, usages, { raw });
        },
        import(format, data, { hash, length }, extractable, usages) {
            if (format !== 'raw' && format !== 'jwk')
                throw failure('NotSupportedError', 'This key format is not supported for the algorithm.');
            checkUsages(usages, ['sign', 'verify']);
            let raw = data;
            if (format === 'jwk') {
                checkJwk(data, 'oct', 'sig', `HS${hashes[hash].suffix}`, extractable, usages);
                raw = decodeUrl(data, 'k');
            }
            const available = raw.length * 8;
            if (!available || (length !== undefined && (length > available || length <= available - 8)))
                throw failure('DataError', 'The length of the HMAC key is invalid.');
            const bits = length ?? available;
            return createKey('secret', extractable, { name: 'HMAC', length: bits, hash }, usages, { raw: clearTail(raw, bits) });
        },
        export(format, key) {
            if (format === 'raw')
                return N.copyBytes(key.data.raw).buffer;
            if (format === 'jwk')
                return { alg: `HS${hashes[key.algorithm.hash].suffix}`, ext: key.extractable, k: encodeUrl(key.data.raw), key_ops: key.usages.slice(), kty: 'oct' };
            throw failure('NotSupportedError', 'This key format is not supported for the algorithm.');
        },
    };
    const secretOnly = {
        import(format, data, { name }, extractable, usages) {
            if (format !== 'raw')
                throw failure('NotSupportedError', 'This key format is not supported for the algorithm.');
            checkUsages(usages, derivationUsages);
            if (extractable)
                throw failure('SyntaxError', `${name} keys cannot be extractable.`);
            return createKey('secret', false, { name }, usages, { raw: data });
        },
    };
    const curveOf = name => {
        if (!Object.hasOwn(curves, name))
            throw failure('NotSupportedError', `The curve "${name}" is not supported.`);
        return curves[name];
    };
    const elliptic = (publicUsages, privateUsages, use) => ({
        generate(algorithm, extractable, usages) {
            checkUsages(usages, [...publicUsages, ...privateUsages]);
            const curve = curveOf(algorithm.namedCurve);
            requireUsages(usages.filter(usage => privateUsages.includes(usage)));
            const pair = N.ecGenerate(curve.id);
            const point = new Uint8Array(pair.pub);
            return createPair(publicUsages, privateUsages, usages, extractable, algorithm, { point }, { point, scalar: new Uint8Array(pair.priv) });
        },
        import(format, data, algorithm, extractable, usages) {
            const isPrivate = format === 'pkcs8' || (format === 'jwk' && data.d !== undefined);
            checkUsages(usages, isPrivate ? privateUsages : publicUsages);
            const curve = curveOf(algorithm.namedCurve);
            const readPoint = bytes => {
                const point = N.ecNormalizePublic(curve.id, bytes);
                if (point === null)
                    throw failure('DataError', 'The public key is not a point of the curve.');
                return new Uint8Array(point);
            };
            if (format === 'raw')
                return createKey('public', extractable, algorithm, usages, { point: readPoint(data) });
            if (format === 'jwk') {
                checkJwk(data, 'EC', use, use === 'sig' ? curve.signature : undefined, extractable, usages);
                if (data.crv !== algorithm.namedCurve)
                    throw failure('DataError', 'The JWK member "crv" does not match the algorithm.');
                const point = readPoint(concatenate([[4], decodeFixed(data, 'x', curve.bytes), decodeFixed(data, 'y', curve.bytes)]));
                if (!isPrivate)
                    return createKey('public', extractable, algorithm, usages, { point });
                const scalar = decodeFixed(data, 'd', curve.bytes);
                if (!equalBytes(new Uint8Array(N.ecPublicFromPrivate(curve.id, scalar)), point))
                    throw failure('DataError', 'The private key does not match the public key.');
                return createKey('private', extractable, algorithm, usages, { point, scalar });
            }
            const parsed = N.ecImportDer(isPrivate, data);
            if (parsed.curveId !== curve.id)
                throw failure('DataError', 'The curve of the key does not match the algorithm.');
            const point = new Uint8Array(parsed.pub);
            return createKey(isPrivate ? 'private' : 'public', extractable, algorithm, usages, isPrivate ? { point, scalar: new Uint8Array(parsed.priv) } : { point });
        },
        export(format, key) {
            const { point, scalar } = key.data;
            const { bytes, oid } = curves[key.algorithm.namedCurve];
            if (format === 'jwk') {
                const result = { crv: key.algorithm.namedCurve, ext: key.extractable, key_ops: key.usages.slice(), kty: 'EC',
                    x: encodeUrl(point.subarray(1, 1 + bytes)), y: encodeUrl(point.subarray(1 + bytes)) };
                if (scalar)
                    result.d = encodeUrl(scalar);
                return result;
            }
            requireType(key, format === 'pkcs8' ? 'private' : 'public');
            if (format === 'raw')
                return N.copyBytes(point).buffer;
            const kind = sequence(ellipticOid, oid);
            if (format === 'spki')
                return sequence(kind, element(3, [0], point)).buffer;
            return sequence(smallInteger(0), kind, element(4, sequence(smallInteger(1), element(4, scalar), element(0xa1, element(3, [0], point))))).buffer;
        },
    });
    const requireType = (key, type) => {
        if (key.type !== type)
            throw failure('InvalidAccessError', `This operation requires a ${type} key.`);
    };
    const readHeader = (data, header) => {
        if (data.length !== header.length + 32 || !equalBytes(data.subarray(0, header.length), header))
            throw failure('DataError', 'The key data is invalid.');
        return N.copyBytes(data.subarray(header.length));
    };
    const montgomery = {
        generate(algorithm, extractable, usages) {
            checkPairUsages(usages, [], derivationUsages);
            const pair = N.ecGenerate(montgomeryCurve);
            const point = new Uint8Array(pair.pub);
            return createPair([], derivationUsages, usages, extractable, algorithm, { point }, { point, scalar: new Uint8Array(pair.priv) });
        },
        import(format, data, algorithm, extractable, usages) {
            const isPrivate = format === 'pkcs8' || (format === 'jwk' && data.d !== undefined);
            checkUsages(usages, isPrivate ? derivationUsages : []);
            let point, scalar;
            if (format === 'jwk') {
                checkJwk(data, 'OKP', 'enc', undefined, extractable, usages);
                if (data.crv !== 'X25519')
                    throw failure('DataError', 'The JWK member "crv" is not "X25519".');
                point = decodeFixed(data, 'x', 32);
                if (isPrivate)
                    scalar = decodeFixed(data, 'd', 32);
            } else if (format === 'raw') {
                if (data.length !== 32)
                    throw failure('DataError', 'The length of the public key is invalid.');
                point = data;
            } else if (format === 'spki') {
                point = readHeader(data, montgomeryPublicHeader);
            } else {
                scalar = readHeader(data, montgomeryPrivateHeader);
            }
            if (!isPrivate)
                return createKey('public', extractable, algorithm, usages, { point });
            const derived = new Uint8Array(N.ecPublicFromPrivate(montgomeryCurve, scalar));
            if (point && !equalBytes(point, derived))
                throw failure('DataError', 'The private key does not match the public key.');
            return createKey('private', extractable, algorithm, usages, { point: derived, scalar });
        },
        export(format, key) {
            const { point, scalar } = key.data;
            if (format === 'jwk') {
                const result = { crv: 'X25519', ext: key.extractable, key_ops: key.usages.slice(), kty: 'OKP', x: encodeUrl(point) };
                if (scalar)
                    result.d = encodeUrl(scalar);
                return result;
            }
            requireType(key, format === 'pkcs8' ? 'private' : 'public');
            if (format === 'raw')
                return N.copyBytes(point).buffer;
            return (format === 'spki' ? concatenate([montgomeryPublicHeader, point]) : concatenate([montgomeryPrivateHeader, scalar])).buffer;
        },
    };
    const bitLength = bytes => bytes.length * 8 - Math.clz32(bytes[0]) + 24;
    const rsaNames = { 'RSASSA-PKCS1-v1_5': suffix => `RS${suffix}`, 'RSA-PSS': suffix => `PS${suffix}`, 'RSA-OAEP': suffix => suffix === '1' ? 'RSA-OAEP' : `RSA-OAEP-${suffix}` };
    const rsaKeyName = ({ name, hash }) => rsaNames[name](hashes[hash].suffix);
    const rsa = (publicUsages, privateUsages, use) => ({
        generate(algorithm, extractable, usages) {
            checkPairUsages(usages, publicUsages, privateUsages);
            const parts = N.rsaGenerate(algorithm.modulusLength, algorithm.publicExponent);
            return createPair(publicUsages, privateUsages, usages, extractable, algorithm, { n: parts.n, e: parts.e }, parts);
        },
        import(format, data, algorithm, extractable, usages) {
            if (format === 'raw')
                throw failure('NotSupportedError', 'This key format is not supported for the algorithm.');
            const isPrivate = format === 'pkcs8' || (format === 'jwk' && data.d !== undefined);
            checkUsages(usages, isPrivate ? privateUsages : publicUsages);
            let parts;
            if (format === 'jwk') {
                checkJwk(data, 'RSA', use, rsaKeyName(algorithm), extractable, usages);
                if (data.multiplePrimes)
                    throw failure('NotSupportedError', 'RSA keys with more than two primes are not supported.');
                parts = {};
                for (const name of isPrivate ? ['n', 'e', ...rsaPrivateFields] : ['n', 'e'])
                    parts[name] = decodeInteger(data, name).buffer;
                if (!N.rsaCheck(isPrivate, parts))
                    throw failure('DataError', 'The RSA key is invalid.');
            } else {
                parts = N.rsaImportDer(isPrivate, data);
            }
            const kind = { name: algorithm.name, modulusLength: bitLength(new Uint8Array(parts.n)), publicExponent: new Uint8Array(parts.e), hash: algorithm.hash };
            return createKey(isPrivate ? 'private' : 'public', extractable, kind, usages, parts);
        },
        export(format, key) {
            const field = name => new Uint8Array(key.data[name]);
            const isPrivate = key.type === 'private';
            if (format === 'jwk') {
                const result = { alg: rsaKeyName(key.algorithm), ext: key.extractable, key_ops: key.usages.slice(), kty: 'RSA' };
                for (const name of isPrivate ? ['n', 'e', ...rsaPrivateFields] : ['n', 'e'])
                    result[name] = encodeUrl(significant(field(name)));
                return result;
            }
            if (format === 'raw')
                throw failure('NotSupportedError', 'This key format is not supported for the algorithm.');
            requireType(key, format === 'pkcs8' ? 'private' : 'public');
            const kind = sequence(rsaIdentifier);
            const fields = ['n', 'e'].map(name => integer(field(name)));
            if (format === 'spki')
                return sequence(kind, element(3, [0], sequence(...fields))).buffer;
            const all = [...fields, ...rsaPrivateFields.map(name => integer(field(name)))];
            return sequence(smallInteger(0), kind, element(4, sequence(smallInteger(0), ...all))).buffer;
        },
    });
    const keyOperations = {
        'AES-CBC': symmetric(cipherUsages), 'AES-CTR': symmetric(cipherUsages), 'AES-GCM': symmetric(cipherUsages),
        'AES-KW': symmetric(['wrapKey', 'unwrapKey']), 'HMAC': mac, 'PBKDF2': secretOnly, 'HKDF': secretOnly,
        'ECDSA': elliptic(['verify'], ['sign'], 'sig'), 'ECDH': elliptic([], derivationUsages, 'enc'), 'X25519': montgomery,
        'RSASSA-PKCS1-v1_5': rsa(['verify'], ['sign'], 'sig'), 'RSA-PSS': rsa(['verify'], ['sign'], 'sig'),
        'RSA-OAEP': rsa(['encrypt', 'wrapKey'], ['decrypt', 'unwrapKey'], 'enc'),
    };

    const checkKey = (key, algorithm, usage) => {
        if (key.algorithm.name !== algorithm.name)
            throw failure('InvalidAccessError', 'The key does not match the algorithm.');
        if (!key.usages.includes(usage))
            throw failure('InvalidAccessError', `The key does not permit the usage "${usage}".`);
    };
    const cipher = (encrypts, algorithm, key, data) => {
        switch (algorithm.name) {
        case 'AES-GCM':
            return N.aesGcm(encrypts, key.data.raw, algorithm.iv, algorithm.additionalData, algorithm.tagLength ?? 128, data);
        case 'AES-CBC':
            return N.aesCbc(encrypts, key.data.raw, algorithm.iv, data);
        case 'AES-CTR':
            return N.aesCtr(key.data.raw, algorithm.counter, algorithm.length, data);
        case 'AES-KW':
            return N.aesKw(encrypts, key.data.raw, data);
        default:
            requireType(key, encrypts ? 'public' : 'private');
            return N.rsaOaep(encrypts, hashes[key.algorithm.hash].id, algorithm.label, key.data, data);
        }
    };
    const signData = (algorithm, key, data) => {
        if (algorithm.name === 'HMAC')
            return N.hmac(hashes[key.algorithm.hash].id, key.data.raw, data);
        requireType(key, 'private');
        if (algorithm.name === 'ECDSA')
            return N.ecdsaSign(curves[key.algorithm.namedCurve].id, hashes[algorithm.hash].id, key.data.scalar, data);
        return N.rsaSign(algorithm.name === 'RSA-PSS', hashes[key.algorithm.hash].id, algorithm.saltLength ?? 0, key.data, data);
    };
    const verifyData = (algorithm, key, signature, data) => {
        if (algorithm.name === 'HMAC')
            return equalBytes(new Uint8Array(signData(algorithm, key, data)), signature);
        requireType(key, 'public');
        if (algorithm.name === 'ECDSA')
            return N.ecdsaVerify(curves[key.algorithm.namedCurve].id, hashes[algorithm.hash].id, key.data.point, signature, data);
        return N.rsaVerify(algorithm.name === 'RSA-PSS', hashes[key.algorithm.hash].id, algorithm.saltLength ?? 0, key.data, signature, data);
    };
    const derive = (algorithm, key, length) => {
        if (algorithm.name === 'PBKDF2' || algorithm.name === 'HKDF') {
            if (length === null || length % 8)
                throw failure('OperationError', 'The number of bits must be a multiple of 8.');
            const { id } = hashes[algorithm.hash];
            return algorithm.name === 'HKDF' ? N.hkdf(id, key.data.raw, algorithm.salt, algorithm.info, length)
                : N.pbkdf2(id, key.data.raw, algorithm.salt, algorithm.iterations, length);
        }
        requireType(key, 'private');
        requireType(algorithm.public, 'public');
        if (algorithm.public.algorithm.name !== key.algorithm.name || algorithm.public.algorithm.namedCurve !== key.algorithm.namedCurve)
            throw failure('InvalidAccessError', 'The keys belong to different algorithms.');
        const secret = N.ecdhDerive(algorithm.name === 'ECDH' ? curves[key.algorithm.namedCurve].id : montgomeryCurve, key.data.scalar, algorithm.public.data.point);
        if (length === null)
            return secret;
        if (length > secret.byteLength * 8)
            throw failure('OperationError', 'The shared secret has fewer bits than requested.');
        return clearTail(new Uint8Array(secret.slice(0, Math.ceil(length / 8))), length).buffer;
    };
    const derivedLength = algorithm => {
        if (algorithm.name === 'PBKDF2' || algorithm.name === 'HKDF')
            return null;
        if (algorithm.name !== 'HMAC')
            return checkAesLength(algorithm.length);
        if (algorithm.length === 0)
            throw new TypeError('The length of an HMAC key cannot be zero.');
        return algorithm.length ?? hashes[algorithm.hash].block;
    };
    const importData = (format, data, algorithm, extractable, usages) => {
        const key = keyOperations[algorithm.name].import(format, data, algorithm, extractable, usages);
        if (keyState(key).type !== 'public')
            requireUsages(usages);
        return key;
    };
    const exportData = (format, key) => {
        if (!registry[key.algorithm.name].exportKey)
            throw failure('NotSupportedError', 'Keys of this algorithm cannot be exported.');
        if (!key.extractable)
            throw failure('InvalidAccessError', 'The key is not extractable.');
        return keyOperations[key.algorithm.name].export(format, key);
    };
    const normalizeWrapping = (operation, fallback, algorithm) => {
        const source = identifier(algorithm);
        try { return normalize(operation, source); } catch { return normalize(fallback, source); }
    };

    class SubtleCrypto {
        constructor(access) {
            if (access !== token)
                throw new TypeError('Illegal constructor');
        }
        async encrypt(algorithm, key, data) {
            checkCall(this, arguments, 3);
            return transform('encrypt', algorithm, key, data);
        }
        async decrypt(algorithm, key, data) {
            checkCall(this, arguments, 3);
            return transform('decrypt', algorithm, key, data);
        }
        async sign(algorithm, key, data) {
            checkCall(this, arguments, 3);
            const state = keyState(key);
            requireBuffer(data);
            const normalized = normalize('sign', algorithm);
            const bytes = copyBytes(data);
            checkKey(state, normalized, 'sign');
            return signData(normalized, state, bytes);
        }
        async verify(algorithm, key, signature, data) {
            checkCall(this, arguments, 4);
            const state = keyState(key);
            requireBuffer(signature);
            requireBuffer(data);
            const normalized = normalize('verify', algorithm);
            const expected = copyBytes(signature);
            const bytes = copyBytes(data);
            checkKey(state, normalized, 'verify');
            return verifyData(normalized, state, expected, bytes);
        }
        async digest(algorithm, data) {
            checkCall(this, arguments, 2);
            requireBuffer(data);
            const { name } = normalize('digest', algorithm);
            return N.digest(hashes[name].id, copyBytes(data));
        }
        async generateKey(algorithm, extractable, keyUsages) {
            checkCall(this, arguments, 3);
            const usages = convertUsages(keyUsages);
            const normalized = normalize('generateKey', algorithm);
            return keyOperations[normalized.name].generate(normalized, !!extractable, usages);
        }
        async deriveKey(algorithm, baseKey, derivedKeyType, extractable, keyUsages) {
            checkCall(this, arguments, 5);
            const state = keyState(baseKey);
            const usages = convertUsages(keyUsages);
            const normalized = normalize('deriveBits', algorithm);
            const target = normalize('importKey', derivedKeyType);
            const lengthSource = normalize('keyLength', derivedKeyType);
            checkKey(state, normalized, 'deriveKey');
            const secret = derive(normalized, state, derivedLength(lengthSource));
            return importData('raw', new Uint8Array(secret), target, !!extractable, usages);
        }
        async deriveBits(algorithm, baseKey, length = null) {
            checkCall(this, arguments, 2);
            const state = keyState(baseKey);
            const bits = length === null ? null : toUnsigned(length, 32);
            const normalized = normalize('deriveBits', algorithm);
            checkKey(state, normalized, 'deriveBits');
            return derive(normalized, state, bits);
        }
        async importKey(format, keyData, algorithm, extractable, keyUsages) {
            checkCall(this, arguments, 5);
            const kind = convertFormat(format);
            const isBuffer = isBufferSource(keyData);
            const jwk = isBuffer ? null : convertJwk(keyData);
            const usages = convertUsages(keyUsages);
            const normalized = normalize('importKey', algorithm);
            if (isBuffer === (kind === 'jwk'))
                throw new TypeError('The key data does not match the key format.');
            return importData(kind, isBuffer ? copyBytes(keyData) : jwk, normalized, !!extractable, usages);
        }
        async exportKey(format, key) {
            checkCall(this, arguments, 2);
            return exportData(convertFormat(format), keyState(key));
        }
        async wrapKey(format, key, wrappingKey, wrapAlgorithm) {
            checkCall(this, arguments, 4);
            const kind = convertFormat(format);
            const state = keyState(key);
            const wrapping = keyState(wrappingKey);
            const normalized = normalizeWrapping('wrapKey', 'encrypt', wrapAlgorithm);
            checkKey(wrapping, normalized, 'wrapKey');
            const exported = exportData(kind, state);
            return cipher(true, normalized, wrapping, kind === 'jwk' ? encodeText(JSON.stringify(exported)) : new Uint8Array(exported));
        }
        async unwrapKey(format, wrappedKey, unwrappingKey, unwrapAlgorithm, unwrappedKeyAlgorithm, extractable, keyUsages) {
            checkCall(this, arguments, 7);
            const kind = convertFormat(format);
            requireBuffer(wrappedKey);
            const unwrapping = keyState(unwrappingKey);
            const usages = convertUsages(keyUsages);
            const normalized = normalizeWrapping('unwrapKey', 'decrypt', unwrapAlgorithm);
            const target = normalize('importKey', unwrappedKeyAlgorithm);
            const bytes = copyBytes(wrappedKey);
            checkKey(unwrapping, normalized, 'unwrapKey');
            let data = new Uint8Array(cipher(false, normalized, unwrapping, bytes));
            if (kind === 'jwk') {
                try { data = JSON.parse(N.decodeText(data)); } catch { throw failure('DataError', 'The unwrapped key is not a JSON web key.'); }
                data = convertJwk(data);
                if (data.kty === undefined)
                    throw failure('DataError', 'The unwrapped key is not a JSON web key.');
            }
            return importData(kind, data, target, !!extractable, usages);
        }
    }
    const requireBuffer = value => {
        if (!isBufferSource(value))
            throw new TypeError('The value is not an ArrayBuffer or a view of one.');
    };
    const transform = (operation, algorithm, key, data) => {
        const state = keyState(key);
        requireBuffer(data);
        const normalized = normalize(operation, algorithm);
        const bytes = copyBytes(data);
        checkKey(state, normalized, operation);
        return cipher(operation === 'encrypt', normalized, state, bytes);
    };

    class Crypto {
        constructor(access) {
            if (access !== token)
                throw new TypeError('Illegal constructor');
        }
        getRandomValues(array) {
            checkReceiver(this, cryptoInstance);
            if (!arguments.length)
                throw new TypeError('An array is required.');
            if (QuotaExceededError && isView(array) && integerArrays.includes(arrayTag(array)) && viewLength(array) > 65536)
                throw new QuotaExceededError('The requested length exceeds 65536 bytes.');
            return N.randomBytes(array);
        }
    }
    const checkReceiver = (receiver, instance) => {
        if (receiver !== instance)
            throw new TypeError('Illegal invocation');
    };
    const checkCall = (receiver, values, count) => {
        checkReceiver(receiver, subtleInstance);
        if (values.length < count)
            throw new TypeError(`${count} arguments are required, but only ${values.length} present.`);
    };
    if (secure) {
        Object.defineProperties(Crypto.prototype, Object.getOwnPropertyDescriptors({
            get subtle() {
                checkReceiver(this, cryptoInstance);
                return subtleInstance;
            },
            randomUUID() {
                checkReceiver(this, cryptoInstance);
                const bytes = N.randomBytes(new Uint8Array(16));
                bytes[6] = (bytes[6] & 0x0f) | 0x40;
                bytes[8] = (bytes[8] & 0x3f) | 0x80;
                let text = '';
                for (let index = 0; index < 16; ++index)
                    text += (index === 4 || index === 6 || index === 8 || index === 10 ? '-' : '') + (bytes[index] + 256).toString(16).slice(1);
                return text;
            },
        }));
    }
    const subtleInstance = new SubtleCrypto(token);
    const cryptoInstance = new Crypto(token);
    for (const type of secure ? [Crypto, CryptoKey, SubtleCrypto] : [Crypto]) {
        for (const [name, descriptor] of Object.entries(Object.getOwnPropertyDescriptors(type.prototype))) {
            if (name !== 'constructor')
                Object.defineProperty(type.prototype, name, { ...descriptor, enumerable: true });
        }
        Object.defineProperty(type.prototype, Symbol.toStringTag, { value: type.name, configurable: true });
        Object.defineProperty(type, 'length', { value: 0, configurable: true });
        Object.defineProperty(globalThis, type.name, { value: type, writable: true, configurable: true });
    }
    Object.defineProperty(globalThis, 'crypto', { get() { return cryptoInstance; }, configurable: true, enumerable: true });

    platform?.registerCryptoKeys({
        describe(value) {
            const state = keyStorage.get(value);
            return state ? [state.type, state.extractable, state.algorithm, state.usages, state.data] : null;
        },
        revive: createKey,
    });
})
)JS"
