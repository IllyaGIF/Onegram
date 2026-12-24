import math
import struct

from onegram import jvm
from onegram.emulation import java_lang, java_lang_core
from onegram.emulation.android_os import Parcelable
from onegram.emulation.java_lang_core import Comparable, Float, Float32, Integer, Math, Number, _Dual, float_string, value_string, wrap
from onegram.jcollections import _exc, _int32, jequals, jhash, natural_compare
from onegram.jvm import JavaObject, float32, java_class


def _check_not_null(reference, message):
    if reference is None:
        raise _exc('java.lang.NullPointerException', message)
    return reference


def _check_argument_finite(value, name):
    value = float32(value)
    if value != value:
        raise _exc('java.lang.IllegalArgumentException', name + ' must not be NaN')
    if math.isinf(value):
        raise _exc('java.lang.IllegalArgumentException', name + ' must not be infinite')
    return Float32(value)


def _float_divide(numerator, denominator):
    if denominator == 0:
        if numerator == 0 or numerator != numerator:
            return math.nan
        return math.copysign(math.inf, numerator) * math.copysign(1.0, denominator)
    return numerator / denominator


def _int_divide(numerator, denominator):
    if denominator == 0:
        raise _exc('java.lang.ArithmeticException', 'divide by zero')
    quotient = abs(numerator) // abs(denominator)
    return _int32(quotient if (numerator < 0) == (denominator < 0) else -quotient)


def _int_remainder(numerator, denominator):
    return _int32(numerator - denominator * _int_divide(numerator, denominator))


@java_class('android.util.Pair')
class Pair(JavaObject):
    def __init__(self, first, second):
        self.first = first
        self.second = second

    @staticmethod
    def create(first, second):
        return Pair(first, second)

    def equals(self, other):
        if not isinstance(other, Pair):
            return False
        return jequals(other.first, self.first) and jequals(other.second, self.second)

    def hashCode(self):
        return jhash(self.first) ^ jhash(self.second)

    def toString(self):
        return 'Pair{' + value_string(self.first) + ' ' + value_string(self.second) + '}'


def _separator(text):
    index = text.find('*')
    if index < 0:
        index = text.find('x')
    return index


@java_class('android.util.Size')
class Size(JavaObject):
    def __init__(self, width, height):
        self._width = _int32(int(width))
        self._height = _int32(int(height))

    def getWidth(self):
        return self._width

    def getHeight(self):
        return self._height

    def equals(self, other):
        if other is None:
            return False
        if self is other:
            return True
        return isinstance(other, Size) and self._width == other._width and self._height == other._height

    def toString(self):
        return '%dx%d' % (self._width, self._height)

    @staticmethod
    def parseSize(text):
        _check_not_null(text, 'string must not be null')
        index = _separator(text)
        if index < 0:
            raise _exc('java.lang.NumberFormatException', 'Invalid Size: "%s"' % text)
        try:
            return Size(Integer.parseInt(text[:index]), Integer.parseInt(text[index + 1:]))
        except java_lang.NumberFormatException:
            raise _exc('java.lang.NumberFormatException', 'Invalid Size: "%s"' % text)

    def hashCode(self):
        width = self._width & 0xffffffff
        return _int32(self._height ^ ((width << 16) | (width >> 16)))


