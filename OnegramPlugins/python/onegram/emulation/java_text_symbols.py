import threading

from onegram import jcollections, jvm
from onegram.emulation import java_locale, native_icu_data
from onegram.emulation.java_io import Serializable
from onegram.emulation.java_lang import IllegalArgumentException
from onegram.emulation.java_lang_core import Cloneable, String, _char
from onegram.emulation.java_locale import Currency, Locale
from onegram.jvm import java_class

PATTERN_CHARS = 'GyMdkHmsSEDFwWahKzZYuXLcbB'
_BIDI_MARKERS = ('\u200e', '\u200f', '\u061c')
_cache_lock = threading.Lock()
_date_cache = {}
_date_instances = {}
_decimal_cache = {}
_zone_strings_cache = {}


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _strings(values):
    return jvm.array_type('java.lang.String')(list(values))


def _copy(values):
    if values is None:
        raise _exc('java.lang.NullPointerException')
    return tuple(values)


def _array_hash(values):
    if values is None:
        return 0
    result = 1
    for value in values:
        result = jcollections._int32(31 * result + (0 if value is None else String.hashCode(value)))
    return result


def _deep_hash(rows):
    if rows is None:
        return 0
    result = 1
    for row in rows:
        result = jcollections._int32(31 * result + _array_hash(row))
    return result


def _default_locale():
    return Locale.getDefault(Locale.Category.FORMAT)


def strip_markers(symbol, fallback):
    seen = None
    for character in symbol:
        if character in _BIDI_MARKERS:
            continue
        if seen is not None:
            return fallback
        seen = character
    return seen if seen is not None else fallback


def zone_strings(locale):
    key = java_locale.icu_identifier(locale)
    with _cache_lock:
        cached = _zone_strings_cache.get(key)
    if cached is None:
        from onegram.emulation.java_timezone import ZoneInfo
        rows = []
        for identifier in ZoneInfo.identifiers():
            names = [identifier]
            for daylight, short in ((False, False), (False, True), (True, False), (True, True)):
                names.append(_zone_name(identifier, daylight, short, key))
            rows.append(tuple(names))
        cached = tuple(rows)
        with _cache_lock:
            _zone_strings_cache[key] = cached
    return cached


def _zone_name(identifier, daylight, short, key):
    from onegram.emulation.java_timezone import TimeZone, create_gmt_offset_string
    name = native_icu_data.zone_display_name(identifier, daylight, short, key)
    zone = TimeZone.getTimeZone(identifier)
    offset = zone.getRawOffset() + (zone.getDSTSavings() if daylight else 0)
    fallback = native_icu_data.zone_display_name(create_gmt_offset_string(True, True, offset), False, short, key)
    if not name or name == fallback:
        return create_gmt_offset_string(True, True, offset)
    return name


class _DateData(object):
    def __init__(self, locale):
        symbols = native_icu_data.date_symbols(java_locale.icu_identifier(locale))
        self.eras = symbols['eras']
        self.months = symbols['months']
        self.short_months = symbols['short_months']
        self.tiny_months = symbols['narrow_months']
        self.weekdays = symbols['weekdays']
        self.short_weekdays = symbols['short_weekdays']
        self.tiny_weekdays = symbols['narrow_weekdays']
        self.standalone_months = symbols['standalone_months']
        self.short_standalone_months = symbols['standalone_short_months']
        self.tiny_standalone_months = symbols['standalone_narrow_months']
        self.standalone_weekdays = symbols['standalone_weekdays']
        self.short_standalone_weekdays = symbols['standalone_short_weekdays']
        self.tiny_standalone_weekdays = symbols['standalone_narrow_weekdays']
        self.ampms = symbols['am_pms']


def _date_data(locale):
    key = java_locale.icu_identifier(locale)
    with _cache_lock:
        cached = _date_cache.get(key)
    if cached is None:
        cached = _DateData(locale)
        with _cache_lock:
            _date_cache[key] = cached
    return cached


def cached_date_symbols(locale):
    key = locale.toLanguageTag()
    with _cache_lock:
        found = _date_instances.get(key)
    if found is None:
        found = DateFormatSymbols(locale)
        with _cache_lock:
            _date_instances[key] = found
    return found


