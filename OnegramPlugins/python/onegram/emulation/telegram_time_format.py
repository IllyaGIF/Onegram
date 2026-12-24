from onegram.emulation.java_text_date import SimpleDateFormat
from onegram.jvm import JavaObject, java_class, signature, variants


@java_class('org.telegram.messenger.time.FastDateFormat')
class FastDateFormat(JavaObject):
    def __init__(self, pattern, zone, locale):
        self._pattern = str(pattern)
        self._zone = zone
        self._locale = locale

    @staticmethod
    def getInstance(pattern, *arguments):
        from onegram.emulation.java_locale import Locale
        locale = next((value for value in arguments if isinstance(value, Locale)), None)
        zone = next((value for value in arguments if value is not None and not isinstance(value, Locale)), None)
        return FastDateFormat(pattern, zone, locale if locale is not None else Locale.getDefault())

    def _render(self, date):
        formatter = SimpleDateFormat(self._pattern, self._locale)
        if self._zone is not None:
            formatter.setTimeZone(self._zone)
        return formatter.format(date)

    @signature('long', returns='java.lang.String')
    def _format_millis(self, millis):
        from onegram.emulation.java_util import Date
        return self._render(Date(int(millis)))

    @signature('java.util.Date', returns='java.lang.String')
    def _format_date(self, date):
        return self._render(date)

    @signature('java.util.Calendar', returns='java.lang.String')
    def _format_calendar(self, calendar):
        return self._render(calendar.getTime())

    @signature('long', 'java.lang.StringBuffer', returns='java.lang.StringBuffer')
    def _format_millis_into(self, millis, buffer):
        return buffer.append(self._format_millis(millis))

    @signature('java.util.Date', 'java.lang.StringBuffer', returns='java.lang.StringBuffer')
    def _format_date_into(self, date, buffer):
        return buffer.append(self._format_date(date))

    @signature('java.util.Calendar', 'java.lang.StringBuffer', returns='java.lang.StringBuffer')
    def _format_calendar_into(self, calendar, buffer):
        return buffer.append(self._format_calendar(calendar))

    format = variants(_format_millis, _format_date, _format_calendar, _format_millis_into, _format_date_into, _format_calendar_into)

    def getPattern(self):
        return self._pattern

    def getTimeZone(self):
        from onegram.emulation.java_timezone import TimeZone
        return self._zone if self._zone is not None else TimeZone.getDefault()

    def getLocale(self):
        return self._locale

    def equals(self, other):
        return isinstance(other, FastDateFormat) and (other._pattern, other._zone, other._locale) == (self._pattern, self._zone, self._locale)
