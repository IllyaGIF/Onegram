import math

from onegram import jcollections, jvm
from onegram.emulation import java_io, java_lang, java_lang_core
from onegram.emulation.java_lang_core import Cloneable, Float32, Math, _Dual, utf16, value_string
from onegram.jcollections import _exc, _int32, jequals, jhash
from onegram.jvm import JavaObject, float32, java_class, java_interface


def _density():
    from onegram.native import native_views, uikit
    return uikit.screen_scale() if native_views.available() else 2.0


def _screen_points():
    from onegram.native import native_views, uikit
    return uikit.screen_size_points() if native_views.available() else (320.0, 480.0)


def _f32(value):
    return Float32(float32(value))


def _f2i(value):
    return Math._to_int(float(value), 32)


def _int64(value):
    return java_lang_core.wrap(value, 64)


def _hex(value):
    return '%x' % (int(value) & 0xffffffff)


@java_class('android.util.DisplayMetrics')
class DisplayMetrics(JavaObject):
    DENSITY_LOW = 120
    DENSITY_140 = 140
    DENSITY_MEDIUM = 160
    DENSITY_180 = 180
    DENSITY_200 = 200
    DENSITY_TV = 213
    DENSITY_220 = 220
    DENSITY_HIGH = 240
    DENSITY_260 = 260
    DENSITY_280 = 280
    DENSITY_300 = 300
    DENSITY_XHIGH = 320
    DENSITY_340 = 340
    DENSITY_360 = 360
    DENSITY_400 = 400
    DENSITY_420 = 420
    DENSITY_440 = 440
    DENSITY_450 = 450
    DENSITY_XXHIGH = 480
    DENSITY_520 = 520
    DENSITY_560 = 560
    DENSITY_600 = 600
    DENSITY_XXXHIGH = 640
    DENSITY_DEFAULT = DENSITY_MEDIUM
    DENSITY_DEFAULT_SCALE = _f32(float32(1.0) / DENSITY_MEDIUM)
    DENSITY_DEVICE = int(160 * _density())
    DENSITY_DEVICE_STABLE = DENSITY_DEVICE

    def __init__(self):
        density = _density()
        width, height = _screen_points()
        self.widthPixels = int(round(width * density))
        self.heightPixels = int(round(height * density))
        self.density = _f32(density)
        self.densityDpi = int(160 * density)
        self.scaledDensity = self.density
        self.fontScaleConverter = None
        self.xdpi = _f32(163.0 * density)
        self.ydpi = _f32(163.0 * density)
        self.noncompatWidthPixels = self.widthPixels
        self.noncompatHeightPixels = self.heightPixels
        self.noncompatDensity = self.density
        self.noncompatDensityDpi = self.densityDpi
        self.noncompatScaledDensity = self.scaledDensity
        self.noncompatXdpi = self.xdpi
        self.noncompatYdpi = self.ydpi

    def setTo(self, other):
        if self is other:
            return
        self.widthPixels = other.widthPixels
        self.heightPixels = other.heightPixels
        self.density = other.density
        self.densityDpi = other.densityDpi
        self.scaledDensity = other.scaledDensity
        self.xdpi = other.xdpi
        self.ydpi = other.ydpi
        self.noncompatWidthPixels = other.noncompatWidthPixels
        self.noncompatHeightPixels = other.noncompatHeightPixels
        self.noncompatDensity = other.noncompatDensity
        self.noncompatDensityDpi = other.noncompatDensityDpi
        self.noncompatScaledDensity = other.noncompatScaledDensity
        self.noncompatXdpi = other.noncompatXdpi
        self.noncompatYdpi = other.noncompatYdpi
        self.fontScaleConverter = other.fontScaleConverter

    def setToDefaults(self):
        device = DisplayMetrics.DENSITY_DEVICE
        self.widthPixels = 0
        self.heightPixels = 0
        self.density = _f32(device / float32(DisplayMetrics.DENSITY_DEFAULT))
        self.densityDpi = device
        self.scaledDensity = self.density
        self.xdpi = _f32(device)
        self.ydpi = _f32(device)
        self.noncompatWidthPixels = self.widthPixels
        self.noncompatHeightPixels = self.heightPixels
        self.noncompatDensity = self.density
        self.noncompatDensityDpi = self.densityDpi
        self.noncompatScaledDensity = self.scaledDensity
        self.noncompatXdpi = self.xdpi
        self.noncompatYdpi = self.ydpi
        self.fontScaleConverter = None

    def equals(self, other):
        if not isinstance(other, DisplayMetrics):
            return False
        return self.equalsPhysical(other) and self.scaledDensity == other.scaledDensity and self.noncompatScaledDensity == other.noncompatScaledDensity

    def equalsPhysical(self, other):
        return (other is not None and self.widthPixels == other.widthPixels and self.heightPixels == other.heightPixels
                and self.density == other.density and self.densityDpi == other.densityDpi and self.xdpi == other.xdpi
                and self.ydpi == other.ydpi and self.noncompatWidthPixels == other.noncompatWidthPixels
                and self.noncompatHeightPixels == other.noncompatHeightPixels and self.noncompatDensity == other.noncompatDensity
                and self.noncompatDensityDpi == other.noncompatDensityDpi and self.noncompatXdpi == other.noncompatXdpi
                and self.noncompatYdpi == other.noncompatYdpi)

    def hashCode(self):
        return _int32(int(self.widthPixels) * int(self.heightPixels) * int(self.densityDpi))

    def toString(self):
        return 'DisplayMetrics{density=%s, width=%d, height=%d, scaledDensity=%s, xdpi=%s, ydpi=%s}' % (
            java_lang_core.float_string(self.density), self.widthPixels, self.heightPixels, java_lang_core.float_string(self.scaledDensity),
            java_lang_core.float_string(self.xdpi), java_lang_core.float_string(self.ydpi))


_MANTISSA_MULT = float32(1.0 / (1 << 8))
_RADIX_MULTS = (_MANTISSA_MULT, float32(float32(1.0 / (1 << 7)) * _MANTISSA_MULT), float32(float32(1.0 / (1 << 15)) * _MANTISSA_MULT),
                float32(float32(1.0 / (1 << 23)) * _MANTISSA_MULT))
_INCHES_PER_PT = float32(1.0 / 72)
_INCHES_PER_MM = float32(1.0 / float32(25.4))
_DIMENSION_UNIT_STRS = ('px', 'dip', 'sp', 'pt', 'in', 'mm')
_FRACTION_UNIT_STRS = ('%', '%p')


def _java_round(value):
    value = float(value)
    if value != value:
        return 0
    return Math._to_int(float(math.floor(value + 0.5)), 32) if math.isfinite(value) else Math._to_int(value, 32)


def _units_suffix(names, data):
    index = (data >> TypedValue.COMPLEX_UNIT_SHIFT) & TypedValue.COMPLEX_UNIT_MASK
    if index >= len(names):
        raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'length=%d; index=%d' % (len(names), index))
    return names[index]


def _coerce_to_string(kind, data):
    kind = _int32(kind)
    data = _int32(data)
    if kind == TypedValue.TYPE_NULL:
        return None
    if kind == TypedValue.TYPE_REFERENCE:
        return '@%d' % data
    if kind == TypedValue.TYPE_ATTRIBUTE:
        return '?%d' % data
    if kind == TypedValue.TYPE_FLOAT:
        return java_lang_core.float_string(java_lang_core.Float.intBitsToFloat(data))
    if kind == TypedValue.TYPE_DIMENSION:
        return java_lang_core.float_string(TypedValue.complexToFloat(data)) + _units_suffix(_DIMENSION_UNIT_STRS, data)
    if kind == TypedValue.TYPE_FRACTION:
        return java_lang_core.float_string(float32(TypedValue.complexToFloat(data) * float32(100))) + _units_suffix(_FRACTION_UNIT_STRS, data)
    if kind == TypedValue.TYPE_INT_HEX:
        return '0x' + _hex(data)
    if kind == TypedValue.TYPE_INT_BOOLEAN:
        return 'true' if data != 0 else 'false'
    if TypedValue.TYPE_FIRST_COLOR_INT <= kind <= TypedValue.TYPE_LAST_COLOR_INT:
        return '#' + _hex(data)
    if TypedValue.TYPE_FIRST_INT <= kind <= TypedValue.TYPE_LAST_INT:
        return str(data)
    return None


def _coerce_value_to_string(value):
    if value.type == TypedValue.TYPE_STRING:
        return value.string
    return _coerce_to_string(value.type, value.data)


