import threading
import time

from onegram import jcollections
from onegram.emulation import java_gregorian, java_locale, native_icu_data, native_locale
from onegram.emulation.java_gregorian import Calendar, GregorianCalendar
from onegram.emulation.java_lang import IllegalArgumentException
from onegram.emulation.java_lang_core import Number, StringBuffer, compose, utf16
from onegram.emulation.java_locale import Locale
from onegram.emulation.java_text_format import AttributeDelegate, Field, FieldPosition, Format, ParseException, ParsePosition
from onegram.emulation.java_text_number import DecimalFormat, NumberFormat
from onegram.emulation.java_text_symbols import PATTERN_CHARS, DateFormatSymbols, cached_date_symbols
from onegram.emulation.java_timezone import TimeZone, create_gmt_offset_string, localized_name
from onegram.jvm import java_class

FULL = 0
LONG = 1
MEDIUM = 2
SHORT = 3
DEFAULT = MEDIUM
(ERA_FIELD, YEAR_FIELD, MONTH_FIELD, DATE_FIELD, HOUR_OF_DAY1_FIELD, HOUR_OF_DAY0_FIELD, MINUTE_FIELD, SECOND_FIELD, MILLISECOND_FIELD, DAY_OF_WEEK_FIELD,
 DAY_OF_YEAR_FIELD, DAY_OF_WEEK_IN_MONTH_FIELD, WEEK_OF_YEAR_FIELD, WEEK_OF_MONTH_FIELD, AM_PM_FIELD, HOUR1_FIELD, HOUR0_FIELD, TIMEZONE_FIELD) = range(18)
(_ERA, _YEAR, _MONTH, _DAY_OF_MONTH, _HOUR_OF_DAY1, _HOUR_OF_DAY0, _MINUTE, _SECOND, _MILLISECOND, _DAY_OF_WEEK, _DAY_OF_YEAR, _DAY_OF_WEEK_IN_MONTH,
 _WEEK_OF_YEAR, _WEEK_OF_MONTH, _AM_PM, _HOUR1, _HOUR0, _ZONE_NAME, _ZONE_VALUE, _WEEK_YEAR, _ISO_DAY_OF_WEEK, _ISO_ZONE, _MONTH_STANDALONE,
 _STANDALONE_DAY_OF_WEEK, _DAY_PERIOD, _FLEXIBLE_DAY_PERIOD) = range(26)
_BUILDER_WEEK_YEAR = java_gregorian.FIELD_COUNT
_BUILDER_ISO_DAY_OF_WEEK = 1000
_TO_CALENDAR = (Calendar.ERA, Calendar.YEAR, Calendar.MONTH, Calendar.DATE, Calendar.HOUR_OF_DAY, Calendar.HOUR_OF_DAY, Calendar.MINUTE, Calendar.SECOND,
                Calendar.MILLISECOND, Calendar.DAY_OF_WEEK, Calendar.DAY_OF_YEAR, Calendar.DAY_OF_WEEK_IN_MONTH, Calendar.WEEK_OF_YEAR, Calendar.WEEK_OF_MONTH,
                Calendar.AM_PM, Calendar.HOUR, Calendar.HOUR, Calendar.ZONE_OFFSET, Calendar.ZONE_OFFSET, _BUILDER_WEEK_YEAR, _BUILDER_ISO_DAY_OF_WEEK,
                Calendar.ZONE_OFFSET, Calendar.MONTH, Calendar.DAY_OF_WEEK, Calendar.AM_PM, Calendar.AM_PM)
_TO_FORMAT_FIELD = (ERA_FIELD, YEAR_FIELD, MONTH_FIELD, DATE_FIELD, HOUR_OF_DAY1_FIELD, HOUR_OF_DAY0_FIELD, MINUTE_FIELD, SECOND_FIELD, MILLISECOND_FIELD,
                    DAY_OF_WEEK_FIELD, DAY_OF_YEAR_FIELD, DAY_OF_WEEK_IN_MONTH_FIELD, WEEK_OF_YEAR_FIELD, WEEK_OF_MONTH_FIELD, AM_PM_FIELD, HOUR1_FIELD,
                    HOUR0_FIELD, TIMEZONE_FIELD, TIMEZONE_FIELD, YEAR_FIELD, DAY_OF_WEEK_FIELD, TIMEZONE_FIELD, MONTH_FIELD, DAY_OF_WEEK_FIELD, AM_PM_FIELD,
                    AM_PM_FIELD)
_NUMERIC_TAGS = frozenset((_YEAR, _DAY_OF_MONTH, _HOUR_OF_DAY1, _HOUR_OF_DAY0, _MINUTE, _SECOND, _MILLISECOND, _DAY_OF_YEAR, _DAY_OF_WEEK_IN_MONTH,
                           _WEEK_OF_YEAR, _WEEK_OF_MONTH, _HOUR1, _HOUR0, _WEEK_YEAR, _ISO_DAY_OF_WEEK))
_GMT = 'GMT'
_MILLIS_PER_MINUTE = 60000
_TEXT = -1
_cache_lock = threading.Lock()
_number_formats = {}


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _date_class():
    from onegram.emulation.java_util import Date
    return Date


@java_class('java.text.DateFormat$Field')
class DateFormatField(Field):
    _mapping = [None] * java_gregorian.FIELD_COUNT
    _instances = {}

    def __init__(self, name, calendar_field):
        Field.__init__(self, name)
        self._calendar_field = int(calendar_field)
        if type(self) is DateFormatField:
            DateFormatField._instances[name] = self
            if self._calendar_field >= 0:
                DateFormatField._mapping[self._calendar_field] = self

    @staticmethod
    def ofCalendarField(field):
        field = int(field)
        if field < 0 or field >= len(DateFormatField._mapping):
            raise IllegalArgumentException('Unknown Calendar constant %d' % field)
        return DateFormatField._mapping[field]

    def getCalendarField(self):
        return self._calendar_field

    def readResolve(self):
        if type(self) is not DateFormatField:
            raise _exc('java.io.InvalidObjectException', 'subclass didn\'t correctly implement readResolve')
        found = DateFormatField._instances.get(self.getName())
        if found is None:
            raise _exc('java.io.InvalidObjectException', 'unknown attribute name')
        return found


