R"js(
const canvasContexts = new WeakMap();
const canvasBuffers = sharedState(mh.canvasKey);
const canvasPathKey = mh.canvasPathKey;
const graphicsContexts = new WeakMap();
const graphicsAvailable = mh.graphicsLibrary();
let graphicsLibrary = null;
const loadGraphics = () => graphicsLibrary ??= mh.graphicsLibrary({
    requestPresentation,
    graphicsSource,
    awaitInsertion(value) { watchInsertion(insertionWatcher.graphics, value); },
});
const graphicsSource = (source) => {
    if (source instanceof htmlClasses.HTMLImageElement || source instanceof htmlClasses.HTMLVideoElement)
        return { element: source, clean: true };
    if (!imageDataState.has(source)) {
        const bitmap = canvasSource(source);
        return bitmap?.columns === undefined ? bitmap : { ...bitmap, width: bitmap.columns, height: bitmap.rows };
    }
    const { data, width, height } = imageDataState.get(source);
    return { bytes: data, width, height, clean: true };
};
const canvasGradientState = new WeakMap();
const canvasPatternState = new WeakMap();
const canvasImageSources = new WeakMap();
const imageBitmapState = sharedState(mh.imageBitmapKey);
const imageBitmapKey = Symbol();
const dirtyCanvases = new Set();
const canvasContextKey = Symbol();
const canvasGradientKey = Symbol();
const canvasPatternKey = Symbol();
const canvasIdentity = () => [1, 0, 0, 1, 0, 0];
const solidCanvasShade = { gradient: null, pattern: null, pixels: null, shadow: null };
const noCanvasShadow = { color: 0, blur: 0, x: 0, y: 0, numbers: null, solid: solidCanvasShade };
const canvasDefaults = () => ({ matrix: canvasIdentity(), fill: 255, stroke: 255, alpha: 1, operation: "source-over", lineWidth: 1, lineCap: "butt", lineJoin: "miter", miterLimit: 10, dash: [], lineDashOffset: 0, smooth: true, clips: null, shadow: noCanvasShadow, font: "10px sans-serif", textAlign: "start", textBaseline: "alphabetic", direction: "inherit" });
const canvasFormatColor = (color) => {
    if (typeof color === "object")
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
const canvasAccess = { submit: 0, read: 1, write: 2 };
const canvasByteLength = (width, height) => width <= 8192 && height <= 8192 && width * height <= nativeCanvasPixelLimit ? width * height * 4 : 0;
const blankCanvasBitmap = ({ width, height }) => ({ width, height, bytes: new Uint8ClampedArray(canvasByteLength(width, height)), clean: true });
const attachCanvasBuffer = (canvas, alpha) => {
    const { width, height } = canvas;
    const [queue, buffer] = canvasByteLength(width, height) ? mh.canvasQueue(width, height, !alpha) : [null, new ArrayBuffer(0)];
    const bitmap = { width, height, bytes: new Uint8ClampedArray(buffer), alpha, clean: true, queue, pending: null, publishes: false };
    canvasBuffers.set(canvas, bitmap);
    return bitmap;
};
const settleCanvas = (bitmap) => {
    if (bitmap.pending !== null)
        bitmap.pending.flush();
};
const finishCanvas = (bitmap, access = canvasAccess.read) => {
    settleCanvas(bitmap);
    if (bitmap.queue)
        mh.canvasExecute(bitmap.queue, access);
    return bitmap;
};
const queueCanvasPaint = (bitmap, full) => {
    if (full)
        mh.canvasExecute(bitmap.queue, canvasAccess.submit);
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
            settleCanvas(bitmap);
            bitmap.publishes = false;
            mh.canvasPresent(element, bitmap.queue);
        }
    });
};
const canvasReset = (canvas) => {
    const context = canvasContexts.get(canvas);
    if (!context)
        return;
    const data = canvasContext(context);
    settleCanvas(data.bitmap);
    data.bitmap = attachCanvasBuffer(canvas, data.alpha);
    data.current = canvasDefaults();
    data.stack = [];
    data.path.reset();
    publishCanvas(canvas);
};
const canvasContext = (context) => {
    const data = context?.[canvasPathKey];
    if (data === undefined || data.bitmap === undefined)
        throw new TypeError("Invalid CanvasRenderingContext2D");
    return data;
};