@java_class('android.util.TypedValue')
class TypedValue(JavaObject):
    TYPE_NULL = 0x00
    TYPE_REFERENCE = 0x01
    TYPE_ATTRIBUTE = 0x02
    TYPE_STRING = 0x03
    TYPE_FLOAT = 0x04
    TYPE_DIMENSION = 0x05
    TYPE_FRACTION = 0x06
    TYPE_FIRST_INT = 0x10
    TYPE_INT_DEC = 0x10
    TYPE_INT_HEX = 0x11
    TYPE_INT_BOOLEAN = 0x12
    TYPE_FIRST_COLOR_INT = 0x1c
    TYPE_INT_COLOR_ARGB8 = 0x1c
    TYPE_INT_COLOR_RGB8 = 0x1d
    TYPE_INT_COLOR_ARGB4 = 0x1e
    TYPE_INT_COLOR_RGB4 = 0x1f
    TYPE_LAST_COLOR_INT = 0x1f
    TYPE_LAST_INT = 0x1f
    COMPLEX_UNIT_SHIFT = 0
    COMPLEX_UNIT_MASK = 0xf
    COMPLEX_UNIT_PX = 0
    COMPLEX_UNIT_DIP = 1
    COMPLEX_UNIT_SP = 2
    COMPLEX_UNIT_PT = 3
    COMPLEX_UNIT_IN = 4
    COMPLEX_UNIT_MM = 5
    COMPLEX_UNIT_FRACTION = 0
    COMPLEX_UNIT_FRACTION_PARENT = 1
    COMPLEX_RADIX_SHIFT = 4
    COMPLEX_RADIX_MASK = 0x3
    COMPLEX_RADIX_23p0 = 0
    COMPLEX_RADIX_16p7 = 1
    COMPLEX_RADIX_8p15 = 2
    COMPLEX_RADIX_0p23 = 3
    COMPLEX_MANTISSA_SHIFT = 8
    COMPLEX_MANTISSA_MASK = 0xffffff
    DATA_NULL_UNDEFINED = 0
    DATA_NULL_EMPTY = 1
    DENSITY_DEFAULT = 0
    DENSITY_NONE = 0xffff

    coerceToString = _Dual(_coerce_to_string, _coerce_value_to_string)

    def __init__(self):
        self.type = 0
        self.string = None
        self.data = 0
        self.assetCookie = 0
        self.resourceId = 0
        self.changingConfigurations = -1
        self.density = 0
        self.sourceResourceId = 0

    def getFloat(self):
        return java_lang_core.Float.intBitsToFloat(self.data)

    def isColorType(self):
        return TypedValue.TYPE_FIRST_COLOR_INT <= self.type <= TypedValue.TYPE_LAST_COLOR_INT

    @staticmethod
    def complexToFloat(complex_value):
        complex_value = _int32(int(complex_value))
        mantissa = _int32(complex_value & (TypedValue.COMPLEX_MANTISSA_MASK << TypedValue.COMPLEX_MANTISSA_SHIFT))
        radix = _RADIX_MULTS[(complex_value >> TypedValue.COMPLEX_RADIX_SHIFT) & TypedValue.COMPLEX_RADIX_MASK]
        return _f32(float32(mantissa) * radix)

    @staticmethod
    def complexToDimension(data, metrics):
        return TypedValue.applyDimension((int(data) >> TypedValue.COMPLEX_UNIT_SHIFT) & TypedValue.COMPLEX_UNIT_MASK,
                                         TypedValue.complexToFloat(data), metrics)

    @staticmethod
    def complexToDimensionPixelOffset(data, metrics):
        return _f2i(TypedValue.applyDimension((int(data) >> TypedValue.COMPLEX_UNIT_SHIFT) & TypedValue.COMPLEX_UNIT_MASK,
                                              TypedValue.complexToFloat(data), metrics))

    @staticmethod
    def complexToDimensionPixelSize(data, metrics):
        value = TypedValue.complexToFloat(data)
        dimension = TypedValue.applyDimension((int(data) >> TypedValue.COMPLEX_UNIT_SHIFT) & TypedValue.COMPLEX_UNIT_MASK, value, metrics)
        result = _f2i(float32(dimension + float32(0.5)) if dimension >= 0 else float32(dimension - float32(0.5)))
        if result != 0:
            return result
        if value == 0:
            return 0
        if value > 0:
            return 1
        return -1

    @staticmethod
    def complexToDimensionNoisy(data, metrics):
        return TypedValue.complexToDimension(data, metrics)

    def getComplexUnit(self):
        return TypedValue.getUnitFromComplexDimension(self.data)

    @staticmethod
    def getUnitFromComplexDimension(complex_dimension):
        return TypedValue.COMPLEX_UNIT_MASK & (int(complex_dimension) >> TypedValue.COMPLEX_UNIT_SHIFT)

    @staticmethod
    def applyDimension(unit, value, metrics):
        unit = int(unit)
        value = float32(value)
        if unit == TypedValue.COMPLEX_UNIT_PX:
            return _f32(value)
        if unit == TypedValue.COMPLEX_UNIT_DIP:
            return _f32(value * float32(metrics.density))
        if unit == TypedValue.COMPLEX_UNIT_SP:
            converter = metrics.fontScaleConverter
            if converter is not None:
                return TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, converter.convertSpToDp(value), metrics)
            return _f32(value * float32(metrics.scaledDensity))
        if unit == TypedValue.COMPLEX_UNIT_PT:
            return _f32(float32(value * float32(metrics.xdpi)) * _INCHES_PER_PT)
        if unit == TypedValue.COMPLEX_UNIT_IN:
            return _f32(value * float32(metrics.xdpi))
        if unit == TypedValue.COMPLEX_UNIT_MM:
            return _f32(float32(value * float32(metrics.xdpi)) * _INCHES_PER_MM)
        return _f32(0.0)

    @staticmethod
    def deriveDimension(unit, pixel_value, metrics):
        unit = int(unit)
        pixel_value = float32(pixel_value)
        if unit == TypedValue.COMPLEX_UNIT_PX:
            return _f32(pixel_value)
        if unit == TypedValue.COMPLEX_UNIT_DIP:
            density = float32(metrics.density)
            return _f32(0.0) if density == 0 else _f32(pixel_value / density)
        if unit == TypedValue.COMPLEX_UNIT_SP:
            converter = metrics.fontScaleConverter
            if converter is not None:
                return _f32(converter.convertDpToSp(TypedValue.deriveDimension(TypedValue.COMPLEX_UNIT_DIP, pixel_value, metrics)))
            scaled = float32(metrics.scaledDensity)
            return _f32(0.0) if scaled == 0 else _f32(pixel_value / scaled)
        if unit in (TypedValue.COMPLEX_UNIT_PT, TypedValue.COMPLEX_UNIT_IN, TypedValue.COMPLEX_UNIT_MM):
            xdpi = float32(metrics.xdpi)
            if xdpi == 0:
                return _f32(0.0)
            inches = float32(pixel_value / xdpi)
            if unit == TypedValue.COMPLEX_UNIT_IN:
                return _f32(inches)
            return _f32(inches / (_INCHES_PER_PT if unit == TypedValue.COMPLEX_UNIT_PT else _INCHES_PER_MM))
        raise _exc('java.lang.IllegalArgumentException', 'Invalid unitToConvertTo %d' % unit)

    @staticmethod
    def convertPixelsToDimension(unit, pixel_value, metrics):
        return TypedValue.deriveDimension(unit, pixel_value, metrics)

    @staticmethod
    def convertDimensionToPixels(unit, value, metrics):
        return TypedValue.applyDimension(unit, value, metrics)

    def getDimension(self, metrics):
        return TypedValue.complexToDimension(self.data, metrics)

    @staticmethod
    def _create_complex(mantissa, radix):
        if mantissa < -0x800000 or mantissa >= 0x800000:
            raise _exc('java.lang.IllegalArgumentException', 'Magnitude of mantissa is too large: %d' % mantissa)
        if radix < TypedValue.COMPLEX_RADIX_23p0 or radix > TypedValue.COMPLEX_RADIX_0p23:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid radix: %d' % radix)
        return _int32(((mantissa & TypedValue.COMPLEX_MANTISSA_MASK) << TypedValue.COMPLEX_MANTISSA_SHIFT) | (radix << TypedValue.COMPLEX_RADIX_SHIFT))

    @staticmethod
    def intToComplex(value):
        value = _int32(int(value))
        if value < -0x800000 or value >= 0x800000:
            raise _exc('java.lang.IllegalArgumentException', 'Magnitude of the value is too large: %d' % value)
        return TypedValue._create_complex(value, TypedValue.COMPLEX_RADIX_23p0)

    @staticmethod
    def floatToComplex(value):
        value = float32(value)
        if value < float32(float32(-0x800000) - float32(0.5)) or value >= float32(float32(0x800000) - float32(0.5)):
            raise _exc('java.lang.IllegalArgumentException', 'Magnitude of the value is too large: ' + java_lang_core.float_string(value))
        try:
            if value == float32(_f2i(value)):
                return TypedValue._create_complex(_f2i(value), TypedValue.COMPLEX_RADIX_23p0)
            magnitude = abs(value)
            if magnitude < 1.0:
                return TypedValue._create_complex(_java_round(float32(value * (1 << 23))), TypedValue.COMPLEX_RADIX_0p23)
            if magnitude < float32(1 << 8):
                return TypedValue._create_complex(_java_round(float32(value * (1 << 15))), TypedValue.COMPLEX_RADIX_8p15)
            if magnitude < float32(1 << 16):
                return TypedValue._create_complex(_java_round(float32(value * (1 << 7))), TypedValue.COMPLEX_RADIX_16p7)
            return TypedValue._create_complex(_java_round(value), TypedValue.COMPLEX_RADIX_23p0)
        except java_lang.IllegalArgumentException as error:
            raise java_lang.IllegalArgumentException('Unable to convert value to complex: ' + java_lang_core.float_string(value), error)

    @staticmethod
    def createComplexDimension(value, units):
        units = int(units)
        if units < TypedValue.COMPLEX_UNIT_PX or units > TypedValue.COMPLEX_UNIT_MM:
            raise _exc('java.lang.IllegalArgumentException', 'Must be a valid COMPLEX_UNIT_*: %d' % units)
        if isinstance(value, float):
            return TypedValue.floatToComplex(value) | units
        return TypedValue.intToComplex(value) | units

    @staticmethod
    def complexToFraction(data, base, pbase):
        unit = (int(data) >> TypedValue.COMPLEX_UNIT_SHIFT) & TypedValue.COMPLEX_UNIT_MASK
        if unit == TypedValue.COMPLEX_UNIT_FRACTION:
            return _f32(TypedValue.complexToFloat(data) * float32(base))
        if unit == TypedValue.COMPLEX_UNIT_FRACTION_PARENT:
            return _f32(TypedValue.complexToFloat(data) * float32(pbase))
        return _f32(0.0)

    def getFraction(self, base, pbase):
        return TypedValue.complexToFraction(self.data, base, pbase)

    def setTo(self, other):
        self.type = other.type
        self.string = other.string
        self.data = other.data
        self.assetCookie = other.assetCookie
        self.resourceId = other.resourceId
        self.density = other.density

    def toString(self):
        parts = ['TypedValue{t=0x', _hex(self.type), '/d=0x', _hex(self.data)]
        if self.type == TypedValue.TYPE_STRING:
            parts.extend((' "', value_string(self.string) if self.string is not None else '<null>', '"'))
        if self.assetCookie != 0:
            parts.append(' a=%d' % self.assetCookie)
        if self.resourceId != 0:
            parts.append(' r=0x' + _hex(self.resourceId))
        parts.append('}')
        return ''.join(parts)


