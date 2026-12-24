import math
import random as _random

from onegram import jcollections, jvm
from onegram.emulation.java_io import Serializable
from onegram.emulation.java_lang_core import Comparable, Enum, Float32, Number, _digit_value, define_enum
from onegram.jvm import java_class

_MASK32 = 0xffffffff
_LONG_MIN = -(1 << 63)
_LONG_MAX = (1 << 63) - 1
_INT_MIN = -(1 << 31)
_INT_MAX = (1 << 31) - 1


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _arithmetic(message):
    return _exc('java.lang.ArithmeticException', message)


def _wrap(value, bits):
    value &= (1 << bits) - 1
    return value - (1 << bits) if value >> (bits - 1) else value


def _require(value):
    if value is None:
        raise _exc('java.lang.NullPointerException')
    return value


def _bytes_of(array, offset=0, length=None):
    values = list(array)
    if length is None:
        length = len(values) - offset
    if offset < 0 or length < 0 or offset + length > len(values):
        raise _exc('java.lang.IndexOutOfBoundsException')
    return bytes(int(value) & 0xff for value in values[offset:offset + length])


def _byte_array(data):
    return jvm.array_type('byte')([value - 256 if value > 127 else value for value in data])


def _round_float32(numerator, denominator):
    if numerator == 0:
        return Float32(0.0)
    negative = (numerator < 0) != (denominator < 0)
    numerator = abs(numerator)
    denominator = abs(denominator)
    exponent = numerator.bit_length() - denominator.bit_length()
    if exponent >= 0:
        scaled_denominator = denominator << exponent
        scaled_numerator = numerator
    else:
        scaled_numerator = numerator << -exponent
        scaled_denominator = denominator
    if scaled_numerator < scaled_denominator:
        exponent -= 1
        scaled_numerator <<= 1
    if exponent > 127:
        return Float32(-math.inf if negative else math.inf)
    bits = 24 if exponent >= -126 else max(0, 24 - (-126 - exponent))
    shift = bits - 1
    quotient, remainder = divmod(scaled_numerator << shift, scaled_denominator)
    twice = remainder * 2
    if twice > scaled_denominator or (twice == scaled_denominator and quotient & 1):
        quotient += 1
    if quotient.bit_length() > bits and bits == 24:
        quotient >>= 1
        exponent += 1
        if exponent > 127:
            return Float32(-math.inf if negative else math.inf)
    value = math.ldexp(quotient, exponent - shift)
    return Float32(-value if negative else value)


def _round_double(numerator, denominator):
    try:
        return numerator / denominator
    except OverflowError:
        return -math.inf if (numerator < 0) != (denominator < 0) else math.inf


@java_class('java.math.RoundingMode')
class RoundingMode(Enum):
    @staticmethod
    def _legacy(value):
        names = ('UP', 'DOWN', 'CEILING', 'FLOOR', 'HALF_UP', 'HALF_DOWN', 'HALF_EVEN', 'UNNECESSARY')
        if not 0 <= value < len(names):
            raise _exc('java.lang.IllegalArgumentException', 'argument out of range')
        return getattr(RoundingMode, names[value])


_ROUNDING_MODES = define_enum(RoundingMode, ('UP', 'DOWN', 'CEILING', 'FLOOR', 'HALF_UP', 'HALF_DOWN', 'HALF_EVEN', 'UNNECESSARY'))
_enum_value_of = RoundingMode.__dict__['valueOf']


def _rounding_value_of(*arguments):
    if len(arguments) == 1 and isinstance(arguments[0], int) and not isinstance(arguments[0], bool):
        return RoundingMode._legacy(int(arguments[0]))
    return _enum_value_of.__func__(*arguments)


RoundingMode.valueOf = staticmethod(_rounding_value_of)


def _mode(value):
    if isinstance(value, RoundingMode):
        return value.name()
    if isinstance(value, int) and not isinstance(value, bool):
        return RoundingMode._legacy(int(value)).name()
    if value is None:
        raise _exc('java.lang.NullPointerException')
    return str(value)


def _divide_rounded(numerator, denominator, mode):
    if denominator < 0:
        numerator, denominator = -numerator, -denominator
    quotient, remainder = divmod(numerator, denominator)
    if remainder == 0:
        return quotient
    if mode == 'UNNECESSARY':
        raise _arithmetic('Rounding necessary')
    negative = numerator < 0
    truncated = quotient + 1 if negative else quotient
    magnitude_remainder = remainder if not negative else denominator - remainder
    twice = magnitude_remainder * 2
    away = truncated - 1 if negative else truncated + 1
    if mode == 'DOWN':
        return truncated
    if mode == 'UP':
        return away
    if mode == 'FLOOR':
        return quotient
    if mode == 'CEILING':
        return quotient + 1
    if twice > denominator:
        return away
    if twice < denominator:
        return truncated
    if mode == 'HALF_UP':
        return away
    if mode == 'HALF_DOWN':
        return truncated
    return truncated if truncated % 2 == 0 else away


def _int_value(value):
    if isinstance(value, BigInteger):
        return value._value
    if isinstance(value, int) and not isinstance(value, bool):
        return int(value)
    _require(value)
    raise _exc('java.lang.ClassCastException', '%s cannot be cast to java.math.BigInteger' % type(value).__name__)


