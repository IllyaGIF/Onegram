R"js(
const canvasContexts = new WeakMap();
const canvasBuffers = new WeakMap();
const imageDataState = new WeakMap();
const canvasGradientState = new WeakMap();
const canvasImageSources = new WeakMap();
const imageBitmapState = new WeakMap();
const imageBitmapKey = Symbol();
const dirtyCanvases = new Set();
const canvasContextKey = Symbol();
const canvasGradientKey = Symbol();
const nativeCanvasPixelLimit = 2 << 20;
const canvasIdentity = () => [1, 0, 0, 1, 0, 0];
const canvasDefaults = () => ({ matrix: canvasIdentity(), fill: 255, stroke: 255, alpha: 1, operation: "source-over", lineWidth: 1, lineCap: "butt", lineJoin: "miter", miterLimit: 10, dash: [], lineDashOffset: 0, smooth: true, clips: null, font: "10px sans-serif", textAlign: "start", textBaseline: "alphabetic", direction: "inherit" });
const canvasFormatColor = (color) => {
    if (canvasGradientState.has(color))
        return color;
    const rgb = color >>> 8;
    const alpha = (color & 255) / 255;
    return alpha === 1 ? "#" + rgb.toString(16).padStart(6, "0") : "rgba(" + (rgb >>> 16) + ", " + ((rgb >>> 8) & 255) + ", " + (rgb & 255) + ", " + Math.round(alpha * 1000) / 1000 + ")";
};
const canvasDimension = (element, name, fallback) => {
    const source = (mh.getAttribute(element, name) || "").replace(/^[\t\n\f\r ]+/, "");
    const match = /^\+?[0-9]+/.exec(source);
    const result = match ? Number(match[0]) : -1;
    return result >= 0 && result <= 2147483647 ? result : fallback;
};
const makeCanvasBuffer = (canvas, alpha) => {
    const width = canvas.width;
    const height = canvas.height;
    const available = width <= 8192 && height <= 8192 && width * height <= nativeCanvasPixelLimit;
    const bytes = new Uint8ClampedArray(available ? width * height * 4 : 0);
    if (!alpha)
        new Uint32Array(bytes.buffer).fill(0xff000000);
    return { width, height, bytes, alpha, clean: true };
};
let canvasPublishQueued = false;
const publishCanvas = (canvas) => {
    dirtyCanvases.add(canvas);
    if (canvasPublishQueued)
        return;
    canvasPublishQueued = true;
    Promise.resolve().then(() => {
        canvasPublishQueued = false;
        for (const element of dirtyCanvases) {
            dirtyCanvases.delete(element);
            const bitmap = canvasBuffers.get(element);
            if (bitmap.bytes.length)
                mh.canvasPresent(element, bitmap.width, bitmap.height, bitmap.bytes.buffer);
            else
                mh.canvasPresent(element, 0, 0, bitmap.bytes.buffer);
        }
    });
};
const canvasReset = (canvas) => {
    const context = canvasContexts.get(canvas);
    if (!context)
        return;
    const data = canvasContext(context);
    canvasBuffers.set(canvas, makeCanvasBuffer(canvas, data.alpha));
    data.current = canvasDefaults();
    data.stack = [];
    data.path = [];
    publishCanvas(canvas);
};
const canvasContextData = new WeakMap();
const canvasContext = (context) => {
    const data = canvasContextData.get(context);
    if (!data)
        throw new TypeError("Invalid CanvasRenderingContext2D");
    return data;
};

class ImageData {
    constructor(data, width, height) {
        if (arguments.length < 2)
            throw new TypeError("ImageData requires data and width or two dimensions.");
        if (data instanceof Uint8ClampedArray) {
            width = width >>> 0;
            height = height === undefined || typeof height === "object" ? data.length / 4 / width : height >>> 0;
            if (!width || !height || !Number.isInteger(height) || width * height * 4 !== data.length)
                throw domException("Invalid ImageData dimensions.", "IndexSizeError");
        } else {
            height = width >>> 0;
            width = data >>> 0;
            if (!width || !height)
                throw domException("ImageData dimensions must be nonzero.", "IndexSizeError");
            if (width * height > nativeCanvasPixelLimit)
                throw new RangeError("ImageData exceeds the bitmap limit.");
            data = new Uint8ClampedArray(width * height * 4);
        }
        imageDataState.set(this, { data, width, height });
    }
    get data() { return imageDataState.get(this).data; }
    get width() { return imageDataState.get(this).width; }
    get height() { return imageDataState.get(this).height; }
    get colorSpace() { return "srgb"; }
    get pixelFormat() { return "rgba-unorm8"; }
}

const canvasPoint = (m, x, y) => [m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5]];
const canvasRect = (m, x, y, w, h) => [canvasPoint(m, x, y), canvasPoint(m, x + w, y), canvasPoint(m, x + w, y + h), canvasPoint(m, x, y + h)];
const matrixProduct = (m, n) => [
    m[0] * n[0] + m[2] * n[1], m[1] * n[0] + m[3] * n[1],
    m[0] * n[2] + m[2] * n[3], m[1] * n[2] + m[3] * n[3],
    m[0] * n[4] + m[2] * n[5] + m[4], m[1] * n[4] + m[3] * n[5] + m[5]
];
const canvasShapeRules = { nonzero: 0, evenodd: 1, rectangle: 2 };
const canvasOperations = { "source-over": 0, "destination-over": 1, clear: 2, opaque: 3 };
const packCanvasPaths = (paths, rule) => {
    let size = 2;
    for (let index = 0; index < paths.length; ++index)
        size += 1 + paths[index].length * 2;
    const shape = new Float64Array(size);
    shape[0] = canvasShapeRules[rule];
    shape[1] = paths.length;
    let offset = 2;
    for (let index = 0; index < paths.length; ++index) {
        const path = paths[index];
        shape[offset++] = path.length;
        for (let vertex = 0; vertex < path.length; ++vertex) {
            const point = path[vertex];
            shape[offset++] = point[0];
            shape[offset++] = point[1];
        }
    }
    return shape;
};
const joinCanvasNumbers = (first, second) => {
    const result = new Float64Array(first.length + second.length);
    result.set(first);
    result.set(second, first.length);
    return result;
};
const canvasContains = (shape, x, y, includeEdges = false) => {
    let winding = 0;
    for (let polygon = 0, offset = 2; polygon < shape[1]; ++polygon) {
        const start = offset + 1, end = start + shape[offset] * 2;
        for (let index = start, previous = end - 2; index < end; previous = index, index += 2) {
            const ax = shape[previous], ay = shape[previous + 1];
            const bx = shape[index], by = shape[index + 1];
            if (includeEdges) {
                const dx = bx - ax, dy = by - ay, px = x - ax, py = y - ay;
                const length = Math.hypot(dx, dy);
                if (length && Math.abs(dx * py - dy * px) <= 1e-8 * length
                    && x >= Math.min(ax, bx) - 1e-8 && x <= Math.max(ax, bx) + 1e-8
                    && y >= Math.min(ay, by) - 1e-8 && y <= Math.max(ay, by) + 1e-8)
                    return true;
            }
            if ((ay > y) !== (by > y) && x < ax + (y - ay) * (bx - ax) / (by - ay))
                winding += by > ay ? 1 : -1;
        }
        offset = end;
    }
    return shape[0] === canvasShapeRules.evenodd ? (winding & 1) !== 0 : winding !== 0;
};

