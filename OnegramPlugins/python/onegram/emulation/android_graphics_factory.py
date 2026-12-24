import struct

import _onegram_graphics as native

from onegram import jcollections, jvm
from onegram.emulation import java_io, java_lang
from onegram.native import native_image
from onegram.emulation.android_graphics_bitmap import Bitmap, Config
from onegram.jvm import JavaObject, java_class

_TAG = 'BitmapFactory'


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _log_error(message):
    from onegram.emulation.android_util import Log
    Log.e(_TAG, message)


@java_class('android.graphics.BitmapFactory$Options')
class Options(JavaObject):
    def __init__(self):
        self.inBitmap = None
        self.inMutable = False
        self.inJustDecodeBounds = False
        self.inSampleSize = 0
        self.inPreferredConfig = Config.ARGB_8888
        self.inPreferredColorSpace = None
        self.inPremultiplied = True
        self.inDither = False
        self.inDensity = 0
        self.inTargetDensity = 0
        self.inScreenDensity = 0
        self.inScaled = True
        self.inPurgeable = False
        self.inInputShareable = False
        self.inPreferQualityOverSpeed = False
        self.outWidth = 0
        self.outHeight = 0
        self.outMimeType = None
        self.outConfig = None
        self.outColorSpace = None
        self.inTempStorage = None
        self.mCancel = False

    def requestCancelDecode(self):
        self.mCancel = True


def _validate(options):
    if options is None:
        return
    if options.inBitmap is not None:
        if options.inBitmap.getConfig() is Config.HARDWARE:
            raise _exc('java.lang.IllegalArgumentException', 'Bitmaps with Config.HARDWARE are always immutable')
        if options.inBitmap.isRecycled():
            raise _exc('java.lang.IllegalArgumentException', 'Cannot reuse a recycled Bitmap')
    if options.inMutable and options.inPreferredConfig is Config.HARDWARE:
        raise _exc('java.lang.IllegalArgumentException', 'Bitmaps with Config.HARDWARE are always immutable')


def _sample_size(options):
    requested = options.inSampleSize if options is not None else 0
    size = 1
    while size * 2 <= requested:
        size *= 2
    return size


def _sampled_dimension(dimension, sample, mime):
    if sample <= 1:
        return dimension
    if mime == 'image/jpeg':
        return (dimension + sample - 1) // sample
    return 1 if dimension < sample else dimension // sample


def _density_scale(options):
    if options is None or not options.inScaled:
        return None
    density, target, screen = options.inDensity, options.inTargetDensity, options.inScreenDensity
    if density != 0 and target != 0 and density != screen and density != target:
        return target / float(density)
    return None


def _scaled(value, scale):
    return int(value * scale + 0.5)


def _set_failure(options):
    if options is not None:
        options.outWidth = -1
        options.outHeight = -1
        options.outMimeType = None
        options.outConfig = None
        options.outColorSpace = None


def _ninepatch(data, padding):
    chunk = native_image.png_chunk(data, b'npTc')
    if chunk is None or len(chunk) < 32:
        if padding is not None:
            padding.set(-1, -1, -1, -1)
        return None
    x_divs, y_divs, colors = chunk[1], chunk[2], chunk[3]
    left, right, top, bottom = struct.unpack('>iiii', chunk[12:28])
    if padding is not None:
        padding.set(left, top, right, bottom)
    header = bytearray(32)
    header[0] = 0
    header[1], header[2], header[3] = x_divs, y_divs, colors
    header[12:28] = struct.pack('<iiii', left, right, top, bottom)
    body = bytearray()
    for index in range(x_divs + y_divs):
        body += struct.pack('<i', struct.unpack('>i', chunk[32 + index * 4:36 + index * 4])[0])
    color_start = 32 + (x_divs + y_divs) * 4
    for index in range(colors):
        body += struct.pack('<I', struct.unpack('>I', chunk[color_start + index * 4:color_start + 4 + index * 4])[0])
    x_offset = 32
    y_offset = x_offset + x_divs * 4
    color_offset = y_offset + y_divs * 4
    header[4:12] = struct.pack('<ii', x_offset, y_offset)
    header[28:32] = struct.pack('<I', color_offset)
    return jvm.array_type('byte')(bytes(header + body))


