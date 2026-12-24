import datetime
import time
from onegram.emulation.android_widget import EditText, LinearLayout, TextView
from onegram.jvm import JavaObject, java_class, java_interface


def _dp(value):
    from onegram.emulation.telegram_messenger import AndroidUtilities
    return AndroidUtilities.dp(value)


def _month_name(value):
    from onegram.emulation.java_text_symbols import DateFormatSymbols
    return str(DateFormatSymbols.getInstance().getShortMonths()[value])


def _picker(context, minimum, maximum, value, formatter=None):
    from onegram.emulation.telegram_compat_picker import NumberPicker
    picker = NumberPicker(context)
    picker.setWrapSelectorWheel(False)
    picker.setMinValue(minimum)
    picker.setMaxValue(maximum)
    if formatter is not None:
        picker.setFormatter(formatter)
    picker.setValue(value)
    return picker


def _picker_row(context, *pickers):
    row = LinearLayout(context)
    row.setOrientation(LinearLayout.HORIZONTAL)
    row.setPadding(_dp(12), _dp(8), _dp(12), _dp(8))
    for picker in pickers:
        row.addView(picker, LinearLayout.LayoutParams(0, -2, 1.0))
    return row


@java_interface('org.telegram.ui.Components.AlertsCreator$DatePickerDelegate')
class DatePickerDelegate(JavaObject):
    def didSelectDate(self, year, month, day):
        raise NotImplementedError


