import math
import struct

import _onegram_graphics as native

from onegram import jcollections, jvm
from onegram.emulation.android_graphics_colorspace import ColorSpace, Connector, Model, Named, color_space_for_id
from onegram.emulation.java_lang_core import Enum, Float32, Long, _parse_integer, define_enum, float32, float_string, wrap
from onegram.jvm import JavaObject, java_class

BLACK = -16777216
DKGRAY = -12303292
GRAY = -7829368
LTGRAY = -3355444
WHITE = -1
RED = -65536
GREEN = -16711936
BLUE = -16776961
YELLOW = -256
CYAN = -16711681
MAGENTA = -65281
TRANSPARENT = 0
_NAMED = {'black': BLACK, 'darkgray': DKGRAY, 'gray': GRAY, 'lightgray': LTGRAY, 'white': WHITE, 'red': RED, 'green': GREEN, 'blue': BLUE,
          'yellow': YELLOW, 'cyan': CYAN, 'magenta': MAGENTA, 'aqua': 0xFF00FFFF - 0x100000000, 'fuchsia': 0xFFFF00FF - 0x100000000,
          'darkgrey': DKGRAY, 'grey': GRAY, 'lightgrey': LTGRAY, 'lime': 0xFF00FF00 - 0x100000000, 'maroon': 0xFF800000 - 0x100000000,
          'navy': 0xFF000080 - 0x100000000, 'olive': 0xFF808000 - 0x100000000, 'purple': 0xFF800080 - 0x100000000,
          'silver': 0xFFC0C0C0 - 0x100000000, 'teal': 0xFF008080 - 0x100000000}
_ABSENT = object()


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _require(value):
    if value is None:
        raise _exc('java.lang.NullPointerException')
    return value


def f32(value):
    return float32(value)


def _int32(value):
    return jcollections._int32(value)


def argb(alpha, red, green, blue):
    return _int32((int(alpha) << 24) | ((int(red) & 0xff) << 16) | ((int(green) & 0xff) << 8) | (int(blue) & 0xff))


def channels(color):
    color = int(color) & 0xffffffff
    return (color >> 24) & 0xff, (color >> 16) & 0xff, (color >> 8) & 0xff, color & 0xff


def _round(value):
    return int(math.floor(value + 0.5))


def _float_to_int(value):
    if value != value:
        return 0
    if value >= 2147483647.0:
        return 2147483647
    if value <= -2147483648.0:
        return -2147483648
    return int(value)


def _unit_byte(value):
    return _float_to_int(f32(f32(f32(value) * 255.0) + 0.5))


def _unit_argb(alpha, red, green, blue):
    return _int32((_unit_byte(alpha) << 24) | (_unit_byte(red) << 16) | (_unit_byte(green) << 8) | _unit_byte(blue))


def _float_array(values):
    return jvm.array_type('float')([Float32(value) for value in values])


def _floats(values):
    return [Float32(f32(value)) for value in values]


def _float_bits(value):
    if value != value:
        return 0x7fc00000
    return struct.unpack('<i', struct.pack('<f', value))[0]


def _float_min(left, right):
    if left != left:
        return left
    if left == 0.0 and right == 0.0:
        return left if math.copysign(1.0, left) < 0.0 else right
    return left if left <= right else right


def _float_max(left, right):
    if right != right:
        return right
    if left == 0.0 and right == 0.0:
        return right if math.copysign(1.0, left) < 0.0 else left
    return left if left >= right else right


def _saturate(value):
    return Float32(0.0 if value <= 0.0 else (1.0 if value >= 1.0 else value))


def _half(value):
    bits = struct.unpack('<I', struct.pack('<f', value))[0]
    sign = bits >> 31
    exponent = (bits >> 23) & 0xff
    significand = bits & 0x7fffff
    out_exponent = 0
    out_significand = 0
    if exponent == 0xff:
        out_exponent = 0x1f
        out_significand = 0x200 if significand != 0 else 0
    else:
        exponent = exponent - 127 + 15
        if exponent >= 0x1f:
            out_exponent = 0x1f
        elif exponent <= 0:
            if exponent >= -10:
                significand |= 0x800000
                shift = 14 - exponent
                out_significand = significand >> shift
                if (significand & ((1 << shift) - 1)) + (out_significand & 1) > 1 << (shift - 1):
                    out_significand += 1
        else:
            out_exponent = exponent
            out_significand = significand >> 13
            if (significand & 0x1fff) + (out_significand & 1) > 0x1000:
                out_significand += 1
    return ((sign << 15) | ((out_exponent << 10) + out_significand)) & 0xffff


def _half_to_float(bits):
    return struct.unpack('<e', struct.pack('<H', bits & 0xffff))[0]


