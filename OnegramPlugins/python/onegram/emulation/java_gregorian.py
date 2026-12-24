from onegram import jcollections, jvm
from onegram.emulation import java_civil
from onegram.emulation.java_io import Serializable
from onegram.emulation.java_lang_core import Cloneable, Comparable
from onegram.emulation.java_timezone import TimeZone, ZoneInfo
from onegram.jvm import JavaObject, java_class

ERA, YEAR, MONTH, WEEK_OF_YEAR, WEEK_OF_MONTH, DATE, DAY_OF_YEAR, DAY_OF_WEEK, DAY_OF_WEEK_IN_MONTH, AM_PM, HOUR, HOUR_OF_DAY, MINUTE, SECOND, \
    MILLISECOND, ZONE_OFFSET, DST_OFFSET = range(17)
DAY_OF_MONTH = DATE
FIELD_COUNT = 17
_FIELD_NAMES = ('ERA', 'YEAR', 'MONTH', 'WEEK_OF_YEAR', 'WEEK_OF_MONTH', 'DAY_OF_MONTH', 'DAY_OF_YEAR', 'DAY_OF_WEEK', 'DAY_OF_WEEK_IN_MONTH', 'AM_PM',
                'HOUR', 'HOUR_OF_DAY', 'MINUTE', 'SECOND', 'MILLISECOND', 'ZONE_OFFSET', 'DST_OFFSET')
_UNSET = 0
_COMPUTED = 1
_MINIMUM_USER_STAMP = 2
_ALL_FIELDS = (1 << FIELD_COUNT) - 1
_ONE_SECOND = 1000
_ONE_MINUTE = 60000
_ONE_HOUR = 3600000
_ONE_DAY = 86400000
_ONE_WEEK = 7 * _ONE_DAY
_EPOCH_YEAR = 1970
_RD_EPOCH = 719163
BCE = 0
CE = 1
ALL_STYLES = 0
SHORT = 1
LONG = 2
NARROW_FORMAT = 4
STANDALONE_MASK = 0x8000
SHORT_FORMAT = 1
LONG_FORMAT = 2
NARROW_STANDALONE = NARROW_FORMAT | STANDALONE_MASK
SHORT_STANDALONE = SHORT | STANDALONE_MASK
LONG_STANDALONE = LONG | STANDALONE_MASK
_MIN_VALUES = (BCE, 1, 0, 1, 0, 1, 1, 1, 1, 0, 0, 0, 0, 0, 0, -13 * _ONE_HOUR, 0)
_LEAST_MAX_VALUES = (CE, 292269054, 11, 52, 4, 28, 365, 7, 4, 1, 11, 23, 59, 59, 999, 14 * _ONE_HOUR, 20 * _ONE_MINUTE)
_MAX_VALUES = (CE, 292278994, 11, 53, 6, 31, 366, 7, 6, 1, 11, 23, 59, 59, 999, 14 * _ONE_HOUR, 2 * _ONE_HOUR)
_MONTH_LENGTH = (31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31)
_LEAP_MONTH_LENGTH = (31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31)
_LONG_MAX = (1 << 63) - 1
_LONG_MIN = -(1 << 63)


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _mask(field):
    return 1 << field


def _floor_div(value, divisor):
    return value // divisor


def _java_div(value, divisor):
    quotient = abs(value) // abs(divisor)
    return quotient if (value >= 0) == (divisor > 0) else -quotient


def _java_mod(value, divisor):
    return value - _java_div(value, divisor) * divisor


def _int32(value):
    return jcollections._int32(value)


def _on_or_before(fixed, day_of_week):
    return fixed - ((java_civil.day_of_week(fixed) - day_of_week) % 7)


class _System(object):
    def __init__(self, julian):
        self.julian = julian

    def fixed(self, year, month, day):
        year += _floor_div(month - 1, 12)
        month = (month - 1) % 12 + 1
        if self.julian:
            return java_civil.julian_days(year, month, 1) + day - 1
        return java_civil.gregorian_days(year, month, 1) + day - 1

    def date(self, fixed):
        return java_civil.julian_date(fixed) if self.julian else java_civil.gregorian_date(fixed)

    def leap(self, year):
        return java_civil.is_julian_leap(year) if self.julian else java_civil.is_gregorian_leap(year)

    def month_length(self, year, month):
        return (_LEAP_MONTH_LENGTH if self.leap(year) else _MONTH_LENGTH)[month - 1]

    def year_length(self, year):
        return 366 if self.leap(year) else 365

    def year_of(self, fixed):
        return self.date(fixed)[0]


_GREGORIAN = _System(False)
_JULIAN = _System(True)


class _Date(object):
    __slots__ = ('system', 'year', 'month', 'day', 'fixed')

    def __init__(self, system, fixed):
        self.system = system
        self.fixed = fixed
        self.year, self.month, self.day = system.date(fixed)

    def day_of_week(self):
        return java_civil.day_of_week(self.fixed)

    def era_year(self):
        return (1 - self.year, BCE) if self.year <= 0 else (self.year, CE)


