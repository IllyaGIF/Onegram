import math

from onegram import jcollections, jvm
from onegram.emulation.android_graphics_color import BlendMode, PorterDuffMode, Xfermode, _long_color_space, is_long_color, xfermode_mode
from onegram.emulation.android_graphics_colorspace import ColorSpace, Named, to_srgb_argb
from onegram.emulation.java_lang_core import Enum, Long, define_enum, float32, wrap
from onegram.jvm import JavaObject, java_class

IDENTITY = (1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0)


def _exc(name, message=None):
    return jcollections._exc(name, message)


def concat(first, second):
    return tuple(sum(first[row * 3 + k] * second[k * 3 + column] for k in range(3)) for row in range(3) for column in range(3))


def invert(values):
    a, b, c, d, e, f, g, h, i = values
    cofactor_a = e * i - f * h
    cofactor_b = f * g - d * i
    cofactor_c = d * h - e * g
    determinant = a * cofactor_a + b * cofactor_b + c * cofactor_c
    if determinant == 0.0 or determinant != determinant:
        return None
    scale = 1.0 / determinant
    return (cofactor_a * scale, (c * h - b * i) * scale, (b * f - c * e) * scale,
            cofactor_b * scale, (a * i - c * g) * scale, (c * d - a * f) * scale,
            cofactor_c * scale, (b * g - a * h) * scale, (a * e - b * d) * scale)


def matrix_values(matrix):
    if matrix is None:
        return IDENTITY
    target = jvm.array_type('float')(9)
    matrix.getValues(target)
    return tuple(float(value) for value in target)


@java_class('android.graphics.Shader$TileMode')
class TileMode(Enum):
    pass


define_enum(TileMode, ('CLAMP', 'REPEAT', 'MIRROR', 'DECAL'))
for _tile_mode in TileMode.values():
    _tile_mode.nativeInt = _tile_mode.ordinal()


def _tile_native(mode):
    if mode is None:
        raise _exc('java.lang.NullPointerException', "Attempt to read from field 'int android.graphics.Shader$TileMode.nativeInt' on a null object reference")
    return mode.nativeInt


def unpack_color(value, long_colors):
    if not long_colors and not is_long_color(value):
        return jcollections._int32(int(value))
    return to_srgb_argb(int(value))


def _is_scalar(value):
    return isinstance(value, int) and not isinstance(value, bool)


def _is_long_array(value):
    return isinstance(value, jvm.JavaArray) and value.element.getName() == 'long'


def _pack(color):
    return Long(wrap((int(color) & 0xffffffff) << 32, 64))


def convert_colors(colors):
    if colors is None:
        raise _exc('java.lang.NullPointerException', 'Attempt to get length of null array')
    if len(colors) < 2:
        raise _exc('java.lang.IllegalArgumentException', 'needs >= 2 number of colors')
    return tuple(_pack(color) for color in colors)


def detect_color_space(colors):
    if colors is None:
        raise _exc('java.lang.NullPointerException', 'Attempt to get length of null array')
    if len(colors) < 2:
        raise _exc('java.lang.IllegalArgumentException', 'needs >= 2 number of colors')
    color_space = _long_color_space(wrap(int(colors[0]), 64))
    for color in list(colors)[1:]:
        if _long_color_space(wrap(int(color), 64)) is not color_space:
            raise _exc('java.lang.IllegalArgumentException', 'All colors must be in the same ColorSpace!')
    return color_space


def _gradient_colors(first, second):
    if _is_scalar(first) and _is_scalar(second):
        if is_long_color(first) or is_long_color(second):
            colors = (Long(wrap(int(first), 64)), Long(wrap(int(second), 64)))
            return colors, None, detect_color_space(colors)
        return (_pack(first), _pack(second)), None, ColorSpace.get(Named.SRGB)
    if _is_long_array(first):
        return tuple(Long(wrap(int(color), 64)) for color in first), second, detect_color_space(first)
    return convert_colors(first), second, ColorSpace.get(Named.SRGB)


def _positions(positions, count):
    if positions is None:
        return None
    if count != len(positions):
        raise _exc('java.lang.IllegalArgumentException', 'color and position arrays must be of equal length')
    return tuple(float32(position) for position in positions)


def _finite(*values):
    return all(math.isfinite(value) for value in values)


def _require_finite(*values):
    if not _finite(*values):
        raise _exc('java.lang.IllegalArgumentException')


