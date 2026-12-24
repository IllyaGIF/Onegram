import threading

from onegram import jcollections, jvm
from onegram.emulation.android_text import SpannableStringBuilder, SpannedString, Spanned, char_at, length, to_string
from onegram.emulation.java_lang_core import utf16
from onegram.jvm import JavaObject, java_class

_locale_lock = threading.Lock()
_is_24_hour_cache = []
_CONTEXT_FORMAT = 0
_CONTEXT_STANDALONE = 1
_WIDTH_ABBREVIATED = 0
_WIDTH_WIDE = 1
_WIDTH_NARROW = 2
_MONTH_KEYS = {(_CONTEXT_FORMAT, _WIDTH_WIDE): 'months', (_CONTEXT_FORMAT, _WIDTH_ABBREVIATED): 'short_months',
               (_CONTEXT_FORMAT, _WIDTH_NARROW): 'narrow_months', (_CONTEXT_STANDALONE, _WIDTH_WIDE): 'standalone_months',
               (_CONTEXT_STANDALONE, _WIDTH_ABBREVIATED): 'standalone_short_months', (_CONTEXT_STANDALONE, _WIDTH_NARROW): 'standalone_narrow_months'}
_WEEKDAY_KEYS = {(_CONTEXT_FORMAT, _WIDTH_WIDE): 'weekdays', (_CONTEXT_FORMAT, _WIDTH_ABBREVIATED): 'short_weekdays',
                 (_CONTEXT_FORMAT, _WIDTH_NARROW): 'narrow_weekdays', (_CONTEXT_STANDALONE, _WIDTH_WIDE): 'standalone_weekdays',
                 (_CONTEXT_STANDALONE, _WIDTH_ABBREVIATED): 'standalone_short_weekdays',
                 (_CONTEXT_STANDALONE, _WIDTH_NARROW): 'standalone_narrow_weekdays'}


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _icu_identifier(locale):
    from onegram.emulation import java_locale
    return java_locale.icu_identifier(locale)


def _date_symbols(locale):
    from onegram.emulation import native_icu_data
    return native_icu_data.date_symbols(_icu_identifier(locale))


def _weekdays(symbols, key):
    values = symbols[key]
    return values if len(values) == 8 else ('',) + tuple(values)


def _default_locale():
    from onegram.emulation.java_locale import Locale
    return Locale.getDefault()


def _format_decimal(pattern, value):
    from onegram.emulation.java_lang_core import String
    return String.format(_default_locale(), pattern, value)


def _zero_pad(value, minimum_digits):
    return _format_decimal('%0' + str(minimum_digits) + 'd', value)


def _context_locale(context):
    return context.getResources().getConfiguration().locale


def _settings_system():
    found = jvm.find_class('android.provider.Settings$System')
    return None if found is None else found._python_class


def _compatible_english_pattern(locale, pattern):
    if pattern is None or locale is None or locale.getLanguage() != 'en':
        return pattern
    region = locale.getCountry()
    if region and region != 'US':
        return pattern
    return pattern.replace('\u202f', ' ')


def _best_pattern(locale, skeleton):
    from onegram.emulation import native_icu_data
    return native_icu_data.best_pattern(_icu_identifier(locale), skeleton)