const canvasPoint = (m, x, y) => [m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5]];
const matrixProduct = (m, n) => [
    m[0] * n[0] + m[2] * n[1], m[1] * n[0] + m[3] * n[1],
    m[0] * n[2] + m[2] * n[3], m[1] * n[2] + m[3] * n[3],
    m[0] * n[4] + m[2] * n[5] + m[4], m[1] * n[4] + m[3] * n[5] + m[5]
];
const pathVerbs = { reset: 0, move: 1, line: 2, quadratic: 3, cubic: 4, close: 5, rectangle: 6, ellipse: 7, tangentArc: 8, fill: 16, stroke: 17, pen: 18 };
const canvasSettings = { operation: 0, color: 1, opacity: 2, rule: 3, stroked: 4, lineWidth: 5, lineCap: 6, lineJoin: 7, miterLimit: 8, dashOffset: 9, transformed: 10, matrix: 11, count: 17 };
const canvasNumberCapacity = 512;
const canvasPaintNumbers = 18;
const lineCaps = { butt: 0, round: 1, square: 2 };
const lineJoins = { miter: 0, round: 1, bevel: 2 };
const canvasShapeRules = { nonzero: 0, evenodd: 1, rectangle: 2 };
const canvasErasing = 2;
const canvasOpaque = 3;
const canvasOperations = {
    "source-over": 0, "destination-over": 1, copy: 4, "source-in": 5, "source-out": 6, "destination-in": 7, "destination-atop": 8, clear: 9,
    "source-atop": 10, "destination-out": 11, xor: 12, lighter: 13, multiply: 14, screen: 15, exclusion: 16, overlay: 17, darken: 18, lighten: 19,
    "color-dodge": 20, "color-burn": 21, "hard-light": 22, "soft-light": 23, difference: 24, hue: 25, saturation: 26, color: 27, luminosity: 28
};
const erasesWithoutColor = (operation) => operation >= canvasOperations.copy && operation <= canvasOperations.clear;
class CanvasPath {
    constructor() {
        this.shape = mh.canvasPath();
        this.numbers = new Float64Array(canvasNumberCapacity);
        this.buffer = this.numbers.buffer;
        this.used = canvasSettings.count;
        this.target = null;
        this.clips = null;
        this.dash = null;
        this.shade = null;
        this.matrix = null;
        this.lineWidth = 0;
        this.lineCap = "";
        this.lineJoin = "";
        this.miterLimit = 0;
        this.dashOffset = 0;
        this.transformed = false;
    }
    append(verb, count) {
        if (this.used + count >= canvasNumberCapacity)
            this.flush();
        const start = this.used;
        this.numbers[start] = verb;
        this.used = start + count + 1;
        return start + 1;
    }
    reset() {
        if (this.target === null)
            this.used = canvasSettings.count;
        this.append(pathVerbs.reset, 0);
    }
    flush() {
        const { target, shade } = this;
        if (target !== null) {
            target.pending = null;
            this.target = null;
            this.matrix = null;
            mh.canvasPaint(target.queue, this.shape, this.buffer, this.takeUsed(), this.dash, this.clips, shade.gradient, shade.pattern, shade.pixels, shade.shadow);
        } else if (this.used > canvasSettings.count)
            mh.canvasPath(this.shape, this.buffer, this.takeUsed());
    }
    add(path, matrix) {
        path.flush();
        this.flush();
        mh.canvasAddPath(this.shape, path.shape, new Float64Array(matrix).buffer);
    }
    close() { this.append(pathVerbs.close, 0); }
    point(index, m, x, y) {
        const { numbers } = this;
        numbers[index] = m[0] * x + m[2] * y + m[4];
        numbers[index + 1] = m[1] * x + m[3] * y + m[5];
    }
    moveTo(m, x, y) { this.point(this.append(pathVerbs.move, 2), m, x, y); }
    lineTo(m, x, y) { this.point(this.append(pathVerbs.line, 2), m, x, y); }
    rectangle(m, x, y, width, height) {
        const right = x + width, bottom = y + height, index = this.append(pathVerbs.rectangle, 8);
        this.point(index, m, x, y);
        this.point(index + 2, m, right, y);
        this.point(index + 4, m, right, bottom);
        this.point(index + 6, m, x, bottom);
    }
    ellipse(m, x, y, rx, ry, rotation, start, end, reverse) {
        x = +x;
        y = +y;
        rx = +rx;
        ry = +ry;
        rotation = +rotation;
        start = +start;
        end = +end;
        if (x * 0 + y * 0 + rx * 0 + ry * 0 + rotation * 0 + start * 0 + end * 0 !== 0)
            return;
        if (rx < 0 || ry < 0)
            throw domException("Ellipse radii must be nonnegative.", "IndexSizeError");
        const index = this.append(pathVerbs.ellipse, 14), { numbers } = this;
        numbers[index] = x;
        numbers[index + 1] = y;
        numbers[index + 2] = rx;
        numbers[index + 3] = ry;
        numbers[index + 4] = rotation;
        numbers[index + 5] = start;
        numbers[index + 6] = end;
        numbers[index + 7] = reverse ? 1 : 0;
        for (let item = 0; item < 6; ++item)
            numbers[index + 8 + item] = m[item];
    }
    describe(rule, current, strokes) {
        const { numbers } = this;
        numbers[canvasSettings.rule] = rule;
        numbers[canvasSettings.stroked] = strokes ? 1 : 0;
        if (!strokes)
            return;
        numbers[canvasSettings.lineWidth] = current.lineWidth;
        numbers[canvasSettings.lineCap] = lineCaps[current.lineCap];
        numbers[canvasSettings.lineJoin] = lineJoins[current.lineJoin];
        numbers[canvasSettings.miterLimit] = current.miterLimit;
        numbers[canvasSettings.dashOffset] = current.lineDashOffset;
        numbers[canvasSettings.transformed] = 1;
        const { matrix } = current;
        for (let item = 0; item < 6; ++item)
            numbers[canvasSettings.matrix + item] = matrix[item];
    }
    takeUsed() {
        const { used } = this;
        this.used = canvasSettings.count;
        return used;
    }
    pack(rule, current, strokes) {
        this.flush();
        this.describe(rule, current, strokes);
        return new Float64Array(mh.canvasShape(this.shape, this.buffer, this.takeUsed(), current.dash));
    }
    usePen(current, transformed) {
        if (this.matrix === current.matrix && this.lineWidth === current.lineWidth && this.lineCap === current.lineCap && this.lineJoin === current.lineJoin
            && this.miterLimit === current.miterLimit && this.dashOffset === current.lineDashOffset && this.transformed === transformed)
            return;
        const index = this.append(pathVerbs.pen, 12), { numbers } = this, { matrix } = current;
        numbers[index] = this.lineWidth = current.lineWidth;
        numbers[index + 1] = lineCaps[this.lineCap = current.lineCap];
        numbers[index + 2] = lineJoins[this.lineJoin = current.lineJoin];
        numbers[index + 3] = this.miterLimit = current.miterLimit;
        numbers[index + 4] = this.dashOffset = current.lineDashOffset;
        numbers[index + 5] = (this.transformed = transformed) ? 1 : 0;
        for (let item = 0; item < 6; ++item)
            numbers[index + 6 + item] = matrix[item];
        this.matrix = matrix;
    }
    paint(bitmap, clips, operation, color, opacity, shade, rule, current, strokes, transformed) {
        if (this.used + canvasPaintNumbers >= canvasNumberCapacity || (this.target !== null
            && (this.target !== bitmap || this.clips !== clips || this.shade !== shade || this.dash !== current.dash)))
            this.flush();
        if (this.target === null) {
            settleCanvas(bitmap);
            bitmap.pending = this;
            this.target = bitmap;
            this.clips = clips;
            this.dash = current.dash;
            this.shade = shade;
        }
        if (strokes)
            this.usePen(current, transformed);
        const index = strokes ? this.append(pathVerbs.stroke, 3) : this.append(pathVerbs.fill, 4), { numbers } = this;
        numbers[index] = operation;
        numbers[index + 1] = color;
        numbers[index + 2] = opacity;
        if (!strokes)
            numbers[index + 3] = rule;
        if (shade !== solidCanvasShade)
            this.flush();
    }
}
const canvasPathData = (target) => {
    const data = target?.[canvasPathKey];
    if (data === undefined)
        throw new TypeError("Illegal invocation");
    return data;
};
const canvasCornerRadius = (value) => {
    if (typeof value === "object" && value !== null)
        return { x: +(value.x ?? 0), y: +(value.y ?? 0) };
    const radius = +value;
    return { x: radius, y: radius };
};
const canvasCornerRadii = (radii) => {
    const list = typeof radii === "object" && radii !== null && typeof radii[Symbol.iterator] === "function" ? Array.from(radii) : [radii];
    if (!list.length || list.length > 4)
        throw new RangeError("Between one and four corner radii are required.");
    const [first, second = first, third = first, fourth = second] = list.map(canvasCornerRadius);
    return [first, second, third, fourth];
};
class CanvasPathMethods {
    moveTo(x, y) {
        const data = canvasPathData(this);
        x = Number(x);
        y = Number(y);
        data.path.moveTo(data.current.matrix, x, y);
    }
    lineTo(x, y) {
        const data = canvasPathData(this);
        x = Number(x);
        y = Number(y);
        data.path.lineTo(data.current.matrix, x, y);
    }
    quadraticCurveTo(cx, cy, x, y) {
        const data = canvasPathData(this), m = data.current.matrix;
        cx = Number(cx);
        cy = Number(cy);
        x = Number(x);
        y = Number(y);
        const { path } = data, index = path.append(pathVerbs.quadratic, 4);
        path.point(index, m, cx, cy);
        path.point(index + 2, m, x, y);
    }
    bezierCurveTo(c1x, c1y, c2x, c2y, x, y) {
        const data = canvasPathData(this), m = data.current.matrix;
        c1x = Number(c1x);
        c1y = Number(c1y);
        c2x = Number(c2x);
        c2y = Number(c2y);
        x = Number(x);
        y = Number(y);
        const { path } = data, index = path.append(pathVerbs.cubic, 6);
        path.point(index, m, c1x, c1y);
        path.point(index + 2, m, c2x, c2y);
        path.point(index + 4, m, x, y);
    }
    arc(x, y, radius, start, end, reverse = false) {
        const data = canvasPathData(this);
        data.path.ellipse(data.current.matrix, x, y, radius, radius, 0, start, end, reverse);
    }
    ellipse(x, y, rx, ry, rotation, start, end, reverse = false) {
        const data = canvasPathData(this);
        data.path.ellipse(data.current.matrix, x, y, rx, ry, rotation, start, end, reverse);
    }
    closePath() { canvasPathData(this).path.close(); }
    rect(x, y, width, height) {
        const data = canvasPathData(this);
        data.path.rectangle(data.current.matrix, Number(x), Number(y), Number(width), Number(height));
    }
    arcTo(x1, y1, x2, y2, radius) {
        if (arguments.length < 5)
            throw new TypeError("arcTo requires two points and a radius.");
        const { path, current: { matrix } } = canvasPathData(this);
        const values = [x1, y1, x2, y2, radius].map(Number);
        if (!values.every(Number.isFinite))
            return;
        if (values[4] < 0)
            throw domException("The arc radius must be nonnegative.", "IndexSizeError");
        path.numbers.set([...values, ...matrix], path.append(pathVerbs.tangentArc, 11));
    }
    roundRect(x, y, width, height, radii = 0) {
        if (arguments.length < 4)
            throw new TypeError("roundRect requires a rectangle.");
        const { path, current: { matrix } } = canvasPathData(this);
        [x, y, width, height] = [+x, +y, +width, +height];
        const corners = canvasCornerRadii(radii);
        if (![x, y, width, height].every(Number.isFinite) || !corners.every(corner => Number.isFinite(corner.x) && Number.isFinite(corner.y)))
            return;
        if (corners.some(corner => corner.x < 0 || corner.y < 0))
            throw new RangeError("Corner radii must be nonnegative.");
        const m = matrixProduct(matrix, [width < 0 ? -1 : 1, 0, 0, height < 0 ? -1 : 1, x, y]);
        const wide = Math.abs(width), tall = Math.abs(height), quarter = Math.PI / 2;
        const [first, second, third, fourth] = corners;
        const share = (size, radius) => radius > size ? size / radius : 1;
        const scale = Math.min(share(wide, first.x + second.x), share(tall, second.y + third.y), share(wide, third.x + fourth.x), share(tall, fourth.y + first.y));
        const turn = (centerX, centerY, corner, start) => {
            if (corner.x && corner.y)
                path.ellipse(m, centerX, centerY, corner.x * scale, corner.y * scale, 0, start, start + quarter, false);
            else
                path.lineTo(m, centerX, centerY);
        };
        const inset = ({ x, y }) => x && y ? [x * scale, y * scale] : [0, 0];
        const [firstX, firstY] = inset(first), [secondX, secondY] = inset(second), [thirdX, thirdY] = inset(third), [fourthX, fourthY] = inset(fourth);
        path.moveTo(m, firstX, 0);
        turn(wide - secondX, secondY, second, -quarter);
        turn(wide - thirdX, tall - thirdY, third, 0);
        turn(fourthX, tall - fourthY, fourth, quarter);
        turn(firstX, firstY, first, 2 * quarter);
        path.close();
        path.moveTo(m, 0, 0);
    }
}
const installCanvasPathMethods = (prototype) => {
    for (const [name, descriptor] of Object.entries(Object.getOwnPropertyDescriptors(CanvasPathMethods.prototype))) {
        if (name !== "constructor")
            Object.defineProperty(prototype, name, descriptor);
    }
};
const canvasTransform = (transform) => {
    const { a, b, c, d, e, f } = DOMMatrix.fromMatrix(transform ?? {});
    return [a, b, c, d, e, f];
};
class Path2D {
    constructor(source) {
        const path = new CanvasPath();
        this[canvasPathKey] = { path, current: { matrix: canvasIdentity() }, bitmap: undefined };
        if (source instanceof Path2D)
            path.add(canvasPathData(source).path, canvasIdentity());
        else if (source !== undefined)
            mh.canvasPathData(path.shape, `${source}`);
    }
    addPath(source, transform) {
        const { path } = canvasPathData(this);
        if (!(source instanceof Path2D))
            throw new TypeError("addPath requires a Path2D.");
        const matrix = canvasTransform(transform);
        if (matrix.every(Number.isFinite))
            path.add(canvasPathData(source).path, matrix);
    }
}
installCanvasPathMethods(Path2D.prototype);
Object.defineProperty(Path2D.prototype, Symbol.toStringTag, { configurable: true, value: "Path2D" });
const selectCanvasPath = (data, path) => {
    if (path === undefined)
        return data.path;
    data.scratch.reset();
    data.scratch.add(canvasPathData(path).path, data.current.matrix);
    return data.scratch;
};
const canvasFillRule = (rule) => {
    if (rule === undefined)
        return canvasShapeRules.nonzero;
    rule = `${rule}`;
    if (rule !== "nonzero" && rule !== "evenodd")
        throw new TypeError("Invalid canvas fill rule.");
    return canvasShapeRules[rule];
};