for _name, _label, _field in (('ERA', 'era', Calendar.ERA), ('YEAR', 'year', Calendar.YEAR), ('MONTH', 'month', Calendar.MONTH),
                              ('DAY_OF_MONTH', 'day of month', Calendar.DAY_OF_MONTH), ('HOUR_OF_DAY1', 'hour of day 1', -1),
                              ('HOUR_OF_DAY0', 'hour of day', Calendar.HOUR_OF_DAY), ('MINUTE', 'minute', Calendar.MINUTE), ('SECOND', 'second', Calendar.SECOND),
                              ('MILLISECOND', 'millisecond', Calendar.MILLISECOND), ('DAY_OF_WEEK', 'day of week', Calendar.DAY_OF_WEEK),
                              ('DAY_OF_YEAR', 'day of year', Calendar.DAY_OF_YEAR), ('DAY_OF_WEEK_IN_MONTH', 'day of week in month', Calendar.DAY_OF_WEEK_IN_MONTH),
                              ('WEEK_OF_YEAR', 'week of year', Calendar.WEEK_OF_YEAR), ('WEEK_OF_MONTH', 'week of month', Calendar.WEEK_OF_MONTH),
                              ('AM_PM', 'am pm', Calendar.AM_PM), ('HOUR1', 'hour 1', -1), ('HOUR0', 'hour', Calendar.HOUR), ('TIME_ZONE', 'time zone', -1)):
    setattr(DateFormatField, _name, DateFormatField(_label, _field))
_F = DateFormatField
_TO_FIELD_ID = (_F.ERA, _F.YEAR, _F.MONTH, _F.DAY_OF_MONTH, _F.HOUR_OF_DAY1, _F.HOUR_OF_DAY0, _F.MINUTE, _F.SECOND, _F.MILLISECOND, _F.DAY_OF_WEEK,
                _F.DAY_OF_YEAR, _F.DAY_OF_WEEK_IN_MONTH, _F.WEEK_OF_YEAR, _F.WEEK_OF_MONTH, _F.AM_PM, _F.HOUR1, _F.HOUR0, _F.TIME_ZONE, _F.TIME_ZONE,
                _F.YEAR, _F.DAY_OF_WEEK, _F.TIME_ZONE, _F.MONTH, _F.DAY_OF_WEEK, _F.AM_PM, _F.AM_PM)


def _hour_preference():
    try:
        return native_locale.hour_cycle_override()
    except (OSError, AttributeError):
        return None


@java_class('java.text.DateFormat')
class DateFormat(Format):
    Field = DateFormatField
    FULL = FULL
    LONG = LONG
    MEDIUM = MEDIUM
    SHORT = SHORT
    DEFAULT = DEFAULT
    ERA_FIELD = ERA_FIELD
    YEAR_FIELD = YEAR_FIELD
    MONTH_FIELD = MONTH_FIELD
    DATE_FIELD = DATE_FIELD
    HOUR_OF_DAY1_FIELD = HOUR_OF_DAY1_FIELD
    HOUR_OF_DAY0_FIELD = HOUR_OF_DAY0_FIELD
    MINUTE_FIELD = MINUTE_FIELD
    SECOND_FIELD = SECOND_FIELD
    MILLISECOND_FIELD = MILLISECOND_FIELD
    DAY_OF_WEEK_FIELD = DAY_OF_WEEK_FIELD
    DAY_OF_YEAR_FIELD = DAY_OF_YEAR_FIELD
    DAY_OF_WEEK_IN_MONTH_FIELD = DAY_OF_WEEK_IN_MONTH_FIELD
    WEEK_OF_YEAR_FIELD = WEEK_OF_YEAR_FIELD
    WEEK_OF_MONTH_FIELD = WEEK_OF_MONTH_FIELD
    AM_PM_FIELD = AM_PM_FIELD
    HOUR1_FIELD = HOUR1_FIELD
    HOUR0_FIELD = HOUR0_FIELD
    TIMEZONE_FIELD = TIMEZONE_FIELD
    is24Hour = _hour_preference()

    def __init__(self):
        self.calendar = None
        self.numberFormat = None

    def format(self, *arguments):
        if len(arguments) == 1:
            value = arguments[0]
            if isinstance(value, _date_class()):
                return self.format(value, StringBuffer(), FieldPosition(0)).toString()
            return Format.format(self, value)
        value, buffer, position = arguments
        if isinstance(value, _date_class()):
            return self.format_date(value, buffer, position)
        if isinstance(value, (int, float)) and not isinstance(value, bool):
            return self.format_date(_date_class()(int(value)), buffer, position)
        if isinstance(value, Number):
            return self.format_date(_date_class()(int(value.longValue())), buffer, position)
        raise IllegalArgumentException('Cannot format given Object as a Date')

    def format_date(self, date, buffer, position):
        raise _exc('java.lang.AbstractMethodError', 'java.text.DateFormat.format(Date, StringBuffer, FieldPosition)')

    def parse(self, source, *position):
        if position:
            raise _exc('java.lang.AbstractMethodError', 'java.text.DateFormat.parse(String, ParsePosition)')
        cursor = ParsePosition(0)
        result = self.parse(source, cursor)
        if cursor.index == 0:
            raise ParseException('Unparseable date: "%s"' % source, cursor.errorIndex)
        return result

    def parseObject(self, source, *position):
        if not position:
            return Format.parseObject(self, source)
        return self.parse(source, position[0])

    @staticmethod
    def getTimeInstance(*arguments):
        style = int(arguments[0]) if arguments else DEFAULT
        locale = arguments[1] if len(arguments) > 1 else Locale.getDefault(Locale.Category.FORMAT)
        return _get(style, 0, 1, locale)

    @staticmethod
    def getDateInstance(*arguments):
        style = int(arguments[0]) if arguments else DEFAULT
        locale = arguments[1] if len(arguments) > 1 else Locale.getDefault(Locale.Category.FORMAT)
        return _get(0, style, 2, locale)

    @staticmethod
    def getDateTimeInstance(*arguments):
        date_style = int(arguments[0]) if arguments else DEFAULT
        time_style = int(arguments[1]) if len(arguments) > 1 else DEFAULT
        locale = arguments[2] if len(arguments) > 2 else Locale.getDefault(Locale.Category.FORMAT)
        return _get(time_style, date_style, 3, locale)

    @staticmethod
    def getInstance():
        return DateFormat.getDateTimeInstance(SHORT, SHORT)

    @staticmethod
    def getAvailableLocales():
        return Locale.getAvailableLocales()

    @staticmethod
    def set24HourTimePref(value):
        DateFormat.is24Hour = value

    def setCalendar(self, calendar):
        self.calendar = calendar

    def getCalendar(self):
        return self.calendar

    def setNumberFormat(self, number_format):
        self.numberFormat = number_format

    def getNumberFormat(self):
        return self.numberFormat

    def setTimeZone(self, zone):
        self.calendar.setTimeZone(zone)

    def getTimeZone(self):
        return self.calendar.getTimeZone()

    def setLenient(self, lenient):
        self.calendar.setLenient(lenient)

    def isLenient(self):
        return self.calendar.isLenient()

    def hashCode(self):
        return self.numberFormat.hashCode()

    def equals(self, other):
        if self is other:
            return True
        if other is None or type(self) is not type(other):
            return False
        return (self.calendar.getFirstDayOfWeek() == other.calendar.getFirstDayOfWeek()
                and self.calendar.getMinimalDaysInFirstWeek() == other.calendar.getMinimalDaysInFirstWeek()
                and self.calendar.isLenient() == other.calendar.isLenient() and self.calendar.getTimeZone().equals(other.calendar.getTimeZone())
                and self.numberFormat.equals(other.numberFormat))

    def clone(self):
        copy = Format.clone(self)
        copy.calendar = self.calendar.clone()
        copy.numberFormat = self.numberFormat.clone()
        return copy


