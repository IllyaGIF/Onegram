import bisect
import os
import re
import struct
import threading
import time

from onegram import jcollections, jvm
from onegram.emulation import java_civil
from onegram.emulation.java_io import Serializable
from onegram.emulation.java_lang_core import Cloneable, String
from onegram.jvm import java_class

SHORT = 0
LONG = 1
_HOUR = 3600000
_DAY = 86400000
_STATIC_MONTH_LENGTH = (31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31)
_CUSTOM = re.compile(r'^GMT([-+])(\d{1,2})(:?(\d\d))?$')
_LAST_GENERATED_YEAR = 2037


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _now():
    return int(time.time() * 1000)


def _zone_paths():
    import zoneinfo
    return [path for path in zoneinfo.TZPATH if os.path.isdir(path)]


def _zone_data(identifier):
    if not identifier or identifier.startswith('/') or '..' in identifier.split('/') or '\x00' in identifier:
        return None
    for directory in _zone_paths():
        path = os.path.join(directory, identifier)
        if os.path.isfile(path):
            try:
                with open(path, 'rb') as handle:
                    data = handle.read()
            except OSError:
                continue
            if data[:4] == b'TZif':
                return data
    try:
        from onegram import package_resources
        package = 'tzdata.zoneinfo.' + '.'.join(identifier.split('/')[:-1]) if '/' in identifier else 'tzdata.zoneinfo'
        data = package_resources.root(package.rstrip('.')).joinpath(identifier.split('/')[-1]).read_bytes()
        return data if data[:4] == b'TZif' else None
    except (ImportError, ModuleNotFoundError, FileNotFoundError, OSError, TypeError, ValueError):
        return None


def _alias_data(identifier):
    from onegram.emulation import native_icu_data
    if '/' not in identifier:
        return None
    try:
        aliases = native_icu_data.zone_aliases(identifier)
    except (OSError, native_icu_data.native_icu.ICUError):
        return None
    for alias in aliases:
        data = _zone_data(alias)
        if data is not None:
            return data
    return None


def _parse_tzif(data):
    version = data[4:5]
    counts = struct.unpack('>6l', data[20:44])
    utc_count, standard_count, leap_count, transition_count, type_count, character_count = counts
    offset = 44
    width = 4
    if version >= b'2':
        offset += transition_count * 5 + type_count * 6 + character_count + leap_count * 8 + standard_count + utc_count
        utc_count, standard_count, leap_count, transition_count, type_count, character_count = struct.unpack('>6l', data[offset + 20:offset + 44])
        offset += 44
        width = 8
    transitions = list(struct.unpack('>%d%s' % (transition_count, 'q' if width == 8 else 'l'), data[offset:offset + transition_count * width]))
    offset += transition_count * width
    indexes = list(data[offset:offset + transition_count])
    offset += transition_count
    types = []
    for index in range(type_count):
        utoff, isdst, _abbreviation = struct.unpack('>lBB', data[offset + index * 6:offset + index * 6 + 6])
        types.append((utoff, isdst))
    offset += type_count * 6 + character_count + leap_count * (width + 4) + standard_count + utc_count
    footer = None
    if version >= b'2' and data[offset:offset + 1] == b'\n':
        end = data.find(b'\n', offset + 1)
        if end != -1:
            footer = data[offset + 1:end].decode('ascii', 'replace') or None
    return transitions, indexes, types, footer


def _posix_offset(text, position):
    sign = 1
    if position < len(text) and text[position] in '+-':
        sign = -1 if text[position] == '-' else 1
        position += 1
    match = re.match(r'(\d{1,3})(?::(\d{1,2}))?(?::(\d{1,2}))?', text[position:])
    if match is None:
        raise ValueError(text)
    seconds = int(match.group(1)) * 3600 + int(match.group(2) or 0) * 60 + int(match.group(3) or 0)
    return sign * seconds, position + match.end()


def _posix_name(text, position):
    if position < len(text) and text[position] == '<':
        end = text.index('>', position)
        return text[position + 1:end], end + 1
    match = re.match(r'[A-Za-z]{3,}', text[position:])
    if match is None:
        raise ValueError(text)
    return match.group(0), position + match.end()


