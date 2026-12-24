import ctypes
import functools
import threading
import time

from onegram import jcollections, jvm
from onegram.emulation import java_lang, java_locale, java_time, native_icu, native_icu_data
from onegram.emulation.java_lang_core import Enum, Long, compose, define_enum, utf16
from onegram.emulation.java_locale import Locale
from onegram.emulation.java_text_format import Format, ParseException, ParsePosition
from onegram.emulation.java_time import (ChronoField, DateTimeException, Instant, IsoChronology, IsoFields, LocalDate, LocalDateTime,
                                         LocalTime, Period, TemporalAccessor, TemporalQueries, WeekFields, ZoneId, ZoneOffset, ZoneRulesProvider,
                                         _number, _query_from, _require, _text)
from onegram.jvm import JavaObject, java_class

_EXCEED_POINTS = (0, 10, 100, 1000, 10000, 100000, 1000000, 10000000, 100000000, 1000000000, 10000000000)
_SECONDS_PER_10000_YEARS = 146097 * 25 * 86400
_cache_lock = threading.Lock()


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _locale_key(locale):
    return java_locale.icu_identifier(locale)


def _upper_char(character):
    upper = character.upper()
    return upper if len(upper) == 1 else character


def _lower_char(character):
    lower = character.lower()
    return lower if len(lower) == 1 else character


def _chars_equal_ignore_case(first, second):
    return first == second or _upper_char(first) == _upper_char(second) or _lower_char(first) == _lower_char(second)


def _bit_length(value):
    return (-value - 1).bit_length() if value < 0 else value.bit_length()


@java_class('java.time.format.FormatStyle')
class FormatStyle(Enum):
    pass


define_enum(FormatStyle, ('FULL', 'LONG', 'MEDIUM', 'SHORT'))


@java_class('java.time.format.TextStyle')
class TextStyle(Enum):
    def isStandalone(self):
        return (self._enum_ordinal & 1) == 1

    def asStandalone(self):
        return _TEXT_STYLES[self._enum_ordinal | 1]

    def asNormal(self):
        return _TEXT_STYLES[self._enum_ordinal & ~1]

    def _zone_name_style_index(self):
        return 0 if self._enum_ordinal < 2 else 1


_TEXT_STYLES = define_enum(TextStyle, ('FULL', 'FULL_STANDALONE', 'SHORT', 'SHORT_STANDALONE', 'NARROW', 'NARROW_STANDALONE'))


@java_class('java.time.format.ResolverStyle')
class ResolverStyle(Enum):
    pass


define_enum(ResolverStyle, ('STRICT', 'SMART', 'LENIENT'))


@java_class('java.time.format.SignStyle')
class SignStyle(Enum):
    def _parse(self, positive, strict, fixed_width):
        if self._enum_ordinal == 0:
            return not positive or not strict
        if self._enum_ordinal in (1, 4):
            return True
        return not strict and not fixed_width


define_enum(SignStyle, ('NORMAL', 'ALWAYS', 'NEVER', 'NOT_NEGATIVE', 'EXCEEDS_PAD'))


@java_class('java.time.format.DecimalStyle')
class DecimalStyle(JavaObject):
    def __init__(self, zero_digit, positive_sign, negative_sign, decimal_separator):
        self._zero_digit = zero_digit
        self._positive_sign = positive_sign
        self._negative_sign = negative_sign
        self._decimal_separator = decimal_separator

    @staticmethod
    def ofDefaultLocale():
        return DecimalStyle.of(Locale.getDefault(Locale.Category.FORMAT))

    @staticmethod
    def of(locale):
        _require(locale, 'locale')
        key = _locale_key(locale)
        with _cache_lock:
            cached = _decimal_styles.get(key)
        if cached is not None:
            return cached
        from onegram.emulation.java_text_symbols import DecimalFormatSymbols
        symbols = DecimalFormatSymbols.getInstance(locale)
        zero, minus, decimal = symbols.getZeroDigit(), symbols.getMinusSign(), symbols.getDecimalSeparator()
        if zero == '0' and minus == '-' and decimal == '.':
            style = DecimalStyle.STANDARD
        else:
            style = DecimalStyle(zero, '+', minus, decimal)
        with _cache_lock:
            _decimal_styles[key] = style
        return style

    @staticmethod
    def getAvailableLocales():
        return jcollections.UnmodifiableSet(jcollections.HashSet(list(Locale.getAvailableLocales())))

    def getZeroDigit(self):
        return self._zero_digit

    def withZeroDigit(self, zero_digit):
        return self if zero_digit == self._zero_digit else DecimalStyle(zero_digit, self._positive_sign, self._negative_sign, self._decimal_separator)

    def getPositiveSign(self):
        return self._positive_sign

    def withPositiveSign(self, positive_sign):
        if positive_sign == self._positive_sign:
            return self
        return DecimalStyle(self._zero_digit, positive_sign, self._negative_sign, self._decimal_separator)

    def getNegativeSign(self):
        return self._negative_sign

    def withNegativeSign(self, negative_sign):
        if negative_sign == self._negative_sign:
            return self
        return DecimalStyle(self._zero_digit, self._positive_sign, negative_sign, self._decimal_separator)

    def getDecimalSeparator(self):
        return self._decimal_separator

    def withDecimalSeparator(self, decimal_separator):
        if decimal_separator == self._decimal_separator:
            return self
        return DecimalStyle(self._zero_digit, self._positive_sign, self._negative_sign, decimal_separator)

    def _convert_to_digit(self, character):
        value = ord(character) - ord(self._zero_digit)
        return value if 0 <= value <= 9 else -1

    def _convert_number(self, text):
        if self._zero_digit == '0':
            return text
        difference = ord(self._zero_digit) - 48
        return ''.join(chr(ord(character) + difference) for character in text)

    def equals(self, other):
        return other is self or (isinstance(other, DecimalStyle) and self._zero_digit == other._zero_digit and
                                 self._positive_sign == other._positive_sign and self._negative_sign == other._negative_sign and
                                 self._decimal_separator == other._decimal_separator)

    def hashCode(self):
        return ord(self._zero_digit) + ord(self._positive_sign) + ord(self._negative_sign) + ord(self._decimal_separator)

    def toString(self):
        return 'DecimalStyle[%s%s%s%s]' % (self._zero_digit, self._positive_sign, self._negative_sign, self._decimal_separator)


_decimal_styles = {}
DecimalStyle.STANDARD = DecimalStyle('0', '+', '-', '.')


@java_class('java.time.format.DateTimeParseException')
class DateTimeParseException(DateTimeException):
    java_name = 'java.time.format.DateTimeParseException'

    def __init__(self, message, parsed_data, error_index, *cause):
        if cause:
            DateTimeException.__init__(self, message, cause[0])
        else:
            DateTimeException.__init__(self, message)
        self._parsed_string = _text(parsed_data)
        self._error_index = int(error_index)

    def getParsedString(self):
        return self._parsed_string

    def getErrorIndex(self):
        return self._error_index


_UDAT_PATTERN = -2
_UDATPG_FIELDS = {'era': 0, 'year': 1, 'month': 3, 'week': 4, 'weekday': 6, 'day': 9, 'dayperiod': 10, 'hour': 11, 'minute': 12, 'second': 13}


@functools.lru_cache(maxsize=1024)
def _icu_format(identifier, pattern, millis, zone):
    status = native_icu.status()
    zone_text, zone_length = native_icu.uchars(zone)
    pattern_text, pattern_length = native_icu.uchars(pattern)
    open_format = native_icu.function('udat_open', ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.c_char_p, ctypes.c_char_p, ctypes.c_int32,
                                      ctypes.c_char_p, ctypes.c_int32, ctypes.POINTER(ctypes.c_int32))
    handle = open_format(_UDAT_PATTERN, _UDAT_PATTERN, identifier.encode('ascii', 'replace'), zone_text, zone_length, pattern_text, pattern_length,
                         ctypes.byref(status))
    native_icu.check(status)
    format_date = native_icu.function('udat_format', ctypes.c_int32, ctypes.c_void_p, ctypes.c_double, ctypes.c_char_p, ctypes.c_int32,
                                      ctypes.c_void_p, ctypes.POINTER(ctypes.c_int32))
    try:
        return native_icu_data._read_string(lambda buffer, size, state: format_date(handle, float(millis), buffer, size, None, state))
    finally:
        native_icu.function('udat_close', None, ctypes.c_void_p)(handle)


def field_display_name(key, locale, default):
    try:
        name = _append_item_name(_locale_key(locale), _UDATPG_FIELDS[key])
    except (OSError, native_icu.ICUError):
        return default
    return name if name else default


@functools.lru_cache(maxsize=256)
def _append_item_name(identifier, field):
    status = native_icu.status()
    generator = native_icu.function('udatpg_open', ctypes.c_void_p, ctypes.c_char_p, ctypes.POINTER(ctypes.c_int32))(
        identifier.encode('ascii', 'replace'), ctypes.byref(status))
    native_icu.check(status)
    try:
        length = ctypes.c_int32(0)
        pointer = native_icu.function('udatpg_getAppendItemName', ctypes.c_void_p, ctypes.c_void_p, ctypes.c_int,
                                      ctypes.POINTER(ctypes.c_int32))(generator, field, ctypes.byref(length))
        return native_icu.from_uchars(pointer, length.value)
    finally:
        native_icu.function('udatpg_close', None, ctypes.c_void_p)(generator)


@functools.lru_cache(maxsize=64)
def _calendar_name(identifier, calendar_type):
    status = native_icu.status()
    names = native_icu.function('uldn_open', ctypes.c_void_p, ctypes.c_char_p, ctypes.c_int, ctypes.POINTER(ctypes.c_int32))(
        identifier.encode('ascii', 'replace'), 0, ctypes.byref(status))
    native_icu.check(status)
    display = native_icu.function('uldn_keyValueDisplayName', ctypes.c_int32, ctypes.c_void_p, ctypes.c_char_p, ctypes.c_char_p, ctypes.c_char_p,
                                  ctypes.c_int32, ctypes.POINTER(ctypes.c_int32))
    try:
        return native_icu_data._read_string(lambda buffer, size, state: display(names, b'calendar', calendar_type.encode('ascii'), buffer, size, state))
    finally:
        native_icu.function('uldn_close', None, ctypes.c_void_p)(names)


def _chronology_name(chronology, locale):
    try:
        name = _calendar_name(_locale_key(locale), chronology.getCalendarType())
    except (OSError, native_icu.ICUError):
        return chronology.getId()
    return name if name else chronology.getId()


class _ChronologyTemporal(TemporalAccessor):
    def __init__(self, chronology):
        self._chronology = chronology

    def isSupported(self, field):
        return False

    def getLong(self, field):
        raise java_time.UnsupportedTemporalTypeException('Unsupported field: ' + _text(field))

    def query(self, query):
        if query is TemporalQueries.CHRONO:
            return self._chronology
        return TemporalAccessor.query(self, query)


def chronology_display_name(chronology, style, locale):
    return DateTimeFormatterBuilder().appendChronologyText(style).toFormatter(locale).format(_ChronologyTemporal(chronology))


class _LocaleStore(object):
    def __init__(self, value_text_map):
        self._value_text_map = value_text_map
        parsable = {}
        everything = []
        for style, values in value_text_map.items():
            reverse = {}
            for value, text in values.items():
                reverse[utf16(text)] = (utf16(text), value)
            entries = sorted(reverse.values(), key=lambda entry: -len(entry[0]))
            parsable[style] = entries
            everything.extend(entries)
        everything.sort(key=lambda entry: -len(entry[0]))
        parsable[None] = everything
        self._parsable = parsable

    def text(self, value, style):
        values = self._value_text_map.get(style)
        return values.get(value) if values is not None else None

    def entries(self, style):
        return self._parsable.get(style)


_MILLIS_2001 = 978307200000
_QUARTER_MILLIS = tuple(_MILLIS_2001 + day * 86400000 for day in (0, 90, 181, 273))
_BC_MILLIS = -65000000000000


def _icu_texts(identifier, pattern, moments):
    return {value: _icu_format(identifier, pattern, millis, 'UTC') for value, millis in moments}


def _create_store(field, locale):
    identifier = _locale_key(locale)
    if field is ChronoField.DAY_OF_WEEK:
        symbols = native_icu_data.date_symbols(identifier)
        names = (('weekdays', TextStyle.FULL), ('short_weekdays', TextStyle.SHORT), ('narrow_weekdays', TextStyle.NARROW),
                 ('standalone_weekdays', TextStyle.FULL_STANDALONE), ('standalone_short_weekdays', TextStyle.SHORT_STANDALONE),
                 ('standalone_narrow_weekdays', TextStyle.NARROW_STANDALONE))
        return _LocaleStore({style: {value: symbols[key][value % 7 + 1] for value in range(1, 8)} for key, style in names})
    if field is ChronoField.MONTH_OF_YEAR:
        symbols = native_icu_data.date_symbols(identifier)
        names = (('months', TextStyle.FULL), ('short_months', TextStyle.SHORT), ('narrow_months', TextStyle.NARROW),
                 ('standalone_months', TextStyle.FULL_STANDALONE), ('standalone_short_months', TextStyle.SHORT_STANDALONE),
                 ('standalone_narrow_months', TextStyle.NARROW_STANDALONE))
        return _LocaleStore({style: {value: symbols[key][value - 1] for value in range(1, 13)} for key, style in names})
    if field is ChronoField.AMPM_OF_DAY:
        symbols = native_icu_data.date_symbols(identifier)
        values = {0: symbols['am_pms'][0], 1: symbols['am_pms'][1]}
        return _LocaleStore({TextStyle.FULL: values, TextStyle.SHORT: values})
    if field is ChronoField.ERA:
        symbols = native_icu_data.date_symbols(identifier)
        narrow = _icu_texts(identifier, 'GGGGG', ((0, _BC_MILLIS), (1, 0)))
        return _LocaleStore({TextStyle.FULL: {0: symbols['era_names'][0], 1: symbols['era_names'][1]},
                             TextStyle.SHORT: {0: symbols['eras'][0], 1: symbols['eras'][1]}, TextStyle.NARROW: narrow})
    if field is IsoFields.QUARTER_OF_YEAR:
        moments = tuple(zip(range(1, 5), _QUARTER_MILLIS))
        patterns = (('QQQQ', TextStyle.FULL), ('QQQ', TextStyle.SHORT), ('QQQQQ', TextStyle.NARROW), ('qqqq', TextStyle.FULL_STANDALONE),
                    ('qqq', TextStyle.SHORT_STANDALONE), ('qqqqq', TextStyle.NARROW_STANDALONE))
        return _LocaleStore({style: _icu_texts(identifier, pattern, moments) for pattern, style in patterns})
    return None


_stores = {}


def _find_store(field, locale):
    key = (field, _locale_key(locale))
    with _cache_lock:
        if key in _stores:
            return _stores[key]
    try:
        store = _create_store(field, locale)
    except (OSError, native_icu.ICUError):
        store = None
    with _cache_lock:
        _stores[key] = store
    return store


class _TextProvider(object):
    def text(self, field, value, style, locale):
        store = _find_store(field, locale)
        return store.text(value, style) if store is not None else None

    def entries(self, field, style, locale):
        store = _find_store(field, locale)
        return store.entries(style) if store is not None else None


class _MapTextProvider(object):
    def __init__(self, values):
        self._store = _LocaleStore({TextStyle.FULL: values})

    def text(self, field, value, style, locale):
        return self._store.text(value, style)

    def entries(self, field, style, locale):
        return self._store.entries(style)


_TEXT_PROVIDER = _TextProvider()


class _OverrideTemporal(TemporalAccessor):
    def __init__(self, temporal, date, chronology, zone):
        self._temporal = temporal
        self._date = date
        self._chronology = chronology
        self._zone = zone

    def isSupported(self, field):
        if self._date is not None and field.isDateBased():
            return self._date.isSupported(field)
        return self._temporal.isSupported(field)

    def range(self, field):
        if self._date is not None and field.isDateBased():
            return self._date.range(field)
        return self._temporal.range(field)

    def getLong(self, field):
        if self._date is not None and field.isDateBased():
            return self._date.getLong(field)
        return self._temporal.getLong(field)

    def query(self, query):
        if query is TemporalQueries.CHRONO:
            return self._chronology
        if query is TemporalQueries.ZONE_ID:
            return self._zone
        if query is TemporalQueries.PRECISION:
            return self._temporal.query(query)
        return _query_from(query, self)

    def toString(self):
        text = _text(self._temporal)
        if self._chronology is not None:
            text += ' with chronology ' + _text(self._chronology)
        if self._zone is not None:
            text += ' with zone ' + _text(self._zone)
        return text