@java_class('android.text.format.DateFormat')
class DateFormat(JavaObject):
    QUOTE = "'"
    AM_PM = 'a'
    CAPITAL_AM_PM = 'A'
    DATE = 'd'
    DAY = 'E'
    HOUR = 'h'
    HOUR_OF_DAY = 'k'
    MINUTE = 'm'
    MONTH = 'M'
    STANDALONE_MONTH = 'L'
    SECONDS = 's'
    TIME_ZONE = 'z'
    YEAR = 'y'

    @staticmethod
    def is24HourFormat(context, *user_handle):
        settings = _settings_system()
        if settings is not None:
            value = settings.getString(context.getContentResolver(), settings.TIME_12_24)
            if value is not None:
                return value == '24'
        return DateFormat.is24HourLocale(_context_locale(context))

    @staticmethod
    def is24HourLocale(locale):
        from onegram.emulation.java_text_date import SimpleDateFormat
        from onegram.emulation import java_text_date
        with _locale_lock:
            if _is_24_hour_cache and _is_24_hour_cache[0].equals(locale):
                return _is_24_hour_cache[1]
        natural = java_text_date.DateFormat.getTimeInstance(java_text_date.DateFormat.LONG, locale)
        is_24_hour = DateFormat.hasDesignator(natural.toPattern(), 'H') if isinstance(natural, SimpleDateFormat) else False
        with _locale_lock:
            _is_24_hour_cache[:] = [locale, is_24_hour]
        return is_24_hour

    @staticmethod
    def getBestDateTimePattern(locale, skeleton):
        return _compatible_english_pattern(locale, _best_pattern(locale, skeleton))

    @staticmethod
    def getTimeFormat(context):
        from onegram.emulation.java_text_date import SimpleDateFormat
        return SimpleDateFormat(DateFormat.getTimeFormatString(context), _context_locale(context))

    @staticmethod
    def getTimeFormatString(context, *user_handle):
        locale = _context_locale(context)
        pattern = _best_pattern(locale, 'Hm' if DateFormat.is24HourFormat(context, *user_handle) else 'hm')
        return _compatible_english_pattern(locale, pattern)

    @staticmethod
    def _date_instance(context, style):
        from onegram.emulation import java_text_date
        return java_text_date.DateFormat.getDateInstance(style, _context_locale(context))

    @staticmethod
    def getDateFormat(context):
        from onegram.emulation import java_text_date
        return DateFormat._date_instance(context, java_text_date.DateFormat.SHORT)

    @staticmethod
    def getLongDateFormat(context):
        from onegram.emulation import java_text_date
        return DateFormat._date_instance(context, java_text_date.DateFormat.LONG)

    @staticmethod
    def getMediumDateFormat(context):
        from onegram.emulation import java_text_date
        return DateFormat._date_instance(context, java_text_date.DateFormat.MEDIUM)

    @staticmethod
    def getDateFormatOrder(argument):
        pattern = argument if isinstance(argument, str) else DateFormat._date_format_string(argument)
        units = utf16(pattern)
        result = ['\0', '\0', '\0']
        result_index = 0
        saw_day = saw_month = saw_year = False
        index = 0
        while index < len(units):
            character = units[index]
            if character in 'dLMy':
                if character == 'd' and not saw_day:
                    result[result_index] = 'd'
                    result_index += 1
                    saw_day = True
                elif character in 'LM' and not saw_month:
                    result[result_index] = 'M'
                    result_index += 1
                    saw_month = True
                elif character == 'y' and not saw_year:
                    result[result_index] = 'y'
                    result_index += 1
                    saw_year = True
            elif character == 'G':
                pass
            elif 'a' <= character <= 'z' or 'A' <= character <= 'Z':
                raise _exc('java.lang.IllegalArgumentException', "Bad pattern character '" + character + "' in " + pattern)
            elif character == "'":
                if index < len(units) - 1 and units[index + 1] == "'":
                    index += 1
                else:
                    index = units.find("'", index + 1)
                    if index == -1:
                        raise _exc('java.lang.IllegalArgumentException', 'Bad quoting in ' + pattern)
                    index += 1
            index += 1
        return jvm.array_type('char')(result)

    @staticmethod
    def _date_format_string(context):
        from onegram.emulation import java_text_date
        from onegram.emulation.java_text_date import SimpleDateFormat
        instance = java_text_date.DateFormat.getDateInstance(java_text_date.DateFormat.SHORT, _context_locale(context))
        if isinstance(instance, SimpleDateFormat):
            return instance.toPattern()
        raise _exc('java.lang.AssertionError', '!(df instanceof SimpleDateFormat)')

    @staticmethod
    def hasSeconds(text):
        return DateFormat.hasDesignator(text, DateFormat.SECONDS)

    @staticmethod
    def hasDesignator(text, designator):
        if text is None:
            return False
        inside_quote = False
        for index in range(length(text)):
            character = char_at(text, index)
            if character == "'":
                inside_quote = not inside_quote
            elif not inside_quote and character == designator:
                return True
        return False

    @staticmethod
    def format(text, value):
        from onegram.emulation.java_gregorian import GregorianCalendar
        from onegram.emulation.java_util import Date
        calendar_class = jvm.require_class('java.util.Calendar')
        if calendar_class.isInstance(value):
            return DateFormat._format_calendar(text, value)
        if not isinstance(value, Date):
            value = Date(int(value))
        calendar = GregorianCalendar()
        calendar.setTime(value)
        return DateFormat._format_calendar(text, calendar)

    @staticmethod
    def _format_calendar(text, date):
        from onegram.emulation.java_gregorian import Calendar
        builder = SpannableStringBuilder(text)
        symbols = _date_symbols(_default_locale())
        am_pm = symbols['am_pms']
        size = length(text)
        index = 0
        while index < size:
            count = 1
            character = char_at(builder, index)
            if character == "'":
                count = DateFormat.appendQuotedText(builder, index)
                size = builder.length()
                index += count
                continue
            while index + count < size and char_at(builder, index + count) == character:
                count += 1
            if character in 'Aa':
                replacement = am_pm[date.get(Calendar.AM_PM) - Calendar.AM]
            elif character == 'd':
                replacement = _zero_pad(date.get(Calendar.DATE), count)
            elif character in 'cE':
                replacement = DateFormat._day_of_week_string(symbols, date.get(Calendar.DAY_OF_WEEK), count, character)
            elif character in 'Kh':
                hour = date.get(Calendar.HOUR)
                if character == 'h' and hour == 0:
                    hour = 12
                replacement = _zero_pad(hour, count)
            elif character in 'Hk':
                replacement = _zero_pad(date.get(Calendar.HOUR_OF_DAY), count)
            elif character in 'LM':
                replacement = DateFormat._month_string(symbols, date.get(Calendar.MONTH), count, character)
            elif character == 'm':
                replacement = _zero_pad(date.get(Calendar.MINUTE), count)
            elif character == 's':
                replacement = _zero_pad(date.get(Calendar.SECOND), count)
            elif character == 'y':
                year = date.get(Calendar.YEAR)
                replacement = _zero_pad(year - int(year / 100) * 100, 2) if count <= 2 else _format_decimal('%d', year)
            elif character == 'z':
                replacement = DateFormat._time_zone_string(date, count)
            else:
                replacement = None
            if replacement is not None:
                builder.replace(index, index + count, replacement)
                count = length(replacement)
                size = builder.length()
            index += count
        if isinstance(text, Spanned):
            return SpannedString(builder)
        return to_string(builder)

    @staticmethod
    def _day_of_week_string(symbols, day, count, kind):
        context = _CONTEXT_STANDALONE if kind == 'c' else _CONTEXT_FORMAT
        if count == 5:
            width = _WIDTH_NARROW
        elif count == 4:
            width = _WIDTH_WIDE
        else:
            width = _WIDTH_ABBREVIATED
        return _weekdays(symbols, _WEEKDAY_KEYS[(context, width)])[day]

    @staticmethod
    def _month_string(symbols, month, count, kind):
        context = _CONTEXT_STANDALONE if kind == 'L' else _CONTEXT_FORMAT
        if count == 5:
            return symbols[_MONTH_KEYS[(context, _WIDTH_NARROW)]][month]
        if count == 4:
            return symbols[_MONTH_KEYS[(context, _WIDTH_WIDE)]][month]
        if count == 3:
            return symbols[_MONTH_KEYS[(context, _WIDTH_ABBREVIATED)]][month]
        return _zero_pad(month + 1, count)

    @staticmethod
    def _time_zone_string(date, count):
        from onegram.emulation.java_gregorian import Calendar
        from onegram.emulation.java_timezone import TimeZone
        zone = date.getTimeZone()
        if count < 2:
            return DateFormat._format_zone_offset(date.get(Calendar.DST_OFFSET) + date.get(Calendar.ZONE_OFFSET), count)
        return zone.getDisplayName(date.get(Calendar.DST_OFFSET) != 0, TimeZone.SHORT)

    @staticmethod
    def _format_zone_offset(offset, count):
        offset = int(offset / 1000)
        sign = '+'
        if offset < 0:
            sign = '-'
            offset = -offset
        return sign + _zero_pad(offset // 3600, 2) + _zero_pad((offset % 3600) // 60, 2)

    @staticmethod
    def appendQuotedText(builder, index):
        size = builder.length()
        if index + 1 < size and char_at(builder, index + 1) == "'":
            builder.delete(index, index + 1)
            return 1
        count = 0
        builder.delete(index, index + 1)
        size -= 1
        while index < size:
            character = char_at(builder, index)
            if character == "'":
                if index + 1 < size and char_at(builder, index + 1) == "'":
                    builder.delete(index, index + 1)
                    size -= 1
                    count += 1
                    index += 1
                else:
                    builder.delete(index, index + 1)
                    break
            else:
                index += 1
                count += 1
        return count