def _get(time_style, date_style, flags, locale):
    if flags & 1:
        if time_style < 0 or time_style > 3:
            raise IllegalArgumentException('Illegal time style %d' % time_style)
    else:
        time_style = -1
    if flags & 2:
        if date_style < 0 or date_style > 3:
            raise IllegalArgumentException('Illegal date style %d' % date_style)
    else:
        date_style = -1
    return SimpleDateFormat(_styled_pattern(time_style, date_style, locale), locale)


def _time_pattern(style, identifier):
    preference = DateFormat.is24Hour
    if preference is not None and style in (SHORT, MEDIUM):
        skeleton = ('H' if preference else 'h') + ('m' if style == SHORT else 'ms')
        return native_icu_data.best_pattern(identifier, skeleton)
    return native_icu_data.date_pattern(identifier, -1, style)


def _styled_pattern(time_style, date_style, locale):
    identifier = java_locale.icu_identifier(locale)
    if time_style >= 0 and date_style >= 0:
        return native_icu_data.date_pattern(identifier, date_style, -1) + ' ' + _time_pattern(time_style, identifier)
    if time_style >= 0:
        return _time_pattern(time_style, identifier)
    if date_style >= 0:
        return native_icu_data.date_pattern(identifier, date_style, -1)
    raise IllegalArgumentException('No date or time style specified')


def _compile(pattern):
    compiled = []
    length = len(pattern)
    in_quote = False
    quoted = []
    count = 0
    last = -1
    index = 0
    while index < length:
        character = pattern[index]
        if character == "'":
            if index + 1 < length and pattern[index + 1] == "'":
                index += 1
                if count:
                    compiled.append((last, count))
                    last = -1
                    count = 0
                if in_quote:
                    quoted.append("'")
                else:
                    compiled.append((_TEXT, "'"))
                index += 1
                continue
            if not in_quote:
                if count:
                    compiled.append((last, count))
                    last = -1
                    count = 0
                quoted = []
                in_quote = True
            else:
                compiled.append((_TEXT, ''.join(quoted)))
                in_quote = False
            index += 1
            continue
        if in_quote:
            quoted.append(character)
            index += 1
            continue
        if not ('a' <= character <= 'z' or 'A' <= character <= 'Z'):
            if count:
                compiled.append((last, count))
                last = -1
                count = 0
            end = index + 1
            if ord(character) >= 128:
                while end < length:
                    following = pattern[end]
                    if following == "'" or 'a' <= following <= 'z' or 'A' <= following <= 'Z':
                        break
                    end += 1
            compiled.append((_TEXT, pattern[index:end]))
            index = end
            continue
        tag = PATTERN_CHARS.find(character)
        if tag == -1:
            raise IllegalArgumentException("Illegal pattern character '%s'" % character)
        if last == -1 or last == tag:
            last = tag
            count += 1
            index += 1
            continue
        compiled.append((last, count))
        last = tag
        count = 1
        index += 1
    if in_quote:
        raise IllegalArgumentException('Unterminated quote')
    if count:
        compiled.append((last, count))
    return [item for item in compiled if not (item[0] == _TEXT and not item[1])]