def _same(first, second):
    if first is None or second is None:
        return first is second
    return first.equals(second)


class _PrintContext(object):
    def __init__(self, temporal, formatter):
        self.temporal = self._adjust(temporal, formatter)
        self.formatter = formatter
        self.optional = 0

    @staticmethod
    def _adjust(temporal, formatter):
        override_chronology = formatter.getChronology()
        override_zone = formatter.getZone()
        if override_chronology is None and override_zone is None:
            return temporal
        temporal_chronology = temporal.query(TemporalQueries.CHRONO)
        temporal_zone = temporal.query(TemporalQueries.ZONE_ID)
        if _same(override_chronology, temporal_chronology):
            override_chronology = None
        if _same(override_zone, temporal_zone):
            override_zone = None
        if override_chronology is None and override_zone is None:
            return temporal
        effective_chronology = override_chronology if override_chronology is not None else temporal_chronology
        if override_zone is not None:
            if temporal.isSupported(ChronoField.INSTANT_SECONDS):
                chronology = effective_chronology if effective_chronology is not None else IsoChronology.INSTANCE
                return chronology.zonedDateTime(Instant._from(temporal), override_zone)
            if (isinstance(override_zone.normalized(), ZoneOffset) and temporal.isSupported(ChronoField.OFFSET_SECONDS) and
                    temporal.get(ChronoField.OFFSET_SECONDS) != override_zone.getRules().getOffset(Instant.EPOCH).getTotalSeconds()):
                raise DateTimeException("Unable to apply override zone '%s' because the temporal object being formatted has a different offset but "
                                        "does not represent an instant: %s" % (_text(override_zone), _text(temporal)))
        effective_zone = override_zone if override_zone is not None else temporal_zone
        effective_date = None
        if override_chronology is not None:
            if temporal.isSupported(ChronoField.EPOCH_DAY):
                effective_date = effective_chronology.date(temporal)
            elif not (override_chronology is IsoChronology.INSTANCE and temporal_chronology is None):
                for field in ChronoField.values():
                    if field.isDateBased() and temporal.isSupported(field):
                        raise DateTimeException("Unable to apply override chronology '%s' because the temporal object being formatted contains date "
                                                "fields but does not represent a whole date: %s" % (_text(override_chronology), _text(temporal)))
        return _OverrideTemporal(temporal, effective_date, effective_chronology, effective_zone)

    def locale(self):
        return self.formatter.getLocale()

    def decimal_style(self):
        return self.formatter.getDecimalStyle()

    def value(self, field):
        try:
            return self.temporal.getLong(field)
        except DateTimeException:
            if self.optional > 0:
                return None
            raise

    def query_value(self, query):
        result = self.temporal.query(query)
        if result is None and self.optional == 0:
            raise DateTimeException('Unable to extract %s from temporal %s' % (_text(query), _text(self.temporal)))
        return result


@java_class('java.time.format.Parsed')
class Parsed(TemporalAccessor):
    def __init__(self):
        self.field_values = jcollections.HashMap()
        self.zone = None
        self.chrono = None
        self.leap_second = False
        self._resolver_style = None
        self._date = None
        self._time = None
        self.excess_days = Period.ZERO

    def _copy(self):
        cloned = Parsed()
        cloned.field_values.putAll(self.field_values)
        cloned.zone = self.zone
        cloned.chrono = self.chrono
        cloned.leap_second = self.leap_second
        return cloned

    def isSupported(self, field):
        if (self.field_values.containsKey(field) or (self._date is not None and self._date.isSupported(field)) or
                (self._time is not None and self._time.isSupported(field))):
            return True
        return field is not None and not isinstance(field, ChronoField) and field.isSupportedBy(self)

    def getLong(self, field):
        _require(field, 'field')
        value = self.field_values.get(field)
        if value is not None:
            return value
        if self._date is not None and self._date.isSupported(field):
            return self._date.getLong(field)
        if self._time is not None and self._time.isSupported(field):
            return self._time.getLong(field)
        if isinstance(field, ChronoField):
            raise java_time.UnsupportedTemporalTypeException('Unsupported field: ' + _text(field))
        return field.getFrom(self)

    def query(self, query):
        if query is TemporalQueries.ZONE_ID:
            return self.zone
        if query is TemporalQueries.CHRONO:
            return self.chrono
        if query is TemporalQueries.LOCAL_DATE:
            return LocalDate._from(self._date) if self._date is not None else None
        if query is TemporalQueries.LOCAL_TIME:
            return self._time
        if query is TemporalQueries.OFFSET:
            offset = self.field_values.get(ChronoField.OFFSET_SECONDS)
            if offset is not None:
                return ZoneOffset.ofTotalSeconds(offset)
            if isinstance(self.zone, ZoneOffset):
                return self.zone
            return _query_from(query, self)
        if query is TemporalQueries.ZONE:
            return _query_from(query, self)
        if query is TemporalQueries.PRECISION:
            return None
        return _query_from(query, self)

    def _resolve(self, resolver_style, resolver_fields):
        if resolver_fields is not None:
            for field in list(self.field_values.keys()):
                if not resolver_fields.contains(field):
                    self.field_values.remove(field)
        self._resolver_style = resolver_style
        self._resolve_fields()
        self._resolve_time_lenient()
        self._cross_check()
        self._resolve_period()
        self._resolve_fractional()
        self._resolve_instant()
        return self

    def _resolve_fields(self):
        self._resolve_instant_fields()
        self._resolve_date_fields()
        self._resolve_time_fields()
        if self.field_values.size() > 0:
            changed = 0
            while changed < 50:
                restart = False
                for target in list(self.field_values.keys()):
                    resolved = target.resolve(self.field_values, self, self._resolver_style)
                    if resolved is not None:
                        if isinstance(resolved, java_time.ChronoZonedDateTime):
                            if self.zone is None:
                                self.zone = resolved.getZone()
                            elif not self.zone.equals(resolved.getZone()):
                                raise DateTimeException('ChronoZonedDateTime must use the effective parsed zone: ' + _text(self.zone))
                            resolved = resolved.toLocalDateTime()
                        if isinstance(resolved, java_time.ChronoLocalDateTime):
                            self._update_time(resolved.toLocalTime(), Period.ZERO)
                            self._update_date(resolved.toLocalDate())
                        elif isinstance(resolved, java_time.ChronoLocalDate):
                            self._update_date(resolved)
                        elif isinstance(resolved, LocalTime):
                            self._update_time(resolved, Period.ZERO)
                        else:
                            raise DateTimeException('Method resolve() can only return ChronoZonedDateTime, ChronoLocalDateTime, ChronoLocalDate or LocalTime')
                        changed += 1
                        restart = True
                        break
                    if not self.field_values.containsKey(target):
                        changed += 1
                        restart = True
                        break
                if not restart:
                    break
            if changed == 50:
                raise DateTimeException('One of the parsed fields has an incorrectly implemented resolve method')
            if changed > 0:
                self._resolve_instant_fields()
                self._resolve_date_fields()
                self._resolve_time_fields()

    def _update_field(self, target, field, value):
        old = self.field_values.put(field, value)
        if old is not None and old != value:
            raise DateTimeException('Conflict found: %s %d differs from %s %d while resolving  %s' % (_text(field), old, _text(field), value,
                                                                                                    _text(target)))

    def _resolve_instant_fields(self):
        if self.field_values.containsKey(ChronoField.INSTANT_SECONDS):
            if self.zone is not None:
                self._resolve_instant_fields0(self.zone)
            else:
                offset = self.field_values.get(ChronoField.OFFSET_SECONDS)
                if offset is not None:
                    self._resolve_instant_fields0(ZoneOffset.ofTotalSeconds(offset))

    def _resolve_instant_fields0(self, zone):
        instant = Instant.ofEpochSecond(self.field_values.get(ChronoField.INSTANT_SECONDS))
        zoned = self.chrono.zonedDateTime(instant, zone)
        self._update_date(zoned.toLocalDate())
        self._update_field(ChronoField.INSTANT_SECONDS, ChronoField.SECOND_OF_DAY, zoned.toLocalTime().toSecondOfDay())
        self._update_field(ChronoField.INSTANT_SECONDS, ChronoField.OFFSET_SECONDS, zoned.getOffset().getTotalSeconds())

    def _resolve_date_fields(self):
        self._update_date(self.chrono.resolveDate(self.field_values, self._resolver_style))

    def _update_date(self, date):
        if self._date is not None:
            if date is not None and not self._date.equals(date):
                raise DateTimeException('Conflict found: Fields resolved to two different dates: %s %s' % (_text(self._date), _text(date)))
        elif date is not None:
            if not self.chrono.equals(date.getChronology()):
                raise DateTimeException('ChronoLocalDate must use the effective parsed chronology: ' + _text(self.chrono))
            self._date = date

    def _resolve_time_fields(self):
        values = self.field_values
        style = self._resolver_style
        if values.containsKey(ChronoField.CLOCK_HOUR_OF_DAY):
            clock_hour = values.remove(ChronoField.CLOCK_HOUR_OF_DAY)
            if style is ResolverStyle.STRICT or (style is ResolverStyle.SMART and clock_hour != 0):
                ChronoField.CLOCK_HOUR_OF_DAY.checkValidValue(clock_hour)
            self._update_field(ChronoField.CLOCK_HOUR_OF_DAY, ChronoField.HOUR_OF_DAY, 0 if clock_hour == 24 else clock_hour)
        if values.containsKey(ChronoField.CLOCK_HOUR_OF_AMPM):
            clock_hour = values.remove(ChronoField.CLOCK_HOUR_OF_AMPM)
            if style is ResolverStyle.STRICT or (style is ResolverStyle.SMART and clock_hour != 0):
                ChronoField.CLOCK_HOUR_OF_AMPM.checkValidValue(clock_hour)
            self._update_field(ChronoField.CLOCK_HOUR_OF_AMPM, ChronoField.HOUR_OF_AMPM, 0 if clock_hour == 12 else clock_hour)
        if values.containsKey(ChronoField.AMPM_OF_DAY) and values.containsKey(ChronoField.HOUR_OF_AMPM):
            ampm = values.remove(ChronoField.AMPM_OF_DAY)
            hour = values.remove(ChronoField.HOUR_OF_AMPM)
            if style is ResolverStyle.LENIENT:
                self._update_field(ChronoField.AMPM_OF_DAY, ChronoField.HOUR_OF_DAY, java_time._add(java_time._mul(ampm, 12), hour))
            else:
                ChronoField.AMPM_OF_DAY.checkValidValue(ampm)
                ChronoField.HOUR_OF_AMPM.checkValidValue(hour)
                self._update_field(ChronoField.AMPM_OF_DAY, ChronoField.HOUR_OF_DAY, ampm * 12 + hour)
        if values.containsKey(ChronoField.NANO_OF_DAY):
            nano_of_day = values.remove(ChronoField.NANO_OF_DAY)
            if style is not ResolverStyle.LENIENT:
                ChronoField.NANO_OF_DAY.checkValidValue(nano_of_day)
            self._update_field(ChronoField.NANO_OF_DAY, ChronoField.HOUR_OF_DAY, java_time._tdiv(nano_of_day, 3600000000000))
            self._update_field(ChronoField.NANO_OF_DAY, ChronoField.MINUTE_OF_HOUR, java_time._tmod(java_time._tdiv(nano_of_day, 60000000000), 60))
            self._update_field(ChronoField.NANO_OF_DAY, ChronoField.SECOND_OF_MINUTE, java_time._tmod(java_time._tdiv(nano_of_day, 1000000000), 60))
            self._update_field(ChronoField.NANO_OF_DAY, ChronoField.NANO_OF_SECOND, java_time._tmod(nano_of_day, 1000000000))
        if values.containsKey(ChronoField.MICRO_OF_DAY):
            micro_of_day = values.remove(ChronoField.MICRO_OF_DAY)
            if style is not ResolverStyle.LENIENT:
                ChronoField.MICRO_OF_DAY.checkValidValue(micro_of_day)
            self._update_field(ChronoField.MICRO_OF_DAY, ChronoField.SECOND_OF_DAY, java_time._tdiv(micro_of_day, 1000000))
            self._update_field(ChronoField.MICRO_OF_DAY, ChronoField.MICRO_OF_SECOND, java_time._tmod(micro_of_day, 1000000))
        if values.containsKey(ChronoField.MILLI_OF_DAY):
            milli_of_day = values.remove(ChronoField.MILLI_OF_DAY)
            if style is not ResolverStyle.LENIENT:
                ChronoField.MILLI_OF_DAY.checkValidValue(milli_of_day)
            self._update_field(ChronoField.MILLI_OF_DAY, ChronoField.SECOND_OF_DAY, java_time._tdiv(milli_of_day, 1000))
            self._update_field(ChronoField.MILLI_OF_DAY, ChronoField.MILLI_OF_SECOND, java_time._tmod(milli_of_day, 1000))
        if values.containsKey(ChronoField.SECOND_OF_DAY):
            second_of_day = values.remove(ChronoField.SECOND_OF_DAY)
            if style is not ResolverStyle.LENIENT:
                ChronoField.SECOND_OF_DAY.checkValidValue(second_of_day)
            self._update_field(ChronoField.SECOND_OF_DAY, ChronoField.HOUR_OF_DAY, java_time._tdiv(second_of_day, 3600))
            self._update_field(ChronoField.SECOND_OF_DAY, ChronoField.MINUTE_OF_HOUR, java_time._tmod(java_time._tdiv(second_of_day, 60), 60))
            self._update_field(ChronoField.SECOND_OF_DAY, ChronoField.SECOND_OF_MINUTE, java_time._tmod(second_of_day, 60))
        if values.containsKey(ChronoField.MINUTE_OF_DAY):
            minute_of_day = values.remove(ChronoField.MINUTE_OF_DAY)
            if style is not ResolverStyle.LENIENT:
                ChronoField.MINUTE_OF_DAY.checkValidValue(minute_of_day)
            self._update_field(ChronoField.MINUTE_OF_DAY, ChronoField.HOUR_OF_DAY, java_time._tdiv(minute_of_day, 60))
            self._update_field(ChronoField.MINUTE_OF_DAY, ChronoField.MINUTE_OF_HOUR, java_time._tmod(minute_of_day, 60))
        if values.containsKey(ChronoField.NANO_OF_SECOND):
            nano = values.get(ChronoField.NANO_OF_SECOND)
            if style is not ResolverStyle.LENIENT:
                ChronoField.NANO_OF_SECOND.checkValidValue(nano)
            if values.containsKey(ChronoField.MICRO_OF_SECOND):
                micro = values.remove(ChronoField.MICRO_OF_SECOND)
                if style is not ResolverStyle.LENIENT:
                    ChronoField.MICRO_OF_SECOND.checkValidValue(micro)
                nano = micro * 1000 + java_time._tmod(nano, 1000)
                self._update_field(ChronoField.MICRO_OF_SECOND, ChronoField.NANO_OF_SECOND, nano)
            if values.containsKey(ChronoField.MILLI_OF_SECOND):
                milli = values.remove(ChronoField.MILLI_OF_SECOND)
                if style is not ResolverStyle.LENIENT:
                    ChronoField.MILLI_OF_SECOND.checkValidValue(milli)
                self._update_field(ChronoField.MILLI_OF_SECOND, ChronoField.NANO_OF_SECOND, milli * 1000000 + java_time._tmod(nano, 1000000))
        if (values.containsKey(ChronoField.HOUR_OF_DAY) and values.containsKey(ChronoField.MINUTE_OF_HOUR) and
                values.containsKey(ChronoField.SECOND_OF_MINUTE) and values.containsKey(ChronoField.NANO_OF_SECOND)):
            hour = values.remove(ChronoField.HOUR_OF_DAY)
            minute = values.remove(ChronoField.MINUTE_OF_HOUR)
            second = values.remove(ChronoField.SECOND_OF_MINUTE)
            nano = values.remove(ChronoField.NANO_OF_SECOND)
            self._resolve_time(hour, minute, second, nano)

    def _resolve_time_lenient(self):
        values = self.field_values
        if self._time is None:
            if values.containsKey(ChronoField.MILLI_OF_SECOND):
                milli = values.remove(ChronoField.MILLI_OF_SECOND)
                if values.containsKey(ChronoField.MICRO_OF_SECOND):
                    micro = milli * 1000 + java_time._tmod(values.get(ChronoField.MICRO_OF_SECOND), 1000)
                    self._update_field(ChronoField.MILLI_OF_SECOND, ChronoField.MICRO_OF_SECOND, micro)
                    values.remove(ChronoField.MICRO_OF_SECOND)
                    values.put(ChronoField.NANO_OF_SECOND, micro * 1000)
                else:
                    values.put(ChronoField.NANO_OF_SECOND, milli * 1000000)
            elif values.containsKey(ChronoField.MICRO_OF_SECOND):
                micro = values.remove(ChronoField.MICRO_OF_SECOND)
                values.put(ChronoField.NANO_OF_SECOND, micro * 1000)
            hour = values.get(ChronoField.HOUR_OF_DAY)
            if hour is not None:
                minute = values.get(ChronoField.MINUTE_OF_HOUR)
                second = values.get(ChronoField.SECOND_OF_MINUTE)
                nano = values.get(ChronoField.NANO_OF_SECOND)
                if (minute is None and (second is not None or nano is not None)) or (minute is not None and second is None and nano is not None):
                    return
                self._resolve_time(hour, minute if minute is not None else 0, second if second is not None else 0, nano if nano is not None else 0)
                values.remove(ChronoField.HOUR_OF_DAY)
                values.remove(ChronoField.MINUTE_OF_HOUR)
                values.remove(ChronoField.SECOND_OF_MINUTE)
                values.remove(ChronoField.NANO_OF_SECOND)
        if self._resolver_style is not ResolverStyle.LENIENT and values.size() > 0:
            for field in list(values.keys()):
                if isinstance(field, ChronoField) and field.isTimeBased():
                    field.checkValidValue(values.get(field))

    def _resolve_time(self, hour, minute, second, nano):
        if self._resolver_style is ResolverStyle.LENIENT:
            total = java_time._mul(hour, 3600000000000)
            total = java_time._add(total, java_time._mul(minute, 60000000000))
            total = java_time._add(total, java_time._mul(second, 1000000000))
            total = java_time._add(total, nano)
            excess_days, nano_of_day = divmod(total, 86400000000000)
            self._update_time(LocalTime.ofNanoOfDay(nano_of_day), Period.ofDays(excess_days))
        else:
            minute_value = ChronoField.MINUTE_OF_HOUR.checkValidIntValue(minute)
            nano_value = ChronoField.NANO_OF_SECOND.checkValidIntValue(nano)
            if self._resolver_style is ResolverStyle.SMART and hour == 24 and minute_value == 0 and second == 0 and nano_value == 0:
                self._update_time(LocalTime.MIDNIGHT, Period.ofDays(1))
            else:
                hour_value = ChronoField.HOUR_OF_DAY.checkValidIntValue(hour)
                second_value = ChronoField.SECOND_OF_MINUTE.checkValidIntValue(second)
                self._update_time(LocalTime.of(hour_value, minute_value, second_value, nano_value), Period.ZERO)

    def _resolve_period(self):
        if self._date is not None and self._time is not None and not self.excess_days.isZero():
            self._date = self._date.plus(self.excess_days)
            self.excess_days = Period.ZERO

    def _resolve_fractional(self):
        values = self.field_values
        if self._time is None and (values.containsKey(ChronoField.INSTANT_SECONDS) or values.containsKey(ChronoField.SECOND_OF_DAY) or
                                   values.containsKey(ChronoField.SECOND_OF_MINUTE)):
            if values.containsKey(ChronoField.NANO_OF_SECOND):
                nano = values.get(ChronoField.NANO_OF_SECOND)
                values.put(ChronoField.MICRO_OF_SECOND, java_time._tdiv(nano, 1000))
                values.put(ChronoField.MILLI_OF_SECOND, java_time._tdiv(nano, 1000000))
            else:
                values.put(ChronoField.NANO_OF_SECOND, 0)
                values.put(ChronoField.MICRO_OF_SECOND, 0)
                values.put(ChronoField.MILLI_OF_SECOND, 0)

    def _resolve_instant(self):
        if self._date is not None and self._time is not None:
            offset = self.field_values.get(ChronoField.OFFSET_SECONDS)
            if offset is not None:
                instant = self._date.atTime(self._time).atZone(ZoneOffset.ofTotalSeconds(offset)).toEpochSecond()
                self.field_values.put(ChronoField.INSTANT_SECONDS, instant)
            elif self.zone is not None:
                instant = self._date.atTime(self._time).atZone(self.zone).toEpochSecond()
                self.field_values.put(ChronoField.INSTANT_SECONDS, instant)

    def _update_time(self, time_value, period):
        if self._time is not None:
            if not self._time.equals(time_value):
                raise DateTimeException('Conflict found: Fields resolved to different times: %s %s' % (_text(self._time), _text(time_value)))
            if not self.excess_days.isZero() and not period.isZero() and not self.excess_days.equals(period):
                raise DateTimeException('Conflict found: Fields resolved to different excess periods: %s %s' % (_text(self.excess_days),
                                                                                                               _text(period)))
            self.excess_days = period
        else:
            self._time = time_value
            self.excess_days = period

    def _cross_check(self):
        if self._date is not None:
            self._cross_check_target(self._date)
        if self._time is not None:
            self._cross_check_target(self._time)
            if self._date is not None and self.field_values.size() > 0:
                self._cross_check_target(self._date.atTime(self._time))

    def _cross_check_target(self, target):
        for field in list(self.field_values.keys()):
            if target.isSupported(field):
                try:
                    first = target.getLong(field)
                except java_lang.RuntimeException:
                    continue
                second = self.field_values.get(field)
                if first != second:
                    raise DateTimeException('Conflict found: Field %s %d differs from %s %d derived from %s' % (_text(field), first, _text(field),
                                                                                                             second, _text(target)))
                self.field_values.remove(field)

    def toString(self):
        text = self.field_values.toString() + ',' + _text(self.chrono)
        if self.zone is not None:
            text += ',' + _text(self.zone)
        if self._date is not None or self._time is not None:
            text += ' resolved to '
            if self._date is not None:
                text += _text(self._date)
                if self._time is not None:
                    text += 'T' + _text(self._time)
            else:
                text += _text(self._time)
        return text