class CanvasGradient {
    constructor(key, axis) {
        if (key !== canvasGradientKey)
            throw new TypeError("Illegal constructor");
        canvasGradientState.set(this, { axis, stops: [], packed: null });
    }
    addColorStop(offset, value) {
        offset = Number(offset);
        if (!Number.isFinite(offset))
            throw new TypeError("Invalid color stop offset.");
        if (offset < 0 || offset > 1)
            throw domException("Color stop is out of range.", "IndexSizeError");
        const color = mh.canvasColor(`${value}`);
        if (color === null)
            throw domException("Invalid color stop color.", "SyntaxError");
        const gradient = canvasGradientState.get(this);
        const stops = gradient.stops;
        const index = stops.findIndex(stop => stop[0] > offset);
        const alpha = (color & 255) / 255;
        stops.splice(index < 0 ? stops.length : index, 0, [offset, (color >>> 24) * alpha, ((color >>> 16) & 255) * alpha, ((color >>> 8) & 255) * alpha, alpha]);
        gradient.packed = null;
    }
}

const packCanvasGradient = (gradient) => {
    if (!gradient.packed) {
        const { axis, stops } = gradient;
        const radial = axis.radial;
        const header = radial ? [1, ...radial.inverse, radial.x0, radial.y0, radial.r0, radial.dx, radial.dy, radial.dr] : [0, ...axis];
        gradient.packed = new Float64Array(header.concat(...stops)).buffer;
    }
    return gradient.packed;
};
const canvasPaint = (data, shape, color, clear = false) => {
    const bitmap = canvasBuffers.get(data.canvas);
    if (!bitmap.bytes.length)
        return;
    const current = data.current;
    const gradient = clear ? null : canvasGradientState.get(color);
    if (gradient && (!gradient.stops.length || !gradient.axis))
        return;
    if (!clear && !gradient && !((color & 255) * current.alpha))
        return;
    if (mh.canvasPaint(bitmap.bytes.buffer, bitmap.width, bitmap.height, !bitmap.alpha, current.clips, canvasOperations[clear ? "clear" : current.operation],
        clear || gradient ? 0 : color, current.alpha, gradient ? packCanvasGradient(gradient) : null, shape.buffer))
        publishCanvas(data.canvas);
};
const sameCanvasPoint = (first, second) => first[0] === second[0] && first[1] === second[1];
const canvasDashPaths = (points, closed, dash, offset) => {
    const cycle = dash.reduce((size, item) => size + item, 0);
    if (!(cycle > 0) || !Number.isFinite(cycle))
        return [{ points, closed }];
    let phase = offset % cycle;
    if (phase < 0)
        phase += cycle;
    let index = 0;
    while (phase > 0 && phase >= dash[index]) {
        phase -= dash[index];
        ++index;
    }
    if (index === dash.length)
        index = 0;
    let remaining = dash[index] - phase;
    let current = null;
    const runs = [];
    const start = point => {
        if (!current) {
            current = { points: [point], closed: false };
            runs.push(current);
        }
    };
    const advance = () => {
        if (index % 2 === 0)
            current = null;
        index = (index + 1) % dash.length;
        remaining = dash[index];
    };
    const segments = points.length - (closed ? 0 : 1);
    let pieces = 0;
    for (let edge = 0; edge < segments; ++edge) {
        const from = points[edge], to = points[(edge + 1) % points.length];
        const dx = to[0] - from[0], dy = to[1] - from[1];
        const length = Math.hypot(dx, dy);
        let distance = 0;
        const along = distance => distance === 0 ? from : distance === length ? to :
            [from[0] + dx * (distance / length), from[1] + dy * (distance / length)];
        while (distance < length && pieces++ < 32768) {
            const at = along(distance);
            if (remaining === 0) {
                if (index % 2 === 0) {
                    start(at);
                    current.tangent = [dx / length, dy / length];
                }
                advance();
                continue;
            }
            const step = Math.min(remaining, length - distance);
            const next = step === length - distance ? length : distance + step;
            if (next === distance) {
                advance();
                continue;
            }
            if (index % 2 === 0) {
                start(at);
                current.points.push(along(next));
            }
            distance = next;
            remaining = Math.max(0, remaining - step);
        }
        if (pieces >= 32768)
            break;
    }
    if (closed && runs.length) {
        const first = runs[0], last = runs[runs.length - 1];
        if (first.points.length > 1 && last.points.length > 1 && last.points[last.points.length - 1] === first.points[0]) {
            if (first === last) {
                first.points.pop();
                first.closed = true;
            } else {
                last.points.push(...first.points.slice(1));
                runs.shift();
            }
        }
    }
    return runs;
};
const canvasStrokePaths = (paths, current, matrix, alreadyTransformed) => {
    const [a, b, c, d, e, f] = matrix;
    const det = a * d - b * c;
    if (!det || !Number.isFinite(det))
        return packCanvasPaths([], "nonzero");
    const packed = [];
    const dots = [];
    for (const path of paths) {
        const points = [];
        for (const original of path) {
            const [x, y] = original;
            const point = alreadyTransformed ? [(d * (x - e) - c * (y - f)) / det, (a * (y - f) - b * (x - e)) / det] : original;
            if (!point.every(Number.isFinite))
                break;
            if (!points.length || !sameCanvasPoint(points[points.length - 1], point))
                points.push(point);
        }
        const closed = !!path.closed;
        if (closed && points.length > 1 && sameCanvasPoint(points[0], points[points.length - 1]))
            points.pop();
        if (points.length < 2)
            continue;
        for (const run of canvasDashPaths(points, closed, current.dash, current.lineDashOffset)) {
            const vertices = run.points;
            if (vertices.length > 1) {
                packed.push(run.closed ? 1 : 0, vertices.length);
                for (const [x, y] of vertices)
                    packed.push(x, y);
            } else if (run.tangent && current.lineCap !== "butt") {
                dots.push(run);
            }
        }
    }
    let outline = null;
    if (packed.length) {
        const cap = ["butt", "round", "square"].indexOf(current.lineCap);
        const join = ["miter", "round", "bevel"].indexOf(current.lineJoin);
        const shape = mh.canvasStroke(new Float64Array(packed).buffer, current.lineWidth, cap, join, current.miterLimit, new Float64Array(matrix).buffer);
        if (shape)
            outline = new Float64Array(shape);
    }
    const caps = [];
    const half = current.lineWidth / 2;
    for (const { points, tangent: [tx, ty] } of dots) {
        const [x, y] = points[0];
        const polygon = [];
        const count = current.lineCap === "square" ? 4 : 24;
        const radius = count === 4 ? half * Math.SQRT2 : half;
        const rotate = count === 4 ? Math.atan2(ty, tx) + Math.PI / 4 : 0;
        for (let index = 0; index < count; ++index) {
            const angle = rotate - index * 2 * Math.PI / count;
            polygon.push(canvasPoint(matrix, x + radius * Math.cos(angle), y + radius * Math.sin(angle)));
        }
        caps.push(polygon);
    }
    const ends = packCanvasPaths(caps, "nonzero");
    if (!outline)
        return ends;
    if (!caps.length)
        return outline;
    const combined = joinCanvasNumbers(outline, ends.subarray(2));
    combined[1] = outline[1] + caps.length;
    return combined;
};
const canvasRectangle = (context, values, clear) => {
    const data = canvasContext(context);
    const [x, y, width, height] = values.map(Number);
    if (![x, y, width, height].every(Number.isFinite) || !width || !height)
        return;
    const current = data.current, m = current.matrix;
    canvasPaint(data, packCanvasPaths([canvasRect(m, x, y, width, height)], m[1] === 0 && m[2] === 0 ? "rectangle" : "nonzero"), current.fill, clear);
};
const canvasCurrentSubpath = data => {
    let path = data.path[data.path.length - 1];
    if (!path || path.closed) {
        path = path ? [path[0]] : [];
        data.path.push(path);
    }
    return path;
};
const canvasCurve = (data, points) => {
    if (!points.every(point => point.every(Number.isFinite)))
        return;
    const path = canvasCurrentSubpath(data);
    if (!path.length)
        path.push(points[0]);
    const curve = [path[path.length - 1], ...points];
    let length = 0;
    for (let index = 1; index < curve.length; ++index)
        length += Math.hypot(curve[index][0] - curve[index - 1][0], curve[index][1] - curve[index - 1][1]);
    const steps = Math.min(128, Math.max(8, Math.ceil(Math.sqrt(length) * 2)));
    for (let index = 1; index <= steps; ++index) {
        const t = index / steps;
        let values = curve;
        while (values.length > 1) {
            const next = [];
            for (let edge = 1; edge < values.length; ++edge)
                next.push([values[edge - 1][0] * (1 - t) + values[edge][0] * t, values[edge - 1][1] * (1 - t) + values[edge][1] * t]);
            values = next;
        }
        path.push(values[0]);
    }
};
const readCanvasStyle = (data, value) => {
    if (canvasGradientState.has(value))
        return value;
    const text = `${value}`;
    let current = 255;
    if (text.trim().toLowerCase() === "currentcolor" && data.canvas.isConnected)
        current = mh.canvasColor(getComputedStyle(data.canvas).color) ?? 255;
    return mh.canvasColor(text, current);
};
const canvasInt = (value) => {
    value = Number(value);
    if (!Number.isFinite(value) || value < -2147483648 || value > 2147483647)
        throw new TypeError("Invalid canvas coordinate.");
    return Math.trunc(value);
};
const encodeCanvas = (canvas, requestedType, quality) => {
    const bitmap = canvasBuffers.get(canvas) || makeCanvasBuffer(canvas, true);
    if (!bitmap.clean)
        throw domException("Canvas bitmap is not origin-clean.", "SecurityError");
    const jpeg = requestedType === "image/jpeg";
    const compression = typeof quality === "number" && quality >= 0 && quality <= 1 ? Math.round(100 * quality) : 92;
    const buffer = bitmap.bytes.length ? mh.encodeCanvas(bitmap.width, bitmap.height, bitmap.bytes.buffer, jpeg, compression) : null;
    return [buffer, jpeg ? "image/jpeg" : "image/png"];
};