def _magnitude_words(value):
    magnitude = abs(value)
    words = []
    while magnitude:
        words.append(magnitude & _MASK32)
        magnitude >>= 32
    words.reverse()
    return words


def _big_hash(value):
    result = 0
    for word in _magnitude_words(value):
        result = (31 * result + word) & _MASK32
    result = _wrap(result, 32)
    return _wrap(result * (1 if value > 0 else -1 if value < 0 else 0), 32)


def _small_primes():
    limit = 1000
    sieve = bytearray([1]) * limit
    sieve[0] = sieve[1] = 0
    for number in range(2, int(limit ** 0.5) + 1):
        if sieve[number]:
            sieve[number * number::number] = bytearray(len(sieve[number * number::number]))
    return tuple(number for number in range(limit) if sieve[number])


_PRIMES = _small_primes()


def _miller_rabin(value, rounds, generator):
    if value < 2:
        return False
    for prime in _PRIMES:
        if value == prime:
            return True
        if value % prime == 0:
            return False
    odd = value - 1
    shift = 0
    while odd % 2 == 0:
        odd //= 2
        shift += 1
    witnesses = [2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41]
    if value >= 3317044064679887385961981:
        witnesses = [generator.randrange(2, value - 1) for _round in range(max(rounds, 1))]
    for witness in witnesses:
        current = pow(witness, odd, value)
        if current in (1, value - 1):
            continue
        for _step in range(shift - 1):
            current = current * current % value
            if current == value - 1:
                break
        else:
            return False
    return True


def _rounds_for(certainty, bits):
    rounds = (min(certainty, 2147483646) + 1) // 2
    if bits < 100:
        return min(rounds, 50)
    if bits < 256:
        return min(rounds, 27)
    if bits < 512:
        return min(rounds, 15)
    if bits < 768:
        return min(rounds, 8)
    if bits < 1024:
        return min(rounds, 4)
    return min(rounds, 2)


def _random_bits(bits, source):
    if bits < 0:
        raise _exc('java.lang.IllegalArgumentException', 'numBits must be non-negative')
    if bits == 0:
        return 0
    count = (bits + 7) // 8
    if source is None:
        data = bytearray(_random.SystemRandom().getrandbits(8 * count).to_bytes(count, 'big'))
    else:
        array = jvm.array_type('byte')(count)
        source.nextBytes(array)
        data = bytearray(int(value) & 0xff for value in array)
    data[0] &= (1 << (8 - (8 * count - bits))) - 1
    return int.from_bytes(bytes(data), 'big')


def _generator_for(source):
    if source is None:
        return _random.SystemRandom()
    generator = _random.Random()
    generator.seed(_random_bits(64, source))
    return generator