@java_class('java.util.Calendar')
class Calendar(Serializable, Cloneable, Comparable):
    ERA = ERA
    YEAR = YEAR
    MONTH = MONTH
    WEEK_OF_YEAR = WEEK_OF_YEAR
    WEEK_OF_MONTH = WEEK_OF_MONTH
    DATE = DATE
    DAY_OF_MONTH = DAY_OF_MONTH
    DAY_OF_YEAR = DAY_OF_YEAR
    DAY_OF_WEEK = DAY_OF_WEEK
    DAY_OF_WEEK_IN_MONTH = DAY_OF_WEEK_IN_MONTH
    AM_PM = AM_PM
    HOUR = HOUR
    HOUR_OF_DAY = HOUR_OF_DAY
    MINUTE = MINUTE
    SECOND = SECOND
    MILLISECOND = MILLISECOND
    ZONE_OFFSET = ZONE_OFFSET
    DST_OFFSET = DST_OFFSET
    FIELD_COUNT = FIELD_COUNT
    SUNDAY, MONDAY, TUESDAY, WEDNESDAY, THURSDAY, FRIDAY, SATURDAY = range(1, 8)
    JANUARY, FEBRUARY, MARCH, APRIL, MAY, JUNE, JULY, AUGUST, SEPTEMBER, OCTOBER, NOVEMBER, DECEMBER, UNDECIMBER = range(13)
    AM = 0
    PM = 1
    ALL_STYLES = ALL_STYLES
    SHORT = SHORT
    LONG = LONG
    NARROW_FORMAT = NARROW_FORMAT
    NARROW_STANDALONE = NARROW_STANDALONE
    SHORT_FORMAT = SHORT_FORMAT
    LONG_FORMAT = LONG_FORMAT
    SHORT_STANDALONE = SHORT_STANDALONE
    LONG_STANDALONE = LONG_STANDALONE

    def __init__(self, *arguments):
        from onegram.emulation.java_locale import Locale
        if arguments:
            self._setup(arguments[0], arguments[1])
        else:
            self._setup(TimeZone.getDefault(), Locale.getDefault(Locale.Category.FORMAT))
            self._shared_zone = True

    def _setup(self, zone, locale):
        self.fields = [0] * FIELD_COUNT
        self.stamp = [_UNSET] * FIELD_COUNT
        self.time = 0
        self.isTimeSet = False
        self.areFieldsSet = False
        self.areAllFieldsSet = False
        self._lenient = True
        self._zone = zone
        self._shared_zone = False
        self._next_stamp = _MINIMUM_USER_STAMP
        self._set_week_count_data(locale)

    def _set_week_count_data(self, locale):
        from onegram.emulation import java_locale, native_icu_data
        try:
            first, minimal = native_icu_data.week_data(java_locale.icu_identifier(locale))
        except OSError:
            first, minimal = Calendar.SUNDAY, 1
        self._first_day_of_week = first
        self._minimal_days = minimal

    @staticmethod
    def getInstance(*arguments):
        from onegram.emulation.java_locale import Locale
        zone = None
        locale = None
        for argument in arguments:
            if isinstance(argument, TimeZone):
                zone = argument
            elif isinstance(argument, Locale):
                locale = argument
        return GregorianCalendar(zone if zone is not None else TimeZone.getDefault(), locale if locale is not None else Locale.getDefault(Locale.Category.FORMAT))

    @staticmethod
    def getAvailableLocales():
        from onegram.emulation.java_locale import Locale
        return Locale.getAvailableLocales()

    @staticmethod
    def getAvailableCalendarTypes():
        return jcollections.UnmodifiableSet(jcollections.HashSet(['gregory']))

    def getCalendarType(self):
        return type(self).__javaclass__.getName()

    def internalGet(self, field):
        return self.fields[field]

    def internalSet(self, field, value):
        self.fields[field] = value

    def get(self, field):
        self.complete()
        return self.internalGet(field)

    def set(self, *arguments):
        if len(arguments) == 2:
            field, value = int(arguments[0]), int(arguments[1])
            if self.areFieldsSet and not self.areAllFieldsSet:
                self.computeFields()
            self.internalSet(field, value)
            self.isTimeSet = False
            self.areFieldsSet = False
            self.stamp[field] = self._next_stamp
            self._next_stamp += 1
            if self._next_stamp == 0x7fffffff:
                self._adjust_stamp()
            return
        names = (YEAR, MONTH, DATE, HOUR_OF_DAY, MINUTE, SECOND)
        for field, value in zip(names, arguments):
            self.set(field, value)

    def _adjust_stamp(self):
        maximum = _MINIMUM_USER_STAMP
        new_stamp = _MINIMUM_USER_STAMP
        while True:
            minimum = 0x7fffffff
            for value in self.stamp:
                if new_stamp <= value < minimum:
                    minimum = value
                if value > maximum:
                    maximum = value
            if maximum != minimum and minimum == 0x7fffffff:
                break
            for index in range(FIELD_COUNT):
                if self.stamp[index] == minimum:
                    self.stamp[index] = new_stamp
            new_stamp += 1
            if minimum == maximum:
                break
        self._next_stamp = new_stamp

    def clear(self, *field):
        if field:
            index = int(field[0])
            self.fields[index] = 0
            self.stamp[index] = _UNSET
        else:
            self.fields = [0] * FIELD_COUNT
            self.stamp = [_UNSET] * FIELD_COUNT
        self.areFieldsSet = self.areAllFieldsSet = False
        self.isTimeSet = False

    def isSet(self, field):
        return self.stamp[field] != _UNSET

    def isExternallySet(self, field):
        return self.stamp[field] >= _MINIMUM_USER_STAMP

    def complete(self):
        if not self.isTimeSet:
            self.updateTime()
        if not self.areFieldsSet or not self.areAllFieldsSet:
            self.computeFields()
            self.areAllFieldsSet = self.areFieldsSet = True

    def updateTime(self):
        self.computeTime()
        self.isTimeSet = True

    def getTime(self):
        from onegram.emulation.java_util import Date
        return Date(self.getTimeInMillis())

    def setTime(self, date):
        self.setTimeInMillis(date.getTime())

    def getTimeInMillis(self):
        if not self.isTimeSet:
            self.updateTime()
        return self.time

    def setTimeInMillis(self, millis):
        millis = int(millis)
        if self.time == millis and self.isTimeSet and self.areFieldsSet and self.areAllFieldsSet:
            return
        self.time = millis
        self.isTimeSet = True
        self.areFieldsSet = False
        self.computeFields()
        self.areAllFieldsSet = self.areFieldsSet = True

    def toInstant(self):
        return jvm.require_class('java.time.Instant')._python_class.ofEpochMilli(self.getTimeInMillis())

    def setTimeZone(self, zone):
        self._zone = zone
        self._shared_zone = False
        self.areAllFieldsSet = self.areFieldsSet = False

    def getTimeZone(self):
        if self._shared_zone:
            self._zone = self._zone.clone()
            self._shared_zone = False
        return self._zone

    def getZone(self):
        return self._zone

    def setLenient(self, lenient):
        self._lenient = bool(lenient)

    def isLenient(self):
        return self._lenient

    def setFirstDayOfWeek(self, value):
        if self._first_day_of_week == int(value):
            return
        self._first_day_of_week = int(value)
        self._invalidate_week_fields()

    def getFirstDayOfWeek(self):
        return self._first_day_of_week

    def setMinimalDaysInFirstWeek(self, value):
        if self._minimal_days == int(value):
            return
        self._minimal_days = int(value)
        self._invalidate_week_fields()

    def getMinimalDaysInFirstWeek(self):
        return self._minimal_days

    def _invalidate_week_fields(self):
        if self.stamp[WEEK_OF_MONTH] != _COMPUTED and self.stamp[WEEK_OF_YEAR] != _COMPUTED:
            return
        copy = self.clone()
        copy.setLenient(True)
        copy.clear(WEEK_OF_MONTH)
        copy.clear(WEEK_OF_YEAR)
        if self.stamp[WEEK_OF_MONTH] == _COMPUTED:
            self.fields[WEEK_OF_MONTH] = copy.get(WEEK_OF_MONTH)
        if self.stamp[WEEK_OF_YEAR] == _COMPUTED:
            self.fields[WEEK_OF_YEAR] = copy.get(WEEK_OF_YEAR)

    def isWeekDateSupported(self):
        return False

    def getWeekYear(self):
        raise _exc('java.lang.UnsupportedOperationException')

    def setWeekDate(self, week_year, week_of_year, day_of_week):
        raise _exc('java.lang.UnsupportedOperationException')

    def getWeeksInWeekYear(self):
        raise _exc('java.lang.UnsupportedOperationException')

    def _set_state_fields(self):
        mask = 0
        for field in range(FIELD_COUNT):
            if self.stamp[field] != _UNSET:
                mask |= 1 << field
        return mask

    def _set_fields_computed(self, mask):
        if mask == _ALL_FIELDS:
            self.stamp = [_COMPUTED] * FIELD_COUNT
            self.areFieldsSet = True
            self.areAllFieldsSet = True
            return
        for field in range(FIELD_COUNT):
            if mask & 1:
                self.stamp[field] = _COMPUTED
            elif self.areAllFieldsSet and self.stamp[field] == _UNSET:
                self.areAllFieldsSet = False
            mask >>= 1

    def _set_fields_normalized(self, mask):
        if mask != _ALL_FIELDS:
            for field in range(FIELD_COUNT):
                if not (mask & 1):
                    self.stamp[field] = _UNSET
                    self.fields[field] = 0
                mask >>= 1
        self.areFieldsSet = True
        self.areAllFieldsSet = False

    def _is_partially_normalized(self):
        return self.areFieldsSet and not self.areAllFieldsSet

    def _is_fully_normalized(self):
        return self.areFieldsSet and self.areAllFieldsSet

    def _set_unnormalized(self):
        self.areFieldsSet = self.areAllFieldsSet = False

    def _select_fields(self):
        stamp = self.stamp
        mask = _mask(YEAR)
        if stamp[ERA] != _UNSET:
            mask |= _mask(ERA)
        day_of_week = stamp[DAY_OF_WEEK]
        month = stamp[MONTH]
        day_of_month = stamp[DAY_OF_MONTH]
        week_of_month = _aggregate(stamp[WEEK_OF_MONTH], day_of_week)
        day_in_month = _aggregate(stamp[DAY_OF_WEEK_IN_MONTH], day_of_week)
        day_of_year = stamp[DAY_OF_YEAR]
        week_of_year = _aggregate(stamp[WEEK_OF_YEAR], day_of_week)
        best = max(day_of_month, week_of_month, day_in_month, day_of_year, week_of_year)
        if best == _UNSET:
            week_of_month = stamp[WEEK_OF_MONTH]
            day_in_month = max(stamp[DAY_OF_WEEK_IN_MONTH], day_of_week)
            week_of_year = stamp[WEEK_OF_YEAR]
            best = max(week_of_month, day_in_month, week_of_year)
            if best == _UNSET:
                best = day_of_month = month
        if best == day_of_month or (best == week_of_month and stamp[WEEK_OF_MONTH] >= stamp[WEEK_OF_YEAR]) or \
                (best == day_in_month and stamp[DAY_OF_WEEK_IN_MONTH] >= stamp[WEEK_OF_YEAR]):
            mask |= _mask(MONTH)
            if best == day_of_month:
                mask |= _mask(DAY_OF_MONTH)
            else:
                if day_of_week != _UNSET:
                    mask |= _mask(DAY_OF_WEEK)
                if week_of_month == day_in_month:
                    mask |= _mask(WEEK_OF_MONTH) if stamp[WEEK_OF_MONTH] >= stamp[DAY_OF_WEEK_IN_MONTH] else _mask(DAY_OF_WEEK_IN_MONTH)
                elif best == week_of_month:
                    mask |= _mask(WEEK_OF_MONTH)
                elif stamp[DAY_OF_WEEK_IN_MONTH] != _UNSET:
                    mask |= _mask(DAY_OF_WEEK_IN_MONTH)
        elif best == day_of_year:
            mask |= _mask(DAY_OF_YEAR)
        else:
            if day_of_week != _UNSET:
                mask |= _mask(DAY_OF_WEEK)
            mask |= _mask(WEEK_OF_YEAR)
        hour_of_day = stamp[HOUR_OF_DAY]
        hour = _aggregate(stamp[HOUR], stamp[AM_PM])
        best = hour if hour > hour_of_day else hour_of_day
        if best == _UNSET:
            best = max(stamp[HOUR], stamp[AM_PM])
        if best != _UNSET:
            if best == hour_of_day:
                mask |= _mask(HOUR_OF_DAY)
            else:
                mask |= _mask(HOUR)
                if stamp[AM_PM] != _UNSET:
                    mask |= _mask(AM_PM)
        for field in (MINUTE, SECOND, MILLISECOND):
            if stamp[field] != _UNSET:
                mask |= _mask(field)
        if stamp[ZONE_OFFSET] >= _MINIMUM_USER_STAMP:
            mask |= _mask(ZONE_OFFSET)
        if stamp[DST_OFFSET] >= _MINIMUM_USER_STAMP:
            mask |= _mask(DST_OFFSET)
        return mask

    def add(self, field, amount):
        raise _exc('java.lang.AbstractMethodError', 'java.util.Calendar.add')

    def roll(self, field, amount):
        if isinstance(amount, bool):
            amount = 1 if amount else -1
        self._roll(int(field), int(amount))

    def getMinimum(self, field):
        raise _exc('java.lang.AbstractMethodError', 'java.util.Calendar.getMinimum')

    def getActualMinimum(self, field):
        field_value = self.getGreatestMinimum(field)
        end = self.getMinimum(field)
        if field_value == end:
            return field_value
        work = self.clone()
        work.setLenient(True)
        result = field_value
        while True:
            work.set(field, field_value)
            if work.get(field) != field_value:
                break
            result = field_value
            field_value -= 1
            if field_value < end:
                break
        return result

    def getActualMaximum(self, field):
        field_value = self.getLeastMaximum(field)
        end = self.getMaximum(field)
        if field_value == end:
            return field_value
        work = self.clone()
        work.setLenient(True)
        if field in (WEEK_OF_YEAR, WEEK_OF_MONTH):
            work.set(DAY_OF_WEEK, self._first_day_of_week)
        result = field_value
        while True:
            work.set(field, field_value)
            if work.get(field) != field_value:
                break
            result = field_value
            field_value += 1
            if field_value > end:
                break
        return result

    def getDisplayName(self, field, style, locale):
        field = int(field)
        style = int(style)
        if style == ALL_STYLES:
            style = SHORT
        if not _check_display(field, style, SHORT, NARROW_FORMAT, locale):
            return None
        names = _field_names(field, style, locale)
        if names is not None:
            value = self.get(field)
            if value < len(names):
                return names[value]
        return None

    def getDisplayNames(self, field, style, locale):
        field = int(field)
        style = int(style)
        if not _check_display(field, style, ALL_STYLES, NARROW_FORMAT, locale):
            return None
        if style == ALL_STYLES:
            short_names = _display_names(field, SHORT, locale)
            if field in (ERA, AM_PM):
                return short_names
            long_names = _display_names(field, LONG, locale)
            if short_names is None:
                return long_names
            if long_names is not None:
                short_names.putAll(long_names)
            return short_names
        return _display_names(field, style, locale)

    def compareTo(self, other):
        return _compare(_millis_of(self), _millis_of(other))

    def before(self, other):
        return isinstance(other, Calendar) and self.compareTo(other) < 0

    def after(self, other):
        return isinstance(other, Calendar) and self.compareTo(other) > 0

    def equals(self, other):
        if self is other:
            return True
        if not isinstance(other, Calendar):
            return False
        return (_millis_of(self) == _millis_of(other) and self._lenient == other._lenient and self._first_day_of_week == other._first_day_of_week
                and self._minimal_days == other._minimal_days and self._zone.equals(other._zone))

    def hashCode(self):
        others = (1 if self._lenient else 0) | (self._first_day_of_week << 1) | (self._minimal_days << 4) | (self._zone.hashCode() << 7)
        moment = _millis_of(self) & 0xffffffffffffffff
        return _int32(_int32(moment) ^ _int32(moment >> 32) ^ others)

    def clone(self):
        copy = type(self).__new__(type(self))
        copy.__dict__.update(self.__dict__)
        copy.fields = list(self.fields)
        copy.stamp = list(self.stamp)
        copy._zone = self._zone.clone()
        return copy

    def toString(self):
        parts = ['%s[time=%s' % (type(self).__javaclass__.getName(), str(self.time) if self.isTimeSet else '?'),
                 'areFieldsSet=' + _bool(self.areFieldsSet), 'areAllFieldsSet=' + _bool(self.areAllFieldsSet), 'lenient=' + _bool(self._lenient),
                 'zone=' + jcollections.jstr(self._zone), 'firstDayOfWeek=%d' % self._first_day_of_week, 'minimalDaysInFirstWeek=%d' % self._minimal_days]
        for field in range(FIELD_COUNT):
            parts.append('%s=%s' % (_FIELD_NAMES[field], str(self.fields[field]) if self.isSet(field) else '?'))
        return ','.join(parts) + ']'