def is_long_color(value):
    if isinstance(value, Long):
        return True
    if isinstance(value, jvm.PrimitiveValue):
        return value.primitive.name == 'long'
    return not -0x80000000 <= value <= 0xffffffff


def _long(color):
    return wrap(int(color), 64)


def _long_red(color):
    if color & 0x3f == 0:
        return Float32(f32(((color >> 48) & 0xff) / 255.0))
    return Float32(_half_to_float(color >> 48))


def _long_green(color):
    if color & 0x3f == 0:
        return Float32(f32(((color >> 40) & 0xff) / 255.0))
    return Float32(_half_to_float(color >> 32))


def _long_blue(color):
    if color & 0x3f == 0:
        return Float32(f32(((color >> 32) & 0xff) / 255.0))
    return Float32(_half_to_float(color >> 16))


def _long_alpha(color):
    if color & 0x3f == 0:
        return Float32(f32(((color >> 56) & 0xff) / 255.0))
    return Float32(f32(((color >> 6) & 0x3ff) / 1023.0))


def _long_color_space(color):
    return color_space_for_id(color & 0x3f)


def _int_components(color):
    color = int(color)
    return (Float32(f32(((color >> 16) & 0xff) / 255.0)), Float32(f32(((color >> 8) & 0xff) / 255.0)), Float32(f32((color & 0xff) / 255.0)),
            Float32(f32(((color >> 24) & 0xff) / 255.0)))


def _long_components(color):
    return _long_red(color), _long_green(color), _long_blue(color), _long_alpha(color)


def _rgb_luminance(color_space, red, green, blue):
    if color_space.getModel() is not Model.RGB:
        raise _exc('java.lang.IllegalArgumentException',
                   'The specified color must be encoded in an RGB color space. The supplied color space is ' + color_space.getModel().toString())
    eotf = color_space.getEotf()
    return _saturate(f32(0.2126 * eotf.applyAsDouble(red) + 0.7152 * eotf.applyAsDouble(green) + 0.0722 * eotf.applyAsDouble(blue)))


def _new_color(components, color_space):
    color = Color.__new__(Color)
    color._components = components
    color._color_space = color_space
    return color


def _pack(red, green, blue, alpha, color_space):
    red, green, blue, alpha = f32(red), f32(green), f32(blue), f32(alpha)
    if _require(color_space).isSrgb():
        return Long((_unit_argb(alpha, red, green, blue) & 0xffffffff) << 32)
    identifier = color_space.getId()
    if identifier == ColorSpace.MIN_ID:
        raise _exc('java.lang.IllegalArgumentException', 'Unknown color space, please use a color space returned by ColorSpace.get()')
    if color_space.getComponentCount() > 3:
        raise _exc('java.lang.IllegalArgumentException', 'The color space must use a color model with at most 3 components')
    quantized = _float_to_int(f32(f32(_float_max(0.0, _float_min(alpha, 1.0)) * 1023.0) + 0.5))
    return Long(_half(red) << 48 | _half(green) << 32 | _half(blue) << 16 | (quantized & 0x3ff) << 6 | identifier & 0x3f)


def _convert_with(red, green, blue, alpha, connector):
    converted = connector.transform(red, green, blue)
    return _pack(converted[0], converted[1], converted[2], alpha, connector.getDestination())


def _convert_between(red, green, blue, alpha, source, destination):
    return _convert_with(red, green, blue, alpha, ColorSpace.connect(source, destination))


def _red(color):
    if is_long_color(color):
        return _long_red(_long(color))
    return (int(color) >> 16) & 0xff


def _green(color):
    if is_long_color(color):
        return _long_green(_long(color))
    return (int(color) >> 8) & 0xff


def _blue(color):
    if is_long_color(color):
        return _long_blue(_long(color))
    return int(color) & 0xff


def _alpha(color):
    if is_long_color(color):
        return _long_alpha(_long(color))
    return (int(color) >> 24) & 0xff


def _luminance(color):
    if is_long_color(color):
        color = _long(color)
        return _rgb_luminance(_long_color_space(color), _long_red(color), _long_green(color), _long_blue(color))
    color = int(color)
    eotf = ColorSpace.get(Named.SRGB).getEotf()
    red = eotf.applyAsDouble(((color >> 16) & 0xff) / 255.0)
    green = eotf.applyAsDouble(((color >> 8) & 0xff) / 255.0)
    blue = eotf.applyAsDouble((color & 0xff) / 255.0)
    return Float32(f32(0.2126 * red + 0.7152 * green + 0.0722 * blue))


def _is_srgb(color):
    return _long_color_space(_long(color)).isSrgb()


def _is_wide_gamut(color):
    return _long_color_space(_long(color)).isWideGamut()


