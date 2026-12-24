import calendar
import datetime

from onegram.emulation.android_app import _call
from onegram.emulation.android_widget import FrameLayout
from onegram.emulation.telegram_alert import AlertDialog
from onegram.emulation.telegram_schedule_dialog import _month_name, _picker, _picker_row
from onegram.jvm import JavaObject, java_class, java_interface


@java_interface('android.app.DatePickerDialog$OnDateSetListener')
class OnDateSetListener(JavaObject):
    def onDateSet(self, view, year, month, day):
        raise NotImplementedError


@java_interface('android.app.TimePickerDialog$OnTimeSetListener')
class OnTimeSetListener(JavaObject):
    def onTimeSet(self, view, hour, minute):
        raise NotImplementedError


@java_class('android.widget.DatePicker')
class DatePicker(FrameLayout):
    def __init__(self, context):
        FrameLayout.__init__(self, context)
        today = datetime.date.today()
        self._minimum = datetime.date(1900, 1, 1)
        self._maximum = datetime.date(2100, 12, 31)
        self._listener = None
        self._years = _picker(context, self._minimum.year, self._maximum.year, today.year)
        self._months = _picker(context, 0, 11, today.month - 1, _month_name)
        self._days = _picker(context, 1, 31, today.day)
        for picker in (self._years, self._months, self._days):
            picker.setOnValueChangedListener(self._changed)
        self.addView(_picker_row(context, self._days, self._months, self._years), FrameLayout.LayoutParams(-1, -2))

    def _date(self):
        year, month = self._years.getValue(), self._months.getValue() + 1
        return datetime.date(year, month, min(self._days.getValue(), calendar.monthrange(year, month)[1]))

    def _show(self, date):
        date = max(self._minimum, min(self._maximum, date))
        self._years.setMinValue(self._minimum.year)
        self._years.setMaxValue(self._maximum.year)
        self._years.setValue(date.year)
        self._months.setValue(date.month - 1)
        self._days.setMaxValue(calendar.monthrange(date.year, date.month)[1])
        self._days.setValue(date.day)

    def _changed(self, *arguments):
        self._show(self._date())
        if self._listener is not None:
            _call(self._listener, 'onDateChanged', self, self.getYear(), self.getMonth(), self.getDayOfMonth())

    def init(self, year, month, day, listener):
        self._listener = listener
        self.updateDate(year, month, day)

    def updateDate(self, year, month, day):
        self._show(datetime.date(int(year), int(month) + 1, int(day)))

    def getYear(self):
        return self._date().year

    def getMonth(self):
        return self._date().month - 1

    def getDayOfMonth(self):
        return self._date().day

    def setMinDate(self, milliseconds):
        self._minimum = datetime.date.fromtimestamp(int(milliseconds) / 1000.0)
        self._show(self._date())

    def setMaxDate(self, milliseconds):
        self._maximum = datetime.date.fromtimestamp(int(milliseconds) / 1000.0)
        self._show(self._date())


@java_class('android.widget.TimePicker')
class TimePicker(FrameLayout):
    def __init__(self, context):
        FrameLayout.__init__(self, context)
        now = datetime.datetime.now()
        self._hours = _picker(context, 0, 23, now.hour, lambda value: '%02d' % value)
        self._minutes = _picker(context, 0, 59, now.minute, lambda value: '%02d' % value)
        self.addView(_picker_row(context, self._hours, self._minutes), FrameLayout.LayoutParams(-1, -2))

    def getHour(self):
        return self._hours.getValue()

    def setHour(self, hour):
        self._hours.setValue(int(hour))

    def getMinute(self):
        return self._minutes.getValue()

    def setMinute(self, minute):
        self._minutes.setValue(int(minute))

    getCurrentHour = getHour
    setCurrentHour = setHour
    getCurrentMinute = getMinute
    setCurrentMinute = setMinute


class _PickerDialog(AlertDialog):
    def _install(self, context, view, accept):
        from onegram.emulation.telegram_messenger import LocaleController
        AlertDialog.__init__(self, context)
        self._custom_view = view
        self._custom_height = -2
        self.setPositiveButton(LocaleController.getString('OK'), lambda dialog, which: accept())
        self.setNegativeButton(LocaleController.getString('Cancel'), None)


@java_class('android.app.DatePickerDialog')
class DatePickerDialog(_PickerDialog):
    OnDateSetListener = OnDateSetListener

    def __init__(self, context, *arguments):
        if arguments and isinstance(arguments[0], int):
            arguments = arguments[1:]
        self._listener = arguments[0] if arguments else None
        self._date_picker = DatePicker(context)
        if len(arguments) == 4:
            self._date_picker.updateDate(*arguments[1:])
        self._install(context, self._date_picker, self._accept)

    def _accept(self):
        if self._listener is not None:
            picker = self._date_picker
            _call(self._listener, 'onDateSet', picker, picker.getYear(), picker.getMonth(), picker.getDayOfMonth())

    def setOnDateSetListener(self, listener):
        self._listener = listener

    def getDatePicker(self):
        return self._date_picker

    def updateDate(self, year, month, day):
        self._date_picker.updateDate(year, month, day)


@java_class('android.app.TimePickerDialog')
class TimePickerDialog(_PickerDialog):
    OnTimeSetListener = OnTimeSetListener

    def __init__(self, context, *arguments):
        if isinstance(arguments[0], int):
            arguments = arguments[1:]
        self._listener, hour, minute = arguments[:3]
        self._time_picker = TimePicker(context)
        self.updateTime(hour, minute)
        self._install(context, self._time_picker, self._accept)

    def _accept(self):
        if self._listener is not None:
            _call(self._listener, 'onTimeSet', self._time_picker, self._time_picker.getHour(), self._time_picker.getMinute())

    def updateTime(self, hour, minute):
        self._time_picker.setHour(hour)
        self._time_picker.setMinute(minute)