def _translate(pattern, source, target):
    result = []
    in_quote = False
    for character in pattern:
        if in_quote:
            if character == "'":
                in_quote = False
        elif character == "'":
            in_quote = True
        elif 'a' <= character <= 'z' or 'A' <= character <= 'Z':
            index = source.find(character)
            if index < 0:
                raise IllegalArgumentException("Illegal pattern  character '%s'" % character)
            if index < len(target):
                character = target[index]
        result.append(character)
    if in_quote:
        raise IllegalArgumentException('Unfinished quote in pattern')
    return ''.join(result)


def _integer_format(locale):
    key = locale.toLanguageTag()
    with _cache_lock:
        found = _number_formats.get(key)
    if found is None:
        found = NumberFormat.getIntegerInstance(locale)
        found.setGroupingUsed(False)
        with _cache_lock:
            _number_formats[key] = found
    return found.clone()


class _CalendarBuilder(object):
    _MAX = java_gregorian.FIELD_COUNT + 1

    def __init__(self):
        self.stamps = [0] * self._MAX
        self.values = [0] * self._MAX
        self.next_stamp = 2
        self.max_field = -1

    def set(self, index, value):
        if index == _BUILDER_ISO_DAY_OF_WEEK:
            index = Calendar.DAY_OF_WEEK
            value = _to_calendar_day(value)
        self.stamps[index] = self.next_stamp
        self.next_stamp += 1
        self.values[index] = value
        if self.max_field < index < java_gregorian.FIELD_COUNT:
            self.max_field = index
        return self

    def add_year(self, value):
        self.values[Calendar.YEAR] += value
        self.values[_BUILDER_WEEK_YEAR] += value
        return self

    def is_set(self, index):
        if index == _BUILDER_ISO_DAY_OF_WEEK:
            index = Calendar.DAY_OF_WEEK
        return self.stamps[index] > 0

    def clear(self, index):
        if index == _BUILDER_ISO_DAY_OF_WEEK:
            index = Calendar.DAY_OF_WEEK
        self.stamps[index] = 0
        self.values[index] = 0
        return self

    def establish(self, calendar):
        week_date = self.is_set(_BUILDER_WEEK_YEAR) and self.stamps[_BUILDER_WEEK_YEAR] > self.stamps[Calendar.YEAR]
        if week_date and not calendar.isWeekDateSupported():
            if not self.is_set(Calendar.YEAR):
                self.set(Calendar.YEAR, self.values[_BUILDER_WEEK_YEAR])
            week_date = False
        calendar.clear()
        for stamp in range(2, self.next_stamp):
            for index in range(self.max_field + 1):
                if self.stamps[index] == stamp:
                    calendar.set(index, self.values[index])
                    break
        if week_date:
            week = self.values[Calendar.WEEK_OF_YEAR] if self.is_set(Calendar.WEEK_OF_YEAR) else 1
            day = self.values[Calendar.DAY_OF_WEEK] if self.is_set(Calendar.DAY_OF_WEEK) else calendar.getFirstDayOfWeek()
            if not 0 < day <= 7 and calendar.isLenient():
                if day >= 8:
                    day -= 1
                    week += day // 7
                    day = day % 7 + 1
                else:
                    while day <= 0:
                        day += 7
                        week -= 1
                day = _to_calendar_day(day)
            calendar.setWeekDate(self.values[_BUILDER_WEEK_YEAR], week, day)
        return calendar


def _to_iso_day(day):
    return 7 if day == Calendar.SUNDAY else day - 1


def _to_calendar_day(day):
    if not 0 < day <= 7:
        return day
    return Calendar.SUNDAY if day == 7 else day + 1


def _region_matches(text, start, other):
    if start < 0 or start + len(other) > len(text):
        return False
    for offset, character in enumerate(other):
        current = text[start + offset]
        if current == character:
            continue
        upper = current.upper()
        other_upper = character.upper()
        if len(upper) == 1 and upper == other_upper:
            continue
        lower = current.lower()
        other_lower = character.lower()
        if len(lower) == 1 and lower == other_lower:
            continue
        return False
    return True


def _int_value(number):
    if isinstance(number, float):
        if number != number:
            return 0
        if number >= 2147483647:
            return 2147483647
        if number <= -2147483648:
            return -2147483648
        return int(number)
    if isinstance(number, int):
        return jcollections._int32(number)
    return int(number.intValue())


