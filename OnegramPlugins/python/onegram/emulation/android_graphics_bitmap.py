import array
import struct
import threading
import zlib

import _onegram_graphics as native

from onegram import jcollections, jvm
from onegram.emulation import java_io, java_nio
from onegram.emulation.java_lang_core import Enum, define_enum
from onegram.jvm import JavaObject, java_class

DENSITY_NONE = 0
_FORMAT_BYTES = {native.FORMAT_A8: 1, native.FORMAT_RGB565: 2, native.FORMAT_ARGB4444: 2, native.FORMAT_RGBA8888: 4, native.FORMAT_RGBAF16: 8,
                 native.FORMAT_RGBA1010102: 4}
_MAX_BITMAP_BYTES = 64 * 1024 * 1024
_generation_lock = threading.Lock()
_generation = [0]


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _next_generation():
    with _generation_lock:
        _generation[0] += 1
        return _generation[0]


@java_class('android.graphics.Bitmap$Config')
class Config(Enum):
    pass


define_enum(Config, ('ALPHA_8', 'RGB_565', 'ARGB_4444', 'ARGB_8888', 'RGBA_F16', 'HARDWARE', 'RGBA_1010102'))
for _config, _native in zip(Config.values(), (1, 3, 4, 5, 6, 7, 8)):
    _config.nativeInt = _native
_CONFIG_FORMAT = {Config.ALPHA_8: native.FORMAT_A8, Config.RGB_565: native.FORMAT_RGB565, Config.ARGB_4444: native.FORMAT_ARGB4444,
                  Config.ARGB_8888: native.FORMAT_RGBA8888, Config.RGBA_F16: native.FORMAT_RGBAF16, Config.HARDWARE: native.FORMAT_RGBA8888,
                  Config.RGBA_1010102: native.FORMAT_RGBA1010102}


@java_class('android.graphics.Bitmap$CompressFormat')
class CompressFormat(Enum):
    pass


define_enum(CompressFormat, ('JPEG', 'PNG', 'WEBP', 'WEBP_LOSSY', 'WEBP_LOSSLESS'))
for _format, _native in zip(CompressFormat.values(), (0, 1, 2, 3, 4)):
    _format.nativeInt = _native


def default_density():
    from onegram.emulation import android_util
    return int(160 * android_util._density())


def scale_from_density(size, source_density, target_density):
    if source_density == DENSITY_NONE or target_density == DENSITY_NONE or source_density == target_density:
        return size
    return (size * target_density + (source_density >> 1)) // source_density


def _check_width_height(width, height):
    if width <= 0:
        raise _exc('java.lang.IllegalArgumentException', 'width must be > 0')
    if height <= 0:
        raise _exc('java.lang.IllegalArgumentException', 'height must be > 0')


def _check_xy_sign(x, y):
    if x < 0:
        raise _exc('java.lang.IllegalArgumentException', 'x must be >= 0')
    if y < 0:
        raise _exc('java.lang.IllegalArgumentException', 'y must be >= 0')


def _check_color_array(colors, offset, stride, width, height):
    last_scanline = offset + (height - 1) * stride
    length = len(colors)
    if offset < 0 or offset + width > length or last_scanline < 0 or last_scanline + width > length:
        raise _exc('java.lang.ArrayIndexOutOfBoundsException')


def _int_buffer(values):
    return array.array('i', [jcollections._int32(value) for value in values])


def _is_display(value):
    from onegram.emulation.android_util import DisplayMetrics
    return isinstance(value, DisplayMetrics)


