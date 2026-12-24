import decimal
import math
import threading
import unicodedata

from onegram import jcollections, jvm
from onegram.emulation import java_locale, java_math, native_icu_data
from onegram.emulation.java_lang import IllegalArgumentException
from onegram.emulation.java_lang_core import Float32, Number, StringBuffer, utf16
from onegram.emulation.java_locale import Currency, Locale
from onegram.emulation.java_text_format import AttributedString, Field, FieldPosition, Format, ParseException, ParsePosition
from onegram.emulation.java_text_symbols import DecimalFormatSymbols, strip_markers
from onegram.jvm import java_class

INTEGER_FIELD = 0
FRACTION_FIELD = 1
_NUMBER_STYLE = 0
_CURRENCY_STYLE = 1
_PERCENT_STYLE = 2
_INTEGER_STYLE = 4
_DOUBLE_INTEGER_DIGITS = 309
_DOUBLE_FRACTION_DIGITS = 340
_MAX_SCIENTIFIC_INTEGER_DIGITS = 8
_MAX_LONG_DIGITS = 19
_PARSE_MAX_DIGITS = 1000
_LONG_MIN = -(1 << 63)
_LONG_MAX = (1 << 63) - 1
_EPSILON = 0.00000000001
_INCREMENT_EPSILON = 0.000000001
_ROUND_UP, _ROUND_DOWN, _ROUND_CEILING, _ROUND_FLOOR, _ROUND_HALF_UP, _ROUND_HALF_DOWN, _ROUND_HALF_EVEN, _ROUND_UNNECESSARY = range(8)
_PAD_BEFORE_PREFIX, _PAD_AFTER_PREFIX, _PAD_BEFORE_SUFFIX, _PAD_AFTER_SUFFIX = range(4)
_SIGN_NONE, _SIGN_SYMBOL, _SIGN_ISO, _SIGN_PLURAL = range(4)
_QUOTE = "'"
_CURRENCY_SIGN = '\u00a4'
_PATTERN_PER_MILLE = '\u2030'
_BIDI_MARKS = frozenset('\u200e\u200f\u061c')
_PATTERN_WHITE_SPACE = frozenset('\t\n\x0b\x0c\r \x85\u200e\u200f\u2028\u2029')
_MINUS_SIGNS = frozenset('-\u207b\u208b\u2212\u2796\ufe63\uff0d')
_PLUS_SIGNS = frozenset('+\u207a\u208a\u2795\ufb29\ufe62\uff0b')
_DOT_EQUIVALENTS = frozenset('.\u2024\u3002\ufe12\ufe52\uff0e\uff61')
_COMMA_EQUIVALENTS = frozenset(',\u060c\u066b\u3001\ufe10\ufe11\ufe50\ufe51\uff0c\uff64')
_DEFAULT_GROUPING = frozenset(" ',.\xa0\u066c" + ''.join(chr(code) for code in range(0x2002, 0x200b)) + '\u2018\u2019\u202f\u205f\u3000\u3001\u3002'
                              '\ufe10\ufe11\ufe12\ufe50\ufe51\ufe52\uff0c\uff0e\uff61\uff64')
_UNICODE_WHITE_SPACE = frozenset('\t\n\x0b\x0c\r \x85\xa0\u1680' + ''.join(chr(code) for code in range(0x2000, 0x200b)) + '\u2028\u2029\u202f\u205f\u3000')
_cache_lock = threading.Lock()
_patterns = {}


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _decimal_context():
    return decimal.Context(prec=2000, Emin=-999999999, Emax=999999999)


def _java_decimal(value):
    return decimal.Decimal(value._unscaled).scaleb(-value._scale, _decimal_context())


def _from_decimal(value):
    sign, digits, exponent = value.as_tuple()
    unscaled = int(''.join(str(digit) for digit in digits) or '0')
    if sign:
        unscaled = -unscaled
    if exponent > 0:
        unscaled *= 10 ** exponent
        exponent = 0
    return java_math.BigDecimal._of(unscaled, -exponent)


@java_class('java.text.NumberFormat$Field')
class NumberFormatField(Field):
    def readResolve(self):
        for name in ('INTEGER', 'FRACTION', 'EXPONENT', 'DECIMAL_SEPARATOR', 'SIGN', 'GROUPING_SEPARATOR', 'EXPONENT_SYMBOL', 'PERCENT', 'PERMILLE', 'CURRENCY',
                     'EXPONENT_SIGN'):
            constant = getattr(NumberFormatField, name)
            if constant.getName() == self.getName():
                return constant
        raise _exc('java.io.InvalidObjectException', 'unknown attribute name')


NumberFormatField.INTEGER = NumberFormatField('integer')
NumberFormatField.FRACTION = NumberFormatField('fraction')
NumberFormatField.EXPONENT = NumberFormatField('exponent')
NumberFormatField.DECIMAL_SEPARATOR = NumberFormatField('decimal separator')
NumberFormatField.SIGN = NumberFormatField('sign')
NumberFormatField.GROUPING_SEPARATOR = NumberFormatField('grouping separator')
NumberFormatField.EXPONENT_SYMBOL = NumberFormatField('exponent symbol')
NumberFormatField.PERCENT = NumberFormatField('percent')
NumberFormatField.PERMILLE = NumberFormatField('per mille')
NumberFormatField.CURRENCY = NumberFormatField('currency')
NumberFormatField.EXPONENT_SIGN = NumberFormatField('exponent sign')
_F = NumberFormatField


def _is_integral_number(value):
    from onegram.emulation.java_util_concurrent_atomic import AtomicInteger, AtomicLong
    return isinstance(value, (AtomicInteger, AtomicLong))


def _long_like(value):
    if isinstance(value, bool):
        return False
    if isinstance(value, int):
        return _LONG_MIN <= value <= _LONG_MAX
    if isinstance(value, java_math.BigInteger):
        return _LONG_MIN <= value._value <= _LONG_MAX
    return _is_integral_number(value)


def _long_value(value):
    if isinstance(value, int):
        return value
    if isinstance(value, java_math.BigInteger):
        return value._value
    return int(value.longValue())


def _locale_patterns(locale):
    key = java_locale.icu_identifier(locale)
    with _cache_lock:
        found = _patterns.get(key)
    if found is None:
        found = {_NUMBER_STYLE: native_icu_data.number_pattern(key, native_icu_data.UNUM_DECIMAL),
                 _CURRENCY_STYLE: native_icu_data.number_pattern(key, native_icu_data.UNUM_CURRENCY),
                 _PERCENT_STYLE: native_icu_data.number_pattern(key, native_icu_data.UNUM_PERCENT)}
        with _cache_lock:
            _patterns[key] = found
    return found


def number_pattern(locale):
    return _locale_patterns(locale)[_NUMBER_STYLE]


@java_class('java.text.NumberFormat')
class NumberFormat(Format):
    INTEGER_FIELD = INTEGER_FIELD
    FRACTION_FIELD = FRACTION_FIELD
    Field = NumberFormatField

    def __init__(self):
        self.groupingUsed = True
        self.maximumIntegerDigits = 40
        self.minimumIntegerDigits = 1
        self.maximumFractionDigits = 3
        self.minimumFractionDigits = 0
        self.parseIntegerOnly = False

    def format(self, *arguments):
        if len(arguments) == 1:
            value = arguments[0]
            if isinstance(value, (int, float)) and not isinstance(value, bool):
                return self.format(value, StringBuffer(), FieldPosition(0)).toString()
            return Format.format(self, value)
        value, buffer, position = arguments
        if isinstance(value, float):
            return self.format_double(float(value), buffer, position)
        if isinstance(value, int) and not isinstance(value, bool):
            if _LONG_MIN <= value <= _LONG_MAX:
                return self.format_long(value, buffer, position)
            return self.format_double(float(value), buffer, position)
        return self.format_object(value, buffer, position)

    def format_object(self, value, buffer, position):
        if _long_like(value):
            return self.format_long(_long_value(value), buffer, position)
        if isinstance(value, Number):
            return self.format_double(float(value.doubleValue()), buffer, position)
        raise IllegalArgumentException('Cannot format given Object as a Number')

    def format_double(self, value, buffer, position):
        raise _exc('java.lang.AbstractMethodError', 'java.text.NumberFormat.format(double, StringBuffer, FieldPosition)')

    def format_long(self, value, buffer, position):
        raise _exc('java.lang.AbstractMethodError', 'java.text.NumberFormat.format(long, StringBuffer, FieldPosition)')

    def parse(self, source, *position):
        if position:
            raise _exc('java.lang.AbstractMethodError', 'java.text.NumberFormat.parse(String, ParsePosition)')
        cursor = ParsePosition(0)
        result = self.parse(source, cursor)
        if cursor.index == 0:
            raise ParseException('Unparseable number: "%s"' % source, cursor.errorIndex)
        return result

    def parseObject(self, source, *position):
        if not position:
            return Format.parseObject(self, source)
        return self.parse(source, position[0])

    def isParseIntegerOnly(self):
        return self.parseIntegerOnly

    def setParseIntegerOnly(self, value):
        self.parseIntegerOnly = bool(value)

    @staticmethod
    def getInstance(*locale):
        return _instance(locale[0] if locale else Locale.getDefault(Locale.Category.FORMAT), _NUMBER_STYLE)

    @staticmethod
    def getNumberInstance(*locale):
        return _instance(locale[0] if locale else Locale.getDefault(Locale.Category.FORMAT), _NUMBER_STYLE)

    @staticmethod
    def getIntegerInstance(*locale):
        return _instance(locale[0] if locale else Locale.getDefault(Locale.Category.FORMAT), _INTEGER_STYLE)

    @staticmethod
    def getCurrencyInstance(*locale):
        return _instance(locale[0] if locale else Locale.getDefault(Locale.Category.FORMAT), _CURRENCY_STYLE)

    @staticmethod
    def getPercentInstance(*locale):
        return _instance(locale[0] if locale else Locale.getDefault(Locale.Category.FORMAT), _PERCENT_STYLE)

    @staticmethod
    def getAvailableLocales():
        return Locale.getAvailableLocales()

    def hashCode(self):
        return jcollections._int32(self.maximumIntegerDigits * 37 + self.maximumFractionDigits)

    def equals(self, other):
        if other is None:
            return False
        if self is other:
            return True
        if type(self) is not type(other):
            return False
        return (self.maximumIntegerDigits == other.maximumIntegerDigits and self.minimumIntegerDigits == other.minimumIntegerDigits
                and self.maximumFractionDigits == other.maximumFractionDigits and self.minimumFractionDigits == other.minimumFractionDigits
                and self.groupingUsed == other.groupingUsed and self.parseIntegerOnly == other.parseIntegerOnly)

    def isGroupingUsed(self):
        return self.groupingUsed

    def setGroupingUsed(self, value):
        self.groupingUsed = bool(value)

    def getMaximumIntegerDigits(self):
        return self.maximumIntegerDigits

    def setMaximumIntegerDigits(self, value):
        self.maximumIntegerDigits = max(0, int(value))
        if self.minimumIntegerDigits > self.maximumIntegerDigits:
            self.minimumIntegerDigits = self.maximumIntegerDigits

    def getMinimumIntegerDigits(self):
        return self.minimumIntegerDigits

    def setMinimumIntegerDigits(self, value):
        self.minimumIntegerDigits = max(0, int(value))
        if self.minimumIntegerDigits > self.maximumIntegerDigits:
            self.maximumIntegerDigits = self.minimumIntegerDigits

    def getMaximumFractionDigits(self):
        return self.maximumFractionDigits

    def setMaximumFractionDigits(self, value):
        self.maximumFractionDigits = max(0, int(value))
        if self.maximumFractionDigits < self.minimumFractionDigits:
            self.minimumFractionDigits = self.maximumFractionDigits

    def getMinimumFractionDigits(self):
        return self.minimumFractionDigits

    def setMinimumFractionDigits(self, value):
        self.minimumFractionDigits = max(0, int(value))
        if self.maximumFractionDigits < self.minimumFractionDigits:
            self.maximumFractionDigits = self.minimumFractionDigits

    def getCurrency(self):
        raise _exc('java.lang.UnsupportedOperationException')

    def setCurrency(self, currency):
        raise _exc('java.lang.UnsupportedOperationException')

    def getRoundingMode(self):
        raise _exc('java.lang.UnsupportedOperationException')

    def setRoundingMode(self, mode):
        raise _exc('java.lang.UnsupportedOperationException')


