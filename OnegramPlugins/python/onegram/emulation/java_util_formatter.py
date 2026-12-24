import decimal
import math
import struct

from onegram import jcollections, jvm
from onegram.emulation import java_io, java_lang, java_math
from onegram.emulation.java_lang_core import (Boolean, Byte, Double, Enum, Float32, Integer, Long, Short, StringBuilder, System, _FloatBox, _IntegerBox,
                                              compose, define_enum, utf16)
from onegram.emulation.java_locale import Locale
from onegram.jvm import JavaObject, java_class, java_interface

_LEFT_JUSTIFY = 1 << 0
_UPPERCASE = 1 << 1
_ALTERNATE = 1 << 2
_PLUS = 1 << 3
_LEADING_SPACE = 1 << 4
_ZERO_PAD = 1 << 5
_GROUP = 1 << 6
_PARENTHESES = 1 << 7
_PREVIOUS = 1 << 8
_FLAG_CHARACTERS = {'-': _LEFT_JUSTIFY, '#': _ALTERNATE, '+': _PLUS, ' ': _LEADING_SPACE, '0': _ZERO_PAD, ',': _GROUP, '(': _PARENTHESES, '<': _PREVIOUS}
_FLAG_ORDER = ((_LEFT_JUSTIFY, '-'), (_UPPERCASE, '^'), (_ALTERNATE, '#'), (_PLUS, '+'), (_LEADING_SPACE, ' '), (_ZERO_PAD, '0'), (_GROUP, ','),
               (_PARENTHESES, '('), (_PREVIOUS, '<'))
_PARSER_FLAGS = ',-(+# 0<'
_GENERAL = frozenset('bBhHsS')
_CHARACTER = frozenset('cC')
_INTEGER = frozenset('doxX')
_FLOAT = frozenset('eEfgGaA')
_TEXT = frozenset('n%')
_VALID = _GENERAL | _CHARACTER | _INTEGER | _FLOAT | _TEXT | frozenset('tT')
_DATE_TIME = frozenset('HIklMNLQpsSTzZaAbBCdehjmyYRrcDF')
_INT_MIN = -(1 << 31)
_INT_MAX = (1 << 31) - 1


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _flags_string(flags):
    return ''.join(character for bit, character in _FLAG_ORDER if flags & bit)


@java_class('java.util.IllegalFormatException')
class IllegalFormatException(java_lang.IllegalArgumentException):
    java_name = 'java.util.IllegalFormatException'


@java_class('java.util.DuplicateFormatFlagsException')
class DuplicateFormatFlagsException(IllegalFormatException):
    java_name = 'java.util.DuplicateFormatFlagsException'

    def __init__(self, flags):
        if flags is None:
            raise _exc('java.lang.NullPointerException')
        IllegalFormatException.__init__(self, "Flags = '%s'" % flags)
        self._flags = flags

    def getFlags(self):
        return self._flags


@java_class('java.util.UnknownFormatConversionException')
class UnknownFormatConversionException(IllegalFormatException):
    java_name = 'java.util.UnknownFormatConversionException'

    def __init__(self, conversion):
        if conversion is None:
            raise _exc('java.lang.NullPointerException')
        IllegalFormatException.__init__(self, "Conversion = '%s'" % conversion)
        self._conversion = conversion

    def getConversion(self):
        return self._conversion


@java_class('java.util.UnknownFormatFlagsException')
class UnknownFormatFlagsException(IllegalFormatException):
    java_name = 'java.util.UnknownFormatFlagsException'

    def __init__(self, flags):
        if flags is None:
            raise _exc('java.lang.NullPointerException')
        IllegalFormatException.__init__(self, 'Flags = ' + flags)
        self._flags = flags

    def getFlags(self):
        return self._flags


@java_class('java.util.IllegalFormatPrecisionException')
class IllegalFormatPrecisionException(IllegalFormatException):
    java_name = 'java.util.IllegalFormatPrecisionException'

    def __init__(self, precision):
        IllegalFormatException.__init__(self, str(int(precision)) if not isinstance(precision, str) else str(ord(precision)))
        self._precision = int(precision) if not isinstance(precision, str) else ord(precision)

    def getPrecision(self):
        return self._precision


@java_class('java.util.IllegalFormatWidthException')
class IllegalFormatWidthException(IllegalFormatException):
    java_name = 'java.util.IllegalFormatWidthException'

    def __init__(self, width):
        IllegalFormatException.__init__(self, str(int(width)))
        self._width = int(width)

    def getWidth(self):
        return self._width


@java_class('java.util.IllegalFormatFlagsException')
class IllegalFormatFlagsException(IllegalFormatException):
    java_name = 'java.util.IllegalFormatFlagsException'

    def __init__(self, flags):
        if flags is None:
            raise _exc('java.lang.NullPointerException')
        IllegalFormatException.__init__(self, "Flags = '%s'" % flags)
        self._flags = flags

    def getFlags(self):
        return self._flags


@java_class('java.util.MissingFormatArgumentException')
class MissingFormatArgumentException(IllegalFormatException):
    java_name = 'java.util.MissingFormatArgumentException'

    def __init__(self, specifier):
        if specifier is None:
            raise _exc('java.lang.NullPointerException')
        IllegalFormatException.__init__(self, "Format specifier '%s'" % specifier)
        self._specifier = specifier

    def getFormatSpecifier(self):
        return self._specifier


@java_class('java.util.MissingFormatWidthException')
class MissingFormatWidthException(IllegalFormatException):
    java_name = 'java.util.MissingFormatWidthException'

    def __init__(self, specifier):
        if specifier is None:
            raise _exc('java.lang.NullPointerException')
        IllegalFormatException.__init__(self, specifier)
        self._specifier = specifier

    def getFormatSpecifier(self):
        return self._specifier