def _to_argb(color):
    color = _long(color)
    if color & 0x3f == 0:
        return _int32(color >> 32)
    red, green, blue, alpha = _long_components(color)
    converted = ColorSpace.connect(_long_color_space(color)).transform(red, green, blue)
    return _unit_argb(alpha, converted[0], converted[1], converted[2])


def _pack_static(*arguments):
    count = len(arguments)
    if count == 1:
        return Long((int(arguments[0]) & 0xffffffff) << 32)
    if count == 3:
        return _pack(arguments[0], arguments[1], arguments[2], 1.0, ColorSpace.get(Named.SRGB))
    if count == 4:
        return _pack(arguments[0], arguments[1], arguments[2], arguments[3], ColorSpace.get(Named.SRGB))
    if count == 5:
        return _pack(*arguments)
    raise TypeError('No overload of pack matches %d argument(s)' % count)


def _convert_static(*arguments):
    count = len(arguments)
    if count == 2:
        color, target = arguments
        if isinstance(target, Connector):
            red, green, blue, alpha = _long_components(_long(color))
            return _convert_with(red, green, blue, alpha, target)
        if is_long_color(color):
            color = _long(color)
            red, green, blue, alpha = _long_components(color)
            return _convert_between(red, green, blue, alpha, _long_color_space(color), target)
        red, green, blue, alpha = _int_components(color)
        return _convert_between(red, green, blue, alpha, ColorSpace.get(Named.SRGB), target)
    if count == 5:
        return _convert_with(*arguments)
    if count == 6:
        return _convert_between(*arguments)
    raise TypeError('No overload of convert matches %d argument(s)' % count)


class _StaticOrInstance(object):
    __slots__ = ('_static', '_instance', '_arity')

    def __init__(self, static, instance, arity):
        self._static = static
        self._instance = instance
        self._arity = arity

    def __get__(self, instance, owner):
        static, method, arity = self._static, self._instance, self._arity
        if instance is not None:
            bound = method.__get__(instance, owner)

            def invoke(*arguments):
                if len(arguments) == arity:
                    return bound(*arguments)
                return static(*arguments)
            return invoke

        def invoke_unbound(*arguments):
            if len(arguments) == arity + 1 and isinstance(arguments[0], owner):
                return method.__get__(arguments[0], owner)(*arguments[1:])
            return static(*arguments)
        return invoke_unbound


