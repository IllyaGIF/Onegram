from onegram.emulation.android_view import Gravity, MotionEvent
from onegram.emulation.android_widget import LinearLayout, TextView
from onegram.jvm import JavaObject, java_class, java_interface


@java_interface('org.telegram.ui.Components.NumberPicker$Formatter')
class Formatter(JavaObject):
    def format(self, value):
        return str(value)


@java_class('org.telegram.ui.Components.NumberPicker')
class NumberPicker(LinearLayout):
    Formatter = Formatter

    def __init__(self, context=None, attributes=None, *arguments):
        LinearLayout.__init__(self, context)
        self.setOrientation(LinearLayout.VERTICAL)
        self.setGravity(Gravity.CENTER)
        self._min = 0
        self._max = 100
        self._value = 0
        self._count = 5
        self._wrap = True
        self._formatter = None
        self._listener = None
        self._touch_y = None
        self._rows = []
        self._rebuild()

    def _rebuild(self):
        from onegram.emulation.telegram_messenger import AndroidUtilities
        self.removeAllViews()
        self._rows = []
        for index in range(self._count):
            label = TextView(self.getContext())
            label.setTextSize(1, 18 if index == self._count // 2 else 14)
            label.setGravity(Gravity.CENTER)
            offset = index - self._count // 2
            label.setOnClickListener(lambda view, delta=offset: self.setValue(self._value + delta))
            self.addView(label, LinearLayout.LayoutParams(-1, AndroidUtilities.dp(32)))
            self._rows.append(label)
        self._refresh()

    def _label(self, value):
        formatter = self._formatter
        if formatter is None:
            return str(value)
        callback = getattr(formatter, 'format', formatter)
        return str(callback(value))

    def _refresh(self):
        middle = len(self._rows) // 2
        for index, label in enumerate(self._rows):
            value = self._value + index - middle
            if self._wrap:
                value = self._min + (value - self._min) % (self._max - self._min + 1)
            label.setText(self._label(value) if self._min <= value <= self._max else '')

    def setItemCount(self, count):
        self._count = max(1, min(9, int(count) | 1))
        self._rebuild()

    def setMinValue(self, value):
        self._min = int(value)
        self._max = max(self._min, self._max)
        self.setValue(self._value)

    def setMaxValue(self, value):
        self._max = max(self._min, int(value))
        self.setValue(self._value)

    def setValue(self, value):
        previous = self._value
        value = int(value)
        if self._wrap:
            value = self._min + (value - self._min) % (self._max - self._min + 1)
        self._value = min(self._max, max(self._min, value))
        self._refresh()
        if previous != self._value and self._listener is not None:
            callback = getattr(self._listener, 'onValueChange', self._listener)
            callback(self, previous, self._value)

    def getValue(self):
        return self._value

    def setWrapSelectorWheel(self, value):
        self._wrap = bool(value)
        self._refresh()

    def setFormatter(self, formatter):
        self._formatter = formatter
        self._refresh()

    def setOnValueChangedListener(self, listener):
        self._listener = listener

    def onTouchEvent(self, event):
        action = event.getAction()
        if action == MotionEvent.ACTION_DOWN:
            self._touch_y = event.getY()
            return True
        if action == MotionEvent.ACTION_UP and self._touch_y is not None:
            distance = float(event.getY()) - self._touch_y
            self._touch_y = None
            if abs(distance) > 8:
                self.setValue(self._value - int(round(distance / 32.0)))
            return True
        return LinearLayout.onTouchEvent(self, event)


@java_interface('android.widget.NumberPicker$Formatter')
class WidgetFormatter(JavaObject):
    def format(self, value):
        raise NotImplementedError


@java_interface('android.widget.NumberPicker$OnValueChangeListener')
class OnValueChangeListener(JavaObject):
    def onValueChange(self, picker, previous, current):
        raise NotImplementedError


@java_class('android.widget.NumberPicker')
class WidgetNumberPicker(NumberPicker):
    FOCUS_BEFORE_DESCENDANTS = 131072
    FOCUS_AFTER_DESCENDANTS = 262144
    FOCUS_BLOCK_DESCENDANTS = 393216
    Formatter = WidgetFormatter
    OnValueChangeListener = OnValueChangeListener
    _displayed = None

    def getMinValue(self):
        return self._min

    def getMaxValue(self):
        return self._max

    def getWrapSelectorWheel(self):
        return self._wrap

    def setDisplayedValues(self, values):
        self._displayed = None if values is None else [str(value) for value in values]
        self._refresh()

    def getDisplayedValues(self):
        return self._displayed

    def _label(self, value):
        displayed = self._displayed
        index = value - self._min
        return displayed[index] if displayed is not None and 0 <= index < len(displayed) else NumberPicker._label(self, value)