def _decode(data, padding, options):
    _validate(options)
    if options is not None and options.mCancel:
        return None
    probed = native_image.probe(data)
    if probed is None:
        _set_failure(options)
        return None
    width, height, mime = probed
    sample = _sample_size(options)
    sampled_width = _sampled_dimension(width, sample, mime)
    sampled_height = _sampled_dimension(height, sample, mime)
    scale = _density_scale(options)
    final_width = _scaled(sampled_width, scale) if scale else sampled_width
    final_height = _scaled(sampled_height, scale) if scale else sampled_height
    preferred = options.inPreferredConfig if options is not None and options.inPreferredConfig is not None else Config.ARGB_8888
    if options is not None:
        options.outWidth = final_width
        options.outHeight = final_height
        options.outMimeType = mime
        if options.inJustDecodeBounds:
            options.outConfig = preferred if preferred is not Config.ARGB_4444 else Config.ARGB_8888
            from onegram.emulation.android_graphics_colorspace import bitmap_color_space
            options.outColorSpace = bitmap_color_space(options.outConfig)
            return None
    decoded = native_image.decode(data)
    if decoded is None:
        _set_failure(options)
        return None
    _width, _height, pixels, has_alpha, _mime = decoded
    config = _output_config(preferred, has_alpha, mime)
    source = Bitmap(width, height, Config.ARGB_8888, True, -1, pixels)
    source.setHasAlpha(has_alpha)
    if sample > 1:
        source = _subsample(source, sample, sampled_width, sampled_height, mime)
    if scale:
        source = _rescale(source, final_width, final_height)
    if config is not Config.ARGB_8888:
        result = source.copy(config, True)
    else:
        result = source
    result.setHasAlpha(has_alpha)
    chunk = _ninepatch(data, padding) if mime == 'image/png' else None
    if mime != 'image/png' and padding is not None:
        padding.set(-1, -1, -1, -1)
    if chunk is not None:
        result.set_ninepatch_chunk(chunk)
    if options is not None and not options.inPremultiplied:
        result.setPremultiplied(False)
    mutable = options is not None and options.inMutable
    if options is not None and options.inBitmap is not None:
        result = _reuse(options.inBitmap, result)
    elif config is Config.HARDWARE:
        result = result.copy(Config.HARDWARE, False)
    else:
        if not mutable:
            result.setImmutable()
    if scale:
        result.setDensity(options.inTargetDensity)
    elif options is not None and options.inDensity:
        result.setDensity(options.inDensity)
    if options is not None:
        options.outConfig = result.getConfig()
        from onegram.emulation.android_graphics_colorspace import bitmap_color_space
        options.outColorSpace = bitmap_color_space(options.outConfig)
    return result


def _output_config(preferred, has_alpha, mime):
    if preferred is Config.RGB_565:
        return Config.RGB_565 if not has_alpha else Config.ARGB_8888
    if preferred is Config.ALPHA_8:
        return Config.ARGB_8888
    if preferred is Config.ARGB_4444:
        return Config.ARGB_8888
    return preferred