@java_class('android.graphics.Shader')
class Shader(JavaObject):
    TileMode = TileMode

    def __init__(self, *color_space):
        self.mLocalMatrix = None
        self.mColorSpace = None
        if color_space:
            if color_space[0] is None:
                raise _exc('java.lang.IllegalArgumentException', 'Use Shader() to create a Shader with no ColorSpace')
            self.mColorSpace = color_space[0]

    def colorSpace(self):
        return self.mColorSpace

    def getLocalMatrix(self, matrix):
        if self.mLocalMatrix is not None:
            matrix.set(self.mLocalMatrix)
            return True
        return False

    def setLocalMatrix(self, matrix):
        if matrix is None or matrix.isIdentity():
            self.mLocalMatrix = None
        elif self.mLocalMatrix is None:
            self.mLocalMatrix = type(matrix)(matrix)
        elif not self.mLocalMatrix.equals(matrix):
            self.mLocalMatrix.set(matrix)

    def local_values(self):
        return matrix_values(self.mLocalMatrix)

    def pipeline(self, device, paint_filter=False, paint_color=-16777216):
        inverse = invert(concat(device, self.local_values()))
        if inverse is None:
            return ('color', 0)
        return self._program(inverse)

    def _program(self, inverse):
        return ('color', 0)


class _Gradient(Shader):
    def _setup(self, first, second, tile):
        colors, positions, color_space = _gradient_colors(first, second)
        Shader.__init__(self, color_space)
        self.mPositions = _positions(positions, len(colors))
        self.mColorLongs = colors
        self.mTileMode = tile

    def _argb(self):
        return tuple(to_srgb_argb(int(color)) for color in self.mColorLongs)

    def _stops(self):
        _require_finite(*(self.mPositions or ()))
        return self.mPositions

    def is_opaque(self):
        return all((color >> 24) & 0xff == 0xff for color in (value & 0xffffffff for value in self._argb()))


@java_class('android.graphics.LinearGradient')
class LinearGradient(_Gradient):
    def __init__(self, x0, y0, x1, y1, first, second, tile):
        self._setup(first, second, tile)
        self.mX0, self.mY0, self.mX1, self.mY1 = float32(x0), float32(y0), float32(x1), float32(y1)

    def _program(self, inverse):
        tile = _tile_native(self.mTileMode)
        _require_finite(float(self.mX1) - float(self.mX0), float(self.mY1) - float(self.mY0))
        return ('linear', inverse, float(self.mX0), float(self.mY0), float(self.mX1), float(self.mY1), self._argb(), self._stops(), tile, True)


@java_class('android.graphics.RadialGradient')
class RadialGradient(_Gradient):
    def __init__(self, *arguments):
        if len(arguments) == 9:
            start_x, start_y, start_radius, end_x, end_y, end_radius, colors, stops, tile = arguments
            self._init(start_x, start_y, start_radius, end_x, end_y, end_radius, colors, stops, tile)
            return
        center_x, center_y, radius, first, second, tile = arguments
        self._init(center_x, center_y, 0.0, center_x, center_y, radius, first, second, tile)

    def _init(self, start_x, start_y, start_radius, end_x, end_y, end_radius, first, second, tile):
        colors, positions, color_space = _gradient_colors(first, second)
        Shader.__init__(self, color_space)
        start_radius, end_radius = float32(start_radius), float32(end_radius)
        if start_radius < 0:
            raise _exc('java.lang.IllegalArgumentException', 'starting/focal radius must be >= 0')
        if not end_radius > 0:
            raise _exc('java.lang.IllegalArgumentException', 'ending radius must be > 0')
        self.mPositions = _positions(positions, len(colors))
        self.mColorLongs = colors
        self.mTileMode = tile
        self.mX, self.mY, self.mRadius = float32(end_x), float32(end_y), end_radius
        self.mFocalX, self.mFocalY, self.mFocalRadius = float32(start_x), float32(start_y), start_radius

    def _program(self, inverse):
        tile = _tile_native(self.mTileMode)
        _require_finite(self.mX, self.mY, self.mRadius, self.mFocalX, self.mFocalY, self.mFocalRadius)
        if self.mFocalRadius == 0.0 and self.mFocalX == self.mX and self.mFocalY == self.mY:
            return ('radial', inverse, float(self.mX), float(self.mY), float(self.mRadius), self._argb(), self._stops(), tile, True)
        return ('conical', inverse, float(self.mFocalX), float(self.mFocalY), float(self.mFocalRadius), float(self.mX), float(self.mY), float(self.mRadius),
                self._argb(), self._stops(), tile, True)