@java_class('java.math.BigInteger')
class BigInteger(Number, Comparable, Serializable):
    def __init__(self, *arguments):
        self._value = BigInteger._parse(arguments)

    @staticmethod
    def _parse(arguments):
        first = arguments[0] if arguments else None
        if isinstance(first, str) or first is None:
            _require(first)
            return BigInteger._from_string(first, int(arguments[1]) if len(arguments) > 1 else 10)
        if len(arguments) == 2 and isinstance(first, int) and not isinstance(first, bool) and not isinstance(arguments[1], int):
            if hasattr(arguments[1], 'nextBytes'):
                return _random_bits(int(first), arguments[1])
            return BigInteger._from_signum(int(first), _bytes_of(_require(arguments[1])))
        if len(arguments) == 4 and isinstance(first, int) and not isinstance(first, bool):
            return BigInteger._from_signum(int(first), _bytes_of(_require(arguments[1]), int(arguments[2]), int(arguments[3])))
        if len(arguments) == 3 and isinstance(first, int) and isinstance(arguments[1], int):
            return BigInteger._probable_prime(int(first), int(arguments[1]), arguments[2])
        if len(arguments) in (1, 3):
            data = _bytes_of(_require(first), *(int(value) for value in arguments[1:]))
            if not data:
                raise _exc('java.lang.NumberFormatException', 'Zero length BigInteger')
            return int.from_bytes(data, 'big', signed=True)
        raise _exc('java.lang.IllegalArgumentException')

    @staticmethod
    def _from_string(text, radix):
        if radix < 2 or radix > 36:
            raise _exc('java.lang.NumberFormatException', 'Radix out of range')
        if not text:
            raise _exc('java.lang.NumberFormatException', 'Zero length BigInteger')
        sign = 1
        cursor = 0
        minus = text.rfind('-')
        plus = text.rfind('+')
        if minus >= 0:
            if minus != 0 or plus >= 0:
                raise _exc('java.lang.NumberFormatException', 'Illegal embedded sign character')
            sign = -1
            cursor = 1
        elif plus >= 0:
            if plus != 0:
                raise _exc('java.lang.NumberFormatException', 'Illegal embedded sign character')
            cursor = 1
        if cursor == len(text):
            raise _exc('java.lang.NumberFormatException', 'Zero length BigInteger')
        value = 0
        for character in text[cursor:]:
            digit = _digit_value(character, radix)
            if digit < 0:
                raise _exc('java.lang.NumberFormatException', 'For input string: "%s"%s' % (text[cursor:], '' if radix == 10 else ' under radix %d' % radix))
            value = value * radix + digit
        return sign * value

    @staticmethod
    def _from_signum(signum, magnitude):
        if signum < -1 or signum > 1:
            raise _exc('java.lang.NumberFormatException', 'Invalid signum value')
        value = int.from_bytes(magnitude, 'big')
        if signum == 0 and value != 0:
            raise _exc('java.lang.NumberFormatException', 'signum-magnitude mismatch')
        return -value if signum < 0 else value

    @staticmethod
    def _probable_prime(bits, certainty, source):
        if bits < 2:
            raise _arithmetic('bitLength < 2')
        generator = _generator_for(source)
        rounds = _rounds_for(certainty, bits)
        while True:
            candidate = generator.getrandbits(bits) | (1 << (bits - 1)) | 1
            if bits == 2:
                candidate = generator.choice((2, 3))
            if _miller_rabin(candidate, rounds, generator):
                return candidate

    @classmethod
    def _of(cls, value):
        result = cls.__new__(cls)
        result._value = int(value)
        return result

    @staticmethod
    def valueOf(value):
        return BigInteger._of(int(value))

    @staticmethod
    def probablePrime(bits, source):
        return BigInteger._of(BigInteger._probable_prime(int(bits), 100, source))

    def nextProbablePrime(self):
        if self._value < 0:
            raise _arithmetic('start < 0: ' + self.toString())
        candidate = self._value + 1
        if candidate <= 2:
            return BigInteger._of(2)
        if candidate % 2 == 0:
            candidate += 1
        generator = _random.Random(candidate)
        while not _miller_rabin(candidate, 50, generator):
            candidate += 2
        return BigInteger._of(candidate)

    def isProbablePrime(self, certainty):
        if certainty <= 0:
            return True
        value = abs(self._value)
        if value == 2:
            return True
        if value < 2 or value % 2 == 0:
            return False
        return _miller_rabin(value, _rounds_for(int(certainty), value.bit_length()), _random.SystemRandom())

    def add(self, other):
        return BigInteger._of(self._value + _int_value(other))

    def subtract(self, other):
        return BigInteger._of(self._value - _int_value(other))

    def multiply(self, other):
        return BigInteger._of(self._value * _int_value(other))

    def _divisor(self, other):
        divisor = _int_value(other)
        if divisor == 0:
            raise _arithmetic('BigInteger divide by zero')
        return divisor

    def divide(self, other):
        divisor = self._divisor(other)
        quotient = abs(self._value) // abs(divisor)
        return BigInteger._of(quotient if (self._value < 0) == (divisor < 0) else -quotient)

    def remainder(self, other):
        divisor = self._divisor(other)
        remainder = abs(self._value) % abs(divisor)
        return BigInteger._of(remainder if self._value >= 0 else -remainder)

    def divideAndRemainder(self, other):
        return jvm.array_type(BigInteger)([self.divide(other), self.remainder(other)])

    def _modulus(self, other):
        modulus = _int_value(other)
        if modulus <= 0:
            raise _arithmetic('BigInteger: modulus not positive')
        return modulus

    def mod(self, other):
        return BigInteger._of(self._value % self._modulus(other))

    def modPow(self, exponent, other):
        modulus = self._modulus(other)
        power = _int_value(exponent)
        if modulus == 1:
            return BigInteger._of(0)
        try:
            return BigInteger._of(pow(self._value, power, modulus))
        except ValueError:
            raise _arithmetic('BigInteger not invertible.')

    def modInverse(self, other):
        modulus = self._modulus(other)
        if modulus == 1:
            return BigInteger._of(0)
        try:
            return BigInteger._of(pow(self._value, -1, modulus))
        except ValueError:
            raise _arithmetic('BigInteger not invertible.')

    def pow(self, exponent):
        exponent = int(exponent)
        if exponent < 0:
            raise _arithmetic('Negative exponent')
        return BigInteger._of(self._value ** exponent)

    def sqrt(self):
        if self._value < 0:
            raise _arithmetic('Negative BigInteger')
        return BigInteger._of(math.isqrt(self._value))

    def sqrtAndRemainder(self):
        root = self.sqrt()
        return jvm.array_type(BigInteger)([root, BigInteger._of(self._value - root._value * root._value)])

    def gcd(self, other):
        return BigInteger._of(math.gcd(self._value, _int_value(other)))

    def abs(self):
        return self if self._value >= 0 else BigInteger._of(-self._value)

    def negate(self):
        return BigInteger._of(-self._value)

    def signum(self):
        return (self._value > 0) - (self._value < 0)

    def shiftLeft(self, count):
        count = int(count)
        return BigInteger._of(self._value << count if count >= 0 else self._value >> -count)

    def shiftRight(self, count):
        count = int(count)
        return BigInteger._of(self._value >> count if count >= 0 else self._value << -count)

    def and_(self, other):
        return BigInteger._of(self._value & _int_value(other))

    def or_(self, other):
        return BigInteger._of(self._value | _int_value(other))

    def xor(self, other):
        return BigInteger._of(self._value ^ _int_value(other))

    def not_(self):
        return BigInteger._of(~self._value)

    def andNot(self, other):
        return BigInteger._of(self._value & ~_int_value(other))

    def _bit(self, index):
        index = int(index)
        if index < 0:
            raise _arithmetic('Negative bit address')
        return index

    def testBit(self, index):
        return bool((self._value >> self._bit(index)) & 1)

    def setBit(self, index):
        return BigInteger._of(self._value | (1 << self._bit(index)))

    def clearBit(self, index):
        return BigInteger._of(self._value & ~(1 << self._bit(index)))

    def flipBit(self, index):
        return BigInteger._of(self._value ^ (1 << self._bit(index)))

    def getLowestSetBit(self):
        if self._value == 0:
            return -1
        return (self._value & -self._value).bit_length() - 1

    def bitLength(self):
        return self._value.bit_length() if self._value >= 0 else (~self._value).bit_length()

    def bitCount(self):
        return bin(self._value if self._value >= 0 else ~self._value).count('1')

    def compareTo(self, other):
        value = _int_value(other)
        return (self._value > value) - (self._value < value)

    def equals(self, other):
        return isinstance(other, BigInteger) and other._value == self._value

    def hashCode(self):
        return _big_hash(self._value)

    def min(self, other):
        return self if self._value <= _int_value(other) else other

    def max(self, other):
        return self if self._value >= _int_value(other) else other

    def toString(self, *arguments):
        radix = int(arguments[0]) if arguments else 10
        if radix < 2 or radix > 36:
            radix = 10
        if radix == 10:
            return str(self._value)
        digits = '0123456789abcdefghijklmnopqrstuvwxyz'
        value = abs(self._value)
        if value == 0:
            return '0'
        output = []
        while value:
            value, digit = divmod(value, radix)
            output.append(digits[digit])
        return ('-' if self._value < 0 else '') + ''.join(reversed(output))

    def toByteArray(self):
        length = self.bitLength() // 8 + 1
        return _byte_array(self._value.to_bytes(length, 'big', signed=True))

    def intValue(self):
        return _wrap(self._value, 32)

    def longValue(self):
        return _wrap(self._value, 64)

    def shortValue(self):
        return _wrap(self._value, 16)

    def byteValue(self):
        return _wrap(self._value, 8)

    def doubleValue(self):
        return _round_double(self._value, 1)

    def floatValue(self):
        return _round_float32(self._value, 1)

    def _exact(self, minimum, maximum, kind):
        if not minimum <= self._value <= maximum:
            raise _arithmetic('BigInteger out of %s range' % kind)
        return self._value

    def longValueExact(self):
        return self._exact(_LONG_MIN, _LONG_MAX, 'long')

    def intValueExact(self):
        return self._exact(_INT_MIN, _INT_MAX, 'int')

    def shortValueExact(self):
        return self._exact(-32768, 32767, 'short')

    def byteValueExact(self):
        return self._exact(-128, 127, 'byte')

    def __int__(self):
        return self._value

    def __index__(self):
        return self._value

    def __float__(self):
        return self.doubleValue()

    def __repr__(self):
        return str(self._value)