def _posix_rule(text):
    _std_name, position = _posix_name(text, 0)
    std_offset, position = _posix_offset(text, position)
    std_offset = -std_offset
    if position >= len(text):
        return std_offset, None
    _dst_name, position = _posix_name(text, position)
    dst_offset = std_offset + 3600
    if position < len(text) and text[position] != ',':
        dst_offset, position = _posix_offset(text, position)
        dst_offset = -dst_offset
    if position >= len(text) or text[position] != ',':
        return std_offset, None
    start, end = text[position + 1:].split(',', 1)
    return std_offset, (dst_offset, _posix_date(start), _posix_date(end))


def _posix_date(text):
    rule, _, moment = text.partition('/')
    seconds = 7200
    if moment:
        seconds, _end = _posix_offset(moment, 0)
    if rule.startswith('M'):
        month, week, day = (int(value) for value in rule[1:].split('.'))
        return ('M', month, week, day, seconds)
    if rule.startswith('J'):
        return ('J', int(rule[1:]), seconds)
    return ('D', int(rule), seconds)


def _posix_transition_day(rule, year):
    if rule[0] == 'M':
        _kind, month, week, day, _seconds = rule
        first = java_civil.gregorian_days(year, month, 1)
        first_weekday = (java_civil.day_of_week(first) - 1)
        delta = (day - first_weekday) % 7
        candidate = first + delta + (week - 1) * 7
        length = (java_civil.gregorian_days(year + (month == 12), month % 12 + 1, 1) - first)
        while candidate - first >= length:
            candidate -= 7
        return candidate
    if rule[0] == 'J':
        number = rule[1]
        day = java_civil.gregorian_days(year, 1, 1) + number - 1
        if java_civil.is_gregorian_leap(year) and number >= 60:
            day += 1
        return day
    return java_civil.gregorian_days(year, 1, 1) + rule[1]