@java_class('android.util.SizeF')
class SizeF(Parcelable):
    def __init__(self, width, height):
        self._width = _check_argument_finite(width, 'width')
        self._height = _check_argument_finite(height, 'height')

    def getWidth(self):
        return self._width

    def getHeight(self):
        return self._height

    def equals(self, other):
        if other is None:
            return False
        if self is other:
            return True
        return isinstance(other, SizeF) and self._width == other._width and self._height == other._height

    def toString(self):
        return float_string(self._width) + 'x' + float_string(self._height)

    @staticmethod
    def parseSizeF(text):
        _check_not_null(text, 'string must not be null')
        index = _separator(text)
        if index < 0:
            raise _exc('java.lang.NumberFormatException', 'Invalid SizeF: "%s"' % text)
        try:
            return SizeF(Float.parseFloat(text[:index]), Float.parseFloat(text[index + 1:]))
        except java_lang.IllegalArgumentException:
            raise _exc('java.lang.NumberFormatException', 'Invalid SizeF: "%s"' % text)

    def hashCode(self):
        return Float.floatToIntBits(self._width) ^ Float.floatToIntBits(self._height)

    def describeContents(self):
        return 0

    def writeToParcel(self, out, flags):
        out.writeFloat(self._width)
        out.writeFloat(self._height)


class _SizeFCreator(Parcelable.Creator):
    def createFromParcel(self, source):
        width = source.readFloat()
        height = source.readFloat()
        return SizeF(width, height)

    def newArray(self, size):
        return jvm.array_type(SizeF.__javaclass__)(int(size))


SizeF.CREATOR = jvm.register(_SizeFCreator, 'android.util.SizeF$1')()


def _hash_generic(*values):
    result = 1
    for value in values:
        result = _int32(((result << 5) - result) ^ jhash(value))
    return result


@java_class('android.util.Range')
class Range(JavaObject):
    def __init__(self, lower, upper):
        self._lower = _check_not_null(lower, 'lower must not be null')
        self._upper = _check_not_null(upper, 'upper must not be null')
        if natural_compare(lower, upper) > 0:
            raise _exc('java.lang.IllegalArgumentException', 'lower must be less than or equal to upper')

    @staticmethod
    def create(lower, upper):
        return Range(lower, upper)

    def getLower(self):
        return self._lower

    def getUpper(self):
        return self._upper

    def contains(self, value):
        _check_not_null(value, 'value must not be null')
        if isinstance(value, Range):
            return natural_compare(value._lower, self._lower) >= 0 and natural_compare(value._upper, self._upper) <= 0
        return natural_compare(value, self._lower) >= 0 and natural_compare(value, self._upper) <= 0

    def equals(self, other):
        if other is None:
            return False
        if self is other:
            return True
        return isinstance(other, Range) and jequals(self._lower, other._lower) and jequals(self._upper, other._upper)

    def clamp(self, value):
        _check_not_null(value, 'value must not be null')
        if natural_compare(value, self._lower) < 0:
            return self._lower
        if natural_compare(value, self._upper) > 0:
            return self._upper
        return value

    def intersect(self, *arguments):
        if len(arguments) == 1:
            other = _check_not_null(arguments[0], 'range must not be null')
            lower_order = natural_compare(other._lower, self._lower)
            upper_order = natural_compare(other._upper, self._upper)
            if lower_order <= 0 and upper_order >= 0:
                return self
            if lower_order >= 0 and upper_order <= 0:
                return other
            return Range.create(self._lower if lower_order <= 0 else other._lower, self._upper if upper_order >= 0 else other._upper)
        lower = _check_not_null(arguments[0], 'lower must not be null')
        upper = _check_not_null(arguments[1], 'upper must not be null')
        lower_order = natural_compare(lower, self._lower)
        upper_order = natural_compare(upper, self._upper)
        if lower_order <= 0 and upper_order >= 0:
            return self
        return Range.create(self._lower if lower_order <= 0 else lower, self._upper if upper_order >= 0 else upper)

    def extend(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], Range):
            other = arguments[0]
            lower_order = natural_compare(other._lower, self._lower)
            upper_order = natural_compare(other._upper, self._upper)
            if lower_order <= 0 and upper_order >= 0:
                return other
            if lower_order >= 0 and upper_order <= 0:
                return self
            return Range.create(self._lower if lower_order >= 0 else other._lower, self._upper if upper_order <= 0 else other._upper)
        if len(arguments) == 1:
            value = _check_not_null(arguments[0], 'value must not be null')
            return self.extend(value, value)
        lower = _check_not_null(arguments[0], 'lower must not be null')
        upper = _check_not_null(arguments[1], 'upper must not be null')
        lower_order = natural_compare(lower, self._lower)
        upper_order = natural_compare(upper, self._upper)
        if lower_order >= 0 and upper_order <= 0:
            return self
        return Range.create(self._lower if lower_order >= 0 else lower, self._upper if upper_order <= 0 else upper)

    def toString(self):
        return '[%s, %s]' % (value_string(self._lower), value_string(self._upper))

    def hashCode(self):
        return _hash_generic(self._lower, self._upper)