_LOG_ID_MAX = 8
_LOGGER_ENTRY_MAX_PAYLOAD = 4068


def _default_tag():
    return jvm.require_class('android.app.ActivityThread')._python_class.currentProcessName()


def _println_native(buffer, priority, tag, message):
    from onegram import sink
    if message is None:
        raise _exc('java.lang.NullPointerException', 'println needs a message')
    buffer = int(buffer)
    if buffer < 0 or buffer >= _LOG_ID_MAX:
        raise _exc('java.lang.NullPointerException', 'bad bufID')
    sink.write(int(priority), _default_tag() if tag is None else value_string(tag), value_string(message))
    return 1


def _cause_of(throwable):
    if isinstance(throwable, jvm.JavaException):
        return throwable.getCause()
    return throwable.__cause__


def _suppresses_trace(throwable):
    unknown_host = jvm.require_class('java.net.UnknownHostException')
    while throwable is not None:
        if unknown_host.isInstance(throwable):
            return True
        throwable = _cause_of(throwable)
    return False


def _print_stack_trace(throwable, writer):
    if isinstance(throwable, jvm.JavaException):
        throwable.printStackTrace(writer)
    else:
        java_lang._print_throwable(throwable, writer)


class _ImmediateLogWriter(java_io.Writer):
    def __init__(self, buffer, priority, tag):
        java_io.Writer.__init__(self)
        self._buffer = buffer
        self._priority = priority
        self._tag = tag
        self._written = 0

    def written(self):
        return self._written

    def write(self, *arguments):
        if len(arguments) == 3 and not isinstance(arguments[0], str):
            buffer, offset, length = arguments
            self._written += _println_native(self._buffer, self._priority, self._tag, java_lang_core.compose(''.join(buffer[offset:offset + length])))
            return
        java_io.Writer.write(self, *arguments)

    def flush(self):
        pass

    def close(self):
        pass


class _LineBreakBufferedWriter(java_io.PrintWriter):
    def __init__(self, out, buffer_size):
        java_io.PrintWriter.__init__(self, out)
        self._chars = [''] * min(16, buffer_size)
        self._index = 0
        self._size = buffer_size
        self._last_newline = -1

    def flush(self):
        self._write_buffer(self._index)
        self._index = 0
        java_io.PrintWriter.flush(self)

    def println(self, *arguments):
        if arguments:
            self.print(arguments[0])
        self._write_units('\n')

    def write(self, *arguments):
        value = arguments[0]
        if len(arguments) == 1 and isinstance(value, int) and not isinstance(value, bool):
            character = chr(value & 0xffff)
            if self._index < len(self._chars):
                self._chars[self._index] = character
                self._index += 1
                if character == '\n':
                    self._last_newline = self._index
            else:
                self._write_units(character)
            return
        if isinstance(value, str):
            units = utf16(value)
            if len(arguments) == 3:
                units = units[int(arguments[1]):int(arguments[1]) + int(arguments[2])]
            self._write_units(units)
            return
        offset, length = (int(arguments[1]), int(arguments[2])) if len(arguments) == 3 else (0, len(value))
        self._write_units(''.join(value[offset:offset + length]))

    def _write_units(self, units):
        offset = 0
        length = len(units)
        while self._index + length > self._size:
            next_newline = -1
            for index in range(self._size - self._index):
                if units[offset + index] == '\n':
                    if self._index + index < self._size:
                        next_newline = index
                    else:
                        break
            if next_newline != -1:
                self._append(units, offset, next_newline)
                self._write_buffer(self._index)
                self._index = 0
                self._last_newline = -1
                offset += next_newline + 1
                length -= next_newline + 1
            elif self._last_newline != -1:
                self._write_buffer(self._last_newline)
                self._remove(self._last_newline + 1)
                self._last_newline = -1
            else:
                rest = self._size - self._index
                self._append(units, offset, rest)
                self._write_buffer(self._index)
                self._index = 0
                offset += rest
                length -= rest
        if length > 0:
            self._append(units, offset, length)
            for index in range(length - 1, -1, -1):
                if units[offset + index] == '\n':
                    self._last_newline = self._index - length + index
                    break

    def _append(self, units, offset, length):
        if self._index + length > len(self._chars):
            capacity = max(len(self._chars) * 2 + 2, self._index + length)
            self._chars.extend([''] * (capacity - len(self._chars)))
        self._chars[self._index:self._index + length] = list(units[offset:offset + length])
        self._index += length

    def _remove(self, start):
        rest = self._index - start
        if rest > 0:
            self._chars[0:rest] = self._chars[self._index - rest:self._index]
            self._index = rest
        else:
            self._index = 0

    def _write_buffer(self, length):
        if length > 0:
            java_io.PrintWriter.write(self, jvm.array_type('char')(self._chars[:length]), 0, length)