@java_class('android.graphics.Color')
class Color(JavaObject):
    BLACK = BLACK
    DKGRAY = DKGRAY
    GRAY = GRAY
    LTGRAY = LTGRAY
    WHITE = WHITE
    RED = RED
    GREEN = GREEN
    BLUE = BLUE
    YELLOW = YELLOW
    CYAN = CYAN
    MAGENTA = MAGENTA
    TRANSPARENT = TRANSPARENT

    def __init__(self):
        self._components = [Float32(0.0), Float32(0.0), Float32(0.0), Float32(1.0)]
        self._color_space = ColorSpace.get(Named.SRGB)

    def getColorSpace(self):
        return self._color_space

    def getModel(self):
        return self._color_space.getModel()

    def isWideGamut(self):
        return self._color_space.isWideGamut()

    def isSrgb(self):
        return self._color_space.isSrgb()

    def getComponentCount(self):
        return self._color_space.getComponentCount() + 1

    def pack(self):
        components = self._components
        return _pack(components[0], components[1], components[2], components[3], self._color_space)

    def convert(self, colorSpace):
        connector = ColorSpace.connect(self._color_space, colorSpace)
        color = list(self._components[:4])
        connector.transform(color)
        return _new_color(color, colorSpace)

    def toArgb(self):
        components = self._components
        if self._color_space.isSrgb():
            return _unit_argb(components[3], components[0], components[1], components[2])
        color = list(components[:4])
        ColorSpace.connect(self._color_space).transform(color)
        return _unit_argb(color[3], color[0], color[1], color[2])

    def red(self):
        return self._components[0]

    def green(self):
        return self._components[1]

    def blue(self):
        return self._components[2]

    def alpha(self):
        return self._components[-1]

    def getComponents(self, components=None):
        if components is None:
            return _float_array(self._components)
        if len(components) < len(self._components):
            raise _exc('java.lang.IllegalArgumentException', "The specified array's length must be at least %d" % len(self._components))
        for index, value in enumerate(self._components):
            components[index] = value
        return components

    def getComponent(self, component):
        component = int(component)
        if not 0 <= component < len(self._components):
            raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'length=%d; index=%d' % (len(self._components), component))
        return self._components[component]

    def luminance(self):
        components = self._components
        return _rgb_luminance(self._color_space, components[0], components[1], components[2])

    def equals(self, other):
        if self is other:
            return True
        if other is None or type(other) is not type(self):
            return False
        if len(self._components) != len(other._components):
            return False
        if any(_float_bits(left) != _float_bits(right) for left, right in zip(self._components, other._components)):
            return False
        return self._color_space.equals(other._color_space)

    def hashCode(self):
        result = 1
        for value in self._components:
            result = 31 * result + _float_bits(value)
        return _int32(31 * result + self._color_space.hashCode())

    def toString(self):
        return 'Color(' + ''.join(float_string(value) + ', ' for value in self._components) + self._color_space.getName() + ')'

    @staticmethod
    def colorSpace(color):
        return _long_color_space(_long(color))

    @staticmethod
    def isInColorSpace(color, colorSpace):
        return (_long(color) & 0x3f) == _require(colorSpace).getId()

    @staticmethod
    def valueOf(*arguments):
        count = len(arguments)
        if count == 1:
            color = arguments[0]
            if is_long_color(color):
                color = _long(color)
                return _new_color(list(_long_components(color)), _long_color_space(color))
            return _new_color(list(_int_components(color)), ColorSpace.get(Named.SRGB))
        if count == 2:
            components, color_space = arguments
            if components is None:
                raise _exc('java.lang.NullPointerException', 'Attempt to get length of null array')
            required = _require(color_space).getComponentCount() + 1
            if len(components) < required:
                raise _exc('java.lang.IllegalArgumentException', 'Received a component array of length %d but the color model requires %d (including alpha)' % (
                    len(components), required))
            return _new_color(_floats(components[:required]), color_space)
        if count == 3:
            return _new_color(_floats(arguments) + [Float32(1.0)], ColorSpace.get(Named.SRGB))
        if count == 4:
            return _new_color([_saturate(f32(value)) for value in arguments], ColorSpace.get(Named.SRGB))
        if count == 5:
            color_space = arguments[4]
            if _require(color_space).getComponentCount() > 3:
                raise _exc('java.lang.IllegalArgumentException', 'The specified color space must use a color model with at most 3 color components')
            return _new_color(_floats(arguments[:4]), color_space)
        raise TypeError('No overload of valueOf matches %d argument(s)' % count)

    @staticmethod
    def rgb(*arguments):
        if any(isinstance(value, float) for value in arguments):
            red, green, blue = (_unit_byte(value) for value in arguments)
            return _int32(0xff000000 | (red << 16) | (green << 8) | blue)
        red, green, blue = (int(value) for value in arguments)
        return _int32(0xff000000 | (red << 16) | (green << 8) | blue)

    @staticmethod
    def argb(*arguments):
        if any(isinstance(value, float) for value in arguments):
            return _unit_argb(*arguments)
        alpha, red, green, blue = (int(value) for value in arguments)
        return _int32((alpha << 24) | (red << 16) | (green << 8) | blue)

    @staticmethod
    def parseColor(text):
        if text is None:
            raise _exc('java.lang.NullPointerException')
        if text[:1] == '#':
            value = _parse_integer(text[1:], 16, 64)
            if len(text) == 7:
                value |= 0xff000000
            elif len(text) != 9:
                raise _exc('java.lang.IllegalArgumentException', 'Unknown color')
            return _int32(value)
        found = _NAMED.get(text.lower())
        if found is not None:
            return found
        raise _exc('java.lang.IllegalArgumentException', 'Unknown color')

    @staticmethod
    def RGBToHSV(red, green, blue, hsv):
        if len(hsv) < 3:
            raise _exc('java.lang.RuntimeException', '3 components required for hsv')
        values = rgb_to_hsv(int(red), int(green), int(blue))
        for index in range(3):
            hsv[index] = Float32(values[index])

    @staticmethod
    def colorToHSV(color, hsv):
        _alpha, red, green, blue = channels(color)
        Color.RGBToHSV(red, green, blue, hsv)

    @staticmethod
    def HSVToColor(first, hsv=_ABSENT):
        if hsv is _ABSENT:
            alpha, hsv = 0xff, first
        else:
            alpha = int(first)
        if hsv is None:
            raise _exc('java.lang.NullPointerException', 'Attempt to get length of null array')
        if len(hsv) < 3:
            raise _exc('java.lang.RuntimeException', '3 components required for hsv')
        return hsv_to_color(alpha, float(hsv[0]), float(hsv[1]), float(hsv[2]))


for _name, _static, _arity in (('red', _red, 0), ('green', _green, 0), ('blue', _blue, 0), ('alpha', _alpha, 0), ('luminance', _luminance, 0),
                               ('isSrgb', _is_srgb, 0), ('isWideGamut', _is_wide_gamut, 0), ('toArgb', _to_argb, 0), ('pack', _pack_static, 0),
                               ('convert', _convert_static, 1)):
    setattr(Color, _name, _StaticOrInstance(_static, Color.__dict__[_name], _arity))