@java_class('java.util.IllegalFormatConversionException')
class IllegalFormatConversionException(IllegalFormatException):
    java_name = 'java.util.IllegalFormatConversionException'

    def __init__(self, conversion, argument):
        if argument is None:
            raise _exc('java.lang.NullPointerException')
        IllegalFormatException.__init__(self, '%s != %s' % (conversion, argument.getName()))
        self._conversion = conversion
        self._argument = argument

    def getConversion(self):
        return self._conversion

    def getArgumentClass(self):
        return self._argument


@java_class('java.util.FormatFlagsConversionMismatchException')
class FormatFlagsConversionMismatchException(IllegalFormatException):
    java_name = 'java.util.FormatFlagsConversionMismatchException'

    def __init__(self, flags, conversion):
        if flags is None:
            raise _exc('java.lang.NullPointerException')
        IllegalFormatException.__init__(self, 'Conversion = %s, Flags = %s' % (conversion, flags))
        self._flags = flags
        self._conversion = conversion

    def getFlags(self):
        return self._flags

    def getConversion(self):
        return self._conversion


@java_class('java.util.IllegalFormatCodePointException')
class IllegalFormatCodePointException(IllegalFormatException):
    java_name = 'java.util.IllegalFormatCodePointException'

    def __init__(self, code):
        IllegalFormatException.__init__(self, 'Code point = %#x' % (int(code) & 0xffffffff))
        self._code = int(code)

    def getCodePoint(self):
        return self._code


@java_class('java.util.FormatterClosedException')
class FormatterClosedException(java_lang.IllegalStateException):
    java_name = 'java.util.FormatterClosedException'


@java_interface('java.util.Formattable')
class Formattable(JavaObject):
    pass


@java_class('java.util.FormattableFlags')
class FormattableFlags(JavaObject):
    LEFT_JUSTIFY = _LEFT_JUSTIFY
    UPPERCASE = _UPPERCASE
    ALTERNATE = _ALTERNATE


def class_of(value):
    if isinstance(value, bool):
        return Boolean.__javaclass__
    if isinstance(value, _IntegerBox):
        return value.getClass()
    if isinstance(value, int):
        return (Integer if _INT_MIN <= value <= _INT_MAX else Long).__javaclass__
    if isinstance(value, (Float32, _FloatBox)):
        return value.getClass() if isinstance(value, _FloatBox) else jvm.require_class('java.lang.Float')
    if isinstance(value, float):
        return Double.__javaclass__
    if isinstance(value, str):
        return jvm.require_class('java.lang.String')
    getter = getattr(value, 'getClass', None)
    if callable(getter):
        return getter()
    return jvm.require_class('java.lang.Object')


def _integer_bits(value):
    if isinstance(value, bool):
        return None
    box = type(value)
    if box is Byte:
        return 8
    if box is Short:
        return 16
    if box is Integer:
        return 32
    if box is Long:
        return 64
    if isinstance(value, int):
        return 32 if _INT_MIN <= value <= _INT_MAX else 64
    return None


def _shortest(value):
    text = repr(float(value))
    mantissa, _, exponent = text.partition('e')
    exponent = int(exponent) if exponent else 0
    whole, _, fraction = mantissa.partition('.')
    digits = (whole + fraction).lstrip('0')
    leading = len(whole + fraction) - len((whole + fraction).lstrip('0'))
    decimal_exponent = len(whole) + exponent - leading
    digits = digits.rstrip('0') or '0'
    return list(digits), decimal_exponent


def _apply_precision(exponent, digits, precision):
    count = len(digits)
    if precision >= count or precision < 0:
        return exponent
    if precision == 0:
        if digits[0] >= '5':
            digits[0] = '1'
            digits[1:] = ['0'] * (count - 1)
            return exponent + 1
        digits[:] = ['0'] * count
        return exponent
    if digits[precision] >= '5':
        index = precision - 1
        current = digits[index]
        if current == '9':
            while current == '9' and index > 0:
                index -= 1
                current = digits[index]
            if current == '9':
                digits[0] = '1'
                digits[1:] = ['0'] * (count - 1)
                return exponent + 1
        digits[index] = chr(ord(current) + 1)
        digits[index + 1:] = ['0'] * (count - index - 1)
    else:
        digits[precision:] = ['0'] * (count - precision)
    return exponent


def _fill_decimal(precision, digits, exponent):
    count = len(digits)
    if exponent > 0:
        if count < exponent:
            return ''.join(digits) + '0' * (exponent - count)
        fraction = min(count - exponent, precision)
        text = ''.join(digits[:exponent])
        if fraction > 0:
            text += '.' + ''.join(digits[exponent:exponent + fraction])
        return text
    zeros = max(0, min(-exponent, precision))
    kept = max(0, min(count, precision + exponent))
    if zeros > 0:
        return '0.' + '0' * zeros + (''.join(digits[:kept]) if kept > 0 else '')
    if kept > 0:
        return '0.' + ''.join(digits[:kept])
    return '0'


def _fill_scientific(precision, digits, exponent):
    count = len(digits)
    kept = max(0, min(count - 1, precision))
    mantissa = digits[0] + ('.' + ''.join(digits[1:1 + kept]) if kept > 0 else '')
    if exponent <= 0:
        sign = '-'
        value = -exponent + 1
    else:
        sign = '+'
        value = exponent - 1
    return mantissa, sign + ('%02d' % value)


def _add_zeros(text, precision):
    dot = text.find('.')
    if dot == -1:
        current = 0
        need_dot = True
    else:
        current = len(text) - dot - 1
        need_dot = False
    if current == precision:
        return text
    if need_dot:
        text += '.'
    return text + '0' * (precision - current)