@java_class('android.util.Log')
class Log(JavaObject):
    VERBOSE = 2
    DEBUG = 3
    INFO = 4
    WARN = 5
    ERROR = 6
    ASSERT = 7
    LOG_ID_MAIN = 0
    LOG_ID_RADIO = 1
    LOG_ID_EVENTS = 2
    LOG_ID_SYSTEM = 3
    LOG_ID_CRASH = 4

    @java_class('android.util.Log$TerribleFailure')
    class TerribleFailure(java_lang.Exception):
        java_name = 'android.util.Log$TerribleFailure'

    @java_interface('android.util.Log$TerribleFailureHandler')
    class TerribleFailureHandler(JavaObject):
        def onTerribleFailure(self, tag, what, system):
            raise _exc('java.lang.AbstractMethodError', 'android.util.Log$TerribleFailureHandler.onTerribleFailure')

    _wtf_handler = None

    @staticmethod
    def v(tag, message, *error):
        return Log._log(Log.VERBOSE, tag, message, error)

    @staticmethod
    def d(tag, message, *error):
        return Log._log(Log.DEBUG, tag, message, error)

    @staticmethod
    def i(tag, message, *error):
        return Log._log(Log.INFO, tag, message, error)

    @staticmethod
    def w(tag, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], BaseException):
            return Log.printlns(Log.LOG_ID_MAIN, Log.WARN, tag, '', arguments[0])
        return Log._log(Log.WARN, tag, arguments[0], arguments[1:])

    @staticmethod
    def e(tag, message, *error):
        return Log._log(Log.ERROR, tag, message, error)

    @staticmethod
    def _log(priority, tag, message, error):
        if error:
            return Log.printlns(Log.LOG_ID_MAIN, priority, tag, message, error[0])
        return _println_native(Log.LOG_ID_MAIN, priority, tag, message)

    @staticmethod
    def wtf(tag, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], BaseException):
            error = arguments[0]
            message = error.getMessage() if isinstance(error, jvm.JavaException) else (str(error) or None)
            return Log._wtf(Log.LOG_ID_MAIN, tag, message, error, False, False)
        return Log._wtf(Log.LOG_ID_MAIN, tag, arguments[0], arguments[1] if len(arguments) > 1 else None, False, False)

    @staticmethod
    def wtfStack(tag, message):
        return Log._wtf(Log.LOG_ID_MAIN, tag, message, None, True, False)

    @staticmethod
    def _wtf(buffer, tag, message, error, local_stack, system):
        what = Log.TerribleFailure(message, error)
        written = Log.printlns(buffer, Log.ERROR, tag, message, what if local_stack else error)
        handler = Log._wtf_handler
        if handler is not None:
            handler.onTerribleFailure(tag, what, system)
        return written

    @staticmethod
    def setWtfHandler(handler):
        if handler is None:
            raise _exc('java.lang.NullPointerException', 'handler == null')
        previous = Log._wtf_handler
        Log._wtf_handler = handler
        return previous

    @staticmethod
    def isLoggable(tag, level):
        if tag is None:
            return False
        return int(level) >= Log.INFO

    @staticmethod
    def getStackTraceString(error):
        if error is None or _suppresses_trace(error):
            return ''
        output = java_io.StringWriter()
        writer = java_io.PrintWriter(output, False)
        _print_stack_trace(error, writer)
        writer.flush()
        return output.toString()

    @staticmethod
    def println(priority, tag, message):
        return _println_native(Log.LOG_ID_MAIN, priority, tag, message)

    @staticmethod
    def println_native(buffer, priority, tag, message):
        return _println_native(buffer, priority, tag, message)

    @staticmethod
    def logToRadioBuffer(priority, tag, message):
        return _println_native(Log.LOG_ID_RADIO, priority, tag, message)

    @staticmethod
    def printlns(buffer, priority, tag, message, error):
        writer = _ImmediateLogWriter(buffer, priority, tag)
        size = max(_LOGGER_ENTRY_MAX_PAYLOAD - 2 - (len(utf16(value_string(tag))) if tag is not None else 0) - 32, 100)
        stream = _LineBreakBufferedWriter(writer, size)
        stream.println(message)
        if error is not None and not _suppresses_trace(error):
            _print_stack_trace(error, stream)
        stream.flush()
        return writer.written()


@java_interface('android.util.Printer')
class Printer(JavaObject):
    def println(self, x):
        raise _exc('java.lang.AbstractMethodError', 'android.util.Printer.println')


@java_class('android.util.LogPrinter')
class LogPrinter(Printer):
    def __init__(self, priority, tag, buffer=Log.LOG_ID_MAIN):
        self._priority = int(priority)
        self._tag = tag
        self._buffer = int(buffer)

    def println(self, x):
        _println_native(self._buffer, self._priority, self._tag, x)


@java_class('android.util.PrintWriterPrinter')
class PrintWriterPrinter(Printer):
    def __init__(self, writer):
        self._writer = writer

    def println(self, x):
        self._writer.println(x)


@java_class('android.util.PrintStreamPrinter')
class PrintStreamPrinter(Printer):
    def __init__(self, stream):
        self._stream = stream

    def println(self, x):
        self._stream.println(x)


@java_class('android.util.StringBuilderPrinter')
class StringBuilderPrinter(Printer):
    def __init__(self, builder):
        self._builder = builder

    def println(self, x):
        self._builder.append(x)
        if not x or utf16(x)[-1] != '\n':
            self._builder.append('\n')


def _aioobe(index):
    return _exc('java.lang.ArrayIndexOutOfBoundsException', 'Array index out of range: %d' % index)


def _element(array, index):
    if index < 0 or index >= len(array):
        raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'length=%d; index=%d' % (len(array), index))
    return array[index]


def _store(array, index, value):
    if index < 0 or index >= len(array):
        raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'length=%d; index=%d' % (len(array), index))
    array[index] = value


def arraycopy(source, source_position, target, target_position, length):
    if (source_position < 0 or target_position < 0 or length < 0 or source_position > len(source) - length
            or target_position > len(target) - length):
        raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'src.length=%d srcPos=%d dst.length=%d dstPos=%d length=%d' % (
            len(source), source_position, len(target), target_position, length))
    target[target_position:target_position + length] = source[source_position:source_position + length]


def binary_search(array, size, value):
    low = 0
    high = size - 1
    while low <= high:
        middle = (low + high) >> 1
        current = array[middle]
        if current < value:
            low = middle + 1
        elif current > value:
            high = middle - 1
        else:
            return middle
    return ~low


def _grow_size(size):
    return 8 if size <= 4 else size * 2


def _insert(array, size, index, element, default):
    if size + 1 <= len(array):
        arraycopy(array, index, array, index + 1, size - index)
        _store(array, index, element)
        return array
    grown = [default] * _grow_size(size)
    arraycopy(array, 0, grown, 0, index)
    grown[index] = element
    arraycopy(array, index, grown, index + 1, len(array) - index)
    return grown


def _append(array, size, element, default):
    if size + 1 > len(array):
        grown = [default] * _grow_size(size)
        arraycopy(array, 0, grown, 0, size)
        array = grown
    array[size] = element
    return array


_DELETED = object()


class _GarbageSparseArray(Cloneable):
    _key_bits = 32

    def __init__(self, capacity):
        capacity = int(capacity)
        self._garbage = False
        self._keys = [0] * capacity
        self._values = [None] * capacity
        self._size = 0

    def _key(self, key):
        return java_lang_core.wrap(int(key), self._key_bits)

    def _check_upper(self, index):
        if index >= self._size:
            raise _aioobe(index)

    def clone(self):
        copy = object.__new__(type(self))
        copy.__dict__.update(self.__dict__)
        copy._keys = list(self._keys)
        copy._values = list(self._values)
        return copy

    def get(self, key, value_if_key_not_found=None):
        index = binary_search(self._keys, self._size, self._key(key))
        if index < 0 or self._values[index] is _DELETED:
            return value_if_key_not_found
        return self._values[index]

    def delete(self, key):
        index = binary_search(self._keys, self._size, self._key(key))
        if index >= 0 and self._values[index] is not _DELETED:
            self._values[index] = _DELETED
            self._garbage = True

    def remove(self, key):
        self.delete(key)

    def removeAt(self, index):
        index = int(index)
        self._check_upper(index)
        if _element(self._values, index) is not _DELETED:
            self._values[index] = _DELETED
            self._garbage = True

    def _gc(self):
        output = 0
        keys = self._keys
        values = self._values
        for index in range(self._size):
            value = values[index]
            if value is not _DELETED:
                if index != output:
                    keys[output] = keys[index]
                    values[output] = value
                    values[index] = None
                output += 1
        self._garbage = False
        self._size = output

    def put(self, key, value):
        key = self._key(key)
        index = binary_search(self._keys, self._size, key)
        if index >= 0:
            self._values[index] = value
            return
        index = ~index
        if index < self._size and self._values[index] is _DELETED:
            self._keys[index] = key
            self._values[index] = value
            return
        if self._garbage and self._size >= len(self._keys):
            self._gc()
            index = ~binary_search(self._keys, self._size, key)
        self._keys = _insert(self._keys, self._size, index, key, 0)
        self._values = _insert(self._values, self._size, index, value, None)
        self._size += 1

    def size(self):
        if self._garbage:
            self._gc()
        return self._size

    def keyAt(self, index):
        index = int(index)
        self._check_upper(index)
        if self._garbage:
            self._gc()
        return _element(self._keys, index)

    def valueAt(self, index):
        index = int(index)
        self._check_upper(index)
        if self._garbage:
            self._gc()
        return _element(self._values, index)

    def setValueAt(self, index, value):
        index = int(index)
        self._check_upper(index)
        if self._garbage:
            self._gc()
        _store(self._values, index, value)

    def indexOfKey(self, key):
        if self._garbage:
            self._gc()
        return binary_search(self._keys, self._size, self._key(key))

    def indexOfValue(self, value):
        if self._garbage:
            self._gc()
        for index in range(self._size):
            if self._values[index] is value:
                return index
        return -1

    def indexOfValueByValue(self, value):
        if self._garbage:
            self._gc()
        for index in range(self._size):
            if value is None:
                if self._values[index] is None:
                    return index
            elif jequals(value, self._values[index]):
                return index
        return -1

    def clear(self):
        for index in range(self._size):
            self._values[index] = None
        self._size = 0
        self._garbage = False

    def append(self, key, value):
        key = self._key(key)
        if self._size != 0 and key <= self._keys[self._size - 1]:
            self.put(key, value)
            return
        if self._garbage and self._size >= len(self._keys):
            self._gc()
        self._keys = _append(self._keys, self._size, key, 0)
        self._values = _append(self._values, self._size, value, None)
        self._size += 1

    def toString(self):
        if self.size() <= 0:
            return '{}'
        parts = []
        for index in range(self._size):
            value = self.valueAt(index)
            parts.append('%d=%s' % (self.keyAt(index), '(this Map)' if value is self else value_string(value)))
        return '{' + ', '.join(parts) + '}'