def _instance(locale, choice):
    if locale is None:
        raise _exc('java.lang.NullPointerException')
    patterns = _locale_patterns(locale)
    symbols = DecimalFormatSymbols.getInstance(locale)
    result = DecimalFormat(patterns[_NUMBER_STYLE if choice == _INTEGER_STYLE else choice], symbols)
    if choice == _INTEGER_STYLE:
        result.setMaximumFractionDigits(0)
        result.setDecimalSeparatorAlwaysShown(False)
        result.setParseIntegerOnly(True)
    elif choice == _CURRENCY_STYLE:
        result.adjust_for_currency()
    return result


class _DigitList(object):
    __slots__ = ('digits', 'count', 'decimal_at', 'rounded')

    def __init__(self):
        self.digits = []
        self.count = 0
        self.decimal_at = 0
        self.rounded = False

    def is_zero(self):
        for index in range(self.count):
            if self.digits[index] != '0':
                return False
        return True

    def value(self, index):
        return ord(self.digits[index]) - 48

    def append(self, digit):
        if self.count < len(self.digits):
            self.digits[self.count] = digit
        else:
            self.digits.append(digit)
        self.count += 1

    def _store(self, characters):
        self.digits = list(characters)
        self.count = len(self.digits)

    def _parse(self, representation, limit):
        self.decimal_at = -1
        self.count = 0
        self.digits = []
        exponent = 0
        leading = 0
        seen = False
        index = 1 if representation[:1] == '-' else 0
        while index < len(representation):
            character = representation[index]
            if character == '.':
                self.decimal_at = self.count
            elif character in 'eE':
                index += 1
                if representation[index] == '+':
                    index += 1
                exponent = int(representation[index:])
                break
            elif self.count < limit:
                if not seen:
                    seen = character != '0'
                    if not seen and self.decimal_at != -1:
                        leading += 1
                if seen:
                    self.digits.append(character)
                    self.count += 1
            index += 1
        if self.decimal_at == -1:
            self.decimal_at = self.count
        self.decimal_at += exponent - leading

    def _round_up(self, maximum):
        if maximum < self.count:
            digit = self.digits[maximum]
            if digit > '5':
                return True
            if digit == '5':
                for index in range(maximum + 1, self.count):
                    if self.digits[index] != '0':
                        return True
                return maximum > 0 and (ord(self.digits[maximum - 1]) % 2 != 0)
        return False

    def round(self, maximum):
        if 0 <= maximum < self.count:
            if self._round_up(maximum):
                while True:
                    maximum -= 1
                    if maximum < 0:
                        self.digits[0] = '1'
                        self.decimal_at += 1
                        maximum = 0
                        self.rounded = True
                        break
                    self.digits[maximum] = chr(ord(self.digits[maximum]) + 1)
                    if self.digits[maximum] <= '9':
                        break
                maximum += 1
            self.count = maximum
            while self.count > 1 and self.digits[self.count - 1] == '0':
                self.count -= 1

    def set_double(self, source, maximum, fixed):
        if source == 0:
            source = 0.0
        self.rounded = False
        self._parse(jcollections._double_string(source), _MAX_LONG_DIGITS)
        if fixed:
            if -self.decimal_at > maximum:
                self.count = 0
                return
            if -self.decimal_at == maximum:
                if self._round_up(0):
                    self.count = 1
                    self.decimal_at += 1
                    self.digits[0] = '1'
                else:
                    self.count = 0
                return
        while self.count > 1 and self.digits[self.count - 1] == '0':
            self.count -= 1
        self.round(maximum + self.decimal_at if fixed else (-1 if maximum == 0 else maximum))

    def set_long(self, source, maximum):
        self.rounded = False
        if source <= 0:
            if source == _LONG_MIN:
                self._store(str(-_LONG_MIN))
                self.decimal_at = self.count
            else:
                self.digits = []
                self.count = 0
                self.decimal_at = 0
        else:
            text = str(source)
            self.decimal_at = len(text)
            self._store(text.rstrip('0'))
        if maximum > 0:
            self.round(maximum)

    def set_big_integer(self, source, maximum):
        text = str(source)
        self.rounded = False
        self.count = self.decimal_at = len(text)
        while self.count > 1 and text[self.count - 1] == '0':
            self.count -= 1
        offset = 0
        if text[0] == '-':
            offset = 1
            self.count -= 1
            self.decimal_at -= 1
        self.digits = list(text[offset:offset + self.count])
        if maximum > 0:
            self.round(maximum)

    def set_decimal(self, text, maximum, fixed):
        self.rounded = False
        self._parse(text, len(text))
        self.round(maximum + self.decimal_at if fixed else (-1 if maximum == 0 else maximum))

    def set_exponent(self, value):
        self.set_long(value, 0)

    def is_integral(self):
        while self.count > 0 and self.digits[self.count - 1] == '0':
            self.count -= 1
        return self.count == 0 or self.decimal_at >= self.count

    def integer(self, positive):
        if self.is_zero():
            return 0
        text = ''.join(self.digits[:self.count])
        if self.decimal_at > self.count:
            text += '0' * (self.decimal_at - self.count)
        value = int(text[:max(self.decimal_at, 0)] or '0')
        return value if positive else -value

    def decimal_value(self, positive):
        if self.is_zero():
            return decimal.Decimal(0)
        digits = ''.join(self.digits[:self.count])
        value = decimal.Decimal(int(digits)).scaleb(self.decimal_at - self.count, _decimal_context())
        return value if positive else -value

    def long_value(self):
        text = ''.join(self.digits[:self.count])
        if self.decimal_at > self.count:
            text += '0' * (self.decimal_at - self.count)
        return int(text[:self.decimal_at] or '0')


def _round_double(number, increment, reciprocal, mode, negative):
    quotient = number / increment if reciprocal == 0.0 else number * reciprocal
    if mode == _ROUND_CEILING:
        quotient = math.floor(quotient + _EPSILON) if negative else math.ceil(quotient - _EPSILON)
    elif mode == _ROUND_FLOOR:
        quotient = math.ceil(quotient - _EPSILON) if negative else math.floor(quotient + _EPSILON)
    elif mode == _ROUND_DOWN:
        quotient = math.floor(quotient + _EPSILON)
    elif mode == _ROUND_UP:
        quotient = math.ceil(quotient - _EPSILON)
    elif mode == _ROUND_UNNECESSARY:
        if quotient != math.floor(quotient):
            raise _exc('java.lang.ArithmeticException', 'Rounding necessary')
        return number
    else:
        ceiling = float(math.ceil(quotient))
        ceiling_difference = ceiling - quotient
        floor = float(math.floor(quotient))
        floor_difference = quotient - floor
        if mode == _ROUND_HALF_EVEN:
            if floor_difference + _EPSILON < ceiling_difference:
                quotient = floor
            elif ceiling_difference + _EPSILON < floor_difference:
                quotient = ceiling
            else:
                half = floor / 2
                quotient = floor if half == math.floor(half) else ceiling
        elif mode == _ROUND_HALF_DOWN:
            quotient = floor if floor_difference <= ceiling_difference + _EPSILON else ceiling
        elif mode == _ROUND_HALF_UP:
            quotient = ceiling if ceiling_difference <= floor_difference + _EPSILON else floor
        else:
            raise IllegalArgumentException('Invalid rounding mode: %d' % mode)
    return float(quotient) * increment if reciprocal == 0.0 else float(quotient) / reciprocal


_DECIMAL_MODES = {_ROUND_UP: decimal.ROUND_UP, _ROUND_DOWN: decimal.ROUND_DOWN, _ROUND_CEILING: decimal.ROUND_CEILING, _ROUND_FLOOR: decimal.ROUND_FLOOR,
                  _ROUND_HALF_UP: decimal.ROUND_HALF_UP, _ROUND_HALF_DOWN: decimal.ROUND_HALF_DOWN, _ROUND_HALF_EVEN: decimal.ROUND_HALF_EVEN}


def _round_to_increment(value, increment, mode):
    quotient = value / increment
    if mode == _ROUND_UNNECESSARY:
        if quotient != quotient.to_integral_value(decimal.ROUND_DOWN):
            raise _exc('java.lang.ArithmeticException', 'Rounding necessary')
        integral = quotient
    else:
        integral = quotient.quantize(decimal.Decimal(1), rounding=_DECIMAL_MODES[mode], context=_decimal_context())
    return integral * increment


def _negative(number):
    return number < 0.0 or (number == 0.0 and math.copysign(1.0, number) < 0)


def _skip(text, position, characters):
    while position < len(text) and text[position] in characters:
        position += 1
    return position


def _trim_marks(affix):
    return ''.join(character for character in affix if character not in _BIDI_MARKS)


def _sign_equal(left, right):
    return left == right or (left in _MINUS_SIGNS and right in _MINUS_SIGNS) or (left in _PLUS_SIGNS and right in _PLUS_SIGNS)


def _compare_simple_affix(affix, text, position):
    start = position
    trimmed = _trim_marks(affix) if len(affix) > 1 else affix
    index = 0
    while index < len(trimmed):
        character = trimmed[index]
        if character in _PATTERN_WHITE_SPACE:
            literal = False
            while position < len(text):
                current = text[position]
                if current == character:
                    literal = True
                    index += 1
                    position += 1
                    if index == len(trimmed):
                        break
                    character = trimmed[index]
                    if character not in _PATTERN_WHITE_SPACE:
                        break
                elif current in _BIDI_MARKS:
                    position += 1
                else:
                    break
            index = _skip(trimmed, index, _PATTERN_WHITE_SPACE)
            before = position
            position = _skip(text, position, _UNICODE_WHITE_SPACE)
            if position == before and not literal:
                return -1
            index = _skip(trimmed, index, _UNICODE_WHITE_SPACE)
        else:
            matched = False
            while position < len(text):
                current = text[position]
                if not matched and _sign_equal(current, character):
                    index += 1
                    position += 1
                    matched = True
                elif current in _BIDI_MARKS:
                    position += 1
                else:
                    break
            if not matched:
                return -1
    return position - start


