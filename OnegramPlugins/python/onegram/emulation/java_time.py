import re
import threading
import time

from onegram import jcollections, jvm
from onegram.emulation import java_civil, java_lang
from onegram.emulation.java_io import Serializable
from onegram.emulation.java_lang_core import Comparable, Enum, String, define_enum
from onegram.jvm import JavaObject, java_class, java_interface

_LONG_MIN = -9223372036854775808
_LONG_MAX = 9223372036854775807
_INT_MIN = -2147483648
_INT_MAX = 2147483647
_YEAR_MIN = -999999999
_YEAR_MAX = 999999999
HOURS_PER_DAY = 24
MINUTES_PER_HOUR = 60
MINUTES_PER_DAY = 1440
SECONDS_PER_MINUTE = 60
SECONDS_PER_HOUR = 3600
SECONDS_PER_DAY = 86400
MILLIS_PER_DAY = 86400000
MICROS_PER_DAY = 86400000000
NANOS_PER_SECOND = 1000000000
NANOS_PER_MINUTE = 60000000000
NANOS_PER_HOUR = 3600000000000
NANOS_PER_DAY = 86400000000000
_DAYS_0000_TO_1970 = 719528
_SECONDS_PER_10000_YEARS = 146097 * 25 * 86400
_SECONDS_0000_TO_1970 = (146097 * 5 - (30 * 365 + 7)) * 86400
_INSTANT_MIN_SECOND = -31557014167219200
_INSTANT_MAX_SECOND = 31556889864403199
_EPOCH_DAY_MIN = -365243219162
_EPOCH_DAY_MAX = 365241780471


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _arithmetic(message):
    return java_lang.ArithmeticException(message)


def _long(value):
    if value < _LONG_MIN or value > _LONG_MAX:
        raise _arithmetic('long overflow')
    return value


def _add(left, right):
    return _long(left + right)


def _sub(left, right):
    return _long(left - right)


def _mul(left, right):
    return _long(left * right)


def _int(value):
    if value < _INT_MIN or value > _INT_MAX:
        raise _arithmetic('integer overflow')
    return value


def _wrap64(value):
    value &= 0xffffffffffffffff
    return value - (1 << 64) if value >> 63 else value


def _int32(value):
    return jcollections._int32(value)


def _long_hash(value):
    value &= 0xffffffffffffffff
    return _int32(value ^ (value >> 32))


def _rotate_left(value, distance):
    value &= 0xffffffff
    return _int32((value << distance) | (value >> (32 - distance)))


def _tdiv(left, right):
    quotient = abs(left) // abs(right)
    return quotient if (left < 0) == (right < 0) else -quotient


def _tmod(left, right):
    return left - right * _tdiv(left, right)


def _compare(left, right):
    return -1 if left < right else (1 if left > right else 0)


def _number(value):
    if value is None:
        raise _exc('java.lang.NullPointerException')
    return int(jvm.unwrap(value))


def _integral(value):
    value = jvm.unwrap(value)
    return isinstance(value, int) and not isinstance(value, bool)


def _require(value, name):
    if value is None:
        raise _exc('java.lang.NullPointerException', name)
    return value


def _class_name(value):
    java = getattr(type(value), '__javaclass__', None)
    if java is not None:
        return java.getName()
    return type(value).__module__ + '.' + type(value).__name__


def _text(value):
    return jcollections.jstr(value)


def _query_from(query, temporal):
    return jcollections._call(query, temporal, method='queryFrom')


def _adjust_into(adjuster, temporal):
    return jcollections._call(adjuster, temporal, method='adjustInto')


def _is_one_of(value, *candidates):
    return any(value is candidate for candidate in candidates)


def _unmodifiable_list(values):
    return jcollections.UnmodifiableList(jcollections.ArrayList(list(values)))


def _format_module():
    from onegram.emulation import java_time_format
    return java_time_format


def _unable(kind, temporal, cause=None):
    message = 'Unable to obtain %s from TemporalAccessor: %s of type %s' % (kind, _text(temporal), _class_name(temporal))
    return DateTimeException(message, cause) if cause is not None else DateTimeException(message)


@java_class('java.time.DateTimeException')
class DateTimeException(java_lang.RuntimeException):
    java_name = 'java.time.DateTimeException'


@java_class('java.time.temporal.UnsupportedTemporalTypeException')
class UnsupportedTemporalTypeException(DateTimeException):
    java_name = 'java.time.temporal.UnsupportedTemporalTypeException'


@java_class('java.time.zone.ZoneRulesException')
class ZoneRulesException(DateTimeException):
    java_name = 'java.time.zone.ZoneRulesException'


def _unsupported_field(field):
    return UnsupportedTemporalTypeException('Unsupported field: ' + _text(field))


def _unsupported_unit(unit):
    return UnsupportedTemporalTypeException('Unsupported unit: ' + _text(unit))


def _invalid_get(field):
    return UnsupportedTemporalTypeException("Invalid field '%s' for get() method, use getLong() instead" % _text(field))


@java_interface('java.time.temporal.TemporalAccessor')
class TemporalAccessor(JavaObject):
    def isSupported(self, field):
        raise _exc('java.lang.AbstractMethodError', 'java.time.temporal.TemporalAccessor.isSupported')

    def range(self, field):
        if isinstance(field, ChronoField):
            if self.isSupported(field):
                return field.range()
            raise _unsupported_field(field)
        _require(field, 'field')
        return field.rangeRefinedBy(self)

    def get(self, field):
        value_range = self.range(field)
        if not value_range.isIntValue():
            raise UnsupportedTemporalTypeException('Invalid field %s for get() method, use getLong() instead' % _text(field))
        value = self.getLong(field)
        if not value_range.isValidValue(value):
            raise DateTimeException('Invalid value for %s (valid values %s): %d' % (_text(field), value_range.toString(), value))
        return int(value)

    def getLong(self, field):
        raise _exc('java.lang.AbstractMethodError', 'java.time.temporal.TemporalAccessor.getLong')

    def query(self, query):
        if query is TemporalQueries.ZONE_ID or query is TemporalQueries.CHRONO or query is TemporalQueries.PRECISION:
            return None
        return _query_from(query, self)


@java_interface('java.time.temporal.Temporal')
class Temporal(TemporalAccessor):
    def isSupported(self, field_or_unit):
        raise _exc('java.lang.AbstractMethodError', 'java.time.temporal.Temporal.isSupported')

    def _with(self, *arguments):
        if len(arguments) == 1:
            return _adjust_into(arguments[0], self)
        raise _exc('java.lang.AbstractMethodError', 'java.time.temporal.Temporal.with')

    def plus(self, *arguments):
        if len(arguments) == 1:
            return _require(arguments[0], 'amount').addTo(self)
        raise _exc('java.lang.AbstractMethodError', 'java.time.temporal.Temporal.plus')

    def minus(self, *arguments):
        if len(arguments) == 1:
            return _require(arguments[0], 'amount').subtractFrom(self)
        amount, unit = _number(arguments[0]), arguments[1]
        if amount == _LONG_MIN:
            return self.plus(_LONG_MAX, unit).plus(1, unit)
        return self.plus(-amount, unit)

    def until(self, end, unit):
        raise _exc('java.lang.AbstractMethodError', 'java.time.temporal.Temporal.until')


@java_interface('java.time.temporal.TemporalAdjuster')
class TemporalAdjuster(JavaObject):
    __java_isinstance__ = staticmethod(lambda value: callable(value) or hasattr(type(value), 'adjustInto'))

    def adjustInto(self, temporal):
        raise _exc('java.lang.AbstractMethodError', 'java.time.temporal.TemporalAdjuster.adjustInto')


@java_interface('java.time.temporal.TemporalAmount')
class TemporalAmount(JavaObject):
    def get(self, unit):
        raise _exc('java.lang.AbstractMethodError', 'java.time.temporal.TemporalAmount.get')

    def getUnits(self):
        raise _exc('java.lang.AbstractMethodError', 'java.time.temporal.TemporalAmount.getUnits')

    def addTo(self, temporal):
        raise _exc('java.lang.AbstractMethodError', 'java.time.temporal.TemporalAmount.addTo')

    def subtractFrom(self, temporal):
        raise _exc('java.lang.AbstractMethodError', 'java.time.temporal.TemporalAmount.subtractFrom')


@java_interface('java.time.temporal.TemporalField')
class TemporalField(JavaObject):
    def getDisplayName(self, locale):
        _require(locale, 'locale')
        return self.toString()

    def resolve(self, field_values, partial_temporal, resolver_style):
        return None


@java_interface('java.time.temporal.TemporalUnit')
class TemporalUnit(JavaObject):
    def isSupportedBy(self, temporal):
        if isinstance(temporal, LocalTime):
            return self.isTimeBased()
        if isinstance(temporal, ChronoLocalDate):
            return self.isDateBased()
        if isinstance(temporal, (ChronoLocalDateTime, ChronoZonedDateTime)):
            return True
        try:
            temporal.plus(1, self)
            return True
        except UnsupportedTemporalTypeException:
            return False
        except java_lang.RuntimeException:
            try:
                temporal.plus(-1, self)
                return True
            except java_lang.RuntimeException:
                return False


@java_interface('java.time.temporal.TemporalQuery')
class TemporalQuery(JavaObject):
    __java_isinstance__ = staticmethod(lambda value: callable(value) or hasattr(type(value), 'queryFrom'))

    def queryFrom(self, temporal):
        raise _exc('java.lang.AbstractMethodError', 'java.time.temporal.TemporalQuery.queryFrom')


setattr(Temporal, 'with', lambda self, *arguments: self._with(*arguments))


@java_class('java.time.temporal.ValueRange')
class ValueRange(Serializable):
    def __init__(self, min_smallest, min_largest, max_smallest, max_largest):
        self._min_smallest = min_smallest
        self._min_largest = min_largest
        self._max_smallest = max_smallest
        self._max_largest = max_largest

    @staticmethod
    def of(*arguments):
        values = [_number(value) for value in arguments]
        if len(values) == 2:
            minimum, maximum = values
            if minimum > maximum:
                raise _exc('java.lang.IllegalArgumentException', 'Minimum value must be less than maximum value')
            return ValueRange(minimum, minimum, maximum, maximum)
        if len(values) == 3:
            minimum, max_smallest, max_largest = values
            if minimum > max_smallest:
                raise _exc('java.lang.IllegalArgumentException', 'Minimum value must be less than smallest maximum value')
            return ValueRange.of(minimum, minimum, max_smallest, max_largest)
        min_smallest, min_largest, max_smallest, max_largest = values
        if min_smallest > min_largest:
            raise _exc('java.lang.IllegalArgumentException', 'Smallest minimum value must be less than largest minimum value')
        if max_smallest > max_largest:
            raise _exc('java.lang.IllegalArgumentException', 'Smallest maximum value must be less than largest maximum value')
        if min_largest > max_largest:
            raise _exc('java.lang.IllegalArgumentException', 'Minimum value must be less than maximum value')
        if min_smallest > max_smallest:
            raise _exc('java.lang.IllegalArgumentException', 'Minimum value must be less than maximum value')
        return ValueRange(min_smallest, min_largest, max_smallest, max_largest)

    def isFixed(self):
        return self._min_smallest == self._min_largest and self._max_smallest == self._max_largest

    def getMinimum(self):
        return self._min_smallest

    def getLargestMinimum(self):
        return self._min_largest

    def getSmallestMaximum(self):
        return self._max_smallest

    def getMaximum(self):
        return self._max_largest

    def isIntValue(self):
        return self._min_smallest >= _INT_MIN and self._max_largest <= _INT_MAX

    def isValidValue(self, value):
        return self._min_smallest <= value <= self._max_largest

    def isValidIntValue(self, value):
        return self.isIntValue() and self.isValidValue(value)

    def _message(self, field, value):
        if field is not None:
            return 'Invalid value for %s (valid values %s): %d' % (_text(field), self.toString(), value)
        return 'Invalid value (valid values %s): %d' % (self.toString(), value)

    def checkValidValue(self, value, field):
        value = _number(value)
        if not self._min_smallest <= value <= self._max_largest:
            raise DateTimeException(self._message(field, value))
        return value

    def checkValidIntValue(self, value, field):
        value = _number(value)
        if not (self._min_smallest >= _INT_MIN and self._max_largest <= _INT_MAX and self._min_smallest <= value <= self._max_largest):
            raise DateTimeException(self._message(field, value))
        return value

    def equals(self, other):
        return other is self or (isinstance(other, ValueRange) and self._min_smallest == other._min_smallest and
                                 self._min_largest == other._min_largest and self._max_smallest == other._max_smallest and
                                 self._max_largest == other._max_largest)

    def hashCode(self):
        def signed_shift(value, distance):
            return _wrap64(value) >> distance

        value = _wrap64(self._min_smallest + _wrap64(self._min_largest << 16) + signed_shift(self._min_largest, 48) +
                        _wrap64(self._max_smallest << 32) + signed_shift(self._max_smallest, 32) + _wrap64(self._max_largest << 48) +
                        signed_shift(self._max_largest, 16))
        return _long_hash(value)

    def toString(self):
        text = str(self._min_smallest)
        if self._min_smallest != self._min_largest:
            text += '/' + str(self._min_largest)
        text += ' - ' + str(self._max_smallest)
        if self._max_smallest != self._max_largest:
            text += '/' + str(self._max_largest)
        return text


_DURATION_PATTERN = re.compile(r'([-+]?)P(?:([-+]?[0-9]+)D)?(T(?:([-+]?[0-9]+)H)?(?:([-+]?[0-9]+)M)?(?:([-+]?[0-9]+)(?:[.,]([0-9]{0,9}))?S)?)?',
                               re.IGNORECASE | re.ASCII)
_PERIOD_PATTERN = re.compile(r'([-+]?)P(?:([-+]?[0-9]+)Y)?(?:([-+]?[0-9]+)M)?(?:([-+]?[0-9]+)W)?(?:([-+]?[0-9]+)D)?', re.IGNORECASE | re.ASCII)


def _parse_long(text):
    value = int(text)
    if value < _LONG_MIN or value > _LONG_MAX:
        raise java_lang.NumberFormatException('For input string: "%s"' % text)
    return value


def _parse_int(text):
    value = int(text)
    if value < _INT_MIN or value > _INT_MAX:
        raise java_lang.NumberFormatException('For input string: "%s"' % text)
    return value


def _parse_error(message, text, cause=None):
    error = _format_module().DateTimeParseException(message, text, 0)
    if cause is not None:
        error.initCause(cause)
    return error