@java_class('android.util.SparseArray')
class SparseArray(_GarbageSparseArray):
    def __init__(self, capacity=0):
        _GarbageSparseArray.__init__(self, capacity)

    def contains(self, key):
        return self.indexOfKey(key) >= 0

    def removeReturnOld(self, key):
        index = binary_search(self._keys, self._size, self._key(key))
        if index >= 0 and self._values[index] is not _DELETED:
            old = self._values[index]
            self._values[index] = _DELETED
            self._garbage = True
            return old
        return None

    def removeAtRange(self, index, size):
        index = int(index)
        end = min(self._size, index + int(size))
        for position in range(index, end):
            self.removeAt(position)

    def set(self, key, value):
        self.put(key, value)

    def contentEquals(self, other):
        if other is None:
            return False
        size = self.size()
        if size != other.size():
            return False
        for index in range(size):
            if self._keys[index] != other._keys[index] or not jequals(self._values[index], other._values[index]):
                return False
        return True

    def contentHashCode(self):
        result = 0
        size = self.size()
        for index in range(size):
            result = _int32(31 * result + self._keys[index])
            result = _int32(31 * result + jhash(self._values[index]))
        return result


@java_class('android.util.LongSparseArray')
class LongSparseArray(_GarbageSparseArray):
    _key_bits = 64

    def __init__(self, capacity=10):
        _GarbageSparseArray.__init__(self, capacity)

    def removeIf(self, predicate):
        if predicate is None:
            raise _exc('java.lang.NullPointerException')
        for index in range(self._size):
            if self._values[index] is not _DELETED and jcollections._call(predicate, self._keys[index], self._values[index], method='test'):
                self._values[index] = _DELETED
                self._garbage = True


class _PackedSparseArray(Cloneable):
    _java_shares_methods = True
    _key_bits = 32
    _value_bits = 32
    _default = 0
    _default_capacity = 0

    def __init__(self, capacity=None):
        capacity = self._default_capacity if capacity is None else int(capacity)
        self._keys = [0] * capacity
        self._values = [self._default] * capacity
        self._size = 0

    def _key(self, key):
        return java_lang_core.wrap(int(key), self._key_bits)

    def _value(self, value):
        if self._value_bits is None:
            return bool(value)
        return java_lang_core.wrap(int(value), self._value_bits)

    def _check_upper(self, index):
        if index >= self._size:
            raise _aioobe(index)

    def clone(self):
        copy = object.__new__(type(self))
        copy.__dict__.update(self.__dict__)
        copy._keys = list(self._keys)
        copy._values = list(self._values)
        return copy

    def get(self, key, *value_if_key_not_found):
        index = binary_search(self._keys, self._size, self._key(key))
        if index < 0:
            return self._value(value_if_key_not_found[0]) if value_if_key_not_found else self._default
        return self._values[index]

    def delete(self, key):
        index = binary_search(self._keys, self._size, self._key(key))
        if index >= 0:
            self.removeAt(index)

    def removeAt(self, index):
        index = int(index)
        arraycopy(self._keys, index + 1, self._keys, index, self._size - (index + 1))
        arraycopy(self._values, index + 1, self._values, index, self._size - (index + 1))
        self._size -= 1

    def put(self, key, value):
        key = self._key(key)
        value = self._value(value)
        index = binary_search(self._keys, self._size, key)
        if index >= 0:
            self._values[index] = value
            return
        index = ~index
        self._keys = _insert(self._keys, self._size, index, key, 0)
        self._values = _insert(self._values, self._size, index, value, self._default)
        self._size += 1

    def size(self):
        return self._size

    def keyAt(self, index):
        index = int(index)
        self._check_upper(index)
        return _element(self._keys, index)

    def valueAt(self, index):
        index = int(index)
        self._check_upper(index)
        return _element(self._values, index)

    def indexOfKey(self, key):
        return binary_search(self._keys, self._size, self._key(key))

    def indexOfValue(self, value):
        value = self._value(value)
        for index in range(self._size):
            if self._values[index] == value:
                return index
        return -1

    def clear(self):
        self._size = 0

    def append(self, key, value):
        key = self._key(key)
        if self._size != 0 and key <= self._keys[self._size - 1]:
            self.put(key, value)
            return
        self._keys = _append(self._keys, self._size, key, 0)
        self._values = _append(self._values, self._size, self._value(value), self._default)
        self._size += 1

    def toString(self):
        if self.size() <= 0:
            return '{}'
        return '{' + ', '.join('%d=%s' % (self.keyAt(index), value_string(self.valueAt(index))) for index in range(self._size)) + '}'


class _SettableSparseArray(_PackedSparseArray):
    def setValueAt(self, index, value):
        index = int(index)
        self._check_upper(index)
        _store(self._values, index, self._value(value))


@java_class('android.util.SparseIntArray')
class SparseIntArray(_SettableSparseArray):
    def copyKeys(self):
        if self.size() == 0:
            return None
        return jvm.array_type('int')(self._keys[:self._size])


@java_class('android.util.SparseBooleanArray')
class SparseBooleanArray(_SettableSparseArray):
    _value_bits = None
    _default = False

    def setKeyAt(self, index, key):
        index = int(index)
        if index >= self._size:
            raise _aioobe(index)
        _store(self._keys, index, self._key(key))

    def hashCode(self):
        result = self._size
        for index in range(self._size):
            result = _int32(_int32(31 * result + self._keys[index]) | (1 if self._values[index] else 0))
        return result

    def equals(self, other):
        if self is other:
            return True
        if not isinstance(other, SparseBooleanArray) or self._size != other._size:
            return False
        for index in range(self._size):
            if self._keys[index] != other._keys[index] or self._values[index] != other._values[index]:
                return False
        return True


@java_class('android.util.SparseLongArray')
class SparseLongArray(_SettableSparseArray):
    _value_bits = 64

    def removeAtRange(self, index, size):
        index = int(index)
        size = min(int(size), self._size - index)
        arraycopy(self._keys, index + size, self._keys, index, self._size - (index + size))
        arraycopy(self._values, index + size, self._values, index, self._size - (index + size))
        self._size -= size

    def incrementValue(self, key, summand):
        key = self._key(key)
        index = binary_search(self._keys, self._size, key)
        if index >= 0:
            self._values[index] = _int64(self._values[index] + int(summand))
            return
        index = ~index
        self._keys = _insert(self._keys, self._size, index, key, 0)
        self._values = _insert(self._values, self._size, index, _int64(summand), 0)
        self._size += 1


@java_class('android.util.LongSparseLongArray')
class LongSparseLongArray(_PackedSparseArray):
    _key_bits = 64
    _value_bits = 64
    _default_capacity = 10


@java_class('org.telegram.messenger.support.LongSparseIntArray')
class LongSparseIntArray(_PackedSparseArray):
    _key_bits = 64
    _default_capacity = 10


