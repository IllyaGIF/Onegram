import math
import re
import struct
import sys
import time
import unicodedata

from onegram import jcollections, jvm
from onegram.jvm import Float32, JavaObject, PRIMITIVES, float32, java_class, java_interface, signature

_INT_MIN = -2147483648
_INT_MAX = 2147483647
_LONG_MIN = -9223372036854775808
_LONG_MAX = 9223372036854775807
_ASTRAL = re.compile('[\U00010000-\U0010ffff]')


def _exc(name, message=None):
    return jcollections._exc(name, message)


def wrap(value, bits):
    mask = (1 << bits) - 1
    value = int(value) & mask
    return value - (1 << bits) if value >> (bits - 1) else value


def _split_astral(match):
    code = ord(match.group(0)) - 0x10000
    return chr(0xd800 + (code >> 10)) + chr(0xdc00 + (code & 0x3ff))


def utf16(text):
    if text.isascii():
        return text
    return _ASTRAL.sub(_split_astral, text)


def compose(units):
    if units.isascii():
        return units
    return units.encode('utf-16-le', 'surrogatepass').decode('utf-16-le', 'surrogatepass')


def _shortest(value, digits_limit, check):
    for precision in range(1, digits_limit + 1):
        text = '%.*e' % (precision - 1, value)
        if check(float(text)):
            return text
    return '%.*e' % (digits_limit - 1, value)


def _java_decimal(value, is_float):
    if value != value:
        return 'NaN'
    if value in (math.inf, -math.inf):
        return 'Infinity' if value > 0 else '-Infinity'
    if value == 0.0:
        return '-0.0' if math.copysign(1.0, value) < 0 else '0.0'
    if is_float:
        target = float32(value)
        scientific = _shortest(target, 9, lambda candidate: float32(candidate) == target)
    else:
        scientific = _shortest(value, 17, lambda candidate: candidate == value)
    mantissa, exponent = scientific.split('e')
    exponent = int(exponent)
    sign = ''
    if mantissa.startswith('-'):
        sign = '-'
        mantissa = mantissa[1:]
    digits = mantissa.replace('.', '').rstrip('0') or '0'
    magnitude = abs(value)
    if 1e-3 <= magnitude < 1e7:
        point = exponent + 1
        if point <= 0:
            text = '0.' + '0' * (-point) + digits
        elif point >= len(digits):
            text = digits + '0' * (point - len(digits)) + '.0'
        else:
            text = digits[:point] + '.' + digits[point:]
        return sign + text
    return '%s%s.%sE%d' % (sign, digits[0], digits[1:] or '0', exponent)


def float_string(value):
    return _java_decimal(value, True)


def double_string(value):
    return _java_decimal(value, False)


def value_string(value):
    if value is None:
        return 'null'
    if value is True:
        return 'true'
    if value is False:
        return 'false'
    if isinstance(value, str):
        return value
    if isinstance(value, (Float32, Float)):
        return float_string(value)
    if isinstance(value, float):
        return double_string(value)
    if isinstance(value, int):
        return str(int(value))
    java = getattr(type(value), '__javaclass__', None)
    if java is not None and java.isArray():
        component = java.getComponentType()
        if component is not None and component.getName() == 'char':
            return '[C@%x' % (id(value) & 0x7fffffff)
        return '%s@%x' % (java.getName(), id(value) & 0x7fffffff)
    method = getattr(value, 'toString', None)
    if callable(method):
        result = method()
        return 'null' if result is None else str(result)
    return str(value)


def _char(value):
    if isinstance(value, str):
        return value
    return chr(int(value) & 0xffff)


def _code(value):
    if isinstance(value, str):
        return ord(value) if len(value) == 1 else ord(value[0])
    return int(value)


@java_class('java.lang.Object')
class Object(JavaObject):
    def __init__(self):
        pass

    @signature(returns='int')
    def hashCode(self):
        return JavaObject.hashCode(self)

    @signature('java.lang.Object', returns='boolean')
    def equals(self, other):
        return JavaObject.equals(self, other)

    @signature(returns='java.lang.String')
    def toString(self):
        return JavaObject.toString(self)


@java_interface('java.lang.CharSequence')
class CharSequence(JavaObject):
    __java_isinstance__ = staticmethod(lambda value: isinstance(value, str) or (hasattr(type(value), 'charAt') and hasattr(type(value), 'length')))

    def length(self):
        return len(utf16(str(self.toString())))

    def charAt(self, index):
        return String.charAt(str(self.toString()), index)

    def subSequence(self, start, end):
        return String.substring(str(self.toString()), start, end)

    def isEmpty(self):
        return self.length() == 0

    def chars(self):
        return String.chars(str(self.toString()))

    def codePoints(self):
        return String.codePoints(str(self.toString()))

    @staticmethod
    def compare(left, right):
        return String.compareTo(str(left.toString() if not isinstance(left, str) else left), str(right.toString() if not isinstance(right, str) else right))


@java_interface('java.lang.Comparable')
class Comparable(JavaObject):
    __java_isinstance__ = staticmethod(lambda value: isinstance(value, (str, int, float)) or hasattr(type(value), 'compareTo'))

    def compareTo(self, other):
        raise _exc('java.lang.AbstractMethodError', 'compareTo')


@java_interface('java.lang.Runnable')
class Runnable(JavaObject):
    __java_isinstance__ = staticmethod(lambda value: callable(value) or hasattr(type(value), 'run'))

    def run(self):
        raise _exc('java.lang.AbstractMethodError', 'run')


@java_interface('java.lang.Iterable')
class Iterable(JavaObject):
    __java_isinstance__ = staticmethod(lambda value: hasattr(value, '__iter__') and not isinstance(value, (str, bytes)) or hasattr(type(value), 'iterator'))

    def forEach(self, action):
        iterator = self.iterator()
        while iterator.hasNext():
            jcollections._call(action, iterator.next(), method='accept')

    def spliterator(self):
        return self.iterator()

    def __iter__(self):
        iterator = self.iterator()
        while iterator.hasNext():
            yield iterator.next()


@java_interface('java.lang.AutoCloseable')
class AutoCloseable(JavaObject):
    def close(self):
        raise _exc('java.lang.AbstractMethodError', 'close')


@java_interface('java.lang.Cloneable')
class Cloneable(JavaObject):
    __java_isinstance__ = staticmethod(lambda value: hasattr(value, 'clone'))


@java_interface('java.lang.Appendable')
class Appendable(JavaObject):
    pass


@java_interface('java.lang.Readable')
class Readable(JavaObject):
    pass


def _parse_integer(text, radix, bits, unsigned=False):
    if text is None:
        raise _exc('java.lang.NumberFormatException', 'Cannot parse null string: null' if bits == 32 else 'null')
    original = text
    text = str(text)
    radix = int(radix)
    if radix < 2 or radix > 36:
        raise _exc('java.lang.NumberFormatException', 'radix %d out of range' % radix)
    if not text:
        raise _exc('java.lang.NumberFormatException', 'For input string: "%s"%s' % (original, '' if radix == 10 else ' under radix %d' % radix))
    sign = 1
    body = text
    if body[0] in '+-':
        if body[0] == '-':
            if unsigned:
                raise _exc('java.lang.NumberFormatException', 'Illegal leading minus sign on unsigned string %s.' % original)
            sign = -1
        body = body[1:]
    if not body or any(_digit_value(char, radix) < 0 for char in body):
        raise _exc('java.lang.NumberFormatException', 'For input string: "%s"%s' % (original, '' if radix == 10 else ' under radix %d' % radix))
    value = 0
    for char in body:
        value = value * radix + _digit_value(char, radix)
    value *= sign
    if unsigned:
        if value >= (1 << bits):
            raise _exc('java.lang.NumberFormatException', 'String value %s exceeds range of unsigned %s.' % (original, 'int' if bits == 32 else 'long'))
        return wrap(value, bits)
    minimum = -(1 << (bits - 1))
    maximum = (1 << (bits - 1)) - 1
    if value < minimum or value > maximum:
        if bits <= 16:
            raise _exc('java.lang.NumberFormatException', 'Value out of range. Value:"%s" Radix:%d' % (original, radix))
        raise _exc('java.lang.NumberFormatException', 'For input string: "%s"%s' % (original, '' if radix == 10 else ' under radix %d' % radix))
    return value


def _digit_value(char, radix):
    if '0' <= char <= '9':
        value = ord(char) - 48
    elif 'a' <= char <= 'z':
        value = ord(char) - 87
    elif 'A' <= char <= 'Z':
        value = ord(char) - 55
    else:
        decimal = unicodedata.decimal(char, -1)
        if decimal >= 0:
            value = decimal
        elif 'Ａ' <= char <= 'Ｚ':
            value = ord(char) - 0xff21 + 10
        elif 'ａ' <= char <= 'ｚ':
            value = ord(char) - 0xff41 + 10
        else:
            return -1
    return value if value < radix else -1


def _to_radix(value, radix):
    radix = int(radix)
    if radix < 2 or radix > 36:
        radix = 10
    if value == 0:
        return '0'
    digits = '0123456789abcdefghijklmnopqrstuvwxyz'
    negative = value < 0
    value = abs(value)
    result = []
    while value:
        value, remainder = divmod(value, radix)
        result.append(digits[remainder])
    return ('-' if negative else '') + ''.join(reversed(result))


def _decode(text, bits):
    text = str(text)
    if not text:
        raise _exc('java.lang.NumberFormatException', 'Zero length string')
    index = 0
    negative = False
    if text[0] in '+-':
        negative = text[0] == '-'
        index = 1
    radix = 10
    if text.startswith(('0x', '0X'), index):
        radix = 16
        index += 2
    elif text.startswith('#', index):
        radix = 16
        index += 1
    elif text.startswith('0', index) and len(text) > index + 1:
        radix = 8
        index += 1
    body = text[index:]
    if body.startswith(('-', '+')):
        raise _exc('java.lang.NumberFormatException', 'Sign character in wrong position')
    value = _parse_integer(('-' if negative else '') + body, radix, bits)
    return value