def _extend_with_rule(transitions, indexes, types, footer):
    if footer is None:
        return transitions, indexes, types
    try:
        std_offset, daylight = _posix_rule(footer)
    except (ValueError, IndexError):
        return transitions, indexes, types
    if daylight is None:
        return transitions, indexes, types
    dst_offset, start, end = daylight

    def type_index(utoff, isdst):
        for index, (offset, flag) in enumerate(types):
            if offset == utoff and bool(flag) == isdst:
                return index
        types.append((utoff, 1 if isdst else 0))
        return len(types) - 1

    std_index = type_index(std_offset, False)
    dst_index = type_index(dst_offset, True)
    last = transitions[-1] if transitions else -(1 << 62)
    first_year = java_civil.gregorian_date(last // 86400)[0] if last > 0 else 1970
    generated = []
    for year in range(first_year, _LAST_GENERATED_YEAR + 1):
        start_moment = _posix_transition_day(start, year) * 86400 + start[-1] - std_offset
        end_moment = _posix_transition_day(end, year) * 86400 + end[-1] - dst_offset
        generated.append((start_moment, dst_index))
        generated.append((end_moment, std_index))
    generated.sort()
    for moment, index in generated:
        if moment > last:
            transitions.append(moment)
            indexes.append(index)
    return transitions, indexes, types


def create_gmt_offset_string(include_gmt, include_separator, offset_millis):
    minutes = int(offset_millis / 60000)
    sign = '+'
    if minutes < 0:
        sign = '-'
        minutes = -minutes
    return '%s%s%02d%s%02d' % ('GMT' if include_gmt else '', sign, minutes // 60, ':' if include_separator else '', minutes % 60)


_default_lock = threading.RLock()
_default_zone = [None]


def _system_zone_id():
    from onegram.emulation import native_locale
    identifier = native_locale.system_time_zone()
    if identifier:
        return identifier
    identifier = os.environ.get('TZ')
    if identifier and _zone_data(identifier.lstrip(':')) is not None:
        return identifier.lstrip(':')
    try:
        target = os.path.realpath('/etc/localtime')
        for directory in _zone_paths():
            directory = os.path.realpath(directory)
            if target.startswith(directory + os.sep):
                return target[len(directory) + 1:]
    except OSError:
        pass
    try:
        from onegram.emulation import native_icu_data
        return native_icu_data.default_zone()
    except OSError:
        return 'GMT'


@java_class('java.util.TimeZone')
class TimeZone(Serializable, Cloneable):
    SHORT = SHORT
    LONG = LONG

    def __init__(self, *arguments):
        self._id = None

    @staticmethod
    def getDefault():
        with _default_lock:
            if _default_zone[0] is None:
                _default_zone[0] = TimeZone.getTimeZone(_system_zone_id())
            return _default_zone[0].clone()

    @staticmethod
    def setDefault(zone):
        with _default_lock:
            _default_zone[0] = None if zone is None else zone.clone()

    @staticmethod
    def getTimeZone(identifier):
        if identifier is None:
            raise _exc('java.lang.NullPointerException', 'id == null')
        if not isinstance(identifier, str):
            return TimeZone.getTimeZone(identifier.getId())
        if identifier == 'GMT':
            return SimpleTimeZone(0, 'GMT')
        if identifier == 'UTC':
            return SimpleTimeZone(0, 'UTC')
        zone = ZoneInfo.make(identifier)
        if zone is None and len(identifier) > 3 and identifier.startswith('GMT'):
            zone = _custom_zone(identifier)
        return zone if zone is not None else SimpleTimeZone(0, 'GMT')

    @staticmethod
    def getAvailableIDs(*offset):
        identifiers = ZoneInfo.identifiers()
        if offset:
            wanted = int(offset[0])
            identifiers = [identifier for identifier in identifiers if ZoneInfo.make(identifier).getRawOffset() == wanted]
        return jvm.array_type('java.lang.String')(identifiers)

    def getID(self):
        return self._id

    def setID(self, identifier):
        if identifier is None:
            raise _exc('java.lang.NullPointerException')
        self._id = identifier

    def getDisplayName(self, *arguments):
        from onegram.emulation.java_locale import Locale
        if not arguments:
            daylight, style, locale = False, LONG, Locale.getDefault(Locale.Category.DISPLAY)
        elif len(arguments) == 1:
            daylight, style, locale = False, LONG, arguments[0]
        elif len(arguments) == 2:
            daylight, style, locale = bool(arguments[0]), int(arguments[1]), Locale.getDefault(Locale.Category.DISPLAY)
        else:
            daylight, style, locale = bool(arguments[0]), int(arguments[1]), arguments[2]
        if style not in (SHORT, LONG):
            raise _exc('java.lang.IllegalArgumentException', 'Bad style: %d' % style)
        offset = self.getRawOffset() + (self.getDSTSavings() if daylight else 0)
        name = localized_name(self.getID(), daylight, style, locale, offset)
        return name if name is not None else create_gmt_offset_string(True, True, offset)

    def getOffset(self, *arguments):
        if len(arguments) == 1:
            from onegram.emulation.java_util import Date
            if self.inDaylightTime(Date(int(arguments[0]))):
                return self.getRawOffset() + self.getDSTSavings()
            return self.getRawOffset()
        raise _exc('java.lang.AbstractMethodError', 'java.util.TimeZone.getOffset')

    def offsets_at(self, millis, offsets):
        from onegram.emulation.java_util import Date
        raw = self.getRawOffset()
        dst = self.getDSTSavings() if self.inDaylightTime(Date(int(millis))) else 0
        offsets[0] = raw
        offsets[1] = dst
        return raw + dst

    def getDSTSavings(self):
        return _HOUR if self.useDaylightTime() else 0

    def observesDaylightTime(self):
        from onegram.emulation.java_util import Date
        return self.useDaylightTime() or self.inDaylightTime(Date(_now()))

    def hasSameRules(self, other):
        return other is not None and self.getRawOffset() == other.getRawOffset() and self.useDaylightTime() == other.useDaylightTime()

    def toZoneId(self):
        identifier = self.getID()
        zone_id = jvm.require_class('java.time.ZoneId')._python_class
        if identifier == 'EST':
            return zone_id.of('-05:00')
        if identifier == 'MST':
            return zone_id.of('-07:00')
        if identifier == 'HST':
            return zone_id.of('-10:00')
        return zone_id.of(identifier, zone_id.SHORT_IDS)

    def clone(self):
        copy = type(self).__new__(type(self))
        copy.__dict__.update(self.__dict__)
        return copy


def _custom_zone(identifier):
    match = _CUSTOM.match(identifier)
    if match is None:
        return None
    hours = int(match.group(2))
    minutes = int(match.group(4) or 0)
    if hours > 23 or minutes > 59:
        return None
    raw = (hours * 3600 + minutes * 60) * 1000
    if match.group(1) == '-':
        raw = -raw
    return SimpleTimeZone(raw, 'GMT%s%02d:%02d' % (match.group(1), hours, minutes))


def localized_name(identifier, daylight, style, locale, offset):
    from onegram.emulation import java_locale, native_icu_data
    if identifier is None:
        return None
    short = style == SHORT
    try:
        code = java_locale.icu_identifier(locale)
        name = native_icu_data.zone_display_name(identifier, daylight, short, code)
        zero = native_icu_data.zone_display_name('Etc/GMT', True, True, code)
        fallback = native_icu_data.zone_display_name(create_gmt_offset_string(True, True, offset), False, short, code) if offset else zero
    except OSError:
        return None
    if not name:
        return None
    if offset and (name == fallback or name == zero):
        return None
    if not offset and daylight and name == zero and not native_icu_data.zone_display_name(identifier, False, short, code) == zero:
        return None
    return name


@java_class('java.util.SimpleTimeZone')
class SimpleTimeZone(TimeZone):
    WALL_TIME = 0
    STANDARD_TIME = 1
    UTC_TIME = 2
    _DOM_MODE = 1
    _DOW_IN_MONTH_MODE = 2
    _DOW_GE_DOM_MODE = 3
    _DOW_LE_DOM_MODE = 4

    def __init__(self, raw_offset, identifier, *rules):
        TimeZone.__init__(self)
        self.setID(identifier)
        self._raw = int(raw_offset)
        self._start_month = self._start_day = self._start_day_of_week = self._start_time = 0
        self._end_month = self._end_day = self._end_day_of_week = self._end_time = 0
        self._start_time_mode = self._end_time_mode = SimpleTimeZone.WALL_TIME
        self._start_mode = self._end_mode = 0
        self._start_year = 0
        self._use_daylight = False
        self._dst_savings = _HOUR
        if not rules:
            return
        values = [int(value) for value in rules]
        if len(values) in (8, 9):
            start_month, start_day, start_day_of_week, start_time, end_month, end_day, end_day_of_week, end_time = values[:8]
            start_mode = end_mode = SimpleTimeZone.WALL_TIME
            savings = values[8] if len(values) == 9 else _HOUR
        elif len(values) == 11:
            (start_month, start_day, start_day_of_week, start_time, start_mode, end_month, end_day, end_day_of_week, end_time, end_mode,
             savings) = values
        else:
            raise _exc('java.lang.IllegalArgumentException')
        self._start_month, self._start_day, self._start_day_of_week, self._start_time = start_month, start_day, start_day_of_week, start_time
        self._start_time_mode = start_mode
        self._end_month, self._end_day, self._end_day_of_week, self._end_time = end_month, end_day, end_day_of_week, end_time
        self._end_time_mode = end_mode
        self._dst_savings = savings
        self._decode_rules()
        if savings <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'Illegal daylight saving value: %d' % savings)

    def _decode_rules(self):
        self._decode_start()
        self._decode_end()

    def _decode_start(self):
        self._use_daylight = self._start_day != 0 and self._end_day != 0
        if self._start_day == 0:
            return
        if not 0 <= self._start_month <= 11:
            raise _exc('java.lang.IllegalArgumentException', 'Illegal start month %d' % self._start_month)
        if self._start_time < 0 or self._start_time > _DAY:
            raise _exc('java.lang.IllegalArgumentException', 'Illegal start time %d' % self._start_time)
        if self._start_day_of_week == 0:
            self._start_mode = SimpleTimeZone._DOM_MODE
        else:
            if self._start_day_of_week > 0:
                self._start_mode = SimpleTimeZone._DOW_IN_MONTH_MODE
            else:
                self._start_day_of_week = -self._start_day_of_week
                if self._start_day > 0:
                    self._start_mode = SimpleTimeZone._DOW_GE_DOM_MODE
                else:
                    self._start_day = -self._start_day
                    self._start_mode = SimpleTimeZone._DOW_LE_DOM_MODE
            if self._start_day_of_week > 7:
                raise _exc('java.lang.IllegalArgumentException', 'Illegal start day of week %d' % self._start_day_of_week)
        if self._start_mode == SimpleTimeZone._DOW_IN_MONTH_MODE:
            if self._start_day < -5 or self._start_day > 5:
                raise _exc('java.lang.IllegalArgumentException', 'Illegal start day of week in month %d' % self._start_day)
        elif self._start_day < 1 or self._start_day > _STATIC_MONTH_LENGTH[self._start_month]:
            raise _exc('java.lang.IllegalArgumentException', 'Illegal start day %d' % self._start_day)

    def _decode_end(self):
        self._use_daylight = self._start_day != 0 and self._end_day != 0
        if self._end_day == 0:
            return
        if not 0 <= self._end_month <= 11:
            raise _exc('java.lang.IllegalArgumentException', 'Illegal end month %d' % self._end_month)
        if self._end_time < 0 or self._end_time > _DAY:
            raise _exc('java.lang.IllegalArgumentException', 'Illegal end time %d' % self._end_time)
        if self._end_day_of_week == 0:
            self._end_mode = SimpleTimeZone._DOM_MODE
        else:
            if self._end_day_of_week > 0:
                self._end_mode = SimpleTimeZone._DOW_IN_MONTH_MODE
            else:
                self._end_day_of_week = -self._end_day_of_week
                if self._end_day > 0:
                    self._end_mode = SimpleTimeZone._DOW_GE_DOM_MODE
                else:
                    self._end_day = -self._end_day
                    self._end_mode = SimpleTimeZone._DOW_LE_DOM_MODE
            if self._end_day_of_week > 7:
                raise _exc('java.lang.IllegalArgumentException', 'Illegal end day of week %d' % self._end_day_of_week)
        if self._end_mode == SimpleTimeZone._DOW_IN_MONTH_MODE:
            if self._end_day < -5 or self._end_day > 5:
                raise _exc('java.lang.IllegalArgumentException', 'Illegal end day of week in month %d' % self._end_day)
        elif self._end_day < 1 or self._end_day > _STATIC_MONTH_LENGTH[self._end_month]:
            raise _exc('java.lang.IllegalArgumentException', 'Illegal end day %d' % self._end_day)

    def setStartYear(self, year):
        self._start_year = int(year)

    def setStartRule(self, month, day, *rest):
        if len(rest) == 1:
            self.setStartRule(month, day, 0, rest[0])
            return
        if len(rest) == 3:
            day_of_week, moment, after = rest
            if after:
                self.setStartRule(month, day, -int(day_of_week), moment)
            else:
                self.setStartRule(month, -int(day), -int(day_of_week), moment)
            return
        day_of_week, moment = rest
        self._start_month = int(month)
        self._start_day = int(day)
        self._start_day_of_week = int(day_of_week)
        self._start_time = int(moment)
        self._start_time_mode = SimpleTimeZone.WALL_TIME
        self._decode_start()

    def setEndRule(self, month, day, *rest):
        if len(rest) == 1:
            self.setEndRule(month, day, 0, rest[0])
            return
        if len(rest) == 3:
            day_of_week, moment, after = rest
            if after:
                self.setEndRule(month, day, -int(day_of_week), moment)
            else:
                self.setEndRule(month, -int(day), -int(day_of_week), moment)
            return
        day_of_week, moment = rest
        self._end_month = int(month)
        self._end_day = int(day)
        self._end_day_of_week = int(day_of_week)
        self._end_time = int(moment)
        self._end_time_mode = SimpleTimeZone.WALL_TIME
        self._decode_end()

    @staticmethod
    def _calendar(moment):
        return (java_civil.julian_days, java_civil.julian_date) if moment < java_civil.GREGORIAN_CUTOVER else \
            (java_civil.gregorian_days, java_civil.gregorian_date)

    def _transition(self, calendar, mode, year, month, day, day_of_week, time_of_day):
        to_days, _to_date = calendar
        if mode == SimpleTimeZone._DOM_MODE:
            fixed = to_days(year, month + 1, day)
        elif mode == SimpleTimeZone._DOW_IN_MONTH_MODE:
            fixed = to_days(year, month + 1, 1)
            if day < 0:
                fixed = to_days(year, month + 2, 1) - 1
            fixed = _nth_day_of_week(day, day_of_week, fixed)
        elif mode == SimpleTimeZone._DOW_GE_DOM_MODE:
            fixed = _nth_day_of_week(1, day_of_week, to_days(year, month + 1, day))
        else:
            fixed = _nth_day_of_week(-1, day_of_week, to_days(year, month + 1, day))
        return fixed * _DAY + time_of_day

    def _start(self, calendar, year):
        moment = self._start_time
        if self._start_time_mode != SimpleTimeZone.UTC_TIME:
            moment -= self._raw
        return self._transition(calendar, self._start_mode, year, self._start_month, self._start_day, self._start_day_of_week, moment)

    def _end(self, calendar, year):
        moment = self._end_time
        if self._end_time_mode != SimpleTimeZone.UTC_TIME:
            moment -= self._raw
        if self._end_time_mode == SimpleTimeZone.WALL_TIME:
            moment -= self._dst_savings
        return self._transition(calendar, self._end_mode, year, self._end_month, self._end_day, self._end_day_of_week, moment)

    def _offset_for(self, calendar, year, moment):
        start = self._start(calendar, year)
        end = self._end(calendar, year)
        offset = self._raw
        if start <= end:
            if start <= moment < end:
                offset += self._dst_savings
        elif moment < end:
            if moment >= self._start(calendar, year - 1):
                offset += self._dst_savings
        elif moment >= start:
            if moment < self._end(calendar, year + 1):
                offset += self._dst_savings
        return offset

    def getOffset(self, *arguments):
        if len(arguments) == 1:
            moment = int(arguments[0])
            if not self._use_daylight:
                return self._raw
            calendar = self._calendar(moment)
            year = calendar[1]((moment + self._raw) // _DAY)[0]
            if year < self._start_year:
                return self._raw
            return self._offset_for(calendar, year, moment)
        era, year, month, day, day_of_week, millis = (int(value) for value in arguments)
        if era not in (0, 1):
            raise _exc('java.lang.IllegalArgumentException', 'Illegal era %d' % era)
        normalized = year if era == 1 else 1 - year
        if normalized >= 292278994:
            normalized = 2800 + normalized % 2800
        elif normalized <= -292269054:
            normalized = normalized % 28
        calendar = (java_civil.gregorian_days, java_civil.gregorian_date)
        days = java_civil.gregorian_days(normalized, month + 1, day)
        moment = days * _DAY + millis - self._raw
        valid_date = java_civil.gregorian_date(days)
        if moment < java_civil.GREGORIAN_CUTOVER:
            calendar = (java_civil.julian_days, java_civil.julian_date)
            days = java_civil.julian_days(normalized, month + 1, day)
            moment = days * _DAY + millis - self._raw
            valid_date = java_civil.julian_date(days)
        if valid_date != (normalized, month + 1, day) or not 1 <= day_of_week <= 7 or not 0 <= millis < _DAY:
            raise _exc('java.lang.IllegalArgumentException')
        if not self._use_daylight or year < self._start_year or era != 1:
            return self._raw
        return self._offset_for(calendar, normalized, moment)

    def inDaylightTime(self, date):
        return self.getOffset(date.getTime()) != self._raw

    def offsets_at(self, millis, offsets):
        total = self.getOffset(int(millis))
        offsets[0] = self._raw
        offsets[1] = total - self._raw
        return total

    def getRawOffset(self):
        return self._raw

    def setRawOffset(self, offset):
        self._raw = int(offset)

    def setDSTSavings(self, millis):
        if int(millis) <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'Illegal daylight saving value: %d' % int(millis))
        self._dst_savings = int(millis)

    def getDSTSavings(self):
        return self._dst_savings if self._use_daylight else 0

    def useDaylightTime(self):
        return self._use_daylight

    def observesDaylightTime(self):
        return self.useDaylightTime()

    def hasSameRules(self, other):
        if self is other:
            return True
        if not isinstance(other, SimpleTimeZone):
            return False
        if self._raw != other._raw or self._use_daylight != other._use_daylight:
            return False
        if not self._use_daylight:
            return True
        names = ('_dst_savings', '_start_mode', '_start_month', '_start_day', '_start_day_of_week', '_start_time', '_start_time_mode', '_end_mode',
                 '_end_month', '_end_day', '_end_day_of_week', '_end_time', '_end_time_mode', '_start_year')
        return all(getattr(self, name) == getattr(other, name) for name in names)

    def equals(self, other):
        return self is other or (isinstance(other, SimpleTimeZone) and self.getID() == other.getID() and self.hasSameRules(other))

    def hashCode(self):
        return jcollections._int32(self._start_month ^ self._start_day ^ self._start_day_of_week ^ self._start_time ^ self._end_month ^ self._end_day ^
                                   self._end_day_of_week ^ self._end_time ^ self._raw)

    def toString(self):
        return ('java.util.SimpleTimeZone[id=%s,offset=%d,dstSavings=%d,useDaylight=%s,startYear=%d,startMode=%d,startMonth=%d,startDay=%d,'
                'startDayOfWeek=%d,startTime=%d,startTimeMode=%d,endMode=%d,endMonth=%d,endDay=%d,endDayOfWeek=%d,endTime=%d,endTimeMode=%d]') % (
            self.getID(), self._raw, self._dst_savings, 'true' if self._use_daylight else 'false', self._start_year, self._start_mode,
            self._start_month, self._start_day, self._start_day_of_week, self._start_time, self._start_time_mode, self._end_mode, self._end_month,
            self._end_day, self._end_day_of_week, self._end_time, self._end_time_mode)


def _nth_day_of_week(nth, day_of_week, days):
    def on_or_before(value):
        return value - ((java_civil.day_of_week(value) - day_of_week) % 7)

    if nth > 0:
        return on_or_before(days + 6) + 7 * (nth - 1)
    return on_or_before(days) + 7 * (nth + 1)


_zone_cache = {}
_zone_lock = threading.Lock()
_identifiers = []


@java_class('libcore.util.ZoneInfo')
class ZoneInfo(TimeZone):
    def __init__(self, identifier, transitions, indexes, types, now):
        TimeZone.__init__(self)
        self.setID(identifier)
        self._transitions = list(transitions)
        self._types = list(indexes)
        offsets = [utoff for utoff, _isdst in types]
        self._is_dsts = [1 if isdst else 0 for _utoff, isdst in types]
        last_standard = last_daylight = -1
        for index in range(len(self._transitions) - 1, -1, -1):
            kind = self._types[index]
            if last_standard == -1 and self._is_dsts[kind] == 0:
                last_standard = index
            if last_daylight == -1 and self._is_dsts[kind] != 0:
                last_daylight = index
            if last_standard != -1 and last_daylight != -1:
                break
        if not self._transitions:
            raw = offsets[0] if offsets else 0
        else:
            if last_standard == -1:
                raise _exc('java.lang.IllegalStateException', "ZoneInfo requires at least one non-DST transition to be provided for each timezone that has at least one transition but could not find one for '%s'" % identifier)
            raw = offsets[self._types[last_standard]]
        if last_daylight != -1 and -(-now // 1000) > self._transitions[last_daylight]:
            last_daylight = -1
        if last_daylight == -1:
            self._dst_savings = 0
            self._use_dst = False
        else:
            standard = offsets[self._types[last_standard]]
            daylight = offsets[self._types[last_daylight]]
            self._dst_savings = abs(standard - daylight) * 1000
            self._use_dst = True
        earliest = -1
        if self._transitions:
            first = self._types[0]
            if self._is_dsts[first] == 0:
                earliest = first
            else:
                for index in range(len(self._types)):
                    if self._is_dsts[self._types[index]] == 0:
                        earliest = self._types[index]
                        break
        elif offsets:
            earliest = 0
        self._offsets = [offset - raw for offset in offsets]
        self._raw = raw * 1000
        self._earliest = offsets[earliest] * 1000 if earliest != -1 else self._raw

    @staticmethod
    def identifiers():
        with _zone_lock:
            if not _identifiers:
                import zoneinfo
                from onegram.emulation import native_icu_data
                names = set(zoneinfo.available_timezones())
                names.update(('GMT', 'UTC'))
                try:
                    known = native_icu_data.zone_identifiers()
                except OSError:
                    known = ()
                for name in known:
                    if '/' in name and name not in names and not name.startswith('SystemV/') and any(alias in names for alias in native_icu_data.zone_aliases(name)):
                        names.add(name)
                _identifiers.extend(sorted(names))
            return list(_identifiers)

    @staticmethod
    def make(identifier):
        with _zone_lock:
            cached = _zone_cache.get(identifier)
        if cached is None:
            data = _zone_data(identifier)
            if data is None:
                data = _alias_data(identifier)
            if data is None:
                return None
            try:
                transitions, indexes, types, footer = _parse_tzif(data)
                transitions, indexes, types = _extend_with_rule(transitions, indexes, types, footer)
            except (struct.error, ValueError, IndexError):
                return None
            if not types:
                return None
            cached = ZoneInfo(identifier, transitions, indexes, types, _now())
            with _zone_lock:
                _zone_cache[identifier] = cached
        return cached.clone()

    def _offset_index(self, millis):
        seconds = millis // 1000
        position = bisect.bisect_right(self._transitions, seconds) - 1
        if position < 0:
            return -1
        return self._types[position]

    def getOffset(self, *arguments):
        if len(arguments) == 1:
            index = self._offset_index(int(arguments[0]))
            if index == -1:
                return self._earliest
            return self._raw + self._offsets[index] * 1000
        era, year, month, day, day_of_week, millis = (int(value) for value in arguments)
        normalized = year if era == 1 else 1 - year
        local = java_civil.gregorian_days(normalized, month + 1, day) * _DAY + millis
        return self.getOffset(local - self._raw)

    def getOffsetsByUtcTime(self, millis, offsets):
        position = bisect.bisect_right(self._transitions, int(millis) // 1000) - 1
        if position < 0:
            raw = total = self._earliest
            dst = 0
        else:
            kind = self._types[position]
            total = self._raw + self._offsets[kind] * 1000
            if not self._is_dsts[kind]:
                raw = total
                dst = 0
            else:
                raw = self._earliest
                for previous in range(position - 1, -1, -1):
                    kind = self._types[previous]
                    if not self._is_dsts[kind]:
                        raw = self._raw + self._offsets[kind] * 1000
                        break
                dst = total - raw
        offsets[0] = raw
        offsets[1] = dst
        return total

    def offsets_at(self, millis, offsets):
        return self.getOffsetsByUtcTime(millis, offsets)

    def inDaylightTime(self, date):
        index = self._offset_index(date.getTime())
        if index == -1:
            return False
        return self._is_dsts[index] == 1

    def getRawOffset(self):
        return self._raw

    def setRawOffset(self, offset):
        self._raw = int(offset)

    def getDSTSavings(self):
        return self._dst_savings

    def useDaylightTime(self):
        return self._use_dst

    def hasSameRules(self, other):
        if not isinstance(other, ZoneInfo):
            return False
        if self._use_dst != other._use_dst:
            return False
        if not self._use_dst:
            return self._raw == other._raw
        return (self._raw == other._raw and self._offsets == other._offsets and self._is_dsts == other._is_dsts and self._types == other._types
                and self._transitions == other._transitions)

    def equals(self, other):
        return isinstance(other, ZoneInfo) and self.getID() == other.getID() and self.hasSameRules(other)

    def hashCode(self):
        def array_hash(values):
            result = 1
            for value in values:
                result = jcollections._int32(31 * result + value)
            return result

        def long_hash(values):
            result = 1
            for value in values:
                value &= 0xffffffffffffffff
                result = jcollections._int32(31 * result + jcollections._int32(value ^ (value >> 32)))
            return result

        result = 1
        result = jcollections._int32(31 * result + String.hashCode(self.getID()))
        result = jcollections._int32(31 * result + array_hash(self._offsets))
        result = jcollections._int32(31 * result + array_hash(self._is_dsts))
        result = jcollections._int32(31 * result + self._raw)
        result = jcollections._int32(31 * result + long_hash(self._transitions))
        result = jcollections._int32(31 * result + array_hash([value - 256 if value > 127 else value for value in self._types]))
        result = jcollections._int32(31 * result + (1231 if self._use_dst else 1237))
        return result

    def toString(self):
        return 'libcore.util.ZoneInfo[id="%s",mRawOffset=%d,mEarliestRawOffset=%d,mUseDst=%s,mDstSavings=%d,transitions=%d]' % (
            self.getID(), self._raw, self._earliest, 'true' if self._use_dst else 'false', self._dst_savings, len(self._transitions))