_UCS_CHAR = ('[\u00a0-\ud7ff\uf900-\ufdcf\ufdf0-\uffef\U00010000-\U0001fffd\U00020000-\U0002fffd\U00030000-\U0003fffd'
             '\U00040000-\U0004fffd\U00050000-\U0005fffd\U00060000-\U0006fffd\U00070000-\U0007fffd\U00080000-\U0008fffd'
             '\U00090000-\U0009fffd\U000a0000-\U000afffd\U000b0000-\U000bfffd\U000c0000-\U000cfffd\U000d0000-\U000dfffd'
             '\U000e1000-\U000efffd&&[^\u00a0[\u2000-\u200a]\u2028\u2029\u202f\u3000]]')
_LABEL_CHAR = 'a-zA-Z0-9' + _UCS_CHAR
_TLD_CHAR = 'a-zA-Z' + _UCS_CHAR
_IRI_LABEL = '[' + _LABEL_CHAR + '](?:[' + _LABEL_CHAR + '_\\-]{0,61}[' + _LABEL_CHAR + ']){0,1}'
_PUNYCODE_TLD = 'xn\\-\\-[\\w\\-]{0,58}\\w'
_TLD = '(' + _PUNYCODE_TLD + '|' + '[' + _TLD_CHAR + ']{2,63}' + ')'
_HOST_NAME = '(' + _IRI_LABEL + '\\.)+' + _TLD
_IP_ADDRESS_STRING = ('((25[0-5]|2[0-4][0-9]|[0-1][0-9]{2}|[1-9][0-9]|[1-9])\\.(25[0-5]|2[0-4]'
                      '[0-9]|[0-1][0-9]{2}|[1-9][0-9]|[1-9]|0)\\.(25[0-5]|2[0-4][0-9]|[0-1]'
                      '[0-9]{2}|[1-9][0-9]|[1-9]|0)\\.(25[0-5]|2[0-4][0-9]|[0-1][0-9]{2}'
                      '|[1-9][0-9]|[0-9]))')
_DOMAIN_NAME_STR = '(' + _HOST_NAME + '|' + _IP_ADDRESS_STRING + ')'
_PROTOCOL = '(?i:http|https|rtsp|ftp)://'
_WORD_BOUNDARY = '(?:\\b|$|^)'
_USER_INFO = ("(?:[a-zA-Z0-9\\$\\-\\_\\.\\+\\!\\*\\'\\(\\)"
              "\\,\\;\\?\\&\\=]|(?:\\%[a-fA-F0-9]{2})){1,64}(?:\\:(?:[a-zA-Z0-9\\$\\-\\_"
              "\\.\\+\\!\\*\\'\\(\\)\\,\\;\\?\\&\\=]|(?:\\%[a-fA-F0-9]{2})){1,25})?\\@")
_PORT_NUMBER = '\\:\\d{1,5}'
_PATH_AND_QUERY = '[/\\?](?:(?:[' + _LABEL_CHAR + ';/\\?:@&=#~' + "\\-\\.\\+!\\*'\\(\\),_\\$])|(?:%[a-fA-F0-9]{2}))*"
_IDN_TLDS_2011 = ('δοκιμή|испытание|рф|срб|'
                  'טעסט|آزمایشی|إختبار|'
                  'الاردن|الجزائر|السعودية|'
                  'المغرب|امارات|بھارت|تونس|'
                  'سورية|فلسطين|قطر|مصر|'
                  'परीक्षा|भारत|ভারত|ਭਾਰਤ|'
                  'ભારત|இந்தியா|இலங்கை|'
                  'சிங்கப்பூர்|பரிட்சை|'
                  'భారత్|ලංකා|ไทย|テスト|中国|中國|'
                  '台湾|台灣|新加坡|测试|測試|香港|테스트|한국|'
                  'xn\\-\\-0zwm56d|xn\\-\\-11b5bs3a9aj6g|xn\\-\\-3e0b707e|xn\\-\\-45brj9c|xn\\-\\-80akhbyknj4f|xn\\-\\-90a3ac|'
                  'xn\\-\\-9t4b11yi5a|xn\\-\\-clchc0ea0b2g2a9gcd|xn\\-\\-deba0ad|xn\\-\\-fiqs8s|xn\\-\\-fiqz9s|xn\\-\\-fpcrj9c3d|'
                  'xn\\-\\-fzc2c9e2c|xn\\-\\-g6w251d|xn\\-\\-gecrj9c|xn\\-\\-h2brj9c|xn\\-\\-hgbk6aj7f53bba|xn\\-\\-hlcj6aya9esc7a|'
                  'xn\\-\\-j6w193g|xn\\-\\-jxalpdlp|xn\\-\\-kgbechtv|xn\\-\\-kprw13d|xn\\-\\-kpry57d|xn\\-\\-lgbbat1ad8j|'
                  'xn\\-\\-mgbaam7a8h|xn\\-\\-mgbayh7gpa|xn\\-\\-mgbbh1a71e|xn\\-\\-mgbc0a9azcg|xn\\-\\-mgberp4a5d4ar|xn\\-\\-o3cw4h|'
                  'xn\\-\\-ogbpf8fl|xn\\-\\-p1ai|xn\\-\\-pgbs0dh|xn\\-\\-s9brj9c|xn\\-\\-wgbh1c|xn\\-\\-wgbl6a|xn\\-\\-xkc2al3hye2a|'
                  'xn\\-\\-xkc2dl3a5ee0h|xn\\-\\-yfro4i67o|xn\\-\\-ygbi2ammx|xn\\-\\-zckzah|xxx')
_TLD_GROUPS_2011 = (('aero|arpa|asia|a[cdefgilmnoqrstuwxz]', 'biz|b[abdefghijmnorstvwyz]', 'cat|com|coop|c[acdfghiklmnoruvxyz]'),
                    'd[ejkmoz]', ('edu|e[cegrstu]',), 'f[ijkmor]', ('gov|g[abdefghilmnpqrstuwy]',), 'h[kmnrtu]',
                    ('info|int|i[delmnoqrst]', 'jobs|j[emop]'), 'k[eghimnprwyz]', 'l[abcikrstuvy]',
                    ('mil|mobi|museum|m[acdeghklmnopqrstuvwxyz]', 'name|net|n[acefgilopruz]', 'org|om', 'pro|p[aefghklmnrstwy]'),
                    'qa', 'r[eosuw]', 's[abcdeghijklmnortuvyz]', ('tel|travel|t[cdfghjklmnoprtvwz]',), 'u[agksyz]', 'v[aceginu]', 'w[fs]',
                    (_IDN_TLDS_2011,), 'y[et]', 'z[amw]')


def _tld_2011(opener):
    parts = []
    for group in _TLD_GROUPS_2011:
        if isinstance(group, tuple):
            parts.extend(opener + alternative + ')' for alternative in group)
        else:
            parts.append(group)
    return '|'.join(parts)