def _bool(value):
    return 'true' if value else 'false'


def _compare(left, right):
    return -1 if left < right else (0 if left == right else 1)


def _millis_of(calendar):
    if calendar.isTimeSet:
        return calendar.time
    copy = calendar.clone()
    copy.setLenient(True)
    return copy.getTimeInMillis()


def _now():
    import time
    return int(time.time() * 1000)


def _aggregate(first, second):
    if first == _UNSET or second == _UNSET:
        return _UNSET
    return first if first > second else second


def _check_display(field, style, minimum, maximum, locale):
    base = style & ~STANDALONE_MASK
    if field < 0 or field >= FIELD_COUNT or base < minimum or base > maximum or base == 3:
        raise _exc('java.lang.IllegalArgumentException')
    if locale is None:
        raise _exc('java.lang.NullPointerException')
    return field in (ERA, MONTH, DAY_OF_WEEK, AM_PM)


def _field_names(field, style, locale):
    from onegram.emulation.java_text_symbols import cached_date_symbols
    symbols = cached_date_symbols(locale)
    base = style & ~STANDALONE_MASK
    standalone = bool(style & STANDALONE_MASK)
    if field == ERA:
        return symbols.eras
    if field == AM_PM:
        return symbols.ampms
    if field == MONTH:
        if base == LONG:
            return symbols.standAloneMonths if standalone else symbols.months
        if base == SHORT:
            return symbols.shortStandAloneMonths if standalone else symbols.shortMonths
        return symbols.tinyStandAloneMonths if standalone else symbols.tinyMonths
    if field == DAY_OF_WEEK:
        if base == LONG:
            return symbols.standAloneWeekdays if standalone else symbols.weekdays
        if base == SHORT:
            return symbols.shortStandAloneWeekdays if standalone else symbols.shortWeekdays
        return symbols.tinyStandAloneWeekdays if standalone else symbols.tinyWeekdays
    return None


def _display_names(field, style, locale):
    names = _field_names(field, style, locale)
    if names is None:
        return None
    result = jcollections.HashMap()
    for index, name in enumerate(names):
        if name:
            result.put(name, index)
    return result


_DEFAULT_CUTOVER = java_civil.GREGORIAN_CUTOVER