const unpackCanvasSource = (response) => {
    const [id, width, height, clean, buffer] = response;
    const bytes = buffer ? new Uint8ClampedArray(buffer) : null;
    return { id, width, height, clean, bytes };
};
const canvasSource = (image) => {
    if (imageBitmapState.has(image)) {
        const bitmap = imageBitmapState.get(image);
        if (!bitmap)
            throw domException("ImageBitmap is closed.", "InvalidStateError");
        return bitmap;
    }
    if (image instanceof htmlClasses.HTMLCanvasElement)
        return canvasBuffers.get(image) || makeCanvasBuffer(image, true);
    if (!(image instanceof htmlClasses.HTMLImageElement))
        throw new TypeError("Unsupported canvas image source.");
    const cached = canvasImageSources.get(image);
    const response = mh.canvasSource(image, cached?.id || 0);
    if (response === true)
        return cached;
    if (!response)
        return null;
    const source = unpackCanvasSource(response);
    canvasImageSources.set(image, source);
    return source;
};

class ImageBitmap {
    constructor(key, bitmap) {
        if (key !== imageBitmapKey)
            throw new TypeError("Illegal constructor");
        imageBitmapState.set(this, bitmap);
    }
    get width() { return imageBitmapData(this)?.width || 0; }
    get height() { return imageBitmapData(this)?.height || 0; }
    close() {
        imageBitmapData(this);
        imageBitmapState.set(this, null);
    }
}
Object.defineProperty(ImageBitmap.prototype, Symbol.toStringTag, { configurable: true, value: "ImageBitmap" });
const imageBitmapData = (bitmap) => {
    if (!imageBitmapState.has(bitmap))
        throw new TypeError("Invalid ImageBitmap");
    return imageBitmapState.get(bitmap);
};
const bitmapDimensions = (width, height) => {
    if (width > 8192 || height > 8192 || width * height > nativeCanvasPixelLimit)
        throw new RangeError("ImageBitmap exceeds the bitmap limit.");
};
const bitmapResizeDimension = (value) => {
    if (value === undefined)
        return undefined;
    const result = Math.trunc(Number(value));
    if (!Number.isFinite(result) || result < 0 || result > 4294967295)
        throw new TypeError("Invalid resize dimension.");
    return result;
};
const bitmapOption = (options, name, fallback, allowed) => {
    const value = options[name];
    if (value === undefined)
        return fallback;
    const result = String(value);
    if (!allowed.includes(result))
        throw new TypeError("Invalid ImageBitmap option: " + name);
    return result;
};
const formatImageBitmap = (source, rectangle, options) => {
    if (!source || !source.width || !source.height || (source.clean && !source.bytes?.length))
        throw domException("Unusable image source.", "InvalidStateError");
    bitmapDimensions(source.width, source.height);
    let [x, y, sw, sh] = rectangle || [0, 0, source.width, source.height];
    if (sw < 0) { x += sw; sw = -sw; }
    if (sh < 0) { y += sh; sh = -sh; }
    const width = options.width ?? (options.height === undefined ? sw : Math.ceil(sw * options.height / sh));
    const height = options.height ?? (options.width === undefined ? sh : Math.ceil(sh * options.width / sw));
    bitmapDimensions(sw, sh);
    bitmapDimensions(width, height);
    if (!source.bytes)
        return { width, height, clean: source.clean, bytes: null };
    const cropped = new Uint8ClampedArray(sw * sh * 4);
    const left = Math.max(x, 0), right = Math.min(x + sw, source.width);
    if (left < right) {
        for (let row = Math.max(y, 0); row < Math.min(y + sh, source.height); ++row) {
            const offset = (row * source.width + left) * 4;
            const targetRow = options.flip && width === sw && height === sh ? sh - 1 - (row - y) : row - y;
            cropped.set(source.bytes.subarray(offset, offset + (right - left) * 4), (targetRow * sw + left - x) * 4);
        }
    }
    if (width === sw && height === sh)
        return { width, height, clean: source.clean, bytes: cropped };
    const bytes = new Uint8ClampedArray(mh.canvasResample(cropped.buffer, sw, sh, width, height, options.smooth, !!options.flip));
    return { width, height, clean: source.clean, bytes };
};
async function createImageBitmap(image, ...args) {
    if (!arguments.length || (args.length > 1 && args.length < 4))
        throw new TypeError("Invalid createImageBitmap arguments.");
    const rectangle = args.length >= 4 ? args.slice(0, 4).map(value => Number(value) | 0) : null;
    const input = args[rectangle ? 4 : 0] ?? {};
    if (typeof input !== "object" && typeof input !== "function")
        throw new TypeError("Invalid ImageBitmap options.");
    const orientation = bitmapOption(input, "imageOrientation", "from-image", ["from-image", "flipY", "none"]);
    bitmapOption(input, "premultiplyAlpha", "default", ["default", "none", "premultiply"]);
    bitmapOption(input, "colorSpaceConversion", "default", ["default", "none"]);
    const quality = bitmapOption(input, "resizeQuality", "low", ["pixelated", "low", "medium", "high"]);
    const width = bitmapResizeDimension(input.resizeWidth), height = bitmapResizeDimension(input.resizeHeight);
    if (rectangle && (!rectangle[2] || !rectangle[3]))
        throw new RangeError("Empty source rectangle.");
    if (width === 0 || height === 0)
        throw domException("Empty resize dimensions.", "InvalidStateError");
    const options = { width, height, flip: orientation === "flipY", smooth: quality !== "pixelated" };
    let source;
    if (imageDataState.has(image)) {
        const data = imageDataState.get(image);
        source = { width: data.width, height: data.height, bytes: data.data, clean: true };
    } else if (blobState.has(image)) {
        if (blobData(image).size > (32 << 20))
            throw new RangeError("Encoded image exceeds the bitmap limit.");
        await new Promise(resolve => setTimeout(resolve, 0));
        const response = mh.canvasDecode(blobBuffer(image));
        source = response && unpackCanvasSource(response);
    } else {
        source = canvasSource(image);
    }
    const bitmap = new ImageBitmap(imageBitmapKey, formatImageBitmap(source, rectangle, options));
    await new Promise(resolve => setTimeout(resolve, 0));
    return bitmap;
}