_IANA_TOP_LEVEL_DOMAINS = (
    '(?:'
    '(?:aaa|aarp|abb|abbott|abogado|academy|accenture|accountant|accountants|aco|active'
    '|actor|ads|adult|aeg|aero|afl|agency|aig|airforce|airtel|allfinanz|alsace|amica|amsterdam'
    '|android|apartments|app|apple|aquarelle|aramco|archi|army|arpa|arte|asia|associates'
    '|attorney|auction|audio|auto|autos|axa|azure|a[cdefgilmoqrstuwxz])'
    '|(?:band|bank|bar|barcelona|barclaycard|barclays|bargains|bauhaus|bayern|bbc|bbva'
    '|bcn|beats|beer|bentley|berlin|best|bet|bharti|bible|bid|bike|bing|bingo|bio|biz|black'
    '|blackfriday|bloomberg|blue|bms|bmw|bnl|bnpparibas|boats|bom|bond|boo|boots|boutique'
    '|bradesco|bridgestone|broadway|broker|brother|brussels|budapest|build|builders|business'
    '|buzz|bzh|b[abdefghijmnorstvwyz])'
    '|(?:cab|cafe|cal|camera|camp|cancerresearch|canon|capetown|capital|car|caravan|cards'
    '|care|career|careers|cars|cartier|casa|cash|casino|cat|catering|cba|cbn|ceb|center|ceo'
    '|cern|cfa|cfd|chanel|channel|chat|cheap|chloe|christmas|chrome|church|cipriani|cisco'
    '|citic|city|cityeats|claims|cleaning|click|clinic|clothing|cloud|club|clubmed|coach'
    '|codes|coffee|college|cologne|com|commbank|community|company|computer|comsec|condos'
    '|construction|consulting|contractors|cooking|cool|coop|corsica|country|coupons|courses'
    '|credit|creditcard|creditunion|cricket|crown|crs|cruises|csc|cuisinella|cymru|cyou|c[acdfghiklmnoruvwxyz])'
    '|(?:dabur|dad|dance|date|dating|datsun|day|dclk|deals|degree|delivery|dell|delta'
    '|democrat|dental|dentist|desi|design|dev|diamonds|diet|digital|direct|directory|discount'
    '|dnp|docs|dog|doha|domains|doosan|download|drive|durban|dvag|d[ejkmoz])'
    '|(?:earth|eat|edu|education|email|emerck|energy|engineer|engineering|enterprises'
    '|epson|equipment|erni|esq|estate|eurovision|eus|events|everbank|exchange|expert|exposed'
    '|express|e[cegrstu])'
    '|(?:fage|fail|fairwinds|faith|family|fan|fans|farm|fashion|feedback|ferrero|film'
    '|final|finance|financial|firmdale|fish|fishing|fit|fitness|flights|florist|flowers|flsmidth'
    '|fly|foo|football|forex|forsale|forum|foundation|frl|frogans|fund|furniture|futbol|fyi'
    '|f[ijkmor])'
    '|(?:gal|gallery|game|garden|gbiz|gdn|gea|gent|genting|ggee|gift|gifts|gives|giving'
    '|glass|gle|global|globo|gmail|gmo|gmx|gold|goldpoint|golf|goo|goog|google|gop|gov|grainger'
    '|graphics|gratis|green|gripe|group|gucci|guge|guide|guitars|guru|g[abdefghilmnpqrstuwy])'
    '|(?:hamburg|hangout|haus|healthcare|help|here|hermes|hiphop|hitachi|hiv|hockey|holdings'
    '|holiday|homedepot|homes|honda|horse|host|hosting|hoteles|hotmail|house|how|hsbc|hyundai'
    '|h[kmnrtu])'
    '|(?:ibm|icbc|ice|icu|ifm|iinet|immo|immobilien|industries|infiniti|info|ing|ink|institute'
    '|insure|int|international|investments|ipiranga|irish|ist|istanbul|itau|iwc|i[delmnoqrst])'
    '|(?:jaguar|java|jcb|jetzt|jewelry|jlc|jll|jobs|joburg|jprs|juegos|j[emop])'
    '|(?:kaufen|kddi|kia|kim|kinder|kitchen|kiwi|koeln|komatsu|krd|kred|kyoto|k[eghimnprwyz])'
    '|(?:lacaixa|lancaster|land|landrover|lasalle|lat|latrobe|law|lawyer|lds|lease|leclerc'
    '|legal|lexus|lgbt|liaison|lidl|life|lifestyle|lighting|limited|limo|linde|link|live'
    '|lixil|loan|loans|lol|london|lotte|lotto|love|ltd|ltda|lupin|luxe|luxury|l[abcikrstuvy])'
    '|(?:madrid|maif|maison|man|management|mango|market|marketing|markets|marriott|mba'
    '|media|meet|melbourne|meme|memorial|men|menu|meo|miami|microsoft|mil|mini|mma|mobi|moda'
    '|moe|moi|mom|monash|money|montblanc|mormon|mortgage|moscow|motorcycles|mov|movie|movistar'
    '|mtn|mtpc|mtr|museum|mutuelle|m[acdeghklmnopqrstuvwxyz])'
    '|(?:nadex|nagoya|name|navy|nec|net|netbank|network|neustar|new|news|nexus|ngo|nhk'
    '|nico|ninja|nissan|nokia|nra|nrw|ntt|nyc|n[acefgilopruz])'
    '|(?:obi|office|okinawa|omega|one|ong|onl|online|ooo|oracle|orange|org|organic|osaka'
    '|otsuka|ovh|om)'
    '|(?:page|panerai|paris|partners|parts|party|pet|pharmacy|philips|photo|photography'
    '|photos|physio|piaget|pics|pictet|pictures|ping|pink|pizza|place|play|playstation|plumbing'
    '|plus|pohl|poker|porn|post|praxi|press|pro|prod|productions|prof|properties|property'
    '|protection|pub|p[aefghklmnrstwy])'
    '|(?:qpon|quebec|qa)'
    '|(?:racing|realtor|realty|recipes|red|redstone|rehab|reise|reisen|reit|ren|rent|rentals'
    '|repair|report|republican|rest|restaurant|review|reviews|rich|ricoh|rio|rip|rocher|rocks'
    '|rodeo|rsvp|ruhr|run|rwe|ryukyu|r[eosuw])'
    '|(?:saarland|sakura|sale|samsung|sandvik|sandvikcoromant|sanofi|sap|sapo|sarl|saxo'
    '|sbs|sca|scb|schmidt|scholarships|school|schule|schwarz|science|scor|scot|seat|security'
    '|seek|sener|services|seven|sew|sex|sexy|shiksha|shoes|show|shriram|singles|site|ski'
    '|sky|skype|sncf|soccer|social|software|sohu|solar|solutions|sony|soy|space|spiegel|spreadbetting'
    '|srl|stada|starhub|statoil|stc|stcgroup|stockholm|studio|study|style|sucks|supplies'
    '|supply|support|surf|surgery|suzuki|swatch|swiss|sydney|systems|s[abcdeghijklmnortuvxyz])'
    '|(?:tab|taipei|tatamotors|tatar|tattoo|tax|taxi|team|tech|technology|tel|telefonica'
    '|temasek|tennis|thd|theater|theatre|tickets|tienda|tips|tires|tirol|today|tokyo|tools'
    '|top|toray|toshiba|tours|town|toyota|toys|trade|trading|training|travel|trust|tui|t[cdfghjklmnortvwz])'
    '|(?:ubs|university|uno|uol|u[agksyz])'
    '|(?:vacations|vana|vegas|ventures|versicherung|vet|viajes|video|villas|vin|virgin'
    '|vision|vista|vistaprint|viva|vlaanderen|vodka|vote|voting|voto|voyage|v[aceginu])'
    '|(?:wales|walter|wang|watch|webcam|website|wed|wedding|weir|whoswho|wien|wiki|williamhill'
    '|win|windows|wine|wme|work|works|world|wtc|wtf|w[fs])'
    '|(?:ελ|бел|дети|ком|мкд'
    '|мон|москва|онлайн'
    '|орг|рус|рф|сайт|срб'
    '|укр|қаз|հայ|קום|ارامكو'
    '|الاردن|الجزائر|السعودية'
    '|المغرب|امارات|ایران'
    '|بازار|بھارت|تونس'
    '|سودان|سورية|شبكة'
    '|عراق|عمان|فلسطين'
    '|قطر|كوم|مصر|مليسيا'
    '|موقع|कॉम|नेट|भारत'
    '|संगठन|ভারত|ਭਾਰਤ|ભારત'
    '|இந்தியா|இலங்கை|சிங்கப்பூர்'
    '|భారత్|ලංකා|คอม|ไทย'
    '|გე|みんな|グーグル|コム|世界'
    '|中信|中国|中國|中文网|企业|佛山'
    '|信息|健康|八卦|公司|公益|台湾|台灣'
    '|商城|商店|商标|在线|大拿|娱乐|工行'
    '|广东|慈善|我爱你|手机|政务|政府'
    '|新加坡|新闻|时尚|机构|淡马锡|游戏'
    '|点看|移动|组织机构|网址|网店|网络'
    '|谷歌|集团|飞利浦|餐厅|香港|닷넷'
    '|닷컴|삼성|한국|xbox'
    '|xerox|xin|xn\\-\\-11b4c3d|xn\\-\\-1qqw23a|xn\\-\\-30rr7y|xn\\-\\-3bst00m|xn\\-\\-3ds443g'
    '|xn\\-\\-3e0b707e|xn\\-\\-3pxu8k|xn\\-\\-42c2d9a|xn\\-\\-45brj9c|xn\\-\\-45q11c|xn\\-\\-4gbrim'
    '|xn\\-\\-55qw42g|xn\\-\\-55qx5d|xn\\-\\-6frz82g|xn\\-\\-6qq986b3xl|xn\\-\\-80adxhks'
    '|xn\\-\\-80ao21a|xn\\-\\-80asehdb|xn\\-\\-80aswg|xn\\-\\-90a3ac|xn\\-\\-90ais|xn\\-\\-9dbq2a'
    '|xn\\-\\-9et52u|xn\\-\\-b4w605ferd|xn\\-\\-c1avg|xn\\-\\-c2br7g|xn\\-\\-cg4bki|xn\\-\\-clchc0ea0b2g2a9gcd'
    '|xn\\-\\-czr694b|xn\\-\\-czrs0t|xn\\-\\-czru2d|xn\\-\\-d1acj3b|xn\\-\\-d1alf|xn\\-\\-efvy88h'
    '|xn\\-\\-estv75g|xn\\-\\-fhbei|xn\\-\\-fiq228c5hs|xn\\-\\-fiq64b|xn\\-\\-fiqs8s|xn\\-\\-fiqz9s'
    '|xn\\-\\-fjq720a|xn\\-\\-flw351e|xn\\-\\-fpcrj9c3d|xn\\-\\-fzc2c9e2c|xn\\-\\-gecrj9c'
    '|xn\\-\\-h2brj9c|xn\\-\\-hxt814e|xn\\-\\-i1b6b1a6a2e|xn\\-\\-imr513n|xn\\-\\-io0a7i'
    '|xn\\-\\-j1aef|xn\\-\\-j1amh|xn\\-\\-j6w193g|xn\\-\\-kcrx77d1x4a|xn\\-\\-kprw13d|xn\\-\\-kpry57d'
    '|xn\\-\\-kput3i|xn\\-\\-l1acc|xn\\-\\-lgbbat1ad8j|xn\\-\\-mgb9awbf|xn\\-\\-mgba3a3ejt'
    '|xn\\-\\-mgba3a4f16a|xn\\-\\-mgbaam7a8h|xn\\-\\-mgbab2bd|xn\\-\\-mgbayh7gpa|xn\\-\\-mgbbh1a71e'
    '|xn\\-\\-mgbc0a9azcg|xn\\-\\-mgberp4a5d4ar|xn\\-\\-mgbpl2fh|xn\\-\\-mgbtx2b|xn\\-\\-mgbx4cd0ab'
    '|xn\\-\\-mk1bu44c|xn\\-\\-mxtq1m|xn\\-\\-ngbc5azd|xn\\-\\-node|xn\\-\\-nqv7f|xn\\-\\-nqv7fs00ema'
    '|xn\\-\\-nyqy26a|xn\\-\\-o3cw4h|xn\\-\\-ogbpf8fl|xn\\-\\-p1acf|xn\\-\\-p1ai|xn\\-\\-pgbs0dh'
    '|xn\\-\\-pssy2u|xn\\-\\-q9jyb4c|xn\\-\\-qcka1pmc|xn\\-\\-qxam|xn\\-\\-rhqv96g|xn\\-\\-s9brj9c'
    '|xn\\-\\-ses554g|xn\\-\\-t60b56a|xn\\-\\-tckwe|xn\\-\\-unup4y|xn\\-\\-vermgensberater\\-ctb'
    '|xn\\-\\-vermgensberatung\\-pwb|xn\\-\\-vhquv|xn\\-\\-vuq861b|xn\\-\\-wgbh1c|xn\\-\\-wgbl6a'
    '|xn\\-\\-xhq521b|xn\\-\\-xkc2al3hye2a|xn\\-\\-xkc2dl3a5ee0h|xn\\-\\-y9a3aq|xn\\-\\-yfro4i67o'
    '|xn\\-\\-ygbi2ammx|xn\\-\\-zfr164b|xperia|xxx|xyz)'
    '|(?:yachts|yamaxun|yandex|yodobashi|yoga|yokohama|youtube|y[et])'
    '|(?:zara|zip|zone|zuerich|z[amw]))')