@java_class('org.telegram.ui.Components.AlertsCreator')
class AlertsCreator(JavaObject):
    DatePickerDelegate = DatePickerDelegate

    @staticmethod
    def createDatePickerDialog(context, *arguments):
        if arguments and isinstance(arguments[0], int):
            return AlertsCreator._calendar_date_dialog(context, *arguments)
        return AlertsCreator._timestamp_dialog(context, *arguments)

    @staticmethod
    def _calendar_date_dialog(context, min_year, max_year, current_year_difference, selected_day, selected_month, selected_year, title, check_minimum, delegate):
        import calendar
        from onegram.emulation.android_app import _call
        from onegram.emulation.telegram_alert import AlertDialog
        from onegram.emulation.telegram_messenger import LocaleController
        today = datetime.date.today()
        first, last = today.year + int(min_year), today.year + int(max_year)
        chosen_year = int(selected_year) if int(selected_year) > 0 else today.year + int(current_year_difference)
        chosen_month = int(selected_month) if int(selected_month) >= 0 else today.month - 1
        chosen_day = int(selected_day) if int(selected_day) > 0 else today.day
        years = _picker(context, first, last, chosen_year)
        months = _picker(context, 0, 11, chosen_month, _month_name)
        days = _picker(context, 1, calendar.monthrange(years.getValue(), months.getValue() + 1)[1], chosen_day)

        def limit_days(*ignored):
            days.setMaxValue(calendar.monthrange(years.getValue(), months.getValue() + 1)[1])
            if check_minimum and (years.getValue(), months.getValue() + 1, days.getValue()) < (today.year, today.month, today.day):
                years.setValue(today.year)
                months.setValue(today.month - 1)
                days.setValue(today.day)
        for picker in (years, months, days):
            picker.setOnValueChangedListener(limit_days)

        def accept(dialog, which):
            _call(delegate, 'didSelectDate', years.getValue(), months.getValue(), days.getValue())
        builder = AlertDialog.Builder(context)
        builder.setTitle(title)
        builder.setView(_picker_row(context, days, months, years))
        builder.setPositiveButton(LocaleController.getString('Set'), accept)
        builder.setNegativeButton(LocaleController.getString('Cancel'), None)
        return builder

    @staticmethod
    def _timestamp_dialog(context, title, button_text, current, delegate, *arguments):
        from onegram.emulation.android_app import _call
        from onegram.emulation.telegram_alert import AlertDialog
        from onegram.emulation.telegram_messenger import LocaleController
        now = datetime.datetime.now()
        start = datetime.datetime.fromtimestamp(int(current)) if int(current) > 0 else now
        start = max(start, now)

        def day_name(offset):
            moment = now + datetime.timedelta(days=offset)
            return '%d %s' % (moment.day, _month_name(moment.month - 1))
        days = _picker(context, 0, 365, (start.date() - now.date()).days, day_name)
        hours = _picker(context, 0, 23, start.hour, lambda value: '%02d' % value)
        minutes = _picker(context, 0, 59, start.minute, lambda value: '%02d' % value)

        def accept(dialog, which):
            day = now.date() + datetime.timedelta(days=days.getValue())
            moment = datetime.datetime.combine(day, datetime.time(hours.getValue(), minutes.getValue()))
            _call(delegate, 'didSelectDate', True, max(int(moment.timestamp()), int(time.time()) + 60))
        builder = AlertDialog.Builder(context)
        builder.setTitle(title)
        builder.setView(_picker_row(context, days, hours, minutes))
        builder.setPositiveButton(button_text, accept)
        builder.setNegativeButton(LocaleController.getString('Cancel'), None)
        return builder

    @staticmethod
    def createTimePickerDialog(context, title, current, minimum, maximum, selected):
        from onegram.emulation.android_app import _call
        from onegram.emulation.telegram_alert import AlertDialog
        from onegram.emulation.telegram_messenger import LocaleController
        minimum, maximum = int(minimum), int(maximum)
        current = max(minimum, min(maximum, int(current)))
        hours = _picker(context, minimum // 60, maximum // 60, current // 60, lambda value: '%02d' % value)
        minutes = _picker(context, 0, 59, current % 60, lambda value: '%02d' % value)

        def limit(*ignored):
            total = hours.getValue() * 60 + minutes.getValue()
            allowed = max(minimum, min(maximum, total))
            if allowed != total:
                hours.setValue(allowed // 60)
                minutes.setValue(allowed % 60)
        hours.setOnValueChangedListener(limit)
        minutes.setOnValueChangedListener(limit)
        builder = AlertDialog.Builder(context)
        builder.setTitle(title)
        builder.setView(_picker_row(context, hours, minutes))
        builder.setPositiveButton(LocaleController.getString('Set'),
                                  lambda dialog, which: _call(selected, 'run', hours.getValue() * 60 + minutes.getValue()))
        builder.setNegativeButton(LocaleController.getString('Cancel'), None)
        builder.show()

    @staticmethod
    def createScheduleDatePickerDialog(context, *args):
        from onegram.emulation.android_app import _call
        from onegram.emulation.telegram_alert import AlertDialog
        from onegram.emulation.telegram_theme import color_by_name
        delegate = next((arg for arg in args if hasattr(arg, 'didSelectDate')), None)
        if delegate is None:
            from onegram.emulation.java_lang import IllegalArgumentException
            raise IllegalArgumentException('ScheduleDatePickerDelegate is required')
        now = datetime.datetime.now() + datetime.timedelta(minutes=5)
        root = LinearLayout(context)
        root.setOrientation(LinearLayout.VERTICAL)
        root.setPadding(_dp(20), _dp(8), _dp(20), 0)
        field = EditText(context)
        field.setText(now.strftime('%Y-%m-%d %H:%M'))
        field.setSingleLine(True)
        root.addView(field, LinearLayout.LayoutParams(-1, _dp(52)))
        error = TextView(context)
        error.setTextSize(1, 13)
        error.setTextColor(color_by_name('text_RedRegular'))
        root.addView(error, LinearLayout.LayoutParams(-1, -2))
        from onegram.emulation.telegram_messenger import LocaleController
        dialog = AlertDialog.Builder(context).setTitle(LocaleController.getString('ScheduleMessage')).setView(root).create()
        dialog.setDismissDialogByButtons(False)

        def accept(which_dialog, which):
            try:
                value = datetime.datetime.strptime(str(field.getText()).strip(), '%Y-%m-%d %H:%M')
                timestamp = int(value.timestamp())
                if timestamp <= time.time():
                    raise ValueError
            except ValueError:
                error.setText(LocaleController.getString('BoostingSelectDateTime'))
                return
            _call(delegate, 'didSelectDate', False, timestamp)
            dialog.dismiss()

        dialog.setPositiveButton(LocaleController.getString('Schedule'), accept)
        dialog.setNegativeButton(LocaleController.getString('Cancel'), lambda ignored, which: dialog.dismiss())
        dialog.show()
        return dialog



@java_interface('org.telegram.ui.Components.AlertsCreator$ScheduleDatePickerDelegate')
class ScheduleDatePickerDelegate(JavaObject):
    def didSelectDate(self, notify, schedule_date):
        raise NotImplementedError