@java_class('java.time.Duration')
class Duration(TemporalAmount, Comparable, Serializable):
    def __init__(self, seconds, nanos):
        self._seconds = seconds
        self._nanos = nanos

    @staticmethod
    def _create(seconds, nanos):
        if seconds == 0 and nanos == 0:
            return Duration.ZERO
        return Duration(seconds, nanos)

    @staticmethod
    def ofDays(days):
        return Duration._create(_mul(_number(days), SECONDS_PER_DAY), 0)

    @staticmethod
    def ofHours(hours):
        return Duration._create(_mul(_number(hours), SECONDS_PER_HOUR), 0)

    @staticmethod
    def ofMinutes(minutes):
        return Duration._create(_mul(_number(minutes), SECONDS_PER_MINUTE), 0)

    @staticmethod
    def ofSeconds(seconds, *adjustment):
        seconds = _number(seconds)
        if not adjustment:
            return Duration._create(seconds, 0)
        nano_adjustment = _number(adjustment[0])
        total = _add(seconds, nano_adjustment // NANOS_PER_SECOND)
        return Duration._create(total, nano_adjustment % NANOS_PER_SECOND)

    @staticmethod
    def ofMillis(millis):
        millis = _number(millis)
        return Duration._create(millis // 1000, (millis % 1000) * 1000000)

    @staticmethod
    def ofNanos(nanos):
        nanos = _number(nanos)
        return Duration._create(nanos // NANOS_PER_SECOND, nanos % NANOS_PER_SECOND)

    @staticmethod
    def of(amount, unit):
        return Duration.ZERO.plus(amount, unit)

    @staticmethod
    def _from(amount):
        _require(amount, 'amount')
        duration = Duration.ZERO
        for unit in amount.getUnits():
            duration = duration.plus(amount.get(unit), unit)
        return duration

    @staticmethod
    def parse(text):
        _require(text, 'text')
        text = _text(text)
        match = _DURATION_PATTERN.fullmatch(text)
        if match is not None and match.group(3) != 'T':
            negate = match.group(1) == '-'
            day_match, hour_match, minute_match, second_match, fraction_match = match.group(2), match.group(4), match.group(5), match.group(6), match.group(7)
            if day_match is not None or hour_match is not None or minute_match is not None or second_match is not None:
                days = Duration._parse_number(text, day_match, SECONDS_PER_DAY, 'days')
                hours = Duration._parse_number(text, hour_match, SECONDS_PER_HOUR, 'hours')
                minutes = Duration._parse_number(text, minute_match, SECONDS_PER_MINUTE, 'minutes')
                seconds = Duration._parse_number(text, second_match, 1, 'seconds')
                negative_seconds = second_match is not None and second_match.startswith('-')
                nanos = Duration._parse_fraction(fraction_match, -1 if negative_seconds else 1)
                try:
                    total = _add(days, _add(hours, _add(minutes, seconds)))
                    result = Duration.ofSeconds(total, nanos)
                    return result.negated() if negate else result
                except java_lang.ArithmeticException as error:
                    raise _parse_error('Text cannot be parsed to a Duration: overflow', text, error)
        raise _parse_error('Text cannot be parsed to a Duration', text)

    @staticmethod
    def _parse_number(text, parsed, multiplier, error_text):
        if parsed is None:
            return 0
        try:
            return _mul(_parse_long(parsed), multiplier)
        except (java_lang.NumberFormatException, java_lang.ArithmeticException) as error:
            raise _parse_error('Text cannot be parsed to a Duration: ' + error_text, text, error)

    @staticmethod
    def _parse_fraction(parsed, negate):
        if not parsed:
            return 0
        return int((parsed + '000000000')[:9]) * negate

    @staticmethod
    def between(start_inclusive, end_exclusive):
        try:
            return Duration.ofNanos(start_inclusive.until(end_exclusive, ChronoUnit.NANOS))
        except (DateTimeException, java_lang.ArithmeticException):
            seconds = start_inclusive.until(end_exclusive, ChronoUnit.SECONDS)
            try:
                nanos = end_exclusive.getLong(ChronoField.NANO_OF_SECOND) - start_inclusive.getLong(ChronoField.NANO_OF_SECOND)
                if seconds > 0 and nanos < 0:
                    seconds += 1
                elif seconds < 0 and nanos > 0:
                    seconds -= 1
            except DateTimeException:
                nanos = 0
            return Duration.ofSeconds(seconds, nanos)

    def get(self, unit):
        if unit is ChronoUnit.SECONDS:
            return self._seconds
        if unit is ChronoUnit.NANOS:
            return self._nanos
        raise _unsupported_unit(unit)

    def getUnits(self):
        return _unmodifiable_list((ChronoUnit.SECONDS, ChronoUnit.NANOS))

    def isZero(self):
        return self._seconds == 0 and self._nanos == 0

    def isNegative(self):
        return self._seconds < 0

    def isPositive(self):
        return self._seconds > 0 or (self._seconds == 0 and self._nanos != 0)

    def getSeconds(self):
        return self._seconds

    def getNano(self):
        return self._nanos

    def withSeconds(self, seconds):
        return Duration._create(_number(seconds), self._nanos)

    def withNanos(self, nano_of_second):
        ChronoField.NANO_OF_SECOND.checkValidIntValue(nano_of_second)
        return Duration._create(self._seconds, _number(nano_of_second))

    def _plus(self, seconds_to_add, nanos_to_add):
        if seconds_to_add == 0 and nanos_to_add == 0:
            return self
        seconds = _add(self._seconds, seconds_to_add)
        seconds = _add(seconds, _tdiv(nanos_to_add, NANOS_PER_SECOND))
        nanos_to_add = _tmod(nanos_to_add, NANOS_PER_SECOND)
        return Duration.ofSeconds(seconds, self._nanos + nanos_to_add)

    def plus(self, *arguments):
        if len(arguments) == 1:
            duration = _require(arguments[0], 'duration')
            return self._plus(duration.getSeconds(), duration.getNano())
        amount, unit = _number(arguments[0]), _require(arguments[1], 'unit')
        if unit is ChronoUnit.DAYS:
            return self._plus(_mul(amount, SECONDS_PER_DAY), 0)
        if unit.isDurationEstimated():
            raise UnsupportedTemporalTypeException('Unit must not have an estimated duration')
        if amount == 0:
            return self
        if isinstance(unit, ChronoUnit):
            if unit is ChronoUnit.NANOS:
                return self.plusNanos(amount)
            if unit is ChronoUnit.MICROS:
                return self.plusSeconds(_tdiv(amount, 1000000000) * 1000).plusNanos(_tmod(amount, 1000000000) * 1000)
            if unit is ChronoUnit.MILLIS:
                return self.plusMillis(amount)
            if unit is ChronoUnit.SECONDS:
                return self.plusSeconds(amount)
            return self.plusSeconds(_mul(unit.getDuration()._seconds, amount))
        duration = unit.getDuration().multipliedBy(amount)
        return self.plusSeconds(duration.getSeconds()).plusNanos(duration.getNano())

    def plusDays(self, days):
        return self._plus(_mul(_number(days), SECONDS_PER_DAY), 0)

    def plusHours(self, hours):
        return self._plus(_mul(_number(hours), SECONDS_PER_HOUR), 0)

    def plusMinutes(self, minutes):
        return self._plus(_mul(_number(minutes), SECONDS_PER_MINUTE), 0)

    def plusSeconds(self, seconds):
        return self._plus(_number(seconds), 0)

    def plusMillis(self, millis):
        millis = _number(millis)
        return self._plus(_tdiv(millis, 1000), _tmod(millis, 1000) * 1000000)

    def plusNanos(self, nanos):
        return self._plus(0, _number(nanos))

    def minus(self, *arguments):
        if len(arguments) == 1:
            duration = _require(arguments[0], 'duration')
            seconds, nanos = duration.getSeconds(), duration.getNano()
            if seconds == _LONG_MIN:
                return self._plus(_LONG_MAX, -nanos)._plus(1, 0)
            return self._plus(-seconds, -nanos)
        amount, unit = _number(arguments[0]), arguments[1]
        if amount == _LONG_MIN:
            return self.plus(_LONG_MAX, unit).plus(1, unit)
        return self.plus(-amount, unit)

    def minusDays(self, days):
        days = _number(days)
        return self.plusDays(_LONG_MAX).plusDays(1) if days == _LONG_MIN else self.plusDays(-days)

    def minusHours(self, hours):
        hours = _number(hours)
        return self.plusHours(_LONG_MAX).plusHours(1) if hours == _LONG_MIN else self.plusHours(-hours)

    def minusMinutes(self, minutes):
        minutes = _number(minutes)
        return self.plusMinutes(_LONG_MAX).plusMinutes(1) if minutes == _LONG_MIN else self.plusMinutes(-minutes)

    def minusSeconds(self, seconds):
        seconds = _number(seconds)
        return self.plusSeconds(_LONG_MAX).plusSeconds(1) if seconds == _LONG_MIN else self.plusSeconds(-seconds)

    def minusMillis(self, millis):
        millis = _number(millis)
        return self.plusMillis(_LONG_MAX).plusMillis(1) if millis == _LONG_MIN else self.plusMillis(-millis)

    def minusNanos(self, nanos):
        nanos = _number(nanos)
        return self.plusNanos(_LONG_MAX).plusNanos(1) if nanos == _LONG_MIN else self.plusNanos(-nanos)

    def _total_nanos(self):
        return self._seconds * NANOS_PER_SECOND + self._nanos

    @staticmethod
    def _from_nanos(total):
        seconds, nanos = divmod(total, NANOS_PER_SECOND)
        if seconds < _LONG_MIN or seconds > _LONG_MAX:
            raise _arithmetic('Exceeds capacity of Duration: %d' % total)
        return Duration._create(seconds, nanos)

    def multipliedBy(self, multiplicand):
        multiplicand = _number(multiplicand)
        if multiplicand == 0:
            return Duration.ZERO
        if multiplicand == 1:
            return self
        return Duration._from_nanos(self._total_nanos() * multiplicand)

    def dividedBy(self, divisor):
        if isinstance(divisor, Duration):
            if divisor.isZero():
                raise _arithmetic('Cannot divide by zero')
            result = _tdiv(self._total_nanos(), divisor._total_nanos())
            if result < _LONG_MIN or result > _LONG_MAX:
                raise _arithmetic('Overflow')
            return result
        divisor = _number(divisor)
        if divisor == 0:
            raise _arithmetic('Cannot divide by zero')
        if divisor == 1:
            return self
        return Duration._from_nanos(_tdiv(self._total_nanos(), divisor))

    def negated(self):
        return self.multipliedBy(-1)

    def abs(self):
        return self.negated() if self.isNegative() else self

    def addTo(self, temporal):
        if self._seconds != 0:
            temporal = temporal.plus(self._seconds, ChronoUnit.SECONDS)
        if self._nanos != 0:
            temporal = temporal.plus(self._nanos, ChronoUnit.NANOS)
        return temporal

    def subtractFrom(self, temporal):
        if self._seconds != 0:
            temporal = temporal.minus(self._seconds, ChronoUnit.SECONDS)
        if self._nanos != 0:
            temporal = temporal.minus(self._nanos, ChronoUnit.NANOS)
        return temporal

    def toDays(self):
        return _tdiv(self._seconds, SECONDS_PER_DAY)

    def toHours(self):
        return _tdiv(self._seconds, SECONDS_PER_HOUR)

    def toMinutes(self):
        return _tdiv(self._seconds, SECONDS_PER_MINUTE)

    def toSeconds(self):
        return self._seconds

    def toMillis(self):
        seconds, nanos = self._seconds, self._nanos
        if seconds < 0:
            seconds += 1
            nanos -= NANOS_PER_SECOND
        return _add(_mul(seconds, 1000), _tdiv(nanos, 1000000))

    def toNanos(self):
        seconds, nanos = self._seconds, self._nanos
        if seconds < 0:
            seconds += 1
            nanos -= NANOS_PER_SECOND
        return _add(_mul(seconds, NANOS_PER_SECOND), nanos)

    def toDaysPart(self):
        return _tdiv(self._seconds, SECONDS_PER_DAY)

    def toHoursPart(self):
        return _tmod(self.toHours(), 24)

    def toMinutesPart(self):
        return _tmod(self.toMinutes(), MINUTES_PER_HOUR)

    def toSecondsPart(self):
        return _tmod(self._seconds, SECONDS_PER_MINUTE)

    def toMillisPart(self):
        return self._nanos // 1000000

    def toNanosPart(self):
        return self._nanos

    def truncatedTo(self, unit):
        _require(unit, 'unit')
        if unit is ChronoUnit.SECONDS and (self._seconds >= 0 or self._nanos == 0):
            return Duration.ofSeconds(self._seconds)
        if unit is ChronoUnit.NANOS:
            return self
        unit_duration = unit.getDuration()
        if unit_duration.getSeconds() > SECONDS_PER_DAY:
            raise UnsupportedTemporalTypeException('Unit is too large to be used for truncation')
        length = unit_duration.toNanos()
        if NANOS_PER_DAY % length != 0:
            raise UnsupportedTemporalTypeException('Unit must divide into a standard day without remainder')
        nano_of_day = _tmod(self._seconds, SECONDS_PER_DAY) * NANOS_PER_SECOND + self._nanos
        result = _tdiv(nano_of_day, length) * length
        return self.plusNanos(result - nano_of_day)

    def compareTo(self, other):
        result = _compare(self._seconds, other._seconds)
        return result if result != 0 else self._nanos - other._nanos

    def equals(self, other):
        return other is self or (isinstance(other, Duration) and self._seconds == other._seconds and self._nanos == other._nanos)

    def hashCode(self):
        return _int32(_long_hash(self._seconds) + 51 * self._nanos)

    def toString(self):
        if self is Duration.ZERO:
            return 'PT0S'
        effective = self._seconds
        if self._seconds < 0 and self._nanos > 0:
            effective += 1
        hours = _tdiv(effective, SECONDS_PER_HOUR)
        minutes = _tdiv(_tmod(effective, SECONDS_PER_HOUR), SECONDS_PER_MINUTE)
        seconds = _tmod(effective, SECONDS_PER_MINUTE)
        parts = ['PT']
        if hours != 0:
            parts.append('%dH' % hours)
        if minutes != 0:
            parts.append('%dM' % minutes)
        if seconds == 0 and self._nanos == 0 and len(parts) > 1:
            return ''.join(parts)
        if self._seconds < 0 and self._nanos > 0:
            parts.append('-0' if seconds == 0 else str(seconds))
        else:
            parts.append(str(seconds))
        if self._nanos > 0:
            digits = str(2 * NANOS_PER_SECOND - self._nanos if self._seconds < 0 else self._nanos + NANOS_PER_SECOND).rstrip('0')
            parts.append('.' + digits[1:])
        parts.append('S')
        return ''.join(parts)


setattr(Duration, 'from', staticmethod(Duration._from))
Duration.ZERO = Duration(0, 0)


_CHRONO_UNITS = (
    ('NANOS', 'Nanos', 0, 1), ('MICROS', 'Micros', 0, 1000), ('MILLIS', 'Millis', 0, 1000000), ('SECONDS', 'Seconds', 1, 0),
    ('MINUTES', 'Minutes', 60, 0), ('HOURS', 'Hours', 3600, 0), ('HALF_DAYS', 'HalfDays', 43200, 0), ('DAYS', 'Days', 86400, 0),
    ('WEEKS', 'Weeks', 7 * 86400, 0), ('MONTHS', 'Months', 31556952 // 12, 0), ('YEARS', 'Years', 31556952, 0),
    ('DECADES', 'Decades', 31556952 * 10, 0), ('CENTURIES', 'Centuries', 31556952 * 100, 0), ('MILLENNIA', 'Millennia', 31556952 * 1000, 0),
    ('ERAS', 'Eras', 31556952 * 1000000000, 0), ('FOREVER', 'Forever', _LONG_MAX, 999999999),
)


@java_class('java.time.temporal.ChronoUnit')
class ChronoUnit(Enum, TemporalUnit):
    def getDuration(self):
        return self._duration

    def isDurationEstimated(self):
        return self._enum_ordinal >= 7

    def isDateBased(self):
        return 7 <= self._enum_ordinal < 15

    def isTimeBased(self):
        return self._enum_ordinal < 7

    def isSupportedBy(self, temporal):
        return temporal.isSupported(self)

    def addTo(self, temporal, amount):
        return temporal.plus(amount, self)

    def between(self, temporal1_inclusive, temporal2_exclusive):
        return temporal1_inclusive.until(temporal2_exclusive, self)

    def toString(self):
        return self._display


for _constant, (_name, _display, _seconds, _nanos) in zip(define_enum(ChronoUnit, [entry[0] for entry in _CHRONO_UNITS]), _CHRONO_UNITS):
    _constant._display = _display
    _constant._duration = Duration._create(_seconds, _nanos)


_CHRONO_FIELDS = (
    ('NANO_OF_SECOND', 'NanoOfSecond', 'NANOS', 'SECONDS', (0, 999999999), None),
    ('NANO_OF_DAY', 'NanoOfDay', 'NANOS', 'DAYS', (0, 86400 * 1000000000 - 1), None),
    ('MICRO_OF_SECOND', 'MicroOfSecond', 'MICROS', 'SECONDS', (0, 999999), None),
    ('MICRO_OF_DAY', 'MicroOfDay', 'MICROS', 'DAYS', (0, 86400 * 1000000 - 1), None),
    ('MILLI_OF_SECOND', 'MilliOfSecond', 'MILLIS', 'SECONDS', (0, 999), None),
    ('MILLI_OF_DAY', 'MilliOfDay', 'MILLIS', 'DAYS', (0, 86400 * 1000 - 1), None),
    ('SECOND_OF_MINUTE', 'SecondOfMinute', 'SECONDS', 'MINUTES', (0, 59), 'second'),
    ('SECOND_OF_DAY', 'SecondOfDay', 'SECONDS', 'DAYS', (0, 86400 - 1), None),
    ('MINUTE_OF_HOUR', 'MinuteOfHour', 'MINUTES', 'HOURS', (0, 59), 'minute'),
    ('MINUTE_OF_DAY', 'MinuteOfDay', 'MINUTES', 'DAYS', (0, 24 * 60 - 1), None),
    ('HOUR_OF_AMPM', 'HourOfAmPm', 'HOURS', 'HALF_DAYS', (0, 11), None),
    ('CLOCK_HOUR_OF_AMPM', 'ClockHourOfAmPm', 'HOURS', 'HALF_DAYS', (1, 12), None),
    ('HOUR_OF_DAY', 'HourOfDay', 'HOURS', 'DAYS', (0, 23), 'hour'),
    ('CLOCK_HOUR_OF_DAY', 'ClockHourOfDay', 'HOURS', 'DAYS', (1, 24), None),
    ('AMPM_OF_DAY', 'AmPmOfDay', 'HALF_DAYS', 'DAYS', (0, 1), 'dayperiod'),
    ('DAY_OF_WEEK', 'DayOfWeek', 'DAYS', 'WEEKS', (1, 7), 'weekday'),
    ('ALIGNED_DAY_OF_WEEK_IN_MONTH', 'AlignedDayOfWeekInMonth', 'DAYS', 'WEEKS', (1, 7), None),
    ('ALIGNED_DAY_OF_WEEK_IN_YEAR', 'AlignedDayOfWeekInYear', 'DAYS', 'WEEKS', (1, 7), None),
    ('DAY_OF_MONTH', 'DayOfMonth', 'DAYS', 'MONTHS', (1, 28, 31), 'day'),
    ('DAY_OF_YEAR', 'DayOfYear', 'DAYS', 'YEARS', (1, 365, 366), None),
    ('EPOCH_DAY', 'EpochDay', 'DAYS', 'FOREVER', (_EPOCH_DAY_MIN, _EPOCH_DAY_MAX), None),
    ('ALIGNED_WEEK_OF_MONTH', 'AlignedWeekOfMonth', 'WEEKS', 'MONTHS', (1, 4, 5), None),
    ('ALIGNED_WEEK_OF_YEAR', 'AlignedWeekOfYear', 'WEEKS', 'YEARS', (1, 53), None),
    ('MONTH_OF_YEAR', 'MonthOfYear', 'MONTHS', 'YEARS', (1, 12), 'month'),
    ('PROLEPTIC_MONTH', 'ProlepticMonth', 'MONTHS', 'FOREVER', (_YEAR_MIN * 12, _YEAR_MAX * 12 + 11), None),
    ('YEAR_OF_ERA', 'YearOfEra', 'YEARS', 'FOREVER', (1, _YEAR_MAX, _YEAR_MAX + 1), None),
    ('YEAR', 'Year', 'YEARS', 'FOREVER', (_YEAR_MIN, _YEAR_MAX), 'year'),
    ('ERA', 'Era', 'ERAS', 'FOREVER', (0, 1), 'era'),
    ('INSTANT_SECONDS', 'InstantSeconds', 'SECONDS', 'FOREVER', (_LONG_MIN, _LONG_MAX), None),
    ('OFFSET_SECONDS', 'OffsetSeconds', 'SECONDS', 'FOREVER', (-18 * 3600, 18 * 3600), None),
)


@java_class('java.time.temporal.ChronoField')
class ChronoField(Enum, TemporalField):
    def getDisplayName(self, locale):
        _require(locale, 'locale')
        if self._display_key is None:
            return self._display
        return _format_module().field_display_name(self._display_key, locale, self._display)

    def getBaseUnit(self):
        return self._base_unit

    def getRangeUnit(self):
        return self._range_unit

    def range(self):
        return self._range

    def isDateBased(self):
        return 15 <= self._enum_ordinal <= 27

    def isTimeBased(self):
        return self._enum_ordinal < 15

    def checkValidValue(self, value):
        return self._range.checkValidValue(value, self)

    def checkValidIntValue(self, value):
        return self._range.checkValidIntValue(value, self)

    def isSupportedBy(self, temporal):
        return temporal.isSupported(self)

    def rangeRefinedBy(self, temporal):
        return temporal.range(self)

    def getFrom(self, temporal):
        return temporal.getLong(self)

    def adjustInto(self, temporal, new_value):
        return getattr(temporal, 'with')(self, new_value)

    def toString(self):
        return self._display


for _constant, (_name, _display, _base, _range_unit, _bounds, _key) in zip(define_enum(ChronoField, [entry[0] for entry in _CHRONO_FIELDS]),
                                                                          _CHRONO_FIELDS):
    _constant._display = _display
    _constant._base_unit = getattr(ChronoUnit, _base)
    _constant._range_unit = getattr(ChronoUnit, _range_unit)
    _constant._range = ValueRange.of(*_bounds)
    _constant._display_key = _key


def _display_name(field, style, locale, temporal):
    module = _format_module()
    return module.DateTimeFormatterBuilder().appendText(field, style).toFormatter(locale).format(temporal)


def _iso_only(temporal):
    if not IsoChronology.INSTANCE.equals(Chronology._from(temporal)):
        raise DateTimeException('Adjustment only supported on ISO date-time')


@java_class('java.time.DayOfWeek')
class DayOfWeek(Enum, TemporalAccessor, TemporalAdjuster):
    @staticmethod
    def of(day_of_week):
        day_of_week = _number(day_of_week)
        if day_of_week < 1 or day_of_week > 7:
            raise DateTimeException('Invalid value for DayOfWeek: %d' % day_of_week)
        return _DAYS_OF_WEEK[day_of_week - 1]

    @staticmethod
    def _from(temporal):
        if isinstance(temporal, DayOfWeek):
            return temporal
        try:
            return DayOfWeek.of(temporal.get(ChronoField.DAY_OF_WEEK))
        except DateTimeException as error:
            raise _unable('DayOfWeek', temporal, error)

    def getValue(self):
        return self._enum_ordinal + 1

    def getDisplayName(self, style, locale):
        return _display_name(ChronoField.DAY_OF_WEEK, style, locale, self)

    def isSupported(self, field):
        if isinstance(field, ChronoField):
            return field is ChronoField.DAY_OF_WEEK
        return field is not None and field.isSupportedBy(self)

    def range(self, field):
        if field is ChronoField.DAY_OF_WEEK:
            return field.range()
        return TemporalAccessor.range(self, field)

    def get(self, field):
        if field is ChronoField.DAY_OF_WEEK:
            return self.getValue()
        return TemporalAccessor.get(self, field)

    def getLong(self, field):
        if field is ChronoField.DAY_OF_WEEK:
            return self.getValue()
        if isinstance(field, ChronoField):
            raise _unsupported_field(field)
        return field.getFrom(self)

    def plus(self, days):
        amount = _tmod(_number(days), 7)
        return _DAYS_OF_WEEK[(self._enum_ordinal + amount + 7) % 7]

    def minus(self, days):
        return self.plus(-_tmod(_number(days), 7))

    def query(self, query):
        if query is TemporalQueries.PRECISION:
            return ChronoUnit.DAYS
        return TemporalAccessor.query(self, query)

    def adjustInto(self, temporal):
        return getattr(temporal, 'with')(ChronoField.DAY_OF_WEEK, self.getValue())


_DAYS_OF_WEEK = define_enum(DayOfWeek, ('MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', 'FRIDAY', 'SATURDAY', 'SUNDAY'))
setattr(DayOfWeek, 'from', staticmethod(DayOfWeek._from))
_MONTH_FIRST_DAYS = (1, 32, 60, 91, 121, 152, 182, 213, 244, 274, 305, 335)


@java_class('java.time.Month')
class Month(Enum, TemporalAccessor, TemporalAdjuster):
    @staticmethod
    def of(month):
        month = _number(month)
        if month < 1 or month > 12:
            raise DateTimeException('Invalid value for MonthOfYear: %d' % month)
        return _MONTHS[month - 1]

    @staticmethod
    def _from(temporal):
        if isinstance(temporal, Month):
            return temporal
        try:
            if not IsoChronology.INSTANCE.equals(Chronology._from(temporal)):
                temporal = LocalDate._from(temporal)
            return Month.of(temporal.get(ChronoField.MONTH_OF_YEAR))
        except DateTimeException as error:
            raise _unable('Month', temporal, error)

    def getValue(self):
        return self._enum_ordinal + 1

    def getDisplayName(self, style, locale):
        return _display_name(ChronoField.MONTH_OF_YEAR, style, locale, self)

    def isSupported(self, field):
        if isinstance(field, ChronoField):
            return field is ChronoField.MONTH_OF_YEAR
        return field is not None and field.isSupportedBy(self)

    def range(self, field):
        if field is ChronoField.MONTH_OF_YEAR:
            return field.range()
        return TemporalAccessor.range(self, field)

    def get(self, field):
        if field is ChronoField.MONTH_OF_YEAR:
            return self.getValue()
        return TemporalAccessor.get(self, field)

    def getLong(self, field):
        if field is ChronoField.MONTH_OF_YEAR:
            return self.getValue()
        if isinstance(field, ChronoField):
            raise _unsupported_field(field)
        return field.getFrom(self)

    def plus(self, months):
        amount = _tmod(_number(months), 12)
        return _MONTHS[(self._enum_ordinal + amount + 12) % 12]

    def minus(self, months):
        return self.plus(-_tmod(_number(months), 12))

    def length(self, leap_year):
        if self._enum_ordinal == 1:
            return 29 if leap_year else 28
        return 30 if self._enum_ordinal in (3, 5, 8, 10) else 31

    def minLength(self):
        return self.length(False)

    def maxLength(self):
        return self.length(True)

    def firstDayOfYear(self, leap_year):
        first = _MONTH_FIRST_DAYS[self._enum_ordinal]
        return first + 1 if leap_year and self._enum_ordinal >= 2 else first

    def firstMonthOfQuarter(self):
        return _MONTHS[(self._enum_ordinal // 3) * 3]

    def query(self, query):
        if query is TemporalQueries.CHRONO:
            return IsoChronology.INSTANCE
        if query is TemporalQueries.PRECISION:
            return ChronoUnit.MONTHS
        return TemporalAccessor.query(self, query)

    def adjustInto(self, temporal):
        _iso_only(temporal)
        return getattr(temporal, 'with')(ChronoField.MONTH_OF_YEAR, self.getValue())


_MONTHS = define_enum(Month, ('JANUARY', 'FEBRUARY', 'MARCH', 'APRIL', 'MAY', 'JUNE', 'JULY', 'AUGUST', 'SEPTEMBER', 'OCTOBER', 'NOVEMBER',
                              'DECEMBER'))
setattr(Month, 'from', staticmethod(Month._from))


@java_interface('java.time.chrono.ChronoPeriod')
class ChronoPeriod(TemporalAmount):
    @staticmethod
    def between(start_date_inclusive, end_date_exclusive):
        _require(start_date_inclusive, 'startDateInclusive')
        _require(end_date_exclusive, 'endDateExclusive')
        return start_date_inclusive.until(end_date_exclusive)


@java_class('java.time.Period')
class Period(ChronoPeriod, Serializable):
    def __init__(self, years, months, days):
        self._years = years
        self._months = months
        self._days = days

    @staticmethod
    def _create(years, months, days):
        if years == 0 and months == 0 and days == 0:
            return Period.ZERO
        return Period(years, months, days)

    @staticmethod
    def ofYears(years):
        return Period._create(_number(years), 0, 0)

    @staticmethod
    def ofMonths(months):
        return Period._create(0, _number(months), 0)

    @staticmethod
    def ofWeeks(weeks):
        return Period._create(0, 0, _int(_number(weeks) * 7))

    @staticmethod
    def ofDays(days):
        return Period._create(0, 0, _number(days))

    @staticmethod
    def of(years, months, days):
        return Period._create(_number(years), _number(months), _number(days))

    @staticmethod
    def _from(amount):
        if isinstance(amount, Period):
            return amount
        if isinstance(amount, ChronoPeriod) and not IsoChronology.INSTANCE.equals(amount.getChronology()):
            raise DateTimeException('Period requires ISO chronology: ' + _text(amount))
        _require(amount, 'amount')
        years = months = days = 0
        for unit in amount.getUnits():
            value = amount.get(unit)
            if unit is ChronoUnit.YEARS:
                years = _int(value)
            elif unit is ChronoUnit.MONTHS:
                months = _int(value)
            elif unit is ChronoUnit.DAYS:
                days = _int(value)
            else:
                raise DateTimeException('Unit must be Years, Months or Days, but was ' + _text(unit))
        return Period._create(years, months, days)

    @staticmethod
    def parse(text):
        _require(text, 'text')
        text = _text(text)
        match = _PERIOD_PATTERN.fullmatch(text)
        if match is not None:
            negate = -1 if match.group(1) == '-' else 1
            year_match, month_match, week_match, day_match = match.group(2), match.group(3), match.group(4), match.group(5)
            if year_match is not None or month_match is not None or day_match is not None or week_match is not None:
                try:
                    years = Period._parse_number(text, year_match, negate)
                    months = Period._parse_number(text, month_match, negate)
                    weeks = Period._parse_number(text, week_match, negate)
                    days = Period._parse_number(text, day_match, negate)
                    days = _int(days + _int(weeks * 7))
                    return Period._create(years, months, days)
                except java_lang.NumberFormatException as error:
                    raise _parse_error('Text cannot be parsed to a Period', text, error)
        raise _parse_error('Text cannot be parsed to a Period', text)

    @staticmethod
    def _parse_number(text, parsed, negate):
        if parsed is None:
            return 0
        value = _parse_int(parsed)
        try:
            return _int(value * negate)
        except java_lang.ArithmeticException as error:
            raise _parse_error('Text cannot be parsed to a Period', text, error)

    @staticmethod
    def between(start_date_inclusive, end_date_exclusive):
        return start_date_inclusive.until(end_date_exclusive)

    def get(self, unit):
        if unit is ChronoUnit.YEARS:
            return self._years
        if unit is ChronoUnit.MONTHS:
            return self._months
        if unit is ChronoUnit.DAYS:
            return self._days
        raise _unsupported_unit(unit)

    def getUnits(self):
        return _unmodifiable_list((ChronoUnit.YEARS, ChronoUnit.MONTHS, ChronoUnit.DAYS))

    def getChronology(self):
        return IsoChronology.INSTANCE

    def isZero(self):
        return self is Period.ZERO

    def isNegative(self):
        return self._years < 0 or self._months < 0 or self._days < 0

    def getYears(self):
        return self._years

    def getMonths(self):
        return self._months

    def getDays(self):
        return self._days

    def withYears(self, years):
        years = _number(years)
        return self if years == self._years else Period._create(years, self._months, self._days)

    def withMonths(self, months):
        months = _number(months)
        return self if months == self._months else Period._create(self._years, months, self._days)

    def withDays(self, days):
        days = _number(days)
        return self if days == self._days else Period._create(self._years, self._months, days)

    def plus(self, amount):
        other = Period._from(amount)
        return Period._create(_int(self._years + other._years), _int(self._months + other._months), _int(self._days + other._days))

    def plusYears(self, years):
        years = _number(years)
        return self if years == 0 else Period._create(_int(self._years + years), self._months, self._days)

    def plusMonths(self, months):
        months = _number(months)
        return self if months == 0 else Period._create(self._years, _int(self._months + months), self._days)

    def plusDays(self, days):
        days = _number(days)
        return self if days == 0 else Period._create(self._years, self._months, _int(self._days + days))

    def minus(self, amount):
        other = Period._from(amount)
        return Period._create(_int(self._years - other._years), _int(self._months - other._months), _int(self._days - other._days))

    def minusYears(self, years):
        years = _number(years)
        return self.plusYears(_LONG_MAX).plusYears(1) if years == _LONG_MIN else self.plusYears(-years)

    def minusMonths(self, months):
        months = _number(months)
        return self.plusMonths(_LONG_MAX).plusMonths(1) if months == _LONG_MIN else self.plusMonths(-months)

    def minusDays(self, days):
        days = _number(days)
        return self.plusDays(_LONG_MAX).plusDays(1) if days == _LONG_MIN else self.plusDays(-days)

    def multipliedBy(self, scalar):
        scalar = _number(scalar)
        if self is Period.ZERO or scalar == 1:
            return self
        return Period._create(_int(self._years * scalar), _int(self._months * scalar), _int(self._days * scalar))

    def negated(self):
        return self.multipliedBy(-1)

    def normalized(self):
        total = self.toTotalMonths()
        split_years = _tdiv(total, 12)
        split_months = _tmod(total, 12)
        if split_years == self._years and split_months == self._months:
            return self
        return Period._create(_int(split_years), split_months, self._days)

    def toTotalMonths(self):
        return self._years * 12 + self._months

    def _validate_chrono(self, temporal):
        _require(temporal, 'temporal')
        chronology = temporal.query(TemporalQueries.CHRONO)
        if chronology is not None and not IsoChronology.INSTANCE.equals(chronology):
            raise DateTimeException('Chronology mismatch, expected: ISO, actual: ' + chronology.getId())

    def addTo(self, temporal):
        self._validate_chrono(temporal)
        if self._months == 0:
            if self._years != 0:
                temporal = temporal.plus(self._years, ChronoUnit.YEARS)
        else:
            total = self.toTotalMonths()
            if total != 0:
                temporal = temporal.plus(total, ChronoUnit.MONTHS)
        if self._days != 0:
            temporal = temporal.plus(self._days, ChronoUnit.DAYS)
        return temporal

    def subtractFrom(self, temporal):
        self._validate_chrono(temporal)
        if self._months == 0:
            if self._years != 0:
                temporal = temporal.minus(self._years, ChronoUnit.YEARS)
        else:
            total = self.toTotalMonths()
            if total != 0:
                temporal = temporal.minus(total, ChronoUnit.MONTHS)
        if self._days != 0:
            temporal = temporal.minus(self._days, ChronoUnit.DAYS)
        return temporal

    def equals(self, other):
        return other is self or (isinstance(other, Period) and self._years == other._years and self._months == other._months and
                                 self._days == other._days)

    def hashCode(self):
        return _int32(self._years + _rotate_left(self._months, 8) + _rotate_left(self._days, 16))

    def toString(self):
        if self is Period.ZERO:
            return 'P0D'
        text = 'P'
        if self._years != 0:
            text += '%dY' % self._years
        if self._months != 0:
            text += '%dM' % self._months
        if self._days != 0:
            text += '%dD' % self._days
        return text


setattr(Period, 'from', staticmethod(Period._from))
Period.ZERO = Period(0, 0, 0)


class _Comparator(JavaObject):
    def __init__(self, function, description):
        self._function = function
        self._description = description

    def compare(self, left, right):
        return self._function(left, right)

    def reversed(self):
        return _Comparator(lambda left, right: self._function(right, left), self._description + '.reversed()')

    def __call__(self, left, right):
        return self._function(left, right)

    def toString(self):
        return self._description


@java_interface('java.time.chrono.ChronoLocalDate')
class ChronoLocalDate(Temporal, TemporalAdjuster, Comparable):
    @staticmethod
    def timeLineOrder():
        return _Comparator(lambda left, right: _compare(left.toEpochDay(), right.toEpochDay()), 'java.time.chrono.ChronoLocalDate.timeLineOrder()')

    @staticmethod
    def _from(temporal):
        if isinstance(temporal, ChronoLocalDate):
            return temporal
        _require(temporal, 'temporal')
        chronology = temporal.query(TemporalQueries.CHRONO)
        if chronology is None:
            raise DateTimeException('Unable to obtain ChronoLocalDate from TemporalAccessor: class ' + _class_name(temporal))
        return chronology.date(temporal)


@java_interface('java.time.chrono.ChronoLocalDateTime')
class ChronoLocalDateTime(Temporal, TemporalAdjuster, Comparable):
    @staticmethod
    def timeLineOrder():
        def compare(left, right):
            result = _compare(left.toLocalDate().toEpochDay(), right.toLocalDate().toEpochDay())
            if result == 0:
                result = _compare(left.toLocalTime().toNanoOfDay(), right.toLocalTime().toNanoOfDay())
            return result
        return _Comparator(compare, 'java.time.chrono.ChronoLocalDateTime.timeLineOrder()')

    @staticmethod
    def _from(temporal):
        if isinstance(temporal, ChronoLocalDateTime):
            return temporal
        _require(temporal, 'temporal')
        chronology = temporal.query(TemporalQueries.CHRONO)
        if chronology is None:
            raise DateTimeException('Unable to obtain ChronoLocalDateTime from TemporalAccessor: class ' + _class_name(temporal))
        return chronology.localDateTime(temporal)


@java_interface('java.time.chrono.ChronoZonedDateTime')
class ChronoZonedDateTime(Temporal, Comparable):
    @staticmethod
    def timeLineOrder():
        def compare(left, right):
            result = _compare(left.toEpochSecond(), right.toEpochSecond())
            if result == 0:
                result = _compare(left.toLocalTime().getNano(), right.toLocalTime().getNano())
            return result
        return _Comparator(compare, 'java.time.chrono.ChronoZonedDateTime.timeLineOrder()')

    @staticmethod
    def _from(temporal):
        if isinstance(temporal, ChronoZonedDateTime):
            return temporal
        _require(temporal, 'temporal')
        chronology = temporal.query(TemporalQueries.CHRONO)
        if chronology is None:
            raise DateTimeException('Unable to obtain ChronoZonedDateTime from TemporalAccessor: class ' + _class_name(temporal))
        return chronology.zonedDateTime(temporal)


@java_interface('java.time.chrono.Era')
class Era(TemporalAccessor, TemporalAdjuster):
    def isSupported(self, field):
        if isinstance(field, ChronoField):
            return field is ChronoField.ERA
        return field is not None and field.isSupportedBy(self)

    def range(self, field):
        return TemporalAccessor.range(self, field)

    def get(self, field):
        if field is ChronoField.ERA:
            return self.getValue()
        return TemporalAccessor.get(self, field)

    def getLong(self, field):
        if field is ChronoField.ERA:
            return self.getValue()
        if isinstance(field, ChronoField):
            raise _unsupported_field(field)
        return field.getFrom(self)

    def query(self, query):
        if query is TemporalQueries.PRECISION:
            return ChronoUnit.ERAS
        return TemporalAccessor.query(self, query)

    def adjustInto(self, temporal):
        return getattr(temporal, 'with')(ChronoField.ERA, self.getValue())

    def getDisplayName(self, style, locale):
        return _display_name(ChronoField.ERA, style, locale, self)


@java_class('java.time.chrono.IsoEra')
class IsoEra(Enum, Era):
    @staticmethod
    def of(iso_era):
        iso_era = _number(iso_era)
        if iso_era == 0:
            return IsoEra.BCE
        if iso_era == 1:
            return IsoEra.CE
        raise DateTimeException('Invalid era: %d' % iso_era)

    def getValue(self):
        return self._enum_ordinal


define_enum(IsoEra, ('BCE', 'CE'))


@java_interface('java.time.chrono.Chronology')
class Chronology(Comparable):
    @staticmethod
    def of(identifier):
        _require(identifier, 'id')
        if identifier in ('ISO', 'iso8601'):
            return IsoChronology.INSTANCE
        raise DateTimeException('Unknown chronology: ' + _text(identifier))

    @staticmethod
    def ofLocale(locale):
        _require(locale, 'locale')
        kind = locale.getUnicodeLocaleType('ca')
        if kind is None or kind in ('iso8601', 'gregory'):
            return IsoChronology.INSTANCE
        raise DateTimeException('Unknown calendar system: ' + kind)

    @staticmethod
    def _from(temporal):
        _require(temporal, 'temporal')
        chronology = temporal.query(TemporalQueries.CHRONO)
        return chronology if chronology is not None else IsoChronology.INSTANCE

    @staticmethod
    def getAvailableChronologies():
        return jcollections.UnmodifiableSet(jcollections.HashSet([IsoChronology.INSTANCE]))


setattr(ChronoLocalDate, 'from', staticmethod(ChronoLocalDate._from))
setattr(ChronoLocalDateTime, 'from', staticmethod(ChronoLocalDateTime._from))
setattr(ChronoZonedDateTime, 'from', staticmethod(ChronoZonedDateTime._from))
setattr(Chronology, 'from', staticmethod(Chronology._from))


def _add_field_value(field_values, field, value):
    old = field_values.get(field)
    if old is not None and old != value:
        raise DateTimeException('Conflict found: %s %d differs from %s %d' % (_text(field), old, _text(field), value))
    field_values.put(field, value)


@java_class('java.time.chrono.IsoChronology')
class IsoChronology(Chronology, Serializable):
    def getId(self):
        return 'ISO'

    def getCalendarType(self):
        return 'iso8601'

    def getDisplayName(self, style, locale):
        return _format_module().chronology_display_name(self, style, locale)

    def date(self, *arguments):
        if len(arguments) == 1:
            return LocalDate._from(arguments[0])
        if len(arguments) == 4:
            return LocalDate.of(self.prolepticYear(arguments[0], arguments[1]), arguments[2], arguments[3])
        return LocalDate.of(*arguments)

    def dateYearDay(self, *arguments):
        if len(arguments) == 3:
            return LocalDate.ofYearDay(self.prolepticYear(arguments[0], arguments[1]), arguments[2])
        return LocalDate.ofYearDay(*arguments)

    def dateEpochDay(self, epoch_day):
        return LocalDate.ofEpochDay(epoch_day)

    def localDateTime(self, temporal):
        return LocalDateTime._from(temporal)

    def zonedDateTime(self, *arguments):
        if len(arguments) == 1:
            return ZonedDateTime._from(arguments[0])
        return ZonedDateTime.ofInstant(arguments[0], arguments[1])

    def dateNow(self, *arguments):
        if not arguments:
            return LocalDate.now()
        return LocalDate.now(arguments[0])

    def isLeapYear(self, proleptic_year):
        year = _number(proleptic_year)
        return (year & 3) == 0 and (_tmod(year, 100) != 0 or _tmod(year, 400) == 0)

    def prolepticYear(self, era, year_of_era):
        if not isinstance(era, IsoEra):
            raise jvm.ClassCastException('Era must be IsoEra')
        year_of_era = _number(year_of_era)
        return year_of_era if era is IsoEra.CE else 1 - year_of_era

    def eraOf(self, era_value):
        return IsoEra.of(era_value)

    def eras(self):
        return _unmodifiable_list(IsoEra.values())

    def range(self, field):
        return field.range()

    def period(self, years, months, days):
        return Period.of(years, months, days)

    def epochSecond(self, *arguments):
        if len(arguments) == 8:
            era, year_of_era = arguments[0], arguments[1]
            return self.epochSecond(self.prolepticYear(era, year_of_era), *arguments[2:])
        proleptic_year, month, day, hour, minute, second, offset = arguments
        ChronoField.YEAR.checkValidValue(proleptic_year)
        ChronoField.MONTH_OF_YEAR.checkValidValue(month)
        ChronoField.DAY_OF_MONTH.checkValidValue(day)
        ChronoField.HOUR_OF_DAY.checkValidValue(hour)
        ChronoField.MINUTE_OF_HOUR.checkValidValue(minute)
        ChronoField.SECOND_OF_MINUTE.checkValidValue(second)
        _require(offset, 'zoneOffset')
        date = LocalDate.of(proleptic_year, month, day)
        return date.toEpochDay() * SECONDS_PER_DAY + _number(hour) * 3600 + _number(minute) * 60 + _number(second) - offset.getTotalSeconds()

    def resolveDate(self, field_values, resolver_style):
        if field_values.containsKey(ChronoField.EPOCH_DAY):
            return self.dateEpochDay(field_values.remove(ChronoField.EPOCH_DAY))
        self._resolve_proleptic_month(field_values, resolver_style)
        self._resolve_year_of_era(field_values, resolver_style)
        if field_values.containsKey(ChronoField.YEAR):
            if field_values.containsKey(ChronoField.MONTH_OF_YEAR):
                if field_values.containsKey(ChronoField.DAY_OF_MONTH):
                    return self._resolve_ymd(field_values, resolver_style)
                if field_values.containsKey(ChronoField.ALIGNED_WEEK_OF_MONTH):
                    if field_values.containsKey(ChronoField.ALIGNED_DAY_OF_WEEK_IN_MONTH):
                        return self._resolve_ymaa(field_values, resolver_style)
                    if field_values.containsKey(ChronoField.DAY_OF_WEEK):
                        return self._resolve_ymad(field_values, resolver_style)
            if field_values.containsKey(ChronoField.DAY_OF_YEAR):
                return self._resolve_yd(field_values, resolver_style)
            if field_values.containsKey(ChronoField.ALIGNED_WEEK_OF_YEAR):
                if field_values.containsKey(ChronoField.ALIGNED_DAY_OF_WEEK_IN_YEAR):
                    return self._resolve_yaa(field_values, resolver_style)
                if field_values.containsKey(ChronoField.DAY_OF_WEEK):
                    return self._resolve_yad(field_values, resolver_style)
        return None

    def _resolve_proleptic_month(self, field_values, resolver_style):
        proleptic_month = field_values.remove(ChronoField.PROLEPTIC_MONTH)
        if proleptic_month is not None:
            if resolver_style is not _lenient():
                ChronoField.PROLEPTIC_MONTH.checkValidValue(proleptic_month)
            _add_field_value(field_values, ChronoField.MONTH_OF_YEAR, proleptic_month % 12 + 1)
            _add_field_value(field_values, ChronoField.YEAR, proleptic_month // 12)

    def _resolve_year_of_era(self, field_values, resolver_style):
        year_of_era = field_values.remove(ChronoField.YEAR_OF_ERA)
        if year_of_era is not None:
            if resolver_style is not _lenient():
                ChronoField.YEAR_OF_ERA.checkValidValue(year_of_era)
            era = field_values.remove(ChronoField.ERA)
            if era is None:
                year = field_values.get(ChronoField.YEAR)
                if resolver_style is _strict():
                    if year is not None:
                        _add_field_value(field_values, ChronoField.YEAR, year_of_era if year > 0 else _sub(1, year_of_era))
                    else:
                        field_values.put(ChronoField.YEAR_OF_ERA, year_of_era)
                else:
                    _add_field_value(field_values, ChronoField.YEAR, year_of_era if year is None or year > 0 else _sub(1, year_of_era))
            elif era == 1:
                _add_field_value(field_values, ChronoField.YEAR, year_of_era)
            elif era == 0:
                _add_field_value(field_values, ChronoField.YEAR, _sub(1, year_of_era))
            else:
                raise DateTimeException('Invalid value for era: %d' % era)
        elif field_values.containsKey(ChronoField.ERA):
            ChronoField.ERA.checkValidValue(field_values.get(ChronoField.ERA))

    def _resolve_ymd(self, field_values, resolver_style):
        year = ChronoField.YEAR.checkValidIntValue(field_values.remove(ChronoField.YEAR))
        if resolver_style is _lenient():
            months = _sub(field_values.remove(ChronoField.MONTH_OF_YEAR), 1)
            days = _sub(field_values.remove(ChronoField.DAY_OF_MONTH), 1)
            return LocalDate.of(year, 1, 1).plusMonths(months).plusDays(days)
        month = ChronoField.MONTH_OF_YEAR.checkValidIntValue(field_values.remove(ChronoField.MONTH_OF_YEAR))
        day = ChronoField.DAY_OF_MONTH.checkValidIntValue(field_values.remove(ChronoField.DAY_OF_MONTH))
        if resolver_style is _smart():
            if month in (4, 6, 9, 11):
                day = min(day, 30)
            elif month == 2:
                day = min(day, Month.FEBRUARY.length(Year.isLeap(year)))
        return LocalDate.of(year, month, day)

    def _resolve_yd(self, field_values, resolver_style):
        year = self.range(ChronoField.YEAR).checkValidIntValue(field_values.remove(ChronoField.YEAR), ChronoField.YEAR)
        if resolver_style is _lenient():
            days = _sub(field_values.remove(ChronoField.DAY_OF_YEAR), 1)
            return self.dateYearDay(year, 1).plus(days, ChronoUnit.DAYS)
        day_of_year = self.range(ChronoField.DAY_OF_YEAR).checkValidIntValue(field_values.remove(ChronoField.DAY_OF_YEAR), ChronoField.DAY_OF_YEAR)
        return self.dateYearDay(year, day_of_year)

    def _resolve_ymaa(self, field_values, resolver_style):
        year = self.range(ChronoField.YEAR).checkValidIntValue(field_values.remove(ChronoField.YEAR), ChronoField.YEAR)
        if resolver_style is _lenient():
            months = _sub(field_values.remove(ChronoField.MONTH_OF_YEAR), 1)
            weeks = _sub(field_values.remove(ChronoField.ALIGNED_WEEK_OF_MONTH), 1)
            days = _sub(field_values.remove(ChronoField.ALIGNED_DAY_OF_WEEK_IN_MONTH), 1)
            return self.date(year, 1, 1).plus(months, ChronoUnit.MONTHS).plus(weeks, ChronoUnit.WEEKS).plus(days, ChronoUnit.DAYS)
        month = self._checked(field_values, ChronoField.MONTH_OF_YEAR)
        week = self._checked(field_values, ChronoField.ALIGNED_WEEK_OF_MONTH)
        day = self._checked(field_values, ChronoField.ALIGNED_DAY_OF_WEEK_IN_MONTH)
        date = self.date(year, month, 1).plus((week - 1) * 7 + (day - 1), ChronoUnit.DAYS)
        if resolver_style is _strict() and date.get(ChronoField.MONTH_OF_YEAR) != month:
            raise DateTimeException('Strict mode rejected resolved date as it is in a different month')
        return date

    def _resolve_ymad(self, field_values, resolver_style):
        year = self.range(ChronoField.YEAR).checkValidIntValue(field_values.remove(ChronoField.YEAR), ChronoField.YEAR)
        if resolver_style is _lenient():
            months = _sub(field_values.remove(ChronoField.MONTH_OF_YEAR), 1)
            weeks = _sub(field_values.remove(ChronoField.ALIGNED_WEEK_OF_MONTH), 1)
            day_of_week = _sub(field_values.remove(ChronoField.DAY_OF_WEEK), 1)
            return self._resolve_aligned(self.date(year, 1, 1), months, weeks, day_of_week)
        month = self._checked(field_values, ChronoField.MONTH_OF_YEAR)
        week = self._checked(field_values, ChronoField.ALIGNED_WEEK_OF_MONTH)
        day_of_week = self._checked(field_values, ChronoField.DAY_OF_WEEK)
        date = getattr(self.date(year, month, 1).plus((week - 1) * 7, ChronoUnit.DAYS), 'with')(TemporalAdjusters.nextOrSame(DayOfWeek.of(day_of_week)))
        if resolver_style is _strict() and date.get(ChronoField.MONTH_OF_YEAR) != month:
            raise DateTimeException('Strict mode rejected resolved date as it is in a different month')
        return date

    def _resolve_yaa(self, field_values, resolver_style):
        year = self.range(ChronoField.YEAR).checkValidIntValue(field_values.remove(ChronoField.YEAR), ChronoField.YEAR)
        if resolver_style is _lenient():
            weeks = _sub(field_values.remove(ChronoField.ALIGNED_WEEK_OF_YEAR), 1)
            days = _sub(field_values.remove(ChronoField.ALIGNED_DAY_OF_WEEK_IN_YEAR), 1)
            return self.dateYearDay(year, 1).plus(weeks, ChronoUnit.WEEKS).plus(days, ChronoUnit.DAYS)
        week = self._checked(field_values, ChronoField.ALIGNED_WEEK_OF_YEAR)
        day = self._checked(field_values, ChronoField.ALIGNED_DAY_OF_WEEK_IN_YEAR)
        date = self.dateYearDay(year, 1).plus((week - 1) * 7 + (day - 1), ChronoUnit.DAYS)
        if resolver_style is _strict() and date.get(ChronoField.YEAR) != year:
            raise DateTimeException('Strict mode rejected resolved date as it is in a different year')
        return date

    def _resolve_yad(self, field_values, resolver_style):
        year = self.range(ChronoField.YEAR).checkValidIntValue(field_values.remove(ChronoField.YEAR), ChronoField.YEAR)
        if resolver_style is _lenient():
            weeks = _sub(field_values.remove(ChronoField.ALIGNED_WEEK_OF_YEAR), 1)
            day_of_week = _sub(field_values.remove(ChronoField.DAY_OF_WEEK), 1)
            return self._resolve_aligned(self.dateYearDay(year, 1), 0, weeks, day_of_week)
        week = self._checked(field_values, ChronoField.ALIGNED_WEEK_OF_YEAR)
        day_of_week = self._checked(field_values, ChronoField.DAY_OF_WEEK)
        date = getattr(self.dateYearDay(year, 1).plus((week - 1) * 7, ChronoUnit.DAYS), 'with')(TemporalAdjusters.nextOrSame(DayOfWeek.of(day_of_week)))
        if resolver_style is _strict() and date.get(ChronoField.YEAR) != year:
            raise DateTimeException('Strict mode rejected resolved date as it is in a different year')
        return date

    def _checked(self, field_values, field):
        return self.range(field).checkValidIntValue(field_values.remove(field), field)

    def _resolve_aligned(self, base, months, weeks, day_of_week):
        date = base.plus(months, ChronoUnit.MONTHS).plus(weeks, ChronoUnit.WEEKS)
        if day_of_week > 7:
            date = date.plus(_tdiv(day_of_week - 1, 7), ChronoUnit.WEEKS)
            day_of_week = _tmod(day_of_week - 1, 7) + 1
        elif day_of_week < 1:
            date = date.plus(_tdiv(_sub(day_of_week, 7), 7), ChronoUnit.WEEKS)
            day_of_week = _tmod(day_of_week + 6, 7) + 1
        return getattr(date, 'with')(TemporalAdjusters.nextOrSame(DayOfWeek.of(day_of_week)))

    def compareTo(self, other):
        return String.compareTo(self.getId(), other.getId())

    def equals(self, other):
        return other is self or (isinstance(other, IsoChronology) and self.compareTo(other) == 0)

    def hashCode(self):
        return _int32(type(self).__javaclass__.hashCode() ^ String.hashCode(self.getId()))

    def toString(self):
        return self.getId()


IsoChronology.INSTANCE = IsoChronology()


def _lenient():
    return _format_module().ResolverStyle.LENIENT


def _strict():
    return _format_module().ResolverStyle.STRICT


def _smart():
    return _format_module().ResolverStyle.SMART


def instant_text(seconds, nanos, fractional_digits):
    if seconds >= -_SECONDS_0000_TO_1970:
        zero = seconds - _SECONDS_PER_10000_YEARS + _SECONDS_0000_TO_1970
        high = zero // _SECONDS_PER_10000_YEARS + 1
        low = zero % _SECONDS_PER_10000_YEARS
        local = LocalDateTime.ofEpochSecond(low - _SECONDS_0000_TO_1970, 0, ZoneOffset.UTC)
        text = ('+%d' % high if high > 0 else '') + local.toString()
        if local._time._second == 0:
            text += ':00'
    else:
        zero = seconds + _SECONDS_0000_TO_1970
        high = _tdiv(zero, _SECONDS_PER_10000_YEARS)
        low = _tmod(zero, _SECONDS_PER_10000_YEARS)
        local = LocalDateTime.ofEpochSecond(low - _SECONDS_0000_TO_1970, 0, ZoneOffset.UTC)
        text = local.toString()
        if local._time._second == 0:
            text += ':00'
        if high < 0:
            if local._date._year == -10000:
                text = str(high - 1) + text[2:]
            elif low == 0:
                text = str(high) + text
            else:
                text = text[0] + str(abs(high)) + text[1:]
    if (fractional_digits < 0 and nanos > 0) or fractional_digits > 0:
        digits = []
        divisor = 100000000
        index = 0
        while ((fractional_digits == -1 and nanos > 0) or (fractional_digits == -2 and (nanos > 0 or index % 3 != 0)) or
               index < fractional_digits):
            digit = nanos // divisor
            digits.append(chr(digit + 48))
            nanos -= digit * divisor
            divisor //= 10
            index += 1
        text += '.' + ''.join(digits)
    return text + 'Z'


@java_class('java.time.Instant')
class Instant(Temporal, TemporalAdjuster, Comparable, Serializable):
    def __init__(self, seconds, nanos):
        self._seconds = seconds
        self._nanos = nanos

    @staticmethod
    def _create(seconds, nanos):
        if seconds == 0 and nanos == 0:
            return Instant.EPOCH
        if seconds < _INSTANT_MIN_SECOND or seconds > _INSTANT_MAX_SECOND:
            raise DateTimeException('Instant exceeds minimum or maximum instant')
        return Instant(seconds, nanos)

    @staticmethod
    def now(*arguments):
        clock = arguments[0] if arguments else Clock.systemUTC()
        return _require(clock, 'clock').instant()

    @staticmethod
    def ofEpochSecond(epoch_second, *adjustment):
        epoch_second = _number(epoch_second)
        if not adjustment:
            return Instant._create(epoch_second, 0)
        nano_adjustment = _number(adjustment[0])
        seconds = _add(epoch_second, nano_adjustment // NANOS_PER_SECOND)
        return Instant._create(seconds, nano_adjustment % NANOS_PER_SECOND)

    @staticmethod
    def ofEpochMilli(epoch_milli):
        epoch_milli = _number(epoch_milli)
        return Instant._create(epoch_milli // 1000, (epoch_milli % 1000) * 1000000)

    @staticmethod
    def _from(temporal):
        if isinstance(temporal, Instant):
            return temporal
        _require(temporal, 'temporal')
        try:
            seconds = temporal.getLong(ChronoField.INSTANT_SECONDS)
            nano_of_second = temporal.get(ChronoField.NANO_OF_SECOND)
            return Instant.ofEpochSecond(seconds, nano_of_second)
        except DateTimeException as error:
            raise _unable('Instant', temporal, error)

    @staticmethod
    def parse(text):
        module = _format_module()
        return module.DateTimeFormatter.ISO_INSTANT.parse(text, Instant._from)

    def isSupported(self, field_or_unit):
        if isinstance(field_or_unit, ChronoField):
            return field_or_unit in (ChronoField.INSTANT_SECONDS, ChronoField.NANO_OF_SECOND, ChronoField.MICRO_OF_SECOND,
                                     ChronoField.MILLI_OF_SECOND)
        if isinstance(field_or_unit, ChronoUnit):
            return field_or_unit.isTimeBased() or field_or_unit is ChronoUnit.DAYS
        return field_or_unit is not None and field_or_unit.isSupportedBy(self)

    def range(self, field):
        return Temporal.range(self, field)

    def get(self, field):
        if isinstance(field, ChronoField):
            if field is ChronoField.NANO_OF_SECOND:
                return self._nanos
            if field is ChronoField.MICRO_OF_SECOND:
                return self._nanos // 1000
            if field is ChronoField.MILLI_OF_SECOND:
                return self._nanos // 1000000
            if field is ChronoField.INSTANT_SECONDS:
                ChronoField.INSTANT_SECONDS.checkValidIntValue(self._seconds)
            raise _unsupported_field(field)
        return self.range(field).checkValidIntValue(field.getFrom(self), field)

    def getLong(self, field):
        if isinstance(field, ChronoField):
            if field is ChronoField.NANO_OF_SECOND:
                return self._nanos
            if field is ChronoField.MICRO_OF_SECOND:
                return self._nanos // 1000
            if field is ChronoField.MILLI_OF_SECOND:
                return self._nanos // 1000000
            if field is ChronoField.INSTANT_SECONDS:
                return self._seconds
            raise _unsupported_field(field)
        return field.getFrom(self)

    def getEpochSecond(self):
        return self._seconds

    def getNano(self):
        return self._nanos

    def _with(self, *arguments):
        if len(arguments) == 1:
            return _adjust_into(arguments[0], self)
        field, new_value = arguments[0], _number(arguments[1])
        if isinstance(field, ChronoField):
            field.checkValidValue(new_value)
            if field is ChronoField.MILLI_OF_SECOND:
                value = new_value * 1000000
                return Instant._create(self._seconds, value) if value != self._nanos else self
            if field is ChronoField.MICRO_OF_SECOND:
                value = new_value * 1000
                return Instant._create(self._seconds, value) if value != self._nanos else self
            if field is ChronoField.NANO_OF_SECOND:
                return Instant._create(self._seconds, new_value) if new_value != self._nanos else self
            if field is ChronoField.INSTANT_SECONDS:
                return Instant._create(new_value, self._nanos) if new_value != self._seconds else self
            raise _unsupported_field(field)
        return field.adjustInto(self, new_value)

    def truncatedTo(self, unit):
        if unit is ChronoUnit.NANOS:
            return self
        unit_duration = unit.getDuration()
        if unit_duration.getSeconds() > SECONDS_PER_DAY:
            raise UnsupportedTemporalTypeException('Unit is too large to be used for truncation')
        length = unit_duration.toNanos()
        if NANOS_PER_DAY % length != 0:
            raise UnsupportedTemporalTypeException('Unit must divide into a standard day without remainder')
        nano_of_day = _tmod(self._seconds, SECONDS_PER_DAY) * NANOS_PER_SECOND + self._nanos
        result = (nano_of_day // length) * length
        return self.plusNanos(result - nano_of_day)

    def _plus(self, seconds_to_add, nanos_to_add):
        if seconds_to_add == 0 and nanos_to_add == 0:
            return self
        seconds = _add(self._seconds, seconds_to_add)
        seconds = _add(seconds, _tdiv(nanos_to_add, NANOS_PER_SECOND))
        nanos_to_add = _tmod(nanos_to_add, NANOS_PER_SECOND)
        return Instant.ofEpochSecond(seconds, self._nanos + nanos_to_add)

    def plus(self, *arguments):
        if len(arguments) == 1:
            return _require(arguments[0], 'amountToAdd').addTo(self)
        amount, unit = _number(arguments[0]), arguments[1]
        if isinstance(unit, ChronoUnit):
            if unit is ChronoUnit.NANOS:
                return self.plusNanos(amount)
            if unit is ChronoUnit.MICROS:
                return self._plus(_tdiv(amount, 1000000), _tmod(amount, 1000000) * 1000)
            if unit is ChronoUnit.MILLIS:
                return self.plusMillis(amount)
            if unit is ChronoUnit.SECONDS:
                return self.plusSeconds(amount)
            if unit is ChronoUnit.MINUTES:
                return self.plusSeconds(_mul(amount, SECONDS_PER_MINUTE))
            if unit is ChronoUnit.HOURS:
                return self.plusSeconds(_mul(amount, SECONDS_PER_HOUR))
            if unit is ChronoUnit.HALF_DAYS:
                return self.plusSeconds(_mul(amount, SECONDS_PER_DAY // 2))
            if unit is ChronoUnit.DAYS:
                return self.plusSeconds(_mul(amount, SECONDS_PER_DAY))
            raise _unsupported_unit(unit)
        return unit.addTo(self, amount)

    def plusSeconds(self, seconds):
        return self._plus(_number(seconds), 0)

    def plusMillis(self, millis):
        millis = _number(millis)
        return self._plus(_tdiv(millis, 1000), _tmod(millis, 1000) * 1000000)

    def plusNanos(self, nanos):
        return self._plus(0, _number(nanos))

    def minus(self, *arguments):
        if len(arguments) == 1:
            return _require(arguments[0], 'amountToSubtract').subtractFrom(self)
        return Temporal.minus(self, *arguments)

    def minusSeconds(self, seconds):
        seconds = _number(seconds)
        return self.plusSeconds(_LONG_MAX).plusSeconds(1) if seconds == _LONG_MIN else self.plusSeconds(-seconds)

    def minusMillis(self, millis):
        millis = _number(millis)
        return self.plusMillis(_LONG_MAX).plusMillis(1) if millis == _LONG_MIN else self.plusMillis(-millis)

    def minusNanos(self, nanos):
        nanos = _number(nanos)
        return self.plusNanos(_LONG_MAX).plusNanos(1) if nanos == _LONG_MIN else self.plusNanos(-nanos)

    def query(self, query):
        if query is TemporalQueries.PRECISION:
            return ChronoUnit.NANOS
        if _is_one_of(query, TemporalQueries.CHRONO, TemporalQueries.ZONE_ID, TemporalQueries.ZONE, TemporalQueries.OFFSET,
                      TemporalQueries.LOCAL_DATE, TemporalQueries.LOCAL_TIME):
            return None
        return _query_from(query, self)

    def adjustInto(self, temporal):
        return getattr(getattr(temporal, 'with')(ChronoField.INSTANT_SECONDS, self._seconds), 'with')(ChronoField.NANO_OF_SECOND, self._nanos)

    def until(self, end_exclusive, unit):
        end = Instant._from(end_exclusive)
        if isinstance(unit, ChronoUnit):
            if unit is ChronoUnit.NANOS:
                return self._nanos_until(end)
            if unit is ChronoUnit.MICROS:
                return _add(_mul(_sub(end._seconds, self._seconds), 1000000), _tdiv(end._nanos - self._nanos, 1000))
            if unit is ChronoUnit.MILLIS:
                return _add(_mul(_sub(end._seconds, self._seconds), 1000), _tdiv(end._nanos - self._nanos, 1000000))
            if unit is ChronoUnit.SECONDS:
                return self._seconds_until(end)
            if unit is ChronoUnit.MINUTES:
                return _tdiv(self._seconds_until(end), SECONDS_PER_MINUTE)
            if unit is ChronoUnit.HOURS:
                return _tdiv(self._seconds_until(end), SECONDS_PER_HOUR)
            if unit is ChronoUnit.HALF_DAYS:
                return _tdiv(self._seconds_until(end), 12 * SECONDS_PER_HOUR)
            if unit is ChronoUnit.DAYS:
                return _tdiv(self._seconds_until(end), SECONDS_PER_DAY)
            raise _unsupported_unit(unit)
        return unit.between(self, end)

    def _nanos_until(self, end):
        return _add(_mul(_sub(end._seconds, self._seconds), NANOS_PER_SECOND), end._nanos - self._nanos)

    def _seconds_until(self, end):
        difference = _sub(end._seconds, self._seconds)
        nanos = end._nanos - self._nanos
        if difference > 0 and nanos < 0:
            difference -= 1
        elif difference < 0 and nanos > 0:
            difference += 1
        return difference

    def atOffset(self, offset):
        return OffsetDateTime.ofInstant(self, offset)

    def atZone(self, zone):
        return ZonedDateTime.ofInstant(self, zone)

    def toEpochMilli(self):
        if self._seconds < 0 and self._nanos > 0:
            millis = _mul(self._seconds + 1, 1000)
            return _add(millis, self._nanos // 1000000 - 1000)
        return _add(_mul(self._seconds, 1000), self._nanos // 1000000)

    def compareTo(self, other):
        result = _compare(self._seconds, other._seconds)
        return result if result != 0 else self._nanos - other._nanos

    def isAfter(self, other):
        return self.compareTo(other) > 0

    def isBefore(self, other):
        return self.compareTo(other) < 0

    def equals(self, other):
        return other is self or (isinstance(other, Instant) and self._seconds == other._seconds and self._nanos == other._nanos)

    def hashCode(self):
        return _int32(_long_hash(self._seconds) + 51 * self._nanos)

    def toString(self):
        return instant_text(self._seconds, self._nanos, -2)


setattr(Instant, 'from', staticmethod(Instant._from))
Instant.EPOCH = Instant(0, 0)
Instant.MIN = Instant(_INSTANT_MIN_SECOND, 0)
Instant.MAX = Instant(_INSTANT_MAX_SECOND, 999999999)


_SHORT_IDS = (
    ('ACT', 'Australia/Darwin'), ('AET', 'Australia/Sydney'), ('AGT', 'America/Argentina/Buenos_Aires'), ('ART', 'Africa/Cairo'),
    ('AST', 'America/Anchorage'), ('BET', 'America/Sao_Paulo'), ('BST', 'Asia/Dhaka'), ('CAT', 'Africa/Harare'), ('CNT', 'America/St_Johns'),
    ('CST', 'America/Chicago'), ('CTT', 'Asia/Shanghai'), ('EAT', 'Africa/Addis_Ababa'), ('ECT', 'Europe/Paris'),
    ('IET', 'America/Indiana/Indianapolis'), ('IST', 'Asia/Kolkata'), ('JST', 'Asia/Tokyo'), ('MIT', 'Pacific/Apia'), ('NET', 'Asia/Yerevan'),
    ('NST', 'Pacific/Auckland'), ('PLT', 'Asia/Karachi'), ('PNT', 'America/Phoenix'), ('PRT', 'America/Puerto_Rico'),
    ('PST', 'America/Los_Angeles'), ('SST', 'Pacific/Guadalcanal'), ('VST', 'Asia/Ho_Chi_Minh'), ('EST', '-05:00'), ('MST', '-07:00'),
    ('HST', '-10:00'),
)


class _ZoneTemporal(TemporalAccessor):
    def __init__(self, zone):
        self._zone = zone

    def isSupported(self, field):
        return False

    def getLong(self, field):
        raise _unsupported_field(field)

    def query(self, query):
        if query is TemporalQueries.ZONE_ID:
            return self._zone
        return TemporalAccessor.query(self, query)


@java_class('java.time.ZoneId')
class ZoneId(Serializable):
    @staticmethod
    def systemDefault():
        from onegram.emulation.java_timezone import TimeZone
        return TimeZone.getDefault().toZoneId()

    @staticmethod
    def getAvailableZoneIds():
        return jcollections.HashSet(ZoneRulesProvider.getAvailableZoneIds())

    @staticmethod
    def of(zone_id, *alias_map):
        if alias_map:
            aliases = _require(alias_map[0], 'aliasMap')
            mapped = aliases.get(zone_id)
            return ZoneId._of(mapped if mapped is not None else zone_id, True)
        return ZoneId._of(zone_id, True)

    @staticmethod
    def _of(zone_id, check_available):
        _require(zone_id, 'zoneId')
        zone_id = _text(zone_id)
        if len(zone_id) <= 1 or zone_id.startswith('+') or zone_id.startswith('-'):
            return ZoneOffset.of(zone_id)
        if zone_id.startswith('UTC') or zone_id.startswith('GMT'):
            return ZoneId._of_with_prefix(zone_id, 3, check_available)
        if zone_id.startswith('UT'):
            return ZoneId._of_with_prefix(zone_id, 2, check_available)
        return ZoneRegion._of_id(zone_id, check_available)

    @staticmethod
    def _of_with_prefix(zone_id, prefix_length, check_available):
        prefix = zone_id[:prefix_length]
        if len(zone_id) == prefix_length:
            return ZoneId.ofOffset(prefix, ZoneOffset.UTC)
        if zone_id[prefix_length] not in '+-':
            return ZoneRegion._of_id(zone_id, check_available)
        try:
            offset = ZoneOffset.of(zone_id[prefix_length:])
            return ZoneId.ofOffset(prefix, offset)
        except DateTimeException as error:
            raise DateTimeException('Invalid ID for offset-based ZoneId: ' + zone_id, error)

    @staticmethod
    def ofOffset(prefix, offset):
        _require(prefix, 'prefix')
        _require(offset, 'offset')
        if not prefix:
            return offset
        if prefix not in ('GMT', 'UTC', 'UT'):
            raise _exc('java.lang.IllegalArgumentException', 'prefix should be GMT, UTC or UT, is: ' + prefix)
        if offset.getTotalSeconds() != 0:
            prefix = prefix + offset.getId()
        return ZoneRegion(prefix, offset.getRules())

    @staticmethod
    def _from(temporal):
        zone = temporal.query(TemporalQueries.ZONE)
        if zone is None:
            raise _unable('ZoneId', temporal)
        return zone

    def getId(self):
        raise _exc('java.lang.AbstractMethodError', 'java.time.ZoneId.getId')

    def getRules(self):
        raise _exc('java.lang.AbstractMethodError', 'java.time.ZoneId.getRules')

    def getDisplayName(self, style, locale):
        module = _format_module()
        return module.DateTimeFormatterBuilder().appendZoneText(style).toFormatter(locale).format(_ZoneTemporal(self))

    def normalized(self):
        try:
            rules = self.getRules()
            if rules.isFixedOffset():
                return rules.getOffset(Instant.EPOCH)
        except ZoneRulesException:
            pass
        return self

    def equals(self, other):
        return other is self or (isinstance(other, ZoneId) and self.getId() == other.getId())

    def hashCode(self):
        return String.hashCode(self.getId())

    def toString(self):
        return self.getId()


setattr(ZoneId, 'from', staticmethod(ZoneId._from))
_offset_lock = threading.Lock()
_offset_seconds_cache = {}
_offset_id_cache = {}


def _offset_digits(offset_id, position, preceded_by_colon):
    if preceded_by_colon and offset_id[position - 1] != ':':
        raise DateTimeException('Invalid ID for ZoneOffset, colon not found when expected: ' + offset_id)
    first, second = offset_id[position], offset_id[position + 1]
    if not ('0' <= first <= '9' and '0' <= second <= '9'):
        raise DateTimeException('Invalid ID for ZoneOffset, non numeric characters found: ' + offset_id)
    return (ord(first) - 48) * 10 + ord(second) - 48


@java_class('java.time.ZoneOffset')
class ZoneOffset(ZoneId, TemporalAccessor, TemporalAdjuster, Comparable):
    def __init__(self, total_seconds):
        self._total_seconds = total_seconds
        self._id = ZoneOffset._build_id(total_seconds)
        self._rules = None

    @staticmethod
    def _build_id(total_seconds):
        if total_seconds == 0:
            return 'Z'
        absolute = abs(total_seconds)
        hours, minutes, seconds = absolute // 3600, (absolute // 60) % 60, absolute % 60
        text = '%s%02d:%02d' % ('-' if total_seconds < 0 else '+', hours, minutes)
        if seconds != 0:
            text += ':%02d' % seconds
        return text

    @staticmethod
    def of(offset_id):
        _require(offset_id, 'offsetId')
        offset_id = _text(offset_id)
        with _offset_lock:
            cached = _offset_id_cache.get(offset_id)
        if cached is not None:
            return cached
        length = len(offset_id)
        if length == 2:
            offset_id = offset_id[0] + '0' + offset_id[1]
            length = 3
        if length == 3:
            hours, minutes, seconds = _offset_digits(offset_id, 1, False), 0, 0
        elif length == 5:
            hours, minutes, seconds = _offset_digits(offset_id, 1, False), _offset_digits(offset_id, 3, False), 0
        elif length == 6:
            hours, minutes, seconds = _offset_digits(offset_id, 1, False), _offset_digits(offset_id, 4, True), 0
        elif length == 7:
            hours, minutes, seconds = _offset_digits(offset_id, 1, False), _offset_digits(offset_id, 3, False), _offset_digits(offset_id, 5, False)
        elif length == 9:
            hours, minutes, seconds = _offset_digits(offset_id, 1, False), _offset_digits(offset_id, 4, True), _offset_digits(offset_id, 7, True)
        else:
            raise DateTimeException('Invalid ID for ZoneOffset, invalid format: ' + offset_id)
        first = offset_id[0]
        if first not in '+-':
            raise DateTimeException('Invalid ID for ZoneOffset, plus/minus not found when expected: ' + offset_id)
        if first == '-':
            return ZoneOffset.ofHoursMinutesSeconds(-hours, -minutes, -seconds)
        return ZoneOffset.ofHoursMinutesSeconds(hours, minutes, seconds)

    @staticmethod
    def ofHours(hours):
        return ZoneOffset.ofHoursMinutesSeconds(hours, 0, 0)

    @staticmethod
    def ofHoursMinutes(hours, minutes):
        return ZoneOffset.ofHoursMinutesSeconds(hours, minutes, 0)

    @staticmethod
    def ofHoursMinutesSeconds(hours, minutes, seconds):
        hours, minutes, seconds = _number(hours), _number(minutes), _number(seconds)
        ZoneOffset._validate(hours, minutes, seconds)
        return ZoneOffset.ofTotalSeconds(hours * 3600 + minutes * 60 + seconds)

    @staticmethod
    def _validate(hours, minutes, seconds):
        if hours < -18 or hours > 18:
            raise DateTimeException('Zone offset hours not in valid range: value %d is not in the range -18 to 18' % hours)
        if hours > 0:
            if minutes < 0 or seconds < 0:
                raise DateTimeException('Zone offset minutes and seconds must be positive because hours is positive')
        elif hours < 0:
            if minutes > 0 or seconds > 0:
                raise DateTimeException('Zone offset minutes and seconds must be negative because hours is negative')
        elif (minutes > 0 and seconds < 0) or (minutes < 0 and seconds > 0):
            raise DateTimeException('Zone offset minutes and seconds must have the same sign')
        if minutes < -59 or minutes > 59:
            raise DateTimeException('Zone offset minutes not in valid range: value %d is not in the range -59 to 59' % minutes)
        if seconds < -59 or seconds > 59:
            raise DateTimeException('Zone offset seconds not in valid range: value %d is not in the range -59 to 59' % seconds)
        if abs(hours) == 18 and (minutes != 0 or seconds != 0):
            raise DateTimeException('Zone offset not in valid range: -18:00 to +18:00')

    @staticmethod
    def ofTotalSeconds(total_seconds):
        total_seconds = _number(total_seconds)
        if total_seconds < -64800 or total_seconds > 64800:
            raise DateTimeException('Zone offset not in valid range: -18:00 to +18:00')
        if total_seconds % 900 == 0:
            with _offset_lock:
                result = _offset_seconds_cache.get(total_seconds)
                if result is None:
                    result = ZoneOffset(total_seconds)
                    _offset_seconds_cache[total_seconds] = result
                    _offset_id_cache.setdefault(result._id, result)
            return result
        return ZoneOffset(total_seconds)

    @staticmethod
    def _from(temporal):
        _require(temporal, 'temporal')
        offset = temporal.query(TemporalQueries.OFFSET)
        if offset is None:
            raise _unable('ZoneOffset', temporal)
        return offset

    def getTotalSeconds(self):
        return self._total_seconds

    def getId(self):
        return self._id

    def getRules(self):
        if self._rules is None:
            self._rules = ZoneRules(self)
        return self._rules

    def normalized(self):
        return self

    def isSupported(self, field):
        if isinstance(field, ChronoField):
            return field is ChronoField.OFFSET_SECONDS
        return field is not None and field.isSupportedBy(self)

    def range(self, field):
        return TemporalAccessor.range(self, field)

    def get(self, field):
        if field is ChronoField.OFFSET_SECONDS:
            return self._total_seconds
        if isinstance(field, ChronoField):
            raise _unsupported_field(field)
        return self.range(field).checkValidIntValue(self.getLong(field), field)

    def getLong(self, field):
        if field is ChronoField.OFFSET_SECONDS:
            return self._total_seconds
        if isinstance(field, ChronoField):
            raise _unsupported_field(field)
        return field.getFrom(self)

    def query(self, query):
        if query is TemporalQueries.OFFSET or query is TemporalQueries.ZONE:
            return self
        return TemporalAccessor.query(self, query)

    def adjustInto(self, temporal):
        return getattr(temporal, 'with')(ChronoField.OFFSET_SECONDS, self._total_seconds)

    def compareTo(self, other):
        return other._total_seconds - self._total_seconds

    def equals(self, other):
        return other is self or (isinstance(other, ZoneOffset) and self._total_seconds == other._total_seconds)

    def hashCode(self):
        return self._total_seconds

    def toString(self):
        return self._id


setattr(ZoneOffset, 'from', staticmethod(ZoneOffset._from))
ZoneOffset.UTC = ZoneOffset.ofTotalSeconds(0)
ZoneOffset.MIN = ZoneOffset.ofTotalSeconds(-64800)
ZoneOffset.MAX = ZoneOffset.ofTotalSeconds(64800)
_REGION_START = frozenset('abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ')
_REGION_REST = frozenset('abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789/~._+-')


@java_class('java.time.ZoneRegion')
class ZoneRegion(ZoneId):
    def __init__(self, identifier, rules):
        self._id = identifier
        self._rules = rules

    @staticmethod
    def _of_id(zone_id, check_available):
        _require(zone_id, 'zoneId')
        ZoneRegion._check_name(zone_id)
        rules = None
        try:
            rules = ZoneRulesProvider.getRules(zone_id, True)
        except ZoneRulesException:
            if check_available:
                raise
        return ZoneRegion(zone_id, rules)

    @staticmethod
    def _check_name(zone_id):
        if len(zone_id) < 2 or zone_id[0] not in _REGION_START or any(character not in _REGION_REST for character in zone_id):
            raise DateTimeException('Invalid ID for region-based ZoneId, invalid format: ' + zone_id)

    def getId(self):
        return self._id

    def getRules(self):
        return self._rules if self._rules is not None else ZoneRulesProvider.getRules(self._id, False)


ZoneId.SHORT_IDS = jcollections.UnmodifiableMap(jcollections.HashMap(dict(_SHORT_IDS)))


def _binary_search(values, key):
    low, high = 0, len(values) - 1
    while low <= high:
        middle = (low + high) >> 1
        value = values[middle]
        if value < key:
            low = middle + 1
        elif value > key:
            high = middle - 1
        else:
            return middle
    return -(low + 1)


def _local_key(date_time):
    return (date_time._date.toEpochDay() * SECONDS_PER_DAY + date_time._time.toSecondOfDay(), date_time._time._nano)


def _local_from_seconds(seconds):
    return LocalDateTime.ofEpochSecond(seconds, 0, ZoneOffset.UTC)


def _array_hash(values, hasher):
    result = 1
    for value in values:
        result = _int32(31 * result + hasher(value))
    return result


@java_class('java.time.zone.ZoneOffsetTransition')
class ZoneOffsetTransition(Comparable, Serializable):
    def __init__(self, epoch_second, offset_before, offset_after, transition=None):
        self._epoch_second = epoch_second
        self._offset_before = offset_before
        self._offset_after = offset_after
        self._transition = transition

    @staticmethod
    def of(transition, offset_before, offset_after):
        _require(transition, 'transition')
        _require(offset_before, 'offsetBefore')
        _require(offset_after, 'offsetAfter')
        if offset_before.equals(offset_after):
            raise _exc('java.lang.IllegalArgumentException', 'Offsets must not be equal')
        if transition.getNano() != 0:
            raise _exc('java.lang.IllegalArgumentException', 'Nano-of-second must be zero')
        return ZoneOffsetTransition(transition.toEpochSecond(offset_before), offset_before, offset_after, transition)

    def getInstant(self):
        return Instant.ofEpochSecond(self._epoch_second)

    def toEpochSecond(self):
        return self._epoch_second

    def getDateTimeBefore(self):
        if self._transition is None:
            self._transition = LocalDateTime.ofEpochSecond(self._epoch_second, 0, self._offset_before)
        return self._transition

    def getDateTimeAfter(self):
        return self.getDateTimeBefore().plusSeconds(self._duration_seconds())

    def getOffsetBefore(self):
        return self._offset_before

    def getOffsetAfter(self):
        return self._offset_after

    def _duration_seconds(self):
        return self._offset_after._total_seconds - self._offset_before._total_seconds

    def getDuration(self):
        return Duration.ofSeconds(self._duration_seconds())

    def isGap(self):
        return self._offset_after._total_seconds > self._offset_before._total_seconds

    def isOverlap(self):
        return self._offset_after._total_seconds < self._offset_before._total_seconds

    def isValidOffset(self, offset):
        if self.isGap():
            return False
        return self._offset_before.equals(offset) or self._offset_after.equals(offset)

    def getValidOffsets(self):
        if self.isGap():
            return _unmodifiable_list(())
        return _unmodifiable_list((self._offset_before, self._offset_after))

    def compareTo(self, other):
        return _compare(self._epoch_second, other._epoch_second)

    def equals(self, other):
        return other is self or (isinstance(other, ZoneOffsetTransition) and self._epoch_second == other._epoch_second and
                                 self._offset_before.equals(other._offset_before) and self._offset_after.equals(other._offset_after))

    def hashCode(self):
        return _int32(self.getDateTimeBefore().hashCode() ^ self._offset_before.hashCode() ^ _rotate_left(self._offset_after.hashCode(), 16))

    def toString(self):
        return 'Transition[%s at %s%s to %s]' % ('Gap' if self.isGap() else 'Overlap', self.getDateTimeBefore().toString(),
                                                 self._offset_before.toString(), self._offset_after.toString())


@java_class('java.time.zone.ZoneOffsetTransitionRule$TimeDefinition')
class TimeDefinition(Enum):
    def createDateTime(self, date_time, standard_offset, wall_offset):
        if self is TimeDefinition.UTC:
            return date_time.plusSeconds(wall_offset.getTotalSeconds() - ZoneOffset.UTC.getTotalSeconds())
        if self is TimeDefinition.STANDARD:
            return date_time.plusSeconds(wall_offset.getTotalSeconds() - standard_offset.getTotalSeconds())
        return date_time


define_enum(TimeDefinition, ('UTC', 'WALL', 'STANDARD'))


@java_class('java.time.zone.ZoneOffsetTransitionRule')
class ZoneOffsetTransitionRule(Serializable):
    TimeDefinition = TimeDefinition

    def __init__(self, month, day_of_month_indicator, day_of_week, time, time_end_of_day, time_definition, standard_offset, offset_before,
                 offset_after):
        self._month = month
        self._dom = day_of_month_indicator
        self._dow = day_of_week
        self._time = time
        self._time_end_of_day = time_end_of_day
        self._time_definition = time_definition
        self._standard_offset = standard_offset
        self._offset_before = offset_before
        self._offset_after = offset_after

    @staticmethod
    def of(month, day_of_month_indicator, day_of_week, time, time_end_of_day, time_definition, standard_offset, offset_before, offset_after):
        _require(month, 'month')
        _require(time, 'time')
        _require(time_definition, 'timeDefnition')
        _require(standard_offset, 'standardOffset')
        _require(offset_before, 'offsetBefore')
        _require(offset_after, 'offsetAfter')
        day_of_month_indicator = _number(day_of_month_indicator)
        if day_of_month_indicator < -28 or day_of_month_indicator > 31 or day_of_month_indicator == 0:
            raise _exc('java.lang.IllegalArgumentException', 'Day of month indicator must be between -28 and 31 inclusive excluding zero')
        if time_end_of_day and not time.equals(LocalTime.MIDNIGHT):
            raise _exc('java.lang.IllegalArgumentException', 'Time must be midnight when end of day flag is true')
        if time.getNano() != 0:
            raise _exc('java.lang.IllegalArgumentException', "Time's nano-of-second must be zero")
        return ZoneOffsetTransitionRule(month, day_of_month_indicator, day_of_week, time, bool(time_end_of_day), time_definition, standard_offset,
                                        offset_before, offset_after)

    def getMonth(self):
        return self._month

    def getDayOfMonthIndicator(self):
        return self._dom

    def getDayOfWeek(self):
        return self._dow

    def getLocalTime(self):
        return self._time

    def isMidnightEndOfDay(self):
        return self._time_end_of_day

    def getTimeDefinition(self):
        return self._time_definition

    def getStandardOffset(self):
        return self._standard_offset

    def getOffsetBefore(self):
        return self._offset_before

    def getOffsetAfter(self):
        return self._offset_after

    def createTransition(self, year):
        year = _number(year)
        if self._dom < 0:
            date = LocalDate.of(year, self._month, self._month.length(IsoChronology.INSTANCE.isLeapYear(year)) + 1 + self._dom)
            if self._dow is not None:
                date = getattr(date, 'with')(TemporalAdjusters.previousOrSame(self._dow))
        else:
            date = LocalDate.of(year, self._month, self._dom)
            if self._dow is not None:
                date = getattr(date, 'with')(TemporalAdjusters.nextOrSame(self._dow))
        if self._time_end_of_day:
            date = date.plusDays(1)
        local = LocalDateTime.of(date, self._time)
        transition = self._time_definition.createDateTime(local, self._standard_offset, self._offset_before)
        return ZoneOffsetTransition(transition.toEpochSecond(self._offset_before), self._offset_before, self._offset_after, transition)

    def equals(self, other):
        return other is self or (isinstance(other, ZoneOffsetTransitionRule) and self._month is other._month and self._dom == other._dom and
                                 self._dow is other._dow and self._time_definition is other._time_definition and
                                 self._time.equals(other._time) and self._time_end_of_day == other._time_end_of_day and
                                 self._standard_offset.equals(other._standard_offset) and self._offset_before.equals(other._offset_before) and
                                 self._offset_after.equals(other._offset_after))

    def hashCode(self):
        value = (((self._time.toSecondOfDay() + (1 if self._time_end_of_day else 0)) << 15) + (self._month.ordinal() << 11) +
                 ((self._dom + 32) << 5) + ((7 if self._dow is None else self._dow.ordinal()) << 2) + self._time_definition.ordinal())
        return _int32(value ^ self._standard_offset.hashCode() ^ self._offset_before.hashCode() ^ self._offset_after.hashCode())

    def toString(self):
        parts = ['TransitionRule[', 'Gap ' if self._offset_before.compareTo(self._offset_after) > 0 else 'Overlap ',
                 self._offset_before.toString(), ' to ', self._offset_after.toString(), ', ']
        if self._dow is not None:
            if self._dom == -1:
                parts.append('%s on or before last day of %s' % (self._dow.name(), self._month.name()))
            elif self._dom < 0:
                parts.append('%s on or before last day minus %d of %s' % (self._dow.name(), -self._dom - 1, self._month.name()))
            else:
                parts.append('%s on or after %s %d' % (self._dow.name(), self._month.name(), self._dom))
        else:
            parts.append('%s %d' % (self._month.name(), self._dom))
        parts.append(' at %s %s, standard offset %s]' % ('24:00' if self._time_end_of_day else self._time.toString(), self._time_definition.toString(),
                                                         self._standard_offset.toString()))
        return ''.join(parts)


_LAST_CACHED_YEAR = 2100


@java_class('java.time.zone.ZoneRules')
class ZoneRules(Serializable):
    def __init__(self, *arguments):
        if len(arguments) == 1:
            offset = arguments[0]
            self._standard_transitions = ()
            self._standard_offsets = (offset,)
            self._savings_instant_transitions = ()
            self._savings_local_transitions = ()
            self._wall_offsets = (offset,)
            self._last_rules = ()
        else:
            standard_transitions, standard_offsets, savings_transitions, wall_offsets, last_rules = arguments
            self._standard_transitions = tuple(standard_transitions)
            self._standard_offsets = tuple(standard_offsets)
            self._savings_instant_transitions = tuple(savings_transitions)
            self._wall_offsets = tuple(wall_offsets)
            self._last_rules = tuple(last_rules)
            local = []
            for index, epoch_second in enumerate(self._savings_instant_transitions):
                before = self._wall_offsets[index]._total_seconds
                after = self._wall_offsets[index + 1]._total_seconds
                before_local = epoch_second + before
                after_local = epoch_second + after
                if after > before:
                    local.append(before_local)
                    local.append(after_local)
                else:
                    local.append(after_local)
                    local.append(before_local)
            self._savings_local_transitions = tuple(local)
        self._savings_local_keys = tuple((value, 0) for value in self._savings_local_transitions)
        self._last_rules_cache = {}
        self._cache_lock = threading.Lock()

    @staticmethod
    def of(*arguments):
        if len(arguments) == 1:
            return ZoneRules(_require(arguments[0], 'offset'))
        base_standard, base_wall, standard_list, transition_list, last_rules = arguments
        _require(base_standard, 'baseStandardOffset')
        _require(base_wall, 'baseWallOffset')
        _require(standard_list, 'standardOffsetTransitionList')
        _require(transition_list, 'transitionList')
        _require(last_rules, 'lastRules')
        last_rules = list(last_rules)
        if len(last_rules) > 16:
            raise _exc('java.lang.IllegalArgumentException', 'Too many transition rules')
        standard_list = list(standard_list)
        transition_list = list(transition_list)
        return ZoneRules([item.toEpochSecond() for item in standard_list], [base_standard] + [item.getOffsetAfter() for item in standard_list],
                         [item.toEpochSecond() for item in transition_list], [base_wall] + [item.getOffsetAfter() for item in transition_list],
                         last_rules)

    def isFixedOffset(self):
        return not self._savings_instant_transitions

    def getOffset(self, value):
        if isinstance(value, Instant):
            if not self._savings_instant_transitions:
                return self._wall_offsets[0]
            epoch_second = value._seconds
            transitions = self._savings_instant_transitions
            if self._last_rules and epoch_second > transitions[-1]:
                year = self._find_year(epoch_second, self._wall_offsets[-1])
                found = None
                for transition in self._find_transition_array(year):
                    found = transition
                    if epoch_second < transition._epoch_second:
                        return transition._offset_before
                return found._offset_after
            index = _binary_search(transitions, epoch_second)
            if index < 0:
                index = -index - 2
            return self._wall_offsets[index + 1]
        info = self._offset_info(value)
        if isinstance(info, ZoneOffsetTransition):
            return info._offset_before
        return info

    def getValidOffsets(self, local_date_time):
        info = self._offset_info(local_date_time)
        if isinstance(info, ZoneOffsetTransition):
            return info.getValidOffsets()
        return _unmodifiable_list((info,))

    def getTransition(self, local_date_time):
        info = self._offset_info(local_date_time)
        return info if isinstance(info, ZoneOffsetTransition) else None

    def _offset_info(self, local_date_time):
        if not self._savings_instant_transitions:
            return self._wall_offsets[0]
        key = _local_key(local_date_time)
        locals_ = self._savings_local_transitions
        if self._last_rules and key > (locals_[-1], 0):
            info = None
            for transition in self._find_transition_array(local_date_time._date._year):
                info = self._find_offset_info(key, transition)
                if isinstance(info, ZoneOffsetTransition) or info.equals(transition._offset_before):
                    return info
            return info
        index = _binary_search(self._savings_local_keys, key)
        if index == -1:
            return self._wall_offsets[0]
        if index < 0:
            index = -index - 2
        elif index < len(locals_) - 1 and locals_[index] == locals_[index + 1]:
            index += 1
        if index & 1 == 0:
            before_local = locals_[index]
            after_local = locals_[index + 1]
            offset_before = self._wall_offsets[index // 2]
            offset_after = self._wall_offsets[index // 2 + 1]
            if offset_after._total_seconds > offset_before._total_seconds:
                return ZoneOffsetTransition(before_local - offset_before._total_seconds, offset_before, offset_after,
                                            _local_from_seconds(before_local))
            return ZoneOffsetTransition(after_local - offset_before._total_seconds, offset_before, offset_after, _local_from_seconds(after_local))
        return self._wall_offsets[index // 2 + 1]

    @staticmethod
    def _find_offset_info(key, transition):
        before = (transition._epoch_second + transition._offset_before._total_seconds, 0)
        after = (transition._epoch_second + transition._offset_after._total_seconds, 0)
        if transition.isGap():
            if key < before:
                return transition._offset_before
            if key < after:
                return transition
            return transition._offset_after
        if not key < before:
            return transition._offset_after
        if key < after:
            return transition._offset_before
        return transition

    def _find_transition_array(self, year):
        with self._cache_lock:
            cached = self._last_rules_cache.get(year)
        if cached is not None:
            return cached
        result = tuple(rule.createTransition(year) for rule in self._last_rules)
        if year < _LAST_CACHED_YEAR:
            with self._cache_lock:
                self._last_rules_cache[year] = result
        return result

    @staticmethod
    def _find_year(epoch_second, offset):
        local_second = epoch_second + offset._total_seconds
        return java_civil.gregorian_date(local_second // SECONDS_PER_DAY)[0]

    def getStandardOffset(self, instant):
        if not self._savings_instant_transitions:
            return self._standard_offsets[0]
        index = _binary_search(self._standard_transitions, instant._seconds)
        if index < 0:
            index = -index - 2
        return self._standard_offsets[index + 1]

    def getDaylightSavings(self, instant):
        if not self._savings_instant_transitions:
            return Duration.ZERO
        return Duration.ofSeconds(self.getOffset(instant)._total_seconds - self.getStandardOffset(instant)._total_seconds)

    def isDaylightSavings(self, instant):
        return not self.getStandardOffset(instant).equals(self.getOffset(instant))

    def isValidOffset(self, local_date_time, offset):
        return self.getValidOffsets(local_date_time).contains(offset)

    def nextTransition(self, instant):
        transitions = self._savings_instant_transitions
        if not transitions:
            return None
        epoch_second = instant._seconds
        last_historic = transitions[-1]
        if self._last_rules and epoch_second >= last_historic:
            year = self._find_year(epoch_second, self._wall_offsets[-1])
            for transition in self._find_transition_array(year):
                if epoch_second < transition._epoch_second:
                    return transition
            if year < _YEAR_MAX:
                following = self._find_transition_array(year + 1)
                if following:
                    return following[0]
            return None
        if epoch_second >= last_historic:
            return None
        index = _binary_search(transitions, epoch_second)
        index = -index - 1 if index < 0 else index + 1
        return ZoneOffsetTransition(transitions[index], self._wall_offsets[index], self._wall_offsets[index + 1])

    def previousTransition(self, instant):
        transitions = self._savings_instant_transitions
        if not transitions:
            return None
        epoch_second = instant._seconds
        if instant._nanos > 0 and epoch_second < _LONG_MAX:
            epoch_second += 1
        last_historic = transitions[-1]
        if self._last_rules and epoch_second > last_historic:
            last_offset = self._wall_offsets[-1]
            year = self._find_year(epoch_second, last_offset)
            array = self._find_transition_array(year)
            for transition in reversed(array):
                if epoch_second > transition._epoch_second:
                    return transition
            last_historic_year = self._find_year(last_historic, last_offset)
            year -= 1
            if year > last_historic_year:
                array = self._find_transition_array(year)
                return array[-1]
        index = _binary_search(transitions, epoch_second)
        if index < 0:
            index = -index - 1
        if index <= 0:
            return None
        return ZoneOffsetTransition(transitions[index - 1], self._wall_offsets[index - 1], self._wall_offsets[index])

    def getTransitions(self):
        return _unmodifiable_list(ZoneOffsetTransition(epoch_second, self._wall_offsets[index], self._wall_offsets[index + 1])
                                  for index, epoch_second in enumerate(self._savings_instant_transitions))

    def getTransitionRules(self):
        return _unmodifiable_list(self._last_rules)

    def equals(self, other):
        if other is self:
            return True
        if not isinstance(other, ZoneRules):
            return False

        def same(left, right):
            return len(left) == len(right) and all(a.equals(b) for a, b in zip(left, right))
        return (self._standard_transitions == other._standard_transitions and same(self._standard_offsets, other._standard_offsets) and
                self._savings_instant_transitions == other._savings_instant_transitions and same(self._wall_offsets, other._wall_offsets) and
                same(self._last_rules, other._last_rules))

    def hashCode(self):
        def offset_hash(offset):
            return offset.hashCode()
        return _int32(_array_hash(self._standard_transitions, _long_hash) ^ _array_hash(self._standard_offsets, offset_hash) ^
                      _array_hash(self._savings_instant_transitions, _long_hash) ^ _array_hash(self._wall_offsets, offset_hash) ^
                      _array_hash(self._last_rules, offset_hash))

    def toString(self):
        return 'ZoneRules[currentStandardOffset=%s]' % self._standard_offsets[-1].toString()


def _posix_transition_rule(rule, standard, before, after):
    if rule[0] == 'M':
        _kind, month, week, weekday, seconds = rule
        end_of_day = seconds == SECONDS_PER_DAY
        shift, second_of_day = (0, 0) if end_of_day else divmod(seconds, SECONDS_PER_DAY)
        indicator = -1 + shift if week == 5 else 1 + (week - 1) * 7 + shift
        if (week == 5 and shift > 0) or indicator == 0 or indicator < -28 or indicator > 31:
            return None
        day_of_week = DayOfWeek.of(7 if weekday == 0 else weekday).plus(shift)
        return ZoneOffsetTransitionRule.of(Month.of(month), indicator, day_of_week, LocalTime.ofSecondOfDay(second_of_day), end_of_day,
                                           TimeDefinition.WALL, standard, before, after)
    if rule[0] == 'J':
        _kind, number, seconds = rule
        end_of_day = seconds == SECONDS_PER_DAY
        shift, second_of_day = (0, 0) if end_of_day else divmod(seconds, SECONDS_PER_DAY)
        number += shift
        if number < 1 or number > 365:
            return None
        date = LocalDate.ofYearDay(2001, number)
        return ZoneOffsetTransitionRule.of(date.getMonth(), date.getDayOfMonth(), None, LocalTime.ofSecondOfDay(second_of_day), end_of_day,
                                           TimeDefinition.WALL, standard, before, after)
    return None


def _footer_rules(zone_id, last_transition):
    from onegram.emulation import java_timezone
    data = java_timezone._zone_data(zone_id)
    if data is None:
        data = java_timezone._alias_data(zone_id)
    if data is None:
        return ()
    try:
        footer = java_timezone._parse_tzif(data)[3]
        if footer is None:
            return ()
        standard_seconds, daylight = java_timezone._posix_rule(footer)
    except (ValueError, IndexError):
        return ()
    if daylight is None:
        return ()
    daylight_seconds, start, end = daylight
    standard = ZoneOffset.ofTotalSeconds(standard_seconds)
    saving = ZoneOffset.ofTotalSeconds(daylight_seconds)
    rules = [_posix_transition_rule(start, standard, standard, saving), _posix_transition_rule(end, standard, saving, standard)]
    if any(rule is None for rule in rules):
        return ()
    year = java_civil.gregorian_date(last_transition // SECONDS_PER_DAY)[0] + 1
    return tuple(sorted(rules, key=lambda rule: rule.createTransition(year)._epoch_second))


def _tzdb_rules(zone_id):
    from onegram.emulation import java_timezone
    zone = java_timezone.ZoneInfo.make(zone_id)
    if zone is None:
        return None
    raw = zone._raw // 1000
    totals = [raw + value for value in zone._offsets]
    flags = zone._is_dsts
    initial_standard = totals[0]
    if flags and flags[0]:
        initial_standard = next((totals[index] for index, flag in enumerate(flags) if not flag), totals[0])
    initial_wall = totals[0]
    standard_transitions, standard_offsets = [], [ZoneOffset.ofTotalSeconds(initial_standard)]
    savings_transitions, wall_offsets = [], [ZoneOffset.ofTotalSeconds(initial_wall)]
    current_standard, previous_standard, previous_wall = initial_standard, initial_standard, initial_wall
    for epoch_second, kind in zip(zone._transitions, zone._types):
        total = totals[kind]
        if not flags[kind]:
            current_standard = total
        if total != previous_wall:
            savings_transitions.append(epoch_second)
            wall_offsets.append(ZoneOffset.ofTotalSeconds(total))
            previous_wall = total
        if current_standard != previous_standard:
            standard_transitions.append(epoch_second)
            standard_offsets.append(ZoneOffset.ofTotalSeconds(current_standard))
            previous_standard = current_standard
    if not savings_transitions:
        return ZoneRules(wall_offsets[0])
    last_rules = _footer_rules(zone_id, savings_transitions[-1])
    if last_rules:
        savings_transitions, wall_offsets = _trim_rule_years(savings_transitions, wall_offsets, last_rules)
    return ZoneRules(standard_transitions, standard_offsets, savings_transitions, wall_offsets, last_rules)


def _trim_rule_years(transitions, offsets, rules):
    def year_of(index):
        return java_civil.gregorian_date((transitions[index] + offsets[index]._total_seconds) // SECONDS_PER_DAY)[0]

    count = len(rules)
    position = len(transitions)
    earliest_end = None
    while position >= count:
        start = position - count
        year = year_of(start)
        if year_of(position - 1) != year or (start > 0 and year_of(start - 1) == year):
            break
        generated = [rule.createTransition(year) for rule in rules]
        if any(generated[index]._epoch_second != transitions[start + index] or not generated[index]._offset_before.equals(offsets[start + index]) or
               not generated[index]._offset_after.equals(offsets[start + index + 1]) for index in range(count)):
            break
        earliest_end = position
        position = start
    if earliest_end is None:
        return transitions, offsets
    return transitions[:earliest_end], offsets[:earliest_end + 1]


_provider_lock = threading.Lock()
_provider_rules = {}
_provider_ids = []


@java_class('java.time.zone.ZoneRulesProvider')
class ZoneRulesProvider(JavaObject):
    @staticmethod
    def _identifiers():
        with _provider_lock:
            if not _provider_ids:
                from onegram.emulation import java_timezone
                identifiers = set(java_timezone.ZoneInfo.identifiers())
                identifiers.discard('GMT+0')
                identifiers.discard('GMT-0')
                _provider_ids.append(frozenset(identifiers))
            return _provider_ids[0]

    @staticmethod
    def getAvailableZoneIds():
        return jcollections.UnmodifiableSet(jcollections.HashSet(sorted(ZoneRulesProvider._identifiers())))

    @staticmethod
    def getRules(zone_id, for_caching):
        _require(zone_id, 'zoneId')
        zone_id = _text(zone_id)
        with _provider_lock:
            rules = _provider_rules.get(zone_id)
        if rules is not None:
            return rules
        if zone_id not in ZoneRulesProvider._identifiers():
            raise ZoneRulesException('Unknown time-zone ID: ' + zone_id)
        rules = _tzdb_rules(zone_id)
        if rules is None:
            raise ZoneRulesException('Unknown time-zone ID: ' + zone_id)
        with _provider_lock:
            _provider_rules[zone_id] = rules
        return rules

    @staticmethod
    def refresh():
        return False


def _is_leap(year):
    return (year & 3) == 0 and (year % 100 != 0 or year % 400 == 0)


def _month_length(year, month):
    if month == 2:
        return 29 if _is_leap(year) else 28
    return 30 if month in (4, 6, 9, 11) else 31


def _clock_of(argument):
    if argument is None:
        raise _exc('java.lang.NullPointerException', 'clock')
    if isinstance(argument, ZoneId):
        return Clock.system(argument)
    return argument


def _now_clock(arguments):
    return _clock_of(arguments[0]) if arguments else Clock.systemDefaultZone()


def _month_value(month):
    return month.getValue() if isinstance(month, Month) else _number(month)


@java_class('java.time.LocalDate')
class LocalDate(ChronoLocalDate, Serializable):
    def __init__(self, year, month, day):
        self._year = year
        self._month = month
        self._day = day

    @staticmethod
    def now(*arguments):
        clock = _now_clock(arguments)
        now = clock.instant()
        offset = clock.getZone().getRules().getOffset(now)
        return LocalDate.ofEpochDay((now._seconds + offset._total_seconds) // SECONDS_PER_DAY)

    @staticmethod
    def of(year, month, day_of_month):
        year = ChronoField.YEAR.checkValidValue(year)
        month = ChronoField.MONTH_OF_YEAR.checkValidValue(_month_value(month))
        day_of_month = ChronoField.DAY_OF_MONTH.checkValidValue(day_of_month)
        return LocalDate._create(year, month, day_of_month)

    @staticmethod
    def ofYearDay(year, day_of_year):
        year = ChronoField.YEAR.checkValidValue(year)
        day_of_year = ChronoField.DAY_OF_YEAR.checkValidValue(day_of_year)
        leap = _is_leap(year)
        if day_of_year == 366 and not leap:
            raise DateTimeException("Invalid date 'DayOfYear 366' as '%d' is not a leap year" % year)
        month = Month.of((day_of_year - 1) // 31 + 1)
        month_end = month.firstDayOfYear(leap) + month.length(leap) - 1
        if day_of_year > month_end:
            month = month.plus(1)
        day = day_of_year - month.firstDayOfYear(leap) + 1
        return LocalDate(year, month.getValue(), day)

    @staticmethod
    def ofInstant(instant, zone):
        _require(instant, 'instant')
        _require(zone, 'zone')
        offset = zone.getRules().getOffset(instant)
        return LocalDate.ofEpochDay((instant._seconds + offset._total_seconds) // SECONDS_PER_DAY)

    @staticmethod
    def ofEpochDay(epoch_day):
        epoch_day = ChronoField.EPOCH_DAY.checkValidValue(epoch_day)
        year, month, day = java_civil.gregorian_date(epoch_day)
        ChronoField.YEAR.checkValidValue(year)
        return LocalDate(year, month, day)

    @staticmethod
    def _from(temporal):
        _require(temporal, 'temporal')
        date = temporal.query(TemporalQueries.LOCAL_DATE)
        if date is None:
            raise _unable('LocalDate', temporal)
        return date

    @staticmethod
    def parse(text, *formatter):
        module = _format_module()
        chosen = formatter[0] if formatter else module.DateTimeFormatter.ISO_LOCAL_DATE
        _require(chosen, 'formatter')
        return chosen.parse(text, LocalDate._from)

    @staticmethod
    def _create(year, month, day):
        if day > 28:
            length = _month_length(year, month)
            if day > length:
                if day == 29:
                    raise DateTimeException("Invalid date 'February 29' as '%d' is not a leap year" % year)
                raise DateTimeException("Invalid date '%s %d'" % (Month.of(month).name(), day))
        return LocalDate(year, month, day)

    @staticmethod
    def _resolve_previous_valid(year, month, day):
        return LocalDate(year, month, min(day, _month_length(year, month)))

    def isSupported(self, field_or_unit):
        if isinstance(field_or_unit, ChronoField):
            return field_or_unit.isDateBased()
        if isinstance(field_or_unit, ChronoUnit):
            return field_or_unit.isDateBased()
        return field_or_unit is not None and field_or_unit.isSupportedBy(self)

    def range(self, field):
        if isinstance(field, ChronoField):
            if field.isDateBased():
                if field is ChronoField.DAY_OF_MONTH:
                    return ValueRange.of(1, self.lengthOfMonth())
                if field is ChronoField.DAY_OF_YEAR:
                    return ValueRange.of(1, self.lengthOfYear())
                if field is ChronoField.ALIGNED_WEEK_OF_MONTH:
                    return ValueRange.of(1, 4 if self._month == 2 and not self.isLeapYear() else 5)
                if field is ChronoField.YEAR_OF_ERA:
                    return ValueRange.of(1, _YEAR_MAX + 1) if self._year <= 0 else ValueRange.of(1, _YEAR_MAX)
                return field.range()
            raise _unsupported_field(field)
        return field.rangeRefinedBy(self)

    def get(self, field):
        if isinstance(field, ChronoField):
            return self._get(field)
        return ChronoLocalDate.get(self, field)

    def getLong(self, field):
        if isinstance(field, ChronoField):
            if field is ChronoField.EPOCH_DAY:
                return self.toEpochDay()
            if field is ChronoField.PROLEPTIC_MONTH:
                return self._proleptic_month()
            return self._get(field)
        return field.getFrom(self)

    def _get(self, field):
        if field is ChronoField.DAY_OF_WEEK:
            return self._day_of_week()
        if field is ChronoField.ALIGNED_DAY_OF_WEEK_IN_MONTH:
            return (self._day - 1) % 7 + 1
        if field is ChronoField.ALIGNED_DAY_OF_WEEK_IN_YEAR:
            return (self.getDayOfYear() - 1) % 7 + 1
        if field is ChronoField.DAY_OF_MONTH:
            return self._day
        if field is ChronoField.DAY_OF_YEAR:
            return self.getDayOfYear()
        if field is ChronoField.EPOCH_DAY:
            raise _invalid_get(field)
        if field is ChronoField.ALIGNED_WEEK_OF_MONTH:
            return (self._day - 1) // 7 + 1
        if field is ChronoField.ALIGNED_WEEK_OF_YEAR:
            return (self.getDayOfYear() - 1) // 7 + 1
        if field is ChronoField.MONTH_OF_YEAR:
            return self._month
        if field is ChronoField.PROLEPTIC_MONTH:
            raise _invalid_get(field)
        if field is ChronoField.YEAR_OF_ERA:
            return self._year if self._year >= 1 else 1 - self._year
        if field is ChronoField.YEAR:
            return self._year
        if field is ChronoField.ERA:
            return 1 if self._year >= 1 else 0
        raise _unsupported_field(field)

    def _proleptic_month(self):
        return self._year * 12 + self._month - 1

    def _day_of_week(self):
        return (self.toEpochDay() + 3) % 7 + 1

    def getChronology(self):
        return IsoChronology.INSTANCE

    def getEra(self):
        return IsoEra.CE if self._year >= 1 else IsoEra.BCE

    def getYear(self):
        return self._year

    def getMonthValue(self):
        return self._month

    def getMonth(self):
        return _MONTHS[self._month - 1]

    def getDayOfMonth(self):
        return self._day

    def getDayOfYear(self):
        return self.getMonth().firstDayOfYear(self.isLeapYear()) + self._day - 1

    def getDayOfWeek(self):
        return _DAYS_OF_WEEK[self._day_of_week() - 1]

    def isLeapYear(self):
        return _is_leap(self._year)

    def lengthOfMonth(self):
        return _month_length(self._year, self._month)

    def lengthOfYear(self):
        return 366 if self.isLeapYear() else 365

    def _with(self, *arguments):
        if len(arguments) == 1:
            adjuster = arguments[0]
            if isinstance(adjuster, LocalDate):
                return adjuster
            return _adjust_into(adjuster, self)
        field, new_value = arguments[0], _number(arguments[1])
        if isinstance(field, ChronoField):
            field.checkValidValue(new_value)
            if field is ChronoField.DAY_OF_WEEK:
                return self.plusDays(new_value - self._day_of_week())
            if field is ChronoField.ALIGNED_DAY_OF_WEEK_IN_MONTH:
                return self.plusDays(new_value - self.getLong(ChronoField.ALIGNED_DAY_OF_WEEK_IN_MONTH))
            if field is ChronoField.ALIGNED_DAY_OF_WEEK_IN_YEAR:
                return self.plusDays(new_value - self.getLong(ChronoField.ALIGNED_DAY_OF_WEEK_IN_YEAR))
            if field is ChronoField.DAY_OF_MONTH:
                return self.withDayOfMonth(new_value)
            if field is ChronoField.DAY_OF_YEAR:
                return self.withDayOfYear(new_value)
            if field is ChronoField.EPOCH_DAY:
                return LocalDate.ofEpochDay(new_value)
            if field is ChronoField.ALIGNED_WEEK_OF_MONTH:
                return self.plusWeeks(new_value - self.getLong(ChronoField.ALIGNED_WEEK_OF_MONTH))
            if field is ChronoField.ALIGNED_WEEK_OF_YEAR:
                return self.plusWeeks(new_value - self.getLong(ChronoField.ALIGNED_WEEK_OF_YEAR))
            if field is ChronoField.MONTH_OF_YEAR:
                return self.withMonth(new_value)
            if field is ChronoField.PROLEPTIC_MONTH:
                return self.plusMonths(new_value - self._proleptic_month())
            if field is ChronoField.YEAR_OF_ERA:
                return self.withYear(new_value if self._year >= 1 else 1 - new_value)
            if field is ChronoField.YEAR:
                return self.withYear(new_value)
            if field is ChronoField.ERA:
                return self if self.getLong(ChronoField.ERA) == new_value else self.withYear(1 - self._year)
            raise _unsupported_field(field)
        return field.adjustInto(self, new_value)

    def withYear(self, year):
        year = _number(year)
        if self._year == year:
            return self
        ChronoField.YEAR.checkValidValue(year)
        return LocalDate._resolve_previous_valid(year, self._month, self._day)

    def withMonth(self, month):
        month = _number(month)
        if self._month == month:
            return self
        ChronoField.MONTH_OF_YEAR.checkValidValue(month)
        return LocalDate._resolve_previous_valid(self._year, month, self._day)

    def withDayOfMonth(self, day_of_month):
        day_of_month = _number(day_of_month)
        if self._day == day_of_month:
            return self
        return LocalDate.of(self._year, self._month, day_of_month)

    def withDayOfYear(self, day_of_year):
        day_of_year = _number(day_of_year)
        if self.getDayOfYear() == day_of_year:
            return self
        return LocalDate.ofYearDay(self._year, day_of_year)

    def plus(self, *arguments):
        if len(arguments) == 1:
            amount = arguments[0]
            if isinstance(amount, Period):
                return self.plusMonths(amount.toTotalMonths()).plusDays(amount.getDays())
            return _require(amount, 'amountToAdd').addTo(self)
        amount, unit = _number(arguments[0]), arguments[1]
        if isinstance(unit, ChronoUnit):
            if unit is ChronoUnit.DAYS:
                return self.plusDays(amount)
            if unit is ChronoUnit.WEEKS:
                return self.plusWeeks(amount)
            if unit is ChronoUnit.MONTHS:
                return self.plusMonths(amount)
            if unit is ChronoUnit.YEARS:
                return self.plusYears(amount)
            if unit is ChronoUnit.DECADES:
                return self.plusYears(_mul(amount, 10))
            if unit is ChronoUnit.CENTURIES:
                return self.plusYears(_mul(amount, 100))
            if unit is ChronoUnit.MILLENNIA:
                return self.plusYears(_mul(amount, 1000))
            if unit is ChronoUnit.ERAS:
                return getattr(self, 'with')(ChronoField.ERA, _add(self.getLong(ChronoField.ERA), amount))
            raise _unsupported_unit(unit)
        return unit.addTo(self, amount)

    def plusYears(self, years):
        years = _number(years)
        if years == 0:
            return self
        year = ChronoField.YEAR.checkValidIntValue(_wrap64(self._year + years))
        return LocalDate._resolve_previous_valid(year, self._month, self._day)

    def plusMonths(self, months):
        months = _number(months)
        if months == 0:
            return self
        calculated = _wrap64(self._year * 12 + (self._month - 1) + months)
        year = ChronoField.YEAR.checkValidIntValue(calculated // 12)
        return LocalDate._resolve_previous_valid(year, calculated % 12 + 1, self._day)

    def plusWeeks(self, weeks):
        return self.plusDays(_mul(_number(weeks), 7))

    def plusDays(self, days):
        days = _number(days)
        if days == 0:
            return self
        return LocalDate.ofEpochDay(_add(self.toEpochDay(), days))

    def minus(self, *arguments):
        if len(arguments) == 1:
            amount = arguments[0]
            if isinstance(amount, Period):
                return self.minusMonths(amount.toTotalMonths()).minusDays(amount.getDays())
            return _require(amount, 'amountToSubtract').subtractFrom(self)
        return Temporal.minus(self, *arguments)

    def minusYears(self, years):
        years = _number(years)
        return self.plusYears(_LONG_MAX).plusYears(1) if years == _LONG_MIN else self.plusYears(-years)

    def minusMonths(self, months):
        months = _number(months)
        return self.plusMonths(_LONG_MAX).plusMonths(1) if months == _LONG_MIN else self.plusMonths(-months)

    def minusWeeks(self, weeks):
        weeks = _number(weeks)
        return self.plusWeeks(_LONG_MAX).plusWeeks(1) if weeks == _LONG_MIN else self.plusWeeks(-weeks)

    def minusDays(self, days):
        days = _number(days)
        return self.plusDays(_LONG_MAX).plusDays(1) if days == _LONG_MIN else self.plusDays(-days)

    def query(self, query):
        if query is TemporalQueries.LOCAL_DATE:
            return self
        if _is_one_of(query, TemporalQueries.ZONE_ID, TemporalQueries.ZONE, TemporalQueries.OFFSET, TemporalQueries.LOCAL_TIME):
            return None
        if query is TemporalQueries.CHRONO:
            return IsoChronology.INSTANCE
        if query is TemporalQueries.PRECISION:
            return ChronoUnit.DAYS
        return _query_from(query, self)

    def adjustInto(self, temporal):
        return getattr(temporal, 'with')(ChronoField.EPOCH_DAY, self.toEpochDay())

    def until(self, *arguments):
        if len(arguments) == 1:
            end = LocalDate._from(arguments[0])
            total_months = end._proleptic_month() - self._proleptic_month()
            days = end._day - self._day
            if total_months > 0 and days < 0:
                total_months -= 1
                calculated = self.plusMonths(total_months)
                days = end.toEpochDay() - calculated.toEpochDay()
            elif total_months < 0 and days > 0:
                total_months += 1
                days -= end.lengthOfMonth()
            return Period.of(_int(_tdiv(total_months, 12)), _tmod(total_months, 12), days)
        end, unit = LocalDate._from(arguments[0]), arguments[1]
        if isinstance(unit, ChronoUnit):
            if unit is ChronoUnit.DAYS:
                return self._days_until(end)
            if unit is ChronoUnit.WEEKS:
                return _tdiv(self._days_until(end), 7)
            if unit is ChronoUnit.MONTHS:
                return self._months_until(end)
            if unit is ChronoUnit.YEARS:
                return _tdiv(self._months_until(end), 12)
            if unit is ChronoUnit.DECADES:
                return _tdiv(self._months_until(end), 120)
            if unit is ChronoUnit.CENTURIES:
                return _tdiv(self._months_until(end), 1200)
            if unit is ChronoUnit.MILLENNIA:
                return _tdiv(self._months_until(end), 12000)
            if unit is ChronoUnit.ERAS:
                return end.getLong(ChronoField.ERA) - self.getLong(ChronoField.ERA)
            raise _unsupported_unit(unit)
        return unit.between(self, end)

    def _days_until(self, end):
        return end.toEpochDay() - self.toEpochDay()

    def _months_until(self, end):
        packed1 = self._proleptic_month() * 32 + self._day
        packed2 = end._proleptic_month() * 32 + end._day
        return _tdiv(packed2 - packed1, 32)

    def datesUntil(self, end_exclusive, *step):
        from onegram import jstreams
        _require(end_exclusive, 'endExclusive')
        end = end_exclusive.toEpochDay()
        start = self.toEpochDay()
        if not step:
            if end < start:
                raise _exc('java.lang.IllegalArgumentException', '%s < %s' % (end_exclusive.toString(), self.toString()))
            return jstreams.Stream(LocalDate.ofEpochDay(day) for day in range(start, end))
        period = _require(step[0], 'step')
        months = period.toTotalMonths()
        days = period.getDays()
        if (months < 0 < days) or (days < 0 < months):
            raise _exc('java.lang.IllegalArgumentException', 'period months and days are of opposite sign')
        if months == 0 and days == 0:
            raise _exc('java.lang.IllegalArgumentException', 'step is zero')
        until = end - start
        sign = 1 if months > 0 or days > 0 else -1
        if (sign < 0) != (until < 0):
            raise _exc('java.lang.IllegalArgumentException', '%s %s %s' % (end_exclusive.toString(), '>' if sign < 0 else '<', self.toString()))
        if until == 0:
            return jstreams.Stream(iter(()))
        if months == 0:
            steps = _tdiv(until - sign, days)
            return jstreams.Stream(LocalDate.ofEpochDay(start + index * days) for index in range(steps + 1))
        steps = _tdiv(until * 1600, months * 48699 + days * 1600) + 1
        added_months = months * steps
        added_days = days * steps
        if months > 0:
            maximum_added_months = LocalDate.MAX._proleptic_month() - self._proleptic_month()
        else:
            maximum_added_months = self._proleptic_month() - LocalDate.MIN._proleptic_month()
        if added_months * sign > maximum_added_months or (self.plusMonths(added_months).toEpochDay() + added_days) * sign >= end * sign:
            steps -= 1
            added_months -= months
            added_days -= days
            if added_months * sign > maximum_added_months or (self.plusMonths(added_months).toEpochDay() + added_days) * sign >= end * sign:
                steps -= 1
        return jstreams.Stream(self.plusMonths(months * index).plusDays(days * index) for index in range(steps + 1))

    def format(self, formatter):
        return _require(formatter, 'formatter').format(self)

    def atTime(self, *arguments):
        if len(arguments) == 1:
            time_value = arguments[0]
            if isinstance(time_value, OffsetTime):
                return OffsetDateTime.of(LocalDateTime.of(self, time_value.toLocalTime()), time_value.getOffset())
            return LocalDateTime.of(self, time_value)
        return LocalDateTime.of(self, LocalTime.of(*arguments))

    def atStartOfDay(self, *zone):
        if not zone:
            return LocalDateTime.of(self, LocalTime.MIDNIGHT)
        zone = _require(zone[0], 'zone')
        local = self.atTime(LocalTime.MIDNIGHT)
        if not isinstance(zone, ZoneOffset):
            transition = zone.getRules().getTransition(local)
            if transition is not None and transition.isGap():
                local = transition.getDateTimeAfter()
        return ZonedDateTime.of(local, zone)

    def toEpochDay(self):
        return java_civil.gregorian_days(self._year, self._month, self._day)

    def toEpochSecond(self, time_value, offset):
        _require(time_value, 'time')
        _require(offset, 'offset')
        return self.toEpochDay() * SECONDS_PER_DAY + time_value.toSecondOfDay() - offset.getTotalSeconds()

    def _compare0(self, other):
        result = self._year - other._year
        if result == 0:
            result = self._month - other._month
            if result == 0:
                result = self._day - other._day
        return result

    def compareTo(self, other):
        if isinstance(other, LocalDate):
            return self._compare0(other)
        result = _compare(self.toEpochDay(), other.toEpochDay())
        return result if result != 0 else self.getChronology().compareTo(other.getChronology())

    def isAfter(self, other):
        if isinstance(other, LocalDate):
            return self._compare0(other) > 0
        return self.toEpochDay() > other.toEpochDay()

    def isBefore(self, other):
        if isinstance(other, LocalDate):
            return self._compare0(other) < 0
        return self.toEpochDay() < other.toEpochDay()

    def isEqual(self, other):
        if isinstance(other, LocalDate):
            return self._compare0(other) == 0
        return self.toEpochDay() == other.toEpochDay()

    def equals(self, other):
        return other is self or (isinstance(other, LocalDate) and self._compare0(other) == 0)

    def hashCode(self):
        return _int32((self._year & 0xFFFFF800) ^ ((self._year << 11) + (self._month << 6) + self._day))

    def toString(self):
        year = self._year
        if abs(year) < 1000:
            text = ('-%04d' % -year) if year < 0 else '%04d' % year
        else:
            text = ('+%d' % year) if year > 9999 else str(year)
        return '%s-%02d-%02d' % (text, self._month, self._day)


setattr(LocalDate, 'from', staticmethod(LocalDate._from))
LocalDate.MIN = LocalDate(_YEAR_MIN, 1, 1)
LocalDate.MAX = LocalDate(_YEAR_MAX, 12, 31)
LocalDate.EPOCH = LocalDate(1970, 1, 1)


def _fraction_text(nano):
    if nano % 1000000 == 0:
        return '.%03d' % (nano // 1000000)
    if nano % 1000 == 0:
        return '.%06d' % (nano // 1000)
    return '.%09d' % nano


@java_class('java.time.LocalTime')
class LocalTime(Temporal, TemporalAdjuster, Comparable, Serializable):
    def __init__(self, hour, minute, second, nano):
        self._hour = hour
        self._minute = minute
        self._second = second
        self._nano = nano

    @staticmethod
    def _create(hour, minute, second, nano):
        if minute == 0 and second == 0 and nano == 0:
            return _HOURS[hour]
        return LocalTime(hour, minute, second, nano)

    @staticmethod
    def now(*arguments):
        clock = _now_clock(arguments)
        now = clock.instant()
        offset = clock.getZone().getRules().getOffset(now)
        seconds_of_day = (now._seconds + offset._total_seconds) % SECONDS_PER_DAY
        return LocalTime.ofNanoOfDay(seconds_of_day * NANOS_PER_SECOND + now._nanos)

    @staticmethod
    def of(hour, minute, *rest):
        hour = ChronoField.HOUR_OF_DAY.checkValidValue(hour)
        minute = ChronoField.MINUTE_OF_HOUR.checkValidValue(minute)
        second = ChronoField.SECOND_OF_MINUTE.checkValidValue(rest[0]) if rest else 0
        nano = ChronoField.NANO_OF_SECOND.checkValidValue(rest[1]) if len(rest) > 1 else 0
        return LocalTime._create(hour, minute, second, nano)

    @staticmethod
    def ofInstant(instant, zone):
        _require(instant, 'instant')
        _require(zone, 'zone')
        offset = zone.getRules().getOffset(instant)
        seconds_of_day = (instant._seconds + offset._total_seconds) % SECONDS_PER_DAY
        return LocalTime.ofNanoOfDay(seconds_of_day * NANOS_PER_SECOND + instant._nanos)

    @staticmethod
    def ofSecondOfDay(second_of_day):
        second_of_day = ChronoField.SECOND_OF_DAY.checkValidValue(second_of_day)
        hours, remainder = divmod(second_of_day, SECONDS_PER_HOUR)
        minutes, seconds = divmod(remainder, SECONDS_PER_MINUTE)
        return LocalTime._create(hours, minutes, seconds, 0)

    @staticmethod
    def ofNanoOfDay(nano_of_day):
        nano_of_day = ChronoField.NANO_OF_DAY.checkValidValue(nano_of_day)
        hours, remainder = divmod(nano_of_day, NANOS_PER_HOUR)
        minutes, remainder = divmod(remainder, NANOS_PER_MINUTE)
        seconds, nanos = divmod(remainder, NANOS_PER_SECOND)
        return LocalTime._create(hours, minutes, seconds, nanos)

    @staticmethod
    def _from(temporal):
        _require(temporal, 'temporal')
        value = temporal.query(TemporalQueries.LOCAL_TIME)
        if value is None:
            raise _unable('LocalTime', temporal)
        return value

    @staticmethod
    def parse(text, *formatter):
        module = _format_module()
        chosen = formatter[0] if formatter else module.DateTimeFormatter.ISO_LOCAL_TIME
        _require(chosen, 'formatter')
        return chosen.parse(text, LocalTime._from)

    def isSupported(self, field_or_unit):
        if isinstance(field_or_unit, ChronoField):
            return field_or_unit.isTimeBased()
        if isinstance(field_or_unit, ChronoUnit):
            return field_or_unit.isTimeBased()
        return field_or_unit is not None and field_or_unit.isSupportedBy(self)

    def range(self, field):
        return Temporal.range(self, field)

    def get(self, field):
        if isinstance(field, ChronoField):
            return self._get(field)
        return Temporal.get(self, field)

    def getLong(self, field):
        if isinstance(field, ChronoField):
            if field is ChronoField.NANO_OF_DAY:
                return self.toNanoOfDay()
            if field is ChronoField.MICRO_OF_DAY:
                return self.toNanoOfDay() // 1000
            return self._get(field)
        return field.getFrom(self)

    def _get(self, field):
        if field is ChronoField.NANO_OF_SECOND:
            return self._nano
        if field is ChronoField.NANO_OF_DAY:
            raise _invalid_get(field)
        if field is ChronoField.MICRO_OF_SECOND:
            return self._nano // 1000
        if field is ChronoField.MICRO_OF_DAY:
            raise _invalid_get(field)
        if field is ChronoField.MILLI_OF_SECOND:
            return self._nano // 1000000
        if field is ChronoField.MILLI_OF_DAY:
            return self.toNanoOfDay() // 1000000
        if field is ChronoField.SECOND_OF_MINUTE:
            return self._second
        if field is ChronoField.SECOND_OF_DAY:
            return self.toSecondOfDay()
        if field is ChronoField.MINUTE_OF_HOUR:
            return self._minute
        if field is ChronoField.MINUTE_OF_DAY:
            return self._hour * 60 + self._minute
        if field is ChronoField.HOUR_OF_AMPM:
            return self._hour % 12
        if field is ChronoField.CLOCK_HOUR_OF_AMPM:
            hour = self._hour % 12
            return 12 if hour == 0 else hour
        if field is ChronoField.HOUR_OF_DAY:
            return self._hour
        if field is ChronoField.CLOCK_HOUR_OF_DAY:
            return 24 if self._hour == 0 else self._hour
        if field is ChronoField.AMPM_OF_DAY:
            return self._hour // 12
        raise _unsupported_field(field)

    def getHour(self):
        return self._hour

    def getMinute(self):
        return self._minute

    def getSecond(self):
        return self._second

    def getNano(self):
        return self._nano

    def _with(self, *arguments):
        if len(arguments) == 1:
            adjuster = arguments[0]
            if isinstance(adjuster, LocalTime):
                return adjuster
            return _adjust_into(adjuster, self)
        field, new_value = arguments[0], _number(arguments[1])
        if isinstance(field, ChronoField):
            field.checkValidValue(new_value)
            if field is ChronoField.NANO_OF_SECOND:
                return self.withNano(new_value)
            if field is ChronoField.NANO_OF_DAY:
                return LocalTime.ofNanoOfDay(new_value)
            if field is ChronoField.MICRO_OF_SECOND:
                return self.withNano(new_value * 1000)
            if field is ChronoField.MICRO_OF_DAY:
                return LocalTime.ofNanoOfDay(new_value * 1000)
            if field is ChronoField.MILLI_OF_SECOND:
                return self.withNano(new_value * 1000000)
            if field is ChronoField.MILLI_OF_DAY:
                return LocalTime.ofNanoOfDay(new_value * 1000000)
            if field is ChronoField.SECOND_OF_MINUTE:
                return self.withSecond(new_value)
            if field is ChronoField.SECOND_OF_DAY:
                return self.plusSeconds(new_value - self.toSecondOfDay())
            if field is ChronoField.MINUTE_OF_HOUR:
                return self.withMinute(new_value)
            if field is ChronoField.MINUTE_OF_DAY:
                return self.plusMinutes(new_value - (self._hour * 60 + self._minute))
            if field is ChronoField.HOUR_OF_AMPM:
                return self.plusHours(new_value - self._hour % 12)
            if field is ChronoField.CLOCK_HOUR_OF_AMPM:
                return self.plusHours((0 if new_value == 12 else new_value) - self._hour % 12)
            if field is ChronoField.HOUR_OF_DAY:
                return self.withHour(new_value)
            if field is ChronoField.CLOCK_HOUR_OF_DAY:
                return self.withHour(0 if new_value == 24 else new_value)
            if field is ChronoField.AMPM_OF_DAY:
                return self.plusHours((new_value - self._hour // 12) * 12)
            raise _unsupported_field(field)
        return field.adjustInto(self, new_value)

    def withHour(self, hour):
        hour = _number(hour)
        if self._hour == hour:
            return self
        ChronoField.HOUR_OF_DAY.checkValidValue(hour)
        return LocalTime._create(hour, self._minute, self._second, self._nano)

    def withMinute(self, minute):
        minute = _number(minute)
        if self._minute == minute:
            return self
        ChronoField.MINUTE_OF_HOUR.checkValidValue(minute)
        return LocalTime._create(self._hour, minute, self._second, self._nano)

    def withSecond(self, second):
        second = _number(second)
        if self._second == second:
            return self
        ChronoField.SECOND_OF_MINUTE.checkValidValue(second)
        return LocalTime._create(self._hour, self._minute, second, self._nano)

    def withNano(self, nano_of_second):
        nano_of_second = _number(nano_of_second)
        if self._nano == nano_of_second:
            return self
        ChronoField.NANO_OF_SECOND.checkValidValue(nano_of_second)
        return LocalTime._create(self._hour, self._minute, self._second, nano_of_second)

    def truncatedTo(self, unit):
        if unit is ChronoUnit.NANOS:
            return self
        unit_duration = unit.getDuration()
        if unit_duration.getSeconds() > SECONDS_PER_DAY:
            raise UnsupportedTemporalTypeException('Unit is too large to be used for truncation')
        length = unit_duration.toNanos()
        if NANOS_PER_DAY % length != 0:
            raise UnsupportedTemporalTypeException('Unit must divide into a standard day without remainder')
        return LocalTime.ofNanoOfDay((self.toNanoOfDay() // length) * length)

    def plus(self, *arguments):
        if len(arguments) == 1:
            return _require(arguments[0], 'amountToAdd').addTo(self)
        amount, unit = _number(arguments[0]), arguments[1]
        if isinstance(unit, ChronoUnit):
            if unit is ChronoUnit.NANOS:
                return self.plusNanos(amount)
            if unit is ChronoUnit.MICROS:
                return self.plusNanos(_tmod(amount, MICROS_PER_DAY) * 1000)
            if unit is ChronoUnit.MILLIS:
                return self.plusNanos(_tmod(amount, MILLIS_PER_DAY) * 1000000)
            if unit is ChronoUnit.SECONDS:
                return self.plusSeconds(amount)
            if unit is ChronoUnit.MINUTES:
                return self.plusMinutes(amount)
            if unit is ChronoUnit.HOURS:
                return self.plusHours(amount)
            if unit is ChronoUnit.HALF_DAYS:
                return self.plusHours(_tmod(amount, 2) * 12)
            raise _unsupported_unit(unit)
        return unit.addTo(self, amount)

    def plusHours(self, hours):
        hours = _number(hours)
        if hours == 0:
            return self
        return LocalTime._create((hours + self._hour) % HOURS_PER_DAY, self._minute, self._second, self._nano)

    def plusMinutes(self, minutes):
        minutes = _number(minutes)
        if minutes == 0:
            return self
        minute_of_day = self._hour * MINUTES_PER_HOUR + self._minute
        updated = (minutes + minute_of_day) % MINUTES_PER_DAY
        if updated == minute_of_day:
            return self
        return LocalTime._create(updated // MINUTES_PER_HOUR, updated % MINUTES_PER_HOUR, self._second, self._nano)

    def plusSeconds(self, seconds):
        seconds = _number(seconds)
        if seconds == 0:
            return self
        second_of_day = self.toSecondOfDay()
        updated = (seconds + second_of_day) % SECONDS_PER_DAY
        if updated == second_of_day:
            return self
        return LocalTime._create(updated // SECONDS_PER_HOUR, (updated // SECONDS_PER_MINUTE) % MINUTES_PER_HOUR, updated % SECONDS_PER_MINUTE,
                                 self._nano)

    def plusNanos(self, nanos):
        nanos = _number(nanos)
        if nanos == 0:
            return self
        nano_of_day = self.toNanoOfDay()
        updated = (nanos + nano_of_day) % NANOS_PER_DAY
        if updated == nano_of_day:
            return self
        return LocalTime._create(updated // NANOS_PER_HOUR, (updated // NANOS_PER_MINUTE) % MINUTES_PER_HOUR,
                                 (updated // NANOS_PER_SECOND) % SECONDS_PER_MINUTE, updated % NANOS_PER_SECOND)

    def minus(self, *arguments):
        if len(arguments) == 1:
            return _require(arguments[0], 'amountToSubtract').subtractFrom(self)
        return Temporal.minus(self, *arguments)

    def minusHours(self, hours):
        return self.plusHours(-_tmod(_number(hours), HOURS_PER_DAY))

    def minusMinutes(self, minutes):
        return self.plusMinutes(-_tmod(_number(minutes), MINUTES_PER_DAY))

    def minusSeconds(self, seconds):
        return self.plusSeconds(-_tmod(_number(seconds), SECONDS_PER_DAY))

    def minusNanos(self, nanos):
        return self.plusNanos(-_tmod(_number(nanos), NANOS_PER_DAY))

    def query(self, query):
        if _is_one_of(query, TemporalQueries.CHRONO, TemporalQueries.ZONE_ID, TemporalQueries.ZONE, TemporalQueries.OFFSET):
            return None
        if query is TemporalQueries.PRECISION:
            return ChronoUnit.NANOS
        if query is TemporalQueries.LOCAL_TIME:
            return self
        if query is TemporalQueries.LOCAL_DATE:
            return None
        return _query_from(query, self)

    def adjustInto(self, temporal):
        return getattr(temporal, 'with')(ChronoField.NANO_OF_DAY, self.toNanoOfDay())

    def until(self, end_exclusive, unit):
        end = LocalTime._from(end_exclusive)
        if isinstance(unit, ChronoUnit):
            return _time_until(end.toNanoOfDay() - self.toNanoOfDay(), unit)
        return unit.between(self, end)

    def format(self, formatter):
        return _require(formatter, 'formatter').format(self)

    def atDate(self, date):
        return LocalDateTime.of(date, self)

    def atOffset(self, offset):
        return OffsetTime.of(self, offset)

    def toSecondOfDay(self):
        return self._hour * SECONDS_PER_HOUR + self._minute * SECONDS_PER_MINUTE + self._second

    def toNanoOfDay(self):
        return self._hour * NANOS_PER_HOUR + self._minute * NANOS_PER_MINUTE + self._second * NANOS_PER_SECOND + self._nano

    def toEpochSecond(self, date, offset):
        _require(date, 'date')
        _require(offset, 'offset')
        return date.toEpochDay() * SECONDS_PER_DAY + self.toSecondOfDay() - offset.getTotalSeconds()

    def compareTo(self, other):
        result = _compare(self._hour, other._hour)
        if result == 0:
            result = _compare(self._minute, other._minute)
            if result == 0:
                result = _compare(self._second, other._second)
                if result == 0:
                    result = _compare(self._nano, other._nano)
        return result

    def isAfter(self, other):
        return self.compareTo(other) > 0

    def isBefore(self, other):
        return self.compareTo(other) < 0

    def equals(self, other):
        return other is self or (isinstance(other, LocalTime) and self._hour == other._hour and self._minute == other._minute and
                                 self._second == other._second and self._nano == other._nano)

    def hashCode(self):
        return _long_hash(self.toNanoOfDay())

    def toString(self):
        text = '%02d:%02d' % (self._hour, self._minute)
        if self._second > 0 or self._nano > 0:
            text += ':%02d' % self._second
            if self._nano > 0:
                text += _fraction_text(self._nano)
        return text


def _time_until(nanos_until, unit):
    if unit is ChronoUnit.NANOS:
        return nanos_until
    if unit is ChronoUnit.MICROS:
        return _tdiv(nanos_until, 1000)
    if unit is ChronoUnit.MILLIS:
        return _tdiv(nanos_until, 1000000)
    if unit is ChronoUnit.SECONDS:
        return _tdiv(nanos_until, NANOS_PER_SECOND)
    if unit is ChronoUnit.MINUTES:
        return _tdiv(nanos_until, NANOS_PER_MINUTE)
    if unit is ChronoUnit.HOURS:
        return _tdiv(nanos_until, NANOS_PER_HOUR)
    if unit is ChronoUnit.HALF_DAYS:
        return _tdiv(nanos_until, 12 * NANOS_PER_HOUR)
    raise _unsupported_unit(unit)


setattr(LocalTime, 'from', staticmethod(LocalTime._from))
_HOURS = tuple(LocalTime(hour, 0, 0, 0) for hour in range(24))
LocalTime.MIN = _HOURS[0]
LocalTime.MIDNIGHT = _HOURS[0]
LocalTime.NOON = _HOURS[12]
LocalTime.MAX = LocalTime(23, 59, 59, 999999999)


@java_class('java.time.LocalDateTime')
class LocalDateTime(ChronoLocalDateTime, Serializable):
    def __init__(self, date, time_value):
        self._date = date
        self._time = time_value

    @staticmethod
    def now(*arguments):
        clock = _now_clock(arguments)
        now = clock.instant()
        offset = clock.getZone().getRules().getOffset(now)
        return LocalDateTime.ofEpochSecond(now._seconds, now._nanos, offset)

    @staticmethod
    def of(*arguments):
        if len(arguments) == 2:
            date, time_value = arguments
            _require(date, 'date')
            _require(time_value, 'time')
            return LocalDateTime(date, time_value)
        date = LocalDate.of(arguments[0], arguments[1], arguments[2])
        return LocalDateTime(date, LocalTime.of(*arguments[3:]))

    @staticmethod
    def ofInstant(instant, zone):
        _require(instant, 'instant')
        _require(zone, 'zone')
        offset = zone.getRules().getOffset(instant)
        return LocalDateTime.ofEpochSecond(instant._seconds, instant._nanos, offset)

    @staticmethod
    def ofEpochSecond(epoch_second, nano_of_second, offset):
        _require(offset, 'offset')
        nano_of_second = ChronoField.NANO_OF_SECOND.checkValidValue(nano_of_second)
        local_second = _number(epoch_second) + offset._total_seconds
        epoch_day, second_of_day = divmod(local_second, SECONDS_PER_DAY)
        date = LocalDate.ofEpochDay(epoch_day)
        return LocalDateTime(date, LocalTime.ofNanoOfDay(second_of_day * NANOS_PER_SECOND + nano_of_second))

    @staticmethod
    def _from(temporal):
        if isinstance(temporal, LocalDateTime):
            return temporal
        if isinstance(temporal, (ZonedDateTime, OffsetDateTime)):
            return temporal.toLocalDateTime()
        try:
            date = LocalDate._from(temporal)
            time_value = LocalTime._from(temporal)
            return LocalDateTime(date, time_value)
        except DateTimeException as error:
            raise _unable('LocalDateTime', temporal, error)

    @staticmethod
    def parse(text, *formatter):
        module = _format_module()
        chosen = formatter[0] if formatter else module.DateTimeFormatter.ISO_LOCAL_DATE_TIME
        _require(chosen, 'formatter')
        return chosen.parse(text, LocalDateTime._from)

    def _with_parts(self, date, time_value):
        if self._date is date and self._time is time_value:
            return self
        return LocalDateTime(date, time_value)

    def isSupported(self, field_or_unit):
        if isinstance(field_or_unit, ChronoField):
            return field_or_unit.isDateBased() or field_or_unit.isTimeBased()
        if isinstance(field_or_unit, ChronoUnit):
            return field_or_unit is not ChronoUnit.FOREVER
        return field_or_unit is not None and field_or_unit.isSupportedBy(self)

    def range(self, field):
        if isinstance(field, ChronoField):
            return self._time.range(field) if field.isTimeBased() else self._date.range(field)
        return field.rangeRefinedBy(self)

    def get(self, field):
        if isinstance(field, ChronoField):
            return self._time.get(field) if field.isTimeBased() else self._date.get(field)
        return ChronoLocalDateTime.get(self, field)

    def getLong(self, field):
        if isinstance(field, ChronoField):
            return self._time.getLong(field) if field.isTimeBased() else self._date.getLong(field)
        return field.getFrom(self)

    def toLocalDate(self):
        return self._date

    def toLocalTime(self):
        return self._time

    def getChronology(self):
        return IsoChronology.INSTANCE

    def getYear(self):
        return self._date._year

    def getMonthValue(self):
        return self._date._month

    def getMonth(self):
        return self._date.getMonth()

    def getDayOfMonth(self):
        return self._date._day

    def getDayOfYear(self):
        return self._date.getDayOfYear()

    def getDayOfWeek(self):
        return self._date.getDayOfWeek()

    def getHour(self):
        return self._time._hour

    def getMinute(self):
        return self._time._minute

    def getSecond(self):
        return self._time._second

    def getNano(self):
        return self._time._nano

    def _with(self, *arguments):
        if len(arguments) == 1:
            adjuster = arguments[0]
            if isinstance(adjuster, LocalDate):
                return self._with_parts(adjuster, self._time)
            if isinstance(adjuster, LocalTime):
                return self._with_parts(self._date, adjuster)
            if isinstance(adjuster, LocalDateTime):
                return adjuster
            return _adjust_into(adjuster, self)
        field, new_value = arguments
        if isinstance(field, ChronoField):
            if field.isTimeBased():
                return self._with_parts(self._date, getattr(self._time, 'with')(field, new_value))
            return self._with_parts(getattr(self._date, 'with')(field, new_value), self._time)
        return field.adjustInto(self, _number(new_value))

    def withYear(self, year):
        return self._with_parts(self._date.withYear(year), self._time)

    def withMonth(self, month):
        return self._with_parts(self._date.withMonth(month), self._time)

    def withDayOfMonth(self, day_of_month):
        return self._with_parts(self._date.withDayOfMonth(day_of_month), self._time)

    def withDayOfYear(self, day_of_year):
        return self._with_parts(self._date.withDayOfYear(day_of_year), self._time)

    def withHour(self, hour):
        return self._with_parts(self._date, self._time.withHour(hour))

    def withMinute(self, minute):
        return self._with_parts(self._date, self._time.withMinute(minute))

    def withSecond(self, second):
        return self._with_parts(self._date, self._time.withSecond(second))

    def withNano(self, nano_of_second):
        return self._with_parts(self._date, self._time.withNano(nano_of_second))

    def truncatedTo(self, unit):
        return self._with_parts(self._date, self._time.truncatedTo(unit))

    def plus(self, *arguments):
        if len(arguments) == 1:
            amount = arguments[0]
            if isinstance(amount, Period):
                return self._with_parts(self._date.plus(amount), self._time)
            return _require(amount, 'amountToAdd').addTo(self)
        amount, unit = _number(arguments[0]), arguments[1]
        if isinstance(unit, ChronoUnit):
            if unit is ChronoUnit.NANOS:
                return self.plusNanos(amount)
            if unit is ChronoUnit.MICROS:
                return self.plusDays(_tdiv(amount, MICROS_PER_DAY)).plusNanos(_tmod(amount, MICROS_PER_DAY) * 1000)
            if unit is ChronoUnit.MILLIS:
                return self.plusDays(_tdiv(amount, MILLIS_PER_DAY)).plusNanos(_tmod(amount, MILLIS_PER_DAY) * 1000000)
            if unit is ChronoUnit.SECONDS:
                return self.plusSeconds(amount)
            if unit is ChronoUnit.MINUTES:
                return self.plusMinutes(amount)
            if unit is ChronoUnit.HOURS:
                return self.plusHours(amount)
            if unit is ChronoUnit.HALF_DAYS:
                return self.plusDays(_tdiv(amount, 256)).plusHours(_tmod(amount, 256) * 12)
            return self._with_parts(self._date.plus(amount, unit), self._time)
        return unit.addTo(self, amount)

    def plusYears(self, years):
        return self._with_parts(self._date.plusYears(years), self._time)

    def plusMonths(self, months):
        return self._with_parts(self._date.plusMonths(months), self._time)

    def plusWeeks(self, weeks):
        return self._with_parts(self._date.plusWeeks(weeks), self._time)

    def plusDays(self, days):
        return self._with_parts(self._date.plusDays(days), self._time)

    def plusHours(self, hours):
        return self._plus_with_overflow(self._date, _number(hours), 0, 0, 0, 1)

    def plusMinutes(self, minutes):
        return self._plus_with_overflow(self._date, 0, _number(minutes), 0, 0, 1)

    def plusSeconds(self, seconds):
        return self._plus_with_overflow(self._date, 0, 0, _number(seconds), 0, 1)

    def plusNanos(self, nanos):
        return self._plus_with_overflow(self._date, 0, 0, 0, _number(nanos), 1)

    def minus(self, *arguments):
        if len(arguments) == 1:
            amount = arguments[0]
            if isinstance(amount, Period):
                return self._with_parts(self._date.minus(amount), self._time)
            return _require(amount, 'amountToSubtract').subtractFrom(self)
        return Temporal.minus(self, *arguments)

    def minusYears(self, years):
        years = _number(years)
        return self.plusYears(_LONG_MAX).plusYears(1) if years == _LONG_MIN else self.plusYears(-years)

    def minusMonths(self, months):
        months = _number(months)
        return self.plusMonths(_LONG_MAX).plusMonths(1) if months == _LONG_MIN else self.plusMonths(-months)

    def minusWeeks(self, weeks):
        weeks = _number(weeks)
        return self.plusWeeks(_LONG_MAX).plusWeeks(1) if weeks == _LONG_MIN else self.plusWeeks(-weeks)

    def minusDays(self, days):
        days = _number(days)
        return self.plusDays(_LONG_MAX).plusDays(1) if days == _LONG_MIN else self.plusDays(-days)

    def minusHours(self, hours):
        return self._plus_with_overflow(self._date, _number(hours), 0, 0, 0, -1)

    def minusMinutes(self, minutes):
        return self._plus_with_overflow(self._date, 0, _number(minutes), 0, 0, -1)

    def minusSeconds(self, seconds):
        return self._plus_with_overflow(self._date, 0, 0, _number(seconds), 0, -1)

    def minusNanos(self, nanos):
        return self._plus_with_overflow(self._date, 0, 0, 0, _number(nanos), -1)

    def _plus_with_overflow(self, date, hours, minutes, seconds, nanos, sign):
        if hours == 0 and minutes == 0 and seconds == 0 and nanos == 0:
            return self._with_parts(date, self._time)
        total_days = (_tdiv(nanos, NANOS_PER_DAY) + _tdiv(seconds, SECONDS_PER_DAY) + _tdiv(minutes, MINUTES_PER_DAY) +
                      _tdiv(hours, HOURS_PER_DAY)) * sign
        total_nanos = (_tmod(nanos, NANOS_PER_DAY) + _tmod(seconds, SECONDS_PER_DAY) * NANOS_PER_SECOND +
                       _tmod(minutes, MINUTES_PER_DAY) * NANOS_PER_MINUTE + _tmod(hours, HOURS_PER_DAY) * NANOS_PER_HOUR)
        current = self._time.toNanoOfDay()
        total_nanos = total_nanos * sign + current
        total_days += total_nanos // NANOS_PER_DAY
        updated = total_nanos % NANOS_PER_DAY
        time_value = self._time if updated == current else LocalTime.ofNanoOfDay(updated)
        return self._with_parts(date.plusDays(total_days), time_value)

    def query(self, query):
        if query is TemporalQueries.LOCAL_DATE:
            return self._date
        if _is_one_of(query, TemporalQueries.ZONE_ID, TemporalQueries.ZONE, TemporalQueries.OFFSET):
            return None
        if query is TemporalQueries.LOCAL_TIME:
            return self._time
        if query is TemporalQueries.CHRONO:
            return IsoChronology.INSTANCE
        if query is TemporalQueries.PRECISION:
            return ChronoUnit.NANOS
        return _query_from(query, self)

    def adjustInto(self, temporal):
        adjusted = getattr(temporal, 'with')(ChronoField.EPOCH_DAY, self._date.toEpochDay())
        return getattr(adjusted, 'with')(ChronoField.NANO_OF_DAY, self._time.toNanoOfDay())

    def until(self, end_exclusive, unit):
        end = LocalDateTime._from(end_exclusive)
        if isinstance(unit, ChronoUnit):
            if unit.isTimeBased():
                amount = self._date._days_until(end._date)
                if amount == 0:
                    return self._time.until(end._time, unit)
                time_part = end._time.toNanoOfDay() - self._time.toNanoOfDay()
                if amount > 0:
                    amount -= 1
                    time_part += NANOS_PER_DAY
                else:
                    amount += 1
                    time_part -= NANOS_PER_DAY
                if unit is ChronoUnit.NANOS:
                    amount = _mul(amount, NANOS_PER_DAY)
                elif unit is ChronoUnit.MICROS:
                    amount = _mul(amount, MICROS_PER_DAY)
                    time_part = _tdiv(time_part, 1000)
                elif unit is ChronoUnit.MILLIS:
                    amount = _mul(amount, MILLIS_PER_DAY)
                    time_part = _tdiv(time_part, 1000000)
                elif unit is ChronoUnit.SECONDS:
                    amount = _mul(amount, SECONDS_PER_DAY)
                    time_part = _tdiv(time_part, NANOS_PER_SECOND)
                elif unit is ChronoUnit.MINUTES:
                    amount = _mul(amount, MINUTES_PER_DAY)
                    time_part = _tdiv(time_part, NANOS_PER_MINUTE)
                elif unit is ChronoUnit.HOURS:
                    amount = _mul(amount, HOURS_PER_DAY)
                    time_part = _tdiv(time_part, NANOS_PER_HOUR)
                elif unit is ChronoUnit.HALF_DAYS:
                    amount = _mul(amount, 2)
                    time_part = _tdiv(time_part, NANOS_PER_HOUR * 12)
                return _add(amount, time_part)
            end_date = end._date
            if end_date.isAfter(self._date) and end._time.isBefore(self._time):
                end_date = end_date.minusDays(1)
            elif end_date.isBefore(self._date) and end._time.isAfter(self._time):
                end_date = end_date.plusDays(1)
            return self._date.until(end_date, unit)
        return unit.between(self, end)

    def format(self, formatter):
        return _require(formatter, 'formatter').format(self)

    def atOffset(self, offset):
        return OffsetDateTime.of(self, offset)

    def atZone(self, zone):
        return ZonedDateTime.of(self, zone)

    def toEpochSecond(self, offset):
        _require(offset, 'offset')
        return self._date.toEpochDay() * SECONDS_PER_DAY + self._time.toSecondOfDay() - offset.getTotalSeconds()

    def toInstant(self, offset):
        return Instant.ofEpochSecond(self.toEpochSecond(offset), self._time._nano)

    def _compare0(self, other):
        result = self._date._compare0(other._date)
        return result if result != 0 else self._time.compareTo(other._time)

    def compareTo(self, other):
        if isinstance(other, LocalDateTime):
            return self._compare0(other)
        result = self._date.compareTo(other.toLocalDate())
        if result == 0:
            result = self._time.compareTo(other.toLocalTime())
            if result == 0:
                result = self.getChronology().compareTo(other.getChronology())
        return result

    def _timeline(self, other):
        left = (self._date.toEpochDay(), self._time.toNanoOfDay())
        right = (other.toLocalDate().toEpochDay(), other.toLocalTime().toNanoOfDay())
        return _compare(left, right)

    def isAfter(self, other):
        if isinstance(other, LocalDateTime):
            return self._compare0(other) > 0
        return self._timeline(other) > 0

    def isBefore(self, other):
        if isinstance(other, LocalDateTime):
            return self._compare0(other) < 0
        return self._timeline(other) < 0

    def isEqual(self, other):
        if isinstance(other, LocalDateTime):
            return self._compare0(other) == 0
        return self._timeline(other) == 0

    def equals(self, other):
        return other is self or (isinstance(other, LocalDateTime) and self._date.equals(other._date) and self._time.equals(other._time))

    def hashCode(self):
        return _int32(self._date.hashCode() ^ self._time.hashCode())

    def toString(self):
        return self._date.toString() + 'T' + self._time.toString()


setattr(LocalDateTime, 'from', staticmethod(LocalDateTime._from))
LocalDateTime.MIN = LocalDateTime(LocalDate.MIN, LocalTime.MIN)
LocalDateTime.MAX = LocalDateTime(LocalDate.MAX, LocalTime.MAX)


@java_class('java.time.OffsetTime')
class OffsetTime(Temporal, TemporalAdjuster, Comparable, Serializable):
    def __init__(self, time_value, offset):
        self._time = _require(time_value, 'time')
        self._offset = _require(offset, 'offset')

    @staticmethod
    def now(*arguments):
        clock = _now_clock(arguments)
        now = clock.instant()
        return OffsetTime.ofInstant(now, clock.getZone().getRules().getOffset(now))

    @staticmethod
    def of(*arguments):
        if len(arguments) == 2:
            return OffsetTime(arguments[0], arguments[1])
        return OffsetTime(LocalTime.of(*arguments[:4]), arguments[4])

    @staticmethod
    def ofInstant(instant, zone):
        _require(instant, 'instant')
        _require(zone, 'zone')
        offset = zone.getRules().getOffset(instant)
        seconds_of_day = (instant._seconds + offset._total_seconds) % SECONDS_PER_DAY
        return OffsetTime(LocalTime.ofNanoOfDay(seconds_of_day * NANOS_PER_SECOND + instant._nanos), offset)

    @staticmethod
    def _from(temporal):
        if isinstance(temporal, OffsetTime):
            return temporal
        try:
            time_value = LocalTime._from(temporal)
            offset = ZoneOffset._from(temporal)
            return OffsetTime(time_value, offset)
        except DateTimeException as error:
            raise _unable('OffsetTime', temporal, error)

    @staticmethod
    def parse(text, *formatter):
        module = _format_module()
        chosen = formatter[0] if formatter else module.DateTimeFormatter.ISO_OFFSET_TIME
        _require(chosen, 'formatter')
        return chosen.parse(text, OffsetTime._from)

    def _with_parts(self, time_value, offset):
        if self._time is time_value and self._offset.equals(offset):
            return self
        return OffsetTime(time_value, offset)

    def isSupported(self, field_or_unit):
        if isinstance(field_or_unit, ChronoField):
            return field_or_unit.isTimeBased() or field_or_unit is ChronoField.OFFSET_SECONDS
        if isinstance(field_or_unit, ChronoUnit):
            return field_or_unit.isTimeBased()
        return field_or_unit is not None and field_or_unit.isSupportedBy(self)

    def range(self, field):
        if isinstance(field, ChronoField):
            if field is ChronoField.OFFSET_SECONDS:
                return field.range()
            return self._time.range(field)
        return field.rangeRefinedBy(self)

    def get(self, field):
        return Temporal.get(self, field)

    def getLong(self, field):
        if isinstance(field, ChronoField):
            if field is ChronoField.OFFSET_SECONDS:
                return self._offset._total_seconds
            return self._time.getLong(field)
        return field.getFrom(self)

    def getOffset(self):
        return self._offset

    def withOffsetSameLocal(self, offset):
        if offset is not None and offset.equals(self._offset):
            return self
        return OffsetTime(self._time, offset)

    def withOffsetSameInstant(self, offset):
        if offset.equals(self._offset):
            return self
        difference = offset._total_seconds - self._offset._total_seconds
        return OffsetTime(self._time.plusSeconds(difference), offset)

    def toLocalTime(self):
        return self._time

    def getHour(self):
        return self._time._hour

    def getMinute(self):
        return self._time._minute

    def getSecond(self):
        return self._time._second

    def getNano(self):
        return self._time._nano

    def _with(self, *arguments):
        if len(arguments) == 1:
            adjuster = arguments[0]
            if isinstance(adjuster, LocalTime):
                return self._with_parts(adjuster, self._offset)
            if isinstance(adjuster, ZoneOffset):
                return self._with_parts(self._time, adjuster)
            if isinstance(adjuster, OffsetTime):
                return adjuster
            return _adjust_into(adjuster, self)
        field, new_value = arguments[0], _number(arguments[1])
        if isinstance(field, ChronoField):
            if field is ChronoField.OFFSET_SECONDS:
                return self._with_parts(self._time, ZoneOffset.ofTotalSeconds(field.checkValidIntValue(new_value)))
            return self._with_parts(getattr(self._time, 'with')(field, new_value), self._offset)
        return field.adjustInto(self, new_value)

    def withHour(self, hour):
        return self._with_parts(self._time.withHour(hour), self._offset)

    def withMinute(self, minute):
        return self._with_parts(self._time.withMinute(minute), self._offset)

    def withSecond(self, second):
        return self._with_parts(self._time.withSecond(second), self._offset)

    def withNano(self, nano_of_second):
        return self._with_parts(self._time.withNano(nano_of_second), self._offset)

    def truncatedTo(self, unit):
        return self._with_parts(self._time.truncatedTo(unit), self._offset)

    def plus(self, *arguments):
        if len(arguments) == 1:
            return _require(arguments[0], 'amountToAdd').addTo(self)
        amount, unit = arguments
        if isinstance(unit, ChronoUnit):
            return self._with_parts(self._time.plus(amount, unit), self._offset)
        return unit.addTo(self, _number(amount))

    def plusHours(self, hours):
        return self._with_parts(self._time.plusHours(hours), self._offset)

    def plusMinutes(self, minutes):
        return self._with_parts(self._time.plusMinutes(minutes), self._offset)

    def plusSeconds(self, seconds):
        return self._with_parts(self._time.plusSeconds(seconds), self._offset)

    def plusNanos(self, nanos):
        return self._with_parts(self._time.plusNanos(nanos), self._offset)

    def minus(self, *arguments):
        if len(arguments) == 1:
            return _require(arguments[0], 'amountToSubtract').subtractFrom(self)
        return Temporal.minus(self, *arguments)

    def minusHours(self, hours):
        return self._with_parts(self._time.minusHours(hours), self._offset)

    def minusMinutes(self, minutes):
        return self._with_parts(self._time.minusMinutes(minutes), self._offset)

    def minusSeconds(self, seconds):
        return self._with_parts(self._time.minusSeconds(seconds), self._offset)

    def minusNanos(self, nanos):
        return self._with_parts(self._time.minusNanos(nanos), self._offset)

    def query(self, query):
        if query is TemporalQueries.OFFSET or query is TemporalQueries.ZONE:
            return self._offset
        if _is_one_of(query, TemporalQueries.ZONE_ID, TemporalQueries.CHRONO, TemporalQueries.LOCAL_DATE):
            return None
        if query is TemporalQueries.LOCAL_TIME:
            return self._time
        if query is TemporalQueries.PRECISION:
            return ChronoUnit.NANOS
        return _query_from(query, self)

    def adjustInto(self, temporal):
        adjusted = getattr(temporal, 'with')(ChronoField.NANO_OF_DAY, self._time.toNanoOfDay())
        return getattr(adjusted, 'with')(ChronoField.OFFSET_SECONDS, self._offset._total_seconds)

    def until(self, end_exclusive, unit):
        end = OffsetTime._from(end_exclusive)
        if isinstance(unit, ChronoUnit):
            return _time_until(end._epoch_nano() - self._epoch_nano(), unit)
        return unit.between(self, end)

    def format(self, formatter):
        return _require(formatter, 'formatter').format(self)

    def atDate(self, date):
        return OffsetDateTime.of(date, self._time, self._offset)

    def _epoch_nano(self):
        return self._time.toNanoOfDay() - self._offset._total_seconds * NANOS_PER_SECOND

    def toEpochSecond(self, date):
        _require(date, 'date')
        return date.toEpochDay() * SECONDS_PER_DAY + self._time.toSecondOfDay() - self._offset._total_seconds

    def compareTo(self, other):
        if self._offset.equals(other._offset):
            return self._time.compareTo(other._time)
        result = _compare(self._epoch_nano(), other._epoch_nano())
        return result if result != 0 else self._time.compareTo(other._time)

    def isAfter(self, other):
        return self._epoch_nano() > other._epoch_nano()

    def isBefore(self, other):
        return self._epoch_nano() < other._epoch_nano()

    def isEqual(self, other):
        return self._epoch_nano() == other._epoch_nano()

    def equals(self, other):
        return other is self or (isinstance(other, OffsetTime) and self._time.equals(other._time) and self._offset.equals(other._offset))

    def hashCode(self):
        return _int32(self._time.hashCode() ^ self._offset.hashCode())

    def toString(self):
        return self._time.toString() + self._offset.toString()


setattr(OffsetTime, 'from', staticmethod(OffsetTime._from))
OffsetTime.MIN = OffsetTime(LocalTime.MIN, ZoneOffset.MAX)
OffsetTime.MAX = OffsetTime(LocalTime.MAX, ZoneOffset.MIN)


def _compare_instant(first, second):
    if first.getOffset().equals(second.getOffset()):
        return first.toLocalDateTime().compareTo(second.toLocalDateTime())
    result = _compare(first.toEpochSecond(), second.toEpochSecond())
    if result == 0:
        result = first.toLocalTime().getNano() - second.toLocalTime().getNano()
    return result


@java_class('java.time.OffsetDateTime')
class OffsetDateTime(Temporal, TemporalAdjuster, Comparable, Serializable):
    def __init__(self, date_time, offset):
        self._date_time = _require(date_time, 'dateTime')
        self._offset = _require(offset, 'offset')

    @staticmethod
    def timeLineOrder():
        return _Comparator(_compare_instant, 'java.time.OffsetDateTime.timeLineOrder()')

    @staticmethod
    def now(*arguments):
        clock = _now_clock(arguments)
        now = clock.instant()
        return OffsetDateTime.ofInstant(now, clock.getZone().getRules().getOffset(now))

    @staticmethod
    def of(*arguments):
        if len(arguments) == 2:
            return OffsetDateTime(arguments[0], arguments[1])
        if len(arguments) == 3:
            return OffsetDateTime(LocalDateTime.of(arguments[0], arguments[1]), arguments[2])
        return OffsetDateTime(LocalDateTime.of(*arguments[:7]), arguments[7])

    @staticmethod
    def ofInstant(instant, zone):
        _require(instant, 'instant')
        _require(zone, 'zone')
        offset = zone.getRules().getOffset(instant)
        return OffsetDateTime(LocalDateTime.ofEpochSecond(instant._seconds, instant._nanos, offset), offset)

    @staticmethod
    def _from(temporal):
        if isinstance(temporal, OffsetDateTime):
            return temporal
        try:
            offset = ZoneOffset._from(temporal)
            date = temporal.query(TemporalQueries.LOCAL_DATE)
            time_value = temporal.query(TemporalQueries.LOCAL_TIME)
            if date is not None and time_value is not None:
                return OffsetDateTime.of(date, time_value, offset)
            return OffsetDateTime.ofInstant(Instant._from(temporal), offset)
        except DateTimeException as error:
            raise _unable('OffsetDateTime', temporal, error)

    @staticmethod
    def parse(text, *formatter):
        module = _format_module()
        chosen = formatter[0] if formatter else module.DateTimeFormatter.ISO_OFFSET_DATE_TIME
        _require(chosen, 'formatter')
        return chosen.parse(text, OffsetDateTime._from)

    def _with_parts(self, date_time, offset):
        if self._date_time is date_time and self._offset.equals(offset):
            return self
        return OffsetDateTime(date_time, offset)

    def isSupported(self, field_or_unit):
        if isinstance(field_or_unit, ChronoField):
            return True
        if isinstance(field_or_unit, ChronoUnit):
            return field_or_unit is not ChronoUnit.FOREVER
        return field_or_unit is not None and field_or_unit.isSupportedBy(self)

    def range(self, field):
        if isinstance(field, ChronoField):
            if field is ChronoField.INSTANT_SECONDS or field is ChronoField.OFFSET_SECONDS:
                return field.range()
            return self._date_time.range(field)
        return field.rangeRefinedBy(self)

    def get(self, field):
        if isinstance(field, ChronoField):
            if field is ChronoField.INSTANT_SECONDS:
                raise _invalid_get(field)
            if field is ChronoField.OFFSET_SECONDS:
                return self._offset._total_seconds
            return self._date_time.get(field)
        return Temporal.get(self, field)

    def getLong(self, field):
        if isinstance(field, ChronoField):
            if field is ChronoField.INSTANT_SECONDS:
                return self.toEpochSecond()
            if field is ChronoField.OFFSET_SECONDS:
                return self._offset._total_seconds
            return self._date_time.getLong(field)
        return field.getFrom(self)

    def getOffset(self):
        return self._offset

    def withOffsetSameLocal(self, offset):
        return self._with_parts(self._date_time, offset)

    def withOffsetSameInstant(self, offset):
        if offset.equals(self._offset):
            return self
        difference = offset._total_seconds - self._offset._total_seconds
        return OffsetDateTime(self._date_time.plusSeconds(difference), offset)

    def toLocalDateTime(self):
        return self._date_time

    def toLocalDate(self):
        return self._date_time._date

    def toLocalTime(self):
        return self._date_time._time

    def getYear(self):
        return self._date_time.getYear()

    def getMonthValue(self):
        return self._date_time.getMonthValue()

    def getMonth(self):
        return self._date_time.getMonth()

    def getDayOfMonth(self):
        return self._date_time.getDayOfMonth()

    def getDayOfYear(self):
        return self._date_time.getDayOfYear()

    def getDayOfWeek(self):
        return self._date_time.getDayOfWeek()

    def getHour(self):
        return self._date_time.getHour()

    def getMinute(self):
        return self._date_time.getMinute()

    def getSecond(self):
        return self._date_time.getSecond()

    def getNano(self):
        return self._date_time.getNano()

    def _with(self, *arguments):
        if len(arguments) == 1:
            adjuster = arguments[0]
            if isinstance(adjuster, (LocalDate, LocalTime, LocalDateTime)):
                return self._with_parts(getattr(self._date_time, 'with')(adjuster), self._offset)
            if isinstance(adjuster, Instant):
                return OffsetDateTime.ofInstant(adjuster, self._offset)
            if isinstance(adjuster, ZoneOffset):
                return self._with_parts(self._date_time, adjuster)
            if isinstance(adjuster, OffsetDateTime):
                return adjuster
            return _adjust_into(adjuster, self)
        field, new_value = arguments[0], _number(arguments[1])
        if isinstance(field, ChronoField):
            if field is ChronoField.INSTANT_SECONDS:
                return OffsetDateTime.ofInstant(Instant.ofEpochSecond(new_value, self.getNano()), self._offset)
            if field is ChronoField.OFFSET_SECONDS:
                return self._with_parts(self._date_time, ZoneOffset.ofTotalSeconds(field.checkValidIntValue(new_value)))
            return self._with_parts(getattr(self._date_time, 'with')(field, new_value), self._offset)
        return field.adjustInto(self, new_value)

    def withYear(self, year):
        return self._with_parts(self._date_time.withYear(year), self._offset)

    def withMonth(self, month):
        return self._with_parts(self._date_time.withMonth(month), self._offset)

    def withDayOfMonth(self, day_of_month):
        return self._with_parts(self._date_time.withDayOfMonth(day_of_month), self._offset)

    def withDayOfYear(self, day_of_year):
        return self._with_parts(self._date_time.withDayOfYear(day_of_year), self._offset)

    def withHour(self, hour):
        return self._with_parts(self._date_time.withHour(hour), self._offset)

    def withMinute(self, minute):
        return self._with_parts(self._date_time.withMinute(minute), self._offset)

    def withSecond(self, second):
        return self._with_parts(self._date_time.withSecond(second), self._offset)

    def withNano(self, nano_of_second):
        return self._with_parts(self._date_time.withNano(nano_of_second), self._offset)

    def truncatedTo(self, unit):
        return self._with_parts(self._date_time.truncatedTo(unit), self._offset)

    def plus(self, *arguments):
        if len(arguments) == 1:
            return _require(arguments[0], 'amountToAdd').addTo(self)
        amount, unit = arguments
        if isinstance(unit, ChronoUnit):
            return self._with_parts(self._date_time.plus(amount, unit), self._offset)
        return unit.addTo(self, _number(amount))

    def plusYears(self, years):
        return self._with_parts(self._date_time.plusYears(years), self._offset)

    def plusMonths(self, months):
        return self._with_parts(self._date_time.plusMonths(months), self._offset)

    def plusWeeks(self, weeks):
        return self._with_parts(self._date_time.plusWeeks(weeks), self._offset)

    def plusDays(self, days):
        return self._with_parts(self._date_time.plusDays(days), self._offset)

    def plusHours(self, hours):
        return self._with_parts(self._date_time.plusHours(hours), self._offset)

    def plusMinutes(self, minutes):
        return self._with_parts(self._date_time.plusMinutes(minutes), self._offset)

    def plusSeconds(self, seconds):
        return self._with_parts(self._date_time.plusSeconds(seconds), self._offset)

    def plusNanos(self, nanos):
        return self._with_parts(self._date_time.plusNanos(nanos), self._offset)

    def minus(self, *arguments):
        if len(arguments) == 1:
            return _require(arguments[0], 'amountToSubtract').subtractFrom(self)
        return Temporal.minus(self, *arguments)

    def minusYears(self, years):
        return self._with_parts(self._date_time.minusYears(years), self._offset)

    def minusMonths(self, months):
        return self._with_parts(self._date_time.minusMonths(months), self._offset)

    def minusWeeks(self, weeks):
        return self._with_parts(self._date_time.minusWeeks(weeks), self._offset)

    def minusDays(self, days):
        return self._with_parts(self._date_time.minusDays(days), self._offset)

    def minusHours(self, hours):
        return self._with_parts(self._date_time.minusHours(hours), self._offset)

    def minusMinutes(self, minutes):
        return self._with_parts(self._date_time.minusMinutes(minutes), self._offset)

    def minusSeconds(self, seconds):
        return self._with_parts(self._date_time.minusSeconds(seconds), self._offset)

    def minusNanos(self, nanos):
        return self._with_parts(self._date_time.minusNanos(nanos), self._offset)

    def query(self, query):
        if query is TemporalQueries.OFFSET or query is TemporalQueries.ZONE:
            return self._offset
        if query is TemporalQueries.ZONE_ID:
            return None
        if query is TemporalQueries.LOCAL_DATE:
            return self._date_time._date
        if query is TemporalQueries.LOCAL_TIME:
            return self._date_time._time
        if query is TemporalQueries.CHRONO:
            return IsoChronology.INSTANCE
        if query is TemporalQueries.PRECISION:
            return ChronoUnit.NANOS
        return _query_from(query, self)

    def adjustInto(self, temporal):
        adjusted = getattr(temporal, 'with')(ChronoField.EPOCH_DAY, self._date_time._date.toEpochDay())
        adjusted = getattr(adjusted, 'with')(ChronoField.NANO_OF_DAY, self._date_time._time.toNanoOfDay())
        return getattr(adjusted, 'with')(ChronoField.OFFSET_SECONDS, self._offset._total_seconds)

    def until(self, end_exclusive, unit):
        end = OffsetDateTime._from(end_exclusive)
        if isinstance(unit, ChronoUnit):
            end = end.withOffsetSameInstant(self._offset)
            return self._date_time.until(end._date_time, unit)
        return unit.between(self, end)

    def format(self, formatter):
        return _require(formatter, 'formatter').format(self)

    def atZoneSameInstant(self, zone):
        return ZonedDateTime.ofInstant(self._date_time, self._offset, zone)

    def atZoneSimilarLocal(self, zone):
        return ZonedDateTime.ofLocal(self._date_time, zone, self._offset)

    def toOffsetTime(self):
        return OffsetTime.of(self._date_time._time, self._offset)

    def toZonedDateTime(self):
        return ZonedDateTime.of(self._date_time, self._offset)

    def toInstant(self):
        return self._date_time.toInstant(self._offset)

    def toEpochSecond(self):
        return self._date_time.toEpochSecond(self._offset)

    def compareTo(self, other):
        result = _compare_instant(self, other)
        if result == 0:
            result = self._date_time.compareTo(other._date_time)
        return result

    def isAfter(self, other):
        left, right = self.toEpochSecond(), other.toEpochSecond()
        return left > right or (left == right and self.getNano() > other.toLocalTime().getNano())

    def isBefore(self, other):
        left, right = self.toEpochSecond(), other.toEpochSecond()
        return left < right or (left == right and self.getNano() < other.toLocalTime().getNano())

    def isEqual(self, other):
        return self.toEpochSecond() == other.toEpochSecond() and self.getNano() == other.toLocalTime().getNano()

    def equals(self, other):
        return other is self or (isinstance(other, OffsetDateTime) and self._date_time.equals(other._date_time) and
                                 self._offset.equals(other._offset))

    def hashCode(self):
        return _int32(self._date_time.hashCode() ^ self._offset.hashCode())

    def toString(self):
        return self._date_time.toString() + self._offset.toString()


setattr(OffsetDateTime, 'from', staticmethod(OffsetDateTime._from))
OffsetDateTime.MIN = OffsetDateTime(LocalDateTime.MIN, ZoneOffset.MAX)
OffsetDateTime.MAX = OffsetDateTime(LocalDateTime.MAX, ZoneOffset.MIN)


@java_class('java.time.ZonedDateTime')
class ZonedDateTime(ChronoZonedDateTime, Serializable):
    def __init__(self, date_time, offset, zone):
        self._date_time = date_time
        self._offset = offset
        self._zone = zone

    @staticmethod
    def now(*arguments):
        clock = _now_clock(arguments)
        return ZonedDateTime.ofInstant(clock.instant(), clock.getZone())

    @staticmethod
    def of(*arguments):
        if len(arguments) == 2:
            return ZonedDateTime.ofLocal(arguments[0], arguments[1], None)
        if len(arguments) == 3:
            return ZonedDateTime.ofLocal(LocalDateTime.of(arguments[0], arguments[1]), arguments[2], None)
        return ZonedDateTime.ofLocal(LocalDateTime.of(*arguments[:7]), arguments[7], None)

    @staticmethod
    def ofLocal(local_date_time, zone, preferred_offset):
        _require(local_date_time, 'localDateTime')
        _require(zone, 'zone')
        if isinstance(zone, ZoneOffset):
            return ZonedDateTime(local_date_time, zone, zone)
        rules = zone.getRules()
        valid = rules.getValidOffsets(local_date_time)
        if valid.size() == 1:
            offset = valid.get(0)
        elif valid.size() == 0:
            transition = rules.getTransition(local_date_time)
            local_date_time = local_date_time.plusSeconds(transition.getDuration().getSeconds())
            offset = transition.getOffsetAfter()
        elif preferred_offset is not None and valid.contains(preferred_offset):
            offset = preferred_offset
        else:
            offset = _require(valid.get(0), 'offset')
        return ZonedDateTime(local_date_time, offset, zone)

    @staticmethod
    def ofInstant(*arguments):
        if len(arguments) == 2:
            instant, zone = arguments
            _require(instant, 'instant')
            _require(zone, 'zone')
            return ZonedDateTime._create(instant._seconds, instant._nanos, zone)
        local_date_time, offset, zone = arguments
        _require(local_date_time, 'localDateTime')
        _require(offset, 'offset')
        _require(zone, 'zone')
        if zone.getRules().isValidOffset(local_date_time, offset):
            return ZonedDateTime(local_date_time, offset, zone)
        return ZonedDateTime._create(local_date_time.toEpochSecond(offset), local_date_time.getNano(), zone)

    @staticmethod
    def _create(epoch_second, nano_of_second, zone):
        rules = zone.getRules()
        instant = Instant.ofEpochSecond(epoch_second, nano_of_second)
        offset = rules.getOffset(instant)
        return ZonedDateTime(LocalDateTime.ofEpochSecond(epoch_second, nano_of_second, offset), offset, zone)

    @staticmethod
    def ofStrict(local_date_time, offset, zone):
        _require(local_date_time, 'localDateTime')
        _require(offset, 'offset')
        _require(zone, 'zone')
        rules = zone.getRules()
        if not rules.isValidOffset(local_date_time, offset):
            transition = rules.getTransition(local_date_time)
            if transition is not None and transition.isGap():
                raise DateTimeException("LocalDateTime '%s' does not exist in zone '%s' due to a gap in the local time-line, typically caused by "
                                        "daylight savings" % (local_date_time.toString(), zone.toString()))
            raise DateTimeException("ZoneOffset '%s' is not valid for LocalDateTime '%s' in zone '%s'" % (offset.toString(), local_date_time.toString(),
                                                                                                         zone.toString()))
        return ZonedDateTime(local_date_time, offset, zone)

    @staticmethod
    def _of_lenient(local_date_time, offset, zone):
        _require(local_date_time, 'localDateTime')
        _require(offset, 'offset')
        _require(zone, 'zone')
        if isinstance(zone, ZoneOffset) and not offset.equals(zone):
            raise _exc('java.lang.IllegalArgumentException', 'ZoneId must match ZoneOffset')
        return ZonedDateTime(local_date_time, offset, zone)

    @staticmethod
    def _from(temporal):
        if isinstance(temporal, ZonedDateTime):
            return temporal
        try:
            zone = ZoneId._from(temporal)
            if temporal.isSupported(ChronoField.INSTANT_SECONDS):
                epoch_second = temporal.getLong(ChronoField.INSTANT_SECONDS)
                nano_of_second = temporal.get(ChronoField.NANO_OF_SECOND)
                return ZonedDateTime._create(epoch_second, nano_of_second, zone)
            date = LocalDate._from(temporal)
            time_value = LocalTime._from(temporal)
            return ZonedDateTime.of(date, time_value, zone)
        except DateTimeException as error:
            raise _unable('ZonedDateTime', temporal, error)

    @staticmethod
    def parse(text, *formatter):
        module = _format_module()
        chosen = formatter[0] if formatter else module.DateTimeFormatter.ISO_ZONED_DATE_TIME
        _require(chosen, 'formatter')
        return chosen.parse(text, ZonedDateTime._from)

    def _resolve_local(self, date_time):
        return ZonedDateTime.ofLocal(date_time, self._zone, self._offset)

    def _resolve_instant(self, date_time):
        return ZonedDateTime.ofInstant(date_time, self._offset, self._zone)

    def _resolve_offset(self, offset):
        if not offset.equals(self._offset) and self._zone.getRules().isValidOffset(self._date_time, offset):
            return ZonedDateTime(self._date_time, offset, self._zone)
        return self

    def isSupported(self, field_or_unit):
        if isinstance(field_or_unit, ChronoField):
            return True
        if isinstance(field_or_unit, ChronoUnit):
            return field_or_unit is not ChronoUnit.FOREVER
        return field_or_unit is not None and field_or_unit.isSupportedBy(self)

    def range(self, field):
        if isinstance(field, ChronoField):
            if field is ChronoField.INSTANT_SECONDS or field is ChronoField.OFFSET_SECONDS:
                return field.range()
            return self._date_time.range(field)
        return field.rangeRefinedBy(self)

    def get(self, field):
        if isinstance(field, ChronoField):
            if field is ChronoField.INSTANT_SECONDS:
                raise _invalid_get(field)
            if field is ChronoField.OFFSET_SECONDS:
                return self._offset._total_seconds
            return self._date_time.get(field)
        return ChronoZonedDateTime.get(self, field)

    def getLong(self, field):
        if isinstance(field, ChronoField):
            if field is ChronoField.INSTANT_SECONDS:
                return self.toEpochSecond()
            if field is ChronoField.OFFSET_SECONDS:
                return self._offset._total_seconds
            return self._date_time.getLong(field)
        return field.getFrom(self)

    def getOffset(self):
        return self._offset

    def withEarlierOffsetAtOverlap(self):
        transition = self._zone.getRules().getTransition(self._date_time)
        if transition is not None and transition.isOverlap():
            earlier = transition.getOffsetBefore()
            if not earlier.equals(self._offset):
                return ZonedDateTime(self._date_time, earlier, self._zone)
        return self

    def withLaterOffsetAtOverlap(self):
        transition = self._zone.getRules().getTransition(self.toLocalDateTime())
        if transition is not None:
            later = transition.getOffsetAfter()
            if not later.equals(self._offset):
                return ZonedDateTime(self._date_time, later, self._zone)
        return self

    def getZone(self):
        return self._zone

    def withZoneSameLocal(self, zone):
        _require(zone, 'zone')
        return self if self._zone.equals(zone) else ZonedDateTime.ofLocal(self._date_time, zone, self._offset)

    def withZoneSameInstant(self, zone):
        _require(zone, 'zone')
        return self if self._zone.equals(zone) else ZonedDateTime._create(self._date_time.toEpochSecond(self._offset), self._date_time.getNano(), zone)

    def withFixedOffsetZone(self):
        return self if self._zone.equals(self._offset) else ZonedDateTime(self._date_time, self._offset, self._offset)

    def toLocalDateTime(self):
        return self._date_time

    def toLocalDate(self):
        return self._date_time._date

    def toLocalTime(self):
        return self._date_time._time

    def getChronology(self):
        return IsoChronology.INSTANCE

    def getYear(self):
        return self._date_time.getYear()

    def getMonthValue(self):
        return self._date_time.getMonthValue()

    def getMonth(self):
        return self._date_time.getMonth()

    def getDayOfMonth(self):
        return self._date_time.getDayOfMonth()

    def getDayOfYear(self):
        return self._date_time.getDayOfYear()

    def getDayOfWeek(self):
        return self._date_time.getDayOfWeek()

    def getHour(self):
        return self._date_time.getHour()

    def getMinute(self):
        return self._date_time.getMinute()

    def getSecond(self):
        return self._date_time.getSecond()

    def getNano(self):
        return self._date_time.getNano()

    def _with(self, *arguments):
        if len(arguments) == 1:
            adjuster = arguments[0]
            if isinstance(adjuster, LocalDate):
                return self._resolve_local(LocalDateTime.of(adjuster, self._date_time._time))
            if isinstance(adjuster, LocalTime):
                return self._resolve_local(LocalDateTime.of(self._date_time._date, adjuster))
            if isinstance(adjuster, LocalDateTime):
                return self._resolve_local(adjuster)
            if isinstance(adjuster, OffsetDateTime):
                return ZonedDateTime.ofLocal(adjuster.toLocalDateTime(), self._zone, adjuster.getOffset())
            if isinstance(adjuster, Instant):
                return ZonedDateTime._create(adjuster._seconds, adjuster._nanos, self._zone)
            if isinstance(adjuster, ZoneOffset):
                return self._resolve_offset(adjuster)
            return _adjust_into(adjuster, self)
        field, new_value = arguments[0], _number(arguments[1])
        if isinstance(field, ChronoField):
            if field is ChronoField.INSTANT_SECONDS:
                return ZonedDateTime._create(new_value, self.getNano(), self._zone)
            if field is ChronoField.OFFSET_SECONDS:
                return self._resolve_offset(ZoneOffset.ofTotalSeconds(field.checkValidIntValue(new_value)))
            return self._resolve_local(getattr(self._date_time, 'with')(field, new_value))
        return field.adjustInto(self, new_value)

    def withYear(self, year):
        return self._resolve_local(self._date_time.withYear(year))

    def withMonth(self, month):
        return self._resolve_local(self._date_time.withMonth(month))

    def withDayOfMonth(self, day_of_month):
        return self._resolve_local(self._date_time.withDayOfMonth(day_of_month))

    def withDayOfYear(self, day_of_year):
        return self._resolve_local(self._date_time.withDayOfYear(day_of_year))

    def withHour(self, hour):
        return self._resolve_local(self._date_time.withHour(hour))

    def withMinute(self, minute):
        return self._resolve_local(self._date_time.withMinute(minute))

    def withSecond(self, second):
        return self._resolve_local(self._date_time.withSecond(second))

    def withNano(self, nano_of_second):
        return self._resolve_local(self._date_time.withNano(nano_of_second))

    def truncatedTo(self, unit):
        return self._resolve_local(self._date_time.truncatedTo(unit))

    def plus(self, *arguments):
        if len(arguments) == 1:
            amount = arguments[0]
            if isinstance(amount, Period):
                return self._resolve_local(self._date_time.plus(amount))
            return _require(amount, 'amountToAdd').addTo(self)
        amount, unit = arguments
        if isinstance(unit, ChronoUnit):
            if unit.isDateBased():
                return self._resolve_local(self._date_time.plus(amount, unit))
            return self._resolve_instant(self._date_time.plus(amount, unit))
        return unit.addTo(self, _number(amount))

    def plusYears(self, years):
        return self._resolve_local(self._date_time.plusYears(years))

    def plusMonths(self, months):
        return self._resolve_local(self._date_time.plusMonths(months))

    def plusWeeks(self, weeks):
        return self._resolve_local(self._date_time.plusWeeks(weeks))

    def plusDays(self, days):
        return self._resolve_local(self._date_time.plusDays(days))

    def plusHours(self, hours):
        return self._resolve_instant(self._date_time.plusHours(hours))

    def plusMinutes(self, minutes):
        return self._resolve_instant(self._date_time.plusMinutes(minutes))

    def plusSeconds(self, seconds):
        return self._resolve_instant(self._date_time.plusSeconds(seconds))

    def plusNanos(self, nanos):
        return self._resolve_instant(self._date_time.plusNanos(nanos))

    def minus(self, *arguments):
        if len(arguments) == 1:
            amount = arguments[0]
            if isinstance(amount, Period):
                return self._resolve_local(self._date_time.minus(amount))
            return _require(amount, 'amountToSubtract').subtractFrom(self)
        return Temporal.minus(self, *arguments)

    def minusYears(self, years):
        years = _number(years)
        return self.plusYears(_LONG_MAX).plusYears(1) if years == _LONG_MIN else self.plusYears(-years)

    def minusMonths(self, months):
        months = _number(months)
        return self.plusMonths(_LONG_MAX).plusMonths(1) if months == _LONG_MIN else self.plusMonths(-months)

    def minusWeeks(self, weeks):
        weeks = _number(weeks)
        return self.plusWeeks(_LONG_MAX).plusWeeks(1) if weeks == _LONG_MIN else self.plusWeeks(-weeks)

    def minusDays(self, days):
        days = _number(days)
        return self.plusDays(_LONG_MAX).plusDays(1) if days == _LONG_MIN else self.plusDays(-days)

    def minusHours(self, hours):
        hours = _number(hours)
        return self.plusHours(_LONG_MAX).plusHours(1) if hours == _LONG_MIN else self.plusHours(-hours)

    def minusMinutes(self, minutes):
        minutes = _number(minutes)
        return self.plusMinutes(_LONG_MAX).plusMinutes(1) if minutes == _LONG_MIN else self.plusMinutes(-minutes)

    def minusSeconds(self, seconds):
        seconds = _number(seconds)
        return self.plusSeconds(_LONG_MAX).plusSeconds(1) if seconds == _LONG_MIN else self.plusSeconds(-seconds)

    def minusNanos(self, nanos):
        nanos = _number(nanos)
        return self.plusNanos(_LONG_MAX).plusNanos(1) if nanos == _LONG_MIN else self.plusNanos(-nanos)

    def query(self, query):
        if query is TemporalQueries.LOCAL_DATE:
            return self._date_time._date
        if query is TemporalQueries.ZONE or query is TemporalQueries.ZONE_ID:
            return self._zone
        if query is TemporalQueries.OFFSET:
            return self._offset
        if query is TemporalQueries.LOCAL_TIME:
            return self._date_time._time
        if query is TemporalQueries.CHRONO:
            return IsoChronology.INSTANCE
        if query is TemporalQueries.PRECISION:
            return ChronoUnit.NANOS
        return _query_from(query, self)

    def until(self, end_exclusive, unit):
        end = ZonedDateTime._from(end_exclusive)
        if isinstance(unit, ChronoUnit):
            end = end.withZoneSameInstant(self._zone)
            if unit.isDateBased():
                return self._date_time.until(end._date_time, unit)
            return self.toOffsetDateTime().until(end.toOffsetDateTime(), unit)
        return unit.between(self, end)

    def format(self, formatter):
        return _require(formatter, 'formatter').format(self)

    def toOffsetDateTime(self):
        return OffsetDateTime.of(self._date_time, self._offset)

    def toInstant(self):
        return Instant.ofEpochSecond(self.toEpochSecond(), self._date_time._time._nano)

    def toEpochSecond(self):
        return self._date_time.toEpochSecond(self._offset)

    def compareTo(self, other):
        result = _compare(self.toEpochSecond(), other.toEpochSecond())
        if result == 0:
            result = self.toLocalTime().getNano() - other.toLocalTime().getNano()
            if result == 0:
                result = self.toLocalDateTime().compareTo(other.toLocalDateTime())
                if result == 0:
                    result = String.compareTo(self.getZone().getId(), other.getZone().getId())
                    if result == 0:
                        result = self.getChronology().compareTo(other.getChronology())
        return result

    def isAfter(self, other):
        left, right = self.toEpochSecond(), other.toEpochSecond()
        return left > right or (left == right and self.toLocalTime().getNano() > other.toLocalTime().getNano())

    def isBefore(self, other):
        left, right = self.toEpochSecond(), other.toEpochSecond()
        return left < right or (left == right and self.toLocalTime().getNano() < other.toLocalTime().getNano())

    def isEqual(self, other):
        return self.toEpochSecond() == other.toEpochSecond() and self.toLocalTime().getNano() == other.toLocalTime().getNano()

    def equals(self, other):
        return other is self or (isinstance(other, ZonedDateTime) and self._date_time.equals(other._date_time) and
                                 self._offset.equals(other._offset) and self._zone.equals(other._zone))

    def hashCode(self):
        return _int32(self._date_time.hashCode() ^ self._offset.hashCode() ^ _rotate_left(self._zone.hashCode(), 3))

    def toString(self):
        text = self._date_time.toString() + self._offset.toString()
        if self._offset is not self._zone:
            text += '[' + self._zone.toString() + ']'
        return text


setattr(ZonedDateTime, 'from', staticmethod(ZonedDateTime._from))


_YEAR_UNITS = ('YEARS', 'DECADES', 'CENTURIES', 'MILLENNIA', 'ERAS')


@java_class('java.time.Year')
class Year(Temporal, TemporalAdjuster, Comparable, Serializable):
    MIN_VALUE = _YEAR_MIN
    MAX_VALUE = _YEAR_MAX

    def __init__(self, year):
        self._year = year

    @staticmethod
    def now(*arguments):
        return Year.of(LocalDate.now(*arguments)._year)

    @staticmethod
    def of(iso_year):
        return Year(ChronoField.YEAR.checkValidValue(iso_year))

    @staticmethod
    def _from(temporal):
        if isinstance(temporal, Year):
            return temporal
        _require(temporal, 'temporal')
        try:
            if not IsoChronology.INSTANCE.equals(Chronology._from(temporal)):
                temporal = LocalDate._from(temporal)
            return Year.of(temporal.get(ChronoField.YEAR))
        except DateTimeException as error:
            raise _unable('Year', temporal, error)

    @staticmethod
    def parse(text, *formatter):
        chosen = formatter[0] if formatter else _format_module().year_parser()
        _require(chosen, 'formatter')
        return chosen.parse(text, Year._from)

    def getValue(self):
        return self._year

    def isSupported(self, field_or_unit):
        if isinstance(field_or_unit, ChronoField):
            return field_or_unit in (ChronoField.YEAR, ChronoField.YEAR_OF_ERA, ChronoField.ERA)
        if isinstance(field_or_unit, ChronoUnit):
            return field_or_unit.name() in _YEAR_UNITS
        return field_or_unit is not None and field_or_unit.isSupportedBy(self)

    def range(self, field):
        if field is ChronoField.YEAR_OF_ERA:
            return ValueRange.of(1, _YEAR_MAX + 1) if self._year <= 0 else ValueRange.of(1, _YEAR_MAX)
        return Temporal.range(self, field)

    def get(self, field):
        return self.range(field).checkValidIntValue(self.getLong(field), field)

    def getLong(self, field):
        if isinstance(field, ChronoField):
            if field is ChronoField.YEAR_OF_ERA:
                return 1 - self._year if self._year < 1 else self._year
            if field is ChronoField.YEAR:
                return self._year
            if field is ChronoField.ERA:
                return 0 if self._year < 1 else 1
            raise _unsupported_field(field)
        return field.getFrom(self)

    def isValidMonthDay(self, month_day):
        return month_day is not None and month_day.isValidYear(self._year)

    def length(self):
        return 366 if _is_leap(self._year) else 365

    def _with(self, *arguments):
        if len(arguments) == 1:
            return _adjust_into(arguments[0], self)
        field, new_value = arguments[0], _number(arguments[1])
        if isinstance(field, ChronoField):
            field.checkValidValue(new_value)
            if field is ChronoField.YEAR_OF_ERA:
                return Year.of(1 - new_value if self._year < 1 else new_value)
            if field is ChronoField.YEAR:
                return Year.of(new_value)
            if field is ChronoField.ERA:
                return self if self.getLong(ChronoField.ERA) == new_value else Year.of(1 - self._year)
            raise _unsupported_field(field)
        return field.adjustInto(self, new_value)

    def plus(self, *arguments):
        if len(arguments) == 1:
            return _require(arguments[0], 'amountToAdd').addTo(self)
        amount, unit = _number(arguments[0]), arguments[1]
        if isinstance(unit, ChronoUnit):
            if unit is ChronoUnit.YEARS:
                return self.plusYears(amount)
            if unit is ChronoUnit.DECADES:
                return self.plusYears(_mul(amount, 10))
            if unit is ChronoUnit.CENTURIES:
                return self.plusYears(_mul(amount, 100))
            if unit is ChronoUnit.MILLENNIA:
                return self.plusYears(_mul(amount, 1000))
            if unit is ChronoUnit.ERAS:
                return getattr(self, 'with')(ChronoField.ERA, _add(self.getLong(ChronoField.ERA), amount))
            raise _unsupported_unit(unit)
        return unit.addTo(self, amount)

    def plusYears(self, years):
        years = _number(years)
        if years == 0:
            return self
        return Year.of(ChronoField.YEAR.checkValidIntValue(_wrap64(self._year + years)))

    def minus(self, *arguments):
        if len(arguments) == 1:
            return _require(arguments[0], 'amountToSubtract').subtractFrom(self)
        return Temporal.minus(self, *arguments)

    def minusYears(self, years):
        years = _number(years)
        return self.plusYears(_LONG_MAX).plusYears(1) if years == _LONG_MIN else self.plusYears(-years)

    def query(self, query):
        if query is TemporalQueries.CHRONO:
            return IsoChronology.INSTANCE
        if query is TemporalQueries.PRECISION:
            return ChronoUnit.YEARS
        return Temporal.query(self, query)

    def adjustInto(self, temporal):
        _iso_only(temporal)
        return getattr(temporal, 'with')(ChronoField.YEAR, self._year)

    def until(self, end_exclusive, unit):
        end = Year._from(end_exclusive)
        if isinstance(unit, ChronoUnit):
            years = end._year - self._year
            if unit is ChronoUnit.YEARS:
                return years
            if unit is ChronoUnit.DECADES:
                return _tdiv(years, 10)
            if unit is ChronoUnit.CENTURIES:
                return _tdiv(years, 100)
            if unit is ChronoUnit.MILLENNIA:
                return _tdiv(years, 1000)
            if unit is ChronoUnit.ERAS:
                return end.getLong(ChronoField.ERA) - self.getLong(ChronoField.ERA)
            raise _unsupported_unit(unit)
        return unit.between(self, end)

    def format(self, formatter):
        return _require(formatter, 'formatter').format(self)

    def atDay(self, day_of_year):
        return LocalDate.ofYearDay(self._year, day_of_year)

    def atMonth(self, month):
        return YearMonth.of(self._year, month)

    def atMonthDay(self, month_day):
        return month_day.atYear(self._year)

    def compareTo(self, other):
        return self._year - other._year

    def isAfter(self, other):
        return self._year > other._year

    def isBefore(self, other):
        return self._year < other._year

    def equals(self, other):
        return other is self or (isinstance(other, Year) and self._year == other._year)

    def hashCode(self):
        return self._year

    def toString(self):
        return str(self._year)


class _LeapYearMethod(object):
    def __get__(self, instance, owner):
        if instance is None:
            return lambda year: _is_leap(_number(year))
        return lambda: _is_leap(instance._year)


setattr(Year, 'from', staticmethod(Year._from))
setattr(Year, 'isLeap', _LeapYearMethod())
_YEAR_MONTH_UNITS = ('MONTHS', 'YEARS', 'DECADES', 'CENTURIES', 'MILLENNIA', 'ERAS')


@java_class('java.time.YearMonth')
class YearMonth(Temporal, TemporalAdjuster, Comparable, Serializable):
    def __init__(self, year, month):
        self._year = year
        self._month = month

    @staticmethod
    def now(*arguments):
        date = LocalDate.now(*arguments)
        return YearMonth.of(date._year, date._month)

    @staticmethod
    def of(year, month):
        year = ChronoField.YEAR.checkValidValue(year)
        month = ChronoField.MONTH_OF_YEAR.checkValidValue(_month_value(month))
        return YearMonth(year, month)

    @staticmethod
    def _from(temporal):
        if isinstance(temporal, YearMonth):
            return temporal
        _require(temporal, 'temporal')
        try:
            if not IsoChronology.INSTANCE.equals(Chronology._from(temporal)):
                temporal = LocalDate._from(temporal)
            return YearMonth.of(temporal.get(ChronoField.YEAR), temporal.get(ChronoField.MONTH_OF_YEAR))
        except DateTimeException as error:
            raise _unable('YearMonth', temporal, error)

    @staticmethod
    def parse(text, *formatter):
        chosen = formatter[0] if formatter else _format_module().year_month_parser()
        _require(chosen, 'formatter')
        return chosen.parse(text, YearMonth._from)

    def isSupported(self, field_or_unit):
        if isinstance(field_or_unit, ChronoField):
            return field_or_unit in (ChronoField.YEAR, ChronoField.MONTH_OF_YEAR, ChronoField.PROLEPTIC_MONTH, ChronoField.YEAR_OF_ERA,
                                     ChronoField.ERA)
        if isinstance(field_or_unit, ChronoUnit):
            return field_or_unit.name() in _YEAR_MONTH_UNITS
        return field_or_unit is not None and field_or_unit.isSupportedBy(self)

    def range(self, field):
        if field is ChronoField.YEAR_OF_ERA:
            return ValueRange.of(1, _YEAR_MAX + 1) if self._year <= 0 else ValueRange.of(1, _YEAR_MAX)
        return Temporal.range(self, field)

    def get(self, field):
        return self.range(field).checkValidIntValue(self.getLong(field), field)

    def getLong(self, field):
        if isinstance(field, ChronoField):
            if field is ChronoField.MONTH_OF_YEAR:
                return self._month
            if field is ChronoField.PROLEPTIC_MONTH:
                return self._proleptic_month()
            if field is ChronoField.YEAR_OF_ERA:
                return 1 - self._year if self._year < 1 else self._year
            if field is ChronoField.YEAR:
                return self._year
            if field is ChronoField.ERA:
                return 0 if self._year < 1 else 1
            raise _unsupported_field(field)
        return field.getFrom(self)

    def _proleptic_month(self):
        return self._year * 12 + self._month - 1

    def getYear(self):
        return self._year

    def getMonthValue(self):
        return self._month

    def getMonth(self):
        return _MONTHS[self._month - 1]

    def isLeapYear(self):
        return _is_leap(self._year)

    def isValidDay(self, day_of_month):
        return 1 <= _number(day_of_month) <= self.lengthOfMonth()

    def lengthOfMonth(self):
        return _month_length(self._year, self._month)

    def lengthOfYear(self):
        return 366 if _is_leap(self._year) else 365

    def _with_parts(self, year, month):
        if self._year == year and self._month == month:
            return self
        return YearMonth(year, month)

    def _with(self, *arguments):
        if len(arguments) == 1:
            return _adjust_into(arguments[0], self)
        field, new_value = arguments[0], _number(arguments[1])
        if isinstance(field, ChronoField):
            field.checkValidValue(new_value)
            if field is ChronoField.MONTH_OF_YEAR:
                return self.withMonth(new_value)
            if field is ChronoField.PROLEPTIC_MONTH:
                return self.plusMonths(new_value - self._proleptic_month())
            if field is ChronoField.YEAR_OF_ERA:
                return self.withYear(1 - new_value if self._year < 1 else new_value)
            if field is ChronoField.YEAR:
                return self.withYear(new_value)
            if field is ChronoField.ERA:
                return self if self.getLong(ChronoField.ERA) == new_value else self.withYear(1 - self._year)
            raise _unsupported_field(field)
        return field.adjustInto(self, new_value)

    def withYear(self, year):
        return self._with_parts(ChronoField.YEAR.checkValidValue(year), self._month)

    def withMonth(self, month):
        return self._with_parts(self._year, ChronoField.MONTH_OF_YEAR.checkValidValue(month))

    def plus(self, *arguments):
        if len(arguments) == 1:
            return _require(arguments[0], 'amountToAdd').addTo(self)
        amount, unit = _number(arguments[0]), arguments[1]
        if isinstance(unit, ChronoUnit):
            if unit is ChronoUnit.MONTHS:
                return self.plusMonths(amount)
            if unit is ChronoUnit.YEARS:
                return self.plusYears(amount)
            if unit is ChronoUnit.DECADES:
                return self.plusYears(_mul(amount, 10))
            if unit is ChronoUnit.CENTURIES:
                return self.plusYears(_mul(amount, 100))
            if unit is ChronoUnit.MILLENNIA:
                return self.plusYears(_mul(amount, 1000))
            if unit is ChronoUnit.ERAS:
                return getattr(self, 'with')(ChronoField.ERA, _add(self.getLong(ChronoField.ERA), amount))
            raise _unsupported_unit(unit)
        return unit.addTo(self, amount)

    def plusYears(self, years):
        years = _number(years)
        if years == 0:
            return self
        return self._with_parts(ChronoField.YEAR.checkValidIntValue(_wrap64(self._year + years)), self._month)

    def plusMonths(self, months):
        months = _number(months)
        if months == 0:
            return self
        calculated = _wrap64(self._year * 12 + (self._month - 1) + months)
        return self._with_parts(ChronoField.YEAR.checkValidIntValue(calculated // 12), calculated % 12 + 1)

    def minus(self, *arguments):
        if len(arguments) == 1:
            return _require(arguments[0], 'amountToSubtract').subtractFrom(self)
        return Temporal.minus(self, *arguments)

    def minusYears(self, years):
        years = _number(years)
        return self.plusYears(_LONG_MAX).plusYears(1) if years == _LONG_MIN else self.plusYears(-years)

    def minusMonths(self, months):
        months = _number(months)
        return self.plusMonths(_LONG_MAX).plusMonths(1) if months == _LONG_MIN else self.plusMonths(-months)

    def query(self, query):
        if query is TemporalQueries.CHRONO:
            return IsoChronology.INSTANCE
        if query is TemporalQueries.PRECISION:
            return ChronoUnit.MONTHS
        return Temporal.query(self, query)

    def adjustInto(self, temporal):
        _iso_only(temporal)
        return getattr(temporal, 'with')(ChronoField.PROLEPTIC_MONTH, self._proleptic_month())

    def until(self, end_exclusive, unit):
        end = YearMonth._from(end_exclusive)
        if isinstance(unit, ChronoUnit):
            months = end._proleptic_month() - self._proleptic_month()
            if unit is ChronoUnit.MONTHS:
                return months
            if unit is ChronoUnit.YEARS:
                return _tdiv(months, 12)
            if unit is ChronoUnit.DECADES:
                return _tdiv(months, 120)
            if unit is ChronoUnit.CENTURIES:
                return _tdiv(months, 1200)
            if unit is ChronoUnit.MILLENNIA:
                return _tdiv(months, 12000)
            if unit is ChronoUnit.ERAS:
                return end.getLong(ChronoField.ERA) - self.getLong(ChronoField.ERA)
            raise _unsupported_unit(unit)
        return unit.between(self, end)

    def format(self, formatter):
        return _require(formatter, 'formatter').format(self)

    def atDay(self, day_of_month):
        return LocalDate.of(self._year, self._month, day_of_month)

    def atEndOfMonth(self):
        return LocalDate.of(self._year, self._month, self.lengthOfMonth())

    def compareTo(self, other):
        result = self._year - other._year
        return result if result != 0 else self._month - other._month

    def isAfter(self, other):
        return self.compareTo(other) > 0

    def isBefore(self, other):
        return self.compareTo(other) < 0

    def equals(self, other):
        return other is self or (isinstance(other, YearMonth) and self._year == other._year and self._month == other._month)

    def hashCode(self):
        return _int32(self._year ^ (self._month << 27))

    def toString(self):
        year = self._year
        if abs(year) < 1000:
            text = ('-%04d' % -year) if year < 0 else '%04d' % year
        else:
            text = str(year)
        return '%s-%02d' % (text, self._month)


setattr(YearMonth, 'from', staticmethod(YearMonth._from))


@java_class('java.time.MonthDay')
class MonthDay(TemporalAccessor, TemporalAdjuster, Comparable, Serializable):
    def __init__(self, month, day):
        self._month = month
        self._day = day

    @staticmethod
    def now(*arguments):
        date = LocalDate.now(*arguments)
        return MonthDay.of(date._month, date._day)

    @staticmethod
    def of(month, day_of_month):
        month = month if isinstance(month, Month) else Month.of(month)
        day_of_month = ChronoField.DAY_OF_MONTH.checkValidValue(day_of_month)
        if day_of_month > month.maxLength():
            raise DateTimeException('Illegal value for DayOfMonth field, value %d is not valid for month %s' % (day_of_month, month.name()))
        return MonthDay(month.getValue(), day_of_month)

    @staticmethod
    def _from(temporal):
        if isinstance(temporal, MonthDay):
            return temporal
        try:
            if not IsoChronology.INSTANCE.equals(Chronology._from(temporal)):
                temporal = LocalDate._from(temporal)
            return MonthDay.of(temporal.get(ChronoField.MONTH_OF_YEAR), temporal.get(ChronoField.DAY_OF_MONTH))
        except DateTimeException as error:
            raise _unable('MonthDay', temporal, error)

    @staticmethod
    def parse(text, *formatter):
        chosen = formatter[0] if formatter else _format_module().month_day_parser()
        _require(chosen, 'formatter')
        return chosen.parse(text, MonthDay._from)

    def isSupported(self, field):
        if isinstance(field, ChronoField):
            return field is ChronoField.MONTH_OF_YEAR or field is ChronoField.DAY_OF_MONTH
        return field is not None and field.isSupportedBy(self)

    def range(self, field):
        if field is ChronoField.MONTH_OF_YEAR:
            return field.range()
        if field is ChronoField.DAY_OF_MONTH:
            month = self.getMonth()
            return ValueRange.of(1, month.minLength(), month.maxLength())
        return TemporalAccessor.range(self, field)

    def get(self, field):
        return self.range(field).checkValidIntValue(self.getLong(field), field)

    def getLong(self, field):
        if isinstance(field, ChronoField):
            if field is ChronoField.DAY_OF_MONTH:
                return self._day
            if field is ChronoField.MONTH_OF_YEAR:
                return self._month
            raise _unsupported_field(field)
        return field.getFrom(self)

    def getMonthValue(self):
        return self._month

    def getMonth(self):
        return _MONTHS[self._month - 1]

    def getDayOfMonth(self):
        return self._day

    def isValidYear(self, year):
        return not (self._day == 29 and self._month == 2 and not _is_leap(_number(year)))

    def withMonth(self, month):
        return self._with(Month.of(month))

    def _with(self, month):
        _require(month, 'month')
        if month.getValue() == self._month:
            return self
        return MonthDay(month.getValue(), min(self._day, month.maxLength()))

    def withDayOfMonth(self, day_of_month):
        if _number(day_of_month) == self._day:
            return self
        return MonthDay.of(self._month, day_of_month)

    def query(self, query):
        if query is TemporalQueries.CHRONO:
            return IsoChronology.INSTANCE
        return TemporalAccessor.query(self, query)

    def adjustInto(self, temporal):
        _iso_only(temporal)
        temporal = getattr(temporal, 'with')(ChronoField.MONTH_OF_YEAR, self._month)
        return getattr(temporal, 'with')(ChronoField.DAY_OF_MONTH, min(temporal.range(ChronoField.DAY_OF_MONTH).getMaximum(), self._day))

    def format(self, formatter):
        return _require(formatter, 'formatter').format(self)

    def atYear(self, year):
        return LocalDate.of(year, self._month, self._day if self.isValidYear(year) else 28)

    def compareTo(self, other):
        result = self._month - other._month
        return result if result != 0 else self._day - other._day

    def isAfter(self, other):
        return self.compareTo(other) > 0

    def isBefore(self, other):
        return self.compareTo(other) < 0

    def equals(self, other):
        return other is self or (isinstance(other, MonthDay) and self._month == other._month and self._day == other._day)

    def hashCode(self):
        return (self._month << 6) + self._day

    def toString(self):
        return '--%02d-%02d' % (self._month, self._day)


setattr(MonthDay, 'from', staticmethod(MonthDay._from))
setattr(MonthDay, 'with', lambda self, month: self._with(month))


@java_class('java.time.Clock')
class Clock(JavaObject):
    @staticmethod
    def systemUTC():
        return _SystemClock.UTC

    @staticmethod
    def systemDefaultZone():
        return _SystemClock(ZoneId.systemDefault())

    @staticmethod
    def system(zone):
        _require(zone, 'zone')
        if zone is ZoneOffset.UTC:
            return _SystemClock.UTC
        return _SystemClock(zone)

    @staticmethod
    def tickMillis(zone):
        return _TickClock(Clock.system(zone), 1000000)

    @staticmethod
    def tickSeconds(zone):
        return _TickClock(Clock.system(zone), NANOS_PER_SECOND)

    @staticmethod
    def tickMinutes(zone):
        return _TickClock(Clock.system(zone), NANOS_PER_MINUTE)

    @staticmethod
    def tick(base_clock, tick_duration):
        _require(base_clock, 'baseClock')
        _require(tick_duration, 'tickDuration')
        if tick_duration.isNegative():
            raise _exc('java.lang.IllegalArgumentException', 'Tick duration must not be negative')
        tick_nanos = tick_duration.toNanos()
        if tick_nanos % 1000000 != 0 and NANOS_PER_SECOND % tick_nanos != 0:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid tick duration')
        if tick_nanos <= 1:
            return base_clock
        return _TickClock(base_clock, tick_nanos)

    @staticmethod
    def fixed(fixed_instant, zone):
        _require(fixed_instant, 'fixedInstant')
        _require(zone, 'zone')
        return _FixedClock(fixed_instant, zone)

    @staticmethod
    def offset(base_clock, offset_duration):
        _require(base_clock, 'baseClock')
        _require(offset_duration, 'offsetDuration')
        if offset_duration.equals(Duration.ZERO):
            return base_clock
        return _OffsetClock(base_clock, offset_duration)

    def getZone(self):
        raise _exc('java.lang.AbstractMethodError', 'java.time.Clock.getZone')

    def withZone(self, zone):
        raise _exc('java.lang.AbstractMethodError', 'java.time.Clock.withZone')

    def millis(self):
        return self.instant().toEpochMilli()

    def instant(self):
        raise _exc('java.lang.AbstractMethodError', 'java.time.Clock.instant')


@java_class('java.time.Clock$SystemClock')
class _SystemClock(Clock, Serializable):
    def __init__(self, zone):
        self._zone = zone

    def getZone(self):
        return self._zone

    def withZone(self, zone):
        if zone.equals(self._zone):
            return self
        return _SystemClock(zone)

    def millis(self):
        return time.time_ns() // 1000000

    def instant(self):
        return Instant.ofEpochSecond(0, time.time_ns())

    def equals(self, other):
        return isinstance(other, _SystemClock) and self._zone.equals(other._zone)

    def hashCode(self):
        return _int32(self._zone.hashCode() + 1)

    def toString(self):
        return 'SystemClock[%s]' % self._zone.toString()


_SystemClock.UTC = _SystemClock(ZoneOffset.UTC)


@java_class('java.time.Clock$FixedClock')
class _FixedClock(Clock, Serializable):
    def __init__(self, instant, zone):
        self._instant = instant
        self._zone = zone

    def getZone(self):
        return self._zone

    def withZone(self, zone):
        if zone.equals(self._zone):
            return self
        return _FixedClock(self._instant, zone)

    def millis(self):
        return self._instant.toEpochMilli()

    def instant(self):
        return self._instant

    def equals(self, other):
        return isinstance(other, _FixedClock) and self._instant.equals(other._instant) and self._zone.equals(other._zone)

    def hashCode(self):
        return _int32(self._instant.hashCode() ^ self._zone.hashCode())

    def toString(self):
        return 'FixedClock[%s,%s]' % (self._instant.toString(), self._zone.toString())


@java_class('java.time.Clock$OffsetClock')
class _OffsetClock(Clock, Serializable):
    def __init__(self, base_clock, offset):
        self._base_clock = base_clock
        self._offset = offset

    def getZone(self):
        return self._base_clock.getZone()

    def withZone(self, zone):
        if zone.equals(self._base_clock.getZone()):
            return self
        return _OffsetClock(self._base_clock.withZone(zone), self._offset)

    def millis(self):
        return _add(self._base_clock.millis(), self._offset.toMillis())

    def instant(self):
        return self._base_clock.instant().plus(self._offset)

    def equals(self, other):
        return isinstance(other, _OffsetClock) and self._base_clock.equals(other._base_clock) and self._offset.equals(other._offset)

    def hashCode(self):
        return _int32(self._base_clock.hashCode() ^ self._offset.hashCode())

    def toString(self):
        return 'OffsetClock[%s,%s]' % (self._base_clock.toString(), self._offset.toString())


@java_class('java.time.Clock$TickClock')
class _TickClock(Clock, Serializable):
    def __init__(self, base_clock, tick_nanos):
        self._base_clock = base_clock
        self._tick_nanos = tick_nanos

    def getZone(self):
        return self._base_clock.getZone()

    def withZone(self, zone):
        if zone.equals(self._base_clock.getZone()):
            return self
        return _TickClock(self._base_clock.withZone(zone), self._tick_nanos)

    def millis(self):
        millis = self._base_clock.millis()
        return millis - millis % (self._tick_nanos // 1000000)

    def instant(self):
        if self._tick_nanos % 1000000 == 0:
            millis = self._base_clock.millis()
            return Instant.ofEpochMilli(millis - millis % (self._tick_nanos // 1000000))
        instant = self._base_clock.instant()
        return instant.minusNanos(instant.getNano() % self._tick_nanos)

    def equals(self, other):
        return isinstance(other, _TickClock) and self._base_clock.equals(other._base_clock) and self._tick_nanos == other._tick_nanos

    def hashCode(self):
        return _int32(self._base_clock.hashCode() ^ _long_hash(self._tick_nanos))

    def toString(self):
        return 'TickClock[%s,%s]' % (self._base_clock.toString(), Duration.ofNanos(self._tick_nanos).toString())


class _Query(TemporalQuery):
    def __init__(self, name, function):
        self._name = name
        self._function = function

    def queryFrom(self, temporal):
        return self._function(temporal)

    def __call__(self, temporal):
        return self._function(temporal)

    def toString(self):
        return self._name


def _offset_query(temporal):
    if temporal.isSupported(ChronoField.OFFSET_SECONDS):
        return ZoneOffset.ofTotalSeconds(temporal.get(ChronoField.OFFSET_SECONDS))
    return None


def _zone_query(temporal):
    zone = temporal.query(TemporalQueries.ZONE_ID)
    return zone if zone is not None else temporal.query(TemporalQueries.OFFSET)


def _local_date_query(temporal):
    if temporal.isSupported(ChronoField.EPOCH_DAY):
        return LocalDate.ofEpochDay(temporal.getLong(ChronoField.EPOCH_DAY))
    return None


def _local_time_query(temporal):
    if temporal.isSupported(ChronoField.NANO_OF_DAY):
        return LocalTime.ofNanoOfDay(temporal.getLong(ChronoField.NANO_OF_DAY))
    return None


@java_class('java.time.temporal.TemporalQueries')
class TemporalQueries(JavaObject):
    @staticmethod
    def zoneId():
        return TemporalQueries.ZONE_ID

    @staticmethod
    def chronology():
        return TemporalQueries.CHRONO

    @staticmethod
    def precision():
        return TemporalQueries.PRECISION

    @staticmethod
    def zone():
        return TemporalQueries.ZONE

    @staticmethod
    def offset():
        return TemporalQueries.OFFSET

    @staticmethod
    def localDate():
        return TemporalQueries.LOCAL_DATE

    @staticmethod
    def localTime():
        return TemporalQueries.LOCAL_TIME


TemporalQueries.ZONE_ID = _Query('ZoneId', lambda temporal: temporal.query(TemporalQueries.ZONE_ID))
TemporalQueries.CHRONO = _Query('Chronology', lambda temporal: temporal.query(TemporalQueries.CHRONO))
TemporalQueries.PRECISION = _Query('Precision', lambda temporal: temporal.query(TemporalQueries.PRECISION))
TemporalQueries.OFFSET = _Query('Offset', _offset_query)
TemporalQueries.ZONE = _Query('Zone', _zone_query)
TemporalQueries.LOCAL_DATE = _Query('LocalDate', _local_date_query)
TemporalQueries.LOCAL_TIME = _Query('LocalTime', _local_time_query)


class _Adjuster(TemporalAdjuster):
    def __init__(self, function):
        self._function = function

    def adjustInto(self, temporal):
        return self._function(temporal)

    def __call__(self, temporal):
        return self._function(temporal)


def _day_of_week_value(day_of_week):
    return _require(day_of_week, 'dayOfWeek').getValue()


@java_class('java.time.temporal.TemporalAdjusters')
class TemporalAdjusters(JavaObject):
    @staticmethod
    def ofDateAdjuster(date_based_adjuster):
        _require(date_based_adjuster, 'dateBasedAdjuster')

        def adjust(temporal):
            date = LocalDate._from(temporal)
            return getattr(temporal, 'with')(jcollections._call(date_based_adjuster, date, method='apply'))
        return _Adjuster(adjust)

    @staticmethod
    def firstDayOfMonth():
        return _Adjuster(lambda temporal: getattr(temporal, 'with')(ChronoField.DAY_OF_MONTH, 1))

    @staticmethod
    def lastDayOfMonth():
        return _Adjuster(lambda temporal: getattr(temporal, 'with')(ChronoField.DAY_OF_MONTH,
                                                                    temporal.range(ChronoField.DAY_OF_MONTH).getMaximum()))

    @staticmethod
    def firstDayOfNextMonth():
        return _Adjuster(lambda temporal: getattr(temporal, 'with')(ChronoField.DAY_OF_MONTH, 1).plus(1, ChronoUnit.MONTHS))

    @staticmethod
    def firstDayOfYear():
        return _Adjuster(lambda temporal: getattr(temporal, 'with')(ChronoField.DAY_OF_YEAR, 1))

    @staticmethod
    def lastDayOfYear():
        return _Adjuster(lambda temporal: getattr(temporal, 'with')(ChronoField.DAY_OF_YEAR, temporal.range(ChronoField.DAY_OF_YEAR).getMaximum()))

    @staticmethod
    def firstDayOfNextYear():
        return _Adjuster(lambda temporal: getattr(temporal, 'with')(ChronoField.DAY_OF_YEAR, 1).plus(1, ChronoUnit.YEARS))

    @staticmethod
    def firstInMonth(day_of_week):
        return TemporalAdjusters.dayOfWeekInMonth(1, day_of_week)

    @staticmethod
    def lastInMonth(day_of_week):
        return TemporalAdjusters.dayOfWeekInMonth(-1, day_of_week)

    @staticmethod
    def dayOfWeekInMonth(ordinal, day_of_week):
        value = _day_of_week_value(day_of_week)
        ordinal = _number(ordinal)
        if ordinal >= 0:
            def forward(temporal):
                first = getattr(temporal, 'with')(ChronoField.DAY_OF_MONTH, 1)
                current = first.get(ChronoField.DAY_OF_WEEK)
                difference = (value - current + 7) % 7 + (ordinal - 1) * 7
                return first.plus(difference, ChronoUnit.DAYS)
            return _Adjuster(forward)

        def backward(temporal):
            last = getattr(temporal, 'with')(ChronoField.DAY_OF_MONTH, temporal.range(ChronoField.DAY_OF_MONTH).getMaximum())
            current = last.get(ChronoField.DAY_OF_WEEK)
            difference = value - current
            difference = 0 if difference == 0 else (difference - 7 if difference > 0 else difference)
            difference -= (-ordinal - 1) * 7
            return last.plus(difference, ChronoUnit.DAYS)
        return _Adjuster(backward)

    @staticmethod
    def next(day_of_week):
        value = _day_of_week_value(day_of_week)

        def adjust(temporal):
            difference = temporal.get(ChronoField.DAY_OF_WEEK) - value
            return temporal.plus(7 - difference if difference >= 0 else -difference, ChronoUnit.DAYS)
        return _Adjuster(adjust)

    @staticmethod
    def nextOrSame(day_of_week):
        value = _day_of_week_value(day_of_week)

        def adjust(temporal):
            current = temporal.get(ChronoField.DAY_OF_WEEK)
            if current == value:
                return temporal
            difference = current - value
            return temporal.plus(7 - difference if difference >= 0 else -difference, ChronoUnit.DAYS)
        return _Adjuster(adjust)

    @staticmethod
    def previous(day_of_week):
        value = _day_of_week_value(day_of_week)

        def adjust(temporal):
            difference = value - temporal.get(ChronoField.DAY_OF_WEEK)
            return temporal.minus(7 - difference if difference >= 0 else -difference, ChronoUnit.DAYS)
        return _Adjuster(adjust)

    @staticmethod
    def previousOrSame(day_of_week):
        value = _day_of_week_value(day_of_week)

        def adjust(temporal):
            current = temporal.get(ChronoField.DAY_OF_WEEK)
            if current == value:
                return temporal
            difference = value - current
            return temporal.minus(7 - difference if difference >= 0 else -difference, ChronoUnit.DAYS)
        return _Adjuster(adjust)


_QUARTER_DAYS = (0, 90, 181, 273, 0, 91, 182, 274)


def _is_iso(temporal):
    return Chronology._from(temporal).equals(IsoChronology.INSTANCE)


def _ensure_iso(temporal):
    if not _is_iso(temporal):
        raise DateTimeException('Resolve requires IsoChronology')


def _week_range_of_year(week_based_year):
    date = LocalDate.of(week_based_year, 1, 1)
    day_of_week = date.getDayOfWeek()
    if day_of_week is DayOfWeek.THURSDAY or (day_of_week is DayOfWeek.WEDNESDAY and date.isLeapYear()):
        return 53
    return 52


def _week_range(date):
    return ValueRange.of(1, _week_range_of_year(_week_based_year(date)))


def _week(date):
    day_of_week0 = date.getDayOfWeek().ordinal()
    day_of_year0 = date.getDayOfYear() - 1
    thursday0 = day_of_year0 + (3 - day_of_week0)
    aligned = _tdiv(thursday0, 7)
    first_thursday0 = thursday0 - aligned * 7
    first_monday0 = first_thursday0 - 3
    if first_monday0 < -3:
        first_monday0 += 7
    if day_of_year0 < first_monday0:
        return _week_range(date.withDayOfYear(180).minusYears(1)).getMaximum()
    week = _tdiv(day_of_year0 - first_monday0, 7) + 1
    if week == 53 and not (first_monday0 == -3 or (first_monday0 == -2 and date.isLeapYear())):
        week = 1
    return week


def _week_based_year(date):
    year = date.getYear()
    day_of_year = date.getDayOfYear()
    if day_of_year <= 3:
        if day_of_year - date.getDayOfWeek().ordinal() < -2:
            year -= 1
    elif day_of_year >= 363:
        day_of_year = day_of_year - 363 - (1 if date.isLeapYear() else 0)
        if day_of_year - date.getDayOfWeek().ordinal() >= 0:
            year += 1
    return year


@java_class('java.time.temporal.IsoFields$Unit')
class _IsoUnit(Enum, TemporalUnit):
    def getDuration(self):
        return self._duration

    def isDurationEstimated(self):
        return True

    def isDateBased(self):
        return True

    def isTimeBased(self):
        return False

    def isSupportedBy(self, temporal):
        return temporal.isSupported(ChronoField.EPOCH_DAY) and _is_iso(temporal)

    def addTo(self, temporal, amount):
        amount = _number(amount)
        if self is _IsoUnit.WEEK_BASED_YEARS:
            return getattr(temporal, 'with')(_IsoField.WEEK_BASED_YEAR, _add(temporal.get(_IsoField.WEEK_BASED_YEAR), amount))
        return temporal.plus(_tdiv(amount, 4), ChronoUnit.YEARS).plus(_tmod(amount, 4) * 3, ChronoUnit.MONTHS)

    def between(self, temporal1_inclusive, temporal2_exclusive):
        if type(temporal1_inclusive) is not type(temporal2_exclusive):
            return temporal1_inclusive.until(temporal2_exclusive, self)
        if self is _IsoUnit.WEEK_BASED_YEARS:
            return _sub(temporal2_exclusive.getLong(_IsoField.WEEK_BASED_YEAR), temporal1_inclusive.getLong(_IsoField.WEEK_BASED_YEAR))
        return _tdiv(temporal1_inclusive.until(temporal2_exclusive, ChronoUnit.MONTHS), 3)

    def toString(self):
        return self._display


for _constant, _display, _seconds in zip(define_enum(_IsoUnit, ('WEEK_BASED_YEARS', 'QUARTER_YEARS')), ('WeekBasedYears', 'QuarterYears'),
                                         (31556952, 31556952 // 4)):
    _constant._display = _display
    _constant._duration = Duration.ofSeconds(_seconds)


@java_class('java.time.temporal.IsoFields$Field')
class _IsoField(Enum, TemporalField):
    def isDateBased(self):
        return True

    def isTimeBased(self):
        return False

    def getBaseUnit(self):
        return (ChronoUnit.DAYS, _IsoUnit.QUARTER_YEARS, ChronoUnit.WEEKS, _IsoUnit.WEEK_BASED_YEARS)[self._enum_ordinal]

    def getRangeUnit(self):
        return (_IsoUnit.QUARTER_YEARS, ChronoUnit.YEARS, _IsoUnit.WEEK_BASED_YEARS, ChronoUnit.FOREVER)[self._enum_ordinal]

    def range(self):
        return self._range

    def getDisplayName(self, locale):
        _require(locale, 'locale')
        if self is _IsoField.WEEK_OF_WEEK_BASED_YEAR:
            return _format_module().field_display_name('week', locale, self.toString())
        return self.toString()

    def isSupportedBy(self, temporal):
        if self is _IsoField.DAY_OF_QUARTER:
            return (temporal.isSupported(ChronoField.DAY_OF_YEAR) and temporal.isSupported(ChronoField.MONTH_OF_YEAR) and
                    temporal.isSupported(ChronoField.YEAR) and _is_iso(temporal))
        if self is _IsoField.QUARTER_OF_YEAR:
            return temporal.isSupported(ChronoField.MONTH_OF_YEAR) and _is_iso(temporal)
        return temporal.isSupported(ChronoField.EPOCH_DAY) and _is_iso(temporal)

    def _check_supported(self, temporal):
        if not self.isSupportedBy(temporal):
            raise UnsupportedTemporalTypeException('Unsupported field: ' + self.toString())

    def rangeRefinedBy(self, temporal):
        self._check_supported(temporal)
        if self is _IsoField.DAY_OF_QUARTER:
            quarter = temporal.getLong(_IsoField.QUARTER_OF_YEAR)
            if quarter == 1:
                return ValueRange.of(1, 91) if IsoChronology.INSTANCE.isLeapYear(temporal.getLong(ChronoField.YEAR)) else ValueRange.of(1, 90)
            if quarter == 2:
                return ValueRange.of(1, 91)
            if quarter in (3, 4):
                return ValueRange.of(1, 92)
            return self._range
        if self is _IsoField.WEEK_OF_WEEK_BASED_YEAR:
            return _week_range(LocalDate._from(temporal))
        return self._range

    def getFrom(self, temporal):
        self._check_supported(temporal)
        if self is _IsoField.DAY_OF_QUARTER:
            day_of_year = temporal.get(ChronoField.DAY_OF_YEAR)
            month = temporal.get(ChronoField.MONTH_OF_YEAR)
            year = temporal.getLong(ChronoField.YEAR)
            return day_of_year - _QUARTER_DAYS[(month - 1) // 3 + (4 if IsoChronology.INSTANCE.isLeapYear(year) else 0)]
        if self is _IsoField.QUARTER_OF_YEAR:
            return (temporal.getLong(ChronoField.MONTH_OF_YEAR) + 2) // 3
        if self is _IsoField.WEEK_OF_WEEK_BASED_YEAR:
            return _week(LocalDate._from(temporal))
        return _week_based_year(LocalDate._from(temporal))

    def adjustInto(self, temporal, new_value):
        new_value = _number(new_value)
        if self is _IsoField.DAY_OF_QUARTER:
            current = self.getFrom(temporal)
            self._range.checkValidValue(new_value, self)
            return getattr(temporal, 'with')(ChronoField.DAY_OF_YEAR, temporal.getLong(ChronoField.DAY_OF_YEAR) + (new_value - current))
        if self is _IsoField.QUARTER_OF_YEAR:
            current = self.getFrom(temporal)
            self._range.checkValidValue(new_value, self)
            return getattr(temporal, 'with')(ChronoField.MONTH_OF_YEAR, temporal.getLong(ChronoField.MONTH_OF_YEAR) + (new_value - current) * 3)
        if self is _IsoField.WEEK_OF_WEEK_BASED_YEAR:
            self._range.checkValidValue(new_value, self)
            return temporal.plus(_sub(new_value, self.getFrom(temporal)), ChronoUnit.WEEKS)
        self._check_supported(temporal)
        new_year = self._range.checkValidIntValue(new_value, _IsoField.WEEK_BASED_YEAR)
        date = LocalDate._from(temporal)
        day_of_week = date.get(ChronoField.DAY_OF_WEEK)
        week = _week(date)
        if week == 53 and _week_range_of_year(new_year) == 52:
            week = 52
        resolved = LocalDate.of(new_year, 1, 4)
        days = (day_of_week - resolved.get(ChronoField.DAY_OF_WEEK)) + (week - 1) * 7
        return getattr(temporal, 'with')(resolved.plusDays(days))

    def resolve(self, field_values, partial_temporal, resolver_style):
        if self is _IsoField.DAY_OF_QUARTER:
            year_value = field_values.get(ChronoField.YEAR)
            quarter_value = field_values.get(_IsoField.QUARTER_OF_YEAR)
            if year_value is None or quarter_value is None:
                return None
            year = ChronoField.YEAR.checkValidIntValue(year_value)
            day_of_quarter = field_values.get(_IsoField.DAY_OF_QUARTER)
            _ensure_iso(partial_temporal)
            if resolver_style is _lenient():
                date = LocalDate.of(year, 1, 1).plusMonths(_mul(_sub(quarter_value, 1), 3))
                day_of_quarter = _sub(day_of_quarter, 1)
            else:
                quarter = _IsoField.QUARTER_OF_YEAR.range().checkValidIntValue(quarter_value, _IsoField.QUARTER_OF_YEAR)
                date = LocalDate.of(year, (quarter - 1) * 3 + 1, 1)
                if day_of_quarter < 1 or day_of_quarter > 90:
                    if resolver_style is _strict():
                        self.rangeRefinedBy(date).checkValidValue(day_of_quarter, self)
                    else:
                        self._range.checkValidValue(day_of_quarter, self)
                day_of_quarter -= 1
            field_values.remove(self)
            field_values.remove(ChronoField.YEAR)
            field_values.remove(_IsoField.QUARTER_OF_YEAR)
            return date.plusDays(day_of_quarter)
        if self is _IsoField.WEEK_OF_WEEK_BASED_YEAR:
            year_value = field_values.get(_IsoField.WEEK_BASED_YEAR)
            day_value = field_values.get(ChronoField.DAY_OF_WEEK)
            if year_value is None or day_value is None:
                return None
            week_based_year = _IsoField.WEEK_BASED_YEAR.range().checkValidIntValue(year_value, _IsoField.WEEK_BASED_YEAR)
            week = field_values.get(_IsoField.WEEK_OF_WEEK_BASED_YEAR)
            _ensure_iso(partial_temporal)
            date = LocalDate.of(week_based_year, 1, 4)
            if resolver_style is _lenient():
                day_of_week = day_value
                if day_of_week > 7:
                    date = date.plusWeeks(_tdiv(day_of_week - 1, 7))
                    day_of_week = _tmod(day_of_week - 1, 7) + 1
                elif day_of_week < 1:
                    date = date.plusWeeks(_tdiv(_sub(day_of_week, 7), 7))
                    day_of_week = _tmod(day_of_week + 6, 7) + 1
                date = getattr(date.plusWeeks(_sub(week, 1)), 'with')(ChronoField.DAY_OF_WEEK, day_of_week)
            else:
                day_of_week = ChronoField.DAY_OF_WEEK.checkValidIntValue(day_value)
                if week < 1 or week > 52:
                    if resolver_style is _strict():
                        _week_range(date).checkValidValue(week, self)
                    else:
                        self._range.checkValidValue(week, self)
                date = getattr(date.plusWeeks(week - 1), 'with')(ChronoField.DAY_OF_WEEK, day_of_week)
            field_values.remove(self)
            field_values.remove(_IsoField.WEEK_BASED_YEAR)
            field_values.remove(ChronoField.DAY_OF_WEEK)
            return date
        return None

    def toString(self):
        return self._display


for _constant, _display, _bounds in zip(define_enum(_IsoField, ('DAY_OF_QUARTER', 'QUARTER_OF_YEAR', 'WEEK_OF_WEEK_BASED_YEAR', 'WEEK_BASED_YEAR')),
                                        ('DayOfQuarter', 'QuarterOfYear', 'WeekOfWeekBasedYear', 'WeekBasedYear'),
                                        ((1, 90, 92), (1, 4), (1, 52, 53), (_YEAR_MIN, _YEAR_MAX))):
    _constant._display = _display
    _constant._range = ValueRange.of(*_bounds)


@java_class('java.time.temporal.IsoFields')
class IsoFields(JavaObject):
    DAY_OF_QUARTER = _IsoField.DAY_OF_QUARTER
    QUARTER_OF_YEAR = _IsoField.QUARTER_OF_YEAR
    WEEK_OF_WEEK_BASED_YEAR = _IsoField.WEEK_OF_WEEK_BASED_YEAR
    WEEK_BASED_YEAR = _IsoField.WEEK_BASED_YEAR
    WEEK_BASED_YEARS = _IsoUnit.WEEK_BASED_YEARS
    QUARTER_YEARS = _IsoUnit.QUARTER_YEARS


@java_class('java.time.temporal.JulianFields$Field')
class _JulianField(Enum, TemporalField):
    def getBaseUnit(self):
        return ChronoUnit.DAYS

    def getRangeUnit(self):
        return ChronoUnit.FOREVER

    def isDateBased(self):
        return True

    def isTimeBased(self):
        return False

    def range(self):
        return self._range

    def isSupportedBy(self, temporal):
        return temporal.isSupported(ChronoField.EPOCH_DAY)

    def rangeRefinedBy(self, temporal):
        if not self.isSupportedBy(temporal):
            raise DateTimeException('Unsupported field: ' + self.toString())
        return self._range

    def getFrom(self, temporal):
        return temporal.getLong(ChronoField.EPOCH_DAY) + self._offset

    def adjustInto(self, temporal, new_value):
        new_value = _number(new_value)
        if not self._range.isValidValue(new_value):
            raise DateTimeException('Invalid value: %s %d' % (self._display, new_value))
        return getattr(temporal, 'with')(ChronoField.EPOCH_DAY, _sub(new_value, self._offset))

    def resolve(self, field_values, partial_temporal, resolver_style):
        value = field_values.remove(self)
        chronology = Chronology._from(partial_temporal)
        if resolver_style is _lenient():
            return chronology.dateEpochDay(_sub(value, self._offset))
        self._range.checkValidValue(value, self)
        return chronology.dateEpochDay(value - self._offset)

    def toString(self):
        return self._display


for _constant, _display, _offset in zip(define_enum(_JulianField, ('JULIAN_DAY', 'MODIFIED_JULIAN_DAY', 'RATA_DIE')),
                                        ('JulianDay', 'ModifiedJulianDay', 'RataDie'), (2440588, 40587, 719163)):
    _constant._display = _display
    _constant._offset = _offset
    _constant._range = ValueRange.of(_EPOCH_DAY_MIN + _offset, _EPOCH_DAY_MAX + _offset)


@java_class('java.time.temporal.JulianFields')
class JulianFields(JavaObject):
    JULIAN_DAY = _JulianField.JULIAN_DAY
    MODIFIED_JULIAN_DAY = _JulianField.MODIFIED_JULIAN_DAY
    RATA_DIE = _JulianField.RATA_DIE


_DAY_OF_WEEK_RANGE = ValueRange.of(1, 7)
_WEEK_OF_MONTH_RANGE = ValueRange.of(0, 1, 4, 6)
_WEEK_OF_YEAR_RANGE = ValueRange.of(0, 1, 52, 54)
_WEEK_OF_WEEK_BASED_YEAR_RANGE = ValueRange.of(1, 52, 53)


@java_class('java.time.temporal.WeekFields$ComputedDayOfField')
class _ComputedDayOfField(TemporalField):
    def __init__(self, name, week_definition, base_unit, range_unit, value_range):
        self._name = name
        self._week_definition = week_definition
        self._base_unit = base_unit
        self._range_unit = range_unit
        self._range = value_range

    def _of_week_based_year(self, chronology, year_of_week_based_year, week_of_week_based_year, day_of_week):
        date = chronology.date(year_of_week_based_year, 1, 1)
        local_day_of_week = self._localized_day_of_week(date)
        offset = self._start_of_week_offset(1, local_day_of_week)
        year_length = date.lengthOfYear()
        new_year_week = self._compute_week(offset, year_length + self._week_definition.getMinimalDaysInFirstWeek())
        week_of_week_based_year = min(week_of_week_based_year, new_year_week - 1)
        days = -offset + (day_of_week - 1) + (week_of_week_based_year - 1) * 7
        return date.plus(days, ChronoUnit.DAYS)

    def getFrom(self, temporal):
        if self._range_unit is ChronoUnit.WEEKS:
            return self._localized_day_of_week(temporal)
        if self._range_unit is ChronoUnit.MONTHS:
            return self._localized_week_of_month(temporal)
        if self._range_unit is ChronoUnit.YEARS:
            return self._localized_week_of_year(temporal)
        if self._range_unit is _IsoUnit.WEEK_BASED_YEARS:
            return self._localized_week_of_week_based_year(temporal)
        return self._localized_week_based_year(temporal)

    def _localized_day_of_week(self, temporal):
        start = self._week_definition.getFirstDayOfWeek().getValue()
        return (temporal.get(ChronoField.DAY_OF_WEEK) - start) % 7 + 1

    def _localized_iso_day_of_week(self, iso_day_of_week):
        start = self._week_definition.getFirstDayOfWeek().getValue()
        return (iso_day_of_week - start) % 7 + 1

    def _localized_week_of_month(self, temporal):
        day_of_week = self._localized_day_of_week(temporal)
        day_of_month = temporal.get(ChronoField.DAY_OF_MONTH)
        return self._compute_week(self._start_of_week_offset(day_of_month, day_of_week), day_of_month)

    def _localized_week_of_year(self, temporal):
        day_of_week = self._localized_day_of_week(temporal)
        day_of_year = temporal.get(ChronoField.DAY_OF_YEAR)
        return self._compute_week(self._start_of_week_offset(day_of_year, day_of_week), day_of_year)

    def _localized_week_based_year(self, temporal):
        day_of_week = self._localized_day_of_week(temporal)
        year = temporal.get(ChronoField.YEAR)
        day_of_year = temporal.get(ChronoField.DAY_OF_YEAR)
        offset = self._start_of_week_offset(day_of_year, day_of_week)
        week = self._compute_week(offset, day_of_year)
        if week == 0:
            return year - 1
        year_length = temporal.range(ChronoField.DAY_OF_YEAR).getMaximum()
        new_year_week = self._compute_week(offset, year_length + self._week_definition.getMinimalDaysInFirstWeek())
        if week >= new_year_week:
            return year + 1
        return year

    def _localized_week_of_week_based_year(self, temporal):
        day_of_week = self._localized_day_of_week(temporal)
        day_of_year = temporal.get(ChronoField.DAY_OF_YEAR)
        offset = self._start_of_week_offset(day_of_year, day_of_week)
        week = self._compute_week(offset, day_of_year)
        if week == 0:
            date = Chronology._from(temporal).date(temporal)
            date = date.minus(day_of_year, ChronoUnit.DAYS)
            return self._localized_week_of_week_based_year(date)
        if week > 50:
            year_length = temporal.range(ChronoField.DAY_OF_YEAR).getMaximum()
            new_year_week = self._compute_week(offset, year_length + self._week_definition.getMinimalDaysInFirstWeek())
            if week >= new_year_week:
                week = week - new_year_week + 1
        return week

    def _start_of_week_offset(self, day, day_of_week):
        week_start = (day - day_of_week) % 7
        offset = -week_start
        if week_start + 1 > self._week_definition.getMinimalDaysInFirstWeek():
            offset = 7 - week_start
        return offset

    @staticmethod
    def _compute_week(offset, day):
        return _tdiv(7 + offset + (day - 1), 7)

    def adjustInto(self, temporal, new_value):
        value = self._range.checkValidIntValue(new_value, self)
        current = temporal.get(self)
        if value == current:
            return temporal
        if self._range_unit is ChronoUnit.FOREVER:
            day_of_week = temporal.get(self._week_definition._day_of_week)
            week = temporal.get(self._week_definition._week_of_week_based_year)
            return self._of_week_based_year(Chronology._from(temporal), _number(new_value), week, day_of_week)
        return temporal.plus(value - current, self._base_unit)

    def resolve(self, field_values, partial_temporal, resolver_style):
        value = field_values.get(self)
        new_value = _int(value)
        if self._range_unit is ChronoUnit.WEEKS:
            checked = self._range.checkValidIntValue(value, self)
            start = self._week_definition.getFirstDayOfWeek().getValue()
            iso_day_of_week = ((start - 1) + (checked - 1)) % 7 + 1
            field_values.remove(self)
            field_values.put(ChronoField.DAY_OF_WEEK, iso_day_of_week)
            return None
        if not field_values.containsKey(ChronoField.DAY_OF_WEEK):
            return None
        iso_day_of_week = ChronoField.DAY_OF_WEEK.checkValidIntValue(field_values.get(ChronoField.DAY_OF_WEEK))
        day_of_week = self._localized_iso_day_of_week(iso_day_of_week)
        chronology = Chronology._from(partial_temporal)
        if field_values.containsKey(ChronoField.YEAR):
            year = ChronoField.YEAR.checkValidIntValue(field_values.get(ChronoField.YEAR))
            if self._range_unit is ChronoUnit.MONTHS and field_values.containsKey(ChronoField.MONTH_OF_YEAR):
                month = field_values.get(ChronoField.MONTH_OF_YEAR)
                return self._resolve_week_of_month(field_values, chronology, year, month, new_value, day_of_week, resolver_style)
            if self._range_unit is ChronoUnit.YEARS:
                return self._resolve_week_of_year(field_values, chronology, year, new_value, day_of_week, resolver_style)
        elif ((self._range_unit is _IsoUnit.WEEK_BASED_YEARS or self._range_unit is ChronoUnit.FOREVER) and
              field_values.containsKey(self._week_definition._week_based_year) and
              field_values.containsKey(self._week_definition._week_of_week_based_year)):
            return self._resolve_week_based_year(field_values, chronology, day_of_week, resolver_style)
        return None

    def _resolve_week_of_month(self, field_values, chronology, year, month, week_of_month, local_day_of_week, resolver_style):
        if resolver_style is _lenient():
            date = chronology.date(year, 1, 1).plus(_sub(month, 1), ChronoUnit.MONTHS)
            weeks = _sub(week_of_month, self._localized_week_of_month(date))
            days = local_day_of_week - self._localized_day_of_week(date)
            date = date.plus(_add(_mul(weeks, 7), days), ChronoUnit.DAYS)
        else:
            month_value = ChronoField.MONTH_OF_YEAR.checkValidIntValue(month)
            date = chronology.date(year, month_value, 1)
            week = self._range.checkValidIntValue(week_of_month, self)
            weeks = week - self._localized_week_of_month(date)
            days = local_day_of_week - self._localized_day_of_week(date)
            date = date.plus(weeks * 7 + days, ChronoUnit.DAYS)
            if resolver_style is _strict() and date.getLong(ChronoField.MONTH_OF_YEAR) != month:
                raise DateTimeException('Strict mode rejected resolved date as it is in a different month')
        field_values.remove(self)
        field_values.remove(ChronoField.YEAR)
        field_values.remove(ChronoField.MONTH_OF_YEAR)
        field_values.remove(ChronoField.DAY_OF_WEEK)
        return date

    def _resolve_week_of_year(self, field_values, chronology, year, week_of_year, local_day_of_week, resolver_style):
        date = chronology.date(year, 1, 1)
        if resolver_style is _lenient():
            weeks = _sub(week_of_year, self._localized_week_of_year(date))
            days = local_day_of_week - self._localized_day_of_week(date)
            date = date.plus(_add(_mul(weeks, 7), days), ChronoUnit.DAYS)
        else:
            week = self._range.checkValidIntValue(week_of_year, self)
            weeks = week - self._localized_week_of_year(date)
            days = local_day_of_week - self._localized_day_of_week(date)
            date = date.plus(weeks * 7 + days, ChronoUnit.DAYS)
            if resolver_style is _strict() and date.getLong(ChronoField.YEAR) != year:
                raise DateTimeException('Strict mode rejected resolved date as it is in a different year')
        field_values.remove(self)
        field_values.remove(ChronoField.YEAR)
        field_values.remove(ChronoField.DAY_OF_WEEK)
        return date

    def _resolve_week_based_year(self, field_values, chronology, local_day_of_week, resolver_style):
        definition = self._week_definition
        year = definition._week_based_year.range().checkValidIntValue(field_values.get(definition._week_based_year), definition._week_based_year)
        if resolver_style is _lenient():
            date = self._of_week_based_year(chronology, year, 1, local_day_of_week)
            weeks = _sub(field_values.get(definition._week_of_week_based_year), 1)
            date = date.plus(weeks, ChronoUnit.WEEKS)
        else:
            field = definition._week_of_week_based_year
            week = field.range().checkValidIntValue(field_values.get(field), field)
            date = self._of_week_based_year(chronology, year, week, local_day_of_week)
            if resolver_style is _strict() and self._localized_week_based_year(date) != year:
                raise DateTimeException('Strict mode rejected resolved date as it is in a different week-based-year')
        field_values.remove(self)
        field_values.remove(definition._week_based_year)
        field_values.remove(definition._week_of_week_based_year)
        field_values.remove(ChronoField.DAY_OF_WEEK)
        return date

    def getDisplayName(self, locale):
        _require(locale, 'locale')
        if self._range_unit is ChronoUnit.YEARS:
            return _format_module().field_display_name('week', locale, self._name)
        return self._name

    def getBaseUnit(self):
        return self._base_unit

    def getRangeUnit(self):
        return self._range_unit

    def isDateBased(self):
        return True

    def isTimeBased(self):
        return False

    def range(self):
        return self._range

    def isSupportedBy(self, temporal):
        if temporal.isSupported(ChronoField.DAY_OF_WEEK):
            if self._range_unit is ChronoUnit.WEEKS:
                return True
            if self._range_unit is ChronoUnit.MONTHS:
                return temporal.isSupported(ChronoField.DAY_OF_MONTH)
            if self._range_unit is ChronoUnit.YEARS or self._range_unit is _IsoUnit.WEEK_BASED_YEARS:
                return temporal.isSupported(ChronoField.DAY_OF_YEAR)
            if self._range_unit is ChronoUnit.FOREVER:
                return temporal.isSupported(ChronoField.YEAR)
        return False

    def rangeRefinedBy(self, temporal):
        if self._range_unit is ChronoUnit.WEEKS:
            return self._range
        if self._range_unit is ChronoUnit.MONTHS:
            return self._range_by_week(temporal, ChronoField.DAY_OF_MONTH)
        if self._range_unit is ChronoUnit.YEARS:
            return self._range_by_week(temporal, ChronoField.DAY_OF_YEAR)
        if self._range_unit is _IsoUnit.WEEK_BASED_YEARS:
            return self._range_week_of_week_based_year(temporal)
        return ChronoField.YEAR.range()

    def _range_by_week(self, temporal, field):
        day_of_week = self._localized_day_of_week(temporal)
        offset = self._start_of_week_offset(temporal.get(field), day_of_week)
        field_range = temporal.range(field)
        return ValueRange.of(self._compute_week(offset, field_range.getMinimum()), self._compute_week(offset, field_range.getMaximum()))

    def _range_week_of_week_based_year(self, temporal):
        if not temporal.isSupported(ChronoField.DAY_OF_YEAR):
            return _WEEK_OF_YEAR_RANGE
        day_of_week = self._localized_day_of_week(temporal)
        day_of_year = temporal.get(ChronoField.DAY_OF_YEAR)
        offset = self._start_of_week_offset(day_of_year, day_of_week)
        week = self._compute_week(offset, day_of_year)
        if week == 0:
            date = Chronology._from(temporal).date(temporal)
            return self._range_week_of_week_based_year(date.minus(day_of_year + 7, ChronoUnit.DAYS))
        year_length = temporal.range(ChronoField.DAY_OF_YEAR).getMaximum()
        new_year_week = self._compute_week(offset, year_length + self._week_definition.getMinimalDaysInFirstWeek())
        if week >= new_year_week:
            date = Chronology._from(temporal).date(temporal)
            return self._range_week_of_week_based_year(date.plus(year_length - day_of_year + 1 + 7, ChronoUnit.DAYS))
        return ValueRange.of(1, new_year_week - 1)

    def toString(self):
        return self._name + '[' + self._week_definition.toString() + ']'


_week_fields_lock = threading.Lock()
_week_fields_cache = {}


@java_class('java.time.temporal.WeekFields')
class WeekFields(Serializable):
    def __init__(self, first_day_of_week, minimal_days):
        _require(first_day_of_week, 'firstDayOfWeek')
        if minimal_days < 1 or minimal_days > 7:
            raise _exc('java.lang.IllegalArgumentException', 'Minimal number of days is invalid')
        self._first_day_of_week = first_day_of_week
        self._minimal_days = minimal_days
        self._day_of_week = _ComputedDayOfField('DayOfWeek', self, ChronoUnit.DAYS, ChronoUnit.WEEKS, _DAY_OF_WEEK_RANGE)
        self._week_of_month = _ComputedDayOfField('WeekOfMonth', self, ChronoUnit.WEEKS, ChronoUnit.MONTHS, _WEEK_OF_MONTH_RANGE)
        self._week_of_year = _ComputedDayOfField('WeekOfYear', self, ChronoUnit.WEEKS, ChronoUnit.YEARS, _WEEK_OF_YEAR_RANGE)
        self._week_of_week_based_year = _ComputedDayOfField('WeekOfWeekBasedYear', self, ChronoUnit.WEEKS, _IsoUnit.WEEK_BASED_YEARS,
                                                            _WEEK_OF_WEEK_BASED_YEAR_RANGE)
        self._week_based_year = _ComputedDayOfField('WeekBasedYear', self, _IsoUnit.WEEK_BASED_YEARS, ChronoUnit.FOREVER, ChronoField.YEAR.range())

    @staticmethod
    def of(*arguments):
        if len(arguments) == 1:
            locale = _require(arguments[0], 'locale')
            from onegram.emulation import java_locale, native_icu_data
            identifier = java_locale.icu_identifier(java_locale.Locale(locale.getLanguage(), locale.getCountry()))
            first_day, minimal_days = native_icu_data.week_data(identifier)
            return WeekFields.of(DayOfWeek.SUNDAY.plus(first_day - 1), minimal_days)
        first_day_of_week, minimal_days = arguments[0], _number(arguments[1])
        key = (_require(first_day_of_week, 'firstDayOfWeek').toString(), minimal_days)
        with _week_fields_lock:
            rules = _week_fields_cache.get(key)
        if rules is None:
            rules = WeekFields(first_day_of_week, minimal_days)
            with _week_fields_lock:
                rules = _week_fields_cache.setdefault(key, rules)
        return rules

    def getFirstDayOfWeek(self):
        return self._first_day_of_week

    def getMinimalDaysInFirstWeek(self):
        return self._minimal_days

    def dayOfWeek(self):
        return self._day_of_week

    def weekOfMonth(self):
        return self._week_of_month

    def weekOfYear(self):
        return self._week_of_year

    def weekOfWeekBasedYear(self):
        return self._week_of_week_based_year

    def weekBasedYear(self):
        return self._week_based_year

    def equals(self, other):
        return other is self or (isinstance(other, WeekFields) and self.hashCode() == other.hashCode())

    def hashCode(self):
        return self._first_day_of_week.ordinal() * 7 + self._minimal_days

    def toString(self):
        return 'WeekFields[%s,%d]' % (self._first_day_of_week.toString(), self._minimal_days)


WeekFields.ISO = WeekFields(DayOfWeek.MONDAY, 4)
WeekFields.SUNDAY_START = WeekFields.of(DayOfWeek.SUNDAY, 1)
WeekFields.WEEK_BASED_YEARS = IsoFields.WEEK_BASED_YEARS