def _gcd(numerator, denominator):
    a = _int32(int(numerator))
    b = _int32(int(denominator))
    while b != 0:
        previous = b
        b = _int_remainder(a, b)
        a = previous
    return _int32(abs(a))


@java_class('android.util.Rational')
class Rational(Number, Comparable):
    def __init__(self, numerator, denominator):
        numerator = _int32(int(numerator))
        denominator = _int32(int(denominator))
        if denominator < 0:
            numerator = _int32(-numerator)
            denominator = _int32(-denominator)
        if denominator == 0 and numerator > 0:
            self._numerator, self._denominator = 1, 0
        elif denominator == 0 and numerator < 0:
            self._numerator, self._denominator = -1, 0
        elif denominator == 0:
            self._numerator, self._denominator = 0, 0
        elif numerator == 0:
            self._numerator, self._denominator = 0, 1
        else:
            divisor = _gcd(numerator, denominator)
            self._numerator = _int_divide(numerator, divisor)
            self._denominator = _int_divide(denominator, divisor)

    def getNumerator(self):
        return self._numerator

    def getDenominator(self):
        return self._denominator

    def isNaN(self):
        return self._denominator == 0 and self._numerator == 0

    def isInfinite(self):
        return self._numerator != 0 and self._denominator == 0

    def isFinite(self):
        return self._denominator != 0

    def isZero(self):
        return self.isFinite() and self._numerator == 0

    def _is_positive_infinity(self):
        return self._denominator == 0 and self._numerator > 0

    def _is_negative_infinity(self):
        return self._denominator == 0 and self._numerator < 0

    def equals(self, other):
        return isinstance(other, Rational) and self._numerator == other._numerator and self._denominator == other._denominator

    def toString(self):
        if self.isNaN():
            return 'NaN'
        if self._is_positive_infinity():
            return 'Infinity'
        if self._is_negative_infinity():
            return '-Infinity'
        return '%d/%d' % (self._numerator, self._denominator)

    def toFloat(self):
        return self.floatValue()

    def hashCode(self):
        numerator = self._numerator & 0xffffffff
        return _int32(self._denominator ^ ((numerator << 16) | (numerator >> 16)))

    @staticmethod
    def gcd(numerator, denominator):
        return _gcd(numerator, denominator)

    def doubleValue(self):
        return _float_divide(float(self._numerator), float(self._denominator))

    def floatValue(self):
        return Float32(float32(_float_divide(float32(self._numerator), float32(self._denominator))))

    def intValue(self):
        if self._is_positive_infinity():
            return java_lang_core._INT_MAX
        if self._is_negative_infinity():
            return java_lang_core._INT_MIN
        if self.isNaN():
            return 0
        return _int_divide(self._numerator, self._denominator)

    def longValue(self):
        if self._is_positive_infinity():
            return java_lang_core._LONG_MAX
        if self._is_negative_infinity():
            return java_lang_core._LONG_MIN
        if self.isNaN():
            return 0
        return _int_divide(self._numerator, self._denominator)

    def shortValue(self):
        return wrap(self.intValue(), 16)

    def compareTo(self, other):
        _check_not_null(other, 'another must not be null')
        if self.equals(other):
            return 0
        if self.isNaN():
            return 1
        if other.isNaN():
            return -1
        if self._is_positive_infinity() or other._is_negative_infinity():
            return 1
        if self._is_negative_infinity() or other._is_positive_infinity():
            return -1
        mine = self._numerator * other._denominator
        theirs = other._numerator * self._denominator
        return (mine > theirs) - (mine < theirs)

    @staticmethod
    def parseRational(text):
        _check_not_null(text, 'string must not be null')
        if text == 'NaN':
            return Rational.NaN
        if text == 'Infinity':
            return Rational.POSITIVE_INFINITY
        if text == '-Infinity':
            return Rational.NEGATIVE_INFINITY
        index = text.find(':')
        if index < 0:
            index = text.find('/')
        if index < 0:
            raise _exc('java.lang.NumberFormatException', 'Invalid Rational: "%s"' % text)
        try:
            return Rational(Integer.parseInt(text[:index]), Integer.parseInt(text[index + 1:]))
        except java_lang.NumberFormatException:
            raise _exc('java.lang.NumberFormatException', 'Invalid Rational: "%s"' % text)