def rgb_to_hsv(red, green, blue):
    minimum = min(red, green, blue)
    maximum = max(red, green, blue)
    delta = maximum - minimum
    value = f32(maximum / 255.0)
    if delta == 0:
        return 0.0, 0.0, value
    saturation = f32(delta / maximum)
    if red == maximum:
        hue = f32((green - blue) / delta)
    elif green == maximum:
        hue = f32(2.0 + f32((blue - red) / delta))
    else:
        hue = f32(4.0 + f32((red - green) / delta))
    hue = f32(hue * 60.0)
    if hue < 0:
        hue = f32(hue + 360.0)
    return hue, saturation, value


def hsv_to_color(alpha, hue, saturation, value):
    saturation = f32(min(1.0, max(0.0, saturation)))
    value = f32(min(1.0, max(0.0, value)))
    value_byte = _round(f32(value * 255.0))
    if abs(saturation) <= 1.0 / 4096:
        return argb(alpha, value_byte, value_byte, value_byte)
    position = 0.0 if hue < 0 or hue >= 360.0 else f32(f32(hue) / 60.0)
    whole = math.floor(position)
    fraction = f32(position - whole)
    p = _round(f32(f32(f32(1.0 - saturation) * value) * 255.0))
    q = _round(f32(f32(f32(1.0 - f32(saturation * fraction)) * value) * 255.0))
    t = _round(f32(f32(f32(1.0 - f32(saturation * f32(1.0 - fraction))) * value) * 255.0))
    sector = int(whole)
    if sector == 0:
        red, green, blue = value_byte, t, p
    elif sector == 1:
        red, green, blue = q, value_byte, p
    elif sector == 2:
        red, green, blue = p, value_byte, t
    elif sector == 3:
        red, green, blue = p, q, value_byte
    elif sector == 4:
        red, green, blue = t, p, value_byte
    else:
        red, green, blue = value_byte, p, q
    return argb(alpha, red, green, blue)


def _copy_floats(source):
    if source is None:
        raise _exc('java.lang.NullPointerException', 'src == null')
    if len(source) < 20:
        raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'src.length=%d srcPos=0 dst.length=20 dstPos=0 length=20' % len(source))
    return [f32(source[index]) for index in range(20)]


@java_class('android.graphics.ColorMatrix')
class ColorMatrix(JavaObject):
    def __init__(self, *source):
        self._array = jvm.array_type('float')(20)
        if not source:
            self.reset()
        else:
            self.set(source[0])

    def getArray(self):
        return self._array

    def values(self):
        return [float(value) for value in self._array]

    def _store(self, values):
        array = self._array
        for index in range(20):
            array[index] = values[index]

    def reset(self):
        values = [0.0] * 20
        values[0] = values[6] = values[12] = values[18] = 1.0
        self._store(values)

    def set(self, source):
        if isinstance(source, ColorMatrix):
            self._store(list(source._array))
            return
        self._store(_copy_floats(source))

    def setScale(self, red, green, blue, alpha):
        array = self._array
        for index in range(19, 0, -1):
            array[index] = 0.0
        array[0] = f32(red)
        array[6] = f32(green)
        array[12] = f32(blue)
        array[18] = f32(alpha)

    def setRotate(self, axis, degrees):
        self.reset()
        radians = float(f32(degrees)) * math.pi / 180.0
        cosine = f32(math.cos(radians))
        sine = f32(math.sin(radians))
        axis = int(axis)
        array = self._array
        if axis == 0:
            array[6] = array[12] = cosine
            array[7] = sine
            array[11] = -sine
        elif axis == 1:
            array[0] = array[12] = cosine
            array[2] = -sine
            array[10] = sine
        elif axis == 2:
            array[0] = array[6] = cosine
            array[1] = sine
            array[5] = -sine
        else:
            raise _exc('java.lang.RuntimeException')

    def setConcat(self, first, second):
        if first is None or second is None:
            raise _exc('java.lang.NullPointerException', "Attempt to read from field 'float[] android.graphics.ColorMatrix.mArray' on a null object reference")
        a = [float(value) for value in first._array]
        b = [float(value) for value in second._array]
        result = []
        for row in range(0, 20, 5):
            for column in range(4):
                total = f32(a[row] * b[column])
                total = f32(total + f32(a[row + 1] * b[column + 5]))
                total = f32(total + f32(a[row + 2] * b[column + 10]))
                total = f32(total + f32(a[row + 3] * b[column + 15]))
                result.append(total)
            total = f32(a[row] * b[4])
            total = f32(total + f32(a[row + 1] * b[9]))
            total = f32(total + f32(a[row + 2] * b[14]))
            total = f32(total + f32(a[row + 3] * b[19]))
            result.append(f32(total + a[row + 4]))
        self._store(result)

    def preConcat(self, prematrix):
        self.setConcat(self, prematrix)

    def postConcat(self, postmatrix):
        self.setConcat(postmatrix, self)

    def setSaturation(self, saturation):
        self.reset()
        saturation = f32(saturation)
        inverse = f32(1.0 - saturation)
        red = f32(f32(0.213) * inverse)
        green = f32(f32(0.715) * inverse)
        blue = f32(f32(0.072) * inverse)
        array = self._array
        array[0], array[1], array[2] = f32(red + saturation), green, blue
        array[5], array[6], array[7] = red, f32(green + saturation), blue
        array[10], array[11], array[12] = red, green, f32(blue + saturation)

    def setRGB2YUV(self):
        self.reset()
        array = self._array
        array[0], array[1], array[2] = 0.299, 0.587, 0.114
        array[5], array[6], array[7] = -0.16874, -0.33126, 0.5
        array[10], array[11], array[12] = 0.5, -0.41869, -0.08131

    def setYUV2RGB(self):
        self.reset()
        array = self._array
        array[2] = 1.402
        array[5], array[6], array[7] = 1.0, -0.34414, -0.71414
        array[10], array[11], array[12] = 1.0, 1.772, 0.0

    def equals(self, other):
        if not isinstance(other, ColorMatrix):
            return False
        return all(float(left) == float(right) for left, right in zip(self._array, other._array))