def _subsample(source, sample, width, height, mime):
    result = Bitmap(width, height, Config.ARGB_8888, True, -1)
    result.setHasAlpha(source.hasAlpha())
    pixels = source.pixel_buffer()
    row = source.getRowBytes()
    target = result.pixel_buffer()
    if mime == 'image/jpeg':
        for y in range(height):
            for x in range(width):
                totals = [0, 0, 0, 0]
                count = 0
                for dy in range(sample):
                    sy = y * sample + dy
                    if sy >= source.getHeight():
                        break
                    for dx in range(sample):
                        sx = x * sample + dx
                        if sx >= source.getWidth():
                            break
                        offset = sy * row + sx * 4
                        for channel in range(4):
                            totals[channel] += pixels[offset + channel]
                        count += 1
                offset = (y * width + x) * 4
                target[offset:offset + 4] = bytes((total + count // 2) // count for total in totals)
        return result
    start = sample // 2
    for y in range(height):
        sy = min(source.getHeight() - 1, start + y * sample)
        line = pixels[sy * row:(sy + 1) * row]
        picked = bytearray(width * 4)
        for channel in range(4):
            picked[channel::4] = line[start * 4 + channel::sample * 4][:width]
        target[y * width * 4:(y + 1) * width * 4] = picked
    return result


def _rescale(source, width, height):
    from onegram.emulation.android_graphics_canvas import Canvas
    from onegram.emulation.android_graphics_paint import Paint
    from onegram.emulation.android_graphics_rect import RectF
    result = Bitmap(width, height, Config.ARGB_8888, True, -1)
    result.setHasAlpha(source.hasAlpha())
    paint = Paint(Paint.FILTER_BITMAP_FLAG)
    canvas = Canvas(result)
    canvas.drawBitmap(source, None, RectF(0.0, 0.0, float(width), float(height)), paint)
    canvas.setBitmap(None)
    return result


def _reuse(target, decoded):
    if not target.isMutable():
        raise _exc('java.lang.IllegalArgumentException', 'Problem decoding into existing bitmap')
    needed = decoded.getRowBytes() * decoded.getHeight()
    if needed > target.getAllocationByteCount():
        raise _exc('java.lang.IllegalArgumentException', 'Problem decoding into existing bitmap')
    target.reconfigure(decoded.getWidth(), decoded.getHeight(), decoded.getConfig())
    native.convert(decoded.pixel_buffer(), decoded.getRowBytes(), decoded.pixel_format(), target.pixel_buffer(), target.getRowBytes(),
                   target.pixel_format(), decoded.getWidth(), decoded.getHeight())
    target.setHasAlpha(decoded.hasAlpha())
    target.mark_modified()
    return target


@java_class('android.graphics.BitmapFactory')
class BitmapFactory(JavaObject):
    Options = Options

    @staticmethod
    def decodeFile(path, options=None):
        _validate(options)
        stream = None
        try:
            stream = java_io.FileInputStream(path)
            return BitmapFactory.decodeStream(stream, None, options)
        except java_lang.Exception as error:
            _log_error('Unable to decode stream: ' + error.toString())
            return None
        finally:
            if stream is not None:
                try:
                    stream.close()
                except java_io.IOException:
                    pass

    @staticmethod
    def decodeByteArray(data, offset, length, options=None):
        offset, length = int(offset), int(length)
        if (offset | length) < 0 or len(data) < offset + length:
            raise _exc('java.lang.ArrayIndexOutOfBoundsException')
        _validate(options)
        payload = bytes(data)[offset:offset + length]
        return _decode(payload, None, options)

    @staticmethod
    def decodeStream(stream, padding=None, options=None):
        if stream is None:
            return None
        _validate(options)
        return _decode(stream.read_python(), padding, options)

    @staticmethod
    def decodeFileDescriptor(descriptor, padding=None, options=None):
        _validate(options)
        stream = java_io.FileInputStream(descriptor)
        return BitmapFactory.decodeStream(stream, padding, options)

    @staticmethod
    def decodeResourceStream(resources, value, stream, padding, options):
        _validate(options)
        if options is None:
            options = Options()
        if options.inDensity == 0 and value is not None:
            density = value.density
            if density == 0:
                options.inDensity = 160
            elif density != 0xffff:
                options.inDensity = density
        if options.inTargetDensity == 0 and resources is not None:
            options.inTargetDensity = resources.getDisplayMetrics().densityDpi
        return BitmapFactory.decodeStream(stream, padding, options)

    @staticmethod
    def decodeResource(resources, identifier, options=None):
        _validate(options)
        from onegram.emulation.android_util import TypedValue
        bitmap = None
        stream = None
        try:
            value = TypedValue()
            stream = resources.openRawResource(identifier, value)
            bitmap = BitmapFactory.decodeResourceStream(resources, value, stream, None, options)
        except java_lang.Exception:
            pass
        finally:
            if stream is not None:
                try:
                    stream.close()
                except java_io.IOException:
                    pass
        if bitmap is None and options is not None and options.inBitmap is not None:
            raise _exc('java.lang.IllegalArgumentException', 'Problem decoding into existing bitmap')
        return bitmap