Rational.NaN = Rational(0, 0)
Rational.POSITIVE_INFINITY = Rational(1, 0)
Rational.NEGATIVE_INFINITY = Rational(-1, 0)
Rational.ZERO = Rational(0, 1)

_SIGN_SHIFT = 15
_EXPONENT_SHIFT = 10
_SIGN_MASK = 0x8000
_SHIFTED_EXPONENT_MASK = 0x1f
_SIGNIFICAND_MASK = 0x3ff
_EXPONENT_SIGNIFICAND_MASK = 0x7fff
_EXPONENT_BIAS = 15
_FP32_DENORMAL_MAGIC = 126 << 23
_FP32_DENORMAL_FLOAT = Float.intBitsToFloat(_FP32_DENORMAL_MAGIC)
_HALF_NAN = 0x7e00
_HALF_POSITIVE_INFINITY = 0x7c00


def _short(value):
    return wrap(int(value), 16)


def _half_is_nan(h):
    return (h & _EXPONENT_SIGNIFICAND_MASK) > _HALF_POSITIVE_INFINITY


def _half_ordered(h):
    return 0x8000 - (h & 0xffff) if h & _SIGN_MASK else h & 0xffff


def _half_less(x, y):
    return not _half_is_nan(x) and not _half_is_nan(y) and _half_ordered(x) < _half_ordered(y)


def _half_greater(x, y):
    return not _half_is_nan(x) and not _half_is_nan(y) and _half_ordered(x) > _half_ordered(y)


def _half_compare(x, y):
    x = _short(x)
    y = _short(y)
    if _half_less(x, y):
        return -1
    if _half_greater(x, y):
        return 1
    x_bits = _HALF_NAN if _half_is_nan(x) else x
    y_bits = _HALF_NAN if _half_is_nan(y) else y
    return 0 if x_bits == y_bits else (-1 if x_bits < y_bits else 1)


def _half_to_int_bits(h):
    h = _short(h)
    return _HALF_NAN if (h & _EXPONENT_SIGNIFICAND_MASK) > _HALF_POSITIVE_INFINITY else h & 0xffff


def _half_to_float(h):
    bits = int(h) & 0xffff
    sign = bits & _SIGN_MASK
    exponent = (bits >> _EXPONENT_SHIFT) & _SHIFTED_EXPONENT_MASK
    significand = bits & _SIGNIFICAND_MASK
    out_exponent = 0
    out_significand = 0
    if exponent == 0:
        if significand != 0:
            value = float32(Float.intBitsToFloat(_FP32_DENORMAL_MAGIC + significand) - _FP32_DENORMAL_FLOAT)
            return Float32(value if sign == 0 else -value)
    else:
        out_significand = significand << 13
        if exponent == 0x1f:
            out_exponent = 0xff
            if out_significand != 0:
                out_significand |= 0x400000
        else:
            out_exponent = exponent - _EXPONENT_BIAS + 127
    return Float.intBitsToFloat((sign << 16) | (out_exponent << 23) | out_significand)