const textMetricsKey = Symbol();
class TextMetrics {
    constructor(key, values) {
        if (key !== textMetricsKey)
            throw new TypeError("Illegal constructor");
        for (const [name, value] of Object.entries(values))
            define(this, name, { value: value || 0 });
    }
}
const canvasTextPosition = (current, width, ascent, descent, rtl) => {
    let x = 0, baseline = 0;
    if (current.textAlign === "center")
        x = width / 2;
    else if (current.textAlign === "right" || (current.textAlign === "start" && rtl) || (current.textAlign === "end" && !rtl))
        x = width;
    if (current.textBaseline === "top")
        baseline = ascent;
    else if (current.textBaseline === "hanging")
        baseline = ascent * 0.8;
    else if (current.textBaseline === "middle")
        baseline = (ascent - descent) / 2;
    else if (current.textBaseline === "bottom" || current.textBaseline === "ideographic")
        baseline = -descent;
    return [x, baseline];
};
const canvasTextShape = (data, value, draw, strokeWidth = 0) => mh.canvasText(data.canvas, data.current.font, `${value}`, data.current.direction, draw, strokeWidth);
const paintCanvasText = (data, shape, x, y, maxWidth, color) => {
    const bitmap = canvasBuffers.get(data.canvas);
    if (!shape || !bitmap.bytes.length)
        return;
    const [width, , , , , ascent, descent, rtl, maskLeft, maskTop, maskWidth, maskHeight, source] = shape;
    if (!source)
        return;
    const current = data.current;
    const scale = width > maxWidth ? maxWidth / width : 1;
    const [anchor, baseline] = canvasTextPosition(current, width, ascent, descent, rtl);
    const dx = x + (maskLeft - anchor) * scale, dy = y + baseline + maskTop;
    const m = current.matrix;
    const determinant = m[0] * m[3] - m[1] * m[2];
    if (!determinant || !Number.isFinite(determinant))
        return;
    const gradient = canvasGradientState.get(color);
    if (gradient && (!gradient.stops.length || !gradient.axis))
        return;
    const placement = new Float64Array([...m, 0, 0, maskWidth, maskHeight, dx, dy, maskWidth * scale, maskHeight]);
    if (mh.canvasMask(bitmap.bytes.buffer, bitmap.width, bitmap.height, !bitmap.alpha, current.clips, canvasOperations[current.operation],
        gradient ? 0 : color, current.alpha, gradient ? packCanvasGradient(gradient) : null, placement.buffer, source, maskWidth, maskHeight))
        publishCanvas(data.canvas);
};