@java_class('java.text.DecimalFormat')
class DecimalFormat(NumberFormat):
    def __init__(self, *arguments):
        NumberFormat.__init__(self)
        if not arguments:
            locale = Locale.getDefault(Locale.Category.FORMAT)
            pattern = number_pattern(locale)
            symbols = DecimalFormatSymbols.getInstance(locale)
        elif len(arguments) == 1:
            pattern = arguments[0]
            symbols = DecimalFormatSymbols.getInstance(Locale.getDefault(Locale.Category.FORMAT))
        else:
            pattern = arguments[0]
            if arguments[1] is None:
                raise _exc('java.lang.NullPointerException')
            symbols = arguments[1].clone()
        if pattern is None:
            raise _exc('java.lang.NullPointerException')
        self._symbols = symbols
        self._rounding_mode_object = java_math.RoundingMode.HALF_EVEN
        self._reset_state()
        self._apply(str(pattern), False)
        self._sync_fields()

    def _reset_state(self):
        self._positive_prefix = ''
        self._positive_suffix = ''
        self._negative_prefix = '-'
        self._negative_suffix = ''
        self._pos_prefix_pattern = None
        self._pos_suffix_pattern = None
        self._neg_prefix_pattern = None
        self._neg_suffix_pattern = None
        self._multiplier = 1
        self._grouping_size = 3
        self._grouping_size2 = 0
        self._decimal_always = False
        self._use_significant = False
        self._min_significant = 1
        self._max_significant = 6
        self._use_exponent = False
        self._min_exponent_digits = 0
        self._exponent_sign_always = False
        self._increment = None
        self._actual_increment = None
        self._rounding_double = 0.0
        self._rounding_reciprocal = 0.0
        self._rounding_mode = _ROUND_HALF_EVEN
        self._format_width = 0
        self._pad = ' '
        self._pad_position = _PAD_BEFORE_PREFIX
        self._parse_big_decimal = False
        self._currency_signs = _SIGN_NONE
        self._max_int = 40
        self._min_int = 1
        self._max_frac = 3
        self._min_frac = 0
        self._grouping_used = True
        self._pattern = ''
        self._attributes = None

    def _sync_fields(self):
        if self._max_int == _DOUBLE_INTEGER_DIGITS:
            self._max_int = 2000000000
            if self._min_int > self._max_int:
                self._min_int = self._max_int
        self.maximumIntegerDigits = self._max_int
        self.minimumIntegerDigits = self._min_int
        self.maximumFractionDigits = self._max_frac
        self.minimumFractionDigits = self._min_frac
        self.groupingUsed = self._grouping_used

    def _icu_set_max_int(self, value):
        self._max_int = max(0, int(value))
        if self._min_int > self._max_int:
            self._min_int = self._max_int

    def _icu_set_min_int(self, value):
        self._min_int = max(0, min(int(value), _DOUBLE_INTEGER_DIGITS))
        if self._min_int > self._max_int:
            self._max_int = self._min_int

    def _icu_set_max_frac(self, value):
        self._max_frac = max(0, min(int(value), _DOUBLE_FRACTION_DIGITS))
        if self._max_frac < self._min_frac:
            self._min_frac = self._max_frac

    def _icu_set_min_frac(self, value):
        self._min_frac = max(0, min(int(value), _DOUBLE_FRACTION_DIGITS))
        if self._max_frac < self._min_frac:
            self._max_frac = self._min_frac

    def _set_min_significant(self, value):
        value = max(1, int(value))
        self._min_significant = value
        if value > self._max_significant:
            self._max_significant = value

    def _set_max_significant(self, value):
        value = max(1, int(value))
        self._max_significant = value
        if value < self._min_significant:
            self._min_significant = value

    def _digits(self):
        zero = ord(self._symbols.zeroDigit)
        return [chr(zero + index) for index in range(10)]

    def _plus_string(self):
        return self._symbols.plus_string

    def _decimal_string(self):
        return self._symbols.decimalSeparator if self._currency_signs == _SIGN_NONE else self._symbols.monetarySeparator

    def _grouping_string(self):
        return self._symbols.groupingSeparator

    def _currency(self):
        return self._symbols.currency

    def _apply(self, pattern, localized):
        self._apply_without_expand(pattern, localized)
        self._expand_affixes()
        if self._format_width > 0:
            self._format_width += len(utf16(self._positive_prefix)) + len(utf16(self._positive_suffix))

    def _apply_without_expand(self, pattern, localized):
        symbols = self._symbols
        if localized:
            zero, significant, grouping, decimal_mark = symbols.zeroDigit, '@', symbols.groupingSeparator, symbols.decimalSeparator
            percent, per_mille, digit, separator = symbols.percent, symbols.perMill, symbols.digit, symbols.patternSeparator
            exponent, plus, pad_escape, minus = symbols.exponentialSeparator, strip_markers(symbols.plus_string, '+'), symbols.padEscape, symbols.minusSign
        else:
            zero, significant, grouping, decimal_mark = '0', '@', ',', '.'
            percent, per_mille, digit, separator = '%', _PATTERN_PER_MILLE, '#', ';'
            exponent, plus, pad_escape, minus = 'E', '+', '*', '-'
        nine = chr(ord(zero) + 9)
        got_negative = False
        position = 0
        length = len(pattern)
        for part in range(2):
            if position >= length:
                break
            subpart = 1
            sub0_start = sub0_limit = sub2_limit = 0
            prefix = []
            suffix = []
            decimal_position = -1
            multiplier = 1
            digit_left = zero_count = digit_right = significant_count = 0
            grouping_count = -1
            grouping_count2 = -1
            pad_position = -1
            pad_character = '\x00'
            increment_position = -1
            increment_value = 0
            exponent_digits = -1
            exponent_sign_always = False
            currency_signs = _SIGN_NONE
            affix = prefix
            start = position
            while position < length:
                character = pattern[position]
                if subpart == 0:
                    if character == digit:
                        if zero_count > 0 or significant_count > 0:
                            digit_right += 1
                        else:
                            digit_left += 1
                        if grouping_count >= 0 and decimal_position < 0:
                            grouping_count += 1
                    elif zero <= character <= nine or character == significant:
                        if digit_right > 0:
                            _pattern_error("Unexpected '%s'" % character, pattern)
                        if character == significant:
                            significant_count += 1
                        else:
                            zero_count += 1
                            if character != zero:
                                place = digit_left + zero_count + digit_right
                                if increment_position >= 0:
                                    while increment_position < place:
                                        increment_value *= 10
                                        increment_position += 1
                                else:
                                    increment_position = place
                                increment_value += ord(character) - ord(zero)
                        if grouping_count >= 0 and decimal_position < 0:
                            grouping_count += 1
                    elif character == grouping:
                        if character == _QUOTE and position + 1 < length:
                            after = pattern[position + 1]
                            if not (after == digit or zero <= after <= nine):
                                if after == _QUOTE:
                                    position += 1
                                else:
                                    if grouping_count < 0:
                                        subpart = 3
                                    else:
                                        subpart = 2
                                        affix = suffix
                                        sub0_limit = position
                                        position -= 1
                                    position += 1
                                    continue
                        if decimal_position >= 0:
                            _pattern_error('Grouping separator after decimal', pattern)
                        grouping_count2 = grouping_count
                        grouping_count = 0
                    elif character == decimal_mark:
                        if decimal_position >= 0:
                            _pattern_error('Multiple decimal separators', pattern)
                        decimal_position = digit_left + zero_count + digit_right
                    else:
                        if pattern.startswith(exponent, position):
                            if exponent_digits >= 0:
                                _pattern_error('Multiple exponential symbols', pattern)
                            if grouping_count >= 0:
                                _pattern_error('Grouping separator in exponential', pattern)
                            position += len(exponent)
                            if position < length and pattern[position] == plus:
                                exponent_sign_always = True
                                position += 1
                            exponent_digits = 0
                            while position < length and pattern[position] == zero:
                                exponent_digits += 1
                                position += 1
                            if ((digit_left + zero_count) < 1 and (significant_count + digit_right) < 1) or (significant_count > 0 and digit_left > 0) \
                                    or exponent_digits < 1:
                                _pattern_error('Malformed exponential', pattern)
                        subpart = 2
                        affix = suffix
                        sub0_limit = position
                        continue
                elif subpart in (1, 2):
                    if character == digit or character == grouping or character == decimal_mark or zero <= character <= nine or character == significant:
                        if subpart == 1:
                            subpart = 0
                            sub0_start = position
                            continue
                        if character == _QUOTE:
                            if position + 1 < length and pattern[position + 1] == _QUOTE:
                                position += 1
                                affix.append(character)
                            else:
                                subpart += 2
                            position += 1
                            continue
                        _pattern_error("Unquoted special character '%s'" % character, pattern)
                    elif character == _CURRENCY_SIGN:
                        doubled = position + 1 < length and pattern[position + 1] == _CURRENCY_SIGN
                        if doubled:
                            position += 1
                            affix.append(character)
                            if position + 1 < length and pattern[position + 1] == _CURRENCY_SIGN:
                                position += 1
                                affix.append(character)
                                currency_signs = _SIGN_PLURAL
                            else:
                                currency_signs = _SIGN_ISO
                        else:
                            currency_signs = _SIGN_SYMBOL
                    elif character == _QUOTE:
                        if position + 1 < length and pattern[position + 1] == _QUOTE:
                            position += 1
                            affix.append(character)
                        else:
                            subpart += 2
                    elif character == separator:
                        if subpart == 1 or part == 1:
                            _pattern_error('Unquoted separator', pattern)
                        sub2_limit = position
                        position += 1
                        break
                    elif character == percent or character == per_mille:
                        if multiplier != 1:
                            _pattern_error('Too many percent/permille characters', pattern)
                        multiplier = 100 if character == percent else 1000
                        character = '%' if character == percent else _PATTERN_PER_MILLE
                    elif character == minus:
                        character = '-'
                    elif character == pad_escape:
                        if pad_position >= 0:
                            _pattern_error('Multiple pad specifiers', pattern)
                        if position + 1 == length:
                            _pattern_error('Illegal pad character', pattern)
                        pad_position = position
                        position += 1
                        pad_character = pattern[position]
                        position += 1
                        continue
                    affix.append(character)
                else:
                    if character == _QUOTE:
                        if position + 1 < length and pattern[position + 1] == _QUOTE:
                            position += 1
                            affix.append(character)
                        else:
                            subpart -= 2
                    affix.append(character)
                position += 1
            if subpart in (3, 4):
                _pattern_error('Unterminated quote', pattern)
            if sub0_limit == 0:
                sub0_limit = length
            if sub2_limit == 0:
                sub2_limit = length
            if zero_count == 0 and significant_count == 0 and digit_left > 0 and decimal_position >= 0:
                count = decimal_position
                if count == 0:
                    count += 1
                digit_right = digit_left - count
                digit_left = count - 1
                zero_count = 1
            if ((decimal_position < 0 and digit_right > 0 and significant_count == 0)
                    or (decimal_position >= 0 and (significant_count > 0 or decimal_position < digit_left or decimal_position > digit_left + zero_count))
                    or grouping_count == 0 or grouping_count2 == 0 or (significant_count > 0 and zero_count > 0) or subpart > 2):
                _pattern_error('Malformed pattern', pattern)
            if pad_position >= 0:
                if pad_position == start:
                    pad_position = _PAD_BEFORE_PREFIX
                elif pad_position + 2 == sub0_start:
                    pad_position = _PAD_AFTER_PREFIX
                elif pad_position == sub0_limit:
                    pad_position = _PAD_BEFORE_SUFFIX
                elif pad_position + 2 == sub2_limit:
                    pad_position = _PAD_AFTER_SUFFIX
                else:
                    _pattern_error('Illegal pad position', pattern)
            if part == 0:
                self._pos_prefix_pattern = ''.join(prefix)
                self._pos_suffix_pattern = ''.join(suffix)
                self._neg_prefix_pattern = self._neg_suffix_pattern = None
                self._use_exponent = exponent_digits >= 0
                if self._use_exponent:
                    self._min_exponent_digits = exponent_digits
                    self._exponent_sign_always = exponent_sign_always
                total = digit_left + zero_count + digit_right
                effective = decimal_position if decimal_position >= 0 else total
                self._use_significant = significant_count > 0
                if self._use_significant:
                    self._set_min_significant(significant_count)
                    self._set_max_significant(significant_count + digit_right)
                else:
                    minimum = effective - digit_left
                    self._icu_set_min_int(minimum)
                    self._icu_set_max_int(digit_left + minimum if self._use_exponent else _DOUBLE_INTEGER_DIGITS)
                    self._icu_set_max_frac(total - decimal_position if decimal_position >= 0 else 0)
                    self._icu_set_min_frac(digit_left + zero_count - decimal_position if decimal_position >= 0 else 0)
                self._grouping_used = grouping_count > 0
                self._grouping_size = grouping_count if grouping_count > 0 else 0
                self._grouping_size2 = grouping_count2 if grouping_count2 > 0 and grouping_count2 != grouping_count else 0
                self._multiplier = multiplier
                self._decimal_always = decimal_position == 0 or decimal_position == total
                if pad_position >= 0:
                    self._pad_position = pad_position
                    self._format_width = sub0_limit - sub0_start
                    self._pad = pad_character
                else:
                    self._format_width = 0
                if increment_value != 0:
                    scale = increment_position - effective
                    self._increment = decimal.Decimal(increment_value).scaleb(-scale if scale > 0 else 0, _decimal_context())
                    if scale < 0:
                        self._increment = self._increment.scaleb(-scale, _decimal_context())
                    self._rounding_mode = _ROUND_HALF_EVEN
                else:
                    self._increment = None
                self._currency_signs = currency_signs
            else:
                self._neg_prefix_pattern = ''.join(prefix)
                self._neg_suffix_pattern = ''.join(suffix)
                got_negative = True
        if length == 0:
            self._pos_prefix_pattern = self._pos_suffix_pattern = ''
            self._icu_set_min_int(0)
            self._icu_set_max_int(_DOUBLE_INTEGER_DIGITS)
            self._icu_set_min_frac(0)
            self._icu_set_max_frac(_DOUBLE_FRACTION_DIGITS)
        if not got_negative or (self._neg_prefix_pattern == self._pos_prefix_pattern and self._neg_suffix_pattern == self._pos_suffix_pattern):
            self._neg_suffix_pattern = self._pos_suffix_pattern
            self._neg_prefix_pattern = '-' + self._pos_prefix_pattern
        self._pattern = pattern
        if self._currency_signs != _SIGN_NONE:
            currency = self._currency()
            if currency is not None:
                self._increment = None
                digits = currency.getDefaultFractionDigits()
                if digits >= 0:
                    self._icu_set_min_frac(digits)
                    self._icu_set_max_frac(digits)
        self._reset_actual_rounding()

    def _reset_actual_rounding(self):
        if self._increment is not None:
            width = decimal.Decimal(1).scaleb(-self._max_frac) if self._max_frac > 0 else decimal.Decimal(1)
            if self._increment >= width:
                self._actual_increment = self._increment
            else:
                self._actual_increment = None if width == 1 else width
        elif self._rounding_mode == _ROUND_HALF_EVEN or self._use_exponent:
            self._actual_increment = None
        else:
            self._actual_increment = decimal.Decimal(1).scaleb(-self._max_frac) if self._max_frac > 0 else decimal.Decimal(1)
        if self._actual_increment is None:
            self._rounding_double = 0.0
            self._rounding_reciprocal = 0.0
        else:
            self._rounding_double = float(self._actual_increment)
            raw = 1.0 / self._rounding_double
            self._rounding_reciprocal = float(round(raw))
            if abs(raw - self._rounding_reciprocal) > _INCREMENT_EPSILON:
                self._rounding_reciprocal = 0.0

    def _expand_affixes(self):
        if self._pos_prefix_pattern is not None:
            self._positive_prefix = self._expand_affix(self._pos_prefix_pattern)
        if self._pos_suffix_pattern is not None:
            self._positive_suffix = self._expand_affix(self._pos_suffix_pattern)
        if self._neg_prefix_pattern is not None:
            self._negative_prefix = self._expand_affix(self._neg_prefix_pattern)
        if self._neg_suffix_pattern is not None:
            self._negative_suffix = self._expand_affix(self._neg_suffix_pattern)

    def _expand_affix(self, pattern):
        symbols = self._symbols
        result = []
        index = 0
        while index < len(pattern):
            character = pattern[index]
            index += 1
            if character == _QUOTE:
                while True:
                    closing = pattern.find(_QUOTE, index)
                    if closing == index:
                        result.append(_QUOTE)
                        index = closing + 1
                        break
                    if closing > index:
                        result.append(pattern[index:closing])
                        index = closing + 1
                        if index < len(pattern) and pattern[index] == _QUOTE:
                            result.append(_QUOTE)
                            index += 1
                        else:
                            break
                    else:
                        raise _exc('java.lang.RuntimeException')
                continue
            if character == _CURRENCY_SIGN:
                international = index < len(pattern) and pattern[index] == _CURRENCY_SIGN
                if international:
                    index += 1
                    if index < len(pattern) and pattern[index] == _CURRENCY_SIGN:
                        international = False
                        index += 1
                result.append(symbols.intlCurrencySymbol if international else symbols.currencySymbol)
            elif character == '%':
                result.append(symbols.percent_string)
            elif character == _PATTERN_PER_MILLE:
                result.append(symbols.perMill)
            elif character == '-':
                result.append(symbols.minus_string)
            else:
                result.append(character)
        return ''.join(result)

    def adjust_for_currency(self):
        currency = self._symbols.currency
        if currency is None:
            try:
                currency = Currency.getInstance(self._symbols.intlCurrencySymbol)
            except IllegalArgumentException:
                currency = None
        if currency is None:
            return
        digits = currency.getDefaultFractionDigits()
        if digits == -1:
            return
        old_minimum = self.getMinimumFractionDigits()
        if old_minimum == self.getMaximumFractionDigits():
            self.setMinimumFractionDigits(digits)
            self.setMaximumFractionDigits(digits)
        else:
            self.setMinimumFractionDigits(min(digits, old_minimum))
            self.setMaximumFractionDigits(digits)

    def _precision(self, integral):
        if self._use_significant:
            return self._max_significant
        if self._use_exponent:
            return self._min_int + self._max_frac
        return 0 if integral else self._max_frac

    def _add_attribute(self, field, begin, end):
        if self._attributes is not None:
            self._attributes.append((field, begin, end))

    def _wants(self, position, field_id, attribute):
        return position.getField() == field_id or position.getFieldAttribute() is attribute

    def format_double(self, number, buffer, position):
        position.setBeginIndex(0)
        position.setEndIndex(0)
        symbols = self._symbols
        if number != number:
            if self._wants(position, INTEGER_FIELD, _F.INTEGER):
                position.setBeginIndex(buffer.length())
            buffer.append(symbols.NaN)
            self._add_attribute(_F.INTEGER, buffer.length() - len(utf16(symbols.NaN)), buffer.length())
            if self._wants(position, INTEGER_FIELD, _F.INTEGER):
                position.setEndIndex(buffer.length())
            self._add_padding(buffer, position, 0, 0)
            return buffer
        if self._multiplier != 1:
            number = number * self._multiplier
        negative = _negative(number)
        number = self._round(number)
        if math.isinf(number):
            prefix_length = self._append_affix(buffer, negative, True, position)
            if self._wants(position, INTEGER_FIELD, _F.INTEGER):
                position.setBeginIndex(buffer.length())
            buffer.append(symbols.infinity)
            self._add_attribute(_F.INTEGER, buffer.length() - len(utf16(symbols.infinity)), buffer.length())
            if self._wants(position, INTEGER_FIELD, _F.INTEGER):
                position.setEndIndex(buffer.length())
            suffix_length = self._append_affix(buffer, negative, False, position)
            self._add_padding(buffer, position, prefix_length, suffix_length)
            return buffer
        precision = self._precision(False)
        if self._use_exponent and precision > 0 and number != 0.0 and self._rounding_mode != _ROUND_HALF_EVEN:
            exponent = 1 - precision + int(math.floor(math.log10(abs(number))))
            reciprocal = 0.0
            increment = 0.0
            if exponent < 0:
                reciprocal = float(10 ** -exponent)
            else:
                increment = float(10 ** exponent)
            number = _round_double(number, increment, reciprocal, self._rounding_mode, negative)
        digits = _DigitList()
        digits.set_double(number, precision, not self._use_exponent and not self._use_significant)
        return self._subformat(digits, buffer, position, negative, False)

    def _round(self, number):
        negative = _negative(number)
        if negative:
            number = -number
        if self._rounding_double > 0.0:
            return _round_double(number, self._rounding_double, self._rounding_reciprocal, self._rounding_mode, negative)
        return number

    def format_long(self, number, buffer, position):
        position.setBeginIndex(0)
        position.setEndIndex(0)
        if self._actual_increment is not None:
            return self.format_decimal(decimal.Decimal(number), buffer, position)
        negative = number < 0
        if negative:
            number = -number
        if self._multiplier != 1:
            product = number * self._multiplier
            if product > _LONG_MAX or product < _LONG_MIN:
                return self.format_integer(-number if negative else number, buffer, position)
            number = product
        digits = _DigitList()
        digits.set_long(number, self._precision(True))
        if digits.rounded and self._rounding_mode == _ROUND_UNNECESSARY:
            raise _exc('java.lang.ArithmeticException', 'Rounding necessary')
        return self._subformat(digits, buffer, position, negative, True)

    def format_integer(self, number, buffer, position):
        if self._actual_increment is not None:
            return self.format_decimal(decimal.Decimal(number), buffer, position)
        if self._multiplier != 1:
            number = number * self._multiplier
        digits = _DigitList()
        digits.set_big_integer(number, self._precision(True))
        if digits.rounded and self._rounding_mode == _ROUND_UNNECESSARY:
            raise _exc('java.lang.ArithmeticException', 'Rounding necessary')
        return self._subformat(digits, buffer, position, number < 0, True)

    def format_decimal(self, number, buffer, position):
        if self._multiplier != 1:
            number = number * self._multiplier
        if self._actual_increment is not None:
            number = _round_to_increment(number, self._actual_increment, self._rounding_mode)
        digits = _DigitList()
        digits.set_decimal(_from_decimal(number).toString(), self._precision(False), not self._use_exponent and not self._use_significant)
        if digits.rounded and self._rounding_mode == _ROUND_UNNECESSARY:
            raise _exc('java.lang.ArithmeticException', 'Rounding necessary')
        return self._subformat(digits, buffer, position, number.is_signed() and number != 0, False)

    def format_object(self, value, buffer, position):
        if _long_like(value):
            return self.format_long(_long_value(value), buffer, position)
        if isinstance(value, java_math.BigDecimal):
            return self.format_decimal(_java_decimal(value), buffer, position)
        if isinstance(value, java_math.BigInteger):
            return self.format_integer(value._value, buffer, position)
        if isinstance(value, Number):
            return self.format_double(float(value.doubleValue()), buffer, position)
        raise IllegalArgumentException('Cannot format given Object as a Number')

    def formatToCharacterIterator(self, value):
        if value is None:
            raise _exc('java.lang.NullPointerException', 'object == null')
        buffer = StringBuffer()
        self._attributes = []
        try:
            if isinstance(value, java_math.BigInteger):
                self.format_integer(value._value, buffer, FieldPosition(0))
            elif isinstance(value, java_math.BigDecimal):
                self.format_decimal(_java_decimal(value), buffer, FieldPosition(0))
            elif isinstance(value, float) and not isinstance(value, Float32):
                self.format_double(value, buffer, FieldPosition(0))
            elif isinstance(value, int) and not isinstance(value, bool) and _LONG_MIN <= value <= _LONG_MAX:
                self.format_long(value, buffer, FieldPosition(0))
            else:
                raise IllegalArgumentException()
            attributes = self._attributes
        finally:
            self._attributes = None
        string = AttributedString(buffer.toString())
        for field, begin, end in attributes:
            string.addAttribute(field, field, begin, end)
        return string.getIterator()

    def _subformat(self, digits, buffer, position, negative, integer):
        if digits.is_zero():
            digits.decimal_at = 0
        prefix_length = self._append_affix(buffer, negative, True, position)
        if self._use_exponent:
            self._subformat_exponential(digits, buffer, position)
        else:
            self._subformat_fixed(digits, buffer, position, integer)
        suffix_length = self._append_affix(buffer, negative, False, position)
        self._add_padding(buffer, position, prefix_length, suffix_length)
        return buffer

    def _grouping_position(self, place):
        if self._grouping_used and place > 0 and self._grouping_size > 0:
            if self._grouping_size2 > 0 and place > self._grouping_size:
                return (place - self._grouping_size) % self._grouping_size2 == 0
            return place % self._grouping_size == 0
        return False

    def _subformat_fixed(self, digits, buffer, position, integer):
        characters = self._digits()
        grouping = self._grouping_string()
        decimal_mark = self._decimal_string()
        significant = self._use_significant
        maximum_integer = self._max_int
        minimum_integer = self._min_int
        integer_begin = buffer.length()
        if self._wants(position, INTEGER_FIELD, _F.INTEGER):
            position.setBeginIndex(integer_begin)
        significant_count = 0
        minimum_significant = self._min_significant if significant else 0
        maximum_significant = self._max_significant if significant else 0x7fffffff
        count = max(1, digits.decimal_at) if significant else minimum_integer
        if digits.decimal_at > 0 and count < digits.decimal_at:
            count = digits.decimal_at
        index = 0
        if count > maximum_integer >= 0:
            count = maximum_integer
            index = digits.decimal_at - count
        before = buffer.length()
        for place in range(count - 1, -1, -1):
            if place < digits.decimal_at and index < digits.count and significant_count < maximum_significant:
                buffer.append(characters[digits.value(index)])
                index += 1
                significant_count += 1
            else:
                buffer.append(characters[0])
                if significant_count > 0:
                    significant_count += 1
            if self._grouping_position(place):
                buffer.append(grouping)
                if position.getFieldAttribute() is _F.GROUPING_SEPARATOR and position.getBeginIndex() == 0 and position.getEndIndex() == 0:
                    position.setBeginIndex(buffer.length() - 1)
                    position.setEndIndex(buffer.length())
                self._add_attribute(_F.GROUPING_SEPARATOR, buffer.length() - 1, buffer.length())
        if self._wants(position, INTEGER_FIELD, _F.INTEGER):
            position.setEndIndex(buffer.length())
        if significant_count == 0 and digits.count == 0:
            significant_count = 1
        fraction_present = (not integer and index < digits.count) or (significant_count < minimum_significant if significant else self._min_frac > 0)
        if not fraction_present and buffer.length() == before:
            buffer.append(characters[0])
        self._add_attribute(_F.INTEGER, integer_begin, buffer.length())
        if self._decimal_always or fraction_present:
            if position.getFieldAttribute() is _F.DECIMAL_SEPARATOR:
                position.setBeginIndex(buffer.length())
            buffer.append(decimal_mark)
            if position.getFieldAttribute() is _F.DECIMAL_SEPARATOR:
                position.setEndIndex(buffer.length())
            self._add_attribute(_F.DECIMAL_SEPARATOR, buffer.length() - 1, buffer.length())
        if self._wants(position, FRACTION_FIELD, _F.FRACTION):
            position.setBeginIndex(buffer.length())
        fraction_begin = buffer.length()
        count = 0x7fffffff if significant else self._max_frac
        if significant and (significant_count == maximum_significant or (significant_count >= minimum_significant and index == digits.count)):
            count = 0
        place = 0
        while place < count:
            if not significant and place >= self._min_frac and (integer or index >= digits.count):
                break
            if -1 - place > digits.decimal_at - 1:
                buffer.append(characters[0])
                place += 1
                continue
            if not integer and index < digits.count:
                buffer.append(characters[digits.value(index)])
                index += 1
            else:
                buffer.append(characters[0])
            significant_count += 1
            if significant and (significant_count == maximum_significant or (index == digits.count and significant_count >= minimum_significant)):
                break
            place += 1
        if self._wants(position, FRACTION_FIELD, _F.FRACTION):
            position.setEndIndex(buffer.length())
        if self._decimal_always or fraction_present:
            self._add_attribute(_F.FRACTION, fraction_begin, buffer.length())

    def _subformat_exponential(self, digits, buffer, position):
        characters = self._digits()
        decimal_mark = self._decimal_string()
        symbols = self._symbols
        maximum_integer = self._max_int
        minimum_integer = self._min_int
        if position.getField() == INTEGER_FIELD or position.getFieldAttribute() is _F.INTEGER:
            position.setBeginIndex(buffer.length())
            position.setEndIndex(-1)
        elif position.getField() == FRACTION_FIELD or position.getFieldAttribute() is _F.FRACTION:
            position.setBeginIndex(-1)
        integer_begin = buffer.length()
        integer_end = -1
        fraction_begin = -1
        if self._use_significant:
            maximum_integer = minimum_integer = 1
            minimum_fraction = self._min_significant - 1
        else:
            minimum_fraction = self._min_frac
            if maximum_integer > _MAX_SCIENTIFIC_INTEGER_DIGITS:
                maximum_integer = 1
                if maximum_integer < minimum_integer:
                    maximum_integer = minimum_integer
            if maximum_integer > minimum_integer:
                minimum_integer = 1
        exponent = digits.decimal_at
        if maximum_integer > 1 and maximum_integer != minimum_integer:
            exponent = (exponent - 1) // maximum_integer if exponent > 0 else _truncate(exponent, maximum_integer) - 1
            exponent *= maximum_integer
        else:
            exponent -= minimum_integer if (minimum_integer > 0 or minimum_fraction > 0) else 1
        minimum_digits = minimum_integer + minimum_fraction
        integer_digits = minimum_integer if digits.is_zero() else digits.decimal_at - exponent
        total = max(digits.count, minimum_digits, integer_digits)
        for index in range(total):
            if index == integer_digits:
                if position.getField() == INTEGER_FIELD or position.getFieldAttribute() is _F.INTEGER:
                    position.setEndIndex(buffer.length())
                if self._attributes is not None:
                    integer_end = buffer.length()
                    self._add_attribute(_F.INTEGER, integer_begin, buffer.length())
                buffer.append(decimal_mark)
                if self._attributes is not None:
                    self._add_attribute(_F.DECIMAL_SEPARATOR, buffer.length() - 1, buffer.length())
                    fraction_begin = buffer.length()
                if position.getField() == FRACTION_FIELD or position.getFieldAttribute() is _F.FRACTION:
                    position.setBeginIndex(buffer.length())
            buffer.append(characters[digits.value(index) if index < digits.count else 0])
        if digits.is_zero() and total == 0:
            buffer.append(characters[0])
        if fraction_begin == -1 and self._decimal_always:
            if self._attributes is not None:
                fraction_begin = buffer.length()
            if position.getFieldAttribute() is _F.DECIMAL_SEPARATOR:
                position.setBeginIndex(buffer.length())
            buffer.append(decimal_mark)
            if position.getFieldAttribute() is _F.DECIMAL_SEPARATOR:
                position.setEndIndex(buffer.length())
            self._add_attribute(_F.DECIMAL_SEPARATOR, buffer.length() - 1, buffer.length())
        if position.getField() == INTEGER_FIELD or position.getFieldAttribute() is _F.INTEGER:
            if position.getEndIndex() < 0:
                position.setEndIndex(buffer.length())
        elif position.getField() == FRACTION_FIELD or position.getFieldAttribute() is _F.FRACTION:
            if position.getBeginIndex() < 0:
                position.setBeginIndex(buffer.length())
            position.setEndIndex(buffer.length())
        if self._attributes is not None:
            if integer_end < 0:
                self._add_attribute(_F.INTEGER, integer_begin, buffer.length())
            if fraction_begin > 0:
                self._add_attribute(_F.FRACTION, fraction_begin, buffer.length())
        separator = symbols.exponentialSeparator
        if position.getFieldAttribute() is _F.EXPONENT_SYMBOL:
            position.setBeginIndex(buffer.length())
        buffer.append(separator)
        if position.getFieldAttribute() is _F.EXPONENT_SYMBOL:
            position.setEndIndex(buffer.length())
        self._add_attribute(_F.EXPONENT_SYMBOL, buffer.length() - len(utf16(separator)), buffer.length())
        if digits.is_zero():
            exponent = 0
        if exponent < 0 or self._exponent_sign_always:
            sign = symbols.minus_string if exponent < 0 else self._plus_string()
            exponent = abs(exponent)
            if position.getFieldAttribute() is _F.EXPONENT_SIGN:
                position.setBeginIndex(buffer.length())
            buffer.append(sign)
            if position.getFieldAttribute() is _F.EXPONENT_SIGN:
                position.setEndIndex(buffer.length())
            self._add_attribute(_F.EXPONENT_SIGN, buffer.length() - 1, buffer.length())
        exponent_begin = buffer.length()
        exponent_digits = _DigitList()
        exponent_digits.set_exponent(exponent)
        minimum = self._min_exponent_digits
        if self._use_exponent and minimum < 1:
            minimum = 1
        for _index in range(exponent_digits.decimal_at, minimum):
            buffer.append(characters[0])
        for index in range(exponent_digits.decimal_at):
            buffer.append(characters[exponent_digits.value(index)] if index < exponent_digits.count else characters[0])
        if position.getFieldAttribute() is _F.EXPONENT:
            position.setBeginIndex(exponent_begin)
            position.setEndIndex(buffer.length())
        self._add_attribute(_F.EXPONENT, exponent_begin, buffer.length())

    def _append_affix(self, buffer, negative, prefix, position):
        if prefix:
            affix = self._negative_prefix if negative else self._positive_prefix
        else:
            affix = self._negative_suffix if negative else self._positive_suffix
        symbols = self._symbols
        units = utf16(affix)
        if self._attributes is not None:
            for field, symbol in ((_F.CURRENCY, symbols.currencySymbol), (_F.SIGN, symbols.minus_string), (_F.PERCENT, symbols.percent_string),
                                  (_F.PERMILLE, symbols.perMill)):
                symbol_units = utf16(symbol)
                offset = units.find(symbol_units) if symbol_units else 0
                if offset > -1:
                    begin = offset if prefix else offset + buffer.length()
                    self._add_attribute(field, begin, begin + len(symbol_units))
        attribute = position.getFieldAttribute()
        if attribute is _F.SIGN:
            sign = utf16(symbols.minus_string if negative else self._plus_string())
            found = units.find(sign)
            if found > -1:
                position.setBeginIndex(buffer.length() + found)
                position.setEndIndex(buffer.length() + found + len(sign))
        elif attribute is _F.PERCENT:
            found = units.find(utf16(symbols.percent_string))
            if found > -1:
                position.setBeginIndex(buffer.length() + found)
                position.setEndIndex(buffer.length() + found + len(utf16(symbols.percent_string)))
        elif attribute is _F.PERMILLE:
            found = units.find(symbols.perMill)
            if found > -1:
                position.setBeginIndex(buffer.length() + found)
                position.setEndIndex(buffer.length() + found + 1)
        elif attribute is _F.CURRENCY:
            for symbol in (symbols.currencySymbol, symbols.intlCurrencySymbol):
                symbol_units = utf16(symbol)
                found = units.find(symbol_units)
                if found > -1:
                    position.setBeginIndex(buffer.length() + found)
                    position.setEndIndex(buffer.length() + found + len(symbol_units))
                    break
        buffer.append(affix)
        return len(units)

    def _add_padding(self, buffer, position, prefix_length, suffix_length):
        if self._format_width <= 0:
            return
        count = self._format_width - buffer.length()
        if count <= 0:
            return
        padding = self._pad * count
        if self._pad_position == _PAD_AFTER_PREFIX:
            buffer.insert(prefix_length, padding)
        elif self._pad_position == _PAD_BEFORE_PREFIX:
            buffer.insert(0, padding)
        elif self._pad_position == _PAD_BEFORE_SUFFIX:
            buffer.insert(buffer.length() - suffix_length, padding)
        else:
            buffer.append(padding)
        if self._pad_position in (_PAD_BEFORE_PREFIX, _PAD_AFTER_PREFIX):
            position.setBeginIndex(position.getBeginIndex() + count)
            position.setEndIndex(position.getEndIndex() + count)

    def parse(self, text, *position):
        if not position:
            return NumberFormat.parse(self, text)
        cursor = position[0]
        units = utf16(text)
        if cursor.index < 0 or cursor.index >= len(units):
            return None
        number = self._icu_parse(units, cursor)
        if number is None:
            return None
        if self._parse_big_decimal:
            if isinstance(number, int):
                return java_math.BigDecimal._of(number, 0)
            if isinstance(number, float):
                if math.isnan(number) or math.isinf(number):
                    return number
                return java_math.BigDecimal(jcollections._double_string(number))
            if isinstance(number, decimal.Decimal):
                return _from_decimal(number)
        if isinstance(number, decimal.Decimal):
            return float(number)
        if isinstance(number, java_math.BigInteger):
            return float(number.doubleValue())
        if self.parseIntegerOnly and isinstance(number, float) and number == 0.0 and math.copysign(1.0, number) < 0:
            return 0
        return number

    def _skip_padding(self, text, position):
        while position < len(text) and text[position] == self._pad:
            position += 1
        return position

    def _icu_parse(self, text, cursor):
        backup = index = cursor.getIndex()
        nan = utf16(self._symbols.NaN)
        if self._format_width > 0 and self._pad_position in (_PAD_BEFORE_PREFIX, _PAD_AFTER_PREFIX):
            index = self._skip_padding(text, index)
        if nan and text.startswith(nan, index):
            index += len(nan)
            if self._format_width > 0 and self._pad_position in (_PAD_BEFORE_SUFFIX, _PAD_AFTER_SUFFIX):
                index = self._skip_padding(text, index)
            cursor.setIndex(index)
            return math.nan
        status = {'infinite': False, 'positive': False, 'underflow': False}
        digits = _DigitList()
        if self._currency_signs != _SIGN_NONE:
            found = self._parse_currency(text, cursor, status)
            if found is None:
                return None
            digits = found
        elif not self._subparse(text, cursor, digits, status, self._negative_prefix, self._negative_suffix, self._positive_prefix, self._positive_suffix):
            cursor.setIndex(backup)
            return None
        if status['infinite']:
            return math.inf if status['positive'] else -math.inf
        if status['underflow']:
            return 0.0 if status['positive'] else -0.0
        if not status['positive'] and digits.is_zero():
            return -0.0
        multiplier = self._multiplier
        while multiplier % 10 == 0:
            digits.decimal_at -= 1
            multiplier //= 10
        if not self._parse_big_decimal and multiplier == 1 and digits.is_integral():
            if digits.decimal_at < 12:
                value = 0
                if digits.count > 0:
                    value = int(''.join(digits.digits[:digits.count])) * 10 ** max(0, digits.decimal_at - digits.count)
                    if not status['positive']:
                        value = -value
                return value
            value = digits.integer(status['positive'])
            if _LONG_MIN <= value <= _LONG_MAX:
                return value
            return java_math.BigInteger._of(value)
        value = digits.decimal_value(status['positive'])
        if multiplier != 1:
            value = _decimal_context().divide(value, decimal.Decimal(multiplier))
        return value

    def _parse_currency(self, text, cursor, status):
        origin = cursor.getIndex()
        best_index = origin
        best_error = -1
        best = None
        best_status = None
        candidates = [(self._neg_prefix_pattern, self._neg_suffix_pattern, self._pos_prefix_pattern, self._pos_suffix_pattern, True),
                      (self._negative_prefix, self._negative_suffix, self._positive_prefix, self._positive_suffix, False)]
        for negative_prefix, negative_suffix, positive_prefix, positive_suffix, complex_affix in candidates:
            trial_status = {'infinite': False, 'positive': False, 'underflow': False}
            trial = ParsePosition(origin)
            digits = _DigitList()
            if self._subparse(text, trial, digits, trial_status, negative_prefix, negative_suffix, positive_prefix, positive_suffix, complex_affix):
                if trial.getIndex() > best_index:
                    best_index = trial.getIndex()
                    best = digits
                    best_status = trial_status
            else:
                best_error = max(best_error, trial.getErrorIndex())
        if best is None:
            cursor.setErrorIndex(best_error)
            return None
        cursor.setIndex(best_index)
        cursor.setErrorIndex(-1)
        status.update(best_status)
        return best

    def _compare_affix(self, affix, text, position, complex_affix):
        if complex_affix:
            return self._compare_complex_affix(affix, text, position)
        return _compare_simple_affix(affix, text, position)

    def _compare_complex_affix(self, pattern, text, position):
        start = position
        index = 0
        while index < len(pattern) and position >= 0:
            character = pattern[index]
            index += 1
            if character == _QUOTE:
                while True:
                    closing = pattern.find(_QUOTE, index)
                    if closing == index:
                        position = self._match(_QUOTE, text, position)
                        index = closing + 1
                        break
                    if closing > index:
                        position = self._match_text(pattern[index:closing], text, position)
                        index = closing + 1
                        if index < len(pattern) and pattern[index] == _QUOTE:
                            position = self._match(_QUOTE, text, position)
                            index += 1
                        else:
                            break
                    else:
                        raise _exc('java.lang.RuntimeException')
                continue
            if character == _CURRENCY_SIGN:
                if index < len(pattern) and pattern[index] == _CURRENCY_SIGN:
                    index += 1
                    if index < len(pattern) and pattern[index] == _CURRENCY_SIGN:
                        index += 1
                position = self._match_currency(text, position)
                continue
            if character == '%':
                position = self._match_text(self._symbols.percent_string, text, position)
            elif character == _PATTERN_PER_MILLE:
                position = self._match_text(self._symbols.perMill, text, position)
            elif character == '-':
                position = self._match_text(self._symbols.minus_string, text, position)
            else:
                position = self._match(character, text, position)
        return position - start if position >= 0 else -1

    def _match_currency(self, text, position):
        if position < 0:
            return -1
        symbols = self._symbols
        best = -1
        for candidate in (symbols.currencySymbol, symbols.intlCurrencySymbol):
            units = utf16(candidate)
            if units and text.startswith(units, position):
                best = max(best, position + len(units))
        code = text[position:position + 3]
        if len(code) == 3 and code.isupper() and code.isalpha():
            try:
                Currency.getInstance(code)
                best = max(best, position + 3)
            except IllegalArgumentException:
                pass
        return best

    def _match_text(self, affix, text, position):
        for character in affix:
            position = self._match(character, text, position)
            if position < 0:
                return -1
        return position

    def _match(self, character, text, position):
        if position < 0:
            return position
        if character in _PATTERN_WHITE_SPACE or character in _UNICODE_WHITE_SPACE:
            before = position
            position = _skip(text, position, _PATTERN_WHITE_SPACE | _UNICODE_WHITE_SPACE)
            if position == before:
                return -1
            return position
        while position < len(text) and text[position] in _BIDI_MARKS:
            position += 1
        if position < len(text) and _sign_equal(text[position], character):
            return position + 1
        if character in _BIDI_MARKS:
            return position
        return -1

    def _match_digit(self, text, position, characters):
        for value in range(10):
            if text.startswith(characters[value], position):
                return 1, value
        value = unicodedata.decimal(text[position], -1)
        if value >= 0:
            return 1, value
        return 0, -1

    def _subparse(self, text, cursor, digits, status, negative_prefix, negative_suffix, positive_prefix, positive_suffix, complex_affix=False):
        position = cursor.getIndex()
        origin = cursor.getIndex()
        if self._format_width > 0 and self._pad_position == _PAD_BEFORE_PREFIX:
            position = self._skip_padding(text, position)
        positive_match = self._compare_affix(positive_prefix, text, position, complex_affix)
        negative_match = self._compare_affix(negative_prefix, text, position, complex_affix)
        if positive_match >= 0 and negative_match >= 0:
            if positive_match > negative_match:
                negative_match = -1
            elif negative_match > positive_match:
                positive_match = -1
        if positive_match >= 0:
            position += positive_match
        elif negative_match >= 0:
            position += negative_match
        else:
            cursor.setErrorIndex(position)
            return False
        if self._format_width > 0 and self._pad_position == _PAD_AFTER_PREFIX:
            position = self._skip_padding(text, position)
        status['infinite'] = False
        infinity = utf16(self._symbols.infinity)
        if infinity and text.startswith(infinity, position):
            position += len(infinity)
            status['infinite'] = True
        else:
            digits.decimal_at = digits.count = 0
            digits.digits = []
            decimal_mark = utf16(self._decimal_string())
            grouping = utf16(self._grouping_string())
            exponent_separator = utf16(self._symbols.exponentialSeparator)
            saw_decimal = saw_grouping = saw_digit = False
            exponent = 0
            if decimal_mark in _DOT_EQUIVALENTS:
                decimal_equivalents = _DOT_EQUIVALENTS
            elif decimal_mark in _COMMA_EQUIVALENTS:
                decimal_equivalents = _COMMA_EQUIVALENTS
            else:
                decimal_equivalents = frozenset()
            digit_count = 0
            backup = -1
            characters = self._digits()
            while position < len(text):
                matched, value = self._match_digit(text, position, characters)
                if matched > 0:
                    position += matched
                    backup = -1
                    saw_digit = True
                    if value == 0 and digits.count == 0:
                        if not saw_decimal:
                            continue
                        digits.decimal_at -= 1
                    else:
                        digit_count += 1
                        digits.append(chr(value + 48))
                        if not saw_decimal:
                            digits.decimal_at += 1
                    continue
                if decimal_mark and text.startswith(decimal_mark, position):
                    if self.parseIntegerOnly or saw_decimal:
                        break
                    digits.decimal_at = digit_count
                    saw_decimal = True
                    position += len(decimal_mark)
                    continue
                if self._grouping_used and grouping and text.startswith(grouping, position):
                    if saw_decimal:
                        break
                    backup = position
                    position += len(grouping)
                    saw_grouping = True
                    continue
                character = text[position]
                if not saw_decimal and character in decimal_equivalents:
                    if self.parseIntegerOnly:
                        break
                    digits.decimal_at = digit_count
                    decimal_mark = character
                    saw_decimal = True
                    position += 1
                    continue
                if self._grouping_used and not saw_grouping and character in _DEFAULT_GROUPING:
                    if saw_decimal:
                        break
                    grouping = character
                    backup = position
                    position += 1
                    saw_grouping = True
                    continue
                if exponent_separator and text[position:position + len(exponent_separator)].lower() == exponent_separator.lower():
                    negative_exponent = False
                    cursor_position = position + len(exponent_separator)
                    if cursor_position < len(text):
                        plus = utf16(self._plus_string())
                        minus = utf16(self._symbols.minus_string)
                        if plus and text.startswith(plus, cursor_position):
                            cursor_position += len(plus)
                        elif minus and text.startswith(minus, cursor_position):
                            cursor_position += len(minus)
                            negative_exponent = True
                    exponent_digits = []
                    while cursor_position < len(text):
                        matched, value = self._match_digit(text, cursor_position, characters)
                        if matched <= 0:
                            break
                        exponent_digits.append(value)
                        cursor_position += matched
                    if exponent_digits:
                        if len(exponent_digits) > 10:
                            if negative_exponent:
                                status['underflow'] = True
                            else:
                                status['infinite'] = True
                        else:
                            exponent = int(''.join(str(value) for value in exponent_digits))
                            if negative_exponent:
                                exponent = -exponent
                        position = cursor_position
                    break
                break
            if backup != -1:
                position = backup
            if not saw_decimal:
                digits.decimal_at = digit_count
            exponent += digits.decimal_at
            if exponent < -_PARSE_MAX_DIGITS:
                status['underflow'] = True
            elif exponent > _PARSE_MAX_DIGITS:
                status['infinite'] = True
            else:
                digits.decimal_at = exponent
            if not saw_digit and digit_count == 0:
                cursor.setIndex(origin)
                cursor.setErrorIndex(origin)
                return False
        if self._format_width > 0 and self._pad_position == _PAD_BEFORE_SUFFIX:
            position = self._skip_padding(text, position)
        if positive_match >= 0:
            positive_match = self._compare_affix(positive_suffix, text, position, complex_affix)
        if negative_match >= 0:
            negative_match = self._compare_affix(negative_suffix, text, position, complex_affix)
        if positive_match >= 0 and negative_match >= 0:
            if positive_match > negative_match:
                negative_match = -1
            elif negative_match > positive_match:
                positive_match = -1
        if (positive_match >= 0) == (negative_match >= 0):
            cursor.setErrorIndex(position)
            return False
        position += positive_match if positive_match >= 0 else negative_match
        if self._format_width > 0 and self._pad_position == _PAD_AFTER_SUFFIX:
            position = self._skip_padding(text, position)
        cursor.setIndex(position)
        status['positive'] = positive_match >= 0
        if cursor.getIndex() == origin:
            cursor.setErrorIndex(position)
            return False
        return True

    def _append_affix_pattern(self, result, negative, prefix, localized):
        if prefix:
            pattern = self._neg_prefix_pattern if negative else self._pos_prefix_pattern
        else:
            pattern = self._neg_suffix_pattern if negative else self._pos_suffix_pattern
        if pattern is None:
            if prefix:
                affix = self._negative_prefix if negative else self._positive_prefix
            else:
                affix = self._negative_suffix if negative else self._positive_suffix
            result.append(_QUOTE)
            for character in affix:
                if character == _QUOTE:
                    result.append(character)
                result.append(character)
            result.append(_QUOTE)
            return
        if not localized:
            result.append(pattern)
            return
        symbols = self._symbols
        specials = (symbols.zeroDigit, symbols.groupingSeparator, symbols.decimalSeparator, symbols.percent, symbols.perMill, symbols.digit,
                    symbols.patternSeparator, symbols.minusSign, symbols.padEscape, '@')
        index = 0
        while index < len(pattern):
            character = pattern[index]
            if character == '%':
                character = symbols.percent
            elif character == _PATTERN_PER_MILLE:
                character = symbols.perMill
            elif character == '-':
                character = symbols.minusSign
            elif character == _QUOTE:
                closing = pattern.find(_QUOTE, index + 1)
                if closing < 0:
                    raise _exc('java.lang.IllegalStateException', 'Malformed affix pattern: ' + pattern)
                result.append(pattern[index:closing + 1])
                index = closing + 1
                continue
            if character in specials and character not in (symbols.percent, symbols.perMill, symbols.minusSign):
                result.append(_QUOTE + character + _QUOTE)
            else:
                result.append(character)
            index += 1

    def _to_pattern(self, localized):
        symbols = self._symbols
        result = []
        zero = symbols.zeroDigit if localized else '0'
        digit = symbols.digit if localized else '#'
        significant = self._use_significant
        significant_digit = '@'
        group = symbols.groupingSeparator if localized else ','
        rounding_digits = None
        rounding_position = 0
        pad_position = self._pad_position if self._format_width > 0 else -1
        pad_spec = ((symbols.padEscape if localized else '*') + self._pad) if self._format_width > 0 else None
        if self._increment is not None:
            sign, digits_tuple, exponent = self._increment.as_tuple()
            scale = max(0, -exponent)
            rounding_digits = str(int(self._increment.scaleb(scale)))
            rounding_position = len(rounding_digits) - scale
        for part in range(2):
            if pad_position == _PAD_BEFORE_PREFIX:
                result.append(pad_spec)
            self._append_affix_pattern(result, part != 0, True, localized)
            if pad_position == _PAD_AFTER_PREFIX:
                result.append(pad_spec)
            grouping = max(0, self._grouping_size) if self._grouping_used else 0
            if grouping > 0 and self._grouping_size2 > 0 and self._grouping_size2 != self._grouping_size:
                grouping += self._grouping_size2
            if significant:
                minimum = self._min_significant
                maximum = maximum_significant = self._max_significant
            else:
                minimum = self._min_int
                maximum = self._max_int
                maximum_significant = 0
            if self._use_exponent:
                if maximum > _MAX_SCIENTIFIC_INTEGER_DIGITS:
                    maximum = 1
            elif significant:
                maximum = max(maximum, grouping + 1)
            else:
                maximum = max(grouping, self._min_int, rounding_position) + 1
            body = []
            for place in range(maximum, 0, -1):
                if not self._use_exponent and place < maximum and self._grouping_position(place):
                    body.append(group)
                if significant:
                    body.append(significant_digit if maximum_significant >= place > maximum_significant - minimum else digit)
                else:
                    if rounding_digits is not None:
                        offset = rounding_position - place
                        if 0 <= offset < len(rounding_digits):
                            body.append(chr(ord(rounding_digits[offset]) - 48 + ord(zero)))
                            continue
                    body.append(zero if place <= minimum else digit)
            if not significant:
                if self._max_frac > 0 or self._decimal_always:
                    body.append(symbols.decimalSeparator if localized else '.')
                offset = rounding_position
                for place in range(self._max_frac):
                    if rounding_digits is not None and offset < len(rounding_digits):
                        body.append(zero if offset < 0 else chr(ord(rounding_digits[offset]) - 48 + ord(zero)))
                        offset += 1
                        continue
                    body.append(zero if place < self._min_frac else digit)
            if self._use_exponent:
                body.append(symbols.exponentialSeparator if localized else 'E')
                if self._exponent_sign_always:
                    body.append(strip_markers(symbols.plus_string, '+') if localized else '+')
                body.append(zero * self._min_exponent_digits)
            text = ''.join(body)
            if pad_spec is not None and not self._use_exponent:
                affixes = (len(self._positive_prefix) + len(self._positive_suffix)) if part == 0 else (len(self._negative_prefix) + len(self._negative_suffix))
                add = self._format_width - len(text) - affixes
                while add > 0:
                    text = digit + text
                    maximum += 1
                    add -= 1
                    if add > 1 and self._grouping_position(maximum):
                        text = group + text
                        add -= 1
            result.append(text)
            if pad_position == _PAD_BEFORE_SUFFIX:
                result.append(pad_spec)
            self._append_affix_pattern(result, part != 0, False, localized)
            if pad_position == _PAD_AFTER_SUFFIX:
                result.append(pad_spec)
            if part == 0:
                if self._neg_suffix_pattern is None and self._pos_suffix_pattern is None:
                    same_suffix = self._negative_suffix == self._positive_suffix
                else:
                    same_suffix = self._neg_suffix_pattern == self._pos_suffix_pattern
                if self._neg_prefix_pattern is None and self._pos_prefix_pattern is None:
                    same_prefix = self._negative_prefix == '-' + self._positive_prefix
                else:
                    same_prefix = self._pos_prefix_pattern is not None and self._neg_prefix_pattern == '-' + self._pos_prefix_pattern
                if same_suffix and same_prefix:
                    break
                result.append(symbols.patternSeparator if localized else ';')
        return ''.join(result)

    def toPattern(self):
        return self._to_pattern(False)

    def toLocalizedPattern(self):
        return self._to_pattern(True)

    def applyPattern(self, pattern):
        if pattern is None:
            raise _exc('java.lang.NullPointerException')
        self._apply(str(pattern), False)
        self._sync_fields()

    def applyLocalizedPattern(self, pattern):
        if pattern is None:
            raise _exc('java.lang.NullPointerException')
        self._apply(str(pattern), True)
        self._sync_fields()

    def getDecimalFormatSymbols(self):
        return self._symbols.clone()

    def setDecimalFormatSymbols(self, symbols):
        if symbols is None:
            raise _exc('java.lang.NullPointerException')
        self._symbols = symbols.clone()
        self._expand_affixes()

    def getPositivePrefix(self):
        return self._positive_prefix

    def setPositivePrefix(self, value):
        self._positive_prefix = value
        self._pos_prefix_pattern = None

    def getNegativePrefix(self):
        return self._negative_prefix

    def setNegativePrefix(self, value):
        self._negative_prefix = value
        self._neg_prefix_pattern = None

    def getPositiveSuffix(self):
        return self._positive_suffix

    def setPositiveSuffix(self, value):
        self._positive_suffix = value
        self._pos_suffix_pattern = None

    def getNegativeSuffix(self):
        return self._negative_suffix

    def setNegativeSuffix(self, value):
        self._negative_suffix = value
        self._neg_suffix_pattern = None

    def getMultiplier(self):
        return self._multiplier

    def setMultiplier(self, value):
        value = int(value)
        if value == 0:
            raise IllegalArgumentException('Bad multiplier: %d' % value)
        self._multiplier = value

    def getGroupingSize(self):
        return self._grouping_size

    def setGroupingSize(self, value):
        self._grouping_size = ((int(value) + 128) & 0xff) - 128

    def isGroupingUsed(self):
        return self._grouping_used

    def setGroupingUsed(self, value):
        self._grouping_used = bool(value)
        self.groupingUsed = self._grouping_used

    def isDecimalSeparatorAlwaysShown(self):
        return self._decimal_always

    def setDecimalSeparatorAlwaysShown(self, value):
        self._decimal_always = bool(value)

    def isParseBigDecimal(self):
        return self._parse_big_decimal

    def setParseBigDecimal(self, value):
        self._parse_big_decimal = bool(value)

    def setParseIntegerOnly(self, value):
        self.parseIntegerOnly = bool(value)

    def setMaximumIntegerDigits(self, value):
        self._icu_set_max_int(value)
        self._sync_fields()

    def setMinimumIntegerDigits(self, value):
        self._icu_set_min_int(value)
        self._sync_fields()

    def setMaximumFractionDigits(self, value):
        self._icu_set_max_frac(value)
        self._reset_actual_rounding()
        self._sync_fields()

    def setMinimumFractionDigits(self, value):
        self._icu_set_min_frac(value)
        self._sync_fields()

    def getCurrency(self):
        return self._symbols.currency

    def setCurrency(self, currency):
        if currency is None:
            raise _exc('java.lang.NullPointerException')
        self._symbols.setCurrency(currency)
        if self._currency_signs != _SIGN_NONE:
            digits = currency.getDefaultFractionDigits()
            if digits >= 0:
                self._icu_set_min_frac(digits)
                self._icu_set_max_frac(digits)
                self._reset_actual_rounding()
                self._sync_fields()
        self._expand_affixes()

    def getRoundingMode(self):
        return self._rounding_mode_object

    def setRoundingMode(self, mode):
        if mode is None:
            raise _exc('java.lang.NullPointerException')
        self._rounding_mode_object = mode
        self._rounding_mode = mode.ordinal()
        self._reset_actual_rounding()

    def hashCode(self):
        return jcollections._int32(NumberFormat.hashCode(self) * 37 + jcollections.jhash(self.getPositivePrefix()))

    def equals(self, other):
        if other is None:
            return False
        if self is other:
            return True
        if not isinstance(other, DecimalFormat):
            return False
        return (self._max_int == other._max_int and self._min_int == other._min_int and self._max_frac == other._max_frac and self._min_frac == other._min_frac
                and self._grouping_used == other._grouping_used and self.parseIntegerOnly == other.parseIntegerOnly
                and self._currency_signs == other._currency_signs and self._multiplier == other._multiplier and self._grouping_size == other._grouping_size
                and self._grouping_size2 == other._grouping_size2 and self._decimal_always == other._decimal_always
                and self._use_exponent == other._use_exponent and (not self._use_exponent or self._min_exponent_digits == other._min_exponent_digits)
                and self._use_significant == other._use_significant
                and (not self._use_significant or (self._min_significant == other._min_significant and self._max_significant == other._max_significant))
                and self._symbols.equals(other._symbols) and self._increment == other._increment and self._rounding_mode == other._rounding_mode)

    def clone(self):
        copy = NumberFormat.clone(self)
        copy._symbols = self._symbols.clone()
        return copy