class _IntegerBox(int):
    _bits = 32

    def __new__(cls, value=0):
        if isinstance(value, str):
            value = _parse_integer(value, 10, cls._bits)
        return int.__new__(cls, wrap(value, cls._bits))

    def intValue(self):
        return wrap(self, 32)

    def longValue(self):
        return int(self)

    def shortValue(self):
        return wrap(self, 16)

    def byteValue(self):
        return wrap(self, 8)

    def floatValue(self):
        return Float32(float32(int(self)))

    def doubleValue(self):
        return float(int(self))

    def toString(self):
        return str(int(self))

    def hashCode(self):
        if self._bits == 64:
            value = int(self) & 0xffffffffffffffff
            return wrap(value ^ (value >> 32), 32)
        return wrap(int(self), 32)

    def equals(self, other):
        return isinstance(other, int) and not isinstance(other, bool) and (not isinstance(other, _IntegerBox) or other._bits == self._bits or type(other) is BoxedInt or type(self) is BoxedInt) and int(other) == int(self)

    def compareTo(self, other):
        return (int(self) > int(other)) - (int(self) < int(other))

    getClass = jvm._GetClass()

    def __repr__(self):
        return str(int(self))

    def __str__(self):
        return str(int(self))

    __hash__ = int.__hash__

    def __eq__(self, other):
        return int.__eq__(self, other)

    def __ne__(self, other):
        return int.__ne__(self, other)


@java_class('java.lang.Number')
class Number(JavaObject):
    __java_isinstance__ = staticmethod(lambda value: isinstance(value, (int, float)) and not isinstance(value, bool))

    def byteValue(self):
        return wrap(self.intValue(), 8)

    def shortValue(self):
        return wrap(self.intValue(), 16)