const joinCanvasNumbers = (first, second) => {
    const result = new Float64Array(first.length + second.length);
    result.set(first);
    result.set(second, first.length);
    return result;
};
const canvasContains = (shape, x, y) => {
    let winding = 0;
    for (let polygon = 0, offset = 2; polygon < shape[1]; ++polygon) {
        const start = offset + 1, end = start + shape[offset] * 2;
        for (let index = start, previous = end - 2; index < end; previous = index, index += 2) {
            const ax = shape[previous], ay = shape[previous + 1];
            const bx = shape[index], by = shape[index + 1];
            const dx = bx - ax, dy = by - ay, px = x - ax, py = y - ay;
            const length = Math.hypot(dx, dy);
            if (length && Math.abs(dx * py - dy * px) <= 1e-8 * length
                && x >= Math.min(ax, bx) - 1e-8 && x <= Math.max(ax, bx) + 1e-8
                && y >= Math.min(ay, by) - 1e-8 && y <= Math.max(ay, by) + 1e-8)
                return true;
            if ((ay > y) !== (by > y) && x < ax + (y - ay) * (bx - ax) / (by - ay))
                winding += by > ay ? 1 : -1;
        }
        offset = end;
    }
    return shape[0] === canvasShapeRules.evenodd ? (winding & 1) !== 0 : winding !== 0;
};