@java_class('android.graphics.Bitmap')
class Bitmap(JavaObject):
    DENSITY_NONE = DENSITY_NONE
    Config = Config
    CompressFormat = CompressFormat

    def __init__(self, width, height, config, mutable=True, density=-1, pixels=None):
        self._config = config
        self._format = _CONFIG_FORMAT[config]
        self._width = int(width)
        self._height = int(height)
        self._row_bytes = self._width * _FORMAT_BYTES[self._format]
        if self._width <= 0 or self._height <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'width and height must be > 0')
        if self._width > 32766 or self._height > 32766 or self._row_bytes * self._height > _MAX_BITMAP_BYTES:
            raise _exc('java.lang.IllegalArgumentException', 'bitmap exceeds memory budget')
        self._pixels = pixels if pixels is not None else bytearray(self._row_bytes * self._height)
        self._allocation = len(self._pixels)
        self._mutable = bool(mutable) and config is not Config.HARDWARE
        self._recycled = False
        self._premultiplied = config not in (Config.RGB_565,)
        self._request_premultiplied = True
        self._has_alpha = config is not Config.RGB_565
        self._has_mipmap = False
        self.mDensity = density if density >= 0 else default_density()
        self._generation = _next_generation()
        self._ninepatch = None
        self.mNinePatchInsets = None

    def _touch(self):
        self._generation = _next_generation()

    def pipeline_source(self):
        return self._pixels, self._row_bytes, self._width, self._height, self._format

    def pixel_format(self):
        return self._format

    def pixel_buffer(self):
        return self._pixels

    def row_bytes(self):
        return self._row_bytes

    def mark_modified(self):
        self._touch()

    def is_opaque(self):
        return not self._has_alpha

    def check_recycled(self, message):
        if self._recycled:
            raise _exc('java.lang.IllegalStateException', message)

    def _check_hardware(self, message):
        if self._config is Config.HARDWARE:
            raise _exc('java.lang.IllegalStateException', message)

    def _check_pixel_access(self, x, y):
        _check_xy_sign(x, y)
        if x >= self._width:
            raise _exc('java.lang.IllegalArgumentException', 'x must be < bitmap.width()')
        if y >= self._height:
            raise _exc('java.lang.IllegalArgumentException', 'y must be < bitmap.height()')

    def _check_pixels_access(self, x, y, width, height, offset, stride, pixels):
        _check_xy_sign(x, y)
        if width < 0:
            raise _exc('java.lang.IllegalArgumentException', 'width must be >= 0')
        if height < 0:
            raise _exc('java.lang.IllegalArgumentException', 'height must be >= 0')
        if x + width > self._width:
            raise _exc('java.lang.IllegalArgumentException', 'x + width must be <= bitmap.width()')
        if y + height > self._height:
            raise _exc('java.lang.IllegalArgumentException', 'y + height must be <= bitmap.height()')
        if abs(stride) < width:
            raise _exc('java.lang.IllegalArgumentException', 'abs(stride) must be >= width')
        _check_color_array(pixels, offset, stride, width, height)

    @staticmethod
    def _allocate(display, width, height, config, has_alpha, color_space=True):
        width, height = int(width), int(height)
        if width <= 0 or height <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'width and height must be > 0')
        if config is None:
            raise _exc('java.lang.NullPointerException')
        if config is Config.HARDWARE:
            raise _exc('java.lang.IllegalArgumentException', "can't create mutable bitmap with Config.HARDWARE")
        if color_space is None and config is not Config.ALPHA_8:
            raise _exc('java.lang.IllegalArgumentException', "can't create bitmap without a color space")
        if config is Config.ARGB_4444:
            config = Config.ARGB_8888
        bitmap = Bitmap(width, height, config, True, display.densityDpi if display is not None else -1)
        bitmap.setHasAlpha(has_alpha)
        if config in (Config.ARGB_8888, Config.RGBA_F16) and not has_alpha:
            native.erase(bitmap._pixels, bitmap._row_bytes, bitmap._format, 0, 0, width, height, -16777216)
        return bitmap

    @staticmethod
    def _from_colors(display, colors, offset, stride, width, height, config):
        width, height, offset, stride = int(width), int(height), int(offset), int(stride)
        _check_width_height(width, height)
        if abs(stride) < width:
            raise _exc('java.lang.IllegalArgumentException', 'abs(stride) must be >= width')
        _check_color_array(colors, offset, stride, width, height)
        if config is Config.ARGB_4444:
            config = Config.ARGB_8888
        bitmap = Bitmap(width, height, config, False, display.densityDpi if display is not None else -1)
        native.write_argb(bitmap._pixels, bitmap._row_bytes, bitmap._format, 0, 0, width, height, _int_buffer(colors), offset, stride)
        return bitmap

    @staticmethod
    def createBitmap(*arguments):
        display = None
        if arguments and (arguments[0] is None or _is_display(arguments[0])) and len(arguments) >= 4:
            display, arguments = arguments[0], arguments[1:]
        first = arguments[0]
        if isinstance(first, Bitmap):
            if len(arguments) == 1:
                return Bitmap._subset(first, 0, 0, first._width, first._height, None, False)
            if len(arguments) == 5:
                return Bitmap._subset(first, *(int(value) for value in arguments[1:5]), None, False)
            return Bitmap._subset(first, int(arguments[1]), int(arguments[2]), int(arguments[3]), int(arguments[4]), arguments[5], bool(arguments[6]))
        if first is None and len(arguments) in (1, 5, 7):
            raise _exc('java.lang.NullPointerException')
        from onegram.emulation.android_graphics_canvas import Picture
        if isinstance(first, Picture):
            return Bitmap._from_picture(*arguments)
        if isinstance(first, (list, tuple, jvm.JavaArray)):
            if len(arguments) == 4:
                colors, width, height, config = arguments
                return Bitmap._from_colors(display, colors, 0, width, width, height, config)
            colors, offset, stride, width, height, config = arguments
            return Bitmap._from_colors(display, colors, offset, stride, width, height, config)
        width, height, config = arguments[0], arguments[1], arguments[2]
        has_alpha = bool(arguments[3]) if len(arguments) > 3 else True
        color_space = arguments[4] if len(arguments) > 4 else True
        return Bitmap._allocate(display, width, height, config, has_alpha, color_space)

    @staticmethod
    def _from_picture(picture, width=None, height=None, config=None):
        if width is None:
            width, height, config = picture.getWidth(), picture.getHeight(), Config.ARGB_8888
        width, height = int(width), int(height)
        if width <= 0 or height <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'width & height bitmaps must be > 0')
        if config is None:
            raise _exc('java.lang.IllegalArgumentException', 'Config must not be null')
        from onegram.emulation.android_graphics_canvas import Canvas
        target_config = Config.ARGB_8888 if config is Config.HARDWARE else config
        bitmap = Bitmap._allocate(None, width, height, target_config, True)
        canvas = Canvas(bitmap)
        if picture.getWidth() != width or picture.getHeight() != height:
            canvas.scale(width / float(picture.getWidth()), height / float(picture.getHeight()))
        canvas.drawPicture(picture)
        canvas.setBitmap(None)
        if config is Config.HARDWARE:
            return bitmap.copy(Config.HARDWARE, False)
        bitmap._mutable = False
        return bitmap

    @staticmethod
    def _subset(source, x, y, width, height, matrix, filtering):
        _check_xy_sign(x, y)
        _check_width_height(width, height)
        if x + width > source._width:
            raise _exc('java.lang.IllegalArgumentException', 'x + width must be <= bitmap.width()')
        if y + height > source._height:
            raise _exc('java.lang.IllegalArgumentException', 'y + height must be <= bitmap.height()')
        if source._recycled:
            raise _exc('java.lang.IllegalArgumentException', 'cannot use a recycled source in createBitmap')
        if not source._mutable and x == 0 and y == 0 and width == source._width and height == source._height and (matrix is None or matrix.isIdentity()):
            return source
        is_hardware = source._config is Config.HARDWARE
        from onegram.emulation.android_graphics_rect import Rect, RectF
        from onegram.emulation.android_graphics_canvas import Canvas
        from onegram.emulation.android_graphics_paint import Paint
        source_rect = Rect(x, y, x + width, y + height)
        destination_rect = RectF(0, 0, width, height)
        device_rect = RectF()
        new_config = {Config.RGB_565: Config.RGB_565, Config.ALPHA_8: Config.ALPHA_8, Config.RGBA_F16: Config.RGBA_F16}.get(source._config, Config.ARGB_8888)
        paint = None
        if matrix is None or matrix.isIdentity():
            bitmap = Bitmap._allocate(None, width, height, new_config, source._has_alpha)
        else:
            transformed = not matrix.rectStaysRect()
            matrix.mapRect(device_rect, destination_rect)
            new_width = int(round(device_rect.width()))
            new_height = int(round(device_rect.height()))
            if transformed and new_config not in (Config.ARGB_8888, Config.RGBA_F16):
                new_config = Config.ARGB_8888
            bitmap = Bitmap._allocate(None, new_width, new_height, new_config, transformed or source._has_alpha)
            paint = Paint()
            paint.setFilterBitmap(filtering)
            if transformed:
                paint.setAntiAlias(True)
        bitmap.mDensity = source.mDensity
        bitmap.setHasAlpha(source._has_alpha)
        bitmap.setPremultiplied(source._request_premultiplied)
        canvas = Canvas(bitmap)
        canvas.translate(-device_rect.left, -device_rect.top)
        canvas.concat(matrix)
        canvas.drawBitmap(source, source_rect, destination_rect, paint)
        canvas.setBitmap(None)
        if is_hardware:
            return bitmap.copy(Config.HARDWARE, False)
        bitmap._mutable = False
        return bitmap

    @staticmethod
    def createScaledBitmap(source, width, height, filtering):
        from onegram.emulation.android_graphics_geometry import Matrix
        matrix = Matrix()
        source_width = source.getWidth()
        source_height = source.getHeight()
        if source_width != width or source_height != height:
            matrix.setScale(int(width) / float(source_width), int(height) / float(source_height))
        return Bitmap.createBitmap(source, 0, 0, source_width, source_height, matrix, filtering)

    def getWidth(self):
        return self._width

    def getHeight(self):
        return self._height

    def getConfig(self):
        return self._config

    def getColorSpace(self):
        from onegram.emulation.android_graphics_colorspace import bitmap_color_space
        return bitmap_color_space(self._config)

    def getDensity(self):
        return self.mDensity

    def setDensity(self, density):
        self.mDensity = int(density)

    def getScaledWidth(self, target):
        return scale_from_density(self._width, self.mDensity, _target_density(target))

    def getScaledHeight(self, target):
        return scale_from_density(self._height, self.mDensity, _target_density(target))

    def getRowBytes(self):
        return self._row_bytes

    def getByteCount(self):
        return self._row_bytes * self._height

    def getAllocationByteCount(self):
        if self._recycled:
            return 0
        return self._allocation

    def getGenerationId(self):
        return self._generation & 0x7fffffff

    def isMutable(self):
        return self._mutable

    def setImmutable(self):
        self._mutable = False

    def isRecycled(self):
        return self._recycled

    def recycle(self):
        if not self._recycled:
            self._recycled = True
            self._pixels = bytearray()
            self._ninepatch = None
            self.mNinePatchInsets = None

    def hasAlpha(self):
        return self._has_alpha

    def setHasAlpha(self, value):
        self._has_alpha = bool(value) and self._config is not Config.RGB_565
        self._premultiplied = self._request_premultiplied and self._has_alpha and self._config is not Config.RGB_565

    def hasMipMap(self):
        return self._has_mipmap

    def setHasMipMap(self, value):
        self._has_mipmap = bool(value)

    def isPremultiplied(self):
        return self._premultiplied and self._has_alpha

    def setPremultiplied(self, value):
        self._request_premultiplied = bool(value)
        self._premultiplied = bool(value) and self._config is not Config.RGB_565

    def setConfig(self, config):
        self.reconfigure(self._width, self._height, config)

    def setWidth(self, width):
        self.reconfigure(width, self._height, self._config)

    def setHeight(self, height):
        self.reconfigure(self._width, height, self._config)

    def reconfigure(self, width, height, config):
        self.check_recycled("Can't call reconfigure() on a recycled bitmap")
        width, height = int(width), int(height)
        if width <= 0 or height <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'width and height must be > 0')
        if not self._mutable:
            raise _exc('java.lang.IllegalStateException', 'only mutable bitmaps may be reconfigured')
        if config is Config.ARGB_4444:
            config = Config.ARGB_8888
        pixel_format = _CONFIG_FORMAT[config]
        row_bytes = width * _FORMAT_BYTES[pixel_format]
        if row_bytes * height > self._allocation:
            raise _exc('java.lang.IllegalArgumentException', 'Bitmap not large enough to support new configuration')
        self._config = config
        self._format = pixel_format
        self._width = width
        self._height = height
        self._row_bytes = row_bytes
        self._has_alpha = config is not Config.RGB_565
        self._premultiplied = self._request_premultiplied and self._has_alpha
        self._touch()

    def eraseColor(self, color):
        self.check_recycled("Can't erase a recycled bitmap")
        if not self._mutable:
            raise _exc('java.lang.IllegalStateException', 'cannot erase immutable bitmaps')
        from onegram.emulation.android_graphics_shader import unpack_color
        native.erase(self._pixels, self._row_bytes, self._format, 0, 0, self._width, self._height, unpack_color(color, False))
        self._touch()

    def getPixel(self, x, y):
        self.check_recycled("Can't call getPixel() on a recycled bitmap")
        self._check_hardware('unable to getPixel(), pixel access is not supported on Config#HARDWARE bitmaps')
        x, y = int(x), int(y)
        self._check_pixel_access(x, y)
        result = array.array('i', [0])
        self._read(x, y, 1, 1, result, 0, 1)
        return result[0]

    def getColor(self, x, y):
        from onegram.emulation.android_graphics_color import Color
        return Color.valueOf(self.getPixel(x, y))

    def _read(self, x, y, width, height, out, offset, stride):
        if self._premultiplied or self._format != native.FORMAT_RGBA8888:
            native.read_argb(self._pixels, self._row_bytes, self._format, x, y, width, height, out, offset, stride)
            return
        for row in range(height):
            start = (y + row) * self._row_bytes + x * 4
            line = self._pixels[start:start + width * 4]
            swapped = bytearray(len(line))
            swapped[0::4] = line[2::4]
            swapped[1::4] = line[1::4]
            swapped[2::4] = line[0::4]
            swapped[3::4] = line[3::4]
            values = array.array('i')
            values.frombytes(bytes(swapped))
            if struct.pack('=i', 1) != struct.pack('<i', 1):
                values.byteswap()
            base = offset + row * stride
            out[base:base + width] = values

    def _write(self, x, y, width, height, values, offset, stride):
        if self._premultiplied or self._format != native.FORMAT_RGBA8888:
            native.write_argb(self._pixels, self._row_bytes, self._format, x, y, width, height, values, offset, stride)
            return
        for row in range(height):
            base = offset + row * stride
            line = array.array('i', values[base:base + width])
            if struct.pack('=i', 1) != struct.pack('<i', 1):
                line.byteswap()
            raw = line.tobytes()
            reordered = bytearray(len(raw))
            reordered[0::4] = raw[2::4]
            reordered[1::4] = raw[1::4]
            reordered[2::4] = raw[0::4]
            reordered[3::4] = raw[3::4]
            start = (y + row) * self._row_bytes + x * 4
            self._pixels[start:start + width * 4] = reordered

    def getPixels(self, pixels, offset, stride, x, y, width, height):
        self.check_recycled("Can't call getPixels() on a recycled bitmap")
        self._check_hardware('unable to getPixels(), pixel access is not supported on Config#HARDWARE bitmaps')
        offset, stride, x, y, width, height = (int(value) for value in (offset, stride, x, y, width, height))
        if width == 0 or height == 0:
            return
        self._check_pixels_access(x, y, width, height, offset, stride, pixels)
        out = array.array('i', [0]) * len(pixels)
        self._read(x, y, width, height, out, offset, stride)
        for row in range(height):
            base = offset + row * stride
            pixels[base:base + width] = list(out[base:base + width])

    def setPixel(self, x, y, color):
        self.check_recycled("Can't call setPixel() on a recycled bitmap")
        if not self._mutable:
            raise _exc('java.lang.IllegalStateException')
        x, y = int(x), int(y)
        self._check_pixel_access(x, y)
        self._write(x, y, 1, 1, array.array('i', [jcollections._int32(color)]), 0, 1)
        self._touch()

    def setPixels(self, pixels, offset, stride, x, y, width, height):
        self.check_recycled("Can't call setPixels() on a recycled bitmap")
        if not self._mutable:
            raise _exc('java.lang.IllegalStateException')
        offset, stride, x, y, width, height = (int(value) for value in (offset, stride, x, y, width, height))
        if width == 0 or height == 0:
            return
        self._check_pixels_access(x, y, width, height, offset, stride, pixels)
        self._write(x, y, width, height, _int_buffer(pixels), offset, stride)
        self._touch()

    def _raw_bytes(self):
        size = self._row_bytes * self._height
        if self._premultiplied or self._format != native.FORMAT_RGBA8888 or not self._has_alpha:
            return bytes(self._pixels[:size])
        values = array.array('i', [0]) * (self._width * self._height)
        native.read_argb(self._pixels, self._row_bytes, self._format, 0, 0, self._width, self._height, values, 0, self._width)
        raw = values.tobytes() if struct.pack('=i', 1) == struct.pack('<i', 1) else _swapped(values)
        result = bytearray(len(raw))
        result[0::4] = raw[2::4]
        result[1::4] = raw[1::4]
        result[2::4] = raw[0::4]
        result[3::4] = raw[3::4]
        return bytes(result)

    def _store_raw(self, data):
        if self._premultiplied or self._format != native.FORMAT_RGBA8888 or not self._has_alpha:
            self._pixels[:len(data)] = data
            return
        swapped = bytearray(len(data))
        swapped[0::4] = data[2::4]
        swapped[1::4] = data[1::4]
        swapped[2::4] = data[0::4]
        swapped[3::4] = data[3::4]
        values = array.array('i')
        values.frombytes(bytes(swapped))
        if struct.pack('=i', 1) != struct.pack('<i', 1):
            values.byteswap()
        native.write_argb(self._pixels, self._row_bytes, self._format, 0, 0, self._width, self._height, values, 0, self._width)

    def copyPixelsToBuffer(self, destination):
        self._check_hardware('unable to copyPixelsToBuffer, pixel access is not supported on Config#HARDWARE bitmaps')
        size = java_nio.element_size(destination)
        pixel_size = self.getByteCount()
        if destination.remaining() * size < pixel_size:
            raise _exc('java.lang.RuntimeException', 'Buffer not large enough for pixels')
        java_nio.write_raw(destination, self._raw_bytes())
        destination.position(destination.position() + pixel_size // size)

    def copyPixelsFromBuffer(self, source):
        self.check_recycled('copyPixelsFromBuffer called on recycled bitmap')
        self._check_hardware('unable to copyPixelsFromBuffer, Config#HARDWARE bitmaps are immutable')
        size = java_nio.element_size(source)
        bitmap_size = self.getByteCount()
        if source.remaining() * size < bitmap_size:
            raise _exc('java.lang.RuntimeException', 'Buffer not large enough for pixels')
        self._store_raw(java_nio.read_raw(source, bitmap_size))
        source.position(source.position() + bitmap_size // size)
        self._touch()

    def copy(self, config, mutable):
        self.check_recycled("Can't copy a recycled bitmap")
        if config is Config.HARDWARE and mutable:
            raise _exc('java.lang.IllegalArgumentException', 'Hardware bitmaps are always immutable')
        target = Config.ARGB_8888 if config is Config.ARGB_4444 else config
        result = Bitmap(self._width, self._height, target, mutable, self.mDensity)
        native.convert(self._pixels, self._row_bytes, self._format, result._pixels, result._row_bytes, result._format, self._width, self._height)
        result._has_alpha = self._has_alpha if target is not Config.RGB_565 else False
        if target is Config.ALPHA_8:
            result._has_alpha = True
        result.setPremultiplied(self._request_premultiplied)
        return result

    def asShared(self):
        return self

    def extractAlpha(self, paint=None, offset=None):
        self.check_recycled("Can't extractAlpha on a recycled bitmap")
        source = Bitmap(self._width, self._height, Config.ALPHA_8, True, self.mDensity)
        native.convert(self._pixels, self._row_bytes, self._format, source._pixels, source._row_bytes, source._format, self._width, self._height)
        mask_filter = paint.getMaskFilter() if paint is not None else None
        from onegram.emulation.android_graphics_color import BlurMaskFilter
        if isinstance(mask_filter, BlurMaskFilter):
            data, width, height, margin = native.blur_mask(source._pixels, source._row_bytes, source._width, source._height, mask_filter.sigma,
                                                           mask_filter.style.ordinal())
            result = Bitmap(width, height, Config.ALPHA_8, True, self.mDensity, bytearray(data))
            if offset is not None:
                offset[0] = -margin
                offset[1] = -margin
            return result
        if offset is not None:
            offset[0] = 0
            offset[1] = 0
        return source

    def sameAs(self, other):
        self.check_recycled("Can't call sameAs on a recycled bitmap!")
        if self is other:
            return True
        if other is None:
            return False
        if other._recycled:
            raise _exc('java.lang.IllegalArgumentException', "Can't compare to a recycled bitmap!")
        if (self._width, self._height, self._format, self.isPremultiplied(), self._has_alpha) != \
                (other._width, other._height, other._format, other.isPremultiplied(), other._has_alpha):
            return False
        size = self._row_bytes * self._height
        return self._pixels[:size] == other._pixels[:size]

    def prepareToDraw(self):
        pass

    def getNinePatchChunk(self):
        return self._ninepatch

    def getNinePatchInsets(self):
        return self.mNinePatchInsets

    def getOpticalInsets(self, out):
        if self.mNinePatchInsets is None:
            out.setEmpty()
        else:
            out.set(self.mNinePatchInsets.opticalRect)

    def set_ninepatch_chunk(self, chunk):
        self._ninepatch = chunk

    def describeContents(self):
        return 0

    def compress(self, compress_format, quality, stream):
        self.check_recycled("Can't compress a recycled bitmap")
        if stream is None:
            raise _exc('java.lang.NullPointerException')
        quality = int(quality)
        if quality < 0 or quality > 100:
            raise _exc('java.lang.IllegalArgumentException', 'quality must be 0..100')
        data = encode(self, compress_format, quality)
        if data is None:
            return False
        try:
            stream.write(jvm.array_type('byte')(data))
            stream.flush()
        except java_io.IOException:
            return False
        return True

    def unpremultiplied_rgba(self):
        values = array.array('i', [0]) * (self._width * self._height)
        native.read_argb(self._pixels, self._row_bytes, self._format, 0, 0, self._width, self._height, values, 0, self._width)
        raw = values.tobytes() if struct.pack('=i', 1) == struct.pack('<i', 1) else _swapped(values)
        result = bytearray(len(raw))
        result[0::4] = raw[2::4]
        result[1::4] = raw[1::4]
        result[2::4] = raw[0::4]
        result[3::4] = raw[3::4]
        return bytes(result)


def _swapped(values):
    copy = array.array('i', values)
    copy.byteswap()
    return copy.tobytes()


def _target_density(target):
    from onegram.emulation.android_util import DisplayMetrics
    if isinstance(target, DisplayMetrics):
        return target.densityDpi
    if isinstance(target, int) and not isinstance(target, bool):
        return target
    return target.getDensity()


def _png_chunk(kind, data):
    return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data) & 0xffffffff)