@java_class('java.text.DateFormatSymbols')
class DateFormatSymbols(Serializable, Cloneable):
    def __init__(self, *arguments):
        locale = arguments[0] if arguments else _default_locale()
        if locale is None:
            raise _exc('java.lang.NullPointerException')
        self._initialize(locale)

    def _initialize(self, locale):
        data = _date_data(locale)
        self._locale = locale
        self.eras = data.eras
        self.months = data.months
        self.shortMonths = data.short_months
        self.weekdays = data.weekdays
        self.shortWeekdays = data.short_weekdays
        self.ampms = data.ampms
        self.tinyMonths = data.tiny_months
        self.tinyWeekdays = data.tiny_weekdays
        self.standAloneMonths = data.standalone_months
        self.shortStandAloneMonths = data.short_standalone_months
        self.tinyStandAloneMonths = data.tiny_standalone_months
        self.standAloneWeekdays = data.standalone_weekdays
        self.shortStandAloneWeekdays = data.short_standalone_weekdays
        self.tinyStandAloneWeekdays = data.tiny_standalone_weekdays
        self.zoneStrings = None
        self.isZoneStringsSet = False
        self.localPatternChars = PATTERN_CHARS
        self._hash = 0

    @staticmethod
    def getAvailableLocales():
        return Locale.getAvailableLocales()

    @staticmethod
    def getInstance(*arguments):
        locale = arguments[0] if arguments else _default_locale()
        if locale is None:
            raise _exc('java.lang.NullPointerException')
        return cached_date_symbols(locale).clone()

    def getEras(self):
        return _strings(self.eras)

    def setEras(self, values):
        self.eras = _copy(values)
        self._hash = 0

    def getMonths(self):
        return _strings(self.months)

    def setMonths(self, values):
        self.months = _copy(values)
        self._hash = 0

    def getShortMonths(self):
        return _strings(self.shortMonths)

    def setShortMonths(self, values):
        self.shortMonths = _copy(values)
        self._hash = 0

    def getWeekdays(self):
        return _strings(self.weekdays)

    def setWeekdays(self, values):
        self.weekdays = _copy(values)
        self._hash = 0

    def getShortWeekdays(self):
        return _strings(self.shortWeekdays)

    def setShortWeekdays(self, values):
        self.shortWeekdays = _copy(values)
        self._hash = 0

    def getAmPmStrings(self):
        return _strings(self.ampms)

    def setAmPmStrings(self, values):
        self.ampms = _copy(values)
        self._hash = 0

    def zone_strings(self):
        if self.zoneStrings is None:
            return zone_strings(self._locale)
        return self.zoneStrings

    def getZoneStrings(self):
        rows = self.zone_strings()
        array = jvm.array_type(jvm.array_type('java.lang.String'))
        return array([_strings(row) for row in rows])

    def setZoneStrings(self, rows):
        copied = []
        for row in rows:
            if len(row) < 5:
                raise _exc('java.lang.IllegalArgumentException')
            copied.append(tuple(row))
        self.zoneStrings = tuple(copied)
        self.isZoneStringsSet = True
        self._hash = 0

    def getLocalPatternChars(self):
        return self.localPatternChars

    def setLocalPatternChars(self, value):
        self.localPatternChars = str(value)
        self._hash = 0

    def hashCode(self):
        result = self._hash
        if result == 0:
            result = 5
            for values in (self.eras, self.months, self.shortMonths, self.weekdays, self.shortWeekdays, self.ampms):
                result = jcollections._int32(11 * result + _array_hash(values))
            result = jcollections._int32(11 * result + _deep_hash(self.zone_strings()))
            result = jcollections._int32(11 * result + String.hashCode(self.localPatternChars))
            self._hash = result
        return result

    def equals(self, other):
        if self is other:
            return True
        if not isinstance(other, DateFormatSymbols):
            return False
        if (self.eras, self.months, self.shortMonths, self.tinyMonths, self.weekdays, self.shortWeekdays, self.tinyWeekdays, self.standAloneMonths,
                self.shortStandAloneMonths, self.tinyStandAloneMonths, self.standAloneWeekdays, self.shortStandAloneWeekdays, self.tinyStandAloneWeekdays,
                self.ampms, self.localPatternChars) != (other.eras, other.months, other.shortMonths, other.tinyMonths, other.weekdays, other.shortWeekdays,
                                                        other.tinyWeekdays, other.standAloneMonths, other.shortStandAloneMonths, other.tinyStandAloneMonths,
                                                        other.standAloneWeekdays, other.shortStandAloneWeekdays, other.tinyStandAloneWeekdays, other.ampms,
                                                        other.localPatternChars):
            return False
        if not self.isZoneStringsSet and not other.isZoneStringsSet:
            return self._locale.equals(other._locale)
        return self.zone_strings() == other.zone_strings()

    def clone(self):
        copy = type(self).__new__(type(self))
        copy.__dict__.update(self.__dict__)
        return copy