class CanvasGradient {
    constructor(key, header) {
        if (key !== canvasGradientKey)
            throw new TypeError("Illegal constructor");
        canvasGradientState.set(this, { header, stops: [], matrix: null, shade: null });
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
        gradient.matrix = null;
    }
}

class CanvasPattern {
    constructor(key, source, repeatsX, repeatsY) {
        if (key !== canvasPatternKey)
            throw new TypeError("Illegal constructor");
        canvasPatternState.set(this, { source, repeatsX, repeatsY, transform: canvasIdentity(), matrix: null, smooth: true, shade: null });
    }
    setTransform(transform) {
        const pattern = canvasPatternState.get(this);
        if (!pattern)
            throw new TypeError("Illegal invocation");
        const values = canvasTransform(transform);
        if (!values.every(Number.isFinite))
            return;
        pattern.transform = values;
        pattern.matrix = null;
    }
}
Object.defineProperty(CanvasPattern.prototype, Symbol.toStringTag, { configurable: true, value: "CanvasPattern" });

const changeCanvasShadow = (current, name, value) => {
    if (current.shadow[name] === value)
        return;
    const { color, blur, x, y } = { ...current.shadow, [name]: value };
    const numbers = (color & 255) !== 0 && (blur !== 0 || x !== 0 || y !== 0) ? new Float64Array([color, blur, x, y]).buffer : null;
    current.shadow = { color, blur, x, y, numbers, solid: numbers === null ? solidCanvasShade : { ...solidCanvasShade, shadow: numbers } };
};
const shadeWithShadow = (shade, { numbers }) => shade && numbers !== null ? { ...shade, shadow: numbers } : shade;
const invertCanvasMatrix = (m) => {
    const determinant = m[0] * m[3] - m[1] * m[2];
    if (!determinant || !Number.isFinite(determinant))
        return null;
    return [m[3] / determinant, -m[1] / determinant, -m[2] / determinant, m[0] / determinant,
        (m[2] * m[5] - m[3] * m[4]) / determinant, (m[1] * m[4] - m[0] * m[5]) / determinant];
};
const sameCanvasMatrix = (first, second) => first === second || (first !== null && first.every((value, index) => value === second[index]));
const linearGradientHeader = (x0, y0, x1, y1) => (m) => {
    const x = x1 - x0, y = y1 - y0, scale = (x * x + y * y) * (m[0] * m[3] - m[1] * m[2]);
    const axis = [0, (x * m[3] - y * m[1]) / scale, (y * m[0] - x * m[2]) / scale, ...canvasPoint(m, x0, y0)];
    return axis.every(Number.isFinite) ? axis : null;
};
const radialGradientHeader = (x0, y0, r0, x1, y1, r1) => (m) => {
    const inverse = x0 === x1 && y0 === y1 && r0 === r1 ? null : invertCanvasMatrix(m);
    return inverse && [1, ...inverse, x0, y0, r0, x1 - x0, y1 - y0, r1 - r0];
};
const conicGradientHeader = (angle, x, y) => (m) => {
    const inverse = invertCanvasMatrix(m);
    return inverse && [2, ...inverse, x, y, angle / (2 * Math.PI) % 1];
};
const shadeCanvasGradient = (gradient, { matrix }) => {
    if (!sameCanvasMatrix(gradient.matrix, matrix)) {
        const header = gradient.stops.length ? gradient.header(matrix) : null;
        gradient.matrix = matrix;
        gradient.shade = header && { gradient: new Float64Array(header.concat(...gradient.stops)).buffer, pattern: null, pixels: null, shadow: null };
    }
    return gradient.shade;
};
const shadeCanvasPattern = (pattern, bitmap, { matrix, smooth }) => {
    const { source } = pattern;
    if (!source.clean)
        bitmap.clean = false;
    if (!sameCanvasMatrix(pattern.matrix, matrix) || pattern.smooth !== smooth) {
        const inverse = source.bytes?.length ? invertCanvasMatrix(matrixProduct(matrix, pattern.transform)) : null;
        pattern.matrix = matrix;
        pattern.smooth = smooth;
        pattern.shade = inverse && { gradient: null, pixels: source.bytes.buffer, shadow: null,
            pattern: new Float64Array([...inverse, source.width, source.height, pattern.repeatsX, pattern.repeatsY, smooth]).buffer };
    }
    return pattern.shade;
};
const canvasShade = (bitmap, style, current) => {
    if (typeof style === "number")
        return current.shadow.solid;
    const gradient = canvasGradientState.get(style);
    return shadeWithShadow(gradient ? shadeCanvasGradient(gradient, current) : shadeCanvasPattern(canvasPatternState.get(style), bitmap, current), current.shadow);
};
const paintEmptyCanvasShape = (data) => {
    const { bitmap, current, scratch } = data, m = current.matrix, operation = canvasOperations[current.operation];
    if (bitmap.queue === null || operation < canvasOperations.copy || operation > canvasOperations["destination-atop"] || !(m[0] * m[3] - m[1] * m[2]))
        return;
    scratch.reset();
    scratch.rectangle(canvasIdentity(), -2, -2, 1, 1);
    scratch.paint(bitmap, current.clips, operation, 255, 1, solidCanvasShade, canvasShapeRules.nonzero, current, false, false);
    publishCanvas(data.canvas);
};
const paintCanvasPath = (data, path, rule, color, strokes = false, transformed = true, clear = false) => {
    const { bitmap } = data;
    if (bitmap.queue === null)
        return;
    const current = data.current;
    const solid = typeof color === "number";
    if (!clear && !(solid ? (color & 255) * current.alpha : current.alpha) && !erasesWithoutColor(canvasOperations[current.operation]))
        return;
    const shade = clear ? solidCanvasShade : canvasShade(bitmap, color, current);
    if (!shade) {
        paintEmptyCanvasShape(data);
        return;
    }
    const operation = clear ? canvasErasing : canvasOperations[current.operation];
    path.paint(bitmap, current.clips, operation, clear || !solid ? 0 : color, current.alpha, shade, rule, current, strokes, transformed);
    if (!bitmap.publishes) {
        bitmap.publishes = true;
        publishCanvas(data.canvas);
    }
};
const canvasRectangle = (context, x, y, width, height, clear) => {
    const data = canvasContext(context);
    x = Number(x);
    y = Number(y);
    width = Number(width);
    height = Number(height);
    if (!Number.isFinite(x) || !Number.isFinite(y) || !Number.isFinite(width) || !Number.isFinite(height))
        return;
    if (!width || !height) {
        if (!clear)
            paintEmptyCanvasShape(data);
        return;
    }
    const current = data.current, m = current.matrix;
    const rule = clear && m[1] === 0 && m[2] === 0 ? canvasShapeRules.rectangle : canvasShapeRules.nonzero;
    data.scratch.reset();
    data.scratch.rectangle(m, x, y, width, height);
    paintCanvasPath(data, data.scratch, rule, current.fill, false, true, clear);
};
const canvasColors = new Map();
const readCanvasStyle = (data, value) => {
    if (typeof value === "object" && (canvasGradientState.has(value) || canvasPatternState.has(value)))
        return value;
    const text = typeof value === "string" ? value : `${value}`;
    let color = canvasColors.get(text);
    if (color !== undefined)
        return color;
    if (/currentcolor/i.test(text))
        return mh.canvasColor(text, data.canvas.isConnected ? mh.canvasColor(getComputedStyle(data.canvas).color) ?? 255 : 255);
    color = mh.canvasColor(text, 255);
    if (canvasColors.size >= 256)
        canvasColors.clear();
    canvasColors.set(text, color);
    return color;
};
const canvasInt = (value) => {
    value = Number(value);
    if (!Number.isFinite(value) || value < -2147483648 || value > 2147483647)
        throw new TypeError("Invalid canvas coordinate.");
    return Math.trunc(value);
};
const encodeCanvas = (canvas, requestedType, quality) => {
    const bitmap = canvasSource(canvas);
    if (!bitmap.clean)
        throw domException("Canvas bitmap is not origin-clean.", "SecurityError");
    const jpeg = requestedType === "image/jpeg";
    const compression = typeof quality === "number" && quality >= 0 && quality <= 1 ? Math.round(100 * quality) : 92;
    const buffer = bitmap.bytes.length ? mh.encodeCanvas(bitmap.width, bitmap.height, bitmap.bytes.buffer, jpeg, compression) : null;
    return [buffer, jpeg ? "image/jpeg" : "image/png"];
};

