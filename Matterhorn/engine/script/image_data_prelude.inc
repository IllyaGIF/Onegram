R"js(
const imageDataState = sharedState(mh.imageDataKey);
const nativeCanvasPixelLimit = 2 << 20;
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
Object.defineProperty(ImageData.prototype, Symbol.toStringTag, { configurable: true, value: "ImageData" });
)js"