def _integer_statics(cls, bits, primitive):
    minimum = -(1 << (bits - 1))
    maximum = (1 << (bits - 1)) - 1
    mask = (1 << bits) - 1
    cls.TYPE = PRIMITIVES[primitive][0].java_class
    cls.MIN_VALUE = minimum
    cls.MAX_VALUE = maximum
    cls.SIZE = bits
    cls.BYTES = bits // 8
    cls.valueOf = staticmethod(lambda value, radix=10: cls(_parse_integer(value, radix, bits) if isinstance(value, str) else wrap(value, bits)))
    cls.compare = staticmethod(lambda left, right: (int(left) > int(right)) - (int(left) < int(right)))
    cls.hashCode = _hash_dual(cls, bits)
    cls.toString = _to_string_dual(cls)
    cls.decode = staticmethod(lambda text: cls(_decode(text, bits)))
    cls.toUnsignedString = staticmethod(lambda value, radix=10: _to_radix(int(value) & mask, radix))
    cls.compareUnsigned = staticmethod(lambda left, right: ((int(left) & mask) > (int(right) & mask)) - ((int(left) & mask) < (int(right) & mask)))
    cls.max = staticmethod(lambda left, right: max(int(left), int(right)))
    cls.min = staticmethod(lambda left, right: min(int(left), int(right)))
    cls.sum = staticmethod(lambda left, right: wrap(int(left) + int(right), bits))
    if bits >= 32:
        cls.toHexString = staticmethod(lambda value: '%x' % (int(value) & mask))
        cls.toOctalString = staticmethod(lambda value: '%o' % (int(value) & mask))
        cls.toBinaryString = staticmethod(lambda value: bin(int(value) & mask)[2:])
        cls.signum = staticmethod(lambda value: (int(value) > 0) - (int(value) < 0))
        cls.bitCount = staticmethod(lambda value: bin(int(value) & mask).count('1'))
        cls.highestOneBit = staticmethod(lambda value: wrap(1 << ((int(value) & mask).bit_length() - 1), bits) if int(value) & mask else 0)
        cls.lowestOneBit = staticmethod(lambda value: wrap(int(value) & -int(value), bits))
        cls.numberOfLeadingZeros = staticmethod(lambda value: bits - (int(value) & mask).bit_length())
        cls.numberOfTrailingZeros = staticmethod(lambda value: bits if not int(value) & mask else ((int(value) & mask) & -(int(value) & mask)).bit_length() - 1)
        cls.reverse = staticmethod(lambda value: wrap(int('{:0{width}b}'.format(int(value) & mask, width=bits)[::-1], 2), bits))
        cls.reverseBytes = staticmethod(lambda value: wrap(int.from_bytes((int(value) & mask).to_bytes(bits // 8, 'big'), 'little'), bits))
        cls.rotateLeft = staticmethod(lambda value, distance: wrap(((int(value) & mask) << (int(distance) % bits)) | ((int(value) & mask) >> ((bits - int(distance) % bits) % bits)), bits))
        cls.rotateRight = staticmethod(lambda value, distance: wrap(((int(value) & mask) >> (int(distance) % bits)) | ((int(value) & mask) << ((bits - int(distance) % bits) % bits)), bits))
        cls.divideUnsigned = staticmethod(lambda left, right: wrap((int(left) & mask) // _nonzero(int(right) & mask), bits))
        cls.remainderUnsigned = staticmethod(lambda left, right: wrap((int(left) & mask) % _nonzero(int(right) & mask), bits))
        cls.toUnsignedLong = staticmethod(lambda value: int(value) & 0xffffffff)
    else:
        cls.toUnsignedInt = staticmethod(lambda value: int(value) & mask)
        cls.toUnsignedLong = staticmethod(lambda value: int(value) & mask)
        cls.reverseBytes = staticmethod(lambda value: wrap(int.from_bytes((int(value) & mask).to_bytes(bits // 8, 'big'), 'little'), bits))


def _nonzero(value):
    if value == 0:
        raise _exc('java.lang.ArithmeticException', '/ by zero')
    return value


class _Dual(object):
    def __init__(self, static, instance):
        self._static = static
        self._instance = instance

    def __get__(self, instance, owner):
        if instance is None:
            return self._static
        return self._instance.__get__(instance, owner)


def _hash_dual(cls, bits):
    def static(value):
        if bits == 64:
            value = int(value) & 0xffffffffffffffff
            return wrap(value ^ (value >> 32), 32)
        return wrap(int(value), 32)
    return _Dual(static, _IntegerBox.hashCode)


def _to_string_dual(cls):
    return _Dual(lambda value, radix=10: _to_radix(int(value), radix), _IntegerBox.toString)


@java_class('java.lang.Integer')
class Integer(_IntegerBox):
    _bits = 32
    __java_isinstance__ = staticmethod(lambda value: isinstance(value, int) and not isinstance(value, bool) and (not isinstance(value, _IntegerBox) or type(value) in (Integer, BoxedInt)))

    @staticmethod
    def parseInt(value, radix=10):
        return _parse_integer(value, radix, 32)

    @staticmethod
    def parseUnsignedInt(value, radix=10):
        return _parse_integer(value, radix, 32, True)

    @staticmethod
    def getInteger(name, default=None):
        value = System.getProperty(name)
        try:
            return Integer(_decode(value, 32)) if value is not None else default
        except Exception:
            return default


@java_class('java.lang.Long')
class Long(_IntegerBox):
    _bits = 64
    __java_isinstance__ = staticmethod(lambda value: isinstance(value, int) and not isinstance(value, bool) and (not isinstance(value, _IntegerBox) or type(value) in (Long, BoxedInt)))

    @staticmethod
    def parseLong(value, radix=10):
        return _parse_integer(value, radix, 64)

    @staticmethod
    def parseUnsignedLong(value, radix=10):
        return _parse_integer(value, radix, 64, True)

    @staticmethod
    def getLong(name, default=None):
        value = System.getProperty(name)
        try:
            return Long(_decode(value, 64)) if value is not None else default
        except Exception:
            return default


@java_class('java.lang.Short')
class Short(_IntegerBox):
    _bits = 16
    __java_isinstance__ = staticmethod(lambda value: isinstance(value, int) and not isinstance(value, bool) and (not isinstance(value, _IntegerBox) or type(value) in (Short, BoxedInt)))

    @staticmethod
    def parseShort(value, radix=10):
        return _parse_integer(value, radix, 16)


@java_class('java.lang.Byte')
class Byte(_IntegerBox):
    _bits = 8
    __java_isinstance__ = staticmethod(lambda value: isinstance(value, int) and not isinstance(value, bool) and (not isinstance(value, _IntegerBox) or type(value) in (Byte, BoxedInt)))

    @staticmethod
    def parseByte(value, radix=10):
        return _parse_integer(value, radix, 8)


_integer_statics(Integer, 32, 'int')
_integer_statics(Long, 64, 'long')
_integer_statics(Short, 16, 'short')
_integer_statics(Byte, 8, 'byte')


class BoxedInt(_IntegerBox):
    _bits = 64

    def __new__(cls, value=0):
        return int.__new__(cls, int(value))

    def getClass(self):
        return (Integer if _INT_MIN <= int(self) <= _INT_MAX else Long).__javaclass__

    def hashCode(self):
        if _INT_MIN <= int(self) <= _INT_MAX:
            return int(self)
        value = int(self) & 0xffffffffffffffff
        return wrap(value ^ (value >> 32), 32)


def _parse_double(text):
    if text is None:
        raise _exc('java.lang.NullPointerException')
    original = text
    text = str(text).strip(' \t\n\r\x0b\x0c\x00\x01\x02\x03\x04\x05\x06\x07\x08\x0e\x0f\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f')
    body = text
    if body[-1:] in ('d', 'D', 'f', 'F') and not body.lower().endswith('infinity') and not body.lower().startswith(('0x', '-0x', '+0x')):
        body = body[:-1]
    elif body[-1:] in ('d', 'D', 'f', 'F') and body.lower().lstrip('+-').startswith('0x') and 'p' in body.lower():
        body = body[:-1]
    sign = ''
    unsigned = body
    if unsigned[:1] in '+-':
        sign = unsigned[0]
        unsigned = unsigned[1:]
    if unsigned in ('Infinity', 'NaN'):
        return float(sign + ('inf' if unsigned == 'Infinity' else 'nan'))
    if unsigned.lower().startswith('0x'):
        try:
            return float.fromhex(sign + unsigned)
        except ValueError:
            raise _exc('java.lang.NumberFormatException', 'For input string: "%s"' % original)
    if not re.fullmatch(r'(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?', unsigned):
        raise _exc('java.lang.NumberFormatException', 'empty String' if not text else 'For input string: "%s"' % original)
    return float(sign + unsigned)


class _FloatBox(float):
    _float = False

    def floatValue(self):
        return Float32(float32(self))

    def doubleValue(self):
        return float(self)

    def intValue(self):
        return Math._to_int(float(self), 32)

    def longValue(self):
        return Math._to_int(float(self), 64)

    def shortValue(self):
        return wrap(self.intValue(), 16)

    def byteValue(self):
        return wrap(self.intValue(), 8)

    def toString(self):
        return float_string(self) if self._float else double_string(self)

    def __str__(self):
        return self.toString()

    def __repr__(self):
        return self.toString()

    def isNaN(self):
        return math.isnan(self)

    def isInfinite(self):
        return math.isinf(self)

    def equals(self, other):
        if not isinstance(other, float):
            return False
        if self._float:
            return Float.floatToIntBits(self) == Float.floatToIntBits(other)
        return Double.doubleToLongBits(self) == Double.doubleToLongBits(other)

    def hashCode(self):
        if self._float:
            return Float.floatToIntBits(self)
        bits = Double.doubleToLongBits(self) & 0xffffffffffffffff
        return wrap(bits ^ (bits >> 32), 32)

    def compareTo(self, other):
        return Double.compare(float(self), float(other))

    getClass = jvm._GetClass()

    __hash__ = float.__hash__

    def __eq__(self, other):
        return float.__eq__(self, other)

    def __ne__(self, other):
        return float.__ne__(self, other)


@java_class('java.lang.Float')
class Float(_FloatBox):
    _float = True
    __java_isinstance__ = staticmethod(lambda value: isinstance(value, float) and (not isinstance(value, _FloatBox) or type(value) in (Float, BoxedFloat)))

    def __new__(cls, value=0.0):
        if isinstance(value, str):
            value = _parse_double(value)
        return float.__new__(cls, float32(value))

    @staticmethod
    def parseFloat(value):
        return Float32(float32(_parse_double(value)))

    @staticmethod
    def floatToIntBits(value):
        if value != value:
            return 0x7fc00000
        return Float.floatToRawIntBits(value)

    @staticmethod
    def floatToRawIntBits(value):
        return struct.unpack('<i', struct.pack('<f', float32(value)))[0]

    @staticmethod
    def intBitsToFloat(bits):
        return Float32(struct.unpack('<f', struct.pack('<I', int(bits) & 0xffffffff))[0])

    @staticmethod
    def float16ToFloat(bits):
        return Float32(struct.unpack('<e', struct.pack('<H', int(bits) & 0xffff))[0])

    @staticmethod
    def floatToFloat16(value):
        try:
            return wrap(struct.unpack('<H', struct.pack('<e', value))[0], 16)
        except OverflowError:
            return wrap(0x7c00 if value > 0 else 0xfc00, 16)


@java_class('java.lang.Double')
class Double(_FloatBox):
    __java_isinstance__ = staticmethod(lambda value: isinstance(value, float) and (not isinstance(value, _FloatBox) or type(value) in (Double, BoxedFloat)))

    def __new__(cls, value=0.0):
        if isinstance(value, str):
            value = _parse_double(value)
        return float.__new__(cls, float(value))

    @staticmethod
    def parseDouble(value):
        return _parse_double(value)

    @staticmethod
    def doubleToLongBits(value):
        if value != value:
            return 0x7ff8000000000000
        return Double.doubleToRawLongBits(value)

    @staticmethod
    def doubleToRawLongBits(value):
        return struct.unpack('<q', struct.pack('<d', float(value)))[0]

    @staticmethod
    def longBitsToDouble(bits):
        return struct.unpack('<d', struct.pack('<Q', int(bits) & 0xffffffffffffffff))[0]


def _float_compare(left, right):
    left = float(left)
    right = float(right)
    if left < right:
        return -1
    if left > right:
        return 1
    left_bits = Double.doubleToLongBits(left)
    right_bits = Double.doubleToLongBits(right)
    return (left_bits > right_bits) - (left_bits < right_bits)


def _float_statics(cls, is_float):
    cls.TYPE = PRIMITIVES['float' if is_float else 'double'][0].java_class
    cls.NaN = math.nan
    cls.POSITIVE_INFINITY = math.inf
    cls.NEGATIVE_INFINITY = -math.inf
    cls.MAX_VALUE = 3.4028234663852886e+38 if is_float else 1.7976931348623157e+308
    cls.MIN_VALUE = 1.401298464324817e-45 if is_float else 5e-324
    cls.MIN_NORMAL = 1.1754943508222875e-38 if is_float else 2.2250738585072014e-308
    cls.MAX_EXPONENT = 127 if is_float else 1023
    cls.MIN_EXPONENT = -126 if is_float else -1022
    cls.SIZE = 32 if is_float else 64
    cls.BYTES = 4 if is_float else 8
    cls.valueOf = staticmethod(lambda value: cls(_parse_double(value) if isinstance(value, str) else value))
    cls.compare = staticmethod(_float_compare)
    cls.isNaN = _Dual(lambda value: math.isnan(value), _FloatBox.isNaN)
    cls.isInfinite = _Dual(lambda value: math.isinf(value), _FloatBox.isInfinite)
    cls.isFinite = staticmethod(lambda value: math.isfinite(value))
    cls.max = staticmethod(Math._max)
    cls.min = staticmethod(Math._min)
    cls.sum = staticmethod(lambda left, right: float32(left + right) if is_float else float(left) + float(right))
    cls.toString = _Dual((lambda value: float_string(value)) if is_float else (lambda value: double_string(value)), _FloatBox.toString)
    cls.toHexString = staticmethod(lambda value: _hex_float(value, is_float))
    if is_float:
        cls.hashCode = _Dual(lambda value: Float.floatToIntBits(value), _FloatBox.hashCode)
    else:
        cls.hashCode = _Dual(lambda value: wrap((Double.doubleToLongBits(value) & 0xffffffffffffffff) ^ ((Double.doubleToLongBits(value) & 0xffffffffffffffff) >> 32), 32), _FloatBox.hashCode)


def _hex_float(value, is_float):
    if value != value:
        return 'NaN'
    if math.isinf(value):
        return 'Infinity' if value > 0 else '-Infinity'
    text = float(value).hex()
    sign = '-' if text.startswith('-') else ''
    text = text.lstrip('-')
    mantissa, exponent = text[2:].split('p')
    whole, _, fraction = mantissa.partition('.')
    fraction = fraction.rstrip('0') or '0'
    if is_float and whole == '1':
        fraction = fraction[:6].rstrip('0') or '0'
    return '%s0x%s.%sp%d' % (sign, whole, fraction, int(exponent))


class BoxedFloat(_FloatBox):
    def getClass(self):
        return Double.__javaclass__


@java_class('java.lang.Boolean')
class Boolean(JavaObject):
    __java_isinstance__ = staticmethod(lambda value: isinstance(value, bool))
    TRUE = True
    FALSE = False

    def __new__(cls, value=False):
        return Boolean.parseBoolean(value) if isinstance(value, str) or value is None else bool(value)

    @staticmethod
    def valueOf(value):
        return Boolean.parseBoolean(value) if isinstance(value, str) or value is None else bool(value)

    @staticmethod
    def parseBoolean(value):
        return value is not None and str(value).lower() == 'true'

    @staticmethod
    def getBoolean(name):
        return Boolean.parseBoolean(System.getProperty(name))

    @staticmethod
    def toString(value):
        return 'true' if value else 'false'

    @staticmethod
    def compare(left, right):
        return (bool(left) > bool(right)) - (bool(left) < bool(right))

    @staticmethod
    def hashCode(value):
        return 1231 if value else 1237

    @staticmethod
    def logicalAnd(left, right):
        return bool(left) and bool(right)

    @staticmethod
    def logicalOr(left, right):
        return bool(left) or bool(right)

    @staticmethod
    def logicalXor(left, right):
        return bool(left) != bool(right)

    def booleanValue(self):
        return bool(self)

    def equals(self, other):
        return isinstance(other, bool) and other == bool(self)

    def compareTo(self, other):
        return Boolean.compare(self, other)


Boolean.TYPE = PRIMITIVES['boolean'][0].java_class

_JAVA_WHITESPACE = set('\t\n\x0b\x0c\r\x1c\x1d\x1e\x1f')
_UNICODE_TYPES = {'Cn': 0, 'Lu': 1, 'Ll': 2, 'Lt': 3, 'Lm': 4, 'Lo': 5, 'Mn': 6, 'Me': 7, 'Mc': 8, 'Nd': 9, 'Nl': 10, 'No': 11, 'Zs': 12, 'Zl': 13,
                  'Zp': 14, 'Cc': 15, 'Cf': 16, 'Co': 18, 'Cs': 19, 'Pd': 20, 'Ps': 21, 'Pe': 22, 'Pc': 23, 'Po': 24, 'Sm': 25, 'Sc': 26, 'Sk': 27,
                  'So': 28, 'Pi': 29, 'Pf': 30}


def _category(value):
    code = _code(value)
    if 0xd800 <= code <= 0xdfff:
        return 'Cs'
    if code > 0x10ffff or code < 0:
        return 'Cn'
    return unicodedata.category(chr(code))


def _char_result(original, code):
    return chr(code) if isinstance(original, str) else code


@java_class('java.lang.Character')
class Character(JavaObject):
    __java_isinstance__ = staticmethod(lambda value: isinstance(value, str) and len(value) == 1)
    MIN_VALUE = '\x00'
    MAX_VALUE = '￿'
    MIN_RADIX = 2
    MAX_RADIX = 36
    MIN_CODE_POINT = 0
    MAX_CODE_POINT = 0x10ffff
    MIN_SUPPLEMENTARY_CODE_POINT = 0x10000
    MIN_HIGH_SURROGATE = '\ud800'
    MAX_HIGH_SURROGATE = '\udbff'
    MIN_LOW_SURROGATE = '\udc00'
    MAX_LOW_SURROGATE = '\udfff'
    MIN_SURROGATE = '\ud800'
    MAX_SURROGATE = '\udfff'
    SIZE = 16
    BYTES = 2

    def __new__(cls, value):
        return _char(value)

    @staticmethod
    def valueOf(value):
        return _char(value)

    @staticmethod
    def toString(value):
        return chr(_code(value))

    @staticmethod
    def hashCode(value):
        return _code(value)

    @staticmethod
    def compare(left, right):
        return _code(left) - _code(right)

    @staticmethod
    def isDigit(value):
        return _category(value) == 'Nd'

    @staticmethod
    def isLetter(value):
        return _category(value) in ('Lu', 'Ll', 'Lt', 'Lm', 'Lo')

    @staticmethod
    def isLetterOrDigit(value):
        return _category(value) in ('Lu', 'Ll', 'Lt', 'Lm', 'Lo', 'Nd')

    @staticmethod
    def isAlphabetic(value):
        return _category(value) in ('Lu', 'Ll', 'Lt', 'Lm', 'Lo', 'Nl') or chr(_code(value)).isalpha()

    @staticmethod
    def isWhitespace(value):
        code = _code(value)
        char = chr(code) if 0 <= code <= 0x10ffff else ''
        if char in _JAVA_WHITESPACE:
            return True
        return _category(code) in ('Zs', 'Zl', 'Zp') and code not in (0x00a0, 0x2007, 0x202f)

    @staticmethod
    def isSpaceChar(value):
        return _category(value) in ('Zs', 'Zl', 'Zp')

    @staticmethod
    def isUpperCase(value):
        code = _code(value)
        return _category(code) == 'Lu' or (0 <= code <= 0x10ffff and chr(code).isupper() and _category(code) != 'Lt')

    @staticmethod
    def isLowerCase(value):
        code = _code(value)
        return _category(code) == 'Ll' or (0 <= code <= 0x10ffff and chr(code).islower())

    @staticmethod
    def isTitleCase(value):
        return _category(value) == 'Lt'

    @staticmethod
    def isISOControl(value):
        code = _code(value)
        return 0 <= code <= 0x1f or 0x7f <= code <= 0x9f

    @staticmethod
    def isDefined(value):
        return _category(value) != 'Cn'

    @staticmethod
    def isIdentifierIgnorable(value):
        code = _code(value)
        return 0 <= code <= 8 or 0xe <= code <= 0x1b or 0x7f <= code <= 0x9f or _category(code) == 'Cf'

    @staticmethod
    def isJavaIdentifierStart(value):
        return _category(value) in ('Lu', 'Ll', 'Lt', 'Lm', 'Lo', 'Nl', 'Sc', 'Pc')

    @staticmethod
    def isJavaIdentifierPart(value):
        return _category(value) in ('Lu', 'Ll', 'Lt', 'Lm', 'Lo', 'Nl', 'Sc', 'Pc', 'Nd', 'Mn', 'Mc') or Character.isIdentifierIgnorable(value)

    isUnicodeIdentifierStart = isJavaIdentifierStart
    isUnicodeIdentifierPart = isJavaIdentifierPart

    @staticmethod
    def isEmoji(value):
        code = _code(value)
        return 0x1f300 <= code <= 0x1faff or 0x2600 <= code <= 0x27bf or code in (0x00a9, 0x00ae, 0x203c, 0x2049, 0x2122, 0x2139)

    @staticmethod
    def toUpperCase(value):
        code = _code(value)
        upper = chr(code).upper() if 0 <= code <= 0x10ffff else ''
        return _char_result(value, ord(upper) if len(upper) == 1 else code)

    @staticmethod
    def toLowerCase(value):
        code = _code(value)
        lower = chr(code).lower() if 0 <= code <= 0x10ffff else ''
        return _char_result(value, ord(lower) if len(lower) == 1 else code)

    @staticmethod
    def toTitleCase(value):
        code = _code(value)
        title = chr(code).title() if 0 <= code <= 0x10ffff else ''
        return _char_result(value, ord(title) if len(title) == 1 else code)

    @staticmethod
    def getNumericValue(value):
        code = _code(value)
        char = chr(code) if 0 <= code <= 0x10ffff else ''
        if 'a' <= char.lower() <= 'z' and char.isascii():
            return ord(char.lower()) - 87
        if 'Ａ' <= char <= 'Ｚ':
            return code - 0xff21 + 10
        if 'ａ' <= char <= 'ｚ':
            return code - 0xff41 + 10
        numeric = unicodedata.numeric(char, None) if char else None
        if numeric is None:
            return -1
        return int(numeric) if numeric == int(numeric) and numeric >= 0 else -2

    @staticmethod
    def digit(value, radix):
        code = _code(value)
        return _digit_value(chr(code), int(radix)) if 0 <= code <= 0x10ffff and 2 <= int(radix) <= 36 else -1

    @staticmethod
    def forDigit(digit, radix):
        if not 2 <= radix <= 36 or not 0 <= digit < radix:
            return '\x00'
        return '0123456789abcdefghijklmnopqrstuvwxyz'[digit]

    @staticmethod
    def getType(value):
        return _UNICODE_TYPES.get(_category(value), 0)

    @staticmethod
    def isSurrogate(value):
        return 0xd800 <= _code(value) <= 0xdfff

    @staticmethod
    def isHighSurrogate(value):
        return 0xd800 <= _code(value) <= 0xdbff

    @staticmethod
    def isLowSurrogate(value):
        return 0xdc00 <= _code(value) <= 0xdfff

    @staticmethod
    def isSurrogatePair(high, low):
        return Character.isHighSurrogate(high) and Character.isLowSurrogate(low)

    @staticmethod
    def isSupplementaryCodePoint(code):
        return 0x10000 <= int(code) <= 0x10ffff

    @staticmethod
    def isBmpCodePoint(code):
        return 0 <= int(code) <= 0xffff

    @staticmethod
    def isValidCodePoint(code):
        return 0 <= int(code) <= 0x10ffff

    @staticmethod
    def charCount(code):
        return 2 if int(code) >= 0x10000 else 1

    @staticmethod
    def toCodePoint(high, low):
        return ((_code(high) - 0xd800) << 10) + (_code(low) - 0xdc00) + 0x10000

    @staticmethod
    def highSurrogate(code):
        return chr(0xd800 + ((int(code) - 0x10000) >> 10))

    @staticmethod
    def lowSurrogate(code):
        return chr(0xdc00 + ((int(code) - 0x10000) & 0x3ff))

    @staticmethod
    def toChars(code, *arguments):
        code = int(code)
        if not 0 <= code <= 0x10ffff:
            raise _exc('java.lang.IllegalArgumentException', 'Not a valid Unicode code point: 0x%X' % code)
        units = [chr(code)] if code < 0x10000 else [Character.highSurrogate(code), Character.lowSurrogate(code)]
        if arguments:
            destination, index = arguments
            for offset, unit in enumerate(units):
                destination[index + offset] = unit
            return len(units)
        return jvm.array_type('char')(units)

    @staticmethod
    def codePointAt(sequence, index, *limit):
        units = sequence if isinstance(sequence, list) else utf16(_text(sequence))
        index = int(index)
        end = int(limit[0]) if limit else len(units)
        first = _code(units[index])
        if 0xd800 <= first <= 0xdbff and index + 1 < end:
            second = _code(units[index + 1])
            if 0xdc00 <= second <= 0xdfff:
                return ((first - 0xd800) << 10) + (second - 0xdc00) + 0x10000
        return first

    @staticmethod
    def codePointBefore(sequence, index):
        units = sequence if isinstance(sequence, list) else utf16(_text(sequence))
        index = int(index)
        second = _code(units[index - 1])
        if 0xdc00 <= second <= 0xdfff and index - 2 >= 0:
            first = _code(units[index - 2])
            if 0xd800 <= first <= 0xdbff:
                return ((first - 0xd800) << 10) + (second - 0xdc00) + 0x10000
        return second

    @staticmethod
    def codePointCount(sequence, start, end):
        units = utf16(_text(sequence)) if not isinstance(sequence, list) else ''.join(sequence)
        return len(compose(units[int(start):int(end)]))

    @staticmethod
    def reverseBytes(value):
        code = _code(value)
        return chr(((code & 0xff) << 8) | (code >> 8))

    @staticmethod
    def getName(code):
        try:
            return unicodedata.name(chr(int(code)))
        except ValueError:
            return None

    @staticmethod
    def isMirrored(value):
        return bool(unicodedata.mirrored(chr(_code(value))))

    def charValue(self):
        return self

    def equals(self, other):
        return isinstance(other, str) and len(other) == 1 and other == self

    def compareTo(self, other):
        return _code(self) - _code(other)


Character.TYPE = PRIMITIVES['char'][0].java_class
Character.UNASSIGNED = 0
Character.UPPERCASE_LETTER = 1
Character.LOWERCASE_LETTER = 2
Character.TITLECASE_LETTER = 3
Character.MODIFIER_LETTER = 4
Character.OTHER_LETTER = 5
Character.NON_SPACING_MARK = 6
Character.ENCLOSING_MARK = 7
Character.COMBINING_SPACING_MARK = 8
Character.DECIMAL_DIGIT_NUMBER = 9
Character.LETTER_NUMBER = 10
Character.OTHER_NUMBER = 11
Character.SPACE_SEPARATOR = 12
Character.LINE_SEPARATOR = 13
Character.PARAGRAPH_SEPARATOR = 14
Character.CONTROL = 15
Character.FORMAT = 16
Character.PRIVATE_USE = 18
Character.SURROGATE = 19
Character.DASH_PUNCTUATION = 20
Character.START_PUNCTUATION = 21
Character.END_PUNCTUATION = 22
Character.CONNECTOR_PUNCTUATION = 23
Character.OTHER_PUNCTUATION = 24
Character.MATH_SYMBOL = 25
Character.CURRENCY_SYMBOL = 26
Character.MODIFIER_SYMBOL = 27
Character.OTHER_SYMBOL = 28
Character.INITIAL_QUOTE_PUNCTUATION = 29
Character.FINAL_QUOTE_PUNCTUATION = 30


def _text(value):
    if value is None:
        raise _exc('java.lang.NullPointerException')
    if isinstance(value, str):
        return value
    java = getattr(type(value), '__javaclass__', None)
    if java is not None and java.isArray():
        return ''.join(_char(item) for item in value)
    return str(value.toString())


def _bounds(length, start, end):
    if start < 0 or end > length or start > end:
        raise _exc('java.lang.StringIndexOutOfBoundsException', 'begin %d, end %d, length %d' % (start, end, length))


def _charset(value):
    from onegram.emulation import java_nio
    return java_nio.charset_codec(value)


def _signed_bytes(data):
    return jvm.array_type('byte')([value - 256 if value > 127 else value for value in data])


def _java_regex(expression):
    from onegram.emulation import java_regex
    return java_regex.compile_pattern(expression)


def _java_replacement(replacement):
    from onegram.emulation import java_regex
    return java_regex.translate_replacement(replacement)


@java_class('java.lang.String')
class String(JavaObject):
    __java_isinstance__ = staticmethod(lambda value: isinstance(value, str))

    def __new__(cls, *arguments):
        if not arguments:
            return ''
        value = arguments[0]
        if value is None:
            raise _exc('java.lang.NullPointerException')
        if isinstance(value, str):
            return value
        if isinstance(value, (bytes, bytearray)):
            data = bytes(value)
            rest = arguments[1:]
        else:
            java = getattr(type(value), '__javaclass__', None)
            component = java.getComponentType().getName() if java is not None and java.isArray() and java.getComponentType() is not None else None
            if component == 'char':
                units = ''.join(_char(item) for item in value)
                if len(arguments) >= 3:
                    offset, count = int(arguments[1]), int(arguments[2])
                    _bounds(len(units), offset, offset + count)
                    units = units[offset:offset + count]
                return compose(units)
            if component == 'int':
                points = list(value)
                if len(arguments) >= 3:
                    offset, count = int(arguments[1]), int(arguments[2])
                    points = points[offset:offset + count]
                return ''.join(chr(point) for point in points)
            if component == 'byte':
                data = bytes(item & 0xff for item in value)
                rest = arguments[1:]
            elif hasattr(value, 'toString'):
                return str(value.toString())
            else:
                return str(value)
        charset = 'utf-8'
        if rest and isinstance(rest[0], int) and not isinstance(rest[0], bool):
            if len(rest) >= 2 and isinstance(rest[1], int) and not isinstance(rest[1], bool):
                offset, length = int(rest[0]), int(rest[1])
                if offset < 0 or length < 0 or offset + length > len(data):
                    raise _exc('java.lang.StringIndexOutOfBoundsException', 'offset %d, count %d, length %d' % (offset, length, len(data)))
                data = data[offset:offset + length]
                rest = rest[2:]
            else:
                rest = rest[1:]
        if rest:
            charset = _charset(rest[0])
        return data.decode(charset, 'replace')

    CASE_INSENSITIVE_ORDER = None

    @staticmethod
    def valueOf(*arguments):
        if not arguments:
            return 'null'
        value = arguments[0]
        java = getattr(type(value), '__javaclass__', None)
        if java is not None and java.isArray() and java.getComponentType() is not None and java.getComponentType().getName() == 'char':
            units = ''.join(_char(item) for item in value)
            if len(arguments) == 3:
                offset, count = int(arguments[1]), int(arguments[2])
                _bounds(len(units), offset, offset + count)
                units = units[offset:offset + count]
            return compose(units)
        return value_string(value)

    copyValueOf = valueOf

    @staticmethod
    def format(*arguments):
        from onegram.emulation.java_util_formatter import format_text
        return format_text(*arguments)

    @staticmethod
    def join(separator, *items):
        if len(items) == 1 and not isinstance(items[0], str):
            items = list(jcollections._source_items(items[0]))
        return _text(separator).join(value_string(item) for item in items)

    @staticmethod
    def length(text):
        return len(utf16(text))

    @staticmethod
    def isEmpty(text):
        return len(text) == 0

    @staticmethod
    def isBlank(text):
        return all(Character.isWhitespace(char) for char in text)

    @staticmethod
    def charAt(text, index):
        units = utf16(text)
        index = int(index)
        if index < 0 or index >= len(units):
            raise _exc('java.lang.StringIndexOutOfBoundsException', 'index %d, length %d' % (index, len(units)))
        return units[index]

    @staticmethod
    def codePointAt(text, index):
        units = utf16(text)
        index = int(index)
        if index < 0 or index >= len(units):
            raise _exc('java.lang.StringIndexOutOfBoundsException', 'index %d, length %d' % (index, len(units)))
        return Character.codePointAt(units, index)

    @staticmethod
    def codePointBefore(text, index):
        return Character.codePointBefore(utf16(text), index)

    @staticmethod
    def codePointCount(text, start, end):
        units = utf16(text)
        _bounds(len(units), int(start), int(end))
        return len(compose(units[int(start):int(end)]))

    @staticmethod
    def offsetByCodePoints(text, index, offset):
        units = utf16(text)
        index = int(index)
        offset = int(offset)
        step = 1 if offset >= 0 else -1
        for _ in range(abs(offset)):
            if step > 0:
                index += 2 if 0xd800 <= ord(units[index]) <= 0xdbff and index + 1 < len(units) and 0xdc00 <= ord(units[index + 1]) <= 0xdfff else 1
            else:
                index -= 2 if index >= 2 and 0xdc00 <= ord(units[index - 1]) <= 0xdfff and 0xd800 <= ord(units[index - 2]) <= 0xdbff else 1
        return index

    @staticmethod
    def getChars(text, start, end, destination, destination_start):
        units = utf16(text)
        _bounds(len(units), int(start), int(end))
        for offset, unit in enumerate(units[int(start):int(end)]):
            destination[int(destination_start) + offset] = unit

    @staticmethod
    def toCharArray(text):
        return jvm.array_type('char')(list(utf16(text)))

    @staticmethod
    def getBytes(text, *arguments):
        if len(arguments) == 4:
            start, end, destination, destination_start = arguments
            for offset, unit in enumerate(utf16(text)[int(start):int(end)]):
                destination[int(destination_start) + offset] = wrap(ord(unit), 8)
            return None
        codec = _charset(arguments[0]) if arguments else 'utf-8'
        errors = 'surrogatepass' if codec == 'utf-8' and _has_surrogate(text) else 'replace'
        if codec == 'utf-8' and errors == 'surrogatepass':
            data = _encode_utf8_lenient(text)
        else:
            data = text.encode(codec, errors)
        return _signed_bytes(data)

    @staticmethod
    def equals(text, other):
        return isinstance(other, str) and text == other

    @staticmethod
    def contentEquals(text, other):
        return text == _text(other)

    @staticmethod
    def equalsIgnoreCase(text, other):
        if not isinstance(other, str):
            return False
        left = utf16(text)
        right = utf16(other)
        if len(left) != len(right):
            return False
        for a, b in zip(left, right):
            if a != b and a.upper() != b.upper() and a.lower() != b.lower():
                return False
        return True

    @staticmethod
    def compareTo(text, other):
        left = utf16(text)
        right = utf16(_text(other))
        for a, b in zip(left, right):
            if a != b:
                return ord(a) - ord(b)
        return len(left) - len(right)

    @staticmethod
    def compareToIgnoreCase(text, other):
        left = utf16(text)
        right = utf16(_text(other))
        for a, b in zip(left, right):
            if a != b:
                a = a.upper().lower() if len(a.upper()) == 1 else a
                b = b.upper().lower() if len(b.upper()) == 1 else b
                if a != b:
                    return ord(a[0]) - ord(b[0])
        return len(left) - len(right)

    @staticmethod
    def regionMatches(text, *arguments):
        if isinstance(arguments[0], bool):
            ignore_case, offset, other, other_offset, length = arguments
        else:
            ignore_case = False
            offset, other, other_offset, length = arguments
        left = utf16(text)
        right = utf16(_text(other))
        offset, other_offset, length = int(offset), int(other_offset), int(length)
        if offset < 0 or other_offset < 0 or offset + length > len(left) or other_offset + length > len(right):
            return False
        first = left[offset:offset + length]
        second = right[other_offset:other_offset + length]
        if ignore_case:
            return String.equalsIgnoreCase(first, second)
        return first == second

    @staticmethod
    def startsWith(text, prefix, offset=0):
        units = utf16(text)
        prefix = utf16(_text(prefix))
        offset = int(offset)
        if offset < 0 or offset > len(units):
            return False
        return units.startswith(prefix, offset)

    @staticmethod
    def endsWith(text, suffix):
        return text.endswith(_text(suffix))

    @staticmethod
    def hashCode(text):
        return jcollections.jhash(text)

    @staticmethod
    def indexOf(text, value, start=0):
        units = utf16(text)
        start = max(0, int(start))
        if isinstance(value, int) and not isinstance(value, bool):
            if value >= 0x10000:
                needle = Character.highSurrogate(value) + Character.lowSurrogate(value)
            else:
                needle = chr(value) if value >= 0 else None
            if needle is None:
                return -1
        else:
            needle = utf16(_text(value))
        return units.find(needle, start)

    @staticmethod
    def lastIndexOf(text, value, *start):
        units = utf16(text)
        if isinstance(value, int) and not isinstance(value, bool):
            needle = (Character.highSurrogate(value) + Character.lowSurrogate(value)) if value >= 0x10000 else chr(value)
        else:
            needle = utf16(_text(value))
        if start:
            limit = int(start[0])
            if limit < 0:
                return -1
            return units.rfind(needle, 0, limit + len(needle))
        return units.rfind(needle)

    @staticmethod
    def substring(text, start, *end):
        units = utf16(text)
        start = int(start)
        stop = int(end[0]) if end else len(units)
        _bounds(len(units), start, stop)
        return compose(units[start:stop])

    @staticmethod
    def subSequence(text, start, end):
        return String.substring(text, start, end)

    @staticmethod
    def concat(text, other):
        return text + _text(other)

    @staticmethod
    def replace(text, target, replacement):
        if isinstance(target, int) and not isinstance(target, bool):
            target = chr(target)
            replacement = chr(replacement) if isinstance(replacement, int) else replacement
        return text.replace(_text(target), _text(replacement))

    @staticmethod
    def matches(text, expression):
        return _java_regex(expression).fullmatch(text) is not None

    @staticmethod
    def contains(text, other):
        return _text(other) in text

    @staticmethod
    def replaceFirst(text, expression, replacement):
        return _java_regex(expression).sub(_java_replacement(replacement), text, count=1)

    @staticmethod
    def replaceAll(text, expression, replacement):
        return _java_regex(expression).sub(_java_replacement(replacement), text)

    @staticmethod
    def split(text, expression, limit=0):
        from onegram.emulation import java_regex
        return jvm.array_type('java.lang.String')(java_regex.split(text, expression, int(limit)))

    @staticmethod
    def splitWithDelimiters(text, expression, limit=0):
        from onegram.emulation import java_regex
        return jvm.array_type('java.lang.String')(java_regex.split(text, expression, int(limit), True))

    @staticmethod
    def toLowerCase(text, locale=None):
        if locale is not None and getattr(locale, 'getLanguage', lambda: '')() in ('tr', 'az'):
            text = text.replace('I', 'ı').replace('İ', 'i')
        return text.lower()

    @staticmethod
    def toUpperCase(text, locale=None):
        if locale is not None and getattr(locale, 'getLanguage', lambda: '')() in ('tr', 'az'):
            text = text.replace('i', 'İ')
        return text.upper()

    @staticmethod
    def trim(text):
        start = 0
        end = len(text)
        while start < end and text[start] <= ' ':
            start += 1
        while end > start and text[end - 1] <= ' ':
            end -= 1
        return text[start:end]

    @staticmethod
    def strip(text):
        return String.stripTrailing(String.stripLeading(text))

    @staticmethod
    def stripLeading(text):
        index = 0
        while index < len(text) and Character.isWhitespace(text[index]):
            index += 1
        return text[index:]

    @staticmethod
    def stripTrailing(text):
        index = len(text)
        while index > 0 and Character.isWhitespace(text[index - 1]):
            index -= 1
        return text[:index]

    @staticmethod
    def lines(text):
        from onegram import jstreams
        return jstreams.Stream(iter(re.split(r'\r\n|\r|\n', text[:-1] if text.endswith('\n') and not text.endswith('\r\n') else (text[:-2] if text.endswith('\r\n') else (text[:-1] if text.endswith('\r') else text))) if text else []))

    @staticmethod
    def repeat(text, count):
        if count < 0:
            raise _exc('java.lang.IllegalArgumentException', 'count is negative: %d' % count)
        return text * int(count)

    @staticmethod
    def indent(text, count):
        lines = re.split(r'\r\n|\r|\n', text)
        if lines and lines[-1] == '':
            lines = lines[:-1]
        result = []
        for line in lines:
            if count > 0:
                result.append(' ' * count + line)
            elif count < 0:
                remove = 0
                while remove < -count and remove < len(line) and Character.isWhitespace(line[remove]):
                    remove += 1
                result.append(line[remove:])
            else:
                result.append(line)
        return ''.join(line + '\n' for line in result)

    @staticmethod
    def toString(text):
        return text

    @staticmethod
    def intern(text):
        return sys.intern(text)

    @staticmethod
    def chars(text):
        from onegram import jstreams
        return jstreams.IntStream(iter([ord(unit) for unit in utf16(text)]))

    @staticmethod
    def codePoints(text):
        from onegram import jstreams
        return jstreams.IntStream(iter([ord(char) for char in compose(utf16(text))]))

    @staticmethod
    def formatted(text, *arguments):
        return String.format(text, *arguments)

    @staticmethod
    def describeConstable(text):
        return jcollections.Optional(text)

    @staticmethod
    def getClass(text):
        return String.__javaclass__


def _has_surrogate(text):
    return any(0xd800 <= ord(char) <= 0xdfff for char in text)


def _encode_utf8_lenient(text):
    result = bytearray()
    units = utf16(text)
    index = 0
    while index < len(units):
        code = ord(units[index])
        if 0xd800 <= code <= 0xdbff and index + 1 < len(units) and 0xdc00 <= ord(units[index + 1]) <= 0xdfff:
            result.extend(chr(((code - 0xd800) << 10) + (ord(units[index + 1]) - 0xdc00) + 0x10000).encode('utf-8'))
            index += 2
            continue
        if 0xd800 <= code <= 0xdfff:
            result.append(0x3f)
        else:
            result.extend(units[index].encode('utf-8'))
        index += 1
    return bytes(result)


def _case_insensitive():
    from onegram.emulation import java_util_collections
    return java_util_collections._Comparator(lambda left, right: String.compareToIgnoreCase(left, right))


class _LazyComparator(object):
    def __get__(self, instance, owner):
        value = _case_insensitive()
        type.__setattr__(owner, 'CASE_INSENSITIVE_ORDER', value)
        return value


String.CASE_INSENSITIVE_ORDER = _LazyComparator()


class _AbstractStringBuilder(JavaObject):
    def __init__(self, value=None):
        self._units = []
        self._cached = None
        if value is None or (isinstance(value, int) and not isinstance(value, bool)):
            if isinstance(value, int) and value < 0:
                raise _exc('java.lang.NegativeArraySizeException', str(value))
            return
        self._units.append(utf16(_text(value)))

    def _flat(self):
        if self._cached is None:
            self._cached = ''.join(self._units)
            self._units = [self._cached]
        return self._cached

    def _set(self, units):
        self._units = [units]
        self._cached = units

    def _append_units(self, units):
        self._units.append(units)
        self._cached = None

    def append(self, *arguments):
        value = arguments[0]
        if len(arguments) == 3:
            start, end = int(arguments[1]), int(arguments[2])
            java = getattr(type(value), '__javaclass__', None)
            if java is not None and java.isArray():
                units = ''.join(_char(item) for item in value[start:start + end])
            else:
                text = utf16('null' if value is None else _text(value))
                _bounds(len(text), start, end)
                units = text[start:end]
            self._append_units(units)
            return self
        java = getattr(type(value), '__javaclass__', None)
        if java is not None and java.isArray() and java.getComponentType() is not None and java.getComponentType().getName() == 'char':
            self._append_units(''.join(_char(item) for item in value))
        elif isinstance(value, _AbstractStringBuilder):
            self._append_units(value._flat())
        else:
            self._append_units(utf16(value_string(value)))
        return self

    def appendCodePoint(self, code):
        code = int(code)
        self._append_units(Character.highSurrogate(code) + Character.lowSurrogate(code) if code >= 0x10000 else chr(code))
        return self

    def insert(self, offset, *arguments):
        units = self._flat()
        offset = int(offset)
        if offset < 0 or offset > len(units):
            raise _exc('java.lang.StringIndexOutOfBoundsException', 'offset %d, length %d' % (offset, len(units)))
        value = arguments[0]
        java = getattr(type(value), '__javaclass__', None)
        if len(arguments) == 3:
            start, length = int(arguments[1]), int(arguments[2])
            if java is not None and java.isArray():
                insertion = ''.join(_char(item) for item in value[start:start + length])
            else:
                insertion = utf16(_text(value))[start:length]
        elif java is not None and java.isArray() and java.getComponentType() is not None and java.getComponentType().getName() == 'char':
            insertion = ''.join(_char(item) for item in value)
        else:
            insertion = utf16(value_string(value))
        self._set(units[:offset] + insertion + units[offset:])
        return self

    def delete(self, start, end):
        units = self._flat()
        start = int(start)
        end = min(int(end), len(units))
        if start < 0 or start > end:
            raise _exc('java.lang.StringIndexOutOfBoundsException', 'start %d, end %d, length %d' % (start, end, len(units)))
        self._set(units[:start] + units[end:])
        return self

    def deleteCharAt(self, index):
        units = self._flat()
        index = int(index)
        if index < 0 or index >= len(units):
            raise _exc('java.lang.StringIndexOutOfBoundsException', 'index %d,length %d' % (index, len(units)))
        self._set(units[:index] + units[index + 1:])
        return self

    def replace(self, start, end, text):
        units = self._flat()
        start = int(start)
        end = min(int(end), len(units))
        if start < 0 or start > len(units) or start > end:
            raise _exc('java.lang.StringIndexOutOfBoundsException', 'start %d, end %d, length %d' % (start, end, len(units)))
        self._set(units[:start] + utf16(_text(text)) + units[end:])
        return self

    def reverse(self):
        units = self._flat()
        reversed_text = compose(units)[::-1]
        self._set(utf16(reversed_text))
        return self

    def setCharAt(self, index, char):
        units = self._flat()
        index = int(index)
        if index < 0 or index >= len(units):
            raise _exc('java.lang.StringIndexOutOfBoundsException', 'index %d,length %d' % (index, len(units)))
        self._set(units[:index] + _char(char) + units[index + 1:])

    def charAt(self, index):
        units = self._flat()
        index = int(index)
        if index < 0 or index >= len(units):
            raise _exc('java.lang.StringIndexOutOfBoundsException', 'index %d,length %d' % (index, len(units)))
        return units[index]

    def codePointAt(self, index):
        return Character.codePointAt(list(self._flat()), index)

    def setLength(self, length):
        length = int(length)
        if length < 0:
            raise _exc('java.lang.StringIndexOutOfBoundsException', str(length))
        units = self._flat()
        self._set(units[:length] + '\x00' * max(0, length - len(units)))

    def length(self):
        return len(self._flat())

    def isEmpty(self):
        return self.length() == 0

    def capacity(self):
        return max(16, self.length())

    def ensureCapacity(self, capacity):
        pass

    def trimToSize(self):
        pass

    def indexOf(self, text, start=0):
        return self._flat().find(utf16(_text(text)), max(0, int(start)))

    def lastIndexOf(self, text, *start):
        units = self._flat()
        needle = utf16(_text(text))
        if start:
            return units.rfind(needle, 0, int(start[0]) + len(needle))
        return units.rfind(needle)

    def substring(self, start, *end):
        units = self._flat()
        stop = int(end[0]) if end else len(units)
        _bounds(len(units), int(start), stop)
        return compose(units[int(start):stop])

    def subSequence(self, start, end):
        return self.substring(start, end)

    def getChars(self, start, end, destination, destination_start):
        units = self._flat()
        _bounds(len(units), int(start), int(end))
        for offset, unit in enumerate(units[int(start):int(end)]):
            destination[int(destination_start) + offset] = unit

    def chars(self):
        return String.chars(compose(self._flat()))

    def compareTo(self, other):
        return String.compareTo(self.toString(), other.toString())

    def toString(self):
        return compose(self._flat())

    def __str__(self):
        return self.toString()

    def __len__(self):
        return self.length()


@java_class('java.lang.StringBuilder')
class StringBuilder(_AbstractStringBuilder):
    pass


@java_class('java.lang.StringBuffer')
class StringBuffer(_AbstractStringBuilder):
    pass


_SYSTEM_PROPERTIES = None


def _system_properties():
    global _SYSTEM_PROPERTIES
    if _SYSTEM_PROPERTIES is None:
        import os
        import platform
        machine = platform.machine() or 'arm64'
        cache = os.environ.get('TMPDIR', '/tmp')
        _SYSTEM_PROPERTIES = {
            'line.separator': '\n', 'file.separator': '/', 'path.separator': ':', 'file.encoding': 'UTF-8', 'sun.jnu.encoding': 'UTF-8',
            'os.name': 'Linux', 'os.arch': 'aarch64' if '64' in machine else 'armv7l', 'os.version': platform.release(),
            'java.vm.name': 'Dalvik', 'java.vm.version': '2.1.0', 'java.vm.vendor': 'The Android Project', 'java.vendor': 'The Android Project',
            'java.version': '0', 'java.specification.version': '0.9', 'java.class.version': '50.0', 'java.home': '/system',
            'java.io.tmpdir': cache, 'user.home': os.environ.get('HOME', ''), 'user.dir': '/', 'user.name': '', 'http.agent':
            'Dalvik/2.1.0 (Linux; U; Android 14)', 'android.icu.library.version': '72.1', 'java.boot.class.path': '', 'java.class.path': '.'}
    return _SYSTEM_PROPERTIES


@java_class('java.lang.System')
class System(JavaObject):
    @staticmethod
    def currentTimeMillis():
        return int(time.time() * 1000)

    @staticmethod
    def nanoTime():
        return time.monotonic_ns()

    @staticmethod
    def arraycopy(source, source_position, destination, destination_position, length):
        if source is None or destination is None:
            raise _exc('java.lang.NullPointerException')
        source_class = getattr(type(source), '__javaclass__', None)
        destination_class = getattr(type(destination), '__javaclass__', None)
        if source_class is not None and destination_class is not None and source_class.isArray() and destination_class.isArray():
            source_component = source_class.getComponentType()
            destination_component = destination_class.getComponentType()
            if source_component.isPrimitive() != destination_component.isPrimitive() or (source_component.isPrimitive() and source_component.getName() != destination_component.getName()):
                raise _exc('java.lang.ArrayStoreException', 'arraycopy: type mismatch')
        source_position, destination_position, length = int(source_position), int(destination_position), int(length)
        if source_position < 0 or destination_position < 0 or length < 0 or source_position + length > len(source) or destination_position + length > len(destination):
            raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'src.length=%d srcPos=%d dst.length=%d dstPos=%d length=%d' % (len(source), source_position, len(destination), destination_position, length))
        values = list(source[source_position:source_position + length])
        for offset, value in enumerate(values):
            destination[destination_position + offset] = value

    @staticmethod
    def getProperty(key, default=None):
        if key is None:
            raise _exc('java.lang.NullPointerException', 'key can\'t be null')
        return _system_properties().get(str(key), default)

    @staticmethod
    def setProperty(key, value):
        previous = _system_properties().get(str(key))
        _system_properties()[str(key)] = str(value)
        return previous

    @staticmethod
    def clearProperty(key):
        return _system_properties().pop(str(key), None)

    @staticmethod
    def getProperties():
        from onegram.emulation.java_util_collections import Properties
        result = Properties()
        for key, value in _system_properties().items():
            result.put(key, value)
        return result

    @staticmethod
    def getenv(name=None):
        import os
        if name is None:
            return jcollections.UnmodifiableMap(jcollections.HashMap(dict(os.environ)))
        return os.environ.get(str(name))

    @staticmethod
    def lineSeparator():
        return '\n'

    @staticmethod
    def identityHashCode(value):
        return 0 if value is None else id(value) & 0x7fffffff

    @staticmethod
    def gc():
        import gc
        gc.collect()

    @staticmethod
    def runFinalization():
        import gc
        gc.collect()

    @staticmethod
    def exit(status):
        raise _exc('java.lang.SecurityException', 'System.exit is not permitted for plugins')

    @staticmethod
    def loadLibrary(name):
        raise _exc('java.lang.UnsatisfiedLinkError', 'dlopen failed: library "lib%s.so" not found' % name)

    @staticmethod
    def load(path):
        raise _exc('java.lang.UnsatisfiedLinkError', 'dlopen failed: "%s" is not a valid ELF object on this platform' % path)

    @staticmethod
    def mapLibraryName(name):
        return 'lib%s.so' % name

    @staticmethod
    def setOut(stream):
        _replace_stream('out', stream)

    @staticmethod
    def setErr(stream):
        _replace_stream('err', stream)

    @staticmethod
    def setIn(stream):
        _replace_stream('in', stream)


class _StaticPrintStream(object):
    def __init__(self, level, tag):
        self._level = level
        self._tag = tag
        self._value = None

    def __get__(self, instance, owner):
        if self._value is None:
            from onegram.emulation import java_io
            self._value = java_io.PrintStream.logging(self._level, self._tag)
        return self._value


class _StaticInputStream(object):
    def __init__(self):
        self._value = None

    def __get__(self, instance, owner):
        if self._value is None:
            from onegram.emulation import java_io
            self._value = java_io.ByteArrayInputStream(jvm.array_type('byte')(0))
        return self._value


def _replace_stream(name, stream):
    type.__setattr__(System, name, stream)


System.out = _StaticPrintStream(4, 'System.out')
System.err = _StaticPrintStream(6, 'System.err')
setattr(System, 'in', _StaticInputStream())


@java_class('java.lang.Math')
class Math(JavaObject):
    PI = math.pi
    E = math.e
    TAU = math.tau

    @staticmethod
    def _to_int(value, bits):
        if value != value:
            return 0
        minimum = -(1 << (bits - 1))
        maximum = (1 << (bits - 1)) - 1
        if value >= maximum:
            return maximum
        if value <= minimum:
            return minimum
        return int(value)

    @staticmethod
    def _max(left, right):
        if isinstance(left, float) or isinstance(right, float):
            left, right = float(left), float(right)
            if left != left or right != right:
                return math.nan
            if left == right == 0.0:
                return 0.0 if math.copysign(1.0, left) > 0 or math.copysign(1.0, right) > 0 else -0.0
        return left if left >= right else right

    @staticmethod
    def _min(left, right):
        if isinstance(left, float) or isinstance(right, float):
            left, right = float(left), float(right)
            if left != left or right != right:
                return math.nan
            if left == right == 0.0:
                return -0.0 if math.copysign(1.0, left) < 0 or math.copysign(1.0, right) < 0 else 0.0
        return left if left <= right else right

    max = staticmethod(lambda left, right: Math._max(left, right))
    min = staticmethod(lambda left, right: Math._min(left, right))

    @staticmethod
    def abs(value):
        if isinstance(value, float):
            return math.fabs(value)
        if isinstance(value, Long):
            return value if value == _LONG_MIN else abs(int(value))
        return value if value in (_INT_MIN, _LONG_MIN) else abs(int(value))

    @staticmethod
    def absExact(value):
        if value in (_INT_MIN, _LONG_MIN):
            raise _exc('java.lang.ArithmeticException', 'Overflow to represent absolute value of Integer.MIN_VALUE')
        return abs(value)

    @staticmethod
    def round(value):
        is_float = isinstance(value, Float32)
        value = float(value)
        if value != value:
            return 0
        bits = 32 if is_float else 64
        if math.isinf(value):
            return Math._to_int(value, bits)
        return Math._to_int(math.floor(value + 0.5) if abs(value) < 2 ** 52 else value, bits)

    @staticmethod
    def rint(value):
        value = float(value)
        if math.isinf(value) or value != value:
            return value
        result = float(round(value))
        return math.copysign(result, value) if result == 0.0 else result

    @staticmethod
    def floor(value):
        value = float(value)
        if math.isinf(value) or value != value:
            return value
        result = float(math.floor(value))
        return math.copysign(result, value) if result == 0.0 else result

    @staticmethod
    def ceil(value):
        value = float(value)
        if math.isinf(value) or value != value:
            return value
        result = float(math.ceil(value))
        return -0.0 if result == 0.0 and value < 0 else (math.copysign(result, value) if result == 0.0 else result)

    @staticmethod
    def sqrt(value):
        value = float(value)
        return math.sqrt(value) if value >= 0 else math.nan

    @staticmethod
    def cbrt(value):
        value = float(value)
        if value != value or math.isinf(value) or value == 0.0:
            return value
        magnitude = abs(value)
        root = magnitude ** (1.0 / 3.0)
        root = root - (root * root * root - magnitude) / (3.0 * root * root)
        return math.copysign(root, value)

    @staticmethod
    def pow(base, exponent):
        base = float(base)
        exponent = float(exponent)
        try:
            return math.pow(base, exponent)
        except ValueError:
            return math.nan
        except OverflowError:
            if base < 0 and exponent == int(exponent) and int(exponent) % 2:
                return -math.inf
            return math.inf

    @staticmethod
    def exp(value):
        try:
            return math.exp(float(value))
        except OverflowError:
            return math.inf

    @staticmethod
    def expm1(value):
        try:
            return math.expm1(float(value))
        except OverflowError:
            return math.inf

    @staticmethod
    def _log(function, value):
        value = float(value)
        if value != value or value < 0:
            return math.nan
        if value == 0.0:
            return -math.inf
        if math.isinf(value):
            return math.inf
        return function(value)

    log = staticmethod(lambda value: Math._log(math.log, value))
    log10 = staticmethod(lambda value: Math._log(math.log10, value))

    @staticmethod
    def log1p(value):
        value = float(value)
        if value == -1.0:
            return -math.inf
        if value < -1.0 or value != value:
            return math.nan
        return math.log1p(value)

    @staticmethod
    def _trig(function, value):
        value = float(value)
        if math.isinf(value) or value != value:
            return math.nan
        return function(value)

    sin = staticmethod(lambda value: Math._trig(math.sin, value))
    cos = staticmethod(lambda value: Math._trig(math.cos, value))
    tan = staticmethod(lambda value: Math._trig(math.tan, value))

    @staticmethod
    def asin(value):
        value = float(value)
        return math.asin(value) if -1.0 <= value <= 1.0 else math.nan

    @staticmethod
    def acos(value):
        value = float(value)
        return math.acos(value) if -1.0 <= value <= 1.0 else math.nan

    atan = staticmethod(lambda value: math.atan(float(value)))
    atan2 = staticmethod(lambda y, x: math.atan2(float(y), float(x)))

    @staticmethod
    def _hyperbolic(function, value):
        try:
            return function(float(value))
        except OverflowError:
            return math.copysign(math.inf, value) if function is not math.cosh else math.inf

    sinh = staticmethod(lambda value: Math._hyperbolic(math.sinh, value))
    cosh = staticmethod(lambda value: Math._hyperbolic(math.cosh, value))
    tanh = staticmethod(lambda value: math.tanh(float(value)))
    hypot = staticmethod(lambda x, y: math.hypot(float(x), float(y)))
    toRadians = staticmethod(lambda value: float(value) / 180.0 * math.pi)
    toDegrees = staticmethod(lambda value: float(value) * 180.0 / math.pi)

    @staticmethod
    def signum(value):
        value = float(value)
        if value != value or value == 0.0:
            return value
        return math.copysign(1.0, value)

    copySign = staticmethod(lambda magnitude, sign: math.copysign(float(magnitude), float(sign)))

    @staticmethod
    def random():
        import random
        return random.random()

    @staticmethod
    def floorDiv(left, right):
        if right == 0:
            raise _exc('java.lang.ArithmeticException', '/ by zero')
        return left // right

    @staticmethod
    def floorMod(left, right):
        if right == 0:
            raise _exc('java.lang.ArithmeticException', '/ by zero')
        return left % right

    @staticmethod
    def ceilDiv(left, right):
        if right == 0:
            raise _exc('java.lang.ArithmeticException', '/ by zero')
        return -((-left) // right)

    @staticmethod
    def _exact(value, bits):
        if value < -(1 << (bits - 1)) or value > (1 << (bits - 1)) - 1:
            raise _exc('java.lang.ArithmeticException', ('integer' if bits == 32 else 'long') + ' overflow')
        return value

    addExact = staticmethod(lambda left, right, bits=64: Math._exact(left + right, 32 if _fits32(left, right) else 64))
    subtractExact = staticmethod(lambda left, right: Math._exact(left - right, 32 if _fits32(left, right) else 64))
    multiplyExact = staticmethod(lambda left, right: Math._exact(left * right, 32 if _fits32(left, right) else 64))
    negateExact = staticmethod(lambda value: Math._exact(-value, 32 if _fits32(value, 0) else 64))
    incrementExact = staticmethod(lambda value: Math._exact(value + 1, 32 if _fits32(value, 0) else 64))
    decrementExact = staticmethod(lambda value: Math._exact(value - 1, 32 if _fits32(value, 0) else 64))
    toIntExact = staticmethod(lambda value: Math._exact(int(value), 32))
    multiplyHigh = staticmethod(lambda left, right: wrap((left * right) >> 64, 64))

    @staticmethod
    def clamp(value, minimum, maximum):
        if minimum > maximum:
            raise _exc('java.lang.IllegalArgumentException', '%s > %s' % (minimum, maximum))
        return Math._min(maximum, Math._max(value, minimum))

    @staticmethod
    def fma(a, b, c):
        from fractions import Fraction
        values = (float(a), float(b), float(c))
        if any(math.isinf(value) or value != value for value in values):
            return values[0] * values[1] + values[2]
        return float(Fraction(values[0]) * Fraction(values[1]) + Fraction(values[2]))

    @staticmethod
    def ulp(value):
        if isinstance(value, Float32):
            value = float32(value)
            if value != value:
                return value
            if math.isinf(value):
                return math.inf
            bits = abs(Float.floatToRawIntBits(value))
            return abs(Float.intBitsToFloat(bits + 1) - Float.intBitsToFloat(bits)) if bits < 0x7f7fffff else 2.028240960365167e31
        return math.ulp(float(value))

    nextUp = staticmethod(lambda value: math.nextafter(float(value), math.inf))
    nextDown = staticmethod(lambda value: math.nextafter(float(value), -math.inf))
    nextAfter = staticmethod(lambda start, direction: math.nextafter(float(start), float(direction)))

    @staticmethod
    def getExponent(value):
        value = float(value)
        if value != value or math.isinf(value):
            return 1024 if not isinstance(value, Float32) else 128
        if value == 0.0:
            return -1023 if not isinstance(value, Float32) else -127
        return math.frexp(value)[1] - 1

    scalb = staticmethod(lambda value, exponent: math.ldexp(float(value), int(exponent)))

    @staticmethod
    def IEEEremainder(left, right):
        try:
            return math.remainder(float(left), float(right))
        except ValueError:
            return math.nan


def _fits32(*values):
    return all(isinstance(value, Integer) or (_INT_MIN <= int(value) <= _INT_MAX and not isinstance(value, Long)) for value in values)


StrictMath = jvm.register(type('StrictMath', (Math,), {'__module__': __name__}), 'java.lang.StrictMath')
_float_statics(Float, True)
_float_statics(Double, False)


@java_class('java.lang.Enum')
class Enum(JavaObject):
    __java_enum__ = True

    def __init__(self, name=None, ordinal=0):
        self._enum_name = name
        self._enum_ordinal = int(ordinal)

    def name(self):
        return self._enum_name

    def ordinal(self):
        return self._enum_ordinal

    def toString(self):
        return self._enum_name

    def compareTo(self, other):
        if not isinstance(other, Enum) or other.getDeclaringClass() != self.getDeclaringClass():
            raise _exc('java.lang.ClassCastException')
        return self._enum_ordinal - other._enum_ordinal

    def getDeclaringClass(self):
        cls = type(self)
        for klass in cls.__mro__:
            bases = klass.__bases__
            if Enum in bases:
                return klass.__javaclass__
        return cls.__javaclass__

    def equals(self, other):
        return self is other

    def hashCode(self):
        return id(self) & 0x7fffffff

    def clone(self):
        raise _exc('java.lang.CloneNotSupportedException')

    def describeConstable(self):
        return jcollections.Optional(self)

    @staticmethod
    def valueOf(enum_class, name):
        python = enum_class._python_class if isinstance(enum_class, jvm.JavaClass) else enum_class
        if name is None:
            raise _exc('java.lang.NullPointerException', 'Name is null')
        for constant in python.values():
            if constant.name() == name:
                return constant
        raise _exc('java.lang.IllegalArgumentException', 'No enum constant %s.%s' % (enum_class.getName() if isinstance(enum_class, jvm.JavaClass) else python.__javaclass__.getName(), name))


def define_enum(cls, names):
    constants = []
    for ordinal, name in enumerate(names):
        constant = cls.__new__(cls)
        Enum.__init__(constant, name, ordinal)
        setattr(cls, name, constant)
        constants.append(constant)
    frozen = tuple(constants)
    array_type = jvm.array_type(cls.__javaclass__)

    def values():
        return array_type(list(frozen))

    def value_of(*arguments):
        if len(arguments) == 2:
            return Enum.valueOf(arguments[0], arguments[1])
        name = arguments[0]
        if name is None:
            raise _exc('java.lang.NullPointerException', 'Name is null')
        for constant in frozen:
            if constant._enum_name == name:
                return constant
        raise _exc('java.lang.IllegalArgumentException', 'No enum constant %s.%s' % (cls.__javaclass__.getName(), name))
    cls.values = staticmethod(values)
    cls.valueOf = staticmethod(value_of)
    return frozen


@java_class('java.lang.Record')
class Record(JavaObject):
    pass


@java_class('java.lang.Void')
class Void(JavaObject):
    TYPE = PRIMITIVES['void'][0].java_class