const unpackCanvasSource = (response) => {
    const [id, width, height, clean, buffer, columns, rows] = response;
    const bytes = buffer ? new Uint8ClampedArray(buffer) : null;
    return { id, width, height, clean, bytes, columns, rows };
};
const canvasSource = (image) => {
    if (imageBitmapState.has(image)) {
        const bitmap = imageBitmapState.get(image);
        if (!bitmap)
            throw domException("ImageBitmap is closed.", "InvalidStateError");
        return bitmap;
    }
    if (image instanceof htmlClasses.HTMLCanvasElement) {
        const graphics = graphicsContexts.get(image);
        if (graphics)
            return graphicsLibrary.capture(graphics);
        const bitmap = canvasBuffers.get(image);
        return bitmap ? finishCanvas(bitmap) : blankCanvasBitmap(image);
    }
    if (!(image instanceof htmlClasses.HTMLImageElement) && !(image instanceof htmlClasses.HTMLVideoElement)) {
        const realm = mh.foreignRealm(image);
        if (realm)
            return realm.canvasSource(image);
        throw new TypeError("Unsupported canvas image source.");
    }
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
    const { columns = source.width, rows = source.height } = source;
    bitmapDimensions(columns, rows);
    let [x, y, sw, sh] = rectangle || [0, 0, source.width, source.height];
    if (sw < 0) { x += sw; sw = -sw; }
    if (sh < 0) { y += sh; sh = -sh; }
    const width = options.width ?? (options.height === undefined ? sw : Math.ceil(sw * options.height / sh));
    const height = options.height ?? (options.width === undefined ? sh : Math.ceil(sh * options.width / sw));
    const across = columns / source.width, down = rows / source.height;
    const resized = width !== sw || height !== sh;
    x = Math.round(x * across);
    y = Math.round(y * down);
    sw = Math.max(1, Math.round(sw * across));
    sh = Math.max(1, Math.round(sh * down));
    bitmapDimensions(sw, sh);
    if (resized)
        bitmapDimensions(width, height);
    if (!source.bytes)
        return { width, height, clean: source.clean, bytes: null };
    const cropped = new Uint8ClampedArray(sw * sh * 4);
    const left = Math.max(x, 0), right = Math.min(x + sw, columns);
    if (left < right) {
        for (let row = Math.max(y, 0); row < Math.min(y + sh, rows); ++row) {
            const offset = (row * columns + left) * 4;
            const targetRow = options.flip && !resized ? sh - 1 - (row - y) : row - y;
            cropped.set(source.bytes.subarray(offset, offset + (right - left) * 4), (targetRow * sw + left - x) * 4);
        }
    }
    if (!resized)
        return { width, height, clean: source.clean, bytes: cropped, columns: sw, rows: sh };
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
    const alpha = bitmapOption(input, "premultiplyAlpha", "default", ["default", "none", "premultiply"]);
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
        const response = mh.canvasDecode(blobBuffer(image), orientation === "none");
        source = response && unpackCanvasSource(response);
    } else if (orientation === "none" && image instanceof htmlClasses.HTMLImageElement) {
        const response = mh.canvasSource(image, 0, true);
        source = response && unpackCanvasSource(response);
    } else {
        source = canvasSource(image);
    }
    const bitmap = new ImageBitmap(imageBitmapKey, { ...formatImageBitmap(source, rectangle, options), bitmapAlpha: alpha === "none" ? 1 : 2 });
    await new Promise(resolve => setTimeout(resolve, 0));
    return bitmap;
}