class _DecimalData(object):
    def __init__(self, locale):
        symbols = native_icu_data.decimal_symbols(java_locale.icu_identifier(locale))
        self.zero_digit = symbols['zero_digit'][:1] or '0'
        self.grouping = symbols['grouping'][:1] or ','
        self.decimal = symbols['decimal'][:1] or '.'
        self.per_mill = strip_markers(symbols['permill'], '\u2030')
        self.percent = strip_markers(symbols['percent'], '%')
        self.percent_string = symbols['percent']
        self.pattern_separator = symbols['pattern_separator'][:1] or ';'
        self.infinity = symbols['infinity']
        self.nan = symbols['nan']
        self.minus = strip_markers(symbols['minus'], '-')
        self.minus_string = symbols['minus']
        self.plus_string = symbols['plus']
        self.exponent = symbols['exponential']
        self.pad = symbols['pad_escape'][:1] or '*'
        self.currency = symbols['currency']
        self.international = symbols['international_currency']


def _decimal_data(locale):
    key = java_locale.icu_identifier(locale)
    with _cache_lock:
        cached = _decimal_cache.get(key)
    if cached is None:
        cached = _DecimalData(locale)
        with _cache_lock:
            _decimal_cache[key] = cached
    return cached


@java_class('java.text.DecimalFormatSymbols')
class DecimalFormatSymbols(Serializable, Cloneable):
    def __init__(self, *arguments):
        locale = arguments[0] if arguments else _default_locale()
        if locale is None:
            raise _exc('java.lang.NullPointerException')
        self._initialize(locale)

    def _initialize(self, locale):
        data = _decimal_data(locale)
        self.locale = locale
        self.zeroDigit = data.zero_digit
        self.groupingSeparator = data.grouping
        self.decimalSeparator = data.decimal
        self.perMill = data.per_mill
        self.percent = data.percent
        self.digit = '#'
        self.patternSeparator = data.pattern_separator
        self.infinity = data.infinity
        self.NaN = data.nan
        self.minusSign = data.minus
        self.exponential = 'E'
        self.exponentialSeparator = data.exponent
        self.monetarySeparator = data.decimal
        self.padEscape = data.pad
        self.percent_string = data.percent_string
        self.minus_string = data.minus_string
        self.plus_string = data.plus_string
        currency = None
        if locale.getCountry():
            try:
                currency = Currency.getInstance(locale)
            except IllegalArgumentException:
                currency = None
        if currency is None:
            self.currency = Currency.getInstance('XXX')
            self.intlCurrencySymbol = 'XXX'
            self.currencySymbol = '\u00a4'
        else:
            self.currency = currency
            self.intlCurrencySymbol = currency.getCurrencyCode()
            self.currencySymbol = data.currency if data.international == self.intlCurrencySymbol else currency.getSymbol(locale)

    @staticmethod
    def getAvailableLocales():
        return Locale.getAvailableLocales()

    @staticmethod
    def getInstance(*arguments):
        locale = arguments[0] if arguments else _default_locale()
        if locale is None:
            raise _exc('java.lang.NullPointerException', 'locale == null')
        return DecimalFormatSymbols(locale)

    def getZeroDigit(self):
        return self.zeroDigit

    def setZeroDigit(self, value):
        self.zeroDigit = _char(value)

    def getGroupingSeparator(self):
        return self.groupingSeparator

    def setGroupingSeparator(self, value):
        self.groupingSeparator = _char(value)

    def getDecimalSeparator(self):
        return self.decimalSeparator

    def setDecimalSeparator(self, value):
        self.decimalSeparator = _char(value)

    def getPerMill(self):
        return self.perMill

    def setPerMill(self, value):
        self.perMill = _char(value)

    def getPercent(self):
        return self.percent

    def setPercent(self, value):
        self.percent = _char(value)
        self.percent_string = self.percent

    def getDigit(self):
        return self.digit

    def setDigit(self, value):
        self.digit = _char(value)

    def getPatternSeparator(self):
        return self.patternSeparator

    def setPatternSeparator(self, value):
        self.patternSeparator = _char(value)

    def getInfinity(self):
        return self.infinity

    def setInfinity(self, value):
        self.infinity = value

    def getNaN(self):
        return self.NaN

    def setNaN(self, value):
        self.NaN = value

    def getMinusSign(self):
        return self.minusSign

    def setMinusSign(self, value):
        self.minusSign = _char(value)
        self.minus_string = self.minusSign

    def getCurrencySymbol(self):
        return self.currencySymbol

    def setCurrencySymbol(self, value):
        self.currencySymbol = value

    def getInternationalCurrencySymbol(self):
        return self.intlCurrencySymbol

    def setInternationalCurrencySymbol(self, value):
        self.intlCurrencySymbol = value
        self.currency = None
        if value is not None:
            try:
                self.currency = Currency.getInstance(value)
                self.currencySymbol = self.currency.getSymbol(self.locale)
            except IllegalArgumentException:
                self.currency = None

    def getCurrency(self):
        return self.currency

    def setCurrency(self, currency):
        if currency is None:
            raise _exc('java.lang.NullPointerException')
        self.currency = currency
        self.intlCurrencySymbol = currency.getCurrencyCode()
        self.currencySymbol = currency.getSymbol(self.locale)

    def getMonetaryDecimalSeparator(self):
        return self.monetarySeparator

    def setMonetaryDecimalSeparator(self, value):
        self.monetarySeparator = _char(value)

    def getExponentSeparator(self):
        return self.exponentialSeparator

    def setExponentSeparator(self, value):
        if value is None:
            raise _exc('java.lang.NullPointerException')
        self.exponentialSeparator = value

    def getExponentialSymbol(self):
        return self.exponential

    def setExponentialSymbol(self, value):
        self.exponential = _char(value)

    def getMinusSignString(self):
        return self.minus_string

    def getPercentString(self):
        return self.percent_string

    def getLocale(self):
        return self.locale

    def equals(self, other):
        if self is other:
            return True
        if not isinstance(other, DecimalFormatSymbols):
            return False
        return (self.zeroDigit == other.zeroDigit and self.groupingSeparator == other.groupingSeparator and self.decimalSeparator == other.decimalSeparator
                and self.percent == other.percent and self.perMill == other.perMill and self.digit == other.digit and self.minusSign == other.minusSign
                and self.patternSeparator == other.patternSeparator and self.infinity == other.infinity and self.NaN == other.NaN
                and self.currencySymbol == other.currencySymbol and self.intlCurrencySymbol == other.intlCurrencySymbol and self.currency is other.currency
                and self.monetarySeparator == other.monetarySeparator and self.exponentialSeparator == other.exponentialSeparator
                and self.locale.equals(other.locale))

    def hashCode(self):
        result = ord(self.zeroDigit)
        result = jcollections._int32(result * 37 + ord(self.groupingSeparator))
        return jcollections._int32(result * 37 + ord(self.decimalSeparator))

    def clone(self):
        copy = type(self).__new__(type(self))
        copy.__dict__.update(self.__dict__)
        return copy

    def toString(self):
        return ('DecimalFormatSymbols[locale=%s, zeroDigit=%s, groupingSeparator=%s, decimalSeparator=%s, perMill=%s, percent=%s, digit=%s, '
                'patternSeparator=%s, infinity=%s, NaN=%s, minusSign=%s, currencySymbol=%s, intlCurrencySymbol=%s, currency=%s, monetarySeparator=%s, '
                'exponential=%s, exponentialSeparator=%s]') % (
            self.locale.toString(), self.zeroDigit, self.groupingSeparator, self.decimalSeparator, self.perMill, self.percent, self.digit,
            self.patternSeparator, self.infinity, self.NaN, self.minusSign, self.currencySymbol, self.intlCurrencySymbol,
            'null' if self.currency is None else self.currency.toString(), self.monetarySeparator, self.exponential, self.exponentialSeparator)
