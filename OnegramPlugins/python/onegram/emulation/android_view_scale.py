import math

from onegram.emulation.android_view import MotionEvent, _call_listener
from onegram.jvm import JavaObject, java_class, java_interface


@java_interface('android.view.ScaleGestureDetector$OnScaleGestureListener')
class OnScaleGestureListener(JavaObject):
    def onScaleBegin(self, detector):
        return True

    def onScale(self, detector):
        return False

    def onScaleEnd(self, detector):
        pass


@java_class('android.view.ScaleGestureDetector$SimpleOnScaleGestureListener')
class SimpleOnScaleGestureListener(OnScaleGestureListener):
    pass


@java_class('android.view.ScaleGestureDetector')
class ScaleGestureDetector(JavaObject):
    OnScaleGestureListener = OnScaleGestureListener
    SimpleOnScaleGestureListener = SimpleOnScaleGestureListener

    def __init__(self, context, listener, *arguments):
        self._listener = listener
        self._active = False
        self._focus = (0.0, 0.0)
        self._current_span = 0.0
        self._previous_span = 0.0
        self._event_time = 0
        self._previous_time = 0

    def onTouchEvent(self, event):
        action = event.getActionMasked()
        count = event.getPointerCount()
        if action in (MotionEvent.ACTION_CANCEL, MotionEvent.ACTION_UP) or count < 2:
            if self._active:
                _call_listener(self._listener, 'onScaleEnd', self)
                self._active = False
            return False
        x1, y1 = float(event.getX(0)), float(event.getY(0))
        x2, y2 = float(event.getX(1)), float(event.getY(1))
        self._focus = ((x1 + x2) / 2.0, (y1 + y2) / 2.0)
        span = math.hypot(x2 - x1, y2 - y1)
        self._previous_time = self._event_time
        self._event_time = event.getEventTime()
        if not self._active:
            self._previous_span = self._current_span = span
            self._active = bool(_call_listener(self._listener, 'onScaleBegin', self))
            return self._active
        self._previous_span, self._current_span = self._current_span, span
        if self._previous_span <= 0:
            return False
        return bool(_call_listener(self._listener, 'onScale', self))

    def isInProgress(self):
        return self._active

    def getFocusX(self):
        return self._focus[0]

    def getFocusY(self):
        return self._focus[1]

    def getCurrentSpan(self):
        return self._current_span

    def getPreviousSpan(self):
        return self._previous_span

    def getScaleFactor(self):
        return self._current_span / self._previous_span if self._previous_span > 0 else 1.0

    def getEventTime(self):
        return self._event_time

    def getTimeDelta(self):
        return self._event_time - self._previous_time