@java_class('android.graphics.SweepGradient')
class SweepGradient(_Gradient):
    def __init__(self, center_x, center_y, first, second):
        self._setup(first, second, TileMode.CLAMP)
        self.mCx, self.mCy = float32(center_x), float32(center_y)

    def _program(self, inverse):
        _require_finite(self.mCx, self.mCy)
        return ('sweep', inverse, float(self.mCx), float(self.mCy), self._argb(), self._stops(), True)


@java_class('android.graphics.BitmapShader')
class BitmapShader(Shader):
    FILTER_MODE_DEFAULT = 0
    FILTER_MODE_NEAREST = 1
    FILTER_MODE_LINEAR = 2

    def __init__(self, bitmap, tile_x, tile_y):
        tile_x_native = _tile_native(tile_x)
        tile_y_native = _tile_native(tile_y)
        Shader.__init__(self)
        if bitmap is None:
            raise _exc('java.lang.IllegalArgumentException', 'Bitmap must be non-null')
        bitmap.check_recycled('Cannot create BitmapShader for recycled bitmap')
        self.mBitmap = bitmap
        self.mTileX = tile_x_native
        self.mTileY = tile_y_native
        self.mFilterMode = BitmapShader.FILTER_MODE_DEFAULT
        self.mMaxAniso = 0

    def getFilterMode(self):
        return self.mFilterMode

    def setFilterMode(self, mode):
        mode = int(mode)
        if mode != self.mFilterMode:
            self.mFilterMode = mode
            self.mMaxAniso = 0

    def getMaxAnisotropy(self):
        return self.mMaxAniso

    def setMaxAnisotropy(self, value):
        value = int(value)
        if self.mMaxAniso != value and value > 0:
            self.mMaxAniso = value
            self.mFilterMode = BitmapShader.FILTER_MODE_DEFAULT

    def sampling(self, paint_filter):
        if self.mMaxAniso > 0:
            return 1
        if self.mFilterMode == BitmapShader.FILTER_MODE_DEFAULT:
            return 1 if paint_filter else 0
        return 1 if self.mFilterMode == BitmapShader.FILTER_MODE_LINEAR else 0

    def pipeline(self, device, paint_filter=False, paint_color=-16777216):
        self.mBitmap.check_recycled("BitmapShader's bitmap has been recycled")
        inverse = invert(concat(device, self.local_values()))
        if inverse is None:
            return ('color', 0)
        pixels, stride, width, height, pixel_format = self.mBitmap.pipeline_source()
        return ('bitmap', inverse, pixels, stride, width, height, pixel_format, self.mTileX, self.mTileY, self.sampling(paint_filter), paint_color)


@java_class('android.graphics.ComposeShader')
class ComposeShader(Shader):
    def __init__(self, shader_a, shader_b, mode):
        if isinstance(mode, PorterDuffMode):
            native = mode.nativeInt
        elif isinstance(mode, BlendMode):
            native = mode.getXfermode().porterDuffMode
        elif isinstance(mode, Xfermode):
            native = xfermode_mode(mode)
        else:
            raise _exc('java.lang.NullPointerException')
        Shader.__init__(self)
        if shader_a is None or shader_b is None:
            raise _exc('java.lang.IllegalArgumentException', 'Shader parameters must not be null')
        self.mShaderA = shader_a
        self.mShaderB = shader_b
        self.mPorterDuffMode = native

    def pipeline(self, device, paint_filter=False, paint_color=-16777216):
        local = concat(device, self.local_values())
        return ('compose', shader_program(self.mShaderA, local, False, paint_color), shader_program(self.mShaderB, local, False, paint_color),
                self.mPorterDuffMode)


def shader_program(shader, device, paint_filter=False, paint_color=-16777216):
    return shader.pipeline(device, paint_filter, paint_color)


def shader_opaque(shader):
    if isinstance(shader, _Gradient):
        return shader.mTileMode is not TileMode.DECAL and shader.is_opaque()
    if isinstance(shader, BitmapShader):
        return shader.mTileX != TileMode.DECAL.nativeInt and shader.mTileY != TileMode.DECAL.nativeInt and shader.mBitmap.is_opaque()
    return False