def _float_to_half(value):
    bits = struct.unpack('<I', struct.pack('<f', float32(value)))[0]
    sign = bits >> 31
    exponent = (bits >> 23) & 0xff
    significand = bits & 0x7fffff
    out_exponent = 0
    out_significand = 0
    if exponent == 0xff:
        out_exponent = 0x1f
        out_significand = 0x200 if significand != 0 else 0
    else:
        exponent = exponent - 127 + _EXPONENT_BIAS
        if exponent >= 0x1f:
            out_exponent = 0x1f
        elif exponent <= 0:
            if exponent >= -10:
                significand |= 0x800000
                shift = 14 - exponent
                out_significand = significand >> shift
                low = significand & ((1 << shift) - 1)
                halfway = 1 << (shift - 1)
                if low + (out_significand & 1) > halfway:
                    out_significand += 1
        else:
            out_exponent = exponent
            out_significand = significand >> 13
            if (significand & 0x1fff) + (out_significand & 0x1) > 0x1000:
                out_significand += 1
    return _short((sign << _SIGN_SHIFT) | (out_exponent << _EXPONENT_SHIFT) + out_significand)


def _half_round_result(result):
    if _half_is_nan(_short(result)):
        result |= _HALF_NAN
    return _short(result)


def _half_rint(h):
    bits = int(h) & 0xffff
    magnitude = bits & _EXPONENT_SIGNIFICAND_MASK
    result = bits
    if magnitude < 0x3c00:
        result &= _SIGN_MASK
        if magnitude > 0x3800:
            result |= 0x3c00
    elif magnitude < 0x6400:
        exponent = 25 - (magnitude >> 10)
        mask = (1 << exponent) - 1
        result += (1 << (exponent - 1)) - (~(magnitude >> exponent) & 1)
        result &= ~mask
    return _half_round_result(result)


def _half_ceil(h):
    bits = int(h) & 0xffff
    magnitude = bits & _EXPONENT_SIGNIFICAND_MASK
    result = bits
    if magnitude < 0x3c00:
        result &= _SIGN_MASK
        result |= 0x3c00 & -(~(bits >> 15) & (1 if magnitude != 0 else 0))
    elif magnitude < 0x6400:
        magnitude = 25 - (magnitude >> 10)
        mask = (1 << magnitude) - 1
        result += mask & ((bits >> 15) - 1)
        result &= ~mask
    return _half_round_result(result)


def _half_floor(h):
    bits = int(h) & 0xffff
    magnitude = bits & _EXPONENT_SIGNIFICAND_MASK
    result = bits
    if magnitude < 0x3c00:
        result &= _SIGN_MASK
        result |= 0x3c00 & (0xffff if bits > 0x8000 else 0)
    elif magnitude < 0x6400:
        magnitude = 25 - (magnitude >> 10)
        mask = (1 << magnitude) - 1
        result += mask & -(bits >> 15)
        result &= ~mask
    return _half_round_result(result)


def _half_trunc(h):
    bits = int(h) & 0xffff
    magnitude = bits & _EXPONENT_SIGNIFICAND_MASK
    result = bits
    if magnitude < 0x3c00:
        result &= _SIGN_MASK
    elif magnitude < 0x6400:
        magnitude = 25 - (magnitude >> 10)
        result &= ~((1 << magnitude) - 1)
    return _short(result)


def _half_hex_string(h):
    bits = int(h) & 0xffff
    sign = bits >> _SIGN_SHIFT
    exponent = (bits >> _EXPONENT_SHIFT) & _SHIFTED_EXPONENT_MASK
    significand = bits & _SIGNIFICAND_MASK
    if exponent == 0x1f:
        if significand == 0:
            return ('-' if sign != 0 else '') + 'Infinity'
        return 'NaN'
    prefix = '-' if sign == 1 else ''
    digits = '%x' % significand
    stripped = digits.rstrip('0')
    if len(digits) - len(stripped) >= 2:
        digits = stripped
    if exponent == 0:
        if significand == 0:
            return prefix + '0x0.0p0'
        return prefix + '0x0.' + digits + 'p-14'
    return prefix + '0x1.' + digits + 'p' + str(exponent - _EXPONENT_BIAS)