@java_class('java.text.SimpleDateFormat')
class SimpleDateFormat(DateFormat):
    def __init__(self, *arguments):
        DateFormat.__init__(self)
        self._zero_digit = None
        self._minus_sign = '-'
        self._following_minus = False
        self._original_number_format = None
        self._original_number_pattern = None
        self._use_symbols = False
        if not arguments:
            locale = Locale.getDefault(Locale.Category.FORMAT)
            self._setup(_styled_pattern(SHORT, SHORT, locale), locale, None)
            return
        pattern = arguments[0]
        if len(arguments) == 1:
            if pattern is None:
                raise _exc('java.lang.NullPointerException')
            self._setup(pattern, Locale.getDefault(Locale.Category.FORMAT), None)
            return
        second = arguments[1]
        if pattern is None or second is None:
            raise _exc('java.lang.NullPointerException')
        if isinstance(second, DateFormatSymbols):
            self._setup(pattern, Locale.getDefault(Locale.Category.FORMAT), second.clone())
            self._use_symbols = True
            return
        self._setup(pattern, second, None)

    def _setup(self, pattern, locale, symbols):
        self.calendar = Calendar.getInstance(TimeZone.getDefault(), locale)
        self._pattern = str(pattern)
        self._symbols = symbols if symbols is not None else cached_date_symbols(locale)
        self._locale = locale
        self._compiled = _compile(self._pattern)
        self.numberFormat = _integer_format(locale)
        self.calendar.setTimeInMillis(int(time.time() * 1000))
        self.calendar.add(Calendar.YEAR, -80)
        self._ambiguous_after(self.calendar.getTime())

    def _ambiguous_after(self, start):
        self._century_start = start
        self.calendar.setTime(start)
        self._century_start_year = self.calendar.get(Calendar.YEAR)

    def set2DigitYearStart(self, start):
        self._ambiguous_after(_date_class()(start.getTime()))

    def get2DigitYearStart(self):
        return self._century_start.clone()

    def _symbols_used(self):
        return self._use_symbols or isinstance(self.calendar, GregorianCalendar) or self._locale is None

    def format_date(self, date, buffer, position):
        position.beginIndex = position.endIndex = 0
        return self._format(date, buffer, position.delegate())

    def _format(self, date, buffer, delegate):
        self.calendar.setTime(date)
        use_symbols = self._symbols_used()
        for tag, count in self._compiled:
            if tag == _TEXT:
                buffer.append(count)
            else:
                self._sub_format(tag, count, delegate, buffer, use_symbols)
        return buffer

    def formatToCharacterIterator(self, value):
        buffer = StringBuffer()
        delegate = AttributeDelegate()
        if isinstance(value, _date_class()):
            self._format(value, buffer, delegate)
        elif isinstance(value, (int, float)) and not isinstance(value, bool):
            self._format(_date_class()(int(value)), buffer, delegate)
        elif isinstance(value, Number):
            self._format(_date_class()(int(value.longValue())), buffer, delegate)
        elif value is None:
            raise _exc('java.lang.NullPointerException', 'formatToCharacterIterator must be passed non-null object')
        else:
            raise IllegalArgumentException('Cannot format given Object as a Date')
        return delegate.iterator(buffer.toString())

    def _sub_format(self, tag, count, delegate, buffer, use_symbols):
        calendar = self.calendar
        maximum = 0x7fffffff
        current = None
        begin = buffer.length()
        field = _TO_CALENDAR[tag]
        if field == _BUILDER_WEEK_YEAR:
            if calendar.isWeekDateSupported():
                value = calendar.getWeekYear()
            else:
                tag = _YEAR
                field = _TO_CALENDAR[tag]
                value = calendar.get(field)
        elif field == _BUILDER_ISO_DAY_OF_WEEK:
            value = _to_iso_day(calendar.get(Calendar.DAY_OF_WEEK))
        else:
            value = calendar.get(field)
        style = Calendar.LONG if count >= 4 else Calendar.SHORT
        if not use_symbols and field != _BUILDER_ISO_DAY_OF_WEEK:
            current = calendar.getDisplayName(field, style, self._locale)
        symbols = self._symbols
        if tag == _ERA:
            if use_symbols and value < len(symbols.eras):
                current = symbols.eras[value]
            if current is None:
                current = ''
        elif tag in (_WEEK_YEAR, _YEAR):
            if isinstance(calendar, GregorianCalendar):
                if count != 2:
                    self._zero_padding(value, count, maximum, buffer)
                else:
                    self._zero_padding(value, 2, 2, buffer)
            elif current is None:
                self._zero_padding(value, 1 if style == Calendar.LONG else count, maximum, buffer)
        elif tag in (_MONTH, _MONTH_STANDALONE):
            current = self._format_month(count, value, maximum, buffer, use_symbols, tag == _MONTH_STANDALONE, field, style)
        elif tag == _HOUR_OF_DAY1:
            if current is None:
                self._zero_padding(calendar.getMaximum(Calendar.HOUR_OF_DAY) + 1 if value == 0 else value, count, maximum, buffer)
        elif tag in (_DAY_OF_WEEK, _STANDALONE_DAY_OF_WEEK):
            current = self._format_weekday(count, value, use_symbols, tag == _STANDALONE_DAY_OF_WEEK)
        elif tag == _AM_PM:
            if use_symbols:
                current = symbols.ampms[value]
        elif tag in (_DAY_PERIOD, _FLEXIBLE_DAY_PERIOD):
            current = ''
        elif tag == _HOUR1:
            if current is None:
                self._zero_padding(calendar.getLeastMaximum(Calendar.HOUR) + 1 if value == 0 else value, count, maximum, buffer)
        elif tag == _ZONE_NAME:
            if current is None:
                buffer.append(self._zone_name(count))
        elif tag == _ZONE_VALUE:
            value = calendar.get(Calendar.ZONE_OFFSET) + calendar.get(Calendar.DST_OFFSET)
            buffer.append(create_gmt_offset_string(count == 4, count >= 4, value))
        elif tag == _ISO_ZONE:
            value = calendar.get(Calendar.ZONE_OFFSET) + calendar.get(Calendar.DST_OFFSET)
            if value == 0:
                buffer.append('Z')
            else:
                value = int(value / 60000)
                if value < 0:
                    buffer.append('-')
                    value = -value
                else:
                    buffer.append('+')
                buffer.append('%02d' % (value // 60))
                if count != 1:
                    if count == 3:
                        buffer.append(':')
                    buffer.append('%02d' % (value % 60))
        elif tag == _MILLISECOND:
            if current is None:
                value = int((value / 1000.0) * 10.0 ** count)
                self._zero_padding(value, count, count, buffer)
        elif current is None:
            self._zero_padding(value, count, maximum, buffer)
        if current is not None:
            buffer.append(current)
        delegate.formatted(_TO_FORMAT_FIELD[tag], _TO_FIELD_ID[tag], _TO_FIELD_ID[tag], begin, buffer.length(), buffer)

    def _zone_name(self, count):
        calendar = self.calendar
        zone = calendar.getTimeZone()
        daylight = calendar.get(Calendar.DST_OFFSET) != 0
        style = TimeZone.SHORT if count < 4 else TimeZone.LONG
        if self._symbols.isZoneStringsSet:
            name = _symbol_zone_name(self._symbols.zone_strings(), zone.getID(), daylight, style)
        else:
            offset = calendar.get(Calendar.ZONE_OFFSET) + calendar.get(Calendar.DST_OFFSET)
            name = localized_name(_canonical(zone.getID()), daylight, style, self._locale, offset)
        if name is not None:
            return name
        return create_gmt_offset_string(True, True, calendar.get(Calendar.ZONE_OFFSET) + calendar.get(Calendar.DST_OFFSET))

    def _format_month(self, count, value, maximum, buffer, use_symbols, standalone, field, style):
        current = None
        symbols = self._symbols
        if use_symbols:
            if count == 4:
                months = symbols.standAloneMonths if standalone else symbols.months
            elif count == 5:
                months = symbols.tinyStandAloneMonths if standalone else symbols.tinyMonths
            elif count == 3:
                months = symbols.shortStandAloneMonths if standalone else symbols.shortMonths
            else:
                months = None
            if months is not None:
                current = months[value]
        elif count >= 3:
            if standalone:
                style |= java_gregorian.STANDALONE_MASK
            current = self.calendar.getDisplayName(field, style, self._locale)
        if current is None:
            self._zero_padding(value + 1, count, maximum, buffer)
        return current

    def _format_weekday(self, count, value, use_symbols, standalone):
        if not use_symbols:
            return None
        symbols = self._symbols
        if count == 4:
            days = symbols.standAloneWeekdays if standalone else symbols.weekdays
        elif count == 5:
            days = symbols.tinyStandAloneWeekdays if standalone else symbols.tinyWeekdays
        else:
            days = symbols.shortStandAloneWeekdays if standalone else symbols.shortWeekdays
        return days[value]

    def _zero(self):
        if isinstance(self.numberFormat, DecimalFormat):
            return self.numberFormat.getDecimalFormatSymbols().getZeroDigit()
        return None

    def _zero_padding(self, value, minimum, maximum, buffer):
        zero = self._zero()
        if zero is not None and value >= 0:
            base = ord(zero)
            if value < 100 and 1 <= minimum <= 2:
                if value < 10:
                    if minimum == 2:
                        buffer.append(zero)
                    buffer.append(chr(base + value))
                else:
                    buffer.append(chr(base + value // 10) + chr(base + value % 10))
                return
            if 1000 <= value < 10000:
                if minimum == 4:
                    buffer.append(''.join(chr(base + int(digit)) for digit in '%04d' % value))
                    return
                if minimum == 2 and maximum == 2:
                    self._zero_padding(value % 100, 2, 2, buffer)
                    return
        self.numberFormat.setMinimumIntegerDigits(minimum)
        self.numberFormat.setMaximumIntegerDigits(maximum)
        self.numberFormat.format(int(value), buffer, FieldPosition(0))

    def parse(self, text, *position):
        if not position:
            return DateFormat.parse(self, text)
        zone = self.getTimeZone()
        try:
            return self._parse(text, position[0])
        finally:
            self.setTimeZone(zone)

    def _check_negative_expression(self):
        number_format = self.numberFormat
        if isinstance(number_format, DecimalFormat) and not number_format.equals(self._original_number_format):
            pattern = number_format.toPattern()
            if pattern != self._original_number_pattern:
                self._following_minus = False
                separator = pattern.find(';')
                if separator > -1:
                    minus = pattern.find('-', separator)
                    if minus > pattern.rfind('0') and minus > pattern.rfind('#'):
                        self._following_minus = True
                        self._minus_sign = number_format.getDecimalFormatSymbols().getMinusSign()
                self._original_number_pattern = pattern
            self._original_number_format = number_format

    def _parse(self, text, cursor):
        self._check_negative_expression()
        units = utf16(text)
        start = cursor.index
        origin = start
        length = len(units)
        ambiguous = [False]
        builder = _CalendarBuilder()
        compiled = self._compiled
        for position, (tag, count) in enumerate(compiled):
            if tag == _TEXT:
                literal = utf16(count)
                for character in literal:
                    if start >= length or units[start] != character:
                        cursor.index = origin
                        cursor.errorIndex = start
                        return None
                    start += 1
                continue
            obey = False
            following_minus = False
            if position + 1 < len(compiled):
                next_tag, next_value = compiled[position + 1]
                if next_tag == _MONTH or next_tag == _MONTH_STANDALONE:
                    obey = next_value <= 2
                else:
                    obey = next_tag in _NUMERIC_TAGS
                if self._following_minus and next_tag == _TEXT and utf16(next_value)[:1] == self._minus_sign:
                    following_minus = True
            start = self._sub_parse(units, start, tag, count, obey, ambiguous, cursor, following_minus, builder)
            if start < 0:
                cursor.index = origin
                return None
        cursor.index = start
        try:
            parsed = builder.establish(self.calendar).getTime()
            if ambiguous[0] and parsed.before(self._century_start):
                parsed = builder.add_year(100).establish(self.calendar).getTime()
        except IllegalArgumentException:
            cursor.errorIndex = start
            cursor.index = origin
            return None
        return parsed

    def _number(self, units, start, count, obey, position):
        if obey:
            if start + count > len(units):
                return None, False
            return self.numberFormat.parse(compose(units[:start + count]), position), True
        return self.numberFormat.parse(compose(units), position), True

    def _sub_parse(self, units, start, tag, count, obey, ambiguous, original, following_minus, builder):
        position = ParsePosition(0)
        position.index = start
        if tag == _WEEK_YEAR and not self.calendar.isWeekDateSupported():
            tag = _YEAR
        field = _TO_CALENDAR[tag]
        while True:
            if position.index >= len(units):
                original.errorIndex = start
                return -1
            if units[position.index] not in ' \t':
                break
            position.index += 1
        actual_start = position.index
        failed = self._sub_parse_value(units, start, tag, count, obey, ambiguous, following_minus, builder, position, field, actual_start)
        if failed >= 0:
            return failed
        original.errorIndex = position.index
        return -1

    def _apply_minus(self, units, value, position, following_minus):
        if following_minus and value < 0 and ((position.index < len(units) and units[position.index] != self._minus_sign)
                                               or (position.index == len(units) and units[position.index - 1] == self._minus_sign)):
            position.index -= 1
            return -value
        return value

    def _sub_parse_value(self, units, start, tag, count, obey, ambiguous, following_minus, builder, position, field, actual_start):
        calendar = self.calendar
        value = 0
        if tag in (_HOUR_OF_DAY1, _HOUR1, _YEAR, _WEEK_YEAR) or (tag in (_MONTH, _MONTH_STANDALONE) and count <= 2):
            number, ok = self._number(units, start, count, obey, position)
            if not ok:
                return -1
            if number is None:
                if tag != _YEAR or isinstance(calendar, GregorianCalendar):
                    return -1
            else:
                value = self._apply_minus(units, _int_value(number), position, following_minus)
        use_symbols = self._symbols_used()
        symbols = self._symbols
        if tag == _ERA:
            if use_symbols:
                index = _match_string(units, start, Calendar.ERA, symbols.eras, builder)
            else:
                index = _match_map(units, start, field, calendar.getDisplayNames(field, Calendar.ALL_STYLES, self._locale), builder)
            return index if index > 0 else -1
        if tag in (_WEEK_YEAR, _YEAR):
            if count <= 2 and position.index - actual_start == 2 and units[actual_start].isdigit() and units[actual_start + 1].isdigit():
                ambiguous_year = self._century_start_year % 100
                ambiguous[0] = value == ambiguous_year
                value += (self._century_start_year // 100) * 100 + (100 if value < ambiguous_year else 0)
            builder.set(field, value)
            return position.index
        if tag in (_MONTH, _MONTH_STANDALONE):
            index = self._parse_month(units, count, value, start, field, position, use_symbols, tag == _MONTH_STANDALONE, builder)
            return index if index > 0 else -1
        if tag == _HOUR_OF_DAY1:
            if not self.isLenient() and not 1 <= value <= 24:
                return -1
            if value == calendar.getMaximum(Calendar.HOUR_OF_DAY) + 1:
                value = 0
            builder.set(Calendar.HOUR_OF_DAY, value)
            return position.index
        if tag in (_DAY_OF_WEEK, _STANDALONE_DAY_OF_WEEK):
            index = self._parse_weekday(units, start, field, use_symbols, tag == _STANDALONE_DAY_OF_WEEK, builder)
            return index if index > 0 else -1
        if tag == _AM_PM:
            if use_symbols:
                index = _match_string(units, start, Calendar.AM_PM, symbols.ampms, builder)
            else:
                index = _match_map(units, start, field, calendar.getDisplayNames(field, Calendar.ALL_STYLES, self._locale), builder)
            return index if index > 0 else -1
        if tag == _HOUR1:
            if not self.isLenient() and not 1 <= value <= 12:
                return -1
            if value == calendar.getLeastMaximum(Calendar.HOUR) + 1:
                value = 0
            builder.set(Calendar.HOUR, value)
            return position.index
        if tag in (_ZONE_NAME, _ZONE_VALUE):
            return self._parse_zone(units, start, position, builder)
        if tag == _ISO_ZONE:
            if len(units) - position.index <= 0:
                return -1
            character = units[position.index]
            if character == 'Z':
                builder.set(Calendar.ZONE_OFFSET, 0).set(Calendar.DST_OFFSET, 0)
                position.index += 1
                return position.index
            if character == '+':
                sign = 1
            elif character == '-':
                sign = -1
            else:
                position.index += 1
                return -1
            position.index += 1
            index = _numeric_zone(units, position.index, sign, count, builder)
            if index > 0:
                return index
            position.index = -index
            return -1
        if tag in (_DAY_PERIOD, _FLEXIBLE_DAY_PERIOD):
            return -1
        number, ok = self._number(units, start, count, obey, position)
        if not ok or number is None:
            return -1
        value = self._apply_minus(units, _int_value(number), position, following_minus)
        builder.set(field, value)
        return position.index

    def _parse_zone(self, units, start, position, builder):
        if position.index >= len(units):
            return -1
        character = units[position.index]
        sign = 1 if character == '+' else (-1 if character == '-' else 0)
        if sign == 0:
            if character in 'Gg' and len(units) - start >= len(_GMT) and _region_matches(units, start, _GMT):
                position.index = start + len(_GMT)
                if len(units) - position.index > 0:
                    character = units[position.index]
                    sign = 1 if character == '+' else (-1 if character == '-' else 0)
                if sign == 0:
                    builder.set(Calendar.ZONE_OFFSET, 0).set(Calendar.DST_OFFSET, 0)
                    return position.index
                position.index += 1
                index = _numeric_zone(units, position.index, sign, 0, builder)
                if index > 0:
                    return index
                position.index = -index
                return -1
            index = self._parse_zone_name(units, position.index, builder)
            if index > 0:
                return index
            position.index = -index
            return -1
        position.index += 1
        index = _numeric_zone(units, position.index, sign, 0, builder)
        if index > 0:
            return index
        position.index = -index
        return -1

    def _parse_zone_name(self, units, start, builder):
        rows = self._symbols.zone_strings()
        current = self.getTimeZone()
        found = None
        name_index = -1
        same_name = False
        for identifier in (current.getID(), TimeZone.getDefault().getID()):
            for row in rows:
                if row[0] == identifier:
                    name_index = _match_zone(units, start, row)
                    if name_index > 0:
                        found = row
                    break
            if found is not None:
                break
        if found is None:
            for row in rows:
                name_index = _match_zone(units, start, row)
                if name_index > 0:
                    found = row
                    break
        if found is None:
            return -start
        if name_index <= 2:
            same_name = found[name_index].lower() == found[name_index + 2].lower()
        zone = TimeZone.getTimeZone(found[0])
        if not zone.equals(current):
            self.setTimeZone(zone)
        saving = zone.getDSTSavings() if name_index >= 3 else 0
        if not (same_name or (name_index >= 3 and saving == 0)):
            builder.clear(Calendar.ZONE_OFFSET).set(Calendar.DST_OFFSET, saving)
        return start + len(utf16(found[name_index]))

    def _parse_month(self, units, count, value, start, field, position, use_symbols, standalone, builder):
        if count <= 2:
            builder.set(Calendar.MONTH, value - 1)
            return position.index
        symbols = self._symbols
        if use_symbols:
            index = _match_string(units, start, Calendar.MONTH, symbols.standAloneMonths if standalone else symbols.months, builder)
            if index > 0:
                return index
            return _match_string(units, start, Calendar.MONTH, symbols.shortStandAloneMonths if standalone else symbols.shortMonths, builder)
        style = Calendar.ALL_STYLES
        return _match_map(units, start, field, self.calendar.getDisplayNames(field, style, self._locale), builder)

    def _parse_weekday(self, units, start, field, use_symbols, standalone, builder):
        symbols = self._symbols
        if use_symbols:
            index = _match_string(units, start, Calendar.DAY_OF_WEEK, symbols.standAloneWeekdays if standalone else symbols.weekdays, builder)
            if index > 0:
                return index
            return _match_string(units, start, Calendar.DAY_OF_WEEK, symbols.shortStandAloneWeekdays if standalone else symbols.shortWeekdays, builder)
        return _match_map(units, start, field, self.calendar.getDisplayNames(field, Calendar.ALL_STYLES, self._locale), builder)

    def toPattern(self):
        return self._pattern

    def toLocalizedPattern(self):
        return _translate(self._pattern, PATTERN_CHARS, self._symbols.getLocalPatternChars())

    def applyPattern(self, pattern):
        if pattern is None:
            raise _exc('java.lang.NullPointerException')
        self._compiled = _compile(str(pattern))
        self._pattern = str(pattern)

    def applyLocalizedPattern(self, pattern):
        translated = _translate(str(pattern), self._symbols.getLocalPatternChars(), PATTERN_CHARS)
        self._compiled = _compile(translated)
        self._pattern = translated

    def getDateFormatSymbols(self):
        return self._symbols.clone()

    def setDateFormatSymbols(self, symbols):
        self._symbols = symbols.clone()
        self._use_symbols = True

    def clone(self):
        copy = DateFormat.clone(self)
        copy._symbols = self._symbols.clone()
        return copy

    def hashCode(self):
        return jcollections.jhash(self._pattern)

    def equals(self, other):
        if not DateFormat.equals(self, other):
            return False
        return self._pattern == other._pattern and self._symbols.equals(other._symbols)


def _canonical(identifier):
    try:
        aliases = native_icu_data.zone_aliases(identifier)
    except (OSError, native_icu_data.native_icu.ICUError):
        return identifier
    return aliases[0] if aliases and '/' in aliases[0] and '/' in identifier else identifier


def _symbol_zone_name(rows, identifier, daylight, style):
    for row in rows:
        if row[0] == identifier:
            if style == TimeZone.SHORT:
                return row[4] if daylight else row[2]
            return row[3] if daylight else row[1]
    return None


def _match_zone(units, start, row):
    for index in range(1, 5):
        name = utf16(row[index])
        if _region_matches(units, start, name):
            return index
    return -1


def _match_string(units, start, field, data, builder):
    index = 1 if field == Calendar.DAY_OF_WEEK else 0
    best_length = 0
    best = -1
    while index < len(data):
        candidate = utf16(data[index])
        length = len(candidate)
        if length > best_length and _region_matches(units, start, candidate):
            best = index
            best_length = length
        if length and candidate[-1] == '.' and length - 1 > best_length and _region_matches(units, start, candidate[:-1]):
            best = index
            best_length = length - 1
        index += 1
    if best >= 0:
        builder.set(field, best)
        return start + best_length
    return -start


def _match_map(units, start, field, names, builder):
    if names is None:
        return -start
    best = None
    best_length = 0
    for entry in names.entrySet():
        candidate = utf16(entry.getKey())
        if len(candidate) > best_length and _region_matches(units, start, candidate):
            best = entry.getValue()
            best_length = len(candidate)
    if best is not None:
        builder.set(field, int(best))
        return start + best_length
    return -start


def _numeric_zone(units, start, sign, count, builder):
    index = start
    try:
        character = units[index]
        index += 1
        if not '0' <= character <= '9':
            return 1 - index
        hours = ord(character) - 48
        character = units[index]
        index += 1
        if '0' <= character <= '9':
            hours = hours * 10 + ord(character) - 48
        else:
            index -= 1
        if hours > 23:
            return 1 - index
        minutes = 0
        if count != 1:
            character = units[index]
            index += 1
            if character == ':':
                character = units[index]
                index += 1
            if not '0' <= character <= '9':
                return 1 - index
            minutes = ord(character) - 48
            character = units[index]
            index += 1
            if not '0' <= character <= '9':
                return 1 - index
            minutes = minutes * 10 + ord(character) - 48
            if minutes > 59:
                return 1 - index
        minutes += hours * 60
        builder.set(Calendar.ZONE_OFFSET, minutes * _MILLIS_PER_MINUTE * sign).set(Calendar.DST_OFFSET, 0)
        return index
    except IndexError:
        return 1 - index
