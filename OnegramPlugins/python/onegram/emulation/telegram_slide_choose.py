from onegram.emulation.android_app import _call
from onegram.emulation.android_graphics_paint import Paint
from onegram.emulation.android_view import MeasureSpec, MotionEvent, View
from onegram.emulation.telegram_theme import color_by_name
from onegram.jvm import JavaObject, java_class, java_interface


def _dp(value):
    from onegram.emulation.telegram_messenger import AndroidUtilities
    return AndroidUtilities.dp(value)


@java_interface('org.telegram.ui.Components.SlideChooseView$Callback')
class Callback(JavaObject):
    def onOptionSelected(self, index):
        raise NotImplementedError

    def onTouchEnd(self):
        return None


@java_class('org.telegram.ui.Components.SlideChooseView')
class SlideChooseView(View):
    Callback = Callback

    def __init__(self, context, resources_provider=None):
        View.__init__(self, context)
        self.resourcesProvider = resources_provider
        self._options = ()
        self._selected_index = 0
        self._minimum_index = 0
        self._callback = None
        self._tracking = False
        self._line = Paint(Paint.ANTI_ALIAS_FLAG)
        self._text = Paint(Paint.ANTI_ALIAS_FLAG)
        self._text.setTextSize(float(_dp(13)))
        self.setWillNotDraw(False)

    def setCallback(self, callback):
        self._callback = callback

    def setMinAllowedIndex(self, index):
        self._minimum_index = max(0, int(index))
        if self._selected_index < self._minimum_index:
            self._selected_index = self._minimum_index
        self.invalidate()

    def setOptions(self, selected, *options):
        self._options = tuple('' if option is None else str(option) for option in options)
        self._selected_index = max(0, min(len(self._options) - 1, int(selected))) if self._options else 0
        self.requestLayout()
        self.invalidate()

    def getSelectedIndex(self):
        return self._selected_index

    def onMeasure(self, width_spec, height_spec):
        self.setMeasuredDimension(MeasureSpec.getSize(width_spec), _dp(74))

    def _position(self, index):
        margin = _dp(28)
        count = len(self._options)
        return margin + (self.getWidth() - 2.0 * margin) * index / (count - 1) if count > 1 else self.getWidth() / 2.0

    def _select(self, x):
        index = min(range(len(self._options)), key=lambda candidate: abs(self._position(candidate) - x))
        index = max(self._minimum_index, index)
        if index == self._selected_index:
            return
        self._selected_index = index
        self.invalidate()
        if self._callback is not None:
            _call(self._callback, 'onOptionSelected', index)

    def onTouchEvent(self, event):
        if not self.isEnabled() or not self._options:
            return False
        action = event.getAction() & 255
        if action == MotionEvent.ACTION_DOWN:
            self._tracking = True
            parent = self.getParent()
            if parent is not None:
                parent.requestDisallowInterceptTouchEvent(True)
        if not self._tracking:
            return False
        if action != MotionEvent.ACTION_CANCEL:
            self._select(event.getX())
        if action in (MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL):
            self._tracking = False
            if hasattr(self._callback, 'onTouchEnd'):
                self._callback.onTouchEnd()
        return True

    def onDraw(self, canvas):
        if not self._options:
            return
        center = float(_dp(50))
        active = color_by_name('switchTrackChecked')
        inactive = color_by_name('switchTrack')
        self._line.setStrokeWidth(float(_dp(2)))
        for index, option in enumerate(self._options):
            position = self._position(index)
            if index:
                self._line.setColor(active if index <= self._selected_index else inactive)
                canvas.drawLine(self._position(index - 1), center, position, center, self._line)
        for index, option in enumerate(self._options):
            position = self._position(index)
            self._line.setColor(active if index <= self._selected_index else inactive)
            canvas.drawCircle(position, center, float(_dp(6 if index == self._selected_index else 4)), self._line)
            self._text.setColor(color_by_name('windowBackgroundWhiteBlueText' if index == self._selected_index else 'windowBackgroundWhiteGrayText'))
            width = self._text.measureText(option)
            left = position - width / 2.0
            canvas.drawText(option, max(float(_dp(12)), min(self.getWidth() - _dp(12) - width, left)), float(_dp(28)), self._text)