setattr(BigInteger, 'and', BigInteger.and_)
setattr(BigInteger, 'or', BigInteger.or_)
setattr(BigInteger, 'not', BigInteger.not_)
BigInteger.ZERO = BigInteger._of(0)
BigInteger.ONE = BigInteger._of(1)
BigInteger.TWO = BigInteger._of(2)
BigInteger.TEN = BigInteger._of(10)
BigInteger.NEGATIVE_ONE = BigInteger._of(-1)


@java_class('java.math.MathContext')
class MathContext(Serializable):
    def __init__(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], str):
            self._from_string(arguments[0])
            return
        precision = int(arguments[0])
        mode = arguments[1] if len(arguments) > 1 else RoundingMode.HALF_UP
        if precision < 0:
            raise _exc('java.lang.IllegalArgumentException', 'Digits < 0')
        self._precision = precision
        self._rounding = _require(mode)

    def _from_string(self, text):
        try:
            if not text.startswith('precision='):
                raise ValueError(text)
            fence = text.index(' ')
            precision = int(text[10:fence])
            if not text.startswith('roundingMode=', fence + 1):
                raise ValueError(text)
            mode = RoundingMode.valueOf(text[fence + 14:])
        except (ValueError, jvm.JavaException):
            raise _exc('java.lang.IllegalArgumentException', 'bad string format')
        if precision < 0:
            raise _exc('java.lang.IllegalArgumentException', 'Digits < 0')
        self._precision = precision
        self._rounding = mode

    def getPrecision(self):
        return self._precision

    def getRoundingMode(self):
        return self._rounding

    def equals(self, other):
        return isinstance(other, MathContext) and other._precision == self._precision and other._rounding is self._rounding

    def hashCode(self):
        return _wrap(self._rounding.hashCode() + (self._precision << 2), 32)

    def toString(self):
        return 'precision=%d roundingMode=%s' % (self._precision, self._rounding.name())


MathContext.UNLIMITED = MathContext(0, RoundingMode.HALF_UP)
MathContext.DECIMAL32 = MathContext(7, RoundingMode.HALF_EVEN)
MathContext.DECIMAL64 = MathContext(16, RoundingMode.HALF_EVEN)
MathContext.DECIMAL128 = MathContext(34, RoundingMode.HALF_EVEN)