def _half_to_string(h):
    return float_string(_half_to_float(h))


def _half_equals(x, y):
    x = _short(x)
    y = _short(y)
    if _half_is_nan(x) or _half_is_nan(y):
        return False
    return x == y or ((x | y) & _EXPONENT_SIGNIFICAND_MASK) == 0


@java_class('android.util.Half')
class Half(Number, Comparable):
    SIZE = 16
    EPSILON = 0x1400
    MAX_EXPONENT = 15
    MIN_EXPONENT = -14
    LOWEST_VALUE = _short(0xfbff)
    MAX_VALUE = 0x7bff
    MIN_NORMAL = 0x0400
    MIN_VALUE = 0x0001
    NaN = _HALF_NAN
    NEGATIVE_INFINITY = _short(0xfc00)
    NEGATIVE_ZERO = _short(0x8000)
    POSITIVE_INFINITY = _HALF_POSITIVE_INFINITY
    POSITIVE_ZERO = 0x0000

    def __init__(self, value):
        if isinstance(value, str):
            self._value = _float_to_half(Float.parseFloat(value))
        elif isinstance(value, float):
            self._value = _float_to_half(value)
        else:
            self._value = _short(value)

    def halfValue(self):
        return self._value

    def byteValue(self):
        return wrap(Math._to_int(_half_to_float(self._value), 32), 8)

    def shortValue(self):
        return wrap(Math._to_int(_half_to_float(self._value), 32), 16)

    def intValue(self):
        return Math._to_int(_half_to_float(self._value), 32)

    def longValue(self):
        return Math._to_int(_half_to_float(self._value), 64)

    def floatValue(self):
        return _half_to_float(self._value)

    def doubleValue(self):
        return float(_half_to_float(self._value))

    def compareTo(self, other):
        return _half_compare(self._value, other._value)

    isNaN = _Dual(lambda h: _half_is_nan(_short(h)), lambda self: _half_is_nan(self._value))
    equals = _Dual(_half_equals, lambda self, other: isinstance(other, Half) and _half_to_int_bits(other._value) == _half_to_int_bits(self._value))
    hashCode = _Dual(_half_to_int_bits, lambda self: _half_to_int_bits(self._value))
    toString = _Dual(_half_to_string, lambda self: _half_to_string(self._value))

    @staticmethod
    def compare(x, y):
        return _half_compare(x, y)

    @staticmethod
    def halfToShortBits(h):
        h = _short(h)
        return _HALF_NAN if (h & _EXPONENT_SIGNIFICAND_MASK) > _HALF_POSITIVE_INFINITY else h

    @staticmethod
    def halfToIntBits(h):
        return _half_to_int_bits(h)

    @staticmethod
    def halfToRawIntBits(h):
        return int(h) & 0xffff

    @staticmethod
    def intBitsToHalf(bits):
        return _short(int(bits) & 0xffff)

    @staticmethod
    def copySign(magnitude, sign):
        return _short((int(sign) & _SIGN_MASK) | (int(magnitude) & _EXPONENT_SIGNIFICAND_MASK))

    @staticmethod
    def abs(h):
        return _short(int(h) & _EXPONENT_SIGNIFICAND_MASK)

    @staticmethod
    def round(h):
        return _half_rint(h)

    @staticmethod
    def ceil(h):
        return _half_ceil(h)

    @staticmethod
    def floor(h):
        return _half_floor(h)

    @staticmethod
    def trunc(h):
        return _half_trunc(h)

    @staticmethod
    def min(x, y):
        x = _short(x)
        y = _short(y)
        if _half_is_nan(x) or _half_is_nan(y):
            return _HALF_NAN
        if (x & _EXPONENT_SIGNIFICAND_MASK) == 0 and (y & _EXPONENT_SIGNIFICAND_MASK) == 0:
            return x if x & _SIGN_MASK else y
        return x if _half_ordered(x) < _half_ordered(y) else y

    @staticmethod
    def max(x, y):
        x = _short(x)
        y = _short(y)
        if _half_is_nan(x) or _half_is_nan(y):
            return _HALF_NAN
        if (x & _EXPONENT_SIGNIFICAND_MASK) == 0 and (y & _EXPONENT_SIGNIFICAND_MASK) == 0:
            return y if x & _SIGN_MASK else x
        return x if _half_ordered(x) > _half_ordered(y) else y

    @staticmethod
    def less(x, y):
        return _half_less(_short(x), _short(y))

    @staticmethod
    def lessEquals(x, y):
        x = _short(x)
        y = _short(y)
        return not _half_is_nan(x) and not _half_is_nan(y) and _half_ordered(x) <= _half_ordered(y)

    @staticmethod
    def greater(x, y):
        return _half_greater(_short(x), _short(y))

    @staticmethod
    def greaterEquals(x, y):
        x = _short(x)
        y = _short(y)
        return not _half_is_nan(x) and not _half_is_nan(y) and _half_ordered(x) >= _half_ordered(y)

    @staticmethod
    def getSign(h):
        return 1 if (int(h) & _SIGN_MASK) == 0 else -1

    @staticmethod
    def getExponent(h):
        return ((int(h) >> _EXPONENT_SHIFT) & _SHIFTED_EXPONENT_MASK) - _EXPONENT_BIAS

    @staticmethod
    def getSignificand(h):
        return int(h) & _SIGNIFICAND_MASK

    @staticmethod
    def isInfinite(h):
        return (int(h) & _EXPONENT_SIGNIFICAND_MASK) == _HALF_POSITIVE_INFINITY

    @staticmethod
    def isNormalized(h):
        return (int(h) & _HALF_POSITIVE_INFINITY) != 0 and (int(h) & _HALF_POSITIVE_INFINITY) != _HALF_POSITIVE_INFINITY

    @staticmethod
    def toFloat(h):
        return _half_to_float(h)

    @staticmethod
    def toHalf(value):
        return _float_to_half(value)

    @staticmethod
    def valueOf(value):
        return Half(value)

    @staticmethod
    def parseHalf(text):
        return _float_to_half(Float.parseFloat(text))

    @staticmethod
    def toHexString(h):
        return _half_hex_string(h)


def _mutable(name, coerce):
    def __init__(self, value):
        self.value = coerce(value)
    return jvm.register(type(name.rsplit('.', 1)[-1], (JavaObject,), {'__module__': __name__, '__init__': __init__}), name)


MutableBoolean = _mutable('android.util.MutableBoolean', bool)
MutableByte = _mutable('android.util.MutableByte', lambda value: wrap(int(value), 8))
MutableChar = _mutable('android.util.MutableChar', lambda value: value if isinstance(value, str) else chr(int(value) & 0xffff))
MutableDouble = _mutable('android.util.MutableDouble', float)
MutableFloat = _mutable('android.util.MutableFloat', lambda value: Float32(float32(value)))
MutableInt = _mutable('android.util.MutableInt', lambda value: wrap(int(value), 32))
MutableLong = _mutable('android.util.MutableLong', lambda value: wrap(int(value), 64))
MutableShort = _mutable('android.util.MutableShort', lambda value: wrap(int(value), 16))


@java_class('android.util.LayoutDirection')
class LayoutDirection(JavaObject):
    UNDEFINED = -1
    LTR = 0
    RTL = 1
    INHERIT = 2
    LOCALE = 3