def _truncate(value, divisor):
    quotient = abs(value) // abs(divisor)
    return quotient if (value >= 0) == (divisor > 0) else -quotient


def _pattern_error(message, pattern):
    raise IllegalArgumentException(message + ' in pattern "' + pattern + '"')


def _next_double(value, positive):
    return math.nextafter(value, math.inf if positive else -math.inf)


def _parse_limit(text):
    from onegram.emulation.java_lang_core import Double
    return float(Double.parseDouble(text))


def _ieee_remainder(value, divisor):
    return math.remainder(value, divisor)


@java_class('java.text.ChoiceFormat')
class ChoiceFormat(NumberFormat):
    def __init__(self, *arguments):
        NumberFormat.__init__(self)
        if len(arguments) == 1:
            self.applyPattern(arguments[0])
        else:
            self.setChoices(arguments[0], arguments[1])

    def applyPattern(self, pattern):
        segments = [[], []]
        limits = []
        formats = []
        part = 0
        start_value = 0.0
        old_start = math.nan
        in_quote = False
        index = 0
        while index < len(pattern):
            character = pattern[index]
            if character == _QUOTE:
                if index + 1 < len(pattern) and pattern[index + 1] == character:
                    segments[part].append(character)
                    index += 1
                else:
                    in_quote = not in_quote
            elif in_quote:
                segments[part].append(character)
            elif character in '<#\u2264':
                if not segments[0]:
                    raise IllegalArgumentException('Each interval must contain a number before a format')
                text = ''.join(segments[0])
                if text == '\u221e':
                    start_value = math.inf
                elif text == '-\u221e':
                    start_value = -math.inf
                else:
                    start_value = _parse_limit(text)
                if character == '<' and not math.isinf(start_value):
                    start_value = _next_double(start_value, True)
                if start_value <= old_start:
                    raise IllegalArgumentException('Incorrect order of intervals, must be in ascending order')
                segments[0] = []
                part = 1
            elif character == '|':
                limits.append(start_value)
                formats.append(''.join(segments[1]))
                old_start = start_value
                segments[1] = []
                part = 0
            else:
                segments[part].append(character)
            index += 1
        if part == 1:
            limits.append(start_value)
            formats.append(''.join(segments[1]))
        self._limits = limits
        self._formats = formats

    def toPattern(self):
        result = []
        for index, limit in enumerate(self._limits):
            if index:
                result.append('|')
            less = _next_double(limit, False)
            less_or_equal = abs(_ieee_remainder(limit, 1.0))
            try_less = abs(_ieee_remainder(less, 1.0))
            if less_or_equal < try_less:
                result.append(jcollections._double_string(limit))
                result.append('#')
            else:
                if limit == math.inf:
                    result.append('\u221e')
                elif limit == -math.inf:
                    result.append('-\u221e')
                else:
                    result.append(jcollections._double_string(less))
                result.append('<')
            text = self._formats[index]
            quote = any(character in text for character in '<#\u2264|')
            if quote:
                result.append(_QUOTE)
            result.append(text.replace(_QUOTE, _QUOTE * 2))
            if quote:
                result.append(_QUOTE)
        return ''.join(result)

    def setChoices(self, limits, formats):
        if len(limits) != len(formats):
            raise IllegalArgumentException('Array and limit arrays must be of the same length.')
        self._limits = [float(value) for value in limits]
        self._formats = [jcollections.jstr(value) for value in formats]

    def getLimits(self):
        return jvm.array_type('double')(list(self._limits))

    def getFormats(self):
        return jvm.array_type('java.lang.Object')(list(self._formats))

    def format_long(self, value, buffer, position):
        return self.format_double(float(value), buffer, position)

    def format_double(self, number, buffer, position):
        index = 0
        while index < len(self._limits):
            if not number >= self._limits[index]:
                break
            index += 1
        index -= 1
        if index < 0:
            index = 0
        return buffer.append(self._formats[index])

    def parse(self, text, *position):
        if not position:
            return NumberFormat.parse(self, text)
        status = position[0]
        units = utf16(text)
        start = status.index
        furthest = start
        best = math.nan
        for index, candidate in enumerate(self._formats):
            candidate_units = utf16(candidate)
            if units.startswith(candidate_units, start):
                status.index = start + len(candidate_units)
                if status.index > furthest:
                    furthest = status.index
                    best = self._limits[index]
                    if furthest == len(units):
                        break
        status.index = furthest
        if status.index == start:
            status.errorIndex = furthest
        return best

    @staticmethod
    def nextDouble(value, *positive):
        return _next_double(float(value), positive[0] if positive else True)

    @staticmethod
    def previousDouble(value):
        return _next_double(float(value), False)

    def hashCode(self):
        result = len(self._limits)
        if self._formats:
            result ^= jcollections.jhash(self._formats[-1])
        return jcollections._int32(result)

    def equals(self, other):
        if other is None:
            return False
        if self is other:
            return True
        if type(self) is not type(other):
            return False
        return self._limits == other._limits and self._formats == other._formats

    def clone(self):
        copy = NumberFormat.clone(self)
        copy._limits = list(self._limits)
        copy._formats = list(self._formats)
        return copy