const absoluteCanvasFonts = new Map();
const maximumAbsoluteCanvasFonts = 64;
const resolveCanvasFont = (canvas, value) => {
    const font = mh.canvasText(canvas, value, "", false, false);
    if (font !== null && /^(?:(?:normal|bold|italic|\d{3}) +)*\d+(?:\.\d+)?px /i.test(value)) {
        if (absoluteCanvasFonts.size >= maximumAbsoluteCanvasFonts)
            absoluteCanvasFonts.clear();
        absoluteCanvasFonts.set(value, font);
    }
    return font;
};
const textMetricsKey = Symbol();
class TextMetrics {
    #values;
    constructor(key, values) {
        if (key !== textMetricsKey)
            throw new TypeError("Illegal constructor");
        this.#values = values;
    }
    get width() { return this.#values.width || 0; }
    get actualBoundingBoxLeft() { return this.#values.actualBoundingBoxLeft || 0; }
    get actualBoundingBoxRight() { return this.#values.actualBoundingBoxRight || 0; }
    get fontBoundingBoxAscent() { return this.#values.fontBoundingBoxAscent || 0; }
    get fontBoundingBoxDescent() { return this.#values.fontBoundingBoxDescent || 0; }
    get actualBoundingBoxAscent() { return this.#values.actualBoundingBoxAscent || 0; }
    get actualBoundingBoxDescent() { return this.#values.actualBoundingBoxDescent || 0; }
    get emHeightAscent() { return this.#values.emHeightAscent || 0; }
    get emHeightDescent() { return this.#values.emHeightDescent || 0; }
    get hangingBaseline() { return this.#values.hangingBaseline || 0; }
    get alphabeticBaseline() { return this.#values.alphabeticBaseline || 0; }
    get ideographicBaseline() { return this.#values.ideographicBaseline || 0; }
}
const canvasTextMetrics = { width: 0, left: 1, right: 2, top: 3, bottom: 4, ascent: 5, descent: 6, rtl: 7, maskLeft: 8, maskTop: 9, maskWidth: 10, maskHeight: 11, mask: 12 };
const emptyCanvasText = [0, 0, 0, 0, 0, 0, 0, 0];
const canvasTextAnchor = ({ textAlign }, width, rtl) => {
    if (textAlign === "center")
        return width / 2;
    return textAlign === "right" || (textAlign === "start" && rtl) || (textAlign === "end" && !rtl) ? width : 0;
};
const canvasTextBaseline = ({ textBaseline }, ascent, descent) => {
    if (textBaseline === "top")
        return ascent;
    if (textBaseline === "hanging")
        return ascent * 0.8;
    if (textBaseline === "middle")
        return (ascent - descent) / 2;
    return textBaseline === "bottom" || textBaseline === "ideographic" ? -descent : 0;
};
const canvasTextDirections = { __proto__: null, ltr: 0, rtl: 1, inherit: 2 };
const canvasTexts = { generation: 0, count: 0, bytes: 0, fonts: [new Map(), new Map()] };
const canvasTextLimits = { count: 512, bytes: 256 << 10, length: 64, mask: 16 << 10 };
const clearCanvasTexts = generation => {
    canvasTexts.fonts[0].clear();
    canvasTexts.fonts[1].clear();
    canvasTexts.generation = generation;
    canvasTexts.count = canvasTexts.bytes = 0;
};
const canvasTextShape = (data, value, draw, strokeWidth = 0) => {
    value = `${value}`;
    const { canvas, current } = data, { font } = current;
    const state = mh.canvasTextState(canvas, canvasTextDirections[current.direction]);
    const generation = state >>> 1, rtl = state & 1;
    if (strokeWidth > 0 || value.length > canvasTextLimits.length)
        return mh.canvasText(canvas, font, value, rtl, draw, strokeWidth);
    if (generation !== canvasTexts.generation)
        clearCanvasTexts(generation);
    const known = canvasTexts.fonts[rtl].get(font)?.get(value);
    if (known !== undefined && (known.drawn || !draw))
        return known.shape;
    const shape = mh.canvasText(canvas, font, value, rtl, draw, 0);
    const bytes = shape ? shape[canvasTextMetrics.maskWidth] * shape[canvasTextMetrics.maskHeight] : 0;
    if (!shape || bytes > canvasTextLimits.mask)
        return shape;
    if (canvasTexts.count >= canvasTextLimits.count || canvasTexts.bytes + bytes > canvasTextLimits.bytes)
        clearCanvasTexts(generation);
    let texts = canvasTexts.fonts[rtl].get(font);
    if (texts === undefined)
        canvasTexts.fonts[rtl].set(font, texts = new Map());
    texts.set(value, { shape, drawn: draw });
    ++canvasTexts.count;
    canvasTexts.bytes += bytes;
    return shape;
};
const paintCanvasText = (data, shape, x, y, maxWidth, color) => {
    const bitmap = canvasBuffers.get(data.canvas);
    if (!shape || !bitmap.bytes.length)
        return;
    const source = shape[canvasTextMetrics.mask];
    if (!source) {
        paintEmptyCanvasShape(data);
        return;
    }
    const width = shape[canvasTextMetrics.width], maskWidth = shape[canvasTextMetrics.maskWidth], maskHeight = shape[canvasTextMetrics.maskHeight];
    const current = data.current;
    const scale = width > maxWidth ? maxWidth / width : 1;
    const anchor = canvasTextAnchor(current, width, shape[canvasTextMetrics.rtl]);
    const baseline = canvasTextBaseline(current, shape[canvasTextMetrics.ascent], shape[canvasTextMetrics.descent]);
    const m = current.matrix;
    const determinant = m[0] * m[3] - m[1] * m[2];
    if (!determinant || !Number.isFinite(determinant))
        return;
    const shade = canvasShade(bitmap, color, current);
    if (!shade) {
        paintEmptyCanvasShape(data);
        return;
    }
    settleCanvas(bitmap);
    const placement = new Float64Array(14);
    for (let index = 0; index < 6; ++index)
        placement[index] = m[index];
    placement[8] = maskWidth;
    placement[9] = maskHeight;
    placement[10] = x + (shape[canvasTextMetrics.maskLeft] - anchor) * scale;
    placement[11] = y + baseline + shape[canvasTextMetrics.maskTop];
    placement[12] = maskWidth * scale;
    placement[13] = maskHeight;
    queueCanvasPaint(bitmap, mh.canvasMask(bitmap.queue, canvasOperations[current.operation], typeof color === "number" ? color : 0, current.alpha, current.clips,
        shade.gradient, placement.buffer, source, maskWidth, maskHeight, shade.pattern, shade.pixels, shade.shadow));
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
        this[canvasPathKey] = { canvas, alpha, bitmap: attachCanvasBuffer(canvas, alpha), current: canvasDefaults(), stack: [], path: new CanvasPath(), scratch: new CanvasPath() };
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
        if (Object.hasOwn(canvasOperations, value))
            data.current.operation = value;
    }
    get imageSmoothingEnabled() { return canvasContext(this).current.smooth; }
    set imageSmoothingEnabled(value) { canvasContext(this).current.smooth = !!value; }
    get shadowColor() { return canvasFormatColor(canvasContext(this).current.shadow.color); }
    set shadowColor(value) {
        const data = canvasContext(this);
        const color = readCanvasStyle(data, `${value}`);
        if (color !== null)
            changeCanvasShadow(data.current, "color", color);
    }
    get shadowBlur() { return canvasContext(this).current.shadow.blur; }
    set shadowBlur(value) {
        const data = canvasContext(this);
        value = Number(value);
        if (Number.isFinite(value) && value >= 0)
            changeCanvasShadow(data.current, "blur", value);
    }
    get shadowOffsetX() { return canvasContext(this).current.shadow.x; }
    set shadowOffsetX(value) {
        const data = canvasContext(this);
        value = Number(value);
        if (Number.isFinite(value))
            changeCanvasShadow(data.current, "x", value);
    }
    get shadowOffsetY() { return canvasContext(this).current.shadow.y; }
    set shadowOffsetY(value) {
        const data = canvasContext(this);
        value = Number(value);
        if (Number.isFinite(value))
            changeCanvasShadow(data.current, "y", value);
    }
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
        value = `${value}`;
        const font = absoluteCanvasFonts.get(value) ?? resolveCanvasFont(data.canvas, value);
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
        const shape = canvasTextShape(data, value, false) || emptyCanvasText;
        const width = shape[canvasTextMetrics.width], ascent = shape[canvasTextMetrics.ascent], descent = shape[canvasTextMetrics.descent];
        const x = canvasTextAnchor(data.current, width, shape[canvasTextMetrics.rtl]), baseline = canvasTextBaseline(data.current, ascent, descent);
        return new TextMetrics(textMetricsKey, {
            width, actualBoundingBoxLeft: x - shape[canvasTextMetrics.left], actualBoundingBoxRight: shape[canvasTextMetrics.right] - x,
            actualBoundingBoxAscent: -shape[canvasTextMetrics.top] - baseline, actualBoundingBoxDescent: shape[canvasTextMetrics.bottom] + baseline,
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
    fillRect(x, y, width, height) { canvasRectangle(this, x, y, width, height, false); }
    strokeRect(x, y, width, height) {
        const data = canvasContext(this);
        const values = [x, y, width, height].map(Number);
        if (!values.every(Number.isFinite) || (!values[2] && !values[3]))
            return;
        const [left, top, wide, tall] = values, path = data.scratch;
        path.reset();
        if (wide && tall)
            path.rectangle(canvasIdentity(), left, top, wide, tall);
        else {
            path.moveTo(canvasIdentity(), left, top);
            path.lineTo(canvasIdentity(), left + wide, top + tall);
        }
        paintCanvasPath(data, path, canvasShapeRules.nonzero, data.current.stroke, true, false);
    }
    clearRect(x, y, width, height) { canvasRectangle(this, x, y, width, height, true); }
    createLinearGradient(x0, y0, x1, y1) {
        canvasContext(this);
        const coords = [x0, y0, x1, y1].map(Number);
        if (!coords.every(Number.isFinite))
            throw new TypeError("The provided double value is non-finite.");
        return new CanvasGradient(canvasGradientKey, linearGradientHeader(...coords));
    }
    createRadialGradient(x0, y0, r0, x1, y1, r1) {
        canvasContext(this);
        const values = [x0, y0, r0, x1, y1, r1].map(Number);
        if (!values.every(Number.isFinite))
            throw new TypeError("The provided double value is non-finite.");
        if (values[2] < 0 || values[5] < 0)
            throw domException(`The ${values[2] < 0 ? "r0" : "r1"} provided is less than 0.`, "IndexSizeError");
        return new CanvasGradient(canvasGradientKey, radialGradientHeader(...values));
    }
    createConicGradient(angle, x, y) {
        canvasContext(this);
        const values = [angle, x, y].map(Number);
        if (!values.every(Number.isFinite))
            throw new TypeError("The provided double value is non-finite.");
        return new CanvasGradient(canvasGradientKey, conicGradientHeader(...values));
    }
    createPattern(image, repetition) {
        if (arguments.length < 2)
            throw new TypeError("createPattern requires an image and a repetition.");
        canvasContext(this);
        const source = canvasSource(image);
        const repeat = repetition === null || `${repetition}` === "" ? "repeat" : `${repetition}`;
        if (!["repeat", "repeat-x", "repeat-y", "no-repeat"].includes(repeat))
            throw domException("Invalid pattern repetition.", "SyntaxError");
        if (!source) {
            if (image.complete && image.getAttribute("src"))
                throw domException("The image is broken.", "InvalidStateError");
            return null;
        }
        if (image instanceof htmlClasses.HTMLImageElement && (!image.naturalWidth || !image.naturalHeight))
            return null;
        if (!source.width || !source.height)
            throw domException("The canvas has no pixels.", "InvalidStateError");
        const { width, height, clean, columns = width, rows = height } = source;
        const bytes = image instanceof htmlClasses.HTMLCanvasElement ? source.bytes.slice() : source.bytes;
        return new CanvasPattern(canvasPatternKey, { width: columns, height: rows, clean, bytes }, repeat === "repeat" || repeat === "repeat-x", repeat === "repeat" || repeat === "repeat-y");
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
            source = { width: source.width, height: source.height, bytes: source.bytes.slice() };
        const { columns = source.width, rows = source.height } = source;
        const across = columns / source.width, down = rows / source.height;
        const placement = new Float64Array([...m, sx * across, sy * down, sw * across, sh * down, dx, dy, dw, dh]);
        settleCanvas(bitmap);
        const full = mh.canvasImage(bitmap.queue, canvasOperations[current.operation], 0, current.alpha, current.clips, null,
            placement.buffer, source.bytes.buffer, columns, rows, current.smooth, current.shadow.numbers);
        queueCanvasPaint(bitmap, full || source.queue !== undefined);
        publishCanvas(data.canvas);
    }
    beginPath() { canvasContext(this).path.reset(); }
    fill(path = undefined, rule = undefined) {
        const data = canvasContext(this);
        if (!(path instanceof Path2D)) {
            rule = path;
            path = undefined;
        }
        paintCanvasPath(data, selectCanvasPath(data, path), canvasFillRule(rule), data.current.fill);
    }
    stroke(path) {
        const data = canvasContext(this);
        paintCanvasPath(data, selectCanvasPath(data, path), canvasShapeRules.nonzero, data.current.stroke, true);
    }
    clip(...args) {
        const data = canvasContext(this);
        const path = args[0] instanceof Path2D ? args.shift() : undefined;
        const rule = canvasFillRule(args[0]);
        const shape = selectCanvasPath(data, path).pack(rule, data.current, false);
        const { clips } = data.current;
        data.current.clips = (clips ? joinCanvasNumbers(new Float64Array(clips), shape) : shape).buffer;
    }
    isPointInPath(...args) {
        const data = canvasContext(this);
        const path = args[0] instanceof Path2D ? args.shift() : undefined;
        if (args.length < 2)
            throw new TypeError("isPointInPath requires coordinates.");
        const x = Number(args[0]), y = Number(args[1]), rule = canvasFillRule(args[2]);
        return Number.isFinite(x) && Number.isFinite(y) && canvasContains(selectCanvasPath(data, path).pack(rule, data.current, false), x, y);
    }
    isPointInStroke(...args) {
        const data = canvasContext(this);
        const path = args[0] instanceof Path2D ? args.shift() : undefined;
        if (args.length < 2)
            throw new TypeError("isPointInStroke requires coordinates.");
        const x = Number(args[0]), y = Number(args[1]);
        return Number.isFinite(x) && Number.isFinite(y) &&
            canvasContains(selectCanvasPath(data, path).pack(canvasShapeRules.nonzero, data.current, true), x, y);
    }
    createImageData(width, height) {
        const data = imageDataState.get(width);
        return data ? new ImageData(data.width, data.height) : new ImageData(Math.abs(canvasInt(width)), Math.abs(canvasInt(height)));
    }
    getImageData(x, y, width, height) {
        const bitmap = finishCanvas(canvasBuffers.get(canvasContext(this).canvas));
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
        finishCanvas(bitmap, canvasAccess.write);
        for (let row = top; row < bottom; ++row) {
            const start = (row * source.width + left) * 4;
            const target = ((row + y) * bitmap.width + left + x) * 4;
            const size = (right - left) * 4;
            bitmap.bytes.set(source.data.subarray(start, start + size), target);
        }
        if (!bitmap.alpha) {
            const { scratch, current } = canvasContext(this);
            scratch.reset();
            scratch.rectangle(canvasIdentity(), left + x, top + y, right - left, bottom - top);
            scratch.paint(bitmap, null, canvasOpaque, 0, 1, solidCanvasShade, canvasShapeRules.rectangle, current, false, false);
        }
        publishCanvas(canvas);
    }
}
installCanvasPathMethods(CanvasRenderingContext2D.prototype);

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
        const kind = `${contextId}`;
        if (graphicsAvailable && (kind === "webgl" || kind === "experimental-webgl") && !canvasContexts.has(this)) {
            let graphics = graphicsContexts.get(this) ?? null;
            if (!graphics) {
                graphics = loadGraphics().create(this, options);
                if (graphics)
                    graphicsContexts.set(this, graphics);
            }
            return graphics;
        }
        if (kind !== "2d" || graphicsContexts.has(this))
            return null;
        let context = canvasContexts.get(this);
        if (!context) {
            const alpha = options?.alpha === undefined || !!options.alpha;
            context = new CanvasRenderingContext2D(canvasContextKey, this, alpha);
            canvasContexts.set(this, context);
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