const drawCanvasText = (context, count, value, x, y, maxWidth, stroke) => {
    if (count < 3)
        throw new TypeError("Drawing text requires text and coordinates.");
    const data = canvasContext(context);
    value = `${value}`;
    x = Number(x);
    y = Number(y);
    const limit = maxWidth === undefined ? Infinity : Number(maxWidth);
    if (!Number.isFinite(x) || !Number.isFinite(y) || !(limit > 0) || (maxWidth !== undefined && !Number.isFinite(limit)))
        return;
    const current = data.current;
    const shape = canvasTextShape(data, value, true, stroke ? current.lineWidth : 0);
    paintCanvasText(data, shape, x, y, limit, stroke ? current.stroke : current.fill);
};

class CanvasRenderingContext2D {
    constructor(key, canvas, alpha) {
        if (key !== canvasContextKey)
            throw new TypeError("Illegal constructor");
        canvasContextData.set(this, { canvas, alpha, current: canvasDefaults(), stack: [], path: [] });
    }
    get canvas() { return canvasContext(this).canvas; }
    getContextAttributes() { return { alpha: canvasContext(this).alpha, colorSpace: "srgb", desynchronized: false, willReadFrequently: false }; }
    get fillStyle() { return canvasFormatColor(canvasContext(this).current.fill); }
    set fillStyle(value) {
        const data = canvasContext(this);
        const color = readCanvasStyle(data, value);
        if (color !== null)
            data.current.fill = color;
    }
    get strokeStyle() { return canvasFormatColor(canvasContext(this).current.stroke); }
    set strokeStyle(value) {
        const data = canvasContext(this);
        const color = readCanvasStyle(data, value);
        if (color !== null)
            data.current.stroke = color;
    }
    get globalAlpha() { return canvasContext(this).current.alpha; }
    set globalAlpha(value) {
        const data = canvasContext(this);
        value = Number(value);
        if (value >= 0 && value <= 1)
            data.current.alpha = value;
    }
    get globalCompositeOperation() { return canvasContext(this).current.operation; }
    set globalCompositeOperation(value) {
        const data = canvasContext(this);
        value = `${value}`;
        if (value === "source-over" || value === "destination-over")
            data.current.operation = value;
    }
    get imageSmoothingEnabled() { return canvasContext(this).current.smooth; }
    set imageSmoothingEnabled(value) { canvasContext(this).current.smooth = !!value; }
    get lineCap() { return canvasContext(this).current.lineCap; }
    set lineCap(value) {
        const data = canvasContext(this);
        value = `${value}`;
        if (["butt", "round", "square"].includes(value))
            data.current.lineCap = value;
    }
    get lineJoin() { return canvasContext(this).current.lineJoin; }
    set lineJoin(value) {
        const data = canvasContext(this);
        value = `${value}`;
        if (["miter", "round", "bevel"].includes(value))
            data.current.lineJoin = value;
    }
    get miterLimit() { return canvasContext(this).current.miterLimit; }
    set miterLimit(value) {
        const data = canvasContext(this);
        value = Number(value);
        if (Number.isFinite(value) && value > 0)
            data.current.miterLimit = value;
    }
    get lineDashOffset() { return canvasContext(this).current.lineDashOffset; }
    set lineDashOffset(value) {
        const data = canvasContext(this);
        value = Number(value);
        if (Number.isFinite(value))
            data.current.lineDashOffset = value;
    }
    setLineDash(segments) {
        const data = canvasContext(this);
        if (segments == null || typeof segments[Symbol.iterator] !== "function")
            throw new TypeError("setLineDash requires an iterable.");
        const values = Array.from(segments, Number);
        if (values.every(value => Number.isFinite(value) && value >= 0))
            data.current.dash = values.length % 2 ? values.concat(values) : values;
    }
    getLineDash() { return canvasContext(this).current.dash.slice(); }
    get lineWidth() { return canvasContext(this).current.lineWidth; }
    set lineWidth(value) {
        const data = canvasContext(this);
        value = Number(value);
        if (Number.isFinite(value) && value > 0)
            data.current.lineWidth = value;
    }
    get font() { return canvasContext(this).current.font; }
    set font(value) {
        const data = canvasContext(this);
        const font = mh.canvasText(data.canvas, `${value}`, "", "ltr", false);
        if (font !== null)
            data.current.font = font;
    }
    get textAlign() { return canvasContext(this).current.textAlign; }
    set textAlign(value) {
        value = `${value}`;
        if (["start", "end", "left", "right", "center"].includes(value))
            canvasContext(this).current.textAlign = value;
    }
    get textBaseline() { return canvasContext(this).current.textBaseline; }
    set textBaseline(value) {
        value = `${value}`;
        if (["top", "hanging", "middle", "alphabetic", "ideographic", "bottom"].includes(value))
            canvasContext(this).current.textBaseline = value;
    }
    get direction() { return canvasContext(this).current.direction; }
    set direction(value) {
        value = `${value}`;
        if (["ltr", "rtl", "inherit"].includes(value))
            canvasContext(this).current.direction = value;
    }
    measureText(value) {
        if (!arguments.length)
            throw new TypeError("measureText requires text.");
        const data = canvasContext(this);
        const [width, left, right, top, bottom, ascent, descent, rtl] = canvasTextShape(data, value, false) || [0, 0, 0, 0, 0, 0, 0, 0];
        const [x, baseline] = canvasTextPosition(data.current, width, ascent, descent, rtl);
        return new TextMetrics(textMetricsKey, {
            width, actualBoundingBoxLeft: x - left, actualBoundingBoxRight: right - x,
            actualBoundingBoxAscent: -top - baseline, actualBoundingBoxDescent: bottom + baseline,
            fontBoundingBoxAscent: ascent - baseline, fontBoundingBoxDescent: descent + baseline,
            emHeightAscent: ascent - baseline, emHeightDescent: descent + baseline,
            hangingBaseline: ascent * 0.8 - baseline, alphabeticBaseline: -baseline, ideographicBaseline: -descent - baseline
        });
    }
    fillText(value, x, y, maxWidth) { drawCanvasText(this, arguments.length, value, x, y, maxWidth, false); }
    strokeText(value, x, y, maxWidth) { drawCanvasText(this, arguments.length, value, x, y, maxWidth, true); }
    save() {
        const data = canvasContext(this);
        if (data.stack.length < 256)
            data.stack.push({ ...data.current });
    }
    restore() {
        const data = canvasContext(this);
        if (data.stack.length)
            data.current = data.stack.pop();
    }
    reset() { canvasReset(canvasContext(this).canvas); }
    resetTransform() { canvasContext(this).current.matrix = canvasIdentity(); }
    transform(a, b, c, d, e, f) {
        const data = canvasContext(this);
        const values = [a, b, c, d, e, f].map(Number);
        if (values.every(Number.isFinite))
            data.current.matrix = matrixProduct(data.current.matrix, values);
    }
    setTransform(a, b, c, d, e, f) {
        const data = canvasContext(this);
        const values = arguments.length > 1 ? [a, b, c, d, e, f].map(Number) : ["a", "b", "c", "d", "e", "f"].map((key, index) => a?.[key] === undefined ? canvasIdentity()[index] : Number(a[key]));
        if (values.every(Number.isFinite))
            data.current.matrix = values;
    }
    translate(x, y) { this.transform(1, 0, 0, 1, x, y); }
    scale(x, y) { this.transform(x, 0, 0, y, 0, 0); }
    rotate(angle) {
        const cosine = Math.cos(angle), sine = Math.sin(angle);
        this.transform(cosine, sine, -sine, cosine, 0, 0);
    }
    fillRect(x, y, width, height) { canvasRectangle(this, [x, y, width, height], false); }
    strokeRect(x, y, width, height) {
        const data = canvasContext(this);
        const values = [x, y, width, height].map(Number);
        if (!values.every(Number.isFinite) || (!values[2] && !values[3]))
            return;
        const rect = canvasRect(canvasIdentity(), ...values);
        rect.closed = !!values[2] && !!values[3];
        const outline = canvasStrokePaths(rect.closed ? [rect] : [[rect[0], rect[2]]], data.current, data.current.matrix, false);
        canvasPaint(data, outline, data.current.stroke);
    }
    clearRect(x, y, width, height) { canvasRectangle(this, [x, y, width, height], true); }
    createLinearGradient(x0, y0, x1, y1) {
        const data = canvasContext(this);
        const coords = [x0, y0, x1, y1].map(Number);
        if (!coords.every(Number.isFinite))
            throw domException("Non-finite gradient coordinates.", "NotSupportedError");
        const m = data.current.matrix;
        const first = canvasPoint(m, coords[0], coords[1]);
        const x = coords[2] - coords[0], y = coords[3] - coords[1];
        const scale = (x * x + y * y) * (m[0] * m[3] - m[1] * m[2]);
        const axis = [(x * m[3] - y * m[1]) / scale, (y * m[0] - x * m[2]) / scale, ...first];
        return new CanvasGradient(canvasGradientKey, axis.every(Number.isFinite) ? axis : null);
    }
    createRadialGradient(x0, y0, r0, x1, y1, r1) {
        const data = canvasContext(this);
        const values = [x0, y0, r0, x1, y1, r1].map(Number);
        if (!values.every(Number.isFinite))
            throw new TypeError("The provided double value is non-finite.");
        if (values[2] < 0 || values[5] < 0)
            throw domException(`The ${values[2] < 0 ? "r0" : "r1"} provided is less than 0.`, "IndexSizeError");
        const m = data.current.matrix;
        const determinant = m[0] * m[3] - m[1] * m[2];
        const degenerate = values[0] === values[3] && values[1] === values[4] && values[2] === values[5];
        if (!determinant || !Number.isFinite(determinant) || degenerate)
            return new CanvasGradient(canvasGradientKey, null);
        const inverse = [m[3] / determinant, -m[1] / determinant, -m[2] / determinant, m[0] / determinant,
            (m[2] * m[5] - m[3] * m[4]) / determinant, (m[1] * m[4] - m[0] * m[5]) / determinant];
        const radial = { inverse, x0: values[0], y0: values[1], r0: values[2], dx: values[3] - values[0], dy: values[4] - values[1], dr: values[5] - values[2] };
        return new CanvasGradient(canvasGradientKey, { radial });
    }
    getTransform() {
        const m = canvasContext(this).current.matrix;
        return new DOMMatrix([m[0], m[1], m[2], m[3], m[4], m[5]]);
    }
    drawImage(image, ...values) {
        const data = canvasContext(this);
        if (values.length !== 2 && values.length !== 4 && values.length < 8)
            throw new TypeError("Invalid drawImage argument count.");
        let source = canvasSource(image);
        if (!source)
            return;
        const bitmap = canvasBuffers.get(data.canvas);
        if (!bitmap.bytes.length)
            return;
        const numbers = values.slice(0, 8).map(Number);
        if (!numbers.every(Number.isFinite))
            return;
        let [sx, sy, sw, sh, dx, dy, dw, dh] = numbers.length < 8
            ? [0, 0, source.width, source.height, numbers[0], numbers[1], numbers[2] ?? source.width, numbers[3] ?? source.height]
            : numbers;
        if (sw < 0) { sx += sw; sw = -sw; }
        if (sh < 0) { sy += sh; sh = -sh; }
        if (dw < 0) { dx += dw; dw = -dw; }
        if (dh < 0) { dy += dh; dh = -dh; }
        if (!sw || !sh || !dw || !dh || sx + sw <= 0 || sy + sh <= 0 || sx >= source.width || sy >= source.height)
            return;
        const current = data.current;
        const m = current.matrix;
        const determinant = m[0] * m[3] - m[1] * m[2];
        if (!determinant || !Number.isFinite(determinant))
            return;
        if (!source.clean)
            bitmap.clean = false;
        if (!source.bytes?.length)
            return;
        if (source === bitmap)
            source = { ...source, bytes: source.bytes.slice() };
        const placement = new Float64Array([...m, sx, sy, sw, sh, dx, dy, dw, dh]);
        if (mh.canvasImage(bitmap.bytes.buffer, bitmap.width, bitmap.height, !bitmap.alpha, current.clips, canvasOperations[current.operation],
            0, current.alpha, null, placement.buffer, source.bytes.buffer, source.width, source.height, current.smooth))
            publishCanvas(data.canvas);
    }
    beginPath() { canvasContext(this).path = []; }
    moveTo(x, y) {
        const data = canvasContext(this);
        const point = canvasPoint(data.current.matrix, Number(x), Number(y));
        if (point.every(Number.isFinite))
            data.path.push([point]);
    }
    lineTo(x, y) {
        const data = canvasContext(this);
        const point = canvasPoint(data.current.matrix, Number(x), Number(y));
        if (!point.every(Number.isFinite))
            return;
        canvasCurrentSubpath(data).push(point);
    }
    quadraticCurveTo(cx, cy, x, y) {
        const data = canvasContext(this), m = data.current.matrix;
        canvasCurve(data, [canvasPoint(m, Number(cx), Number(cy)), canvasPoint(m, Number(x), Number(y))]);
    }
    bezierCurveTo(c1x, c1y, c2x, c2y, x, y) {
        const data = canvasContext(this), m = data.current.matrix;
        canvasCurve(data, [canvasPoint(m, Number(c1x), Number(c1y)), canvasPoint(m, Number(c2x), Number(c2y)), canvasPoint(m, Number(x), Number(y))]);
    }
    arc(x, y, radius, start, end, reverse = false) { this.ellipse(x, y, radius, radius, 0, start, end, reverse); }
    ellipse(x, y, rx, ry, rotation, start, end, reverse = false) {
        const data = canvasContext(this), matrix = data.current.matrix;
        [x, y, rx, ry, rotation, start, end] = [x, y, rx, ry, rotation, start, end].map(Number);
        if (![x, y, rx, ry, rotation, start, end].every(Number.isFinite))
            return;
        if (rx < 0 || ry < 0)
            throw domException("Ellipse radii must be nonnegative.", "IndexSizeError");
        const full = Math.PI * 2;
        let delta = end - start;
        if ((!reverse && delta >= full) || (reverse && delta <= -full))
            delta = reverse ? -full : full;
        else if (reverse && delta > 0)
            delta = (delta % full) - full;
        else if (!reverse && delta < 0)
            delta = (delta % full) + full;
        const cosine = Math.cos(rotation), sine = Math.sin(rotation);
        const steps = Math.min(256, Math.max(1, Math.ceil(Math.abs(delta) * Math.sqrt(Math.max(rx, ry) * Math.max(Math.abs(matrix[0]) + Math.abs(matrix[2]), Math.abs(matrix[1]) + Math.abs(matrix[3])) + 1))));
        const path = canvasCurrentSubpath(data);
        for (let index = 0; index <= steps; ++index) {
            const angle = start + delta * index / steps;
            const px = rx * Math.cos(angle), py = ry * Math.sin(angle);
            const point = canvasPoint(matrix, x + px * cosine - py * sine, y + px * sine + py * cosine);
            if (point.every(Number.isFinite))
                path.push(point);
        }
    }
    closePath() {
        const path = canvasContext(this).path;
        const last = path[path.length - 1];
        if (last?.length)
            last.closed = true;
    }
    rect(x, y, width, height) {
        const data = canvasContext(this);
        const values = [x, y, width, height].map(Number);
        if (values.every(Number.isFinite)) {
            const polygon = canvasRect(data.current.matrix, ...values);
            polygon.closed = true;
            data.path.push(polygon);
        }
    }
    fill(rule = "nonzero") {
        const data = canvasContext(this);
        if (rule !== "nonzero" && rule !== "evenodd")
            throw new TypeError("Invalid canvas fill rule.");
        canvasPaint(data, packCanvasPaths(data.path, rule), data.current.fill);
    }
    stroke() {
        const data = canvasContext(this);
        const outline = canvasStrokePaths(data.path, data.current, data.current.matrix, true);
        canvasPaint(data, outline, data.current.stroke);
    }
    isPointInStroke(x, y) {
        const data = canvasContext(this);
        x = Number(x);
        y = Number(y);
        return Number.isFinite(x) && Number.isFinite(y) &&
            canvasContains(canvasStrokePaths(data.path, data.current, data.current.matrix, true), x, y, true);
    }
    clip(rule = "nonzero") {
        const data = canvasContext(this);
        if (rule !== "nonzero" && rule !== "evenodd")
            throw new TypeError("Invalid canvas fill rule.");
        const shape = packCanvasPaths(data.path, rule);
        const { clips } = data.current;
        data.current.clips = (clips ? joinCanvasNumbers(new Float64Array(clips), shape) : shape).buffer;
    }
    isPointInPath(x, y, rule = "nonzero") {
        const data = canvasContext(this);
        x = Number(x);
        y = Number(y);
        if (rule !== "nonzero" && rule !== "evenodd")
            throw new TypeError("Invalid canvas fill rule.");
        return Number.isFinite(x) && Number.isFinite(y) && canvasContains(packCanvasPaths(data.path, rule), x, y);
    }
    createImageData(width, height) {
        const data = imageDataState.get(width);
        return data ? new ImageData(data.width, data.height) : new ImageData(Math.abs(canvasInt(width)), Math.abs(canvasInt(height)));
    }
    getImageData(x, y, width, height) {
        const bitmap = canvasBuffers.get(canvasContext(this).canvas);
        [x, y, width, height] = [x, y, width, height].map(canvasInt);
        if (width < 0) { x += width; width = -width; }
        if (height < 0) { y += height; height = -height; }
        if (!width || !height)
            throw domException("ImageData dimensions must be nonzero.", "IndexSizeError");
        if (!bitmap.clean)
            throw domException("Canvas bitmap is not origin-clean.", "SecurityError");
        const result = new ImageData(width, height);
        if (!bitmap.bytes.length)
            return result;
        const left = Math.max(0, x), right = Math.min(bitmap.width, x + width);
        if (left >= right)
            return result;
        for (let row = Math.max(0, y); row < Math.min(bitmap.height, y + height); ++row) {
            const offset = (row * bitmap.width + left) * 4;
            result.data.set(bitmap.bytes.subarray(offset, offset + (right - left) * 4), ((row - y) * width + left - x) * 4);
        }
        return result;
    }
    putImageData(image, x, y, dirtyX, dirtyY, width, height) {
        const { canvas } = canvasContext(this);
        const source = imageDataState.get(image);
        if (!source)
            throw new TypeError("Expected an ImageData object.");
        if (arguments.length !== 3 && arguments.length < 7)
            throw new TypeError("Missing ImageData destination or dirty rectangle.");
        if (!source.data.byteLength)
            throw domException("ImageData buffer is detached.", "InvalidStateError");
        [x, y] = [x, y].map(canvasInt);
        [dirtyX, dirtyY, width, height] = arguments.length === 3 ? [0, 0, source.width, source.height] : [dirtyX, dirtyY, width, height].map(canvasInt);
        if (width < 0) { dirtyX += width; width = -width; }
        if (height < 0) { dirtyY += height; height = -height; }
        const bitmap = canvasBuffers.get(canvas);
        const left = Math.max(0, dirtyX, -x), right = Math.min(source.width, dirtyX + width, bitmap.width - x);
        const top = Math.max(0, dirtyY, -y), bottom = Math.min(source.height, dirtyY + height, bitmap.height - y);
        if (!bitmap.bytes.length || left >= right || top >= bottom)
            return;
        for (let row = top; row < bottom; ++row) {
            const start = (row * source.width + left) * 4;
            const target = ((row + y) * bitmap.width + left + x) * 4;
            const size = (right - left) * 4;
            bitmap.bytes.set(source.data.subarray(start, start + size), target);
        }
        if (!bitmap.alpha) {
            const area = packCanvasPaths([canvasRect(canvasIdentity(), left + x, top + y, right - left, bottom - top)], "rectangle");
            mh.canvasPaint(bitmap.bytes.buffer, bitmap.width, bitmap.height, true, null, canvasOperations.opaque, 0, 1, null, area.buffer);
        }
        publishCanvas(canvas);
    }
}