@java_class('android.graphics.PorterDuff$Mode')
class PorterDuffMode(Enum):
    pass


define_enum(PorterDuffMode, ('CLEAR', 'SRC', 'DST', 'SRC_OVER', 'DST_OVER', 'SRC_IN', 'DST_IN', 'SRC_OUT', 'DST_OUT', 'SRC_ATOP', 'DST_ATOP', 'XOR',
                             'DARKEN', 'LIGHTEN', 'MULTIPLY', 'SCREEN', 'ADD', 'OVERLAY'))
for _mode, _native in zip(PorterDuffMode.values(), (0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 16, 17, 13, 14, 12, 15)):
    _mode.nativeInt = _native
_PORTER_DUFF_BY_NATIVE = {constant.nativeInt: constant for constant in PorterDuffMode.values()}


@java_class('android.graphics.PorterDuff')
class PorterDuff(JavaObject):
    Mode = PorterDuffMode

    @staticmethod
    def modeToInt(mode):
        if mode is None:
            raise _exc('java.lang.NullPointerException', "Attempt to read from field 'int android.graphics.PorterDuff$Mode.nativeInt' on a null object reference")
        return mode.nativeInt

    @staticmethod
    def intToMode(value):
        return _PORTER_DUFF_BY_NATIVE.get(int(value), PorterDuffMode.CLEAR)


@java_class('android.graphics.Xfermode')
class Xfermode(JavaObject):
    pass


@java_class('android.graphics.PorterDuffXfermode')
class PorterDuffXfermode(Xfermode):
    DEFAULT = PorterDuffMode.SRC_OVER.nativeInt

    def __init__(self, *arguments):
        self.porterDuffMode = PorterDuffXfermode.DEFAULT
        if arguments:
            mode = arguments[0]
            if mode is None:
                raise _exc('java.lang.NullPointerException', "Attempt to read from field 'int android.graphics.PorterDuff$Mode.nativeInt' on a null object reference")
            self.porterDuffMode = mode.nativeInt


@java_class('android.graphics.BlendMode')
class BlendMode(Enum):
    def getXfermode(self):
        return self.mXfermode

    @staticmethod
    def fromValue(value):
        return _BLEND_BY_NATIVE.get(int(value))

    @staticmethod
    def toValue(mode):
        if mode is None:
            raise _exc('java.lang.NullPointerException', "Attempt to invoke virtual method 'android.graphics.PorterDuffXfermode android.graphics.BlendMode.getXfermode()' on a null object reference")
        return mode.getXfermode().porterDuffMode

    @staticmethod
    def blendModeToPorterDuffMode(mode):
        if mode is None:
            return None
        return _BLEND_TO_PORTER_DUFF.get(mode.name())


define_enum(BlendMode, ('CLEAR', 'SRC', 'DST', 'SRC_OVER', 'DST_OVER', 'SRC_IN', 'DST_IN', 'SRC_OUT', 'DST_OUT', 'SRC_ATOP', 'DST_ATOP', 'XOR', 'PLUS',
                        'MODULATE', 'SCREEN', 'OVERLAY', 'DARKEN', 'LIGHTEN', 'COLOR_DODGE', 'COLOR_BURN', 'HARD_LIGHT', 'SOFT_LIGHT', 'DIFFERENCE',
                        'EXCLUSION', 'MULTIPLY', 'HUE', 'SATURATION', 'COLOR', 'LUMINOSITY'))