def _digits(value):
    return len(str(abs(value))) if value else 1


def _check_scale(value):
    if value > _INT_MAX:
        raise _arithmetic('Underflow')
    if value < _INT_MIN:
        raise _arithmetic('Overflow')
    return value


def _decimal_value(value):
    if isinstance(value, BigDecimal):
        return value
    _require(value)
    raise _exc('java.lang.ClassCastException', '%s cannot be cast to java.math.BigDecimal' % type(value).__name__)


def _is_digit(character):
    return _digit_value(character, 10) >= 0


def _parse_decimal(text):
    length = len(text)
    if length == 0:
        raise _exc('java.lang.NumberFormatException', 'Index 0 out of bounds for length 0')
    index = 0
    negative = False
    if text[0] in '+-':
        negative = text[0] == '-'
        index = 1
    digits = []
    fraction = 0
    seen_point = False
    exponent = 0
    while index < length:
        character = text[index]
        if _is_digit(character):
            digits.append(str(_digit_value(character, 10)))
            if seen_point:
                fraction += 1
        elif character == '.':
            if seen_point:
                raise _exc('java.lang.NumberFormatException', 'Character array contains more than one decimal point.')
            seen_point = True
        elif character in 'eE':
            exponent_text = text[index + 1:]
            if not exponent_text:
                raise _exc('java.lang.NumberFormatException', 'No exponent digits.')
            exponent_sign = 1
            if exponent_text[0] in '+-':
                exponent_sign = -1 if exponent_text[0] == '-' else 1
                exponent_text = exponent_text[1:]
            if not exponent_text or not all(_is_digit(value) for value in exponent_text):
                raise _exc('java.lang.NumberFormatException', 'No exponent digits.')
            exponent = exponent_sign * int(''.join(str(_digit_value(value, 10)) for value in exponent_text))
            break
        else:
            raise _exc('java.lang.NumberFormatException', 'Character %s is neither a decimal digit number, decimal point, nor "e" notation exponential mark.' % character)
        index += 1
    if not digits:
        raise _exc('java.lang.NumberFormatException', 'No digits found.')
    scale = fraction - exponent
    if scale > _INT_MAX or scale < _INT_MIN:
        raise _exc('java.lang.NumberFormatException', 'Scale out of range.')
    unscaled = int(''.join(digits))
    return -unscaled if negative else unscaled, scale


def _round_to(unscaled, scale, precision, mode):
    if precision == 0:
        return unscaled, scale
    digits = _digits(unscaled)
    while digits > precision:
        drop = digits - precision
        unscaled = _divide_rounded(unscaled, 10 ** drop, mode)
        scale = _check_scale(scale - drop)
        digits = _digits(unscaled)
    return unscaled, scale


def _strip_to(unscaled, scale, preferred):
    while scale > preferred and unscaled % 10 == 0 and unscaled != 0:
        unscaled //= 10
        scale -= 1
    return unscaled, scale


def _context(value):
    if value is None:
        raise _exc('java.lang.NullPointerException')
    return value