class _ParseContext(object):
    def __init__(self, formatter):
        self.formatter = formatter
        self.case_sensitive = True
        self.strict = True
        self.parsed = [Parsed()]
        self.chrono_listeners = None

    def copy(self):
        context = _ParseContext(self.formatter)
        context.case_sensitive = self.case_sensitive
        context.strict = self.strict
        return context

    def locale(self):
        return self.formatter.getLocale()

    def decimal_style(self):
        return self.formatter.getDecimalStyle()

    def effective_chronology(self):
        chronology = self.current().chrono
        if chronology is None:
            chronology = self.formatter.getChronology()
            if chronology is None:
                chronology = IsoChronology.INSTANCE
        return chronology

    def sequence_equals(self, first, first_offset, second, second_offset, length):
        if first_offset + length > len(first) or second_offset + length > len(second):
            return False
        if self.case_sensitive:
            return first[first_offset:first_offset + length] == second[second_offset:second_offset + length]
        for index in range(length):
            if not _chars_equal_ignore_case(first[first_offset + index], second[second_offset + index]):
                return False
        return True

    def char_equals(self, first, second):
        if self.case_sensitive:
            return first == second
        return _chars_equal_ignore_case(first, second)

    def start_optional(self):
        self.parsed.append(self.current()._copy())

    def end_optional(self, successful):
        if successful:
            del self.parsed[-2]
        else:
            del self.parsed[-1]

    def current(self):
        return self.parsed[-1]

    def to_unresolved(self):
        return self.current()

    def to_resolved(self, resolver_style, resolver_fields):
        parsed = self.current()
        parsed.chrono = self.effective_chronology()
        parsed.zone = parsed.zone if parsed.zone is not None else self.formatter.getZone()
        return parsed._resolve(resolver_style, resolver_fields)

    def get_parsed(self, field):
        return self.current().field_values.get(field)

    def set_parsed_field(self, field, value, error_position, success_position):
        _require(field, 'field')
        old = self.current().field_values.put(field, value)
        return ~error_position if old is not None and old != value else success_position

    def set_parsed_chronology(self, chronology):
        _require(chronology, 'chrono')
        self.current().chrono = chronology
        if self.chrono_listeners:
            listeners = list(self.chrono_listeners)
            self.chrono_listeners = []
            for listener in listeners:
                listener(chronology)

    def add_chrono_listener(self, listener):
        if self.chrono_listeners is None:
            self.chrono_listeners = []
        self.chrono_listeners.append(listener)

    def set_parsed_zone(self, zone):
        _require(zone, 'zone')
        self.current().zone = zone

    def set_parsed_leap_second(self):
        self.current().leap_second = True


def _unit_length(buffer, start):
    return len(utf16(''.join(buffer[start:])))


@java_class('java.time.format.DateTimeFormatterBuilder$CompositePrinterParser')
class _CompositePrinterParser(JavaObject):
    def __init__(self, printer_parsers, optional):
        self._printer_parsers = tuple(printer_parsers)
        self._optional = optional

    def _with_optional(self, optional):
        if optional == self._optional:
            return self
        return _CompositePrinterParser(self._printer_parsers, optional)

    def _format(self, context, buffer):
        length = len(buffer)
        if self._optional:
            context.optional += 1
        try:
            for printer_parser in self._printer_parsers:
                if not printer_parser._format(context, buffer):
                    del buffer[length:]
                    return True
        finally:
            if self._optional:
                context.optional -= 1
        return True

    def _parse(self, context, text, position):
        if self._optional:
            context.start_optional()
            current = position
            for printer_parser in self._printer_parsers:
                current = printer_parser._parse(context, text, current)
                if current < 0:
                    context.end_optional(False)
                    return position
            context.end_optional(True)
            return current
        for printer_parser in self._printer_parsers:
            position = printer_parser._parse(context, text, position)
            if position < 0:
                break
        return position

    def toString(self):
        inner = ''.join(printer_parser.toString() for printer_parser in self._printer_parsers)
        return ('[%s]' if self._optional else '(%s)') % inner


@java_class('java.time.format.DateTimeFormatterBuilder$PadPrinterParserDecorator')
class _PadPrinterParserDecorator(JavaObject):
    def __init__(self, printer_parser, pad_width, pad_char):
        self._printer_parser = printer_parser
        self._pad_width = pad_width
        self._pad_char = pad_char

    def _format(self, context, buffer):
        start = len(buffer)
        if not self._printer_parser._format(context, buffer):
            return False
        length = _unit_length(buffer, start)
        if length > self._pad_width:
            raise DateTimeException('Cannot print as output of %d characters exceeds pad width of %d' % (length, self._pad_width))
        if length < self._pad_width:
            buffer.insert(start, self._pad_char * (self._pad_width - length))
        return True

    def _parse(self, context, text, position):
        strict = context.strict
        if position > len(text):
            raise _exc('java.lang.IndexOutOfBoundsException')
        if position == len(text):
            return ~position
        end = position + self._pad_width
        if end > len(text):
            if strict:
                return ~position
            end = len(text)
        current = position
        while current < end and context.char_equals(text[current], self._pad_char):
            current += 1
        result = self._printer_parser._parse(context, text[:end], current)
        if result != end and strict:
            return ~(position + current)
        return result

    def toString(self):
        return 'Pad(%s,%d%s' % (self._printer_parser.toString(), self._pad_width, ')' if self._pad_char == ' ' else ",'%s')" % self._pad_char)


@java_class('java.time.format.DateTimeFormatterBuilder$SettingsParser')
class _SettingsParser(Enum):
    def _format(self, context, buffer):
        return True

    def _parse(self, context, text, position):
        ordinal = self._enum_ordinal
        if ordinal == 0:
            context.case_sensitive = True
        elif ordinal == 1:
            context.case_sensitive = False
        elif ordinal == 2:
            context.strict = True
        else:
            context.strict = False
        return position

    def toString(self):
        return ('ParseCaseSensitive(true)', 'ParseCaseSensitive(false)', 'ParseStrict(true)', 'ParseStrict(false)')[self._enum_ordinal]


define_enum(_SettingsParser, ('SENSITIVE', 'INSENSITIVE', 'STRICT', 'LENIENT'))


@java_class('java.time.format.DateTimeFormatterBuilder$DefaultValueParser')
class _DefaultValueParser(JavaObject):
    def __init__(self, field, value):
        self._field = field
        self._value = value

    def _format(self, context, buffer):
        return True

    def _parse(self, context, text, position):
        if context.get_parsed(self._field) is None:
            context.set_parsed_field(self._field, self._value, position, position)
        return position


@java_class('java.time.format.DateTimeFormatterBuilder$CharLiteralPrinterParser')
class _CharLiteralPrinterParser(JavaObject):
    def __init__(self, literal):
        self._literal = literal

    def _format(self, context, buffer):
        buffer.append(compose(self._literal))
        return True

    def _parse(self, context, text, position):
        if position == len(text):
            return ~position
        character = text[position]
        if character != self._literal:
            if context.case_sensitive or (_upper_char(character) != _upper_char(self._literal) and
                                          _lower_char(character) != _lower_char(self._literal)):
                return ~position
        return position + 1

    def toString(self):
        if self._literal == "'":
            return "''"
        return "'%s'" % compose(self._literal)


@java_class('java.time.format.DateTimeFormatterBuilder$StringLiteralPrinterParser')
class _StringLiteralPrinterParser(JavaObject):
    def __init__(self, literal):
        self._literal = literal
        self._units = utf16(literal)

    def _format(self, context, buffer):
        buffer.append(self._literal)
        return True

    def _parse(self, context, text, position):
        if position > len(text) or position < 0:
            raise _exc('java.lang.IndexOutOfBoundsException')
        if not context.sequence_equals(text, position, self._units, 0, len(self._units)):
            return ~position
        return position + len(self._units)

    def toString(self):
        return "'%s'" % self._literal.replace("'", "''")