def _hex_double(value, precision):
    if not math.isfinite(value) or value == 0.0 or precision == 0 or precision >= 13:
        return Double.toHexString(value)[2:]
    subnormal = abs(value) < 2.2250738585072014e-308
    if subnormal:
        value *= 2.0 ** 54
    bits = struct.unpack('>Q', struct.pack('>d', value))[0]
    shift = 52 - (1 + precision * 4)
    significand = (bits & 0x7fffffffffffffff) >> shift
    rounding = bits & ((1 << shift) - 1)
    least_zero = (significand & 1) == 0
    round_bit = ((1 << (shift - 1)) & rounding) != 0
    sticky = shift > 1 and (~(1 << (shift - 1)) & rounding) != 0
    if (least_zero and round_bit and sticky) or (not least_zero and round_bit):
        significand += 1
    sign = bits & (1 << 63)
    result = struct.unpack('>d', struct.pack('>Q', (sign | (significand << shift)) & 0xffffffffffffffff))[0]
    if math.isinf(result):
        return '1.0p1024'
    text = Double.toHexString(result)[2:]
    if not subnormal:
        return text
    index = text.find('p')
    return text[:index] + 'p' + str(int(text[index + 1:]) - 54)


class _FixedString(object):
    index = -2

    def __init__(self, text):
        self.text = text

    def print(self, formatter, argument, locale):
        formatter._append(self.text)

    def __str__(self):
        return self.text


