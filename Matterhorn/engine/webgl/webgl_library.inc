R"js((function (native, platform) {
"use strict";
const command = native.commands;
const extensionNames = native.extensions;
const extension = Object.fromEntries(extensionNames.map((name, index) => [name, 1 << index]));
const uncurry = (method) => Function.prototype.call.bind(method);
const TypedArray = Object.getPrototypeOf(Int8Array);
const typedArrayTag = uncurry(Object.getOwnPropertyDescriptor(TypedArray.prototype, Symbol.toStringTag).get);
const bufferByteLength = uncurry(Object.getOwnPropertyDescriptor(ArrayBuffer.prototype, "byteLength").get);
const { isView } = ArrayBuffer;
const { iterator } = Symbol;
const { min, trunc } = Math;
const sizeLimit = 0x7fffffff;
const noPayload = -1;
const unusablePayload = -2;
const unsafePayload = -3;
const scalablePayload = -4;
const fromSource = -1;
const maximumFixedWords = 32;
const maximumStoredBytes = 4 << 20;
const recoveryDelay = 1000;

const INVALID_ENUM = 0x0500, INVALID_VALUE = 0x0501, INVALID_OPERATION = 0x0502, OUT_OF_MEMORY = 0x0505, CONTEXT_LOST_WEBGL = 0x9242;
const ARRAY_BUFFER = 0x8892, ELEMENT_ARRAY_BUFFER = 0x8893, TEXTURE_2D = 0x0de1, TEXTURE_CUBE_MAP = 0x8513;
const FRAMEBUFFER = 0x8d40, RENDERBUFFER = 0x8d41, TEXTURE0 = 0x84c0, VERTEX_SHADER = 0x8b31, FRAGMENT_SHADER = 0x8b30;
const COLOR_ATTACHMENT0 = 0x8ce0, DEPTH_ATTACHMENT = 0x8d00, STENCIL_ATTACHMENT = 0x8d20, DEPTH_STENCIL_ATTACHMENT = 0x821a;
const UNSIGNED_BYTE = 0x1401, UNSIGNED_SHORT = 0x1403, UNSIGNED_INT = 0x1405, FLOAT = 0x1406, HALF_FLOAT_OES = 0x8d61;
const UNSIGNED_INT_24_8 = 0x84fa, UNPACK_ALIGNMENT = 0x0cf5, PACK_ALIGNMENT = 0x0d05;
const DELETE_STATUS = 0x8b80, COMPILE_STATUS = 0x8b81, LINK_STATUS = 0x8b82, ATTACHED_SHADERS = 0x8b85, SHADER_TYPE = 0x8b4f;
const ATTACHMENT_OBJECT_NAME = 0x8cd1, VERTEX_ATTRIB_ARRAY_BUFFER_BINDING = 0x889f, CURRENT_VERTEX_ATTRIB = 0x8626, VERTEX_ATTRIB_ARRAY_POINTER = 0x8645;
const VERTEX_ARRAY_BINDING = 0x85b5;