@java_class('java.math.BigDecimal')
class BigDecimal(Number, Comparable, Serializable):
    ROUND_UP = 0
    ROUND_DOWN = 1
    ROUND_CEILING = 2
    ROUND_FLOOR = 3
    ROUND_HALF_UP = 4
    ROUND_HALF_DOWN = 5
    ROUND_HALF_EVEN = 6
    ROUND_UNNECESSARY = 7

    def __init__(self, *arguments):
        unscaled, scale, context = BigDecimal._parse(arguments)
        if context is not None and context.getPrecision() > 0:
            unscaled, scale = _round_to(unscaled, scale, context.getPrecision(), context.getRoundingMode().name())
        self._unscaled = unscaled
        self._scale = scale

    @staticmethod
    def _parse(arguments):
        first = _require(arguments[0])
        rest = list(arguments[1:])
        context = rest.pop() if rest and isinstance(rest[-1], MathContext) else None
        if isinstance(first, BigInteger):
            return first._value, int(rest[0]) if rest else 0, context
        if isinstance(first, str):
            unscaled, scale = _parse_decimal(first)
            return unscaled, scale, context
        java = getattr(type(first), '__javaclass__', None)
        if java is not None and java.isArray():
            text = ''.join(first)
            if rest:
                offset, length = int(rest[0]), int(rest[1])
                if offset < 0 or length < 0 or offset + length > len(text):
                    raise _exc('java.lang.NumberFormatException', 'Bad offset or len arguments for char[] input.')
                text = text[offset:offset + length]
            unscaled, scale = _parse_decimal(text)
            return unscaled, scale, context
        if isinstance(first, float):
            if math.isnan(first) or math.isinf(first):
                raise _exc('java.lang.NumberFormatException', 'Infinite or NaN')
            numerator, denominator = first.as_integer_ratio()
            scale = denominator.bit_length() - 1
            return numerator * 5 ** scale, scale, context
        return int(first), 0, context

    @classmethod
    def _of(cls, unscaled, scale):
        result = cls.__new__(cls)
        result._unscaled = int(unscaled)
        result._scale = _check_scale(int(scale))
        return result

    @staticmethod
    def valueOf(value, *scale):
        if isinstance(value, float):
            from onegram.emulation.java_lang_core import double_string
            return BigDecimal(double_string(value))
        return BigDecimal._of(int(value), int(scale[0]) if scale else 0)

    def _rounded(self, unscaled, scale, context):
        if context is None or context.getPrecision() == 0:
            return BigDecimal._of(unscaled, scale)
        unscaled, scale = _round_to(unscaled, scale, context.getPrecision(), context.getRoundingMode().name())
        return BigDecimal._of(unscaled, scale)

    def _aligned(self, other):
        other = _decimal_value(other)
        scale = max(self._scale, other._scale)
        return self._unscaled * 10 ** (scale - self._scale), other._unscaled * 10 ** (scale - other._scale), scale

    def add(self, other, *context):
        other = _decimal_value(other)
        if context and context[0].getPrecision() > 0 and (self._unscaled == 0 or other._unscaled == 0):
            mc = context[0]
            preferred = max(self._scale, other._scale)
            if self._unscaled == 0 and other._unscaled == 0:
                return BigDecimal._of(0, preferred)
            result = (other if self._unscaled == 0 else self).round(mc)
            if result._scale == preferred:
                return result
            if result._scale > preferred:
                unscaled, scale = _strip_to(result._unscaled, result._scale, preferred)
                return BigDecimal._of(unscaled, scale)
            room = mc.getPrecision() - result.precision()
            needed = preferred - result._scale
            return result.setScale(preferred if room >= needed else result._scale + room)
        left, right, scale = self._aligned(other)
        return self._rounded(left + right, scale, context[0] if context else None)

    def subtract(self, other, *context):
        return self.add(_decimal_value(other).negate(), *context)

    def multiply(self, other, *context):
        other = _decimal_value(other)
        return self._rounded(self._unscaled * other._unscaled, _check_scale(self._scale + other._scale), context[0] if context else None)

    def _rational_divide(self, other, scale, mode):
        numerator = self._unscaled * 10 ** max(0, scale - self._scale + other._scale)
        denominator = other._unscaled * 10 ** max(0, -(scale - self._scale + other._scale))
        return _divide_rounded(numerator, denominator, mode)

    def divide(self, other, *arguments):
        other = _decimal_value(other)
        if other._unscaled == 0:
            raise _arithmetic('Division undefined' if self._unscaled == 0 else 'Division by zero')
        preferred = _check_scale(self._scale - other._scale)
        if not arguments:
            return self._exact_divide(other, preferred)
        if len(arguments) == 1 and isinstance(arguments[0], MathContext):
            context = arguments[0]
            if context.getPrecision() == 0:
                return self._exact_divide(other, preferred)
            return self._context_divide(other, preferred, context)
        if len(arguments) == 1:
            return BigDecimal._of(self._rational_divide(other, self._scale, _mode(arguments[0])), self._scale)
        scale = int(arguments[0])
        return BigDecimal._of(self._rational_divide(other, scale, _mode(arguments[1])), scale)

    def _exact_divide(self, other, preferred):
        if self._unscaled == 0:
            return BigDecimal._of(0, max(min(preferred, _INT_MAX), _INT_MIN))
        numerator = self._unscaled
        denominator = other._unscaled
        exponent = other._scale - self._scale
        divisor = math.gcd(numerator, denominator)
        numerator //= divisor
        denominator //= divisor
        if denominator < 0:
            numerator, denominator = -numerator, -denominator
        twos = 0
        while denominator % 2 == 0:
            denominator //= 2
            twos += 1
        fives = 0
        while denominator % 5 == 0:
            denominator //= 5
            fives += 1
        if denominator != 1:
            raise _arithmetic('Non-terminating decimal expansion; no exact representable decimal result.')
        extra = max(twos, fives)
        unscaled = numerator * 2 ** (extra - twos) * 5 ** (extra - fives)
        scale = extra - exponent
        if scale < preferred:
            unscaled *= 10 ** (preferred - scale)
            scale = preferred
        unscaled, scale = _strip_to(unscaled, scale, preferred)
        return BigDecimal._of(unscaled, scale)

    def _context_divide(self, other, preferred, context):
        precision = context.getPrecision()
        mode = context.getRoundingMode().name()
        if self._unscaled == 0:
            return BigDecimal._of(0, max(min(preferred, _INT_MAX), _INT_MIN))
        numerator = abs(self._unscaled) * 10 ** max(0, other._scale - self._scale)
        denominator = abs(other._unscaled) * 10 ** max(0, self._scale - other._scale)
        magnitude = len(str(numerator)) - len(str(denominator))
        if numerator * 10 ** max(0, -magnitude) < denominator * 10 ** max(0, magnitude):
            magnitude -= 1
        scale = precision - 1 - magnitude
        quotient, scale = _round_to(self._rational_divide(other, scale, mode), scale, precision, mode)
        unscaled, scale = _strip_to(quotient, scale, preferred)
        return BigDecimal._of(unscaled, scale)

    def divideToIntegralValue(self, other, *context):
        other = _decimal_value(other)
        if other._unscaled == 0:
            raise _arithmetic('Division undefined' if self._unscaled == 0 else 'Division by zero')
        preferred = _check_scale(self._scale - other._scale)
        numerator = self._unscaled * 10 ** max(0, other._scale - self._scale)
        denominator = other._unscaled * 10 ** max(0, self._scale - other._scale)
        quotient = abs(numerator) // abs(denominator)
        if (numerator < 0) != (denominator < 0):
            quotient = -quotient
        scale = 0
        if preferred < 0:
            quotient, scale = _strip_to(quotient, 0, preferred)
        if scale < preferred:
            quotient *= 10 ** (preferred - scale)
            scale = preferred
        if context and context[0].getPrecision() > 0 and _digits(quotient) - scale > context[0].getPrecision() and quotient != 0:
            raise _arithmetic('Division impossible')
        return BigDecimal._of(quotient, scale)

    def remainder(self, other, *context):
        other = _decimal_value(other)
        quotient = self.divideToIntegralValue(other, *context)
        return self.subtract(quotient.multiply(other))

    def divideAndRemainder(self, other, *context):
        other = _decimal_value(other)
        quotient = self.divideToIntegralValue(other, *context)
        return jvm.array_type(BigDecimal)([quotient, self.subtract(quotient.multiply(other))])

    def pow(self, exponent, *context):
        exponent = int(exponent)
        if not context or context[0].getPrecision() == 0:
            if exponent < 0 or exponent > 999999999:
                raise _arithmetic('Invalid operation')
            return BigDecimal._of(self._unscaled ** exponent, _check_scale(self._scale * exponent))
        context = context[0]
        if exponent < -999999999 or exponent > 999999999:
            raise _arithmetic('Invalid operation')
        if exponent == 0:
            return BigDecimal.ONE
        magnitude = abs(exponent)
        length = len(str(magnitude))
        if length > context.getPrecision():
            raise _arithmetic('Invalid operation')
        work = MathContext(context.getPrecision() + length + 1, context.getRoundingMode())
        accumulator = BigDecimal.ONE
        seen = False
        bits = magnitude
        for step in range(1, 32):
            bits = _wrap(bits + bits, 32)
            if bits < 0:
                seen = True
                accumulator = accumulator.multiply(self, work)
            if step == 31:
                break
            if seen:
                accumulator = accumulator.multiply(accumulator, work)
        if exponent < 0:
            accumulator = BigDecimal.ONE.divide(accumulator, work)
        return accumulator.round(context)

    def sqrt(self, context):
        context = _context(context)
        if self._unscaled < 0:
            raise _arithmetic('Attempted square root of negative BigDecimal')
        preferred = self._scale // 2 if self._scale >= 0 else -((-self._scale) // 2)
        if self._unscaled == 0:
            return BigDecimal._of(0, preferred)
        precision = context.getPrecision()
        mode = context.getRoundingMode().name()
        target = precision if precision > 0 else _digits(self._unscaled) // 2 + 1
        unscaled = self._unscaled
        scale = self._scale
        if scale % 2:
            unscaled *= 10
            scale += 1
        shift = max(0, 2 * (target + 2) - _digits(unscaled))
        shift += shift % 2
        square = unscaled * 10 ** shift
        root = math.isqrt(square)
        root_scale = (scale + shift) // 2
        if root * root != square:
            if precision == 0 or mode == 'UNNECESSARY':
                raise _arithmetic('Computed square root not exact.')
            rounded, rounded_scale = _round_to(root * 10 + 1, root_scale + 1, precision, mode)
            return BigDecimal._of(rounded, rounded_scale)
        root, root_scale = _strip_to(root, root_scale, _INT_MIN)
        result = BigDecimal._of(root, root_scale)
        zero = BigDecimal._of(0, preferred)
        if precision == 0:
            return result.add(zero)
        return result.round(context).stripTrailingZeros().add(zero, MathContext(precision, RoundingMode.UNNECESSARY))

    def abs(self, *context):
        if self._unscaled >= 0 and not context:
            return self
        return self._rounded(abs(self._unscaled), self._scale, context[0] if context else None)

    def negate(self, *context):
        return self._rounded(-self._unscaled, self._scale, context[0] if context else None)

    def plus(self, *context):
        if not context:
            return self
        return self.round(context[0])

    def round(self, context):
        context = _context(context)
        if context.getPrecision() == 0:
            return self
        unscaled, scale = _round_to(self._unscaled, self._scale, context.getPrecision(), context.getRoundingMode().name())
        if unscaled == self._unscaled and scale == self._scale:
            return self
        return BigDecimal._of(unscaled, scale)

    def setScale(self, scale, *mode):
        scale = int(scale)
        rounding = _mode(mode[0]) if mode else 'UNNECESSARY'
        if scale == self._scale:
            return self
        if scale > self._scale:
            return BigDecimal._of(self._unscaled * 10 ** (scale - self._scale), scale)
        return BigDecimal._of(_divide_rounded(self._unscaled, 10 ** (self._scale - scale), rounding), scale)

    def scale(self):
        return self._scale

    def precision(self):
        return _digits(self._unscaled)

    def unscaledValue(self):
        return BigInteger._of(self._unscaled)

    def signum(self):
        return (self._unscaled > 0) - (self._unscaled < 0)

    def ulp(self):
        return BigDecimal._of(1, self._scale)

    def movePointLeft(self, count):
        result = BigDecimal._of(self._unscaled, _check_scale(self._scale + int(count)))
        return result.setScale(0) if result._scale < 0 else result

    def movePointRight(self, count):
        result = BigDecimal._of(self._unscaled, _check_scale(self._scale - int(count)))
        return result.setScale(0) if result._scale < 0 else result

    def scaleByPowerOfTen(self, count):
        return BigDecimal._of(self._unscaled, _check_scale(self._scale - int(count)))

    def stripTrailingZeros(self):
        if self._unscaled == 0:
            return BigDecimal.ZERO
        unscaled, scale = _strip_to(self._unscaled, self._scale, _INT_MIN)
        return BigDecimal._of(unscaled, scale)

    def compareTo(self, other):
        left, right, _scale = self._aligned(other)
        return (left > right) - (left < right)

    def equals(self, other):
        return isinstance(other, BigDecimal) and other._scale == self._scale and other._unscaled == self._unscaled

    def hashCode(self):
        return _wrap(31 * _big_hash(self._unscaled) + self._scale, 32)

    def min(self, other):
        return self if self.compareTo(other) <= 0 else other

    def max(self, other):
        return self if self.compareTo(other) >= 0 else other

    def _layout(self, scientific):
        coefficient = str(abs(self._unscaled))
        if self._scale == 0:
            return ('-' if self._unscaled < 0 else '') + coefficient
        adjusted = -self._scale + (len(coefficient) - 1)
        if self._scale >= 0 and adjusted >= -6:
            pad = self._scale - len(coefficient)
            if pad >= 0:
                text = '0.' + '0' * pad + coefficient
            else:
                text = coefficient[:-pad] + '.' + coefficient[-pad:]
        else:
            if scientific:
                text = coefficient[0] + ('.' + coefficient[1:] if len(coefficient) > 1 else '')
            else:
                significant = adjusted % 3
                adjusted -= significant
                significant += 1
                if self._unscaled == 0:
                    if significant == 1:
                        text = '0'
                    elif significant == 2:
                        text = '0.00'
                        adjusted += 3
                    else:
                        text = '0.0'
                        adjusted += 3
                elif significant >= len(coefficient):
                    text = coefficient + '0' * (significant - len(coefficient))
                else:
                    text = coefficient[:significant] + '.' + coefficient[significant:]
            if adjusted != 0:
                text += 'E' + ('+' if adjusted > 0 else '') + str(adjusted)
        return ('-' if self._unscaled < 0 else '') + text

    def toString(self):
        return self._layout(True)

    def toEngineeringString(self):
        return self._layout(False)

    def toPlainString(self):
        if self._scale == 0:
            return str(self._unscaled)
        if self._scale < 0:
            if self._unscaled == 0:
                return '0'
            return str(self._unscaled) + '0' * -self._scale
        coefficient = str(abs(self._unscaled))
        sign = '-' if self._unscaled < 0 else ''
        if len(coefficient) > self._scale:
            return sign + coefficient[:-self._scale] + '.' + coefficient[-self._scale:]
        return sign + '0.' + '0' * (self._scale - len(coefficient)) + coefficient

    def toBigInteger(self):
        if self._scale <= 0:
            return BigInteger._of(self._unscaled * 10 ** -self._scale)
        quotient = abs(self._unscaled) // 10 ** self._scale
        return BigInteger._of(quotient if self._unscaled >= 0 else -quotient)

    def toBigIntegerExact(self):
        if self._scale > 0 and self._unscaled % 10 ** self._scale:
            raise _arithmetic('Rounding necessary')
        return self.toBigInteger()

    def intValue(self):
        return _wrap(self.toBigInteger()._value, 32)

    def longValue(self):
        return _wrap(self.toBigInteger()._value, 64)

    def _exact(self, minimum, maximum):
        if self._scale > 0 and self._unscaled % 10 ** self._scale:
            raise _arithmetic('Rounding necessary')
        value = self.toBigInteger()._value
        if not minimum <= value <= maximum:
            raise _arithmetic('Overflow')
        return value

    def intValueExact(self):
        return self._exact(_INT_MIN, _INT_MAX)

    def longValueExact(self):
        return self._exact(_LONG_MIN, _LONG_MAX)

    def shortValueExact(self):
        return self._exact(-32768, 32767)

    def byteValueExact(self):
        return self._exact(-128, 127)

    def _fraction(self):
        if self._scale <= 0:
            return self._unscaled * 10 ** -self._scale, 1
        return self._unscaled, 10 ** self._scale

    def doubleValue(self):
        return _round_double(*self._fraction())

    def floatValue(self):
        return _round_float32(*self._fraction())

    def __float__(self):
        return self.doubleValue()

    def __repr__(self):
        return self.toString()


BigDecimal.ZERO = BigDecimal._of(0, 0)
BigDecimal.ONE = BigDecimal._of(1, 0)
BigDecimal.TWO = BigDecimal._of(2, 0)
BigDecimal.TEN = BigDecimal._of(10, 0)