@java_class('java.util.GregorianCalendar')
class GregorianCalendar(Calendar):
    BC = BCE
    AD = CE

    def __init__(self, *arguments):
        from onegram.emulation.java_locale import Locale
        if arguments and isinstance(arguments[0], (int, float)) and not isinstance(arguments[0], bool):
            Calendar.__init__(self)
            self._initialize()
            year, month, day, hour, minute, second, millis = ([int(value) for value in arguments] + [0] * 7)[:7]
            self.set(YEAR, year)
            self.set(MONTH, month)
            self.set(DAY_OF_MONTH, day)
            if 12 <= hour <= 23:
                self.internalSet(AM_PM, Calendar.PM)
                self.internalSet(HOUR, hour - 12)
            else:
                self.internalSet(HOUR, hour)
            self._set_fields_computed(_mask(HOUR) | _mask(AM_PM))
            self.set(HOUR_OF_DAY, hour)
            self.set(MINUTE, minute)
            self.set(SECOND, second)
            self.internalSet(MILLISECOND, millis)
            return
        if not arguments:
            Calendar.__init__(self)
        elif len(arguments) == 1 and isinstance(arguments[0], Locale):
            Calendar.__init__(self, TimeZone.getDefault(), arguments[0])
            self._shared_zone = True
        elif len(arguments) == 1:
            Calendar.__init__(self, arguments[0], Locale.getDefault(Locale.Category.FORMAT))
        else:
            Calendar.__init__(self, arguments[0], arguments[1])
        self._initialize()
        self.setTimeInMillis(_now())

    def _initialize(self):
        self._original = None
        self._calsys = None
        self._cdate = None
        self._set_cutover(_DEFAULT_CUTOVER)

    def _set_cutover(self, cutover):
        self._cutover = cutover
        self._cutover_date = _floor_div(cutover, _ONE_DAY)
        if cutover == _LONG_MAX:
            self._cutover_date += 1
        self._cutover_year = java_civil.gregorian_date(self._cutover_date)[0]
        self._cutover_year_julian = java_civil.julian_date(self._cutover_date - 1)[0]
        if self.time < self._cutover:
            self._set_unnormalized()

    def setGregorianChange(self, date):
        moment = date.getTime()
        if moment == self._cutover:
            return
        self.complete()
        self._set_cutover(moment)

    def getGregorianChange(self):
        from onegram.emulation.java_util import Date
        return Date(self._cutover)

    def isLeapYear(self, year):
        year = int(year)
        if year & 3:
            return False
        if year > self._cutover_year:
            return year % 100 != 0 or year % 400 == 0
        if year < self._cutover_year_julian:
            return True
        if self._cutover_year == self._cutover_year_julian:
            gregorian = java_civil.gregorian_date(self._cutover_date)[1] < 3
        else:
            gregorian = year == self._cutover_year
        return (year % 100 != 0 or year % 400 == 0) if gregorian else True

    def getCalendarType(self):
        return 'gregory'

    def isWeekDateSupported(self):
        return True

    def equals(self, other):
        return isinstance(other, GregorianCalendar) and Calendar.equals(self, other) and self._cutover == other._cutover

    def hashCode(self):
        return _int32(Calendar.hashCode(self) ^ _int32(self._cutover_date + _RD_EPOCH))

    def getMinimum(self, field):
        return _MIN_VALUES[field]

    def getMaximum(self, field):
        if field in (MONTH, DAY_OF_MONTH, DAY_OF_YEAR, WEEK_OF_YEAR, WEEK_OF_MONTH, DAY_OF_WEEK_IN_MONTH, YEAR):
            if self._cutover_year > 200:
                return _MAX_VALUES[field]
            copy = self.clone()
            copy.setLenient(True)
            copy.setTimeInMillis(self._cutover)
            first = copy.getActualMaximum(field)
            copy.setTimeInMillis(self._cutover - 1)
            second = copy.getActualMaximum(field)
            return max(_MAX_VALUES[field], first, second)
        return _MAX_VALUES[field]

    def getGreatestMinimum(self, field):
        if field == DAY_OF_MONTH:
            date = _Date(_GREGORIAN, self._cutover_date)
            month1 = self._fixed_month1(date, self._cutover_date)
            return max(_MIN_VALUES[field], self._calendar_date(month1).day)
        return _MIN_VALUES[field]

    def getLeastMaximum(self, field):
        if field in (MONTH, DAY_OF_MONTH, DAY_OF_YEAR, WEEK_OF_YEAR, WEEK_OF_MONTH, DAY_OF_WEEK_IN_MONTH, YEAR):
            copy = self.clone()
            copy.setLenient(True)
            copy.setTimeInMillis(self._cutover)
            first = copy.getActualMaximum(field)
            copy.setTimeInMillis(self._cutover - 1)
            second = copy.getActualMaximum(field)
            return min(_LEAST_MAX_VALUES[field], first, second)
        return _LEAST_MAX_VALUES[field]

    def _era(self):
        return self.fields[ERA] if self.isSet(ERA) else CE

    def _calendar_date(self, fixed):
        return _Date(_GREGORIAN if fixed >= self._cutover_date else _JULIAN, fixed)

    def _cutover_system(self):
        return _GREGORIAN if self._cutover_year_julian < self._cutover_year else _JULIAN

    def _is_cutover_year(self, normalized):
        year = self._cutover_year if self._calsys is _GREGORIAN else self._cutover_year_julian
        return year == normalized

    def _last_julian_date(self):
        return _Date(_JULIAN, self._cutover_date - 1)

    def _fixed_jan1(self, date, fixed):
        if self._cutover_year != self._cutover_year_julian and fixed >= self._cutover_date:
            return self._cutover_date
        return _JULIAN.fixed(date.year, 1, 1)

    def _fixed_month1(self, date, fixed):
        cutover = _Date(_GREGORIAN, self._cutover_date)
        if cutover.month == 1 and cutover.day == 1:
            return fixed - date.day + 1
        if date.month == cutover.month:
            last = self._last_julian_date()
            if self._cutover_year == self._cutover_year_julian and cutover.month == last.month:
                return _JULIAN.fixed(date.year, date.month, 1)
            return self._cutover_date
        return fixed - date.day + 1

    def _month_length(self, month, year=None):
        if year is None:
            year = self.fields[YEAR]
            if self._era() == BCE:
                year = 1 - year
        return (_LEAP_MONTH_LENGTH if self.isLeapYear(year) else _MONTH_LENGTH)[month]

    def _actual_month_length(self):
        date = self._cdate
        year = date.year
        if year != self._cutover_year and year != self._cutover_year_julian:
            return self._calsys.month_length(date.year, date.month)
        fixed = date.fixed
        month1 = self._fixed_month1(date, fixed)
        following = month1 + self._calsys.month_length(date.year, date.month)
        if following < self._cutover_date:
            return following - month1
        next_date = _Date(_GREGORIAN, following)
        following = self._fixed_month1(next_date, following)
        return following - month1

    def _fixed_for(self, system, year, mask):
        month = 0
        if mask & _mask(MONTH):
            month = self.fields[MONTH]
            if month > 11:
                year += month // 12
                month %= 12
            elif month < 0:
                year += _floor_div(month, 12)
                month = month % 12
        fixed = system.fixed(year, month + 1, 1)
        if mask & _mask(MONTH):
            if mask & _mask(DAY_OF_MONTH):
                if self.isSet(DAY_OF_MONTH):
                    fixed += self.fields[DAY_OF_MONTH] - 1
            elif mask & _mask(WEEK_OF_MONTH):
                first = _on_or_before(fixed + 6, self._first_day_of_week)
                if first - fixed >= self._minimal_days:
                    first -= 7
                if mask & _mask(DAY_OF_WEEK):
                    first = _on_or_before(first + 6, self.fields[DAY_OF_WEEK])
                fixed = first + 7 * (self.fields[WEEK_OF_MONTH] - 1)
            else:
                day_of_week = self.fields[DAY_OF_WEEK] if mask & _mask(DAY_OF_WEEK) else self._first_day_of_week
                in_month = self.fields[DAY_OF_WEEK_IN_MONTH] if mask & _mask(DAY_OF_WEEK_IN_MONTH) else 1
                if in_month >= 0:
                    fixed = _on_or_before(fixed + 7 * in_month - 1, day_of_week)
                else:
                    last = self._month_length(month, year) + 7 * (in_month + 1)
                    fixed = _on_or_before(fixed + last - 1, day_of_week)
        else:
            if year == self._cutover_year and system is _GREGORIAN and fixed < self._cutover_date and self._cutover_year != self._cutover_year_julian:
                fixed = self._cutover_date
            if mask & _mask(DAY_OF_YEAR):
                fixed += self.fields[DAY_OF_YEAR] - 1
            else:
                first = _on_or_before(fixed + 6, self._first_day_of_week)
                if first - fixed >= self._minimal_days:
                    first -= 7
                if mask & _mask(DAY_OF_WEEK):
                    day_of_week = self.fields[DAY_OF_WEEK]
                    if day_of_week != self._first_day_of_week:
                        first = _on_or_before(first + 6, day_of_week)
                fixed = first + 7 * (self.fields[WEEK_OF_YEAR] - 1)
        return fixed

    def computeTime(self):
        if not self._lenient:
            if self._original is None:
                self._original = [0] * FIELD_COUNT
            for field in range(FIELD_COUNT):
                value = self.fields[field]
                if self.isExternallySet(field) and (value < self.getMinimum(field) or value > self.getMaximum(field)):
                    raise _exc('java.lang.IllegalArgumentException', _FIELD_NAMES[field])
                self._original[field] = value
        mask = self._select_fields()
        year = self.fields[YEAR] if self.isSet(YEAR) else _EPOCH_YEAR
        era = self._era()
        if era == BCE:
            year = 1 - year
        elif era != CE:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid era')
        if year <= 0 and not self.isSet(ERA):
            mask |= _mask(ERA)
            self._set_fields_computed(_mask(ERA))
        if mask & _mask(HOUR_OF_DAY):
            time_of_day = self.fields[HOUR_OF_DAY]
        else:
            time_of_day = self.fields[HOUR]
            if mask & _mask(AM_PM):
                time_of_day += 12 * self.fields[AM_PM]
        time_of_day = ((time_of_day * 60 + self.fields[MINUTE]) * 60 + self.fields[SECOND]) * 1000 + self.fields[MILLISECOND]
        fixed = _java_div(time_of_day, _ONE_DAY)
        time_of_day = _java_mod(time_of_day, _ONE_DAY)
        while time_of_day < 0:
            time_of_day += _ONE_DAY
            fixed -= 1
        if year > self._cutover_year and year > self._cutover_year_julian:
            gregorian = fixed + self._fixed_for(_GREGORIAN, year, mask)
            if gregorian >= self._cutover_date:
                fixed = gregorian
                julian = None
            else:
                julian = fixed + self._fixed_for(_JULIAN, year, mask)
        elif year < self._cutover_year and year < self._cutover_year_julian:
            julian = fixed + self._fixed_for(_JULIAN, year, mask)
            if julian < self._cutover_date:
                fixed = julian
                gregorian = None
            else:
                gregorian = julian
        else:
            julian = fixed + self._fixed_for(_JULIAN, year, mask)
            gregorian = fixed + self._fixed_for(_GREGORIAN, year, mask)
        if not (gregorian is None and julian is not None and julian == fixed) and not (julian is None and gregorian == fixed):
            fixed = self._choose_fixed(year, mask, gregorian, julian)
        millis = fixed * _ONE_DAY + time_of_day
        zone_mask = mask & (_mask(ZONE_OFFSET) | _mask(DST_OFFSET))
        millis = self._adjust_for_zone(zone_mask, millis, self._zone)
        self.time = millis
        result = self._compute_fields(mask | self._set_state_fields(), zone_mask)
        if not self._lenient:
            for field in range(FIELD_COUNT):
                if not self.isExternallySet(field):
                    continue
                if self._original[field] != self.fields[field]:
                    message = '%d -> %d' % (self._original[field], self.fields[field])
                    self.fields[:] = self._original
                    raise _exc('java.lang.IllegalArgumentException', _FIELD_NAMES[field] + ': ' + message)
        self._set_fields_normalized(result)

    def _choose_fixed(self, year, mask, gregorian, julian):
        if mask & (_mask(DAY_OF_YEAR) | _mask(WEEK_OF_YEAR)):
            if self._cutover_year == self._cutover_year_julian:
                return julian
            if year == self._cutover_year:
                return gregorian
        if gregorian >= self._cutover_date:
            if julian >= self._cutover_date:
                return gregorian
            return gregorian if self._calsys is _GREGORIAN or self._calsys is None else julian
        if julian < self._cutover_date:
            return julian
        if not self._lenient:
            raise _exc('java.lang.IllegalArgumentException', "the specified date doesn't exist")
        return julian

    def _adjust_for_zone(self, zone_mask, millis, zone):
        full = _mask(ZONE_OFFSET) | _mask(DST_OFFSET)
        zone_offset = 0
        dst_offset = 0
        if zone_mask != full:
            gmt = self.fields[ZONE_OFFSET] if zone_mask & _mask(ZONE_OFFSET) else zone.getRawOffset()
            standard = millis - gmt
            offsets = [0, 0]
            if isinstance(zone, ZoneInfo):
                zone.getOffsetsByUtcTime(standard, offsets)
            else:
                zone.offsets_at(standard, offsets)
            zone_offset, dst_offset = offsets
            if dst_offset != 0:
                from onegram.emulation.java_util import Date
                if not zone.inDaylightTime(Date(standard - dst_offset)):
                    dst_offset = 0
        if zone_mask:
            if zone_mask & _mask(ZONE_OFFSET):
                zone_offset = self.fields[ZONE_OFFSET]
            if zone_mask & _mask(DST_OFFSET):
                dst_offset = self.fields[DST_OFFSET]
        return millis - (zone_offset + dst_offset)

    def computeFields(self):
        if self._is_partially_normalized():
            mask = self._set_state_fields()
            wanted = ~mask & _ALL_FIELDS
            if wanted or self._calsys is None:
                mask |= self._compute_fields(wanted, mask & (_mask(ZONE_OFFSET) | _mask(DST_OFFSET)))
        else:
            mask = _ALL_FIELDS
            self._compute_fields(mask, 0)
        self._set_fields_computed(mask)

    def _compute_fields(self, mask, zone_mask):
        full = _mask(ZONE_OFFSET) | _mask(DST_OFFSET)
        offsets = [0, 0]
        zone_offset = 0
        if zone_mask != full:
            zone_offset, dst = _field_offsets(self._zone, self.time)
            offsets = [zone_offset, dst]
            zone_offset += dst
        if zone_mask:
            if zone_mask & _mask(ZONE_OFFSET):
                offsets[0] = self.fields[ZONE_OFFSET]
            if zone_mask & _mask(DST_OFFSET):
                offsets[1] = self.fields[DST_OFFSET]
            zone_offset = offsets[0] + offsets[1]
        fixed = _java_div(zone_offset, _ONE_DAY) + _java_div(self.time, _ONE_DAY)
        time_of_day = _java_mod(zone_offset, _ONE_DAY) + _java_mod(self.time, _ONE_DAY)
        if time_of_day >= _ONE_DAY:
            time_of_day -= _ONE_DAY
            fixed += 1
        else:
            while time_of_day < 0:
                time_of_day += _ONE_DAY
                fixed -= 1
        if fixed >= self._cutover_date:
            date = _Date(_GREGORIAN, fixed)
            self._calsys = _GREGORIAN
        else:
            date = _Date(_JULIAN, fixed)
            self._calsys = _JULIAN
        self._cdate = date
        year, era = date.era_year()
        self.fields[ERA] = era
        self.fields[YEAR] = year
        result = mask | _mask(ERA) | _mask(YEAR)
        month = date.month - 1
        day = date.day
        if mask & (_mask(MONTH) | _mask(DAY_OF_MONTH) | _mask(DAY_OF_WEEK)):
            self.fields[MONTH] = month
            self.fields[DAY_OF_MONTH] = day
            self.fields[DAY_OF_WEEK] = date.day_of_week()
            result |= _mask(MONTH) | _mask(DAY_OF_MONTH) | _mask(DAY_OF_WEEK)
        if mask & (_mask(HOUR_OF_DAY) | _mask(AM_PM) | _mask(HOUR) | _mask(MINUTE) | _mask(SECOND) | _mask(MILLISECOND)):
            hours = time_of_day // _ONE_HOUR
            self.fields[HOUR_OF_DAY] = hours
            self.fields[AM_PM] = hours // 12
            self.fields[HOUR] = hours % 12
            remainder = time_of_day % _ONE_HOUR
            self.fields[MINUTE] = remainder // _ONE_MINUTE
            remainder %= _ONE_MINUTE
            self.fields[SECOND] = remainder // _ONE_SECOND
            self.fields[MILLISECOND] = remainder % _ONE_SECOND
            result |= _mask(HOUR_OF_DAY) | _mask(AM_PM) | _mask(HOUR) | _mask(MINUTE) | _mask(SECOND) | _mask(MILLISECOND)
        if mask & full:
            self.fields[ZONE_OFFSET] = offsets[0]
            self.fields[DST_OFFSET] = offsets[1]
            result |= full
        if mask & (_mask(DAY_OF_YEAR) | _mask(WEEK_OF_YEAR) | _mask(WEEK_OF_MONTH) | _mask(DAY_OF_WEEK_IN_MONTH)):
            normalized = date.year
            jan1 = self._calsys.fixed(normalized, 1, 1)
            day_of_year = fixed - jan1 + 1
            month1 = fixed - day + 1
            cutover_year = self._cutover_year if self._calsys is _GREGORIAN else self._cutover_year_julian
            relative = day - 1
            if normalized == cutover_year:
                if self._cutover_year_julian <= self._cutover_year:
                    jan1 = self._fixed_jan1(date, fixed)
                    if fixed >= self._cutover_date:
                        month1 = self._fixed_month1(date, fixed)
                real = fixed - jan1 + 1
                day_of_year = real
                relative = fixed - month1
            self.fields[DAY_OF_YEAR] = day_of_year
            self.fields[DAY_OF_WEEK_IN_MONTH] = relative // 7 + 1
            week = self._week_number(jan1, fixed)
            if week == 0:
                dec31 = jan1 - 1
                previous_jan1 = jan1 - 365
                if normalized > cutover_year + 1:
                    if java_civil.is_gregorian_leap(normalized - 1):
                        previous_jan1 -= 1
                elif normalized <= self._cutover_year_julian:
                    if java_civil.is_julian_leap(normalized - 1):
                        previous_jan1 -= 1
                else:
                    previous_year = self._calendar_date(dec31).year
                    if previous_year == self._cutover_year:
                        system = self._cutover_system()
                        if system is _JULIAN:
                            previous_jan1 = _JULIAN.fixed(previous_year, 1, 1)
                        else:
                            previous_jan1 = self._fixed_jan1(self._calendar_date(dec31), dec31)
                    elif previous_year <= self._cutover_year_julian:
                        previous_jan1 = _JULIAN.fixed(previous_year, 1, 1)
                week = self._week_number(previous_jan1, dec31)
            elif normalized > self._cutover_year or normalized < self._cutover_year_julian - 1:
                if week >= 52:
                    next_jan1 = jan1 + 365 + (1 if self._calsys.leap(normalized) else 0)
                    next_first = _on_or_before(next_jan1 + 6, self._first_day_of_week)
                    if next_first - next_jan1 >= self._minimal_days and fixed >= next_first - 7:
                        week = 1
            else:
                system = self._calsys
                next_year = normalized + 1
                if next_year == self._cutover_year_julian + 1 and next_year < self._cutover_year:
                    next_year = self._cutover_year
                if next_year == self._cutover_year:
                    system = self._cutover_system()
                if next_year > self._cutover_year or self._cutover_year_julian == self._cutover_year or next_year == self._cutover_year_julian:
                    next_jan1 = system.fixed(next_year, 1, 1)
                else:
                    next_jan1 = self._cutover_date
                next_first = _on_or_before(next_jan1 + 6, self._first_day_of_week)
                if next_first - next_jan1 >= self._minimal_days and fixed >= next_first - 7:
                    week = 1
            self.fields[WEEK_OF_YEAR] = week
            self.fields[WEEK_OF_MONTH] = self._week_number(month1, fixed)
            result |= _mask(DAY_OF_YEAR) | _mask(WEEK_OF_YEAR) | _mask(WEEK_OF_MONTH) | _mask(DAY_OF_WEEK_IN_MONTH)
        return result

    def _week_number(self, day1, fixed):
        first = _on_or_before(day1 + 6, self._first_day_of_week)
        if first - day1 >= self._minimal_days:
            first -= 7
        period = fixed - first
        if period >= 0:
            return period // 7 + 1
        return _floor_div(period, 7) + 1

    def _current_fixed(self):
        return self._cdate.fixed

    def _normalized_calendar(self):
        if self._is_fully_normalized():
            return self
        copy = self.clone()
        copy.setLenient(True)
        copy.complete()
        return copy

    def _pin_day_of_month(self):
        year = self.fields[YEAR]
        if year > self._cutover_year or year < self._cutover_year_julian:
            length = self._month_length(self.fields[MONTH])
        else:
            length = self._normalized_calendar().getActualMaximum(DAY_OF_MONTH)
        if self.fields[DAY_OF_MONTH] > length:
            self.set(DAY_OF_MONTH, length)

    def add(self, field, amount):
        field = int(field)
        amount = int(amount)
        if amount == 0:
            return
        if field < 0 or field >= ZONE_OFFSET:
            raise _exc('java.lang.IllegalArgumentException')
        self.complete()
        if field == YEAR:
            year = self.fields[YEAR]
            if self._era() == CE:
                year += amount
                if year > 0:
                    self.set(YEAR, year)
                else:
                    self.set(YEAR, 1 - year)
                    self.set(ERA, BCE)
            else:
                year -= amount
                if year > 0:
                    self.set(YEAR, year)
                else:
                    self.set(YEAR, 1 - year)
                    self.set(ERA, CE)
            self._pin_day_of_month()
        elif field == MONTH:
            month = self.fields[MONTH] + amount
            year = self.fields[YEAR]
            years = _java_div(month, 12) if month >= 0 else _java_div(month + 1, 12) - 1
            if years:
                if self._era() == CE:
                    year += years
                    if year > 0:
                        self.set(YEAR, year)
                    else:
                        self.set(YEAR, 1 - year)
                        self.set(ERA, BCE)
                else:
                    year -= years
                    if year > 0:
                        self.set(YEAR, year)
                    else:
                        self.set(YEAR, 1 - year)
                        self.set(ERA, CE)
            if month >= 0:
                self.set(MONTH, month % 12)
            else:
                month = _java_mod(month, 12)
                if month < 0:
                    month += 12
                self.set(MONTH, month)
            self._pin_day_of_month()
        elif field == ERA:
            era = min(max(self.fields[ERA] + amount, 0), 1)
            self.set(ERA, era)
        else:
            delta = amount
            time_of_day = 0
            if field in (HOUR, HOUR_OF_DAY):
                delta *= _ONE_HOUR
            elif field == MINUTE:
                delta *= _ONE_MINUTE
            elif field == SECOND:
                delta *= _ONE_SECOND
            elif field in (WEEK_OF_YEAR, WEEK_OF_MONTH, DAY_OF_WEEK_IN_MONTH):
                delta *= 7
            elif field == AM_PM:
                delta = _java_div(amount, 2)
                time_of_day = 12 * _java_mod(amount, 2)
            if field >= HOUR:
                self.setTimeInMillis(self.time + delta)
                return
            fixed = self._current_fixed()
            time_of_day = (((time_of_day + self.fields[HOUR_OF_DAY]) * 60 + self.fields[MINUTE]) * 60 + self.fields[SECOND]) * 1000 + self.fields[MILLISECOND]
            if time_of_day >= _ONE_DAY:
                fixed += 1
                time_of_day -= _ONE_DAY
            elif time_of_day < 0:
                fixed -= 1
                time_of_day += _ONE_DAY
            fixed += delta
            local = fixed * _ONE_DAY + time_of_day
            self.setTimeInMillis(self._adjust_for_zone(0, local, self._zone))

    def _roll(self, field, amount):
        if amount == 0:
            return
        if field < 0 or field >= ZONE_OFFSET:
            raise _exc('java.lang.IllegalArgumentException')
        self.complete()
        minimum = self.getMinimum(field)
        maximum = self.getMaximum(field)
        if field in (HOUR, HOUR_OF_DAY):
            unit = maximum + 1
            hour = self.fields[field]
            new_hour = (hour + amount) % unit
            moment = self.time + _ONE_HOUR * (new_hour - hour)
            local_date, local_time, zone_offset, saving = self._local(moment)
            if self.fields[DAY_OF_MONTH] != local_date.day:
                fixed = self._calsys.fixed(self._cdate.year, self.fields[MONTH] + 1, self.fields[DAY_OF_MONTH])
                local = fixed * _ONE_DAY + local_time + (12 * _ONE_HOUR if field == HOUR else 0)
                moment = self._adjust_for_zone(0, local, self._zone)
                local_date, local_time, zone_offset, saving = self._local(moment)
            self.time = moment
            hour_of_day = local_time // _ONE_HOUR
            self.fields[field] = hour_of_day % unit
            if field == HOUR:
                self.fields[HOUR_OF_DAY] = hour_of_day
            else:
                self.fields[AM_PM] = hour_of_day // 12
                self.fields[HOUR] = hour_of_day % 12
            self.fields[ZONE_OFFSET] = zone_offset - saving
            self.fields[DST_OFFSET] = saving
            return
        elif field == MONTH:
            if not self._is_cutover_year(self._cdate.year):
                month = (self.fields[MONTH] + amount) % 12
                self.set(MONTH, month)
                length = self._month_length(month)
                if self.fields[DAY_OF_MONTH] > length:
                    self.set(DAY_OF_MONTH, length)
            else:
                year_length = self.getActualMaximum(MONTH) + 1
                month = (self.fields[MONTH] + amount) % year_length
                self.set(MONTH, month)
                length = self.getActualMaximum(DAY_OF_MONTH)
                if self.fields[DAY_OF_MONTH] > length:
                    self.set(DAY_OF_MONTH, length)
            return
        elif field == WEEK_OF_YEAR:
            year = self._cdate.year
            maximum = self.getActualMaximum(WEEK_OF_YEAR)
            self.set(DAY_OF_WEEK, self.fields[DAY_OF_WEEK])
            week = self.fields[WEEK_OF_YEAR]
            value = week + amount
            if not self._is_cutover_year(year):
                week_year = self.getWeekYear()
                if week_year == year:
                    if minimum < value < maximum:
                        self.set(WEEK_OF_YEAR, value)
                        return
                    fixed = self._current_fixed()
                    day1 = fixed - 7 * (week - minimum)
                    if self._calsys.year_of(day1) != year:
                        minimum += 1
                    fixed += 7 * (maximum - self.fields[WEEK_OF_YEAR])
                    if self._calsys.year_of(fixed) != year:
                        maximum -= 1
                else:
                    if week_year > year:
                        if amount < 0:
                            amount += 1
                        week = maximum
                    else:
                        if amount > 0:
                            amount -= week - maximum
                        week = minimum
                self.set(field, _rolled(week, amount, minimum, maximum))
                return
            fixed = self._current_fixed()
            if self._cutover_year == self._cutover_year_julian:
                system = self._cutover_system()
            elif year == self._cutover_year:
                system = _GREGORIAN
            else:
                system = _JULIAN
            day1 = fixed - 7 * (week - minimum)
            if system.year_of(day1) != year:
                minimum += 1
            fixed += 7 * (maximum - week)
            system = _GREGORIAN if fixed >= self._cutover_date else _JULIAN
            if system.year_of(fixed) != year:
                maximum -= 1
            value = _rolled(week, amount, minimum, maximum) - 1
            date = self._calendar_date(day1 + value * 7)
            self.set(MONTH, date.month - 1)
            self.set(DAY_OF_MONTH, date.day)
            return
        elif field == WEEK_OF_MONTH:
            cutover = self._is_cutover_year(self._cdate.year)
            day_of_week = self.fields[DAY_OF_WEEK] - self._first_day_of_week
            if day_of_week < 0:
                day_of_week += 7
            fixed = self._current_fixed()
            if cutover:
                month1 = self._fixed_month1(self._cdate, fixed)
                length = self._actual_month_length()
            else:
                month1 = fixed - self.fields[DAY_OF_MONTH] + 1
                length = self._calsys.month_length(self._cdate.year, self._cdate.month)
            first = _on_or_before(month1 + 6, self._first_day_of_week)
            if first - month1 >= self._minimal_days:
                first -= 7
            maximum = self.getActualMaximum(field)
            value = _rolled(self.fields[field], amount, 1, maximum) - 1
            rolled = first + value * 7 + day_of_week
            if rolled < month1:
                rolled = month1
            elif rolled >= month1 + length:
                rolled = month1 + length - 1
            day = self._calendar_date(rolled).day if cutover else rolled - month1 + 1
            self.set(DAY_OF_MONTH, day)
            return
        elif field == DAY_OF_MONTH:
            if not self._is_cutover_year(self._cdate.year):
                maximum = self._calsys.month_length(self._cdate.year, self._cdate.month)
            else:
                fixed = self._current_fixed()
                month1 = self._fixed_month1(self._cdate, fixed)
                value = _rolled(fixed - month1, amount, 0, self._actual_month_length() - 1)
                self.set(DAY_OF_MONTH, self._calendar_date(month1 + value).day)
                return
        elif field == DAY_OF_YEAR:
            maximum = self.getActualMaximum(field)
            if self._is_cutover_year(self._cdate.year):
                fixed = self._current_fixed()
                jan1 = fixed - self.fields[DAY_OF_YEAR] + 1
                value = _rolled(fixed - jan1 + 1, amount, minimum, maximum)
                date = self._calendar_date(jan1 + value - 1)
                self.set(MONTH, date.month - 1)
                self.set(DAY_OF_MONTH, date.day)
                return
        elif field == DAY_OF_WEEK:
            if not self._is_cutover_year(self._cdate.year):
                week = self.fields[WEEK_OF_YEAR]
                if 1 < week < 52:
                    self.set(WEEK_OF_YEAR, week)
                    maximum = 7
                    self.set(field, _rolled(self.fields[field], amount, minimum, maximum))
                    return
            amount = _java_mod(amount, 7)
            if amount == 0:
                return
            fixed = self._current_fixed()
            first = _on_or_before(fixed, self._first_day_of_week)
            fixed += amount
            if fixed < first:
                fixed += 7
            elif fixed >= first + 7:
                fixed -= 7
            date = self._calendar_date(fixed)
            self.set(ERA, BCE if date.year <= 0 else CE)
            self.set(date.era_year()[0], date.month - 1, date.day)
            return
        elif field == DAY_OF_WEEK_IN_MONTH:
            minimum = 1
            if not self._is_cutover_year(self._cdate.year):
                day = self.fields[DAY_OF_MONTH]
                length = self._calsys.month_length(self._cdate.year, self._cdate.month)
                last_days = length % 7
                maximum = length // 7
                if (day - 1) % 7 < last_days:
                    maximum += 1
                self.set(DAY_OF_WEEK, self.fields[DAY_OF_WEEK])
            else:
                fixed = self._current_fixed()
                month1 = self._fixed_month1(self._cdate, fixed)
                length = self._actual_month_length()
                last_days = length % 7
                maximum = length // 7
                offset = (fixed - month1) % 7
                if offset < last_days:
                    maximum += 1
                value = _rolled(self.fields[field], amount, minimum, maximum) - 1
                fixed = month1 + value * 7 + offset
                self.set(DAY_OF_MONTH, self._calendar_date(fixed).day)
                return
        self.set(field, _rolled(self.fields[field], amount, minimum, maximum))

    def _local(self, moment):
        raw, dst = _field_offsets(self._zone, moment)
        total = raw + dst
        local = moment + total
        fixed = _floor_div(local, _ONE_DAY)
        return self._calendar_date(fixed), local - fixed * _ONE_DAY, total, dst

    def getActualMinimum(self, field):
        if field == DAY_OF_MONTH:
            calendar = self._normalized_calendar()
            year = calendar._cdate.year
            if year == self._cutover_year or year == self._cutover_year_julian:
                month1 = self._fixed_month1(calendar._cdate, calendar._cdate.fixed)
                return self._calendar_date(month1).day
        return self.getMinimum(field)

    def getActualMaximum(self, field):
        fixed_max = _mask(ERA) | _mask(DAY_OF_WEEK) | _mask(HOUR) | _mask(AM_PM) | _mask(HOUR_OF_DAY) | _mask(MINUTE) | _mask(SECOND) | \
            _mask(MILLISECOND) | _mask(ZONE_OFFSET) | _mask(DST_OFFSET)
        if fixed_max & _mask(field):
            return self.getMaximum(field)
        calendar = self._normalized_calendar()
        date = calendar._cdate
        system = calendar._calsys
        normalized = date.year
        if field == MONTH:
            if not calendar._is_cutover_year(normalized):
                return 11
            while True:
                normalized += 1
                next_jan1 = _GREGORIAN.fixed(normalized, 1, 1)
                if next_jan1 >= self._cutover_date:
                    break
            return system.date(next_jan1 - 1)[1] - 1
        if field == DAY_OF_MONTH:
            value = system.month_length(date.year, date.month)
            if not calendar._is_cutover_year(normalized) or date.day == value:
                return value
            fixed = calendar._current_fixed()
            if fixed >= self._cutover_date:
                return value
            length = calendar._actual_month_length()
            month_end = calendar._fixed_month1(calendar._cdate, fixed) + length - 1
            return calendar._calendar_date(month_end).day
        if field == DAY_OF_YEAR:
            if not calendar._is_cutover_year(normalized):
                return system.year_length(date.year)
            if self._cutover_year == self._cutover_year_julian:
                jan1 = calendar._cutover_system().fixed(normalized, 1, 1)
            elif normalized == self._cutover_year_julian:
                jan1 = system.fixed(normalized, 1, 1)
            else:
                jan1 = self._cutover_date
            next_jan1 = _GREGORIAN.fixed(normalized + 1, 1, 1)
            if next_jan1 < self._cutover_date:
                next_jan1 = self._cutover_date
            return next_jan1 - jan1
        if field == WEEK_OF_YEAR:
            if not calendar._is_cutover_year(normalized):
                day_of_week = java_civil.day_of_week(system.fixed(date.year, 1, 1)) - self._first_day_of_week
                if day_of_week < 0:
                    day_of_week += 7
                value = 52
                magic = day_of_week + self._minimal_days - 1
                if magic == 6 or (system.leap(date.year) and magic in (5, 12)):
                    value += 1
                return value
            work = calendar.clone() if calendar is self else calendar
            maximum_day = self.getActualMaximum(DAY_OF_YEAR)
            work.set(DAY_OF_YEAR, maximum_day)
            value = work.get(WEEK_OF_YEAR)
            if self.fields[YEAR] != work.getWeekYear():
                work.set(DAY_OF_YEAR, maximum_day - 7)
                value = work.get(WEEK_OF_YEAR)
            return value
        if field == WEEK_OF_MONTH:
            if not calendar._is_cutover_year(normalized):
                first = system.fixed(date.year, date.month, 1)
                day_of_week = java_civil.day_of_week(first) - self._first_day_of_week
                length = system.month_length(date.year, date.month)
                if day_of_week < 0:
                    day_of_week += 7
                first_week_days = 7 - day_of_week
                value = 3
                if first_week_days >= self._minimal_days:
                    value += 1
                length -= first_week_days + 7 * 3
                if length > 0:
                    value += 1
                    if length > 7:
                        value += 1
                return value
            work = calendar.clone() if calendar is self else calendar
            year = work.fields[YEAR]
            month = work.fields[MONTH]
            while True:
                value = work.get(WEEK_OF_MONTH)
                work.add(WEEK_OF_MONTH, 1)
                if not (work.get(YEAR) == year and work.get(MONTH) == month):
                    break
            return value
        if field == DAY_OF_WEEK_IN_MONTH:
            day_of_week = date.day_of_week()
            if not calendar._is_cutover_year(normalized):
                days = system.month_length(date.year, date.month)
                first_day_of_week = java_civil.day_of_week(system.fixed(date.year, date.month, 1))
            else:
                work = self.clone() if calendar is self else calendar
                days = work._actual_month_length()
                work.set(DAY_OF_MONTH, work.getActualMinimum(DAY_OF_MONTH))
                first_day_of_week = work.get(DAY_OF_WEEK)
            offset = day_of_week - first_day_of_week
            if offset < 0:
                offset += 7
            days -= offset
            return (days + 6) // 7
        if field == YEAR:
            work = self.clone() if calendar is self else calendar
            current = work._year_offset_millis()
            if work._era() == CE:
                work.setTimeInMillis(_LONG_MAX)
                value = work.get(YEAR)
                if current > work._year_offset_millis():
                    value -= 1
            else:
                system = _GREGORIAN if work.getTimeInMillis() >= self._cutover else _JULIAN
                raw, dst = _field_offsets(self._zone, _LONG_MIN)
                local = _LONG_MIN + raw + dst
                fixed = _floor_div(local, _ONE_DAY)
                minimum_date = _Date(system, fixed)
                time_of_day = local - fixed * _ONE_DAY
                maximum_end = (fixed - system.fixed(minimum_date.year, 1, 1)) * _ONE_DAY + time_of_day
                value = minimum_date.year
                if value <= 0:
                    value = 1 - value
                if current < maximum_end:
                    value -= 1
            return value
        raise _exc('java.lang.ArrayIndexOutOfBoundsException', str(field))

    def _year_offset_millis(self):
        moment = (self.fields[DAY_OF_YEAR] - 1) * 24
        moment += self.fields[HOUR_OF_DAY]
        moment = moment * 60 + self.fields[MINUTE]
        moment = moment * 60 + self.fields[SECOND]
        moment = moment * 1000 + self.fields[MILLISECOND]
        return moment - self.fields[ZONE_OFFSET]

    def getWeekYear(self):
        year = self.get(YEAR)
        if self._era() == BCE:
            year = 1 - year
        if year > self._cutover_year + 1:
            week = self.fields[WEEK_OF_YEAR]
            if self.fields[MONTH] == 0:
                if week >= 52:
                    year -= 1
            elif week == 1:
                year += 1
            return year
        day_of_year = self.fields[DAY_OF_YEAR]
        maximum_day = self.getActualMaximum(DAY_OF_YEAR)
        minimal = self._minimal_days
        if minimal < day_of_year < maximum_day - 6:
            return year
        work = self.clone()
        work.setLenient(True)
        work.setTimeZone(TimeZone.getTimeZone('GMT'))
        work.set(DAY_OF_YEAR, 1)
        work.complete()
        delta = self._first_day_of_week - work.get(DAY_OF_WEEK)
        if delta:
            if delta < 0:
                delta += 7
            work.add(DAY_OF_MONTH, delta)
        minimum_day = work.get(DAY_OF_YEAR)
        if day_of_year < minimum_day:
            if minimum_day <= minimal:
                year -= 1
        else:
            work.set(YEAR, year + 1)
            work.set(DAY_OF_YEAR, 1)
            work.complete()
            delta = self._first_day_of_week - work.get(DAY_OF_WEEK)
            if delta:
                if delta < 0:
                    delta += 7
                work.add(DAY_OF_MONTH, delta)
            minimum_day = work.get(DAY_OF_YEAR) - 1
            if minimum_day == 0:
                minimum_day = 7
            if minimum_day >= minimal:
                days = maximum_day - day_of_year + 1
                if days <= 7 - minimum_day:
                    year += 1
        return year

    def setWeekDate(self, week_year, week_of_year, day_of_week):
        week_year, week_of_year, day_of_week = int(week_year), int(week_of_year), int(day_of_week)
        if not 1 <= day_of_week <= 7:
            raise _exc('java.lang.IllegalArgumentException', 'invalid dayOfWeek: %d' % day_of_week)
        work = self.clone()
        work.setLenient(True)
        era = work.get(ERA)
        work.clear()
        work.setTimeZone(TimeZone.getTimeZone('GMT'))
        work.set(ERA, era)
        work.set(YEAR, week_year)
        work.set(WEEK_OF_YEAR, 1)
        work.set(DAY_OF_WEEK, self._first_day_of_week)
        days = day_of_week - self._first_day_of_week
        if days < 0:
            days += 7
        days += 7 * (week_of_year - 1)
        if days:
            work.add(DAY_OF_YEAR, days)
        else:
            work.complete()
        if not self._lenient and (work.getWeekYear() != week_year or work.fields[WEEK_OF_YEAR] != week_of_year or work.fields[DAY_OF_WEEK] != day_of_week):
            raise _exc('java.lang.IllegalArgumentException')
        self.set(ERA, work.fields[ERA])
        self.set(YEAR, work.fields[YEAR])
        self.set(MONTH, work.fields[MONTH])
        self.set(DAY_OF_MONTH, work.fields[DAY_OF_MONTH])
        self.internalSet(WEEK_OF_YEAR, week_of_year)
        self.complete()

    def getWeeksInWeekYear(self):
        calendar = self._normalized_calendar()
        week_year = calendar.getWeekYear()
        if week_year == calendar.fields[YEAR]:
            return calendar.getActualMaximum(WEEK_OF_YEAR)
        if calendar is self:
            calendar = calendar.clone()
        calendar.setWeekDate(week_year, 2, self.fields[DAY_OF_WEEK])
        return calendar.getActualMaximum(WEEK_OF_YEAR)

    def toZonedDateTime(self):
        zoned = jvm.require_class('java.time.ZonedDateTime')._python_class
        instant = jvm.require_class('java.time.Instant')._python_class
        return zoned.ofInstant(instant.ofEpochMilli(self.getTimeInMillis()), self.getTimeZone().toZoneId())

    @staticmethod
    def from_(zoned):
        calendar = GregorianCalendar(TimeZone.getTimeZone(zoned.getZone().getId()))
        calendar.setGregorianChange(jvm.require_class('java.util.Date')._python_class(_LONG_MIN))
        calendar.setFirstDayOfWeek(Calendar.MONDAY)
        calendar.setMinimalDaysInFirstWeek(4)
        calendar.setTimeInMillis(zoned.toInstant().toEpochMilli())
        return calendar