def encode_png(bitmap):
    width, height = bitmap._width, bitmap._height
    pixel_format = bitmap._format
    if pixel_format == native.FORMAT_A8:
        color_type = 4
        alpha = bitmap._pixels
        rows = []
        for row in range(height):
            line = bytearray(width * 2)
            line[1::2] = alpha[row * bitmap._row_bytes:row * bitmap._row_bytes + width]
            rows.append(bytes(line))
    else:
        rgba = bitmap.unpremultiplied_rgba()
        if bitmap._has_alpha:
            color_type = 6
            rows = [rgba[row * width * 4:(row + 1) * width * 4] for row in range(height)]
        else:
            color_type = 2
            rows = []
            for row in range(height):
                line = rgba[row * width * 4:(row + 1) * width * 4]
                rgb = bytearray(width * 3)
                rgb[0::3] = line[0::4]
                rgb[1::3] = line[1::4]
                rgb[2::3] = line[2::4]
                rows.append(bytes(rgb))
    raw = b''.join(b'\x00' + row for row in rows)
    header = struct.pack('>IIBBBBB', width, height, 8, color_type, 0, 0, 0)
    return b'\x89PNG\r\n\x1a\n' + _png_chunk(b'IHDR', header) + _png_chunk(b'IDAT', zlib.compress(raw, 6)) + _png_chunk(b'IEND', b'')


def encode(bitmap, compress_format, quality):
    if compress_format is CompressFormat.PNG:
        return encode_png(bitmap)
    from onegram.native import native_image
    rgba = bitmap.unpremultiplied_rgba()
    if compress_format is CompressFormat.JPEG:
        return native_image.encode_jpeg(rgba, bitmap._width, bitmap._height, quality)
    lossless = compress_format is CompressFormat.WEBP_LOSSLESS or (compress_format is CompressFormat.WEBP and quality == 100)
    return native_image.encode_webp(rgba, bitmap._width, bitmap._height, quality, lossless)