for _blend in BlendMode.values():
    _blend.mXfermode = PorterDuffXfermode()
    _blend.mXfermode.porterDuffMode = _blend.ordinal()
_BLEND_BY_NATIVE = {constant.ordinal(): constant for constant in BlendMode.values()}
_BLEND_TO_PORTER_DUFF = {'CLEAR': PorterDuffMode.CLEAR, 'SRC': PorterDuffMode.SRC, 'DST': PorterDuffMode.DST, 'SRC_OVER': PorterDuffMode.SRC_OVER,
                         'DST_OVER': PorterDuffMode.DST_OVER, 'SRC_IN': PorterDuffMode.SRC_IN, 'DST_IN': PorterDuffMode.DST_IN,
                         'SRC_OUT': PorterDuffMode.SRC_OUT, 'DST_OUT': PorterDuffMode.DST_OUT, 'SRC_ATOP': PorterDuffMode.SRC_ATOP,
                         'DST_ATOP': PorterDuffMode.DST_ATOP, 'XOR': PorterDuffMode.XOR, 'DARKEN': PorterDuffMode.DARKEN,
                         'LIGHTEN': PorterDuffMode.LIGHTEN, 'MODULATE': PorterDuffMode.MULTIPLY, 'SCREEN': PorterDuffMode.SCREEN,
                         'PLUS': PorterDuffMode.ADD, 'OVERLAY': PorterDuffMode.OVERLAY}


def native_mode(mode):
    if isinstance(mode, BlendMode):
        return mode.getXfermode().porterDuffMode
    return mode.nativeInt


def blend_mode_from_native(value):
    return BlendMode.fromValue(value)


def porter_duff_from_native(value):
    return _PORTER_DUFF_BY_NATIVE.get(int(value))


def blend_xfermode(mode):
    return mode.getXfermode()


def xfermode_mode(xfermode):
    if isinstance(xfermode, PorterDuffXfermode):
        return xfermode.porterDuffMode
    return PorterDuffXfermode.DEFAULT


@java_class('android.graphics.ColorFilter')
class ColorFilter(JavaObject):
    def pipeline(self):
        return ()

    def filter_color(self, color):
        return native.filter_color(int(color), self.pipeline())


def _mode_filter(color, mode_value):
    return (('mode', jcollections._int32(color), mode_value),)


@java_class('android.graphics.PorterDuffColorFilter')
class PorterDuffColorFilter(ColorFilter):
    def __init__(self, color, mode):
        self.mColor = _int32(color)
        self.mMode = mode

    def getColor(self):
        return self.mColor

    def getMode(self):
        return self.mMode

    def pipeline(self):
        return _mode_filter(self.mColor, PorterDuff.modeToInt(self.mMode))

    def equals(self, other):
        if self is other:
            return True
        if other is None or type(other) is not type(self):
            return False
        return self.mColor == other.mColor and self.mMode.nativeInt == other.mMode.nativeInt

    def hashCode(self):
        return _int32(31 * self.mMode.hashCode() + self.mColor)


@java_class('android.graphics.BlendModeColorFilter')
class BlendModeColorFilter(ColorFilter):
    def __init__(self, color, mode):
        self.mColor = _int32(color)
        self.mMode = mode

    def getColor(self):
        return self.mColor

    def getMode(self):
        return self.mMode

    def pipeline(self):
        return _mode_filter(self.mColor, BlendMode.toValue(self.mMode))

    def equals(self, other):
        if self is other:
            return True
        if other is None or type(other) is not type(self):
            return False
        return other.mMode is self.mMode

    def hashCode(self):
        return _int32(31 * self.mMode.hashCode() + self.mColor)


def _unit(byte):
    return float(f32(byte * f32(1.0 / 255)))


@java_class('android.graphics.LightingColorFilter')
class LightingColorFilter(ColorFilter):
    def __init__(self, multiply, add):
        self.mMul = _int32(multiply)
        self.mAdd = _int32(add)

    def getColorMultiply(self):
        return self.mMul

    def getColorAdd(self):
        return self.mAdd

    def setColorMultiply(self, value):
        value = _int32(value)
        if self.mMul != value:
            self.mMul = value

    def setColorAdd(self, value):
        value = _int32(value)
        if self.mAdd != value:
            self.mAdd = value

    def pipeline(self):
        if not (self.mAdd & 0x00ffffff):
            return _mode_filter(self.mMul | -16777216, BlendMode.MODULATE.ordinal())
        mr, mg, mb = channels(self.mMul)[1:]
        ar, ag, ab = channels(self.mAdd)[1:]
        return (('matrix', (_unit(mr), 0.0, 0.0, 0.0, float(ar), 0.0, _unit(mg), 0.0, 0.0, float(ag), 0.0, 0.0, _unit(mb), 0.0, float(ab),
                            0.0, 0.0, 0.0, 1.0, 0.0)),)