defineElementClass("HTMLCanvasElement", ["canvas"], (base) => class extends base {
    get width() { return canvasDimension(this, "width", 300); }
    set width(value) {
        value = value >>> 0;
        setAttribute(this, "width", String(value > 2147483647 ? 300 : value));
    }
    get height() { return canvasDimension(this, "height", 150); }
    set height(value) {
        value = value >>> 0;
        setAttribute(this, "height", String(value > 2147483647 ? 150 : value));
    }
    getContext(contextId, options) {
        if (!arguments.length)
            throw new TypeError("Canvas context type is required.");
        if (`${contextId}` !== "2d")
            return null;
        let context = canvasContexts.get(this);
        if (!context) {
            const alpha = options?.alpha === undefined || !!options.alpha;
            context = new CanvasRenderingContext2D(canvasContextKey, this, alpha);
            canvasContexts.set(this, context);
            canvasBuffers.set(this, makeCanvasBuffer(this, alpha));
            if (!alpha)
                publishCanvas(this);
        }
        return context;
    }
    toDataURL(type = "image/png", quality) {
        const [buffer, mime] = encodeCanvas(this, asciiLower(`${type}`), quality);
        return buffer ? "data:" + mime + ";base64," + binaryBase64(new Uint8Array(buffer)) : "data:,";
    }
    toBlob(callback, type = "image/png", quality) {
        if (typeof callback !== "function")
            throw new TypeError("A canvas Blob callback is required.");
        const [buffer, mime] = encodeCanvas(this, asciiLower(`${type}`), quality);
        setTimeout(() => callback(buffer ? new Blob([buffer], { type: mime }) : null), 0);
    }
});
)js"