setattr(GregorianCalendar, 'from', GregorianCalendar.from_)
del GregorianCalendar.from_


def _rolled(value, amount, minimum, maximum):
    span = maximum - minimum + 1
    amount = _java_mod(amount, span)
    result = value + amount
    if result > maximum:
        result -= span
    elif result < minimum:
        result += span
    return result


def _field_offsets(zone, moment):
    offsets = [0, 0]
    if isinstance(zone, ZoneInfo):
        zone.getOffsetsByUtcTime(moment, offsets)
    else:
        total = zone.getOffset(moment)
        offsets[0] = zone.getRawOffset()
        offsets[1] = total - offsets[0]
    return offsets


def unset_calendar(zone, locale):
    calendar = GregorianCalendar.__new__(GregorianCalendar)
    calendar._setup(zone, locale)
    calendar._initialize()
    return calendar


_WEEK_YEAR = FIELD_COUNT


@java_class('java.util.Calendar$Builder')
class _Builder(JavaObject):
    def __init__(self):
        self._fields = None
        self._stamps = None
        self._next_stamp = 0
        self._max_field = -1
        self._instant = None
        self._lenient = True
        self._zone = None
        self._locale = None
        self._type = None
        self._first_day = 0
        self._minimal = 0

    def setInstant(self, value):
        if self._fields is not None:
            raise _exc('java.lang.IllegalStateException')
        self._instant = value.getTime() if isinstance(value, JavaObject) else int(value)
        self._next_stamp = _COMPUTED
        return self

    def _allocate(self):
        if self._fields is None:
            self._fields = [0] * (FIELD_COUNT + 1)
            self._stamps = [_UNSET] * (FIELD_COUNT + 1)
            self._next_stamp = _MINIMUM_USER_STAMP
            self._max_field = -1

    def _internal_set(self, field, value):
        self._stamps[field] = self._next_stamp
        self._next_stamp += 1
        if self._next_stamp < 0:
            raise _exc('java.lang.IllegalStateException', 'stamp counter overflow')
        self._fields[field] = value
        if self._max_field < field < _WEEK_YEAR:
            self._max_field = field

    def _is_set(self, field):
        return self._stamps is not None and self._stamps[field] > _UNSET

    def set(self, field, value):
        field = int(field)
        if field < 0 or field >= FIELD_COUNT:
            raise _exc('java.lang.IllegalArgumentException', 'field is invalid')
        if self._instant is not None:
            raise _exc('java.lang.IllegalStateException', 'instant has been set')
        self._allocate()
        self._internal_set(field, int(value))
        return self

    def setFields(self, *values):
        if len(values) == 1 and not isinstance(values[0], (int, float)):
            values = list(values[0])
        if len(values) % 2:
            raise _exc('java.lang.IllegalArgumentException')
        if self._instant is not None:
            raise _exc('java.lang.IllegalStateException', 'instant has been set')
        if self._next_stamp + len(values) // 2 < 0:
            raise _exc('java.lang.IllegalStateException', 'stamp counter overflow')
        self._allocate()
        for index in range(0, len(values), 2):
            field = int(values[index])
            if field < 0 or field >= FIELD_COUNT:
                raise _exc('java.lang.IllegalArgumentException', 'field is invalid')
            self._internal_set(field, int(values[index + 1]))
        return self

    def setDate(self, year, month, day):
        return self.setFields(YEAR, year, MONTH, month, DAY_OF_MONTH, day)

    def setTimeOfDay(self, hour, minute, second, *millis):
        return self.setFields(HOUR_OF_DAY, hour, MINUTE, minute, SECOND, second, MILLISECOND, millis[0] if millis else 0)

    def setWeekDate(self, week_year, week_of_year, day_of_week):
        self._allocate()
        self._internal_set(_WEEK_YEAR, int(week_year))
        self._internal_set(WEEK_OF_YEAR, int(week_of_year))
        self._internal_set(DAY_OF_WEEK, int(day_of_week))
        return self

    def setTimeZone(self, zone):
        if zone is None:
            raise _exc('java.lang.NullPointerException')
        self._zone = zone
        return self

    def setLenient(self, lenient):
        self._lenient = bool(lenient)
        return self

    def setCalendarType(self, kind):
        if kind == 'gregorian':
            kind = 'gregory'
        if not Calendar.getAvailableCalendarTypes().contains(kind) and kind != 'iso8601':
            raise _exc('java.lang.IllegalArgumentException', 'unknown calendar type: ' + jcollections.jstr(kind))
        if self._type is None:
            self._type = kind
        elif self._type != kind:
            raise _exc('java.lang.IllegalStateException', 'calendar type override')
        return self

    def setLocale(self, locale):
        if locale is None:
            raise _exc('java.lang.NullPointerException')
        self._locale = locale
        return self

    def setWeekDefinition(self, first, minimal):
        first = int(first)
        minimal = int(minimal)
        if not 1 <= first <= 7 or not 1 <= minimal <= 7:
            raise _exc('java.lang.IllegalArgumentException')
        self._first_day = first
        self._minimal = minimal
        return self

    def build(self):
        from onegram.emulation.java_locale import Locale
        from onegram.emulation.java_util import Date
        if self._locale is None:
            self._locale = Locale.getDefault()
        if self._zone is None:
            self._zone = TimeZone.getDefault()
        if self._type is None:
            self._type = self._locale.getUnicodeLocaleType('ca')
        if self._type is None:
            self._type = 'gregory'
        if self._type == 'gregory':
            calendar = unset_calendar(self._zone, self._locale)
        elif self._type == 'iso8601':
            calendar = unset_calendar(self._zone, self._locale)
            calendar.setGregorianChange(Date(_LONG_MIN))
            self.setWeekDefinition(Calendar.MONDAY, 4)
        else:
            raise _exc('java.lang.IllegalArgumentException', 'unknown calendar type: ' + self._type)
        calendar.setLenient(self._lenient)
        if self._first_day:
            calendar.setFirstDayOfWeek(self._first_day)
            calendar.setMinimalDaysInFirstWeek(self._minimal)
        if self._instant is not None:
            calendar.setTimeInMillis(self._instant)
            calendar.complete()
            return calendar
        if self._fields is not None:
            week_date = self._is_set(_WEEK_YEAR) and self._stamps[_WEEK_YEAR] > self._stamps[YEAR]
            for stamp in range(_MINIMUM_USER_STAMP, self._next_stamp):
                for index in range(self._max_field + 1):
                    if self._stamps[index] == stamp:
                        calendar.set(index, self._fields[index])
                        break
            if week_date:
                week = self._fields[WEEK_OF_YEAR] if self._is_set(WEEK_OF_YEAR) else 1
                day = self._fields[DAY_OF_WEEK] if self._is_set(DAY_OF_WEEK) else calendar.getFirstDayOfWeek()
                calendar.setWeekDate(self._fields[_WEEK_YEAR], week, day)
            calendar.complete()
        return calendar


Calendar.Builder = _Builder