@java_class('android.graphics.ColorMatrixColorFilter')
class ColorMatrixColorFilter(ColorFilter):
    def __init__(self, source):
        self.mMatrix = ColorMatrix()
        if isinstance(source, ColorMatrix):
            self.mMatrix.set(source)
            return
        if source is None:
            raise _exc('java.lang.NullPointerException', "Attempt to get length of null array")
        if len(source) < 20:
            raise _exc('java.lang.ArrayIndexOutOfBoundsException')
        self.mMatrix.set(source)

    def getColorMatrix(self, target):
        if target is None:
            raise _exc('java.lang.NullPointerException', "Attempt to invoke virtual method 'void android.graphics.ColorMatrix.set(android.graphics.ColorMatrix)' on a null object reference")
        target.set(self.mMatrix)

    def setColorMatrix(self, matrix):
        if matrix is None:
            self.mMatrix.reset()
        else:
            self.mMatrix.set(matrix)

    def setColorMatrixArray(self, array):
        if array is None:
            self.mMatrix.reset()
        else:
            if len(array) < 20:
                raise _exc('java.lang.ArrayIndexOutOfBoundsException')
            self.mMatrix.set(array)

    def pipeline(self):
        return (('matrix', tuple(self.mMatrix.values())),)


class ComposedColorFilter(ColorFilter):
    def __init__(self, outer, inner):
        self.outer = outer
        self.inner = inner

    def pipeline(self):
        return self.inner.pipeline() + self.outer.pipeline()


@java_class('android.graphics.MaskFilter')
class MaskFilter(JavaObject):
    pass


@java_class('android.graphics.BlurMaskFilter$Blur')
class Blur(Enum):
    pass


define_enum(Blur, ('NORMAL', 'SOLID', 'OUTER', 'INNER'))
for _blur in Blur.values():
    _blur.native_int = _blur.ordinal()


def blur_sigma(radius):
    radius = f32(radius)
    return f32(f32(f32(0.57735) * radius) + f32(0.5)) if radius > 0 else 0.0


@java_class('android.graphics.BlurMaskFilter')
class BlurMaskFilter(MaskFilter):
    Blur = Blur

    def __init__(self, radius, style):
        if style is None:
            raise _exc('java.lang.NullPointerException', "Attempt to read from field 'int android.graphics.BlurMaskFilter$Blur.native_int' on a null object reference")
        sigma = blur_sigma(radius)
        if not (sigma > 0 and math.isfinite(sigma)):
            raise _exc('java.lang.IllegalArgumentException')
        self.sigma = sigma
        self.style = style

    def margin(self):
        return int(math.ceil(3.0 * self.sigma))


@java_class('android.graphics.EmbossMaskFilter')
class EmbossMaskFilter(MaskFilter):
    def __init__(self, direction, ambient, specular, blur_radius):
        if direction is None:
            raise _exc('java.lang.NullPointerException', 'Attempt to get length of null array')
        if len(direction) < 3:
            raise _exc('java.lang.ArrayIndexOutOfBoundsException')
        values = [float(f32(direction[index])) for index in range(3)]
        sigma = blur_sigma(blur_radius)
        magnitude = f32(f32(f32(values[0] * values[0]) + f32(values[1] * values[1])) + f32(values[2] * values[2]))
        if not (sigma > 0 and math.isfinite(sigma)) or not (magnitude > 0 and math.isfinite(magnitude)):
            raise _exc('java.lang.IllegalArgumentException')
        self.direction = tuple(values)
        self.ambient = f32(ambient)
        self.specular = f32(specular)
        self.sigma = sigma

    def margin(self):
        return int(math.ceil(3.0 * self.sigma))


@java_class('android.graphics.DrawFilter')
class DrawFilter(JavaObject):
    def __init__(self):
        self.mNativeInt = 0


@java_class('android.graphics.PaintFlagsDrawFilter')
class PaintFlagsDrawFilter(DrawFilter):
    def __init__(self, clear_bits, set_bits):
        DrawFilter.__init__(self)
        self.clearBits = int(clear_bits) & 0xffff
        self.setBits = int(set_bits) & 0xffff
        self.mNativeInt = id(self) if (int(clear_bits) | int(set_bits)) else 0

    def apply(self, flags):
        return (int(flags) & ~self.clearBits) | self.setBits