class Identity {
    constructor(object) { return object; }
}
const createStamp = () => class extends Identity {
    #data;
    constructor(object, data) {
        super(object);
        this.#data = data;
    }
    static get(object) { return object.#data; }
    static has(object) { return typeof object === "object" && object !== null && #data in object; }
};

const finalizers = new FinalizationRegistry(({ recorder, data, table, remove }) => {
    if (!data.released && data.generation === recorder.generation && !recorder.lost) {
        recorder.write1(remove, data.id);
        table.release(data.id);
    }
});

class Identifiers {
    constructor() {
        this.next = 1;
        this.free = [];
    }
    take() { return this.free.length ? this.free.pop() : this.next++; }
    release(id) { this.free.push(id); }
}

class VertexArrayState {
    constructor(attributes) {
        this.elements = null;
        this.buffers = new Array(attributes).fill(null);
    }
}

class Recorder {
    constructor(created, canvas, attributes) {
        this.canvas = canvas;
        this.attributes = attributes;
        this.handle = created.handle;
        this.integers = new Int32Array(created.chunk);
        this.floats = new Float32Array(created.chunk);
        this.capacity = this.integers.length;
        this.limit = this.capacity - maximumFixedWords;
        this.context = null;
        this.dirty = false;
        this.lost = false;
        this.reportsLoss = false;
        this.restorable = false;
        this.generation = 0;
        this.supported = created.extensions;
        this.limits = created.limits;
        this.fit(canvas.width, canvas.height);
        this.reset();
    }
    fit(width, height) { [this.width, this.height] = native.fit(this.handle, width, height); }
    reset() {
        this.position = 0;
        this.stored = 0;
        this.buffers = new Identifiers();
        this.textures = new Identifiers();
        this.framebuffers = new Identifiers();
        this.renderbuffers = new Identifiers();
        this.programs = new Identifiers();
        this.shaders = new Identifiers();
        this.vertexArrays = new Identifiers();
        this.enabled = 0;
        const loseExtension = this.extensionObjects?.get("WEBGL_lose_context");
        this.extensionObjects = new Map(loseExtension ? [["WEBGL_lose_context", loseExtension]] : []);
        this.defaultVertexArray = new VertexArrayState(this.limits.attributes);
        this.vertexArray = this.defaultVertexArray;
        this.vertexArrayObject = null;
        this.arrayBuffer = null;
        this.framebuffer = null;
        this.renderbuffer = null;
        this.programObject = null;
        this.program = null;
        this.unit = 0;
        this.flatTextures = new Array(this.limits.units).fill(null);
        this.cubeTextures = new Array(this.limits.units).fill(null);
        this.unpackAlignment = 4;
        this.packAlignment = 4;
    }
    submit() {
        const words = this.position;
        this.position = 0;
        this.stored = 0;
        this.accept(native.submit(this.handle, words));
    }
    accept(lost) {
        if (lost && !this.lost)
            loseContext(this, true);
    }
    start() {
        if (this.position > this.limit)
            this.submit();
        return this.position;
    }
    reserve(words) {
        if (this.position + words > this.capacity)
            this.submit();
        return this.position;
    }
    sync(destination) {
        const words = this.position;
        this.position = 0;
        this.stored = 0;
        return native.sync(this.handle, words, destination);
    }
    fail(error) { this.write1(command.Error, error); }
    write0(code) {
        const position = this.start();
        this.integers[position] = code;
        this.position = position + 1;
    }
    write1(code, a) {
        const position = this.start(), words = this.integers;
        words[position] = code;
        words[position + 1] = a;
        this.position = position + 2;
    }
    write2(code, a, b) {
        const position = this.start(), words = this.integers;
        words[position] = code;
        words[position + 1] = a;
        words[position + 2] = b;
        this.position = position + 3;
    }
    write3(code, a, b, c) {
        const position = this.start(), words = this.integers;
        words[position] = code;
        words[position + 1] = a;
        words[position + 2] = b;
        words[position + 3] = c;
        this.position = position + 4;
    }
    write4(code, a, b, c, d) {
        const position = this.start(), words = this.integers;
        words[position] = code;
        words[position + 1] = a;
        words[position + 2] = b;
        words[position + 3] = c;
        words[position + 4] = d;
        this.position = position + 5;
    }
    writeMany(code, values) {
        const position = this.start(), words = this.integers;
        words[position] = code;
        for (let index = 0; index < values.length; ++index)
            words[position + 1 + index] = values[index];
        this.position = position + 1 + values.length;
        if (this.stored > maximumStoredBytes)
            this.submit();
    }
    query(code, a = 0, b = 0, c = 0, parameters = 0) {
        const position = this.start(), words = this.integers;
        words[position] = code;
        words[position + 1] = a;
        words[position + 2] = b;
        words[position + 3] = c;
        this.position = position + 1 + parameters;
        return this.sync();
    }
}

const contextStamp = createStamp();
const recorderOf = contextStamp.get;
const dirtyRecorders = new Set();
const markDirty = (recorder) => {
    if (recorder.lost)
        return;
    recorder.dirty = true;
    dirtyRecorders.add(recorder);
    platform.requestPresentation();
};
const presentDirty = () => {
    let detached = false, presented = null;
    for (const recorder of dirtyRecorders) {
        if (!recorder.canvas.isConnected) {
            detached = true;
            continue;
        }
        dirtyRecorders.delete(recorder);
        recorder.dirty = false;
        const words = recorder.position;
        recorder.position = 0;
        recorder.stored = 0;
        recorder.accept(native.present(recorder.handle, words, recorder.canvas, recorder.width, recorder.height));
        presented = recorder.handle;
    }
    if (presented)
        native.pace(presented);
    platform.awaitInsertion(detached);
};

const requireArguments = (given, count) => {
    if (given < count)
        throw new TypeError(`${count} arguments are required, but only ${given} are present.`);
};
const toSize = (value) => {
    value = +value;
    return value > sizeLimit ? sizeLimit : value >= -sizeLimit ? value | 0 : value < 0 ? -1 : 0;
};
const lengthInBytes = (data) => {
    if (isView(data))
        return data.byteLength;
    try {
        return bufferByteLength(data);
    } catch {
        return -1;
    }
};
const isMissing = (value) => value === null || value === undefined;

const integers1 = (code) => function (a) {
    requireArguments(arguments.length, 1);
    a |= 0;
    recorderOf(this).write1(code, a);
};
const integers2 = (code) => function (a, b) {
    requireArguments(arguments.length, 2);
    a |= 0;
    b |= 0;
    recorderOf(this).write2(code, a, b);
};
const integers4 = (code) => function (a, b, c, d) {
    requireArguments(arguments.length, 4);
    a |= 0;
    b |= 0;
    c |= 0;
    d |= 0;
    recorderOf(this).write4(code, a, b, c, d);
};
const booleans1 = (code) => function (a) {
    requireArguments(arguments.length, 1);
    recorderOf(this).write1(code, a ? 1 : 0);
};
const floats1 = (code) => function (a) {
    requireArguments(arguments.length, 1);
    a = +a;
    const recorder = recorderOf(this), position = recorder.start();
    recorder.integers[position] = code;
    recorder.floats[position + 1] = a;
    recorder.position = position + 2;
};
const floats2 = (code) => function (a, b) {
    requireArguments(arguments.length, 2);
    a = +a;
    b = +b;
    const recorder = recorderOf(this), position = recorder.start();
    recorder.integers[position] = code;
    recorder.floats[position + 1] = a;
    recorder.floats[position + 2] = b;
    recorder.position = position + 3;
};
const floats4 = (code) => function (a, b, c, d) {
    requireArguments(arguments.length, 4);
    a = +a;
    b = +b;
    c = +c;
    d = +d;
    const recorder = recorderOf(this), position = recorder.start(), { floats } = recorder;
    recorder.integers[position] = code;
    floats[position + 1] = a;
    floats[position + 2] = b;
    floats[position + 3] = c;
    floats[position + 4] = d;
    recorder.position = position + 5;
};

class WebGLObject {
    constructor() { throw new TypeError("Illegal constructor"); }
}
class WebGLBuffer extends WebGLObject {}
class WebGLFramebuffer extends WebGLObject {}
class WebGLProgram extends WebGLObject {}
class WebGLRenderbuffer extends WebGLObject {}
class WebGLShader extends WebGLObject {}
class WebGLTexture extends WebGLObject {}
class WebGLVertexArrayObjectOES extends WebGLObject {}
class WebGLUniformLocation {
    constructor() { throw new TypeError("Illegal constructor"); }
}
const describedStamp = createStamp();
class WebGLActiveInfo {
    constructor() { throw new TypeError("Illegal constructor"); }
    get size() { return describedStamp.get(this).size; }
    get type() { return describedStamp.get(this).type; }
    get name() { return describedStamp.get(this).name; }
}
class WebGLShaderPrecisionFormat {
    constructor() { throw new TypeError("Illegal constructor"); }
    get rangeMin() { return describedStamp.get(this).rangeMin; }
    get rangeMax() { return describedStamp.get(this).rangeMax; }
    get precision() { return describedStamp.get(this).precision; }
}
class WebGLContextEvent extends Event {
    #statusMessage;
    constructor(type, init) {
        super(type, init);
        this.#statusMessage = init?.statusMessage === undefined ? "" : `${init.statusMessage}`;
    }
    get statusMessage() { return this.#statusMessage; }
}

class ObjectKind {
    constructor(prototype, table, create, remove, releasedError = INVALID_OPERATION) {
        this.prototype = prototype;
        this.stamp = createStamp();
        this.table = table;
        this.createCommand = create;
        this.removeCommand = remove;
        this.releasedError = releasedError;
    }
    create(recorder, details, type = 0) {
        if (recorder.lost)
            return null;
        const table = recorder[this.table];
        const data = { id: table.take(), recorder, generation: recorder.generation, deleted: false, released: false, created: false, ...details };
        const object = Object.create(this.prototype);
        new this.stamp(object, data);
        if (type)
            recorder.write2(this.createCommand, data.id, type);
        else
            recorder.write1(this.createCommand, data.id);
        finalizers.register(object, { recorder, data, table, remove: this.removeCommand });
        return object;
    }
    data(object) { return isMissing(object) ? null : this.stamp.get(object); }
    owned(recorder, data) {
        if (data.recorder === recorder && data.generation === recorder.generation)
            return true;
        recorder.fail(INVALID_OPERATION);
        return false;
    }
    usable(recorder, data) {
        if (!this.owned(recorder, data))
            return false;
        if (!data.released)
            return true;
        recorder.fail(this.releasedError);
        return false;
    }
    remove(recorder, object) {
        const data = this.data(object);
        if (!data || recorder.lost || !this.owned(recorder, data) || data.deleted)
            return null;
        data.deleted = true;
        this.release(recorder, data);
        return data;
    }
    release(recorder, data) {
        data.released = true;
        recorder.write1(this.removeCommand, data.id);
        recorder[this.table].release(data.id);
    }
    check(recorder, object) {
        const data = this.data(object);
        return !!data && data.recorder === recorder && data.generation === recorder.generation && !recorder.lost && !data.released && data.created;
    }
}
const buffers = new ObjectKind(WebGLBuffer.prototype, "buffers", command.CreateBuffer, command.DeleteBuffer);
const framebuffers = new ObjectKind(WebGLFramebuffer.prototype, "framebuffers", command.CreateFramebuffer, command.DeleteFramebuffer);
const programs = new ObjectKind(WebGLProgram.prototype, "programs", command.CreateProgram, command.DeleteProgram, INVALID_VALUE);
const renderbuffers = new ObjectKind(WebGLRenderbuffer.prototype, "renderbuffers", command.CreateRenderbuffer, command.DeleteRenderbuffer);
const shaders = new ObjectKind(WebGLShader.prototype, "shaders", command.CreateShader, command.DeleteShader, INVALID_VALUE);
const textures = new ObjectKind(WebGLTexture.prototype, "textures", command.CreateTexture, command.DeleteTexture);
const vertexArrays = new ObjectKind(WebGLVertexArrayObjectOES.prototype, "vertexArrays", command.CreateVertexArray, command.DeleteVertexArray);
const locationStamp = createStamp();

const storeBytes = (recorder, source, byteOffset, byteLength) => {
    const payload = native.store(recorder.handle, source, byteOffset, byteLength);
    if (payload < 0)
        recorder.fail(OUT_OF_MEMORY);
    recorder.stored += byteLength;
    return payload;
};
const nameLimit = 256;
const allowedText = /^[\t-\r -~]*$/;
const forbiddenCharacters = /["$'@\\`]/;
const reservedName = /^(gl_|webgl_|_webgl_)/;
const validName = (recorder, name) => {
    if (name.length <= nameLimit && allowedText.test(name) && !forbiddenCharacters.test(name))
        return true;
    recorder.fail(INVALID_VALUE);
    return false;
};

const linkStatus = (recorder, program) => {
    if (program.statusSerial !== program.serial) {
        program.linked = recorder.query(command.GetProgramParameter, program.id, LINK_STATUS, 0, 2) === true;
        program.statusSerial = program.serial;
    }
    return program.linked;
};
const programInterface = (recorder, program) => {
    if (program.interfaceSerial === program.serial)
        return program.interface;
    const response = recorder.query(command.GetProgramInterface, program.id, 0, 0, 1);
    const result = { attributes: [], uniforms: [], attributeLocations: new Map(), uniformNames: new Map() };
    if (response) {
        const [numbers, text] = response;
        const names = text.split("\n");
        const attributeCount = numbers[1];
        for (let index = 0; index < names.length - 1; ++index) {
            const type = numbers[2 + index * 3], size = numbers[3 + index * 3], extra = numbers[4 + index * 3];
            const name = names[index];
            if (index < attributeCount) {
                result.attributes.push({ name, size, type });
                result.attributeLocations.set(name, extra);
            } else {
                const position = result.uniforms.length;
                result.uniforms.push({ name, size, type });
                result.uniformNames.set(extra ? name.slice(0, -3) : name, { position, size, array: !!extra });
            }
        }
        program.linked = !!numbers[0];
        program.statusSerial = program.serial;
    }
    program.interface = result;
    program.interfaceSerial = program.serial;
    return result;
};
const linkedProgram = (recorder, object) => {
    const program = programs.data(object);
    if (!program)
        throw new TypeError("A WebGLProgram is required.");
    if (recorder.lost || !programs.usable(recorder, program))
        return null;
    if (linkStatus(recorder, program))
        return program;
    recorder.fail(INVALID_OPERATION);
    return null;
};

const uniformTarget = (recorder, object) => {
    if (isMissing(object))
        return null;
    const location = locationStamp.get(object);
    const { program } = location;
    if (program === recorder.program && location.serial === program.serial)
        return location;
    recorder.fail(INVALID_OPERATION);
    return null;
};
const writeUniform = (recorder, location, code, components, a, b, c, d) => {
    const position = recorder.start(), words = recorder.integers;
    const values = code === command.UniformFloats ? recorder.floats : words;
    words[position] = code;
    words[position + 1] = location.position;
    words[position + 2] = location.element;
    words[position + 3] = 1;
    words[position + 4] = components;
    values[position + 5] = a;
    if (components > 1)
        values[position + 6] = b;
    if (components > 2)
        values[position + 7] = c;
    if (components > 3)
        values[position + 8] = d;
    recorder.position = position + 5 + components;
};
const uniformScalars = (code, components) => {
    const convert = code === command.UniformFloats ? (value) => +value : (value) => value | 0;
    switch (components) {
    case 1: return function (location, a) {
        requireArguments(arguments.length, 2);
        const recorder = recorderOf(this);
        a = convert(a);
        const target = uniformTarget(recorder, location);
        if (target)
            writeUniform(recorder, target, code, 1, a, 0, 0, 0);
    };
    case 2: return function (location, a, b) {
        requireArguments(arguments.length, 3);
        const recorder = recorderOf(this);
        a = convert(a);
        b = convert(b);
        const target = uniformTarget(recorder, location);
        if (target)
            writeUniform(recorder, target, code, 2, a, b, 0, 0);
    };
    case 3: return function (location, a, b, c) {
        requireArguments(arguments.length, 4);
        const recorder = recorderOf(this);
        a = convert(a);
        b = convert(b);
        c = convert(c);
        const target = uniformTarget(recorder, location);
        if (target)
            writeUniform(recorder, target, code, 3, a, b, c, 0);
    };
    default: return function (location, a, b, c, d) {
        requireArguments(arguments.length, 5);
        const recorder = recorderOf(this);
        a = convert(a);
        b = convert(b);
        c = convert(c);
        d = convert(d);
        const target = uniformTarget(recorder, location);
        if (target)
            writeUniform(recorder, target, code, 4, a, b, c, d);
    };
    }
};
const numberList = (value, ArrayType) => {
    if (value instanceof ArrayType)
        return value;
    if (isMissing(value) || typeof value !== "object" || typeof value[iterator] !== "function")
        throw new TypeError("A typed array or a sequence of numbers is required.");
    const numbers = [];
    for (const item of value)
        numbers.push(item);
    return new ArrayType(numbers);
};
const writeUniformList = (recorder, target, code, components, perItem, values) => {
    const { length } = values;
    if (!length || length % perItem) {
        recorder.fail(INVALID_VALUE);
        return;
    }
    let count = length / perItem;
    if (count > 1 && !target.array) {
        recorder.fail(INVALID_OPERATION);
        return;
    }
    count = min(count, target.size);
    const used = count * perItem;
    if (used + 5 > recorder.capacity) {
        recorder.fail(OUT_OF_MEMORY);
        return;
    }
    const position = recorder.reserve(used + 5), words = recorder.integers;
    words[position] = code;
    words[position + 1] = target.position;
    words[position + 2] = target.element;
    words[position + 3] = count;
    words[position + 4] = components;
    const output = code === command.UniformIntegers ? words : recorder.floats;
    for (let index = 0; index < used; ++index)
        output[position + 5 + index] = values[index];
    recorder.position = position + 5 + used;
};
const uniformVectors = (code, components) => {
    const ArrayType = code === command.UniformFloats ? Float32Array : Int32Array;
    return function (location, values) {
        requireArguments(arguments.length, 2);
        const recorder = recorderOf(this);
        values = numberList(values, ArrayType);
        const target = uniformTarget(recorder, location);
        if (target)
            writeUniformList(recorder, target, code, components, components, values);
    };
};
const uniformMatrices = (size) => function (location, transpose, values) {
    requireArguments(arguments.length, 3);
    const recorder = recorderOf(this);
    values = numberList(values, Float32Array);
    const target = uniformTarget(recorder, location);
    if (!target)
        return;
    if (transpose)
        recorder.fail(INVALID_VALUE);
    else
        writeUniformList(recorder, target, command.UniformMatrices, size, size * size, values);
};
const writeAttribute = (recorder, index, a, b, c, d) => {
    if (index >>> 0 >= recorder.limits.attributes) {
        recorder.fail(INVALID_VALUE);
        return;
    }
    const position = recorder.start(), { floats } = recorder;
    recorder.integers[position] = command.VertexAttribute;
    recorder.integers[position + 1] = index;
    floats[position + 2] = a;
    floats[position + 3] = b;
    floats[position + 4] = c;
    floats[position + 5] = d;
    recorder.position = position + 6;
};
const attributeVector = (components) => function (index, values) {
    requireArguments(arguments.length, 2);
    const recorder = recorderOf(this);
    index |= 0;
    values = numberList(values, Float32Array);
    if (values.length < components)
        recorder.fail(INVALID_VALUE);
    else
        writeAttribute(recorder, index, values[0], components > 1 ? values[1] : 0, components > 2 ? values[2] : 0, components > 3 ? values[3] : 1);
};

const pixelChannels = new Map([[0x1906, 1], [0x1909, 1], [0x190a, 2], [0x1907, 3], [0x1908, 4], [0x8c40, 3], [0x8c42, 4]]);
const pixelTypes = new Map([
    [UNSIGNED_BYTE, { bytes: 1, packed: false, arrays: ["Uint8Array", "Uint8ClampedArray"] }],
    [FLOAT, { bytes: 4, packed: false, arrays: ["Float32Array"] }],
    [HALF_FLOAT_OES, { bytes: 2, packed: false, arrays: ["Uint16Array"] }],
    [0x8363, { bytes: 2, packed: true, arrays: ["Uint16Array"] }],
    [0x8033, { bytes: 2, packed: true, arrays: ["Uint16Array"] }],
    [0x8034, { bytes: 2, packed: true, arrays: ["Uint16Array"] }],
    [UNSIGNED_SHORT, { bytes: 2, packed: true, arrays: ["Uint16Array"] }],
    [UNSIGNED_INT, { bytes: 4, packed: true, arrays: ["Uint32Array"] }],
    [UNSIGNED_INT_24_8, { bytes: 4, packed: true, arrays: ["Uint32Array"] }],
]);
const uploadLength = (width, height, format, type, alignment) => {
    if (width <= 0 || height <= 0)
        return 0;
    const pixel = type.packed ? type.bytes : type.bytes * (pixelChannels.get(format) || 4);
    const stride = Math.ceil(width * pixel / alignment) * alignment;
    return stride * (height - 1) + width * pixel;
};
const storeView = (recorder, view, width, height, format, type) => {
    if (isMissing(view))
        return noPayload;
    if (!isView(view))
        throw new TypeError("An ArrayBufferView is required.");
    const known = pixelTypes.get(type);
    if (!known) {
        recorder.fail(INVALID_ENUM);
        return null;
    }
    if (!known.arrays.includes(typedArrayTag(view))) {
        recorder.fail(INVALID_OPERATION);
        return null;
    }
    const payload = storeBytes(recorder, view, 0, min(view.byteLength, uploadLength(width, height, format, known, recorder.unpackAlignment)));
    return payload < 0 ? null : payload;
};
const storeSource = (recorder, source) => {
    const image = platform.graphicsSource(source);
    if (!image) {
        recorder.fail(INVALID_VALUE);
        return null;
    }
    if (!image.clean)
        throw new DOMException("The image source is not origin-clean.", "SecurityError");
    let payload = image.element ? native.image(recorder.handle, image.element, undefined, undefined) : native.pixels(recorder.handle, image.bytes, image.width, image.height, image.bitmapAlpha || 0);
    if (payload === scalablePayload)
        payload = native.image(recorder.handle, image.element, source.width, source.height);
    if (payload >= 0) {
        recorder.stored += image.element ? 0 : image.width * image.height * 4;
        return payload;
    }
    if (payload === unsafePayload)
        throw new DOMException("The image source is not origin-clean.", "SecurityError");
    recorder.fail(payload === unusablePayload ? INVALID_VALUE : OUT_OF_MEMORY);
    return null;
};
const objectParameters = new Map([
    [0x8894, (recorder) => recorder.arrayBuffer],
    [0x8895, (recorder) => recorder.vertexArray.elements],
    [0x8b8d, (recorder) => recorder.programObject],
    [0x8ca6, (recorder) => recorder.framebuffer],
    [0x8ca7, (recorder) => recorder.renderbuffer],
    [0x8069, (recorder) => recorder.flatTextures[recorder.unit]],
    [0x8514, (recorder) => recorder.cubeTextures[recorder.unit]],
]);
const textParameters = new Map([
    [0x1f00, "WebKit"],
    [0x1f01, "WebKit WebGL"],
    [0x1f02, "WebGL 1.0 (OpenGL ES 2.0)"],
    [0x8b8c, "WebGL GLSL ES 1.0 (OpenGL ES GLSL ES 1.0)"],
]);
const integerArrays = new Set([0x0ba2, 0x0c10, 0x0d3a]);
const COMPRESSED_TEXTURE_FORMATS = 0x86a3;

const boundBuffer = (recorder, target) => target === ARRAY_BUFFER ? recorder.arrayBuffer : target === ELEMENT_ARRAY_BUFFER ? recorder.vertexArray.elements : null;
const attachmentsAt = (point) => point === COLOR_ATTACHMENT0 || point === DEPTH_ATTACHMENT || point === STENCIL_ATTACHMENT || point === DEPTH_STENCIL_ATTACHMENT;
const detachFrom = (recorder, object) => {
    if (!recorder.framebuffer)
        return;
    const { attachments } = framebuffers.data(recorder.framebuffer);
    for (const [point, attached] of attachments) {
        if (attached === object)
            attachments.delete(point);
    }
};
const removeProgram = (recorder, program) => {
    programs.release(recorder, program);
    for (const shader of program.shaders) {
        if (shader)
            releaseShader(recorder, shader.data);
    }
};
const releaseShader = (recorder, shader) => {
    if (--shader.uses || !shader.deleted)
        return;
    shaders.release(recorder, shader);
};

const enableExtension = (recorder, name) => {
    recorder.enabled |= extension[name];
    recorder.write1(command.EnableExtension, extensionNames.indexOf(name));
};
const method = (target, name, value) => {
    Object.defineProperty(value, "name", { value: name, configurable: true });
    Object.defineProperty(target, name, { value, writable: true, enumerable: true, configurable: true });
};
const constants = (target, values) => {
    for (const name in values)
        Object.defineProperty(target, name, { value: values[name], enumerable: true });
};
const extensionStamp = createStamp();
const extensionRecorder = (object) => {
    const { recorder, generation } = extensionStamp.get(object);
    return generation === recorder.generation ? recorder : null;
};
const extensionBuilders = {
    ANGLE_instanced_arrays: {
        constants: { VERTEX_ATTRIB_ARRAY_DIVISOR_ANGLE: 0x88fe },
        methods: {
            drawArraysInstancedANGLE(mode, first, count, instances) {
                requireArguments(arguments.length, 4);
                mode |= 0;
                first |= 0;
                count |= 0;
                instances |= 0;
                const recorder = extensionRecorder(this);
                if (!recorder)
                    return;
                recorder.write4(command.DrawArraysInstanced, mode, first, count, instances);
                if (!recorder.dirty)
                    markDirty(recorder);
            },
            drawElementsInstancedANGLE(mode, count, type, offset, instances) {
                requireArguments(arguments.length, 5);
                const values = [mode | 0, count | 0, type | 0, toSize(offset), instances | 0];
                const recorder = extensionRecorder(this);
                if (!recorder)
                    return;
                recorder.writeMany(command.DrawElementsInstanced, values);
                if (!recorder.dirty)
                    markDirty(recorder);
            },
            vertexAttribDivisorANGLE(index, divisor) {
                requireArguments(arguments.length, 2);
                index |= 0;
                divisor |= 0;
                const recorder = extensionRecorder(this);
                if (!recorder)
                    return;
                if (index >>> 0 >= recorder.limits.attributes)
                    recorder.fail(INVALID_VALUE);
                else
                    recorder.write2(command.AttributeDivisor, index, divisor);
            },
        },
    },
    EXT_blend_minmax: { constants: { MIN_EXT: 0x8007, MAX_EXT: 0x8008 } },
    EXT_color_buffer_half_float: { constants: { RGBA16F_EXT: 0x881a, RGB16F_EXT: 0x881b, FRAMEBUFFER_ATTACHMENT_COMPONENT_TYPE_EXT: 0x8211, UNSIGNED_NORMALIZED_EXT: 0x8c17 } },
    EXT_frag_depth: {},
    EXT_shader_texture_lod: {},
    EXT_sRGB: { constants: { SRGB_EXT: 0x8c40, SRGB_ALPHA_EXT: 0x8c42, SRGB8_ALPHA8_EXT: 0x8c43, FRAMEBUFFER_ATTACHMENT_COLOR_ENCODING_EXT: 0x8210 } },
    EXT_texture_filter_anisotropic: { constants: { TEXTURE_MAX_ANISOTROPY_EXT: 0x84fe, MAX_TEXTURE_MAX_ANISOTROPY_EXT: 0x84ff } },
    OES_element_index_uint: {},
    OES_fbo_render_mipmap: {},
    OES_standard_derivatives: { constants: { FRAGMENT_SHADER_DERIVATIVE_HINT_OES: 0x8b8b } },
    OES_texture_float: {},
    OES_texture_float_linear: {},
    OES_texture_half_float: { constants: { HALF_FLOAT_OES } },
    OES_texture_half_float_linear: {},
    OES_vertex_array_object: {
        constants: { VERTEX_ARRAY_BINDING_OES: VERTEX_ARRAY_BINDING },
        methods: {
            createVertexArrayOES() {
                const recorder = extensionRecorder(this);
                return recorder && vertexArrays.create(recorder, { state: new VertexArrayState(recorder.limits.attributes) });
            },
            deleteVertexArrayOES(object) {
                requireArguments(arguments.length, 1);
                const recorder = extensionRecorder(this);
                if (recorder && vertexArrays.remove(recorder, object) && recorder.vertexArrayObject === object) {
                    recorder.vertexArrayObject = null;
                    recorder.vertexArray = recorder.defaultVertexArray;
                }
            },
            isVertexArrayOES(object) {
                requireArguments(arguments.length, 1);
                const recorder = extensionRecorder(this);
                return !!recorder && vertexArrays.check(recorder, object);
            },
            bindVertexArrayOES(object) {
                requireArguments(arguments.length, 1);
                const recorder = extensionRecorder(this);
                const data = vertexArrays.data(object);
                if (!recorder)
                    return;
                if (data) {
                    if (!vertexArrays.usable(recorder, data))
                        return;
                    data.created = true;
                }
                recorder.vertexArrayObject = data ? object : null;
                recorder.vertexArray = data ? data.state : recorder.defaultVertexArray;
                recorder.write1(command.BindVertexArray, data ? data.id : 0);
            },
        },
    },
    WEBGL_color_buffer_float: { constants: { RGBA32F_EXT: 0x8814, FRAMEBUFFER_ATTACHMENT_COMPONENT_TYPE_EXT: 0x8211, UNSIGNED_NORMALIZED_EXT: 0x8c17 } },
    WEBGL_compressed_texture_pvrtc: { constants: { COMPRESSED_RGB_PVRTC_4BPPV1_IMG: 0x8c00, COMPRESSED_RGB_PVRTC_2BPPV1_IMG: 0x8c01, COMPRESSED_RGBA_PVRTC_4BPPV1_IMG: 0x8c02, COMPRESSED_RGBA_PVRTC_2BPPV1_IMG: 0x8c03 } },
    WEBGL_compressed_texture_s3tc: { constants: { COMPRESSED_RGB_S3TC_DXT1_EXT: 0x83f0, COMPRESSED_RGBA_S3TC_DXT1_EXT: 0x83f1, COMPRESSED_RGBA_S3TC_DXT3_EXT: 0x83f2, COMPRESSED_RGBA_S3TC_DXT5_EXT: 0x83f3 } },
    WEBGL_debug_renderer_info: { constants: { UNMASKED_VENDOR_WEBGL: 0x9245, UNMASKED_RENDERER_WEBGL: 0x9246 } },
    WEBGL_debug_shaders: {
        methods: {
            getTranslatedShaderSource(object) {
                requireArguments(arguments.length, 1);
                const recorder = extensionRecorder(this);
                const shader = shaders.data(object);
                if (!shader)
                    throw new TypeError("A WebGLShader is required.");
                if (!recorder || recorder.lost || !shaders.usable(recorder, shader))
                    return "";
                return recorder.query(command.GetTranslatedSource, shader.id, 0, 0, 1);
            },
        },
    },
    WEBGL_depth_texture: { constants: { UNSIGNED_INT_24_8_WEBGL: UNSIGNED_INT_24_8 } },
    WEBGL_lose_context: {
        methods: {
            loseContext() {
                const recorder = extensionStamp.get(this).recorder;
                if (recorder.lost) {
                    recorder.pendingError = INVALID_OPERATION;
                    return;
                }
                recorder.write0(command.LoseContext);
                loseContext(recorder, false);
                recorder.submit();
            },
            restoreContext() {
                const recorder = extensionStamp.get(this).recorder;
                if (!recorder.lost || !recorder.restorable || recorder.automatic)
                    recorder.lost ? recorder.pendingError = INVALID_OPERATION : recorder.fail(INVALID_OPERATION);
                else
                    setTimeout(() => restoreContext(recorder), 0);
            },
        },
    },
};
const extensionPrototypes = new Map();
const extensionPrototype = (name) => {
    let prototype = extensionPrototypes.get(name);
    if (!prototype) {
        const { constants: values = {}, methods = {} } = extensionBuilders[name];
        prototype = {};
        constants(prototype, values);
        for (const key in methods)
            method(prototype, key, methods[key]);
        Object.defineProperty(prototype, Symbol.toStringTag, { value: name, configurable: true });
        extensionPrototypes.set(name, prototype);
    }
    return prototype;
};
const createExtension = (recorder, name) => {
    const object = Object.create(extensionPrototype(name));
    new extensionStamp(object, { recorder, generation: recorder.generation });
    return object;
};

const sendContextEvent = (recorder, type, cancelable) => {
    const event = new WebGLContextEvent(type, { cancelable });
    recorder.canvas.dispatchEvent(event);
    return event.defaultPrevented;
};
const loseContext = (recorder, automatic) => {
    recorder.lost = true;
    recorder.reportsLoss = true;
    recorder.restorable = false;
    recorder.automatic = automatic;
    recorder.dirty = false;
    dirtyRecorders.delete(recorder);
    setTimeout(() => {
        recorder.restorable = sendContextEvent(recorder, "webglcontextlost", true);
        if (automatic && recorder.restorable)
            setTimeout(() => restoreContext(recorder), recoveryDelay);
    }, 0);
};
const restoreContext = (recorder) => {
    if (!recorder.lost || !recorder.restorable)
        return;
    if (!native.restore(recorder.handle, recorder.width, recorder.height)) {
        if (recorder.automatic)
            setTimeout(() => restoreContext(recorder), recoveryDelay);
        return;
    }
    ++recorder.generation;
    recorder.lost = recorder.reportsLoss = false;
    recorder.pendingError = 0;
    recorder.reset();
    sendContextEvent(recorder, "webglcontextrestored", false);
};

class WebGLRenderingContext {
    constructor() { throw new TypeError("Illegal constructor"); }
    get canvas() { return recorderOf(this).canvas; }
    get drawingBufferWidth() { return recorderOf(this).width; }
    get drawingBufferHeight() { return recorderOf(this).height; }
    getContextAttributes() {
        const recorder = recorderOf(this);
        return recorder.lost ? null : { ...recorder.attributes };
    }
    isContextLost() { return recorderOf(this).lost; }
    getSupportedExtensions() {
        const recorder = recorderOf(this);
        return recorder.lost ? null : extensionNames.filter((name) => recorder.supported & extension[name]);
    }
    getExtension(name) {
        requireArguments(arguments.length, 1);
        const recorder = recorderOf(this);
        const wanted = `${name}`.toLowerCase();
        const found = extensionNames.find((candidate) => candidate.toLowerCase() === wanted);
        if (recorder.lost || !found || !(recorder.supported & extension[found]))
            return null;
        if (!recorder.extensionObjects.has(found)) {
            enableExtension(recorder, found);
            recorder.extensionObjects.set(found, createExtension(recorder, found));
        }
        return recorder.extensionObjects.get(found);
    }
    activeTexture(texture) {
        requireArguments(arguments.length, 1);
        const unit = (texture | 0) - TEXTURE0;
        const recorder = recorderOf(this);
        if (unit < 0 || unit >= recorder.limits.units) {
            recorder.fail(INVALID_ENUM);
            return;
        }
        recorder.unit = unit;
        recorder.write1(command.ActiveTexture, unit);
    }
    attachShader(programObject, shaderObject) {
        requireArguments(arguments.length, 2);
        const recorder = recorderOf(this);
        const program = programs.data(programObject), shader = shaders.data(shaderObject);
        if (!program || !shader)
            throw new TypeError("A WebGLProgram and a WebGLShader are required.");
        if (recorder.lost || !programs.usable(recorder, program) || !shaders.usable(recorder, shader))
            return;
        const slot = shader.type === VERTEX_SHADER ? 0 : 1;
        if (program.shaders[slot]) {
            recorder.fail(INVALID_OPERATION);
            return;
        }
        program.shaders[slot] = { object: shaderObject, data: shader };
        program.order.push(slot);
        ++shader.uses;
        recorder.write2(command.AttachShader, program.id, shader.id);
    }
    bindAttribLocation(programObject, index, name) {
        requireArguments(arguments.length, 3);
        const recorder = recorderOf(this);
        const program = programs.data(programObject);
        index |= 0;
        name = `${name}`;
        if (!program)
            throw new TypeError("A WebGLProgram is required.");
        if (recorder.lost || !programs.usable(recorder, program) || !validName(recorder, name))
            return;
        if (reservedName.test(name)) {
            recorder.fail(INVALID_OPERATION);
            return;
        }
        if (index >>> 0 >= recorder.limits.attributes) {
            recorder.fail(INVALID_VALUE);
            return;
        }
        recorder.start();
        recorder.write3(command.BindAttributeLocation, program.id, index, native.text(recorder.handle, name));
    }
    bindBuffer(target, object) {
        requireArguments(arguments.length, 2);
        target |= 0;
        const recorder = recorderOf(this);
        const data = buffers.data(object);
        if (target !== ARRAY_BUFFER && target !== ELEMENT_ARRAY_BUFFER) {
            recorder.fail(INVALID_ENUM);
            return;
        }
        if (data) {
            if (!buffers.usable(recorder, data))
                return;
            if (data.target && data.target !== target) {
                recorder.fail(INVALID_OPERATION);
                return;
            }
            data.target = target;
            data.created = true;
        }
        if (target === ARRAY_BUFFER)
            recorder.arrayBuffer = data ? object : null;
        else
            recorder.vertexArray.elements = data ? object : null;
        recorder.write2(command.BindBuffer, target, data ? data.id : 0);
    }
    bindFramebuffer(target, object) {
        requireArguments(arguments.length, 2);
        target |= 0;
        const recorder = recorderOf(this);
        const data = framebuffers.data(object);
        if (target !== FRAMEBUFFER) {
            recorder.fail(INVALID_ENUM);
            return;
        }
        if (data) {
            if (!framebuffers.usable(recorder, data))
                return;
            data.created = true;
        }
        recorder.framebuffer = data ? object : null;
        recorder.write2(command.BindFramebuffer, target, data ? data.id : 0);
    }
    bindRenderbuffer(target, object) {
        requireArguments(arguments.length, 2);
        target |= 0;
        const recorder = recorderOf(this);
        const data = renderbuffers.data(object);
        if (target !== RENDERBUFFER) {
            recorder.fail(INVALID_ENUM);
            return;
        }
        if (data) {
            if (!renderbuffers.usable(recorder, data))
                return;
            data.created = true;
        }
        recorder.renderbuffer = data ? object : null;
        recorder.write1(command.BindRenderbuffer, data ? data.id : 0);
    }
    bindTexture(target, object) {
        requireArguments(arguments.length, 2);
        target |= 0;
        const recorder = recorderOf(this);
        const data = textures.data(object);
        if (target !== TEXTURE_2D && target !== TEXTURE_CUBE_MAP) {
            recorder.fail(INVALID_ENUM);
            return;
        }
        if (data) {
            if (!textures.usable(recorder, data))
                return;
            if (data.target && data.target !== target) {
                recorder.fail(INVALID_OPERATION);
                return;
            }
            data.target = target;
            data.created = true;
        }
        (target === TEXTURE_2D ? recorder.flatTextures : recorder.cubeTextures)[recorder.unit] = data ? object : null;
        recorder.write2(command.BindTexture, target, data ? data.id : 0);
    }
    blendEquation(mode) {
        requireArguments(arguments.length, 1);
        mode |= 0;
        recorderOf(this).write2(command.BlendEquation, mode, mode);
    }
    blendFunc(source, target) {
        requireArguments(arguments.length, 2);
        source |= 0;
        target |= 0;
        recorderOf(this).write4(command.BlendFunction, source, target, source, target);
    }
    bufferData(target, data, usage) {
        requireArguments(arguments.length, 3);
        const recorder = recorderOf(this);
        target |= 0;
        usage |= 0;
        if (isMissing(data)) {
            recorder.fail(INVALID_VALUE);
            return;
        }
        const byteLength = lengthInBytes(data);
        if (byteLength < 0) {
            recorder.write4(command.BufferData, target, toSize(data), usage, noPayload);
            return;
        }
        if (recorder.lost)
            return;
        recorder.start();
        const payload = storeBytes(recorder, data, 0, byteLength);
        if (payload >= 0)
            recorder.writeMany(command.BufferData, [target, byteLength, usage, payload]);
    }
    bufferSubData(target, offset, data) {
        requireArguments(arguments.length, 3);
        const recorder = recorderOf(this);
        target |= 0;
        offset = toSize(offset);
        if (isMissing(data) || recorder.lost)
            return;
        const byteLength = lengthInBytes(data);
        if (byteLength < 0)
            throw new TypeError("An ArrayBuffer or an ArrayBufferView is required.");
        recorder.start();
        const payload = storeBytes(recorder, data, 0, byteLength);
        if (payload >= 0)
            recorder.writeMany(command.BufferSubData, [target, offset, payload]);
    }
    checkFramebufferStatus(target) {
        requireArguments(arguments.length, 1);
        target |= 0;
        const recorder = recorderOf(this);
        return recorder.lost ? 0x8cdd : recorder.query(command.CheckFramebuffer, target, 0, 0, 1) ?? 0;
    }
    clear(mask) {
        requireArguments(arguments.length, 1);
        mask |= 0;
        const recorder = recorderOf(this);
        recorder.write1(command.Clear, mask);
        if (!recorder.dirty)
            markDirty(recorder);
    }
    colorMask(red, green, blue, alpha) {
        requireArguments(arguments.length, 4);
        recorderOf(this).write4(command.ColorMask, red ? 1 : 0, green ? 1 : 0, blue ? 1 : 0, alpha ? 1 : 0);
    }
    compileShader(object) {
        requireArguments(arguments.length, 1);
        const recorder = recorderOf(this);
        const shader = shaders.data(object);
        if (!shader)
            throw new TypeError("A WebGLShader is required.");
        if (recorder.lost || !shaders.usable(recorder, shader))
            return;
        recorder.write1(command.CompileShader, shader.id);
        recorder.submit();
    }
    compressedTexImage2D(target, level, format, width, height, border, data) {
        requireArguments(arguments.length, 7);
        const recorder = recorderOf(this);
        const values = [target | 0, level | 0, format | 0, width | 0, height | 0, border | 0];
        if (!isView(data))
            throw new TypeError("An ArrayBufferView is required.");
        if (recorder.lost)
            return;
        recorder.start();
        const payload = storeBytes(recorder, data, 0, data.byteLength);
        if (payload >= 0)
            recorder.writeMany(command.CompressedTexImage, [...values, payload]);
    }
    compressedTexSubImage2D(target, level, x, y, width, height, format, data) {
        requireArguments(arguments.length, 8);
        const recorder = recorderOf(this);
        const values = [target | 0, level | 0, x | 0, y | 0, width | 0, height | 0, format | 0];
        if (!isView(data))
            throw new TypeError("An ArrayBufferView is required.");
        if (recorder.lost)
            return;
        recorder.start();
        const payload = storeBytes(recorder, data, 0, data.byteLength);
        if (payload >= 0)
            recorder.writeMany(command.CompressedTexSubImage, [...values, payload]);
    }
    copyTexImage2D(target, level, format, x, y, width, height, border) {
        requireArguments(arguments.length, 8);
        recorderOf(this).writeMany(command.CopyTexImage, [target | 0, level | 0, format | 0, x | 0, y | 0, width | 0, height | 0, border | 0]);
    }
    copyTexSubImage2D(target, level, xOffset, yOffset, x, y, width, height) {
        requireArguments(arguments.length, 8);
        recorderOf(this).writeMany(command.CopyTexSubImage, [target | 0, level | 0, xOffset | 0, yOffset | 0, x | 0, y | 0, width | 0, height | 0]);
    }
    createBuffer() { return buffers.create(recorderOf(this), { target: 0 }); }
    createFramebuffer() { return framebuffers.create(recorderOf(this), { attachments: new Map() }); }
    createProgram() {
        return programs.create(recorderOf(this), {
            created: true, shaders: [null, null], order: [], serial: 0, statusSerial: 0, linked: false, interfaceSerial: 0,
            interface: { attributes: [], uniforms: [], attributeLocations: new Map(), uniformNames: new Map() },
        });
    }
    createRenderbuffer() { return renderbuffers.create(recorderOf(this), {}); }
    createShader(type) {
        requireArguments(arguments.length, 1);
        type |= 0;
        const recorder = recorderOf(this);
        if (type !== VERTEX_SHADER && type !== FRAGMENT_SHADER) {
            recorder.fail(INVALID_ENUM);
            return null;
        }
        return shaders.create(recorder, { created: true, type, source: "", uses: 1 }, type);
    }
    createTexture() { return textures.create(recorderOf(this), { target: 0 }); }
    deleteBuffer(object) {
        requireArguments(arguments.length, 1);
        const recorder = recorderOf(this);
        if (!buffers.remove(recorder, object))
            return;
        if (recorder.arrayBuffer === object)
            recorder.arrayBuffer = null;
        const { vertexArray } = recorder;
        if (vertexArray.elements === object)
            vertexArray.elements = null;
        for (let index = 0; index < vertexArray.buffers.length; ++index) {
            if (vertexArray.buffers[index] === object)
                vertexArray.buffers[index] = null;
        }
    }
    deleteFramebuffer(object) {
        requireArguments(arguments.length, 1);
        const recorder = recorderOf(this);
        if (framebuffers.remove(recorder, object) && recorder.framebuffer === object)
            recorder.framebuffer = null;
    }
    deleteProgram(object) {
        requireArguments(arguments.length, 1);
        const recorder = recorderOf(this);
        const program = programs.data(object);
        if (!program || recorder.lost || !programs.owned(recorder, program) || program.deleted)
            return;
        program.deleted = true;
        if (recorder.program !== program)
            removeProgram(recorder, program);
    }
    deleteRenderbuffer(object) {
        requireArguments(arguments.length, 1);
        const recorder = recorderOf(this);
        if (!renderbuffers.remove(recorder, object))
            return;
        if (recorder.renderbuffer === object)
            recorder.renderbuffer = null;
        detachFrom(recorder, object);
    }
    deleteShader(object) {
        requireArguments(arguments.length, 1);
        const recorder = recorderOf(this);
        const shader = shaders.data(object);
        if (!shader || recorder.lost || !shaders.owned(recorder, shader) || shader.deleted)
            return;
        shader.deleted = true;
        releaseShader(recorder, shader);
    }
    deleteTexture(object) {
        requireArguments(arguments.length, 1);
        const recorder = recorderOf(this);
        if (!textures.remove(recorder, object))
            return;
        for (const units of [recorder.flatTextures, recorder.cubeTextures]) {
            for (let unit = 0; unit < units.length; ++unit) {
                if (units[unit] === object)
                    units[unit] = null;
            }
        }
        detachFrom(recorder, object);
    }
    detachShader(programObject, shaderObject) {
        requireArguments(arguments.length, 2);
        const recorder = recorderOf(this);
        const program = programs.data(programObject), shader = shaders.data(shaderObject);
        if (!program || !shader)
            throw new TypeError("A WebGLProgram and a WebGLShader are required.");
        if (recorder.lost || !programs.usable(recorder, program) || !shaders.owned(recorder, shader))
            return;
        const slot = shader.type === VERTEX_SHADER ? 0 : 1;
        if (program.shaders[slot]?.data !== shader) {
            recorder.fail(INVALID_OPERATION);
            return;
        }
        program.shaders[slot] = null;
        program.order = program.order.filter((other) => other !== slot);
        recorder.write2(command.DetachShader, program.id, slot);
        releaseShader(recorder, shader);
    }
    drawArrays(mode, first, count) {
        requireArguments(arguments.length, 3);
        mode |= 0;
        first |= 0;
        count |= 0;
        const recorder = recorderOf(this);
        recorder.write3(command.DrawArrays, mode, first, count);
        if (!recorder.dirty)
            markDirty(recorder);
    }
    drawElements(mode, count, type, offset) {
        requireArguments(arguments.length, 4);
        mode |= 0;
        count |= 0;
        type |= 0;
        offset = toSize(offset);
        const recorder = recorderOf(this);
        recorder.write4(command.DrawElements, mode, count, type, offset);
        if (!recorder.dirty)
            markDirty(recorder);
    }
    finish() {
        const recorder = recorderOf(this);
        if (!recorder.lost)
            recorder.query(command.Finish);
    }
    flush() {
        const recorder = recorderOf(this);
        recorder.write0(command.Flush);
        recorder.submit();
    }
    framebufferRenderbuffer(target, attachment, renderbufferTarget, object) {
        requireArguments(arguments.length, 4);
        target |= 0;
        attachment |= 0;
        renderbufferTarget |= 0;
        const recorder = recorderOf(this);
        const data = renderbuffers.data(object);
        if (target !== FRAMEBUFFER || renderbufferTarget !== RENDERBUFFER || !attachmentsAt(attachment)) {
            recorder.fail(INVALID_ENUM);
            return;
        }
        if (!recorder.framebuffer) {
            recorder.fail(INVALID_OPERATION);
            return;
        }
        if (data) {
            if (!renderbuffers.usable(recorder, data))
                return;
            data.created = true;
        }
        const { attachments } = framebuffers.data(recorder.framebuffer);
        if (data)
            attachments.set(attachment, object);
        else
            attachments.delete(attachment);
        recorder.write4(command.FramebufferRenderbuffer, target, attachment, renderbufferTarget, data ? data.id : 0);
    }
    framebufferTexture2D(target, attachment, textureTarget, object, level) {
        requireArguments(arguments.length, 5);
        target |= 0;
        attachment |= 0;
        textureTarget |= 0;
        level |= 0;
        const recorder = recorderOf(this);
        const data = textures.data(object);
        const cube = textureTarget >= 0x8515 && textureTarget <= 0x851a;
        if (target !== FRAMEBUFFER || !attachmentsAt(attachment) || (textureTarget !== TEXTURE_2D && !cube)) {
            recorder.fail(INVALID_ENUM);
            return;
        }
        if (!recorder.framebuffer) {
            recorder.fail(INVALID_OPERATION);
            return;
        }
        if (data) {
            if (!textures.usable(recorder, data))
                return;
            if (level < 0 || (level && !(recorder.enabled & extension.OES_fbo_render_mipmap))) {
                recorder.fail(INVALID_VALUE);
                return;
            }
            if (data.target !== (cube ? TEXTURE_CUBE_MAP : TEXTURE_2D)) {
                recorder.fail(INVALID_OPERATION);
                return;
            }
        }
        const { attachments } = framebuffers.data(recorder.framebuffer);
        if (data)
            attachments.set(attachment, object);
        else
            attachments.delete(attachment);
        recorder.writeMany(command.FramebufferTexture, [target, attachment, textureTarget, data ? data.id : 0, level]);
    }
    getActiveAttrib(object, index) {
        requireArguments(arguments.length, 2);
        return activeInfo(recorderOf(this), object, index >>> 0, "attributes");
    }
    getActiveUniform(object, index) {
        requireArguments(arguments.length, 2);
        return activeInfo(recorderOf(this), object, index >>> 0, "uniforms");
    }
    getAttachedShaders(object) {
        requireArguments(arguments.length, 1);
        const recorder = recorderOf(this);
        const program = programs.data(object);
        if (!program)
            throw new TypeError("A WebGLProgram is required.");
        if (recorder.lost || !programs.usable(recorder, program))
            return null;
        return program.order.map((slot) => program.shaders[slot].object);
    }
    getAttribLocation(object, name) {
        requireArguments(arguments.length, 2);
        const recorder = recorderOf(this);
        name = `${name}`;
        const program = linkedProgram(recorder, object);
        if (!program || !validName(recorder, name) || reservedName.test(name))
            return -1;
        return programInterface(recorder, program).attributeLocations.get(name) ?? -1;
    }
    getBufferParameter(target, name) {
        requireArguments(arguments.length, 2);
        target |= 0;
        name |= 0;
        const recorder = recorderOf(this);
        return recorder.lost ? null : recorder.query(command.GetBufferParameter, target, name, 0, 2);
    }
    getError() {
        const recorder = recorderOf(this);
        if (!recorder.lost)
            return recorder.query(command.GetError) ?? 0;
        if (recorder.reportsLoss) {
            recorder.reportsLoss = false;
            return CONTEXT_LOST_WEBGL;
        }
        const error = recorder.pendingError || 0;
        recorder.pendingError = 0;
        return error;
    }
    getFramebufferAttachmentParameter(target, attachment, name) {
        requireArguments(arguments.length, 3);
        target |= 0;
        attachment |= 0;
        name |= 0;
        const recorder = recorderOf(this);
        if (recorder.lost)
            return null;
        if (target !== FRAMEBUFFER || !attachmentsAt(attachment)) {
            recorder.fail(INVALID_ENUM);
            return null;
        }
        if (name === ATTACHMENT_OBJECT_NAME && recorder.framebuffer) {
            const object = framebuffers.data(recorder.framebuffer).attachments.get(attachment);
            if (object)
                return object;
        }
        return recorder.query(command.GetFramebufferParameter, target, attachment, name, 3);
    }
    getParameter(name) {
        requireArguments(arguments.length, 1);
        name |= 0;
        const recorder = recorderOf(this);
        if (recorder.lost)
            return null;
        const object = objectParameters.get(name);
        if (object)
            return object(recorder);
        if (name === VERTEX_ARRAY_BINDING && recorder.enabled & extension.OES_vertex_array_object)
            return recorder.vertexArrayObject;
        if (textParameters.has(name))
            return textParameters.get(name);
        const value = recorder.query(command.GetParameter, name, 0, 0, 1);
        if (!Array.isArray(value) || typeof value[0] === "boolean")
            return value;
        if (name === COMPRESSED_TEXTURE_FORMATS)
            return new Uint32Array(value);
        return integerArrays.has(name) ? new Int32Array(value) : new Float32Array(value);
    }
    getProgramInfoLog(object) {
        requireArguments(arguments.length, 1);
        const recorder = recorderOf(this);
        const program = programs.data(object);
        if (!program)
            throw new TypeError("A WebGLProgram is required.");
        return recorder.lost || !programs.usable(recorder, program) ? null : recorder.query(command.GetProgramLog, program.id, 0, 0, 1);
    }
    getProgramParameter(object, name) {
        requireArguments(arguments.length, 2);
        name |= 0;
        const recorder = recorderOf(this);
        const program = programs.data(object);
        if (!program)
            throw new TypeError("A WebGLProgram is required.");
        if (recorder.lost || !programs.usable(recorder, program))
            return null;
        if (name === DELETE_STATUS)
            return program.deleted;
        if (name === ATTACHED_SHADERS)
            return program.order.length;
        if (name === LINK_STATUS)
            return linkStatus(recorder, program);
        return recorder.query(command.GetProgramParameter, program.id, name, 0, 2);
    }
    getRenderbufferParameter(target, name) {
        requireArguments(arguments.length, 2);
        target |= 0;
        name |= 0;
        const recorder = recorderOf(this);
        if (recorder.lost)
            return null;
        if (target !== RENDERBUFFER) {
            recorder.fail(INVALID_ENUM);
            return null;
        }
        return recorder.query(command.GetRenderbufferParameter, name, 0, 0, 1);
    }
    getShaderInfoLog(object) {
        requireArguments(arguments.length, 1);
        const recorder = recorderOf(this);
        const shader = shaders.data(object);
        if (!shader)
            throw new TypeError("A WebGLShader is required.");
        return recorder.lost || !shaders.usable(recorder, shader) ? null : recorder.query(command.GetShaderLog, shader.id, 0, 0, 1);
    }
    getShaderParameter(object, name) {
        requireArguments(arguments.length, 2);
        name |= 0;
        const recorder = recorderOf(this);
        const shader = shaders.data(object);
        if (!shader)
            throw new TypeError("A WebGLShader is required.");
        if (recorder.lost || !shaders.usable(recorder, shader))
            return null;
        if (name === DELETE_STATUS)
            return shader.deleted;
        if (name === SHADER_TYPE)
            return shader.type;
        return recorder.query(command.GetShaderParameter, shader.id, name, 0, 2);
    }
    getShaderPrecisionFormat(shaderType, precisionType) {
        requireArguments(arguments.length, 2);
        shaderType |= 0;
        precisionType |= 0;
        const recorder = recorderOf(this);
        const values = recorder.lost ? null : recorder.query(command.GetPrecision, shaderType, precisionType, 0, 2);
        if (!values)
            return null;
        const format = Object.create(WebGLShaderPrecisionFormat.prototype);
        new describedStamp(format, { rangeMin: values[0], rangeMax: values[1], precision: values[2] });
        return format;
    }
    getShaderSource(object) {
        requireArguments(arguments.length, 1);
        const recorder = recorderOf(this);
        const shader = shaders.data(object);
        if (!shader)
            throw new TypeError("A WebGLShader is required.");
        return recorder.lost || !shaders.usable(recorder, shader) ? null : shader.source;
    }
    getTexParameter(target, name) {
        requireArguments(arguments.length, 2);
        target |= 0;
        name |= 0;
        const recorder = recorderOf(this);
        return recorder.lost ? null : recorder.query(command.GetTexParameter, target, name, 0, 2);
    }
    getUniform(programObject, object) {
        requireArguments(arguments.length, 2);
        const recorder = recorderOf(this);
        const location = locationStamp.get(object);
        const program = linkedProgram(recorder, programObject);
        if (!program)
            return null;
        if (location.program !== program || location.serial !== program.serial) {
            recorder.fail(INVALID_OPERATION);
            return null;
        }
        const value = recorder.query(command.GetUniform, program.id, location.position, location.element, 3);
        if (!Array.isArray(value) || typeof value[0] === "boolean")
            return value;
        return location.integral ? new Int32Array(value) : new Float32Array(value);
    }
    getUniformLocation(object, name) {
        requireArguments(arguments.length, 2);
        const recorder = recorderOf(this);
        name = `${name}`;
        const program = linkedProgram(recorder, object);
        if (!program || !validName(recorder, name) || reservedName.test(name))
            return null;
        const { uniformNames, uniforms } = programInterface(recorder, program);
        let element = 0, found = uniformNames.get(name);
        if (!found) {
            const match = /^(.*)\[(0|[1-9][0-9]{0,8})\]$/.exec(name);
            found = match && uniformNames.get(match[1]);
            if (!found || !found.array || +match[2] >= found.size)
                return null;
            element = +match[2];
        }
        const { type } = uniforms[found.position];
        const location = Object.create(WebGLUniformLocation.prototype);
        new locationStamp(location, {
            program, serial: program.serial, position: found.position, element, array: found.array, size: found.size - element,
            integral: type >= 0x8b53 && type <= 0x8b55,
        });
        return location;
    }
    getVertexAttrib(index, name) {
        requireArguments(arguments.length, 2);
        index |= 0;
        name |= 0;
        const recorder = recorderOf(this);
        if (recorder.lost)
            return null;
        if (index >>> 0 < recorder.limits.attributes && name === VERTEX_ATTRIB_ARRAY_BUFFER_BINDING)
            return recorder.vertexArray.buffers[index];
        if (name === VERTEX_ATTRIB_ARRAY_POINTER) {
            recorder.fail(INVALID_ENUM);
            return null;
        }
        const value = recorder.query(command.GetVertexAttribute, index, name, 0, 2);
        return name === CURRENT_VERTEX_ATTRIB && value ? new Float32Array(value) : value;
    }
    getVertexAttribOffset(index, name) {
        requireArguments(arguments.length, 2);
        index |= 0;
        name |= 0;
        const recorder = recorderOf(this);
        if (recorder.lost)
            return 0;
        if (name !== VERTEX_ATTRIB_ARRAY_POINTER) {
            recorder.fail(INVALID_ENUM);
            return 0;
        }
        return recorder.query(command.GetVertexAttribute, index, name, 0, 2) ?? 0;
    }
    isBuffer(object) {
        requireArguments(arguments.length, 1);
        return buffers.check(recorderOf(this), object);
    }
    isEnabled(capability) {
        requireArguments(arguments.length, 1);
        capability |= 0;
        const recorder = recorderOf(this);
        const enabled = recorder.lost ? false : recorder.query(command.GetParameter, capability, 0, 0, 1);
        if (typeof enabled === "boolean")
            return enabled;
        return false;
    }
    isFramebuffer(object) {
        requireArguments(arguments.length, 1);
        return framebuffers.check(recorderOf(this), object);
    }
    isProgram(object) {
        requireArguments(arguments.length, 1);
        return programs.check(recorderOf(this), object);
    }
    isRenderbuffer(object) {
        requireArguments(arguments.length, 1);
        return renderbuffers.check(recorderOf(this), object);
    }
    isShader(object) {
        requireArguments(arguments.length, 1);
        return shaders.check(recorderOf(this), object);
    }
    isTexture(object) {
        requireArguments(arguments.length, 1);
        return textures.check(recorderOf(this), object);
    }
    linkProgram(object) {
        requireArguments(arguments.length, 1);
        const recorder = recorderOf(this);
        const program = programs.data(object);
        if (!program)
            throw new TypeError("A WebGLProgram is required.");
        if (recorder.lost || !programs.usable(recorder, program))
            return;
        ++program.serial;
        recorder.write1(command.LinkProgram, program.id);
        recorder.submit();
    }
    pixelStorei(name, value) {
        requireArguments(arguments.length, 2);
        name |= 0;
        value = typeof value === "boolean" ? +value : value | 0;
        const recorder = recorderOf(this);
        if (value === 1 || value === 2 || value === 4 || value === 8) {
            if (name === UNPACK_ALIGNMENT)
                recorder.unpackAlignment = value;
            else if (name === PACK_ALIGNMENT)
                recorder.packAlignment = value;
        }
        recorder.write2(command.PixelStore, name, value);
    }
    readPixels(x, y, width, height, format, type, pixels) {
        requireArguments(arguments.length, 7);
        x |= 0;
        y |= 0;
        width |= 0;
        height |= 0;
        format |= 0;
        type |= 0;
        const recorder = recorderOf(this);
        if (recorder.lost)
            return;
        if (isMissing(pixels)) {
            recorder.fail(INVALID_VALUE);
            return;
        }
        if (!isView(pixels))
            throw new TypeError("An ArrayBufferView is required.");
        const known = pixelTypes.get(type);
        if (!known) {
            recorder.fail(INVALID_ENUM);
            return;
        }
        if (!known.arrays.includes(typedArrayTag(pixels))) {
            recorder.fail(INVALID_OPERATION);
            return;
        }
        recorder.writeMany(command.ReadPixels, [x, y, width, height, format, type]);
        recorder.sync(pixels);
    }
    renderbufferStorage(target, format, width, height) {
        requireArguments(arguments.length, 4);
        target |= 0;
        format |= 0;
        width |= 0;
        height |= 0;
        const recorder = recorderOf(this);
        if (target !== RENDERBUFFER)
            recorder.fail(INVALID_ENUM);
        else
            recorder.write4(command.RenderbufferStorage, target, format, width, height);
    }
    sampleCoverage(value, invert) {
        requireArguments(arguments.length, 2);
        value = +value;
        const recorder = recorderOf(this), position = recorder.start();
        recorder.integers[position] = command.SampleCoverage;
        recorder.floats[position + 1] = value;
        recorder.integers[position + 2] = invert ? 1 : 0;
        recorder.position = position + 3;
    }
    shaderSource(object, source) {
        requireArguments(arguments.length, 2);
        const recorder = recorderOf(this);
        const shader = shaders.data(object);
        source = `${source}`;
        if (!shader)
            throw new TypeError("A WebGLShader is required.");
        if (recorder.lost || !shaders.usable(recorder, shader))
            return;
        shader.source = source;
        recorder.start();
        const payload = native.text(recorder.handle, source);
        if (payload < 0)
            recorder.fail(OUT_OF_MEMORY);
        else
            recorder.write2(command.ShaderSource, shader.id, payload);
    }
    stencilFunc(compare, reference, mask) {
        requireArguments(arguments.length, 3);
        compare |= 0;
        reference |= 0;
        mask |= 0;
        recorderOf(this).write4(command.StencilFunction, 0x0408, compare, reference, mask);
    }
    stencilMask(mask) {
        requireArguments(arguments.length, 1);
        mask |= 0;
        recorderOf(this).write2(command.StencilMask, 0x0408, mask);
    }
    stencilOp(fail, depthFail, pass) {
        requireArguments(arguments.length, 3);
        fail |= 0;
        depthFail |= 0;
        pass |= 0;
        recorderOf(this).write4(command.StencilOperation, 0x0408, fail, depthFail, pass);
    }
    texImage2D(target, level, internalFormat, width, height, border, format, type, pixels) {
        requireArguments(arguments.length, 6);
        const recorder = recorderOf(this);
        target |= 0;
        level |= 0;
        internalFormat |= 0;
        let payload;
        if (arguments.length < 9) {
            if (arguments.length > 6)
                throw new TypeError("Invalid number of arguments.");
            const source = border;
            format = width | 0;
            type = height | 0;
            if (recorder.lost)
                return;
            recorder.start();
            payload = storeSource(recorder, source);
            width = height = fromSource;
            border = 0;
        } else {
            width |= 0;
            height |= 0;
            border |= 0;
            format |= 0;
            type |= 0;
            if (recorder.lost)
                return;
            if (width < 0 || height < 0) {
                recorder.fail(INVALID_VALUE);
                return;
            }
            recorder.start();
            payload = storeView(recorder, pixels, width, height, format, type);
        }
        if (payload !== null)
            recorder.writeMany(command.TexImage, [target, level, internalFormat, width, height, border, format, type, payload]);
    }
    texSubImage2D(target, level, x, y, width, height, format, type, pixels) {
        requireArguments(arguments.length, 7);
        const recorder = recorderOf(this);
        target |= 0;
        level |= 0;
        x |= 0;
        y |= 0;
        let payload;
        if (arguments.length < 9) {
            if (arguments.length > 7)
                throw new TypeError("Invalid number of arguments.");
            const source = format;
            format = width | 0;
            type = height | 0;
            if (recorder.lost)
                return;
            recorder.start();
            payload = storeSource(recorder, source);
            width = height = fromSource;
        } else {
            width |= 0;
            height |= 0;
            format |= 0;
            type |= 0;
            if (recorder.lost)
                return;
            if (width < 0 || height < 0) {
                recorder.fail(INVALID_VALUE);
                return;
            }
            recorder.start();
            payload = storeView(recorder, pixels, width, height, format, type);
            if (payload === noPayload) {
                recorder.fail(INVALID_VALUE);
                return;
            }
        }
        if (payload !== null)
            recorder.writeMany(command.TexSubImage, [target, level, x, y, width, height, format, type, payload]);
    }
    texParameterf(target, name, value) {
        requireArguments(arguments.length, 3);
        writeTexParameter(recorderOf(this), target | 0, name | 0, +value);
    }
    texParameteri(target, name, value) {
        requireArguments(arguments.length, 3);
        writeTexParameter(recorderOf(this), target | 0, name | 0, value | 0);
    }
    useProgram(object) {
        requireArguments(arguments.length, 1);
        const recorder = recorderOf(this);
        const program = programs.data(object);
        if (recorder.lost)
            return;
        if (program) {
            if (!programs.usable(recorder, program))
                return;
            if (!linkStatus(recorder, program)) {
                recorder.fail(INVALID_OPERATION);
                return;
            }
        }
        if (recorder.program === program)
            return;
        const previous = recorder.program;
        recorder.programObject = program ? object : null;
        recorder.program = program;
        recorder.write1(command.UseProgram, program ? program.id : 0);
        if (previous?.deleted)
            removeProgram(recorder, previous);
    }
    validateProgram(object) {
        requireArguments(arguments.length, 1);
        const recorder = recorderOf(this);
        const program = programs.data(object);
        if (!program)
            throw new TypeError("A WebGLProgram is required.");
        if (!recorder.lost && programs.usable(recorder, program))
            recorder.write1(command.ValidateProgram, program.id);
    }
    vertexAttrib1f(index, x) {
        requireArguments(arguments.length, 2);
        writeAttribute(recorderOf(this), index | 0, +x, 0, 0, 1);
    }
    vertexAttrib2f(index, x, y) {
        requireArguments(arguments.length, 3);
        writeAttribute(recorderOf(this), index | 0, +x, +y, 0, 1);
    }
    vertexAttrib3f(index, x, y, z) {
        requireArguments(arguments.length, 4);
        writeAttribute(recorderOf(this), index | 0, +x, +y, +z, 1);
    }
    vertexAttrib4f(index, x, y, z, w) {
        requireArguments(arguments.length, 5);
        writeAttribute(recorderOf(this), index | 0, +x, +y, +z, +w);
    }
    vertexAttribPointer(index, size, type, normalized, stride, offset) {
        requireArguments(arguments.length, 6);
        index |= 0;
        size |= 0;
        type |= 0;
        stride |= 0;
        offset = toSize(offset);
        const recorder = recorderOf(this);
        if (index >>> 0 >= recorder.limits.attributes || size < 1 || size > 4 || stride < 0 || stride > 255 || offset < 0) {
            recorder.fail(INVALID_VALUE);
            return;
        }
        const alignment = type === FLOAT ? 3 : type === 0x1402 || type === UNSIGNED_SHORT ? 1 : type === 0x1400 || type === UNSIGNED_BYTE ? 0 : -1;
        if (alignment < 0) {
            recorder.fail(INVALID_ENUM);
            return;
        }
        if ((stride | offset) & alignment || (!recorder.arrayBuffer && offset)) {
            recorder.fail(INVALID_OPERATION);
            return;
        }
        recorder.vertexArray.buffers[index] = recorder.arrayBuffer;
        const position = recorder.start(), words = recorder.integers;
        words[position] = command.AttributePointer;
        words[position + 1] = index;
        words[position + 2] = size;
        words[position + 3] = type;
        words[position + 4] = normalized ? 1 : 0;
        words[position + 5] = stride;
        words[position + 6] = offset;
        recorder.position = position + 7;
    }
}
const activeInfo = (recorder, object, index, list) => {
    const program = programs.data(object);
    if (!program)
        throw new TypeError("A WebGLProgram is required.");
    if (recorder.lost || !programs.usable(recorder, program))
        return null;
    const description = programInterface(recorder, program)[list][index];
    if (!description) {
        recorder.fail(INVALID_VALUE);
        return null;
    }
    const info = Object.create(WebGLActiveInfo.prototype);
    new describedStamp(info, description);
    return info;
};
const writeTexParameter = (recorder, target, name, value) => {
    const position = recorder.start();
    recorder.integers[position] = command.TexParameter;
    recorder.integers[position + 1] = target;
    recorder.integers[position + 2] = name;
    recorder.floats[position + 3] = value;
    recorder.position = position + 4;
};

const { prototype } = WebGLRenderingContext;
const recorded = {
    blendColor: floats4(command.BlendColor),
    blendEquationSeparate: integers2(command.BlendEquation),
    blendFuncSeparate: integers4(command.BlendFunction),
    clearColor: floats4(command.ClearColor),
    clearDepth: floats1(command.ClearDepth),
    clearStencil: integers1(command.ClearStencil),
    cullFace: integers1(command.CullFace),
    depthFunc: integers1(command.DepthFunction),
    depthMask: booleans1(command.DepthMask),
    depthRange: floats2(command.DepthRange),
    disable: integers1(command.Disable),
    disableVertexAttribArray: integers1(command.DisableAttribute),
    enable: integers1(command.Enable),
    enableVertexAttribArray: integers1(command.EnableAttribute),
    frontFace: integers1(command.FrontFace),
    generateMipmap: integers1(command.GenerateMipmap),
    hint: integers2(command.Hint),
    lineWidth: floats1(command.LineWidth),
    polygonOffset: floats2(command.PolygonOffset),
    scissor: integers4(command.Scissor),
    stencilFuncSeparate: integers4(command.StencilFunction),
    stencilMaskSeparate: integers2(command.StencilMask),
    stencilOpSeparate: integers4(command.StencilOperation),
    viewport: integers4(command.Viewport),
};
for (let components = 1; components <= 4; ++components) {
    recorded[`uniform${components}f`] = uniformScalars(command.UniformFloats, components);
    recorded[`uniform${components}i`] = uniformScalars(command.UniformIntegers, components);
    recorded[`uniform${components}fv`] = uniformVectors(command.UniformFloats, components);
    recorded[`uniform${components}iv`] = uniformVectors(command.UniformIntegers, components);
    recorded[`vertexAttrib${components}fv`] = attributeVector(components);
    if (components > 1)
        recorded[`uniformMatrix${components}fv`] = uniformMatrices(components);
}
for (const name in recorded)
    method(prototype, name, recorded[name]);
for (const { prototype: target } of [WebGLRenderingContext, WebGLActiveInfo, WebGLShaderPrecisionFormat, WebGLContextEvent]) {
    for (const [name, descriptor] of Object.entries(Object.getOwnPropertyDescriptors(target))) {
        if (name !== "constructor")
            Object.defineProperty(target, name, { ...descriptor, enumerable: true });
    }
}
const contextConstants = {
    DEPTH_BUFFER_BIT: 0x100, STENCIL_BUFFER_BIT: 0x400, COLOR_BUFFER_BIT: 0x4000,
    POINTS: 0, LINES: 1, LINE_LOOP: 2, LINE_STRIP: 3, TRIANGLES: 4, TRIANGLE_STRIP: 5, TRIANGLE_FAN: 6,
    ZERO: 0, ONE: 1, SRC_COLOR: 0x300, ONE_MINUS_SRC_COLOR: 0x301, SRC_ALPHA: 0x302, ONE_MINUS_SRC_ALPHA: 0x303, DST_ALPHA: 0x304,
    ONE_MINUS_DST_ALPHA: 0x305, DST_COLOR: 0x306, ONE_MINUS_DST_COLOR: 0x307, SRC_ALPHA_SATURATE: 0x308,
    FUNC_ADD: 0x8006, BLEND_EQUATION: 0x8009, BLEND_EQUATION_RGB: 0x8009, BLEND_EQUATION_ALPHA: 0x883d, FUNC_SUBTRACT: 0x800a, FUNC_REVERSE_SUBTRACT: 0x800b,
    BLEND_DST_RGB: 0x80c8, BLEND_SRC_RGB: 0x80c9, BLEND_DST_ALPHA: 0x80ca, BLEND_SRC_ALPHA: 0x80cb, CONSTANT_COLOR: 0x8001,
    ONE_MINUS_CONSTANT_COLOR: 0x8002, CONSTANT_ALPHA: 0x8003, ONE_MINUS_CONSTANT_ALPHA: 0x8004, BLEND_COLOR: 0x8005,
    ARRAY_BUFFER, ELEMENT_ARRAY_BUFFER, ARRAY_BUFFER_BINDING: 0x8894, ELEMENT_ARRAY_BUFFER_BINDING: 0x8895,
    STREAM_DRAW: 0x88e0, STATIC_DRAW: 0x88e4, DYNAMIC_DRAW: 0x88e8, BUFFER_SIZE: 0x8764, BUFFER_USAGE: 0x8765, CURRENT_VERTEX_ATTRIB,
    FRONT: 0x404, BACK: 0x405, FRONT_AND_BACK: 0x408,
    CULL_FACE: 0xb44, BLEND: 0xbe2, DITHER: 0xbd0, STENCIL_TEST: 0xb90, DEPTH_TEST: 0xb71, SCISSOR_TEST: 0xc11, POLYGON_OFFSET_FILL: 0x8037,
    SAMPLE_ALPHA_TO_COVERAGE: 0x809e, SAMPLE_COVERAGE: 0x80a0,
    NO_ERROR: 0, INVALID_ENUM, INVALID_VALUE, INVALID_OPERATION, OUT_OF_MEMORY,
    CW: 0x900, CCW: 0x901, LINE_WIDTH: 0xb21, ALIASED_POINT_SIZE_RANGE: 0x846d, ALIASED_LINE_WIDTH_RANGE: 0x846e, CULL_FACE_MODE: 0xb45, FRONT_FACE: 0xb46,
    DEPTH_RANGE: 0xb70, DEPTH_WRITEMASK: 0xb72, DEPTH_CLEAR_VALUE: 0xb73, DEPTH_FUNC: 0xb74, STENCIL_CLEAR_VALUE: 0xb91, STENCIL_FUNC: 0xb92,
    STENCIL_FAIL: 0xb94, STENCIL_PASS_DEPTH_FAIL: 0xb95, STENCIL_PASS_DEPTH_PASS: 0xb96, STENCIL_REF: 0xb97, STENCIL_VALUE_MASK: 0xb93, STENCIL_WRITEMASK: 0xb98,
    STENCIL_BACK_FUNC: 0x8800, STENCIL_BACK_FAIL: 0x8801, STENCIL_BACK_PASS_DEPTH_FAIL: 0x8802, STENCIL_BACK_PASS_DEPTH_PASS: 0x8803,
    STENCIL_BACK_REF: 0x8ca3, STENCIL_BACK_VALUE_MASK: 0x8ca4, STENCIL_BACK_WRITEMASK: 0x8ca5, VIEWPORT: 0xba2, SCISSOR_BOX: 0xc10,
    COLOR_CLEAR_VALUE: 0xc22, COLOR_WRITEMASK: 0xc23, UNPACK_ALIGNMENT, PACK_ALIGNMENT, MAX_TEXTURE_SIZE: 0xd33, MAX_VIEWPORT_DIMS: 0xd3a,
    SUBPIXEL_BITS: 0xd50, RED_BITS: 0xd52, GREEN_BITS: 0xd53, BLUE_BITS: 0xd54, ALPHA_BITS: 0xd55, DEPTH_BITS: 0xd56, STENCIL_BITS: 0xd57,
    POLYGON_OFFSET_UNITS: 0x2a00, POLYGON_OFFSET_FACTOR: 0x8038, TEXTURE_BINDING_2D: 0x8069, SAMPLE_BUFFERS: 0x80a8, SAMPLES: 0x80a9,
    SAMPLE_COVERAGE_VALUE: 0x80aa, SAMPLE_COVERAGE_INVERT: 0x80ab, COMPRESSED_TEXTURE_FORMATS, DONT_CARE: 0x1100, FASTEST: 0x1101, NICEST: 0x1102,
    GENERATE_MIPMAP_HINT: 0x8192, BYTE: 0x1400, UNSIGNED_BYTE, SHORT: 0x1402, UNSIGNED_SHORT, INT: 0x1404, UNSIGNED_INT, FLOAT,
    DEPTH_COMPONENT: 0x1902, ALPHA: 0x1906, RGB: 0x1907, RGBA: 0x1908, LUMINANCE: 0x1909, LUMINANCE_ALPHA: 0x190a,
    UNSIGNED_SHORT_4_4_4_4: 0x8033, UNSIGNED_SHORT_5_5_5_1: 0x8034, UNSIGNED_SHORT_5_6_5: 0x8363, FRAGMENT_SHADER, VERTEX_SHADER,
    MAX_VERTEX_ATTRIBS: 0x8869, MAX_VERTEX_UNIFORM_VECTORS: 0x8dfb, MAX_VARYING_VECTORS: 0x8dfc, MAX_COMBINED_TEXTURE_IMAGE_UNITS: 0x8b4d,
    MAX_VERTEX_TEXTURE_IMAGE_UNITS: 0x8b4c, MAX_TEXTURE_IMAGE_UNITS: 0x8872, MAX_FRAGMENT_UNIFORM_VECTORS: 0x8dfd, SHADER_TYPE, DELETE_STATUS,
    LINK_STATUS, VALIDATE_STATUS: 0x8b83, ATTACHED_SHADERS, ACTIVE_UNIFORMS: 0x8b86, ACTIVE_ATTRIBUTES: 0x8b89, SHADING_LANGUAGE_VERSION: 0x8b8c,
    CURRENT_PROGRAM: 0x8b8d, NEVER: 0x200, LESS: 0x201, EQUAL: 0x202, LEQUAL: 0x203, GREATER: 0x204, NOTEQUAL: 0x205, GEQUAL: 0x206, ALWAYS: 0x207,
    KEEP: 0x1e00, REPLACE: 0x1e01, INCR: 0x1e02, DECR: 0x1e03, INVERT: 0x150a, INCR_WRAP: 0x8507, DECR_WRAP: 0x8508,
    VENDOR: 0x1f00, RENDERER: 0x1f01, VERSION: 0x1f02, NEAREST: 0x2600, LINEAR: 0x2601, NEAREST_MIPMAP_NEAREST: 0x2700, LINEAR_MIPMAP_NEAREST: 0x2701,
    NEAREST_MIPMAP_LINEAR: 0x2702, LINEAR_MIPMAP_LINEAR: 0x2703, TEXTURE_MAG_FILTER: 0x2800, TEXTURE_MIN_FILTER: 0x2801, TEXTURE_WRAP_S: 0x2802,
    TEXTURE_WRAP_T: 0x2803, TEXTURE_2D, TEXTURE: 0x1702, TEXTURE_CUBE_MAP, TEXTURE_BINDING_CUBE_MAP: 0x8514, TEXTURE_CUBE_MAP_POSITIVE_X: 0x8515,
    TEXTURE_CUBE_MAP_NEGATIVE_X: 0x8516, TEXTURE_CUBE_MAP_POSITIVE_Y: 0x8517, TEXTURE_CUBE_MAP_NEGATIVE_Y: 0x8518, TEXTURE_CUBE_MAP_POSITIVE_Z: 0x8519,
    TEXTURE_CUBE_MAP_NEGATIVE_Z: 0x851a, MAX_CUBE_MAP_TEXTURE_SIZE: 0x851c, ACTIVE_TEXTURE: 0x84e0, REPEAT: 0x2901, CLAMP_TO_EDGE: 0x812f, MIRRORED_REPEAT: 0x8370,
    FLOAT_VEC2: 0x8b50, FLOAT_VEC3: 0x8b51, FLOAT_VEC4: 0x8b52, INT_VEC2: 0x8b53, INT_VEC3: 0x8b54, INT_VEC4: 0x8b55, BOOL: 0x8b56, BOOL_VEC2: 0x8b57,
    BOOL_VEC3: 0x8b58, BOOL_VEC4: 0x8b59, FLOAT_MAT2: 0x8b5a, FLOAT_MAT3: 0x8b5b, FLOAT_MAT4: 0x8b5c, SAMPLER_2D: 0x8b5e, SAMPLER_CUBE: 0x8b60,
    VERTEX_ATTRIB_ARRAY_ENABLED: 0x8622, VERTEX_ATTRIB_ARRAY_SIZE: 0x8623, VERTEX_ATTRIB_ARRAY_STRIDE: 0x8624, VERTEX_ATTRIB_ARRAY_TYPE: 0x8625,
    VERTEX_ATTRIB_ARRAY_NORMALIZED: 0x886a, VERTEX_ATTRIB_ARRAY_POINTER, VERTEX_ATTRIB_ARRAY_BUFFER_BINDING, IMPLEMENTATION_COLOR_READ_TYPE: 0x8b9a,
    IMPLEMENTATION_COLOR_READ_FORMAT: 0x8b9b, COMPILE_STATUS, LOW_FLOAT: 0x8df0, MEDIUM_FLOAT: 0x8df1, HIGH_FLOAT: 0x8df2, LOW_INT: 0x8df3, MEDIUM_INT: 0x8df4,
    HIGH_INT: 0x8df5, FRAMEBUFFER, RENDERBUFFER, RGBA4: 0x8056, RGB5_A1: 0x8057, RGB565: 0x8d62, DEPTH_COMPONENT16: 0x81a5, STENCIL_INDEX8: 0x8d48,
    DEPTH_STENCIL: 0x84f9, RENDERBUFFER_WIDTH: 0x8d42, RENDERBUFFER_HEIGHT: 0x8d43, RENDERBUFFER_INTERNAL_FORMAT: 0x8d44, RENDERBUFFER_RED_SIZE: 0x8d50,
    RENDERBUFFER_GREEN_SIZE: 0x8d51, RENDERBUFFER_BLUE_SIZE: 0x8d52, RENDERBUFFER_ALPHA_SIZE: 0x8d53, RENDERBUFFER_DEPTH_SIZE: 0x8d54,
    RENDERBUFFER_STENCIL_SIZE: 0x8d55, FRAMEBUFFER_ATTACHMENT_OBJECT_TYPE: 0x8cd0, FRAMEBUFFER_ATTACHMENT_OBJECT_NAME: ATTACHMENT_OBJECT_NAME,
    FRAMEBUFFER_ATTACHMENT_TEXTURE_LEVEL: 0x8cd2, FRAMEBUFFER_ATTACHMENT_TEXTURE_CUBE_MAP_FACE: 0x8cd3, COLOR_ATTACHMENT0, DEPTH_ATTACHMENT, STENCIL_ATTACHMENT,
    DEPTH_STENCIL_ATTACHMENT, NONE: 0, FRAMEBUFFER_COMPLETE: 0x8cd5, FRAMEBUFFER_INCOMPLETE_ATTACHMENT: 0x8cd6, FRAMEBUFFER_INCOMPLETE_MISSING_ATTACHMENT: 0x8cd7,
    FRAMEBUFFER_INCOMPLETE_DIMENSIONS: 0x8cd9, FRAMEBUFFER_UNSUPPORTED: 0x8cdd, FRAMEBUFFER_BINDING: 0x8ca6, RENDERBUFFER_BINDING: 0x8ca7,
    MAX_RENDERBUFFER_SIZE: 0x84e8, INVALID_FRAMEBUFFER_OPERATION: 0x506, UNPACK_FLIP_Y_WEBGL: 0x9240, UNPACK_PREMULTIPLY_ALPHA_WEBGL: 0x9241,
    CONTEXT_LOST_WEBGL, UNPACK_COLORSPACE_CONVERSION_WEBGL: 0x9243, BROWSER_DEFAULT_WEBGL: 0x9244,
};
for (let unit = 0; unit < 32; ++unit)
    contextConstants[`TEXTURE${unit}`] = TEXTURE0 + unit;
constants(WebGLRenderingContext, contextConstants);
constants(prototype, contextConstants);

const interfaces = {
    WebGLRenderingContext, WebGLObject, WebGLBuffer, WebGLFramebuffer, WebGLProgram, WebGLRenderbuffer, WebGLShader, WebGLTexture, WebGLUniformLocation,
    WebGLActiveInfo, WebGLShaderPrecisionFormat, WebGLContextEvent,
};
for (const name in interfaces)
    Object.defineProperty(interfaces[name].prototype, Symbol.toStringTag, { value: name, configurable: true });
Object.defineProperty(WebGLVertexArrayObjectOES.prototype, Symbol.toStringTag, { value: "WebGLVertexArrayObjectOES", configurable: true });

const flag = (options, name, fallback) => options[name] === undefined ? fallback : !!options[name];
return {
    interfaces,
    present: presentDirty,
    create(canvas, options) {
        const source = options !== null && typeof options === "object" ? options : {};
        const wanted = {
            alpha: flag(source, "alpha", true), depth: flag(source, "depth", true), stencil: flag(source, "stencil", false),
            antialias: flag(source, "antialias", true), premultipliedAlpha: flag(source, "premultipliedAlpha", true),
            preserveDrawingBuffer: flag(source, "preserveDrawingBuffer", false),
        };
        const created = native.create(canvas.width, canvas.height, wanted);
        if (!created) {
            canvas.dispatchEvent(new WebGLContextEvent("webglcontextcreationerror", { statusMessage: "The graphics processor is not available." }));
            return null;
        }
        const attributes = {
            ...wanted, antialias: created.limits.samples > 0, desynchronized: false, failIfMajorPerformanceCaveat: false, powerPreference: "default", xrCompatible: false,
        };
        const recorder = new Recorder(created, canvas, attributes);
        const context = Object.create(prototype);
        new contextStamp(context, recorder);
        recorder.context = context;
        return context;
    },
    resize(context, width, height) {
        const recorder = recorderOf(context);
        recorder.fit(width, height);
        if (recorder.lost)
            return;
        recorder.write2(command.Resize, recorder.width, recorder.height);
        markDirty(recorder);
    },
    capture(context) {
        const recorder = recorderOf(context);
        const bytes = new Uint8ClampedArray(recorder.width * recorder.height * 4);
        if (!recorder.lost) {
            const words = recorder.position;
            recorder.position = 0;
            recorder.stored = 0;
            native.capture(recorder.handle, words, bytes);
        }
        return { width: recorder.width, height: recorder.height, bytes, clean: true };
    },
};
}))js"