@java_class('java.time.format.DateTimeFormatterBuilder$NumberPrinterParser')
class _NumberPrinterParser(JavaObject):
    def __init__(self, field, min_width, max_width, sign_style, subsequent_width=0):
        self._field = field
        self._min_width = min_width
        self._max_width = max_width
        self._sign_style = sign_style
        self._subsequent_width = subsequent_width

    def _with_fixed_width(self):
        if self._subsequent_width == -1:
            return self
        return _NumberPrinterParser(self._field, self._min_width, self._max_width, self._sign_style, -1)

    def _with_subsequent_width(self, subsequent_width):
        return _NumberPrinterParser(self._field, self._min_width, self._max_width, self._sign_style, self._subsequent_width + subsequent_width)

    def _value_of(self, context, value):
        return value

    def _format(self, context, buffer):
        value = context.value(self._field)
        if value is None:
            return False
        value = self._value_of(context, value)
        style = context.decimal_style()
        digits = str(abs(value))
        if len(digits) > self._max_width:
            raise DateTimeException('Field %s cannot be printed as the value %d exceeds the maximum print width of %d' % (
                _text(self._field), value, self._max_width))
        digits = style._convert_number(digits)
        sign = self._sign_style
        if value >= 0:
            if sign is SignStyle.EXCEEDS_PAD:
                if self._min_width < 19 and value >= _EXCEED_POINTS[self._min_width]:
                    buffer.append(style.getPositiveSign())
            elif sign is SignStyle.ALWAYS:
                buffer.append(style.getPositiveSign())
        elif sign in (SignStyle.NORMAL, SignStyle.EXCEEDS_PAD, SignStyle.ALWAYS):
            buffer.append(style.getNegativeSign())
        elif sign is SignStyle.NOT_NEGATIVE:
            raise DateTimeException('Field %s cannot be printed as the value %d cannot be negative according to the SignStyle' % (
                _text(self._field), value))
        if self._min_width > len(digits):
            buffer.append(style.getZeroDigit() * (self._min_width - len(digits)))
        buffer.append(digits)
        return True

    def _is_fixed_width(self, context):
        return self._subsequent_width == -1 or (self._subsequent_width > 0 and self._min_width == self._max_width and
                                                self._sign_style is SignStyle.NOT_NEGATIVE)

    def _parse(self, context, text, position):
        length = len(text)
        if position == length:
            return ~position
        style = context.decimal_style()
        sign = text[position]
        negative = positive = False
        if sign == style.getPositiveSign():
            if not self._sign_style._parse(True, context.strict, self._min_width == self._max_width):
                return ~position
            positive = True
            position += 1
        elif sign == style.getNegativeSign():
            if not self._sign_style._parse(False, context.strict, self._min_width == self._max_width):
                return ~position
            negative = True
            position += 1
        elif self._sign_style is SignStyle.ALWAYS and context.strict:
            return ~position
        fixed = context.strict or self._is_fixed_width(context)
        effective_min = self._min_width if fixed else 1
        minimum_end = position + effective_min
        if minimum_end > length:
            return ~position
        effective_max = (self._max_width if fixed else 9) + max(self._subsequent_width, 0)
        total = 0
        current = position
        for attempt in range(2):
            maximum_end = min(current + effective_max, length)
            while current < maximum_end:
                digit = style._convert_to_digit(text[current])
                current += 1
                if digit < 0:
                    current -= 1
                    if current < minimum_end:
                        return ~position
                    break
                total = total * 10 + digit
            if self._subsequent_width > 0 and attempt == 0:
                parsed_length = current - position
                effective_max = max(effective_min, parsed_length - self._subsequent_width)
                current = position
                total = 0
            else:
                break
        if negative:
            if total == 0 and context.strict:
                return ~(position - 1)
            total = -total
        elif self._sign_style is SignStyle.EXCEEDS_PAD and context.strict:
            parsed_length = current - position
            if positive:
                if parsed_length <= self._min_width:
                    return ~(position - 1)
            elif parsed_length > self._min_width:
                return ~position
        if current - position > 18 and _bit_length(total) > 63:
            total = -(-total // 10) if total < 0 else total // 10
            current -= 1
        return self._set_value(context, total, position, current)

    def _set_value(self, context, value, error_position, success_position):
        return context.set_parsed_field(self._field, value, error_position, success_position)

    def toString(self):
        field = _text(self._field)
        if self._min_width == 1 and self._max_width == 19 and self._sign_style is SignStyle.NORMAL:
            return 'Value(%s)' % field
        if self._min_width == self._max_width and self._sign_style is SignStyle.NOT_NEGATIVE:
            return 'Value(%s,%d)' % (field, self._min_width)
        return 'Value(%s,%d,%d,%s)' % (field, self._min_width, self._max_width, self._sign_style.toString())


_BASE_DATE = LocalDate.of(2000, 1, 1)


@java_class('java.time.format.DateTimeFormatterBuilder$ReducedPrinterParser')
class _ReducedPrinterParser(_NumberPrinterParser):
    def __init__(self, field, min_width, max_width, base_value, base_date, subsequent_width=0):
        _NumberPrinterParser.__init__(self, field, min_width, max_width, SignStyle.NOT_NEGATIVE, subsequent_width)
        self._base_value = base_value
        self._base_date = base_date

    @staticmethod
    def _create(field, min_width, max_width, base_value, base_date):
        if min_width < 1 or min_width > 10:
            raise _exc('java.lang.IllegalArgumentException', 'The minWidth must be from 1 to 10 inclusive but was %d' % min_width)
        if max_width < 1 or max_width > 10:
            raise _exc('java.lang.IllegalArgumentException', 'The maxWidth must be from 1 to 10 inclusive but was %d' % min_width)
        if max_width < min_width:
            raise _exc('java.lang.IllegalArgumentException', 'Maximum width must exceed or equal the minimum width but %d < %d' % (max_width, min_width))
        if base_date is None:
            if not field.range().isValidValue(base_value):
                raise _exc('java.lang.IllegalArgumentException', 'The base value must be within the range of the field')
            if base_value + _EXCEED_POINTS[max_width] > java_time._INT_MAX:
                raise DateTimeException('Unable to add printer-parser as the range exceeds the capacity of an int')
        return _ReducedPrinterParser(field, min_width, max_width, base_value, base_date)

    def _value_of(self, context, value):
        absolute = abs(value)
        base_value = self._base_value
        if self._base_date is not None:
            chronology = java_time.Chronology._from(context.temporal)
            base_value = chronology.date(self._base_date).get(self._field)
        if base_value <= value < base_value + _EXCEED_POINTS[self._min_width]:
            return absolute % _EXCEED_POINTS[self._min_width]
        return absolute % _EXCEED_POINTS[self._max_width]

    def _set_value(self, context, value, error_position, success_position):
        base_value = self._base_value
        if self._base_date is not None:
            chronology = context.effective_chronology()
            base_value = chronology.date(self._base_date).get(self._field)
            initial = value
            context.add_chrono_listener(lambda chronology: self._set_value(context, initial, error_position, success_position))
        parsed_length = success_position - error_position
        if parsed_length == self._min_width and value >= 0:
            span = _EXCEED_POINTS[self._min_width]
            last_part = java_time._tmod(base_value, span)
            base_part = base_value - last_part
            if base_value > 0:
                value = base_part + value
            else:
                value = base_part - value
            if value < base_value:
                value += span
        return context.set_parsed_field(self._field, value, error_position, success_position)

    def _with_fixed_width(self):
        if self._subsequent_width == -1:
            return self
        return _ReducedPrinterParser(self._field, self._min_width, self._max_width, self._base_value, self._base_date, -1)

    def _with_subsequent_width(self, subsequent_width):
        return _ReducedPrinterParser(self._field, self._min_width, self._max_width, self._base_value, self._base_date,
                                     self._subsequent_width + subsequent_width)

    def _is_fixed_width(self, context):
        if not context.strict:
            return False
        return _NumberPrinterParser._is_fixed_width(self, context)

    def toString(self):
        base = _text(self._base_date) if self._base_date is not None else str(self._base_value)
        return 'ReducedValue(%s,%d,%d,%s)' % (_text(self._field), self._min_width, self._max_width, base)


@java_class('java.time.format.DateTimeFormatterBuilder$FractionPrinterParser')
class _FractionPrinterParser(_NumberPrinterParser):
    def __init__(self, field, min_width, max_width, decimal_point, subsequent_width=0):
        _NumberPrinterParser.__init__(self, field, min_width, max_width, SignStyle.NOT_NEGATIVE, subsequent_width)
        self._decimal_point = decimal_point

    @staticmethod
    def _create(field, min_width, max_width, decimal_point):
        _require(field, 'field')
        if not field.range().isFixed():
            raise _exc('java.lang.IllegalArgumentException', 'Field must have a fixed set of values: ' + _text(field))
        if min_width < 0 or min_width > 9:
            raise _exc('java.lang.IllegalArgumentException', 'Minimum width must be from 0 to 9 inclusive but was %d' % min_width)
        if max_width < 1 or max_width > 9:
            raise _exc('java.lang.IllegalArgumentException', 'Maximum width must be from 1 to 9 inclusive but was %d' % max_width)
        if max_width < min_width:
            raise _exc('java.lang.IllegalArgumentException', 'Maximum width must exceed or equal the minimum width but %d < %d' % (max_width, min_width))
        return _FractionPrinterParser(field, min_width, max_width, bool(decimal_point))

    def _with_fixed_width(self):
        if self._subsequent_width == -1:
            return self
        return _FractionPrinterParser(self._field, self._min_width, self._max_width, self._decimal_point, -1)

    def _with_subsequent_width(self, subsequent_width):
        return _FractionPrinterParser(self._field, self._min_width, self._max_width, self._decimal_point, self._subsequent_width + subsequent_width)

    def _is_fixed_width(self, context):
        return context.strict and self._min_width == self._max_width and not self._decimal_point

    def _format(self, context, buffer):
        value = context.value(self._field)
        if value is None:
            return False
        style = context.decimal_style()
        value_range = self._field.range()
        value_range.checkValidValue(value, self._field)
        minimum = value_range.getMinimum()
        span = value_range.getMaximum() - minimum + 1
        digits = '%09d' % (((value - minimum) * 1000000000) // span)
        digits = digits.rstrip('0')
        if not digits:
            if self._min_width > 0:
                if self._decimal_point:
                    buffer.append(style.getDecimalSeparator())
                buffer.append(style.getZeroDigit() * self._min_width)
        else:
            scale = min(max(len(digits), self._min_width), self._max_width)
            digits = (digits + '0' * scale)[:scale]
            if self._decimal_point:
                buffer.append(style.getDecimalSeparator())
            buffer.append(style._convert_number(digits))
        return True

    def _parse(self, context, text, position):
        fixed = context.strict or self._is_fixed_width(context)
        effective_min = self._min_width if fixed else 0
        effective_max = self._max_width if fixed else 9
        length = len(text)
        if position == length:
            return ~position if effective_min > 0 else position
        if self._decimal_point:
            if text[position] != context.decimal_style().getDecimalSeparator():
                return ~position if effective_min > 0 else position
            position += 1
        minimum_end = position + effective_min
        if minimum_end > length:
            return ~position
        maximum_end = min(position + effective_max, length)
        total = 0
        current = position
        style = context.decimal_style()
        while current < maximum_end:
            digit = style._convert_to_digit(text[current])
            current += 1
            if digit < 0:
                if current < minimum_end:
                    return ~position
                current -= 1
                break
            total = total * 10 + digit
        value_range = self._field.range()
        minimum = value_range.getMinimum()
        span = value_range.getMaximum() - minimum + 1
        value = (total * span) // (10 ** (current - position)) + minimum
        return context.set_parsed_field(self._field, value, position, current)

    def toString(self):
        return 'Fraction(%s,%d,%d%s)' % (_text(self._field), self._min_width, self._max_width, ',DecimalPoint' if self._decimal_point else '')


@java_class('java.time.format.DateTimeFormatterBuilder$TextPrinterParser')
class _TextPrinterParser(JavaObject):
    def __init__(self, field, text_style, provider):
        self._field = field
        self._text_style = text_style
        self._provider = provider
        self._number_printer_parser = None

    def _format(self, context, buffer):
        value = context.value(self._field)
        if value is None:
            return False
        text = self._provider.text(self._field, value, self._text_style, context.locale())
        if text is None:
            return self._numbers()._format(context, buffer)
        buffer.append(text)
        return True

    def _parse(self, context, text, position):
        length = len(text)
        if position < 0 or position > length:
            raise _exc('java.lang.IndexOutOfBoundsException')
        style = self._text_style if context.strict else None
        chronology = context.effective_chronology()
        entries = self._provider.entries(self._field, style, context.locale())
        if entries is not None:
            for entry_text, value in entries:
                if context.sequence_equals(entry_text, 0, text, position, len(entry_text)):
                    return context.set_parsed_field(self._field, value, position, position + len(entry_text))
            if self._field is ChronoField.ERA and not context.strict:
                for era in chronology.eras():
                    name = utf16(era.toString())
                    if context.sequence_equals(name, 0, text, position, len(name)):
                        return context.set_parsed_field(self._field, era.getValue(), position, position + len(name))
            if context.strict:
                return ~position
        return self._numbers()._parse(context, text, position)

    def _numbers(self):
        if self._number_printer_parser is None:
            self._number_printer_parser = _NumberPrinterParser(self._field, 1, 19, SignStyle.NORMAL)
        return self._number_printer_parser

    def toString(self):
        if self._text_style is TextStyle.FULL:
            return 'Text(%s)' % _text(self._field)
        return 'Text(%s,%s)' % (_text(self._field), self._text_style.toString())


_OFFSET_PATTERNS = ('+HH', '+HHmm', '+HH:mm', '+HHMM', '+HH:MM', '+HHMMss', '+HH:MM:ss', '+HHMMSS', '+HH:MM:SS', '+HHmmss', '+HH:mm:ss',
                    '+H', '+Hmm', '+H:mm', '+HMM', '+H:MM', '+HMMss', '+H:MM:ss', '+HMMSS', '+H:MM:SS', '+Hmmss', '+H:mm:ss')


def _two_digits(colon, value):
    return (':' if colon else '') + chr(value // 10 + 48) + chr(value % 10 + 48)


@java_class('java.time.format.DateTimeFormatterBuilder$OffsetIdPrinterParser')
class _OffsetIdPrinterParser(JavaObject):
    def __init__(self, pattern, no_offset_text):
        _require(pattern, 'pattern')
        _require(no_offset_text, 'noOffsetText')
        if pattern not in _OFFSET_PATTERNS:
            raise _exc('java.lang.IllegalArgumentException', 'Invalid zone offset pattern: ' + pattern)
        self._type = _OFFSET_PATTERNS.index(pattern)
        self._style = self._type % 11
        self._no_offset_text = no_offset_text
        self._no_offset_units = utf16(no_offset_text)

    def _padded_hour(self):
        return self._type < 11

    def _colon(self):
        return self._style > 0 and self._style % 2 == 0

    def _format(self, context, buffer):
        offset = context.value(ChronoField.OFFSET_SECONDS)
        if offset is None:
            return False
        total = java_time._int(offset)
        if total == 0:
            buffer.append(self._no_offset_text)
            return True
        hours = abs(java_time._tmod(java_time._tdiv(total, 3600), 100))
        minutes = abs(java_time._tmod(java_time._tdiv(total, 60), 60))
        seconds = abs(java_time._tmod(total, 60))
        output = hours
        text = '-' if total < 0 else '+'
        if self._padded_hour() or hours >= 10:
            text += _two_digits(False, hours)
        else:
            text += chr(hours + 48)
        style = self._style
        if (3 <= style <= 8) or (style >= 9 and seconds > 0) or (style >= 1 and minutes > 0):
            text += _two_digits(self._colon(), minutes)
            output += minutes
            if style == 7 or style == 8 or (style >= 5 and seconds > 0):
                text += _two_digits(self._colon(), seconds)
                output += seconds
        buffer.append(self._no_offset_text if output == 0 else text)
        return True

    def _parse(self, context, text, position):
        length = len(text)
        no_offset_length = len(self._no_offset_units)
        if no_offset_length == 0:
            if position == length:
                return context.set_parsed_field(ChronoField.OFFSET_SECONDS, 0, position, position)
        else:
            if position == length:
                return ~position
            if context.sequence_equals(text, position, self._no_offset_units, 0, no_offset_length):
                return context.set_parsed_field(ChronoField.OFFSET_SECONDS, 0, position, position + no_offset_length)
        sign = text[position]
        if sign in '+-':
            negative = -1 if sign == '-' else 1
            colon = self._colon()
            padded = self._padded_hour()
            state = [position + 1, 0, 0, 0]
            parse_type = self._type
            if not context.strict:
                if padded:
                    if colon or (parse_type == 0 and length > position + 3 and text[position + 3] == ':'):
                        colon = True
                        parse_type = 10
                    else:
                        parse_type = 9
                else:
                    if colon or (parse_type == 11 and length > position + 3 and (text[position + 2] == ':' or text[position + 3] == ':')):
                        colon = True
                        parse_type = 21
                    else:
                        parse_type = 20
            if parse_type in (0, 11):
                self._parse_hour(text, padded, state)
            elif parse_type in (1, 2, 13):
                self._parse_hour(text, padded, state)
                self._parse_minute(text, colon, False, state)
            elif parse_type in (3, 4, 15):
                self._parse_hour(text, padded, state)
                self._parse_minute(text, colon, True, state)
            elif parse_type in (5, 6, 17):
                self._parse_hour(text, padded, state)
                self._parse_minute(text, colon, True, state)
                self._parse_second(text, colon, False, state)
            elif parse_type in (7, 8, 19):
                self._parse_hour(text, padded, state)
                self._parse_minute(text, colon, True, state)
                self._parse_second(text, colon, True, state)
            elif parse_type in (9, 10, 21):
                self._parse_hour(text, padded, state)
                if self._parse_digits(text, colon, 2, state):
                    self._parse_digits(text, colon, 3, state)
            elif parse_type == 12:
                self._parse_variable(text, 1, 4, state)
            elif parse_type == 14:
                self._parse_variable(text, 3, 4, state)
            elif parse_type == 16:
                self._parse_variable(text, 3, 6, state)
            elif parse_type == 18:
                self._parse_variable(text, 5, 6, state)
            elif parse_type == 20:
                self._parse_variable(text, 1, 6, state)
            if state[0] > 0:
                if state[1] > 23 or state[2] > 59 or state[3] > 59:
                    raise DateTimeException('Value out of range: Hour[0-23], Minute[0-59], Second[0-59]')
                offset = negative * (state[1] * 3600 + state[2] * 60 + state[3])
                return context.set_parsed_field(ChronoField.OFFSET_SECONDS, offset, position, state[0])
        if no_offset_length == 0:
            return context.set_parsed_field(ChronoField.OFFSET_SECONDS, 0, position, position)
        return ~position

    def _parse_hour(self, text, padded, state):
        if padded:
            if not self._parse_digits(text, False, 1, state):
                state[0] = ~state[0]
        else:
            self._parse_variable(text, 1, 2, state)

    def _parse_minute(self, text, colon, mandatory, state):
        if not self._parse_digits(text, colon, 2, state) and mandatory:
            state[0] = ~state[0]

    def _parse_second(self, text, colon, mandatory, state):
        if not self._parse_digits(text, colon, 3, state) and mandatory:
            state[0] = ~state[0]

    @staticmethod
    def _parse_digits(text, colon, index, state):
        position = state[0]
        if position < 0:
            return True
        if colon and index != 1:
            if position + 1 > len(text) or text[position] != ':':
                return False
            position += 1
        if position + 2 > len(text):
            return False
        first, second = text[position], text[position + 1]
        position += 2
        if not ('0' <= first <= '9' and '0' <= second <= '9'):
            return False
        value = (ord(first) - 48) * 10 + ord(second) - 48
        if value > 59:
            return False
        state[index] = value
        state[0] = position
        return True

    @staticmethod
    def _parse_variable(text, minimum_digits, maximum_digits, state):
        position = state[0]
        digits = []
        for _index in range(maximum_digits):
            if position + 1 > len(text):
                break
            character = text[position]
            if not '0' <= character <= '9':
                break
            digits.append(ord(character) - 48)
            position += 1
        available = len(digits)
        if available < minimum_digits:
            state[0] = ~state[0]
            return
        if available == 1:
            state[1] = digits[0]
        elif available == 2:
            state[1] = digits[0] * 10 + digits[1]
        elif available == 3:
            state[1] = digits[0]
            state[2] = digits[1] * 10 + digits[2]
        elif available == 4:
            state[1] = digits[0] * 10 + digits[1]
            state[2] = digits[2] * 10 + digits[3]
        elif available == 5:
            state[1] = digits[0]
            state[2] = digits[1] * 10 + digits[2]
            state[3] = digits[3] * 10 + digits[4]
        elif available == 6:
            state[1] = digits[0] * 10 + digits[1]
            state[2] = digits[2] * 10 + digits[3]
            state[3] = digits[4] * 10 + digits[5]
        state[0] = position

    def toString(self):
        return "Offset(%s,'%s')" % (_OFFSET_PATTERNS[self._type], self._no_offset_text.replace("'", "''"))


_OFFSET_ID_Z = _OffsetIdPrinterParser('+HH:MM:ss', 'Z')
_OFFSET_ID_ZERO = _OffsetIdPrinterParser('+HH:MM:ss', '0')


def _digit_at(text, position):
    if position >= len(text):
        raise java_lang.StringIndexOutOfBoundsException('length=%d; index=%d' % (len(text), position))
    character = text[position]
    return ord(character) - 48 if '0' <= character <= '9' else -1


def _char_at(text, position):
    if position >= len(text):
        raise java_lang.StringIndexOutOfBoundsException('length=%d; index=%d' % (len(text), position))
    return text[position]


@java_class('java.time.format.DateTimeFormatterBuilder$LocalizedOffsetIdPrinterParser')
class _LocalizedOffsetIdPrinterParser(JavaObject):
    def __init__(self, style):
        self._style = style

    def _format(self, context, buffer):
        offset = context.value(ChronoField.OFFSET_SECONDS)
        if offset is None:
            return False
        text = 'GMT'
        total = java_time._int(offset)
        if total != 0:
            hours = abs(java_time._tmod(java_time._tdiv(total, 3600), 100))
            minutes = abs(java_time._tmod(java_time._tdiv(total, 60), 60))
            seconds = abs(java_time._tmod(total, 60))
            text += '-' if total < 0 else '+'
            if self._style is TextStyle.FULL:
                text += '%02d:%02d' % (hours, minutes)
                if seconds != 0:
                    text += ':%02d' % seconds
            else:
                text += str(hours)
                if minutes != 0 or seconds != 0:
                    text += ':%02d' % minutes
                    if seconds != 0:
                        text += ':%02d' % seconds
        buffer.append(text)
        return True

    def _parse(self, context, text, position):
        current = position
        end = len(text)
        if not context.sequence_equals(text, current, 'GMT', 0, 3):
            return ~position
        current += 3
        if current == end:
            return context.set_parsed_field(ChronoField.OFFSET_SECONDS, 0, position, current)
        sign = text[current]
        if sign == '+':
            negative = 1
        elif sign == '-':
            negative = -1
        else:
            return context.set_parsed_field(ChronoField.OFFSET_SECONDS, 0, position, current)
        current += 1
        hours = minutes = seconds = 0
        if self._style is TextStyle.FULL:
            first = _digit_at(text, current)
            second = _digit_at(text, current + 1)
            current += 2
            if first < 0 or second < 0:
                return ~position
            if _char_at(text, current) != ':':
                return ~position
            current += 1
            hours = first * 10 + second
            first = _digit_at(text, current)
            second = _digit_at(text, current + 1)
            current += 2
            if first < 0 or second < 0:
                return ~position
            minutes = first * 10 + second
            if current + 2 < end and text[current] == ':':
                first, second = _digit_at(text, current + 1), _digit_at(text, current + 2)
                if first >= 0 and second >= 0:
                    seconds = first * 10 + second
                    current += 3
        else:
            hours = _digit_at(text, current)
            current += 1
            if hours < 0:
                return ~position
            if current < end:
                second_digit = _digit_at(text, current)
                if second_digit >= 0:
                    hours = hours * 10 + second_digit
                    current += 1
                if current + 2 < end and text[current] == ':':
                    first, second = _digit_at(text, current + 1), _digit_at(text, current + 2)
                    if first >= 0 and second >= 0:
                        minutes = first * 10 + second
                        current += 3
                        if current + 2 < end and text[current] == ':':
                            first, second = _digit_at(text, current + 1), _digit_at(text, current + 2)
                            if first >= 0 and second >= 0:
                                seconds = first * 10 + second
                                current += 3
        offset = negative * (hours * 3600 + minutes * 60 + seconds)
        return context.set_parsed_field(ChronoField.OFFSET_SECONDS, offset, position, current)

    def toString(self):
        return 'LocalizedOffset(%s)' % self._style.toString()


@java_class('java.time.format.DateTimeFormatterBuilder$InstantPrinterParser')
class _InstantPrinterParser(JavaObject):
    def __init__(self, fractional_digits):
        self._fractional_digits = fractional_digits

    def _format(self, context, buffer):
        seconds = context.value(ChronoField.INSTANT_SECONDS)
        nanos = None
        if context.temporal.isSupported(ChronoField.NANO_OF_SECOND):
            nanos = context.temporal.getLong(ChronoField.NANO_OF_SECOND)
        if seconds is None:
            return False
        nano = ChronoField.NANO_OF_SECOND.checkValidIntValue(nanos if nanos is not None else 0)
        buffer.append(java_time.instant_text(seconds, nano, self._fractional_digits))
        return True

    def _parse(self, context, text, position):
        minimum = 0 if self._fractional_digits < 0 else self._fractional_digits
        maximum = 9 if self._fractional_digits < 0 else self._fractional_digits
        parser = (DateTimeFormatterBuilder().append(DateTimeFormatter.ISO_LOCAL_DATE).appendLiteral('T').appendValue(ChronoField.HOUR_OF_DAY, 2)
                  .appendLiteral(':').appendValue(ChronoField.MINUTE_OF_HOUR, 2).appendLiteral(':').appendValue(ChronoField.SECOND_OF_MINUTE, 2)
                  .appendFraction(ChronoField.NANO_OF_SECOND, minimum, maximum, True).appendOffsetId().toFormatter()._printer_parser(False))
        inner = context.copy()
        current = parser._parse(inner, text, position)
        if current < 0:
            return current
        year_parsed = inner.get_parsed(ChronoField.YEAR)
        month = inner.get_parsed(ChronoField.MONTH_OF_YEAR)
        day = inner.get_parsed(ChronoField.DAY_OF_MONTH)
        hour = inner.get_parsed(ChronoField.HOUR_OF_DAY)
        minute = inner.get_parsed(ChronoField.MINUTE_OF_HOUR)
        second_value = inner.get_parsed(ChronoField.SECOND_OF_MINUTE)
        nano_value = inner.get_parsed(ChronoField.NANO_OF_SECOND)
        second = second_value if second_value is not None else 0
        nano = nano_value if nano_value is not None else 0
        offset = inner.get_parsed(ChronoField.OFFSET_SECONDS)
        days = 0
        if hour == 24 and minute == 0 and second == 0 and nano == 0:
            hour = 0
            days = 1
        elif hour == 23 and minute == 59 and second == 60:
            context.set_parsed_leap_second()
            second = 59
        year = java_time._tmod(jcollections._int32(year_parsed), 10000)
        try:
            local = LocalDateTime.of(year, month, day, hour, minute, second, 0).plusDays(days)
            instant_seconds = local.toEpochSecond(ZoneOffset.ofTotalSeconds(offset))
            instant_seconds += java_time._mul(java_time._tdiv(year_parsed, 10000), _SECONDS_PER_10000_YEARS)
        except java_lang.RuntimeException:
            return ~position
        success = context.set_parsed_field(ChronoField.INSTANT_SECONDS, instant_seconds, position, current)
        return context.set_parsed_field(ChronoField.NANO_OF_SECOND, nano, position, success)

    def toString(self):
        return 'Instant()'


class _PrefixTree(object):
    def __init__(self, case_sensitive):
        self._case_sensitive = case_sensitive
        self._entries = {}
        self._lengths = set()

    def _key(self, units):
        return units if self._case_sensitive else ''.join(_lower_char(_upper_char(character)) for character in units)

    def add(self, text, value):
        units = utf16(text)
        if not units:
            return
        self._entries[self._key(units)] = value
        self._lengths.add(len(units))

    def match(self, text, position):
        available = len(text) - position
        for length in sorted(self._lengths, reverse=True):
            if length > available:
                continue
            value = self._entries.get(self._key(text[position:position + length]))
            if value is not None:
                return value, position + length
        return None


_trees = {}


def _region_tree(case_sensitive):
    identifiers = ZoneRulesProvider._identifiers()
    key = ('region', case_sensitive, len(identifiers))
    with _cache_lock:
        cached = _trees.get(key)
    if cached is None:
        cached = _PrefixTree(case_sensitive)
        for identifier in sorted(identifiers):
            cached.add(identifier, identifier)
        with _cache_lock:
            _trees[key] = cached
    return cached


@java_class('java.time.format.DateTimeFormatterBuilder$ZoneIdPrinterParser')
class _ZoneIdPrinterParser(JavaObject):
    def __init__(self, query, description):
        self._query = query
        self._description = description

    def _format(self, context, buffer):
        zone = context.query_value(self._query)
        if zone is None:
            return False
        buffer.append(zone.getId())
        return True

    def _tree(self, context):
        return _region_tree(context.case_sensitive)

    def _parse(self, context, text, position):
        length = len(text)
        if position > length:
            raise _exc('java.lang.IndexOutOfBoundsException')
        if position == length:
            return ~position
        next_char = text[position]
        if next_char in '+-':
            return self._parse_offset_based(context, text, position, position, _OFFSET_ID_Z)
        if length >= position + 2:
            next_next = text[position + 1]
            if context.char_equals(next_char, 'U') and context.char_equals(next_next, 'T'):
                if length >= position + 3 and context.char_equals(text[position + 2], 'C'):
                    if not isinstance(self, _ZoneTextPrinterParser):
                        return self._parse_offset_based(context, text, position, position + 3, _OFFSET_ID_ZERO)
                else:
                    return self._parse_offset_based(context, text, position, position + 2, _OFFSET_ID_ZERO)
            elif (context.char_equals(next_char, 'G') and length >= position + 3 and context.char_equals(next_next, 'M') and
                  context.char_equals(text[position + 2], 'T')):
                if length >= position + 4 and context.char_equals(text[position + 3], '0'):
                    context.set_parsed_zone(ZoneId.of('GMT0'))
                    return position + 4
                return self._parse_offset_based(context, text, position, position + 3, _OFFSET_ID_ZERO)
        found = self._tree(context).match(text, position)
        if found is None:
            if context.char_equals(next_char, 'Z'):
                context.set_parsed_zone(ZoneOffset.UTC)
                return position + 1
            return ~position
        context.set_parsed_zone(ZoneId.of(found[0]))
        return found[1]

    @staticmethod
    def _parse_offset_based(context, text, prefix_position, position, parser):
        prefix = compose(text[prefix_position:position]).upper()
        if position >= len(text):
            context.set_parsed_zone(ZoneId.of(prefix))
            return position
        if text[position] == '0' or context.char_equals(text[position], 'Z'):
            context.set_parsed_zone(ZoneId.of(prefix))
            return position
        inner = context.copy()
        end = parser._parse(inner, text, position)
        try:
            if end < 0:
                if parser is _OFFSET_ID_Z:
                    return ~prefix_position
                context.set_parsed_zone(ZoneId.of(prefix))
                return position
            offset = ZoneOffset.ofTotalSeconds(inner.get_parsed(ChronoField.OFFSET_SECONDS))
            context.set_parsed_zone(ZoneId.ofOffset(prefix, offset))
            return end
        except DateTimeException:
            return ~prefix_position

    def toString(self):
        return self._description


_STANDARD, _DAYLIGHT, _GENERIC = 0, 1, 2
_zone_name_cache = {}


def _reference_millis():
    now = int(time.time() * 1000)
    return now - now % 86400000


def _generic_name(identifier, zone_id, pattern, millis):
    try:
        name = _icu_format(identifier, pattern, millis, zone_id)
        location = _icu_format(identifier, 'VVVV', millis, zone_id)
        gmt = _icu_format(identifier, 'ZZZZ', millis, zone_id)
        short_gmt = _icu_format(identifier, 'O', millis, zone_id)
    except (OSError, native_icu.ICUError):
        return None
    if not name or name in (location, gmt, short_gmt):
        return None
    return name


def _raw_zone_names(zone_id, locale):
    from onegram.emulation import java_timezone
    key = (zone_id, _locale_key(locale))
    with _cache_lock:
        cached = _zone_name_cache.get(key)
    if cached is not None:
        return cached
    zone = java_timezone.TimeZone.getTimeZone(zone_id)
    raw, savings = zone.getRawOffset(), zone.getDSTSavings()
    identifier = _locale_key(locale)
    millis = _reference_millis()
    names = (java_timezone.localized_name(zone_id, False, java_timezone.LONG, locale, raw),
             java_timezone.localized_name(zone_id, False, java_timezone.SHORT, locale, raw),
             java_timezone.localized_name(zone_id, True, java_timezone.LONG, locale, raw + savings),
             java_timezone.localized_name(zone_id, True, java_timezone.SHORT, locale, raw + savings),
             _generic_name(identifier, zone_id, 'vvvv', millis), _generic_name(identifier, zone_id, 'v', millis))
    with _cache_lock:
        _zone_name_cache[key] = names
    return names


def _display_zone_names(zone_id, locale):
    from onegram.emulation import java_timezone
    names = [zone_id] + list(_raw_zone_names(zone_id, locale))
    if any(name is None for name in names[1:5]):
        zone = java_timezone.TimeZone.getTimeZone(zone_id)
        standard = java_timezone.create_gmt_offset_string(True, True, zone.getRawOffset())
        daylight = java_timezone.create_gmt_offset_string(True, True, zone.getRawOffset() + zone.getDSTSavings())
        names[1] = names[1] if names[1] is not None else standard
        names[2] = names[2] if names[2] is not None else standard
        names[3] = names[3] if names[3] is not None else daylight
        names[4] = names[4] if names[4] is not None else daylight
    if names[5] is None:
        names[5] = names[0]
    if names[6] is None:
        names[6] = names[0]
    return names


@java_class('java.time.format.DateTimeFormatterBuilder$ZoneTextPrinterParser')
class _ZoneTextPrinterParser(_ZoneIdPrinterParser):
    def __init__(self, text_style, preferred_zones, generic):
        _ZoneIdPrinterParser.__init__(self, TemporalQueries.ZONE_ID, 'ZoneText(%s)' % text_style.toString())
        self._text_style = _require(text_style, 'textStyle')
        self._generic = generic
        self._preferred_zones = None
        if preferred_zones is not None:
            self._preferred_zones = set(zone.getId() for zone in preferred_zones)

    def _display_name(self, zone_id, kind, locale):
        if self._text_style is TextStyle.NARROW:
            return None
        names = _display_zone_names(zone_id, locale)
        index = self._text_style._zone_name_style_index()
        if kind == _STANDARD:
            return names[index + 1]
        if kind == _DAYLIGHT:
            return names[index + 3]
        return names[index + 5]

    def _format(self, context, buffer):
        zone = context.query_value(TemporalQueries.ZONE_ID)
        if zone is None:
            return False
        name = zone.getId()
        if not isinstance(zone, ZoneOffset):
            temporal = context.temporal
            kind = _GENERIC
            if not self._generic:
                if temporal.isSupported(ChronoField.INSTANT_SECONDS):
                    kind = _DAYLIGHT if zone.getRules().isDaylightSavings(Instant._from(temporal)) else _STANDARD
                elif temporal.isSupported(ChronoField.EPOCH_DAY) and temporal.isSupported(ChronoField.NANO_OF_DAY):
                    date = LocalDate.ofEpochDay(temporal.getLong(ChronoField.EPOCH_DAY))
                    local = date.atTime(LocalTime.ofNanoOfDay(temporal.getLong(ChronoField.NANO_OF_DAY)))
                    if zone.getRules().getTransition(local) is None:
                        kind = _DAYLIGHT if zone.getRules().isDaylightSavings(local.atZone(zone).toInstant()) else _STANDARD
            display = self._display_name(name, kind, context.locale())
            if display is not None:
                name = display
        buffer.append(name)
        return True

    def _tree(self, context):
        identifiers = ZoneRulesProvider._identifiers()
        key = ('text', context.case_sensitive, _locale_key(context.locale()), self._generic,
               None if self._preferred_zones is None else tuple(sorted(self._preferred_zones)), len(identifiers))
        with _cache_lock:
            cached = _trees.get(key)
        if cached is not None:
            return cached
        tree = _PrefixTree(context.case_sensitive)
        locale = context.locale()
        selected = (4, 5) if self._generic else (0, 1, 2, 3)
        ordered = sorted(identifiers)
        for zone_id in ordered:
            tree.add(zone_id, zone_id)
            names = _raw_zone_names(zone_id, locale)
            for index in selected:
                if names[index] is not None:
                    tree.add(names[index], zone_id)
        if self._preferred_zones is not None:
            for zone_id in ordered:
                if zone_id not in self._preferred_zones:
                    continue
                names = _raw_zone_names(zone_id, locale)
                for index in selected:
                    if names[index] is not None:
                        tree.add(names[index], zone_id)
        with _cache_lock:
            _trees[key] = tree
        return tree


@java_class('java.time.format.DateTimeFormatterBuilder$ChronoPrinterParser')
class _ChronoPrinterParser(JavaObject):
    def __init__(self, text_style):
        self._text_style = text_style

    def _format(self, context, buffer):
        chronology = context.query_value(TemporalQueries.CHRONO)
        if chronology is None:
            return False
        if self._text_style is None:
            buffer.append(chronology.getId())
        else:
            buffer.append(_chronology_name(chronology, context.locale()))
        return True

    def _parse(self, context, text, position):
        if position < 0 or position > len(text):
            raise _exc('java.lang.IndexOutOfBoundsException')
        best = None
        best_length = -1
        for chronology in java_time.Chronology.getAvailableChronologies():
            name = chronology.getId() if self._text_style is None else _chronology_name(chronology, context.locale())
            units = utf16(name)
            if len(units) > best_length and context.sequence_equals(text, position, units, 0, len(units)):
                best = chronology
                best_length = len(units)
        if best is None:
            return ~position
        context.set_parsed_chronology(best)
        return position + best_length


_localized_formatters = {}


def _icu_style(style):
    return -1 if style is None else style.ordinal()


def _remove_day_period(pattern):
    result = []
    previous = ' '
    quoted = False
    for index, current in enumerate(pattern):
        if quoted:
            if current == "'":
                quoted = False
            result.append(current)
            continue
        if current == ' ':
            if index == 0 or previous not in 'Bb':
                result.append(current)
        elif current == "'":
            quoted = True
            result.append(current)
        elif current not in 'Bb':
            result.append(current)
        previous = current
    if result and result[-1] == ' ':
        del result[-1]
    return ''.join(result)


def _replace_symbol(pattern, existing, replacement):
    if "'" not in pattern:
        return pattern.replace(existing, replacement)
    result = []
    quoted = False
    for current in pattern:
        if quoted:
            if current == "'":
                quoted = False
        elif current == "'":
            quoted = True
        elif current == existing:
            current = replacement
        result.append(current)
    return ''.join(result)


def _transform_day_period(pattern):
    has_upper = 'B' in pattern
    has_lower = 'b' in pattern
    if not has_upper and not has_lower:
        return pattern
    if 'H' in pattern:
        return _remove_day_period(pattern)
    if 'h' in pattern:
        if has_lower:
            pattern = _replace_symbol(pattern, 'b', 'a')
        if has_upper:
            pattern = _replace_symbol(pattern, 'B', 'a')
    return pattern


def _quote_hash_sign(pattern):
    if '#' not in pattern:
        return pattern
    result = []
    quoted = False
    for current in pattern:
        if quoted:
            if current == "'":
                quoted = False
            result.append(current)
        elif current == '#':
            result.append("'#'")
        else:
            if current == "'":
                quoted = True
            result.append(current)
    return ''.join(result)


def java_time_pattern(pattern):
    return _quote_hash_sign(_transform_day_period(pattern))


def _calendar_identifier(locale, chronology):
    calendar_type = 'gregorian' if isinstance(chronology, IsoChronology) else chronology.getCalendarType()
    identifier = _locale_key(locale)
    base, separator, keywords = identifier.partition('@')
    entries = [entry for entry in keywords.split(';') if entry and not entry.startswith('calendar=')] if separator else []
    entries.append('calendar=' + calendar_type)
    return base + '@' + ';'.join(sorted(entries))


def localized_pattern(date_style, time_style, chronology, locale):
    try:
        pattern = native_icu_data.date_pattern(_calendar_identifier(locale, chronology), _icu_style(date_style), _icu_style(time_style))
    except (OSError, native_icu.ICUError) as error:
        raise DateTimeException('Unable to obtain localized pattern: ' + str(error))
    return java_time_pattern(pattern)


@java_class('java.time.format.DateTimeFormatterBuilder$LocalizedPrinterParser')
class _LocalizedPrinterParser(JavaObject):
    def __init__(self, date_style, time_style):
        self._date_style = date_style
        self._time_style = time_style

    def _formatter(self, locale, chronology):
        key = (chronology.getId(), _locale_key(locale), locale.toLanguageTag(), _text(self._date_style), _text(self._time_style))
        with _cache_lock:
            formatter = _localized_formatters.get(key)
        if formatter is None:
            pattern = localized_pattern(self._date_style, self._time_style, chronology, locale)
            formatter = DateTimeFormatterBuilder().appendPattern(pattern).toFormatter(locale)
            with _cache_lock:
                formatter = _localized_formatters.setdefault(key, formatter)
        return formatter

    def _format(self, context, buffer):
        chronology = java_time.Chronology._from(context.temporal)
        return self._formatter(context.locale(), chronology)._printer_parser(False)._format(context, buffer)

    def _parse(self, context, text, position):
        chronology = context.effective_chronology()
        return self._formatter(context.locale(), chronology)._printer_parser(False)._parse(context, text, position)

    def toString(self):
        return 'Localized(%s,%s)' % ('' if self._date_style is None else self._date_style.toString(),
                                     '' if self._time_style is None else self._time_style.toString())


@java_class('java.time.format.DateTimeFormatterBuilder$WeekBasedFieldPrinterParser')
class _WeekBasedFieldPrinterParser(_NumberPrinterParser):
    def __init__(self, letter, count, min_width, max_width, subsequent_width=0):
        _NumberPrinterParser.__init__(self, None, min_width, max_width, SignStyle.NOT_NEGATIVE, subsequent_width)
        self._letter = letter
        self._count = count

    def _with_fixed_width(self):
        if self._subsequent_width == -1:
            return self
        return _WeekBasedFieldPrinterParser(self._letter, self._count, self._min_width, self._max_width, -1)

    def _with_subsequent_width(self, subsequent_width):
        return _WeekBasedFieldPrinterParser(self._letter, self._count, self._min_width, self._max_width, self._subsequent_width + subsequent_width)

    def _format(self, context, buffer):
        return self._delegate(context.locale())._format(context, buffer)

    def _parse(self, context, text, position):
        return self._delegate(context.locale())._parse(context, text, position)

    def _delegate(self, locale):
        definition = WeekFields.of(locale)
        if self._letter == 'Y':
            field = definition.weekBasedYear()
            if self._count == 2:
                return _ReducedPrinterParser(field, 2, 2, 0, _BASE_DATE, self._subsequent_width)
            return _NumberPrinterParser(field, self._count, 19, SignStyle.NORMAL if self._count < 4 else SignStyle.EXCEEDS_PAD,
                                        self._subsequent_width)
        if self._letter in 'ec':
            field = definition.dayOfWeek()
        elif self._letter == 'w':
            field = definition.weekOfWeekBasedYear()
        else:
            field = definition.weekOfMonth()
        return _NumberPrinterParser(field, 2 if self._count == 2 else 1, 2, SignStyle.NOT_NEGATIVE, self._subsequent_width)

    def toString(self):
        if self._letter == 'Y':
            if self._count == 1:
                inner = 'WeekBasedYear'
            elif self._count == 2:
                inner = 'ReducedValue(WeekBasedYear,2,2,2000-01-01)'
            else:
                inner = 'WeekBasedYear,%d,19,%s' % (self._count, (SignStyle.NORMAL if self._count < 4 else SignStyle.EXCEEDS_PAD).toString())
        else:
            inner = {'c': 'DayOfWeek', 'e': 'DayOfWeek', 'w': 'WeekOfWeekBasedYear', 'W': 'WeekOfMonth'}[self._letter] + ',%d' % self._count
        return 'Localized(%s)' % inner


def _region_only(temporal):
    zone = temporal.query(TemporalQueries.ZONE_ID)
    return zone if zone is not None and not isinstance(zone, ZoneOffset) else None


_QUERY_REGION_ONLY = java_time._Query('ZoneRegionId()', _region_only)
_FIELD_MAP = {
    'G': ChronoField.ERA, 'y': ChronoField.YEAR_OF_ERA, 'u': ChronoField.YEAR, 'Q': IsoFields.QUARTER_OF_YEAR, 'q': IsoFields.QUARTER_OF_YEAR,
    'M': ChronoField.MONTH_OF_YEAR, 'L': ChronoField.MONTH_OF_YEAR, 'D': ChronoField.DAY_OF_YEAR, 'd': ChronoField.DAY_OF_MONTH,
    'F': ChronoField.ALIGNED_DAY_OF_WEEK_IN_MONTH, 'E': ChronoField.DAY_OF_WEEK, 'c': ChronoField.DAY_OF_WEEK, 'e': ChronoField.DAY_OF_WEEK,
    'a': ChronoField.AMPM_OF_DAY, 'H': ChronoField.HOUR_OF_DAY, 'k': ChronoField.CLOCK_HOUR_OF_DAY, 'K': ChronoField.HOUR_OF_AMPM,
    'h': ChronoField.CLOCK_HOUR_OF_AMPM, 'm': ChronoField.MINUTE_OF_HOUR, 's': ChronoField.SECOND_OF_MINUTE, 'S': ChronoField.NANO_OF_SECOND,
    'A': ChronoField.MILLI_OF_DAY, 'n': ChronoField.NANO_OF_SECOND, 'N': ChronoField.NANO_OF_DAY, 'g': java_time.JulianFields.MODIFIED_JULIAN_DAY,
}


def _is_letter(character):
    return 'A' <= character <= 'Z' or 'a' <= character <= 'z'


@java_class('java.time.format.DateTimeFormatterBuilder')
class DateTimeFormatterBuilder(JavaObject):
    def __init__(self, *arguments):
        self._active = self
        self._parent = arguments[0] if arguments else None
        self._printer_parsers = []
        self._optional = bool(arguments[1]) if arguments else False
        self._pad_next_width = 0
        self._pad_next_char = None
        self._value_parser_index = -1

    @staticmethod
    def getLocalizedDateTimePattern(date_style, time_style, chronology, locale):
        _require(locale, 'locale')
        _require(chronology, 'chrono')
        if date_style is None and time_style is None:
            raise _exc('java.lang.IllegalArgumentException', 'Either dateStyle or timeStyle must be non-null')
        return localized_pattern(date_style, time_style, chronology, locale)

    def parseCaseSensitive(self):
        self._append_internal(_SettingsParser.SENSITIVE)
        return self

    def parseCaseInsensitive(self):
        self._append_internal(_SettingsParser.INSENSITIVE)
        return self

    def parseStrict(self):
        self._append_internal(_SettingsParser.STRICT)
        return self

    def parseLenient(self):
        self._append_internal(_SettingsParser.LENIENT)
        return self

    def parseDefaulting(self, field, value):
        _require(field, 'field')
        self._append_internal(_DefaultValueParser(field, _number(value)))
        return self

    def appendValue(self, field, *arguments):
        _require(field, 'field')
        if not arguments:
            self._append_value(_NumberPrinterParser(field, 1, 19, SignStyle.NORMAL))
            return self
        if len(arguments) == 1:
            width = _number(arguments[0])
            if width < 1 or width > 19:
                raise _exc('java.lang.IllegalArgumentException', 'The width must be from 1 to 19 inclusive but was %d' % width)
            self._append_value(_NumberPrinterParser(field, width, width, SignStyle.NOT_NEGATIVE))
            return self
        min_width, max_width, sign_style = _number(arguments[0]), _number(arguments[1]), arguments[2]
        if min_width == max_width and sign_style is SignStyle.NOT_NEGATIVE:
            return self.appendValue(field, max_width)
        _require(sign_style, 'signStyle')
        if min_width < 1 or min_width > 19:
            raise _exc('java.lang.IllegalArgumentException', 'The minimum width must be from 1 to 19 inclusive but was %d' % min_width)
        if max_width < 1 or max_width > 19:
            raise _exc('java.lang.IllegalArgumentException', 'The maximum width must be from 1 to 19 inclusive but was %d' % max_width)
        if max_width < min_width:
            raise _exc('java.lang.IllegalArgumentException', 'The maximum width must exceed or equal the minimum width but %d < %d' % (
                max_width, min_width))
        self._append_value(_NumberPrinterParser(field, min_width, max_width, sign_style))
        return self

    def appendValueReduced(self, field, width, max_width, base):
        _require(field, 'field')
        if isinstance(base, java_time.ChronoLocalDate):
            printer_parser = _ReducedPrinterParser._create(field, _number(width), _number(max_width), 0, base)
        else:
            printer_parser = _ReducedPrinterParser._create(field, _number(width), _number(max_width), _number(base), None)
        self._append_value(printer_parser)
        return self

    def _append_value(self, printer_parser):
        active = self._active
        if active._value_parser_index >= 0:
            index = active._value_parser_index
            base = active._printer_parsers[index]
            if printer_parser._min_width == printer_parser._max_width and printer_parser._sign_style is SignStyle.NOT_NEGATIVE:
                base = base._with_subsequent_width(printer_parser._max_width)
                self._append_internal(printer_parser._with_fixed_width())
                active._value_parser_index = index
            else:
                base = base._with_fixed_width()
                active._value_parser_index = self._append_internal(printer_parser)
            active._printer_parsers[index] = base
        else:
            active._value_parser_index = self._append_internal(printer_parser)
        return self

    def appendFraction(self, field, min_width, max_width, decimal_point):
        min_width, max_width = _number(min_width), _number(max_width)
        printer_parser = _FractionPrinterParser._create(field, min_width, max_width, decimal_point)
        if min_width == max_width and not decimal_point:
            self._append_value(printer_parser)
        else:
            self._append_internal(printer_parser)
        return self

    def appendText(self, field, *arguments):
        _require(field, 'field')
        if not arguments:
            self._append_internal(_TextPrinterParser(field, TextStyle.FULL, _TEXT_PROVIDER))
            return self
        argument = _require(arguments[0], 'textStyle')
        if isinstance(argument, TextStyle):
            self._append_internal(_TextPrinterParser(field, argument, _TEXT_PROVIDER))
            return self
        values = {_number(key): _text(value) for key, value in jcollections._map_items(argument)}
        self._append_internal(_TextPrinterParser(field, TextStyle.FULL, _MapTextProvider(values)))
        return self

    def appendInstant(self, *fractional_digits):
        if not fractional_digits:
            self._append_internal(_InstantPrinterParser(-2))
            return self
        digits = _number(fractional_digits[0])
        if digits < -1 or digits > 9:
            raise _exc('java.lang.IllegalArgumentException', 'The fractional digits must be from -1 to 9 inclusive but was %d' % digits)
        self._append_internal(_InstantPrinterParser(digits))
        return self

    def appendOffsetId(self):
        self._append_internal(_OFFSET_ID_Z)
        return self

    def appendOffset(self, pattern, no_offset_text):
        self._append_internal(_OffsetIdPrinterParser(pattern, no_offset_text))
        return self

    def appendLocalizedOffset(self, style):
        _require(style, 'style')
        if style is not TextStyle.FULL and style is not TextStyle.SHORT:
            raise _exc('java.lang.IllegalArgumentException', 'Style must be either full or short')
        self._append_internal(_LocalizedOffsetIdPrinterParser(style))
        return self

    def appendZoneId(self):
        self._append_internal(_ZoneIdPrinterParser(TemporalQueries.ZONE_ID, 'ZoneId()'))
        return self

    def appendZoneRegionId(self):
        self._append_internal(_ZoneIdPrinterParser(_QUERY_REGION_ONLY, 'ZoneRegionId()'))
        return self

    def appendZoneOrOffsetId(self):
        self._append_internal(_ZoneIdPrinterParser(TemporalQueries.ZONE, 'ZoneOrOffsetId()'))
        return self

    def appendZoneText(self, text_style, *preferred_zones):
        self._append_internal(_ZoneTextPrinterParser(text_style, preferred_zones[0] if preferred_zones else None, False))
        return self

    def appendGenericZoneText(self, text_style, *preferred_zones):
        self._append_internal(_ZoneTextPrinterParser(text_style, preferred_zones[0] if preferred_zones else None, True))
        return self

    def appendChronologyId(self):
        self._append_internal(_ChronoPrinterParser(None))
        return self

    def appendChronologyText(self, text_style):
        _require(text_style, 'textStyle')
        self._append_internal(_ChronoPrinterParser(text_style))
        return self

    def appendLocalized(self, date_style, time_style):
        if date_style is None and time_style is None:
            raise _exc('java.lang.IllegalArgumentException', 'Either the date or time style must be non-null')
        self._append_internal(_LocalizedPrinterParser(date_style, time_style))
        return self

    def appendLiteral(self, literal):
        _require(literal, 'literal')
        units = utf16(_text(literal))
        if len(units) == 1:
            self._append_internal(_CharLiteralPrinterParser(units))
        elif units:
            self._append_internal(_StringLiteralPrinterParser(_text(literal)))
        return self

    def append(self, formatter):
        _require(formatter, 'formatter')
        self._append_internal(formatter._printer_parser(False))
        return self

    def appendOptional(self, formatter):
        _require(formatter, 'formatter')
        self._append_internal(formatter._printer_parser(True))
        return self

    def appendPattern(self, pattern):
        _require(pattern, 'pattern')
        self._parse_pattern(_text(pattern))
        return self

    def _parse_pattern(self, pattern):
        position = 0
        length = len(pattern)
        while position < length:
            current = pattern[position]
            if _is_letter(current):
                start = position
                position += 1
                while position < length and pattern[position] == current:
                    position += 1
                count = position - start
                if current == 'p':
                    pad = 0
                    if position < length:
                        current = pattern[position]
                        if _is_letter(current):
                            pad = count
                            start = position
                            position += 1
                            while position < length and pattern[position] == current:
                                position += 1
                            count = position - start
                    if pad == 0:
                        raise _exc('java.lang.IllegalArgumentException', "Pad letter 'p' must be followed by valid pad pattern: " + pattern)
                    self.padNext(pad)
                field = _FIELD_MAP.get(current)
                if field is not None:
                    self._parse_field(current, count, field)
                elif current == 'z':
                    if count > 4:
                        raise _exc('java.lang.IllegalArgumentException', 'Too many pattern letters: ' + current)
                    self.appendZoneText(TextStyle.FULL if count == 4 else TextStyle.SHORT)
                elif current == 'V':
                    if count != 2:
                        raise _exc('java.lang.IllegalArgumentException', 'Pattern letter count must be 2: ' + current)
                    self.appendZoneId()
                elif current == 'v':
                    if count == 1:
                        self.appendGenericZoneText(TextStyle.SHORT)
                    elif count == 4:
                        self.appendGenericZoneText(TextStyle.FULL)
                    else:
                        raise _exc('java.lang.IllegalArgumentException', 'Wrong number of pattern letters: ' + current)
                elif current == 'Z':
                    if count < 4:
                        self.appendOffset('+HHMM', '+0000')
                    elif count == 4:
                        self.appendLocalizedOffset(TextStyle.FULL)
                    elif count == 5:
                        self.appendOffset('+HH:MM:ss', 'Z')
                    else:
                        raise _exc('java.lang.IllegalArgumentException', 'Too many pattern letters: ' + current)
                elif current == 'O':
                    if count == 1:
                        self.appendLocalizedOffset(TextStyle.SHORT)
                    elif count == 4:
                        self.appendLocalizedOffset(TextStyle.FULL)
                    else:
                        raise _exc('java.lang.IllegalArgumentException', 'Pattern letter count must be 1 or 4: ' + current)
                elif current == 'X':
                    if count > 5:
                        raise _exc('java.lang.IllegalArgumentException', 'Too many pattern letters: ' + current)
                    self.appendOffset(_OFFSET_PATTERNS[count + (0 if count == 1 else 1)], 'Z')
                elif current == 'x':
                    if count > 5:
                        raise _exc('java.lang.IllegalArgumentException', 'Too many pattern letters: ' + current)
                    zero = '+00' if count == 1 else ('+0000' if count % 2 == 0 else '+00:00')
                    self.appendOffset(_OFFSET_PATTERNS[count + (0 if count == 1 else 1)], zero)
                elif current == 'W':
                    if count > 1:
                        raise _exc('java.lang.IllegalArgumentException', 'Too many pattern letters: ' + current)
                    self._append_value(_WeekBasedFieldPrinterParser(current, count, count, count))
                elif current == 'w':
                    if count > 2:
                        raise _exc('java.lang.IllegalArgumentException', 'Too many pattern letters: ' + current)
                    self._append_value(_WeekBasedFieldPrinterParser(current, count, count, 2))
                elif current == 'Y':
                    if count == 2:
                        self._append_value(_WeekBasedFieldPrinterParser(current, count, count, 2))
                    else:
                        self._append_value(_WeekBasedFieldPrinterParser(current, count, count, 19))
                else:
                    raise _exc('java.lang.IllegalArgumentException', 'Unknown pattern letter: ' + current)
            elif current == "'":
                start = position
                position += 1
                while position < length:
                    if pattern[position] == "'":
                        if position + 1 < length and pattern[position + 1] == "'":
                            position += 1
                        else:
                            break
                    position += 1
                if position >= length:
                    raise _exc('java.lang.IllegalArgumentException', 'Pattern ends with an incomplete string literal: ' + pattern)
                literal = pattern[start + 1:position]
                if not literal:
                    self.appendLiteral("'")
                else:
                    self.appendLiteral(literal.replace("''", "'"))
                position += 1
            elif current == '[':
                self.optionalStart()
                position += 1
            elif current == ']':
                if self._active._parent is None:
                    raise _exc('java.lang.IllegalArgumentException', 'Pattern invalid as it contains ] without previous [')
                self.optionalEnd()
                position += 1
            elif current in '{}#':
                raise _exc('java.lang.IllegalArgumentException', "Pattern includes reserved character: '%s'" % current)
            else:
                self.appendLiteral(current)
                position += 1

    def _parse_field(self, current, count, field):
        standalone = False
        if current in 'uy':
            if count == 2:
                self.appendValueReduced(field, 2, 2, _BASE_DATE)
            elif count < 4:
                self.appendValue(field, count, 19, SignStyle.NORMAL)
            else:
                self.appendValue(field, count, 19, SignStyle.EXCEEDS_PAD)
            return
        if current == 'c':
            if count == 1:
                self._append_value(_WeekBasedFieldPrinterParser(current, count, count, count))
                return
            if count == 2:
                raise _exc('java.lang.IllegalArgumentException', 'Invalid pattern "cc"')
        if current in 'cLq':
            standalone = True
        if current in 'cLqMQEe':
            if count in (1, 2):
                if current == 'e':
                    self._append_value(_WeekBasedFieldPrinterParser(current, count, count, count))
                elif current == 'E':
                    self.appendText(field, TextStyle.SHORT)
                elif count == 1:
                    self.appendValue(field)
                else:
                    self.appendValue(field, 2)
            elif count == 3:
                self.appendText(field, TextStyle.SHORT_STANDALONE if standalone else TextStyle.SHORT)
            elif count == 4:
                self.appendText(field, TextStyle.FULL_STANDALONE if standalone else TextStyle.FULL)
            elif count == 5:
                self.appendText(field, TextStyle.NARROW_STANDALONE if standalone else TextStyle.NARROW)
            else:
                raise _exc('java.lang.IllegalArgumentException', 'Too many pattern letters: ' + current)
            return
        if current == 'a':
            if count == 1:
                self.appendText(field, TextStyle.SHORT)
            else:
                raise _exc('java.lang.IllegalArgumentException', 'Too many pattern letters: ' + current)
            return
        if current == 'G':
            if count in (1, 2, 3):
                self.appendText(field, TextStyle.SHORT)
            elif count == 4:
                self.appendText(field, TextStyle.FULL)
            elif count == 5:
                self.appendText(field, TextStyle.NARROW)
            else:
                raise _exc('java.lang.IllegalArgumentException', 'Too many pattern letters: ' + current)
            return
        if current == 'S':
            self.appendFraction(ChronoField.NANO_OF_SECOND, count, count, False)
            return
        if current == 'F':
            if count == 1:
                self.appendValue(field)
            else:
                raise _exc('java.lang.IllegalArgumentException', 'Too many pattern letters: ' + current)
            return
        if current in 'dhHkKms':
            if count == 1:
                self.appendValue(field)
            elif count == 2:
                self.appendValue(field, count)
            else:
                raise _exc('java.lang.IllegalArgumentException', 'Too many pattern letters: ' + current)
            return
        if current == 'D':
            if count == 1:
                self.appendValue(field)
            elif count in (2, 3):
                self.appendValue(field, count, 3, SignStyle.NOT_NEGATIVE)
            else:
                raise _exc('java.lang.IllegalArgumentException', 'Too many pattern letters: ' + current)
            return
        if current == 'g':
            self.appendValue(field, count, 19, SignStyle.NORMAL)
            return
        if current in 'AnN':
            self.appendValue(field, count, 19, SignStyle.NOT_NEGATIVE)
            return
        if count == 1:
            self.appendValue(field)
        else:
            self.appendValue(field, count)

    def padNext(self, pad_width, *pad_char):
        pad_width = _number(pad_width)
        if pad_width < 1:
            raise _exc('java.lang.IllegalArgumentException', 'The pad width must be at least one but was %d' % pad_width)
        self._active._pad_next_width = pad_width
        self._active._pad_next_char = _text(pad_char[0]) if pad_char else ' '
        self._active._value_parser_index = -1
        return self

    def optionalStart(self):
        self._active._value_parser_index = -1
        self._active = DateTimeFormatterBuilder(self._active, True)
        return self

    def optionalEnd(self):
        if self._active._parent is None:
            raise _exc('java.lang.IllegalStateException', 'Cannot call optionalEnd() as there was no previous call to optionalStart()')
        if self._active._printer_parsers:
            composite = _CompositePrinterParser(self._active._printer_parsers, self._active._optional)
            self._active = self._active._parent
            self._append_internal(composite)
        else:
            self._active = self._active._parent
        return self

    def _append_internal(self, printer_parser):
        _require(printer_parser, 'pp')
        active = self._active
        if active._pad_next_width > 0:
            printer_parser = _PadPrinterParserDecorator(printer_parser, active._pad_next_width, active._pad_next_char)
            active._pad_next_width = 0
            active._pad_next_char = None
        active._printer_parsers.append(printer_parser)
        active._value_parser_index = -1
        return len(active._printer_parsers) - 1

    def toFormatter(self, *arguments):
        if not arguments:
            return self._to_formatter(Locale.getDefault(Locale.Category.FORMAT), ResolverStyle.SMART, None)
        if len(arguments) == 1:
            return self._to_formatter(arguments[0], ResolverStyle.SMART, None)
        return self._to_formatter(Locale.getDefault(Locale.Category.FORMAT), arguments[0], arguments[1])

    def _to_formatter(self, locale, resolver_style, chronology):
        _require(locale, 'locale')
        while self._active._parent is not None:
            self.optionalEnd()
        composite = _CompositePrinterParser(self._printer_parsers, False)
        return DateTimeFormatter(composite, locale, DecimalStyle.STANDARD, resolver_style, None, chronology, None)


def _abbreviated(units):
    return compose(units[:64]) + '...' if len(units) > 64 else compose(units)


def _resolver_field_set(fields):
    return jcollections.UnmodifiableSet(jcollections.HashSet(list(fields)))


@java_class('java.time.format.DateTimeFormatter')
class DateTimeFormatter(JavaObject):
    def __init__(self, printer_parser, locale, decimal_style, resolver_style, resolver_fields, chronology, zone):
        self._printer_parser_value = _require(printer_parser, 'printerParser')
        self._resolver_fields = resolver_fields
        self._locale = _require(locale, 'locale')
        self._decimal_style = _require(decimal_style, 'decimalStyle')
        self._resolver_style = _require(resolver_style, 'resolverStyle')
        self._chronology = chronology
        self._zone = zone

    @staticmethod
    def ofPattern(pattern, *locale):
        builder = DateTimeFormatterBuilder().appendPattern(pattern)
        return builder.toFormatter(locale[0]) if locale else builder.toFormatter()

    @staticmethod
    def ofLocalizedDate(date_style):
        _require(date_style, 'dateStyle')
        return DateTimeFormatterBuilder().appendLocalized(date_style, None).toFormatter(ResolverStyle.SMART, IsoChronology.INSTANCE)

    @staticmethod
    def ofLocalizedTime(time_style):
        _require(time_style, 'timeStyle')
        return DateTimeFormatterBuilder().appendLocalized(None, time_style).toFormatter(ResolverStyle.SMART, IsoChronology.INSTANCE)

    @staticmethod
    def ofLocalizedDateTime(*styles):
        if len(styles) == 1:
            _require(styles[0], 'dateTimeStyle')
            return DateTimeFormatterBuilder().appendLocalized(styles[0], styles[0]).toFormatter(ResolverStyle.SMART, IsoChronology.INSTANCE)
        _require(styles[0], 'dateStyle')
        _require(styles[1], 'timeStyle')
        return DateTimeFormatterBuilder().appendLocalized(styles[0], styles[1]).toFormatter(ResolverStyle.SMART, IsoChronology.INSTANCE)

    @staticmethod
    def parsedExcessDays():
        return _PARSED_EXCESS_DAYS

    @staticmethod
    def parsedLeapSecond():
        return _PARSED_LEAP_SECOND

    def getLocale(self):
        return self._locale

    def withLocale(self, locale):
        if self._locale.equals(locale):
            return self
        return DateTimeFormatter(self._printer_parser_value, locale, self._decimal_style, self._resolver_style, self._resolver_fields,
                                 self._chronology, self._zone)

    def localizedBy(self, locale):
        tz_type = locale.getUnicodeLocaleType('tz')
        zone = self._zone
        if tz_type is not None:
            identifier = _tz_identifier(tz_type)
            if identifier is not None:
                zone = ZoneId.of(identifier)
        chronology = java_time.Chronology.ofLocale(locale)
        decimal_style = DecimalStyle.of(locale)
        if self._locale.equals(locale) and chronology.equals(self._chronology) and decimal_style.equals(self._decimal_style) and _same(zone, self._zone):
            return self
        return DateTimeFormatter(self._printer_parser_value, locale, decimal_style, self._resolver_style, self._resolver_fields, chronology, zone)

    def getDecimalStyle(self):
        return self._decimal_style

    def withDecimalStyle(self, decimal_style):
        if self._decimal_style.equals(decimal_style):
            return self
        return DateTimeFormatter(self._printer_parser_value, self._locale, decimal_style, self._resolver_style, self._resolver_fields,
                                 self._chronology, self._zone)

    def getChronology(self):
        return self._chronology

    def withChronology(self, chronology):
        if _same(self._chronology, chronology):
            return self
        return DateTimeFormatter(self._printer_parser_value, self._locale, self._decimal_style, self._resolver_style, self._resolver_fields,
                                 chronology, self._zone)

    def getZone(self):
        return self._zone

    def withZone(self, zone):
        if _same(self._zone, zone):
            return self
        return DateTimeFormatter(self._printer_parser_value, self._locale, self._decimal_style, self._resolver_style, self._resolver_fields,
                                 self._chronology, zone)

    def getResolverStyle(self):
        return self._resolver_style

    def withResolverStyle(self, resolver_style):
        _require(resolver_style, 'resolverStyle')
        if self._resolver_style is resolver_style:
            return self
        return DateTimeFormatter(self._printer_parser_value, self._locale, self._decimal_style, resolver_style, self._resolver_fields,
                                 self._chronology, self._zone)

    def getResolverFields(self):
        return self._resolver_fields

    def withResolverFields(self, *resolver_fields):
        if len(resolver_fields) == 1 and (resolver_fields[0] is None or isinstance(resolver_fields[0], jvm.JavaArray)):
            fields = None if resolver_fields[0] is None else _resolver_field_set(resolver_fields[0])
        elif len(resolver_fields) == 1 and not isinstance(resolver_fields[0], java_time.TemporalField):
            if _same(self._resolver_fields, resolver_fields[0]):
                return self
            fields = _resolver_field_set(jcollections._source_items(resolver_fields[0]))
            return DateTimeFormatter(self._printer_parser_value, self._locale, self._decimal_style, self._resolver_style, fields,
                                     self._chronology, self._zone)
        else:
            fields = _resolver_field_set(resolver_fields)
        if _same(self._resolver_fields, fields):
            return self
        return DateTimeFormatter(self._printer_parser_value, self._locale, self._decimal_style, self._resolver_style, fields, self._chronology,
                                 self._zone)

    def format(self, temporal):
        buffer = []
        self._format_into(temporal, buffer)
        return ''.join(buffer)

    def formatTo(self, temporal, appendable):
        _require(appendable, 'appendable')
        buffer = []
        self._format_into(temporal, buffer)
        try:
            appendable.append(''.join(buffer))
        except jvm.require_class('java.io.IOException')._python_class as error:
            raise DateTimeException(error.getMessage(), error)

    def _format_into(self, temporal, buffer):
        _require(temporal, 'temporal')
        self._printer_parser_value._format(_PrintContext(temporal, self), buffer)

    def parse(self, text, *argument):
        _require(text, 'text')
        if not argument:
            try:
                return self._parse_resolved(text, None)
            except DateTimeParseException:
                raise
            except java_lang.RuntimeException as error:
                raise self._create_error(text, error)
        if isinstance(argument[0], ParsePosition):
            try:
                return self._parse_resolved(text, argument[0])
            except (DateTimeParseException, java_lang.IndexOutOfBoundsException):
                raise
            except java_lang.RuntimeException as error:
                raise self._create_error(text, error)
        query = _require(argument[0], 'query')
        try:
            return self._parse_resolved(text, None).query(query)
        except DateTimeParseException:
            raise
        except java_lang.RuntimeException as error:
            raise self._create_error(text, error)

    def parseBest(self, text, *queries):
        _require(text, 'text')
        if len(queries) == 1 and (queries[0] is None or isinstance(queries[0], jvm.JavaArray)):
            queries = _require(queries[0], 'queries')
        if len(queries) < 2:
            raise _exc('java.lang.IllegalArgumentException', 'At least two queries must be specified')
        try:
            resolved = self._parse_resolved(text, None)
            for query in queries:
                try:
                    return resolved.query(query)
                except java_lang.RuntimeException:
                    continue
            raise DateTimeException('Unable to convert parsed text using any of the specified queries')
        except DateTimeParseException:
            raise
        except java_lang.RuntimeException as error:
            raise self._create_error(text, error)

    def _create_error(self, text, error):
        units = utf16(_text(text))
        return DateTimeParseException("Text '%s' could not be parsed: %s" % (_abbreviated(units), _text(error.getMessage())), text, 0, error)

    def _parse_resolved(self, text, position):
        cursor = position if position is not None else ParsePosition(0)
        context = self._parse_unresolved(text, cursor)
        units = utf16(_text(text))
        if context is None or cursor.getErrorIndex() >= 0 or (position is None and cursor.getIndex() < len(units)):
            if cursor.getErrorIndex() >= 0:
                raise DateTimeParseException("Text '%s' could not be parsed at index %d" % (_abbreviated(units), cursor.getErrorIndex()), text,
                                             cursor.getErrorIndex())
            raise DateTimeParseException("Text '%s' could not be parsed, unparsed text found at index %d" % (_abbreviated(units), cursor.getIndex()),
                                         text, cursor.getIndex())
        return context.to_resolved(self._resolver_style, self._resolver_fields)

    def parseUnresolved(self, text, position):
        context = self._parse_unresolved(text, position)
        if context is None:
            return None
        return context.to_unresolved()

    def _parse_unresolved(self, text, position):
        _require(text, 'text')
        _require(position, 'position')
        context = _ParseContext(self)
        current = self._printer_parser_value._parse(context, utf16(_text(text)), position.getIndex())
        if current < 0:
            position.setErrorIndex(~current)
            return None
        position.setIndex(current)
        return context

    def _printer_parser(self, optional):
        return self._printer_parser_value._with_optional(optional)

    def toFormat(self, *parse_query):
        if parse_query:
            return _ClassicFormat(self, _require(parse_query[0], 'parseQuery'))
        return _ClassicFormat(self, None)

    def toString(self):
        pattern = self._printer_parser_value.toString()
        return pattern if pattern.startswith('[') else pattern[1:-1]


@functools.lru_cache(maxsize=64)
def _legacy_type(key, value):
    function = native_icu.function('uloc_toLegacyType', ctypes.c_char_p, ctypes.c_char_p, ctypes.c_char_p)
    result = function(key.encode('ascii'), value.encode('ascii', 'replace'))
    return result.decode('ascii') if result else None


def _tz_identifier(tz_type):
    try:
        legacy = _legacy_type('tz', tz_type)
    except OSError:
        return None
    if legacy is None or legacy == tz_type.lower():
        return None
    return legacy


@java_class('java.time.format.DateTimeFormatter$ClassicFormat')
class _ClassicFormat(Format):
    def __init__(self, formatter, parse_type):
        self._formatter = formatter
        self._parse_type = parse_type

    def format(self, *arguments):
        if len(arguments) == 1:
            return Format.format(self, arguments[0])
        value, to_append_to, position = arguments
        _require(value, 'obj')
        _require(to_append_to, 'toAppendTo')
        _require(position, 'pos')
        if not isinstance(value, TemporalAccessor):
            raise _exc('java.lang.IllegalArgumentException', 'Format target must implement TemporalAccessor')
        position.setBeginIndex(0)
        position.setEndIndex(0)
        try:
            self._formatter.formatTo(value, to_append_to)
        except java_lang.RuntimeException as error:
            raise jcollections._exc('java.lang.IllegalArgumentException', error.getMessage()).initCause(error)
        return to_append_to

    def parseObject(self, text, *position):
        _require(text, 'text')
        if not position:
            try:
                if self._parse_type is None:
                    return self._formatter._parse_resolved(text, None)
                return self._formatter.parse(text, self._parse_type)
            except DateTimeParseException as error:
                raise ParseException(error.getMessage(), error.getErrorIndex())
            except java_lang.RuntimeException as error:
                raise ParseException(error.getMessage(), 0).initCause(error)
        cursor = position[0]
        try:
            context = self._formatter._parse_unresolved(text, cursor)
            if context is None:
                if cursor.getErrorIndex() < 0:
                    cursor.setErrorIndex(0)
                return None
            resolved = context.to_resolved(self._formatter._resolver_style, self._formatter._resolver_fields)
            if self._parse_type is None:
                return resolved
            return resolved.query(self._parse_type)
        except java_lang.RuntimeException:
            if cursor.getErrorIndex() < 0:
                cursor.setErrorIndex(0)
            return None


def _parsed_excess_days(temporal):
    return temporal.excess_days if isinstance(temporal, Parsed) else Period.ZERO


def _parsed_leap_second(temporal):
    return temporal.leap_second if isinstance(temporal, Parsed) else False


_PARSED_EXCESS_DAYS = java_time._Query('java.time.format.DateTimeFormatter$$Lambda/0x0', _parsed_excess_days)
_PARSED_LEAP_SECOND = java_time._Query('java.time.format.DateTimeFormatter$$Lambda/0x1', _parsed_leap_second)

DateTimeFormatter.ISO_LOCAL_DATE = (DateTimeFormatterBuilder().appendValue(ChronoField.YEAR, 4, 10, SignStyle.EXCEEDS_PAD).appendLiteral('-')
                                    .appendValue(ChronoField.MONTH_OF_YEAR, 2).appendLiteral('-').appendValue(ChronoField.DAY_OF_MONTH, 2)
                                    .toFormatter(ResolverStyle.STRICT, IsoChronology.INSTANCE))
DateTimeFormatter.ISO_OFFSET_DATE = (DateTimeFormatterBuilder().parseCaseInsensitive().append(DateTimeFormatter.ISO_LOCAL_DATE).appendOffsetId()
                                     .toFormatter(ResolverStyle.STRICT, IsoChronology.INSTANCE))
DateTimeFormatter.ISO_DATE = (DateTimeFormatterBuilder().parseCaseInsensitive().append(DateTimeFormatter.ISO_LOCAL_DATE).optionalStart().appendOffsetId()
                              .toFormatter(ResolverStyle.STRICT, IsoChronology.INSTANCE))
DateTimeFormatter.ISO_LOCAL_TIME = (DateTimeFormatterBuilder().appendValue(ChronoField.HOUR_OF_DAY, 2).appendLiteral(':')
                                    .appendValue(ChronoField.MINUTE_OF_HOUR, 2).optionalStart().appendLiteral(':')
                                    .appendValue(ChronoField.SECOND_OF_MINUTE, 2).optionalStart()
                                    .appendFraction(ChronoField.NANO_OF_SECOND, 0, 9, True).toFormatter(ResolverStyle.STRICT, None))
DateTimeFormatter.ISO_OFFSET_TIME = (DateTimeFormatterBuilder().parseCaseInsensitive().append(DateTimeFormatter.ISO_LOCAL_TIME).appendOffsetId()
                                     .toFormatter(ResolverStyle.STRICT, None))
DateTimeFormatter.ISO_TIME = (DateTimeFormatterBuilder().parseCaseInsensitive().append(DateTimeFormatter.ISO_LOCAL_TIME).optionalStart().appendOffsetId()
                              .toFormatter(ResolverStyle.STRICT, None))
DateTimeFormatter.ISO_LOCAL_DATE_TIME = (DateTimeFormatterBuilder().parseCaseInsensitive().append(DateTimeFormatter.ISO_LOCAL_DATE).appendLiteral('T')
                                         .append(DateTimeFormatter.ISO_LOCAL_TIME).toFormatter(ResolverStyle.STRICT, IsoChronology.INSTANCE))
DateTimeFormatter.ISO_OFFSET_DATE_TIME = (DateTimeFormatterBuilder().parseCaseInsensitive().append(DateTimeFormatter.ISO_LOCAL_DATE_TIME).parseLenient()
                                          .appendOffsetId().parseStrict().toFormatter(ResolverStyle.STRICT, IsoChronology.INSTANCE))
DateTimeFormatter.ISO_ZONED_DATE_TIME = (DateTimeFormatterBuilder().append(DateTimeFormatter.ISO_OFFSET_DATE_TIME).optionalStart().appendLiteral('[')
                                         .parseCaseSensitive().appendZoneRegionId().appendLiteral(']')
                                         .toFormatter(ResolverStyle.STRICT, IsoChronology.INSTANCE))
DateTimeFormatter.ISO_DATE_TIME = (DateTimeFormatterBuilder().append(DateTimeFormatter.ISO_LOCAL_DATE_TIME).optionalStart().appendOffsetId()
                                   .optionalStart().appendLiteral('[').parseCaseSensitive().appendZoneRegionId().appendLiteral(']')
                                   .toFormatter(ResolverStyle.STRICT, IsoChronology.INSTANCE))
DateTimeFormatter.ISO_ORDINAL_DATE = (DateTimeFormatterBuilder().parseCaseInsensitive().appendValue(ChronoField.YEAR, 4, 10, SignStyle.EXCEEDS_PAD)
                                      .appendLiteral('-').appendValue(ChronoField.DAY_OF_YEAR, 3).optionalStart().appendOffsetId()
                                      .toFormatter(ResolverStyle.STRICT, IsoChronology.INSTANCE))
DateTimeFormatter.ISO_WEEK_DATE = (DateTimeFormatterBuilder().parseCaseInsensitive().appendValue(IsoFields.WEEK_BASED_YEAR, 4, 10, SignStyle.EXCEEDS_PAD)
                                   .appendLiteral('-W').appendValue(IsoFields.WEEK_OF_WEEK_BASED_YEAR, 2).appendLiteral('-')
                                   .appendValue(ChronoField.DAY_OF_WEEK, 1).optionalStart().appendOffsetId()
                                   .toFormatter(ResolverStyle.STRICT, IsoChronology.INSTANCE))
DateTimeFormatter.ISO_INSTANT = DateTimeFormatterBuilder().parseCaseInsensitive().appendInstant().toFormatter(ResolverStyle.STRICT, None)
DateTimeFormatter.BASIC_ISO_DATE = (DateTimeFormatterBuilder().parseCaseInsensitive().appendValue(ChronoField.YEAR, 4)
                                    .appendValue(ChronoField.MONTH_OF_YEAR, 2).appendValue(ChronoField.DAY_OF_MONTH, 2).optionalStart().parseLenient()
                                    .appendOffset('+HHMMss', 'Z').parseStrict().toFormatter(ResolverStyle.STRICT, IsoChronology.INSTANCE))


def _long_text_map(names):
    values = jcollections.HashMap()
    for index, name in enumerate(names):
        values.put(Long(index + 1), name)
    return values


DateTimeFormatter.RFC_1123_DATE_TIME = (DateTimeFormatterBuilder().parseCaseInsensitive().parseLenient().optionalStart()
                                        .appendText(ChronoField.DAY_OF_WEEK, _long_text_map(('Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun')))
                                        .appendLiteral(', ').optionalEnd().appendValue(ChronoField.DAY_OF_MONTH, 1, 2, SignStyle.NOT_NEGATIVE)
                                        .appendLiteral(' ').appendText(ChronoField.MONTH_OF_YEAR, _long_text_map(
                                            ('Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec')))
                                        .appendLiteral(' ').appendValue(ChronoField.YEAR, 4).appendLiteral(' ').appendValue(ChronoField.HOUR_OF_DAY, 2)
                                        .appendLiteral(':').appendValue(ChronoField.MINUTE_OF_HOUR, 2).optionalStart().appendLiteral(':')
                                        .appendValue(ChronoField.SECOND_OF_MINUTE, 2).optionalEnd().appendLiteral(' ').appendOffset('+HHMM', 'GMT')
                                        .toFormatter(ResolverStyle.SMART, IsoChronology.INSTANCE))

_default_parsers = {}


def _default_parser(key, build):
    with _cache_lock:
        parser = _default_parsers.get(key)
    if parser is None:
        parser = build().toFormatter()
        with _cache_lock:
            parser = _default_parsers.setdefault(key, parser)
    return parser


def year_parser():
    return _default_parser('Year', lambda: DateTimeFormatterBuilder().parseLenient().appendValue(ChronoField.YEAR, 1, 10, SignStyle.NORMAL))


def year_month_parser():
    return _default_parser('YearMonth', lambda: DateTimeFormatterBuilder().appendValue(ChronoField.YEAR, 4, 10, SignStyle.EXCEEDS_PAD).appendLiteral('-')
                           .appendValue(ChronoField.MONTH_OF_YEAR, 2))


def month_day_parser():
    return _default_parser('MonthDay', lambda: DateTimeFormatterBuilder().appendLiteral('--').appendValue(ChronoField.MONTH_OF_YEAR, 2).appendLiteral('-')
                           .appendValue(ChronoField.DAY_OF_MONTH, 2))