_STRICT_TLD = '(?:' + _IANA_TOP_LEVEL_DOMAINS + '|' + _PUNYCODE_TLD + ')'
_STRICT_HOST_NAME = '(?:(?:' + _IRI_LABEL + '\\.)+' + _STRICT_TLD + ')'
_STRICT_DOMAIN_NAME = '(?:' + _STRICT_HOST_NAME + '|' + _IP_ADDRESS_STRING + ')'
_RELAXED_DOMAIN_NAME = '(?:' + '(?:' + _IRI_LABEL + '(?:\\.(?=\\S))' + '?)+' + '|' + _IP_ADDRESS_STRING + ')'
_WEB_URL_WITHOUT_PROTOCOL = ('(' + _WORD_BOUNDARY + '(?<!:\\/\\/)' + '(' + '(?:' + _STRICT_DOMAIN_NAME + ')' + '(?:' + _PORT_NUMBER + ')?' + ')'
                             + '(?:' + _PATH_AND_QUERY + ')?' + _WORD_BOUNDARY + ')')
_WEB_URL_WITH_PROTOCOL = ('(' + _WORD_BOUNDARY + '(?:' + '(?:' + _PROTOCOL + '(?:' + _USER_INFO + ')?' + ')' + '(?:' + _RELAXED_DOMAIN_NAME + ')?'
                          + '(?:' + _PORT_NUMBER + ')?' + ')' + '(?:' + _PATH_AND_QUERY + ')?' + _WORD_BOUNDARY + ')')
_EMAIL_CHAR = _LABEL_CHAR + "\\+\\-_%'"
_EMAIL_ADDRESS_LOCAL_PART = '[' + _EMAIL_CHAR + ']' + '(?:[' + _EMAIL_CHAR + '\\.]{0,62}[' + _EMAIL_CHAR + '])?'
_EMAIL_ADDRESS_DOMAIN = '(?=.{1,255}(?:\\s|$|^))' + _HOST_NAME


def _compile(expression):
    return jvm.require_class('java.util.regex.Pattern')._python_class.compile(expression)


@java_class('android.util.Patterns')
class Patterns(JavaObject):
    TOP_LEVEL_DOMAIN_STR = '(' + _tld_2011('(') + ')'
    TOP_LEVEL_DOMAIN_STR_FOR_WEB_URL = '(?:' + _tld_2011('(?:') + '))'
    GOOD_IRI_CHAR = 'a-zA-Z0-9\u00a0-\ud7ff\uf900-\ufdcf\ufdf0-\uffef'
    __java_static_fields__ = {'TOP_LEVEL_DOMAIN': 'java.util.regex.Pattern', 'IP_ADDRESS': 'java.util.regex.Pattern', 'DOMAIN_NAME': 'java.util.regex.Pattern', 'WEB_URL': 'java.util.regex.Pattern', 'AUTOLINK_WEB_URL': 'java.util.regex.Pattern', 'AUTOLINK_EMAIL_ADDRESS': 'java.util.regex.Pattern', 'EMAIL_ADDRESS': 'java.util.regex.Pattern', 'PHONE': 'java.util.regex.Pattern'}

    @staticmethod
    def __java_clinit__():
        return {
            'TOP_LEVEL_DOMAIN': _compile(Patterns.TOP_LEVEL_DOMAIN_STR),
            'IP_ADDRESS': _compile(_IP_ADDRESS_STRING),
            'DOMAIN_NAME': _compile(_DOMAIN_NAME_STR),
            'WEB_URL': _compile('(' + '(' + '(?:' + _PROTOCOL + '(?:' + _USER_INFO + ')?' + ')?' + '(?:' + _DOMAIN_NAME_STR + ')' + '(?:' + _PORT_NUMBER + ')?'
                           + ')' + '(' + _PATH_AND_QUERY + ')?' + _WORD_BOUNDARY + ')'),
            'AUTOLINK_WEB_URL': _compile('(' + _WEB_URL_WITH_PROTOCOL + '|' + _WEB_URL_WITHOUT_PROTOCOL + ')'),
            'AUTOLINK_EMAIL_ADDRESS': _compile('(' + _WORD_BOUNDARY + '(?:' + _EMAIL_ADDRESS_LOCAL_PART + '@' + _EMAIL_ADDRESS_DOMAIN + ')' + _WORD_BOUNDARY + ')'),
            'EMAIL_ADDRESS': _compile('[a-zA-Z0-9\\+\\.\\_\\%\\-\\+]{1,256}' + '\\@' + '[a-zA-Z0-9][a-zA-Z0-9\\-]{0,64}' + '(' + '\\.'
                                 + '[a-zA-Z0-9][a-zA-Z0-9\\-]{0,25}' + ')+'),
            'PHONE': _compile('(\\+[0-9]+[\\- \\.]*)?' + '(\\([0-9]+\\)[\\- \\.]*)?' + '([0-9][0-9\\- \\.]+[0-9])')
        }

    @staticmethod
    def concatGroups(matcher):
        parts = []
        for index in range(1, matcher.groupCount() + 1):
            text = matcher.group(index)
            if text is not None:
                parts.append(text)
        return ''.join(parts)

    @staticmethod
    def digitsAndPlusOnly(matcher):
        return ''.join(character for character in utf16(matcher.group()) if character == '+' or java_lang_core.Character.isDigit(character))