class _Specifier(object):
    def __init__(self, index, flags, width, precision, date_time, conversion):
        self.index = int(index) if index is not None else 0
        self.flags = 0
        for character in flags:
            bit = _FLAG_CHARACTERS.get(character)
            if bit is None:
                raise UnknownFormatFlagsException(character)
            if self.flags & bit:
                raise DuplicateFormatFlagsException(_flags_string(bit))
            self.flags |= bit
        if self.flags & _PREVIOUS:
            self.index = -1
        self.width = -1
        if width is not None:
            self.width = int(width)
            if self.width > _INT_MAX:
                raise IllegalFormatWidthException(-2147483648)
        self.precision = -1
        if precision is not None:
            self.precision = int(precision)
            if self.precision > _INT_MAX:
                raise IllegalFormatPrecisionException(-2147483648)
        self.date_time = date_time is not None
        if self.date_time and date_time == 'T':
            self.flags |= _UPPERCASE
        conversion_char = conversion
        if not self.date_time:
            if conversion_char not in _VALID:
                raise UnknownFormatConversionException(conversion_char)
            if conversion_char.isupper():
                self.flags |= _UPPERCASE
                conversion_char = conversion_char.lower()
            if conversion_char in _TEXT:
                self.index = -2
        self.conversion = conversion_char
        if self.date_time:
            self._check_date_time()
        elif conversion_char in _GENERAL:
            self._check_general()
        elif conversion_char in _CHARACTER:
            self._check_character()
        elif conversion_char in _INTEGER:
            self._check_integer()
        elif conversion_char in _FLOAT:
            self._check_float()
        elif conversion_char in _TEXT:
            self._check_text()
        else:
            raise UnknownFormatConversionException(conversion_char)

    def _has(self, bit):
        return bool(self.flags & bit)

    def _mismatch(self, bit):
        raise FormatFlagsConversionMismatchException(_flags_string(bit), self.conversion)

    def _bad_flags(self, *bits):
        for bit in bits:
            if self.flags & bit:
                self._mismatch(bit)

    def _check_general(self):
        if self.conversion in 'bh' and self._has(_ALTERNATE):
            self._mismatch(_ALTERNATE)
        if self.width == -1 and self._has(_LEFT_JUSTIFY):
            raise MissingFormatWidthException(str(self))
        self._bad_flags(_PLUS, _LEADING_SPACE, _ZERO_PAD, _GROUP, _PARENTHESES)

    def _check_date_time(self):
        if self.precision != -1:
            raise IllegalFormatPrecisionException(self.precision)
        if self.conversion not in _DATE_TIME:
            raise UnknownFormatConversionException('t' + self.conversion)
        self._bad_flags(_ALTERNATE, _PLUS, _LEADING_SPACE, _ZERO_PAD, _GROUP, _PARENTHESES)
        if self.width == -1 and self._has(_LEFT_JUSTIFY):
            raise MissingFormatWidthException(str(self))

    def _check_character(self):
        if self.precision != -1:
            raise IllegalFormatPrecisionException(self.precision)
        self._bad_flags(_ALTERNATE, _PLUS, _LEADING_SPACE, _ZERO_PAD, _GROUP, _PARENTHESES)
        if self.width == -1 and self._has(_LEFT_JUSTIFY):
            raise MissingFormatWidthException(str(self))

    def _check_integer(self):
        self._check_numeric()
        if self.precision != -1:
            raise IllegalFormatPrecisionException(self.precision)
        if self.conversion == 'd':
            self._bad_flags(_ALTERNATE)
        else:
            self._bad_flags(_GROUP)

    def _check_float(self):
        self._check_numeric()
        if self.conversion == 'a':
            self._bad_flags(_PARENTHESES, _GROUP)
        elif self.conversion == 'e':
            self._bad_flags(_GROUP)
        elif self.conversion == 'g':
            self._bad_flags(_ALTERNATE)

    def _check_numeric(self):
        if self.width != -1 and self.width < 0:
            raise IllegalFormatWidthException(self.width)
        if self.precision != -1 and self.precision < 0:
            raise IllegalFormatPrecisionException(self.precision)
        if self.width == -1 and (self._has(_LEFT_JUSTIFY) or self._has(_ZERO_PAD)):
            raise MissingFormatWidthException(str(self))
        if (self._has(_PLUS) and self._has(_LEADING_SPACE)) or (self._has(_LEFT_JUSTIFY) and self._has(_ZERO_PAD)):
            raise IllegalFormatFlagsException(_flags_string(self.flags))

    def _check_text(self):
        if self.precision != -1:
            raise IllegalFormatPrecisionException(self.precision)
        if self.conversion == '%':
            if self.flags not in (_LEFT_JUSTIFY, 0):
                raise IllegalFormatFlagsException(_flags_string(self.flags))
            if self.width == -1 and self._has(_LEFT_JUSTIFY):
                raise MissingFormatWidthException(str(self))
        else:
            if self.width != -1:
                raise IllegalFormatWidthException(self.width)
            if self.flags != 0:
                raise IllegalFormatFlagsException(_flags_string(self.flags))

    def __str__(self):
        parts = ['%', _flags_string(self.flags & ~_UPPERCASE)]
        if self.index > 0:
            parts.append('%d$' % self.index)
        if self.width != -1:
            parts.append(str(self.width))
        if self.precision != -1:
            parts.append('.%d' % self.precision)
        if self.date_time:
            parts.append('T' if self._has(_UPPERCASE) else 't')
        parts.append(self.conversion.upper() if self._has(_UPPERCASE) else self.conversion)
        return ''.join(parts)

    def _fail(self, argument):
        raise IllegalFormatConversionException(self.conversion, class_of(argument))

    def print(self, formatter, argument, locale):
        if self.date_time:
            self._print_date_time(formatter, argument, locale)
            return
        conversion = self.conversion
        if conversion in 'dox':
            self._print_integer(formatter, argument, locale)
        elif conversion in 'efga':
            self._print_float(formatter, argument, locale)
        elif conversion == 'c':
            self._print_character(formatter, argument, locale)
        elif conversion == 'b':
            if argument is None:
                text = 'false'
            elif isinstance(argument, bool) or isinstance(argument, Boolean):
                text = jcollections.jstr(argument)
            else:
                text = 'true'
            self._print_text(formatter, text, locale)
        elif conversion == 's':
            self._print_string(formatter, argument, locale)
        elif conversion == 'h':
            self._print_text(formatter, 'null' if argument is None else '%x' % (jcollections.jhash(argument) & 0xffffffff), locale)
        elif conversion == 'n':
            formatter._append(System.lineSeparator())
        elif conversion == '%':
            self._print_text(formatter, '%', locale)

    def _justify(self, text):
        if self.width == -1:
            return text
        space = self.width - len(utf16(text))
        if space <= 0:
            return text
        if self._has(_LEFT_JUSTIFY):
            return text + ' ' * space
        return ' ' * space + text

    def _upper(self, text, locale):
        from onegram.emulation.java_lang_core import String
        return String.toUpperCase(text, locale if locale is not None else Locale.getDefault(Locale.Category.FORMAT))

    def _print_text(self, formatter, text, locale):
        units = utf16(text)
        if self.precision != -1 and self.precision < len(units):
            text = compose(units[:self.precision])
        if self._has(_UPPERCASE):
            text = self._upper(text, locale)
        formatter._append(self._justify(text))

    def _print_string(self, formatter, argument, locale):
        if isinstance(argument, Formattable):
            target = formatter
            if formatter.locale() is not locale:
                target = Formatter(formatter.out(), locale)
            argument.formatTo(target, self.flags, self.width, self.precision)
            return
        if self._has(_ALTERNATE):
            self._mismatch(_ALTERNATE)
        self._print_text(formatter, 'null' if argument is None else jcollections.jstr(argument), locale)

    def _print_character(self, formatter, argument, locale):
        if argument is None:
            self._print_text(formatter, 'null', locale)
            return
        if isinstance(argument, str) and len(utf16(argument)) == 1:
            text = argument
        else:
            bits = _integer_bits(argument)
            if bits is None or bits == 64:
                self._fail(argument)
            code = int(argument)
            if not 0 <= code <= 0x10ffff:
                raise IllegalFormatCodePointException(code)
            text = chr(code)
        self._print_text(formatter, text, locale)

    def _leading_sign(self, builder, negative):
        if not negative:
            if self._has(_PLUS):
                builder.append('+')
            elif self._has(_LEADING_SPACE):
                builder.append(' ')
        else:
            builder.append('(' if self._has(_PARENTHESES) else '-')

    def _trailing_sign(self, builder, negative):
        if negative and self._has(_PARENTHESES):
            builder.append(')')

    def _adjust_width(self, width, negative):
        if width != -1 and negative and self._has(_PARENTHESES):
            return width - 1
        return width

    def _magnitude(self, formatter, builder, value, flags, width, locale):
        begin = len(''.join(builder))
        zero = formatter.zero_for(locale)
        grouping = None
        size = -1
        decimal_mark = None
        dot = value.find('.')
        if dot == -1:
            dot = len(value)
        else:
            if locale is None or locale.equals(Locale.US):
                decimal_mark = '.'
            else:
                from onegram.emulation.java_text_symbols import DecimalFormatSymbols
                decimal_mark = DecimalFormatSymbols.getInstance(locale).getDecimalSeparator()
        if flags & _GROUP:
            if locale is None or locale.equals(Locale.US):
                grouping = ','
                size = 3
            else:
                from onegram.emulation.java_text_number import NumberFormat
                from onegram.emulation.java_text_symbols import DecimalFormatSymbols
                grouping = DecimalFormatSymbols.getInstance(locale).getGroupingSeparator()
                integer_format = NumberFormat.getIntegerInstance(locale)
                size = integer_format.getGroupingSize()
                if not integer_format.isGroupingUsed() or size == 0:
                    grouping = None
        out = []
        base = ord(zero)
        for index, character in enumerate(value):
            if index == dot:
                out.append(decimal_mark)
                grouping = None
                continue
            out.append(chr(ord(character) - 48 + base))
            if grouping is not None and index != dot - 1 and (dot - index) % size == 1:
                out.append(grouping)
        builder.extend(out)
        if width != -1 and flags & _ZERO_PAD:
            current = len(utf16(''.join(builder)))
            if current < width:
                text = ''.join(builder)
                builder[:] = [text[:begin] + zero * (width - current) + text[begin:]]
        return builder

    def _print_integer(self, formatter, argument, locale):
        if argument is None:
            self._print_text(formatter, 'null', locale)
            return
        if isinstance(argument, java_math.BigInteger):
            self._print_big_integer(formatter, argument._value, locale)
            return
        bits = _integer_bits(argument)
        if bits is None:
            self._fail(argument)
        value = int(argument)
        if bits < 64 and value < 0 and self.conversion in 'ox':
            value += 1 << bits
        self._print_long(formatter, value, locale)

    def _print_long(self, formatter, value, locale):
        builder = []
        if self.conversion == 'd':
            negative = value < 0
            self._leading_sign(builder, negative)
            self._magnitude(formatter, builder, str(abs(value)), self.flags, self._adjust_width(self.width, negative), locale)
            self._trailing_sign(builder, negative)
        else:
            self._bad_flags(_PARENTHESES, _LEADING_SPACE, _PLUS)
            unsigned = value & 0xffffffffffffffff
            if self.conversion == 'o':
                text = '%o' % unsigned
                length = len(text) + 1 if self._has(_ALTERNATE) else len(text)
                if self._has(_ALTERNATE):
                    builder.append('0')
            else:
                text = '%x' % unsigned
                length = len(text) + 2 if self._has(_ALTERNATE) else len(text)
                if self._has(_ALTERNATE):
                    builder.append('0X' if self._has(_UPPERCASE) else '0x')
                if self._has(_UPPERCASE):
                    text = text.upper()
            if self._has(_ZERO_PAD):
                builder.append('0' * max(0, self.width - length))
            builder.append(text)
        formatter._append(self._justify(''.join(builder)))

    def _print_big_integer(self, formatter, value, locale):
        builder = []
        negative = value < 0
        magnitude = abs(value)
        self._leading_sign(builder, negative)
        if self.conversion == 'd':
            self._magnitude(formatter, builder, str(magnitude), self.flags, self._adjust_width(self.width, negative), locale)
        else:
            text = '%o' % magnitude if self.conversion == 'o' else '%x' % magnitude
            length = len(text) + len(''.join(builder))
            if negative and self._has(_PARENTHESES):
                length += 1
            if self._has(_ALTERNATE):
                if self.conversion == 'o':
                    length += 1
                    builder.append('0')
                else:
                    length += 2
                    builder.append('0X' if self._has(_UPPERCASE) else '0x')
            if self._has(_ZERO_PAD):
                builder.append('0' * max(0, self.width - length))
            if self._has(_UPPERCASE):
                text = text.upper()
            builder.append(text)
        self._trailing_sign(builder, negative)
        formatter._append(self._justify(''.join(builder)))

    def _print_float(self, formatter, argument, locale):
        if argument is None:
            self._print_text(formatter, 'null', locale)
            return
        if isinstance(argument, java_math.BigDecimal):
            self._print_big_decimal(formatter, argument, locale)
            return
        if not isinstance(argument, float):
            self._fail(argument)
        self._print_double(formatter, float(argument), locale)

    def _exponent_separator(self, locale):
        from onegram.emulation.java_text_symbols import DecimalFormatSymbols
        chosen = locale if locale is not None else Locale.getDefault()
        separator = DecimalFormatSymbols.getInstance(chosen).getExponentSeparator()
        return self._upper(separator, chosen) if self._has(_UPPERCASE) else separator.lower()

    def _print_double(self, formatter, value, locale):
        builder = []
        negative = value < 0.0 or (value == 0.0 and math.copysign(1.0, value) < 0)
        if value != value:
            builder.append('NAN' if self._has(_UPPERCASE) else 'NaN')
        else:
            magnitude = abs(value)
            self._leading_sign(builder, negative)
            if math.isinf(magnitude):
                builder.append('INFINITY' if self._has(_UPPERCASE) else 'Infinity')
            else:
                self._print_magnitude(formatter, builder, magnitude, locale, negative)
            self._trailing_sign(builder, negative)
        formatter._append(self._justify(''.join(builder)))

    def _print_magnitude(self, formatter, builder, value, locale, negative):
        conversion = self.conversion
        if conversion == 'e':
            precision = 6 if self.precision == -1 else self.precision
            digits, exponent = _shortest(value)
            exponent = _apply_precision(exponent, digits, precision + 1)
            mantissa, exponent_text = _fill_scientific(precision, digits, exponent)
            mantissa = _add_zeros(mantissa, precision)
            if self._has(_ALTERNATE) and precision == 0:
                mantissa += '.'
            if value == 0.0:
                exponent_text = '+00'
            width = self.width
            if width != -1:
                width = self._adjust_width(width - len(exponent_text) - 1, negative)
            self._magnitude(formatter, builder, mantissa, self.flags, width, locale)
            builder.append(self._exponent_separator(locale))
            builder.append(exponent_text[0])
            self._magnitude(formatter, builder, exponent_text[1:], self.flags & ~_GROUP, -1, locale)
        elif conversion == 'f':
            precision = 6 if self.precision == -1 else self.precision
            digits, exponent = _shortest(value)
            exponent = _apply_precision(exponent, digits, exponent + precision)
            mantissa = _add_zeros(_fill_decimal(precision, digits, exponent), precision)
            if self._has(_ALTERNATE) and precision == 0:
                mantissa += '.'
            width = self.width
            if width != -1:
                width = self._adjust_width(width, negative)
            self._magnitude(formatter, builder, mantissa, self.flags, width, locale)
        elif conversion == 'g':
            precision = self.precision
            if precision == -1:
                precision = 6
            elif precision == 0:
                precision = 1
            exponent_text = None
            if value == 0.0:
                mantissa = '0'
                rounded = 0
            else:
                digits, exponent = _shortest(value)
                exponent = _apply_precision(exponent, digits, precision)
                rounded = exponent - 1
                if rounded < -4 or rounded >= precision:
                    mantissa, exponent_text = _fill_scientific(precision - 1, digits, exponent)
                else:
                    mantissa = _fill_decimal(precision - exponent, digits, exponent)
            if exponent_text is not None:
                precision -= 1
            else:
                precision -= rounded + 1
            mantissa = _add_zeros(mantissa, precision)
            if self._has(_ALTERNATE) and precision == 0:
                mantissa += '.'
            width = self.width
            if width != -1:
                width = self._adjust_width(width - len(exponent_text) - 1 if exponent_text is not None else width, negative)
            self._magnitude(formatter, builder, mantissa, self.flags, width, locale)
            if exponent_text is not None:
                builder.append('E' if self._has(_UPPERCASE) else 'e')
                builder.append(exponent_text[0])
                self._magnitude(formatter, builder, exponent_text[1:], self.flags & ~_GROUP, -1, locale)
        else:
            precision = self.precision
            if precision == -1:
                precision = 0
            elif precision == 0:
                precision = 1
            text = _hex_double(value, precision)
            upper = self._has(_UPPERCASE)
            builder.append('0X' if upper else '0x')
            if self._has(_ZERO_PAD):
                builder.append('0' * max(0, self.width - len(text) - 2))
            index = text.find('p')
            head = text[:index].upper() if upper else text[:index]
            if precision != 0:
                head = _add_zeros(head, precision)
            builder.append(head)
            builder.append('P' if upper else 'p')
            builder.append(text[index + 1:])

    def _print_big_decimal(self, formatter, value, locale):
        if self.conversion == 'a':
            self._fail(value)
        builder = []
        negative = value._unscaled < 0
        self._leading_sign(builder, negative)
        self._decimal_magnitude(formatter, builder, abs(value._unscaled), value._scale, locale, self.conversion, self.precision, negative)
        self._trailing_sign(builder, negative)
        formatter._append(self._justify(''.join(builder)))

    def _decimal_magnitude(self, formatter, builder, unscaled, scale, locale, conversion, precision, negative):
        if conversion == 'e':
            precision = 6 if precision == -1 else precision
            original = len(str(unscaled))
            zeros = 0
            if precision > original - 1:
                computed = original
                zeros = precision - (original - 1)
            else:
                computed = precision + 1
            unscaled, scale = _round_precision(unscaled, scale, computed)
            mantissa, exponent_text, has_dot = _layout(unscaled, scale, True)
            if (original == 1 or not has_dot) and (zeros > 0 or self._has(_ALTERNATE)):
                mantissa += '.'
            mantissa += '0' * zeros
            width = self.width
            if width != -1:
                width = self._adjust_width(width - len(exponent_text) - 1, negative)
            self._magnitude(formatter, builder, mantissa, self.flags, width, locale)
            builder.append('E' if self._has(_UPPERCASE) else 'e')
            builder.append(exponent_text[0])
            self._magnitude(formatter, builder, exponent_text[1:], self.flags & ~_GROUP, -1, locale)
        elif conversion == 'f':
            precision = 6 if precision == -1 else precision
            if scale > precision:
                digits = len(str(unscaled))
                if digits <= scale:
                    unscaled = java_math._divide_rounded(unscaled, 10 ** (scale - precision), 'HALF_UP')
                    scale = precision
                else:
                    unscaled, scale = _round_precision(unscaled, scale, digits - (scale - precision))
            mantissa, _exponent, _has_dot = _layout(unscaled, scale, False)
            layout_scale = max(scale, 0)
            zeros = precision - layout_scale if layout_scale < precision else 0
            if layout_scale == 0 and (self._has(_ALTERNATE) or zeros > 0):
                mantissa += '.'
            mantissa += '0' * zeros
            self._magnitude(formatter, builder, mantissa, self.flags, self._adjust_width(self.width, negative), locale)
        else:
            if precision == -1:
                precision = 6
            elif precision == 0:
                precision = 1
            value = decimal.Decimal(unscaled).scaleb(-scale)
            if unscaled == 0 or (decimal.Decimal('0.0001') <= value < decimal.Decimal(10) ** precision):
                exponent = -scale + (len(str(unscaled)) - 1)
                self._decimal_magnitude(formatter, builder, unscaled, scale, locale, 'f', precision - exponent - 1, negative)
            else:
                self._decimal_magnitude(formatter, builder, unscaled, scale, locale, 'e', precision - 1, negative)

    def _print_date_time(self, formatter, argument, locale):
        from onegram.emulation.java_gregorian import Calendar
        from onegram.emulation.java_util import Date
        if argument is None:
            self._print_text(formatter, 'null', locale)
            return
        if isinstance(argument, int) and not isinstance(argument, bool) and type(argument) not in (Integer, Short, Byte):
            calendar = Calendar.getInstance(Locale.US if locale is None else locale)
            calendar.setTimeInMillis(int(argument))
        elif isinstance(argument, Date):
            calendar = Calendar.getInstance(Locale.US if locale is None else locale)
            calendar.setTime(argument)
        elif isinstance(argument, Calendar):
            calendar = argument.clone()
            calendar.setLenient(True)
        else:
            self._fail(argument)
        builder = []
        self._date_field(formatter, builder, calendar, self.conversion, locale)
        text = ''.join(builder)
        if self._has(_UPPERCASE):
            text = self._upper(text, locale)
        formatter._append(self._justify(text))

    def _number_field(self, formatter, builder, value, flags, width, locale):
        builder.extend(self._magnitude(formatter, [], str(value), flags, width, locale))

    def _date_field(self, formatter, builder, calendar, conversion, locale):
        from onegram.emulation.java_gregorian import Calendar
        from onegram.emulation.java_text_symbols import DateFormatSymbols
        part = []
        if conversion in 'HIkl':
            hour = calendar.get(Calendar.HOUR_OF_DAY)
            if conversion in 'Il':
                hour = 12 if hour in (0, 12) else hour % 12
            self._number_field(formatter, part, hour, _ZERO_PAD if conversion in 'HI' else 0, 2, locale)
        elif conversion == 'M':
            self._number_field(formatter, part, calendar.get(Calendar.MINUTE), _ZERO_PAD, 2, locale)
        elif conversion == 'N':
            self._number_field(formatter, part, calendar.get(Calendar.MILLISECOND) * 1000000, _ZERO_PAD, 9, locale)
        elif conversion == 'L':
            self._number_field(formatter, part, calendar.get(Calendar.MILLISECOND), _ZERO_PAD, 3, locale)
        elif conversion == 'Q':
            self._number_field(formatter, part, calendar.getTimeInMillis(), 0, self.width, locale)
        elif conversion == 'p':
            names = ('AM', 'PM')
            if locale is not None and locale is not Locale.US:
                names = DateFormatSymbols.getInstance(locale).getAmPmStrings()
            from onegram.emulation.java_lang_core import String
            part.append(String.toLowerCase(names[calendar.get(Calendar.AM_PM)], locale if locale is not None else Locale.US))
        elif conversion == 's':
            self._number_field(formatter, part, calendar.getTimeInMillis() // 1000 if calendar.getTimeInMillis() >= 0 else -(-calendar.getTimeInMillis() // 1000),
                               0, self.width, locale)
        elif conversion == 'S':
            self._number_field(formatter, part, calendar.get(Calendar.SECOND), _ZERO_PAD, 2, locale)
        elif conversion == 'z':
            offset = calendar.get(Calendar.ZONE_OFFSET) + calendar.get(Calendar.DST_OFFSET)
            negative = offset < 0
            part.append('-' if negative else '+')
            minutes = abs(offset) // 60000
            self._number_field(formatter, part, (minutes // 60) * 100 + minutes % 60, _ZERO_PAD, 4, locale)
        elif conversion == 'Z':
            zone = calendar.getTimeZone()
            part.append(zone.getDisplayName(calendar.get(Calendar.DST_OFFSET) != 0, 0, Locale.US if locale is None else locale))
        elif conversion in 'aA':
            symbols = DateFormatSymbols.getInstance(Locale.US if locale is None else locale)
            day = calendar.get(Calendar.DAY_OF_WEEK)
            part.append(symbols.getWeekdays()[day] if conversion == 'A' else symbols.getShortWeekdays()[day])
        elif conversion in 'bhB':
            symbols = DateFormatSymbols.getInstance(Locale.US if locale is None else locale)
            month = calendar.get(Calendar.MONTH)
            part.append(symbols.getMonths()[month] if conversion == 'B' else symbols.getShortMonths()[month])
        elif conversion in 'CyY':
            year = calendar.get(Calendar.YEAR)
            size = 2
            if conversion == 'C':
                year //= 100
            elif conversion == 'y':
                year %= 100
            else:
                size = 4
            self._number_field(formatter, part, year, _ZERO_PAD, size, locale)
        elif conversion in 'de':
            self._number_field(formatter, part, calendar.get(Calendar.DATE), _ZERO_PAD if conversion == 'd' else 0, 2, locale)
        elif conversion == 'j':
            self._number_field(formatter, part, calendar.get(Calendar.DAY_OF_YEAR), _ZERO_PAD, 3, locale)
        elif conversion == 'm':
            self._number_field(formatter, part, calendar.get(Calendar.MONTH) + 1, _ZERO_PAD, 2, locale)
        elif conversion in 'TR':
            self._date_field(formatter, part, calendar, 'H', locale)
            part.append(':')
            self._date_field(formatter, part, calendar, 'M', locale)
            if conversion == 'T':
                part.append(':')
                self._date_field(formatter, part, calendar, 'S', locale)
        elif conversion == 'r':
            for field, separator in (('I', ':'), ('M', ':'), ('S', ' ')):
                self._date_field(formatter, part, calendar, field, locale)
                part.append(separator)
            marker = []
            self._date_field(formatter, marker, calendar, 'p', locale)
            part.append(self._upper(''.join(marker), locale))
        elif conversion == 'c':
            for field in ('a', 'b', 'd', 'T', 'Z'):
                self._date_field(formatter, part, calendar, field, locale)
                part.append(' ')
            self._date_field(formatter, part, calendar, 'Y', locale)
        elif conversion == 'D':
            self._date_field(formatter, part, calendar, 'm', locale)
            part.append('/')
            self._date_field(formatter, part, calendar, 'd', locale)
            part.append('/')
            self._date_field(formatter, part, calendar, 'y', locale)
        elif conversion == 'F':
            self._date_field(formatter, part, calendar, 'Y', locale)
            part.append('-')
            self._date_field(formatter, part, calendar, 'm', locale)
            part.append('-')
            self._date_field(formatter, part, calendar, 'd', locale)
        builder.append(''.join(part))


def _round_precision(unscaled, scale, precision):
    digits = len(str(abs(unscaled)))
    if precision <= 0 or digits <= precision:
        return unscaled, scale
    drop = digits - precision
    rounded = java_math._divide_rounded(unscaled, 10 ** drop, 'HALF_UP')
    scale -= drop
    if len(str(abs(rounded))) > precision:
        rounded = java_math._divide_rounded(rounded, 10, 'HALF_UP')
        scale -= 1
    return rounded, scale


def _layout(unscaled, scale, scientific):
    coefficient = str(unscaled)
    if scale == 0:
        if len(coefficient) > 1:
            if scientific:
                exponent = len(coefficient) - 1
                return coefficient[0] + '.' + coefficient[1:], '+' + ('%02d' % exponent if exponent < 10 else str(exponent)), True
            return coefficient, None, False
        return coefficient, '+00' if scientific else None, False
    adjusted = -scale + (len(coefficient) - 1)
    if not scientific:
        pad = scale - len(coefficient)
        if pad >= 0:
            return '0.' + '0' * pad + coefficient, None, True
        if -pad < len(coefficient):
            return coefficient[:-pad] + '.' + coefficient[-pad:], None, True
        return coefficient + '0' * (-scale), None, False
    mantissa = coefficient[0] + ('.' + coefficient[1:] if len(coefficient) > 1 else '')
    if adjusted != 0:
        exponent = ('-' if adjusted < 0 else '+') + ('0' if abs(adjusted) < 10 else '') + str(abs(adjusted))
    else:
        exponent = '+00'
    return mantissa, exponent, len(coefficient) > 1


def _parse(text):
    result = []
    index = 0
    length = len(text)
    while index < length:
        following = text.find('%', index)
        if text[index] != '%':
            end = length if following == -1 else following
            result.append(_FixedString(text[index:end]))
            index = end
            continue
        parser = _SpecifierParser(text, index + 1)
        result.append(parser.specifier)
        index = parser.cursor
    return result


class _SpecifierParser(object):
    def __init__(self, text, start):
        self.text = text
        self.cursor = start
        index = flags = width = precision = date_time = None
        if self._next_is_int():
            number = self._next_int()
            if self._peek() == '$':
                index = number
                self._advance()
            elif number[0] == '0':
                self.cursor -= len(number)
            else:
                width = number
        flags = ''
        while width is None and self._peek() in _PARSER_FLAGS:
            flags += self._advance()
        if width is None and self._next_is_int():
            width = self._next_int()
        if self._peek() == '.':
            self._advance()
            if not self._next_is_int():
                raise IllegalFormatPrecisionException(self._peek())
            precision = self._next_int()
        if self._peek() in 'tT':
            date_time = self._advance()
        conversion = self._advance()
        self.specifier = _Specifier(index, flags, width, precision, date_time, conversion)

    def _end(self):
        return self.cursor == len(self.text)

    def _peek(self):
        if self._end():
            raise UnknownFormatConversionException('End of String')
        return self.text[self.cursor]

    def _advance(self):
        if self._end():
            raise UnknownFormatConversionException('End of String')
        character = self.text[self.cursor]
        self.cursor += 1
        return character

    def _next_is_int(self):
        return not self._end() and self.text[self.cursor].isdigit()

    def _next_int(self):
        start = self.cursor
        while self._next_is_int():
            self._advance()
        return self.text[start:self.cursor]


def _writer(stream, charset):
    if charset is None:
        return java_io.BufferedWriter(java_io.OutputStreamWriter(stream))
    return java_io.BufferedWriter(java_io.OutputStreamWriter(stream, charset))


def _zero(locale):
    if locale is not None and not locale.equals(Locale.US):
        from onegram.emulation.java_text_symbols import DecimalFormatSymbols
        return DecimalFormatSymbols.getInstance(locale).getZeroDigit()
    return '0'


def _object_arguments(values):
    if len(values) == 1:
        java = getattr(type(values[0]), '__javaclass__', None)
        if java is not None and java.isArray() and not java.getComponentType().isPrimitive():
            return list(values[0])
        if values[0] is None:
            return None
    return list(values)


@java_class('java.util.Formatter$BigDecimalLayoutForm')
class BigDecimalLayoutForm(Enum):
    pass


define_enum(BigDecimalLayoutForm, ('SCIENTIFIC', 'DECIMAL_FLOAT'))


@java_class('java.util.Formatter')
class Formatter(java_io.Closeable, java_io.Flushable):
    BigDecimalLayoutForm = BigDecimalLayoutForm

    def __init__(self, *arguments):
        self._last_exception = None
        self._closed = False
        locale = Locale.getDefault(Locale.Category.FORMAT)
        first = arguments[0] if arguments else None
        if not arguments:
            target = StringBuilder()
        elif isinstance(first, Locale):
            target = StringBuilder()
            locale = first
        elif isinstance(first, (str, java_io.File)):
            charset = arguments[1] if len(arguments) > 1 else None
            if len(arguments) > 2:
                locale = arguments[2]
            target = _writer(java_io.FileOutputStream(first), charset)
        elif isinstance(first, java_io.PrintStream):
            target = first
        elif isinstance(first, java_io.OutputStream):
            charset = arguments[1] if len(arguments) > 1 else None
            if len(arguments) > 2:
                locale = arguments[2]
            target = _writer(first, charset)
        else:
            target = first if first is not None else StringBuilder()
            if len(arguments) > 1:
                locale = arguments[1]
        self._out = target
        self._locale = locale
        self._zero = _zero(locale)

    def zero_for(self, locale):
        if locale is not None and not locale.equals(self._locale):
            from onegram.emulation.java_text_symbols import DecimalFormatSymbols
            return DecimalFormatSymbols.getInstance(locale).getZeroDigit()
        return self._zero

    def _ensure_open(self):
        if self._closed:
            raise FormatterClosedException()

    def _append(self, text):
        try:
            self._out.append(text)
        except java_io.IOException as error:
            self._last_exception = error

    def locale(self):
        self._ensure_open()
        return self._locale

    def out(self):
        self._ensure_open()
        return self._out

    def toString(self):
        self._ensure_open()
        return jcollections.jstr(self._out)

    def flush(self):
        self._ensure_open()
        if isinstance(self._out, java_io.Flushable):
            try:
                self._out.flush()
            except java_io.IOException as error:
                self._last_exception = error

    def close(self):
        if self._closed:
            return
        try:
            if isinstance(self._out, java_io.Closeable):
                self._out.close()
        except java_io.IOException as error:
            self._last_exception = error
        finally:
            self._closed = True

    def ioException(self):
        return self._last_exception

    def format(self, *arguments):
        if arguments and (isinstance(arguments[0], Locale) or (arguments[0] is None and len(arguments) > 1 and isinstance(arguments[1], str))):
            locale = arguments[0]
            pattern = arguments[1]
            values = _object_arguments(arguments[2:])
        else:
            locale = self._locale
            pattern = arguments[0]
            values = _object_arguments(arguments[1:])
        self._ensure_open()
        if pattern is None:
            raise _exc('java.lang.NullPointerException')
        last = -1
        ordinary = -1
        for specifier in _parse(pattern):
            index = specifier.index
            if index == -2:
                specifier.print(self, None, locale)
            elif index == -1:
                if last < 0 or (values is not None and last > len(values) - 1):
                    raise MissingFormatArgumentException(str(specifier))
                specifier.print(self, None if values is None else values[last], locale)
            elif index == 0:
                ordinary += 1
                last = ordinary
                if values is not None and ordinary > len(values) - 1:
                    raise MissingFormatArgumentException(str(specifier))
                specifier.print(self, None if values is None else values[ordinary], locale)
            else:
                last = index - 1
                if values is not None and last > len(values) - 1:
                    raise MissingFormatArgumentException(str(specifier))
                specifier.print(self, None if values is None else values[last], locale)
        return self


def format_text(*arguments):
    if len(arguments) >= 2 and isinstance(arguments[1], str) and (arguments[0] is None or isinstance(arguments[0], Locale)):
        return Formatter(StringBuilder(), arguments[0]).format(*arguments).toString()
    return Formatter().format(*arguments).toString()
