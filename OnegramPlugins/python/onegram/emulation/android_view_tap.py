import math

from onegram.emulation.android_app import _call
from onegram.emulation.android_view import MotionEvent, ViewConfiguration
from onegram.jvm import JavaObject, java_class, java_interface


@java_interface('android.view.GestureDetector$OnGestureListener')
class OnGestureListener(JavaObject):
    def onDown(self, event):
        raise NotImplementedError

    def onShowPress(self, event):
        raise NotImplementedError

    def onSingleTapUp(self, event):
        raise NotImplementedError

    def onScroll(self, first, second, distance_x, distance_y):
        raise NotImplementedError

    def onLongPress(self, event):
        raise NotImplementedError

    def onFling(self, first, second, velocity_x, velocity_y):
        raise NotImplementedError


@java_interface('android.view.GestureDetector$OnDoubleTapListener')
class OnDoubleTapListener(JavaObject):
    def onSingleTapConfirmed(self, event):
        raise NotImplementedError

    def onDoubleTap(self, event):
        raise NotImplementedError

    def onDoubleTapEvent(self, event):
        raise NotImplementedError


@java_class('android.view.GestureDetector$SimpleOnGestureListener')
class SimpleOnGestureListener(OnGestureListener, OnDoubleTapListener):
    def onDown(self, event):
        return False

    def onShowPress(self, event):
        return None

    def onSingleTapUp(self, event):
        return False

    def onScroll(self, first, second, distance_x, distance_y):
        return False

    def onLongPress(self, event):
        return None

    def onFling(self, first, second, velocity_x, velocity_y):
        return False

    def onSingleTapConfirmed(self, event):
        return False

    def onDoubleTap(self, event):
        return False

    def onDoubleTapEvent(self, event):
        return False


@java_class('android.view.GestureDetector')
class GestureDetector(JavaObject):
    OnGestureListener = OnGestureListener
    OnDoubleTapListener = OnDoubleTapListener
    SimpleOnGestureListener = SimpleOnGestureListener

    def __init__(self, context, listener, *arguments):
        from onegram.emulation.android_os import Handler, Looper
        configuration = ViewConfiguration.get(context)
        self._handler = Handler(Looper.getMainLooper())
        self._listener = listener
        self._double_tap = listener if hasattr(listener, 'onDoubleTap') else None
        self._long_press_enabled = True
        self._slop = configuration.getScaledTouchSlop()
        self._minimum_velocity = configuration.getScaledMinimumFlingVelocity()
        self._down = None
        self._previous_tap = None
        self._confirmation = None
        self._long_press = None
        self._moved = False
        self._long_pressed = False
        self._second_tap = False
        self._last = (0.0, 0.0)
        self._samples = []

    def setOnDoubleTapListener(self, listener):
        self._double_tap = listener

    def setIsLongpressEnabled(self, value):
        self._long_press_enabled = bool(value)

    def isLongpressEnabled(self):
        return self._long_press_enabled

    def _cancel(self, name):
        action = getattr(self, name)
        if action is not None:
            self._handler.removeCallbacks(action)
            setattr(self, name, None)

    def _begin(self, event):
        now = event.getEventTime()
        x, y = event.getX(), event.getY()
        previous = self._previous_tap
        self._second_tap = (self._double_tap is not None and self._confirmation is not None and previous is not None
                            and now - previous.getEventTime() <= ViewConfiguration.getDoubleTapTimeout()
                            and math.hypot(x - previous.getX(), y - previous.getY()) <= self._slop * 12)
        self._cancel('_confirmation')
        self._cancel('_long_press')
        self._down = MotionEvent.obtain(event)
        self._moved = self._long_pressed = False
        self._last = x, y
        self._samples = [(now, x, y)]
        handled = False
        if self._second_tap:
            handled = bool(_call(self._double_tap, 'onDoubleTap', self._down)) | bool(_call(self._double_tap, 'onDoubleTapEvent', event))
        if self._long_press_enabled:
            def long_press():
                self._long_press = None
                self._long_pressed = True
                _call(self._listener, 'onLongPress', self._down)
            self._long_press = long_press
            self._handler.postDelayed(long_press, ViewConfiguration.getLongPressTimeout())
        return bool(_call(self._listener, 'onDown', event)) or handled

    def _move(self, event):
        if self._down is None or self._long_pressed:
            return False
        now, x, y = event.getEventTime(), event.getX(), event.getY()
        self._samples = [sample for sample in self._samples if now - sample[0] <= 100] + [(now, x, y)]
        if self._second_tap:
            return bool(_call(self._double_tap, 'onDoubleTapEvent', event))
        if not self._moved and math.hypot(x - self._down.getX(), y - self._down.getY()) <= self._slop:
            return False
        if not self._moved:
            self._moved = True
            self._cancel('_long_press')
        distance = self._last[0] - x, self._last[1] - y
        self._last = x, y
        return bool(_call(self._listener, 'onScroll', self._down, event, *distance))

    def _finish(self, event):
        self._cancel('_long_press')
        down = self._down
        if down is None or self._long_pressed:
            return False
        if self._second_tap:
            self._previous_tap = None
            return bool(_call(self._double_tap, 'onDoubleTapEvent', event))
        if self._moved:
            started, x, y = self._samples[0]
            elapsed = event.getEventTime() - started
            if elapsed <= 0:
                return False
            velocity = (event.getX() - x) * 1000.0 / elapsed, (event.getY() - y) * 1000.0 / elapsed
            return max(map(abs, velocity)) > self._minimum_velocity and bool(_call(self._listener, 'onFling', down, event, *velocity))
        handled = bool(_call(self._listener, 'onSingleTapUp', event))
        if self._double_tap is not None:
            self._previous_tap = MotionEvent.obtain(event)

            def confirm():
                self._confirmation = None
                _call(self._double_tap, 'onSingleTapConfirmed', down)
            self._confirmation = confirm
            self._handler.postDelayed(confirm, ViewConfiguration.getDoubleTapTimeout())
        return handled

    def onTouchEvent(self, event):
        action = event.getAction() & 255
        if action == MotionEvent.ACTION_DOWN:
            return self._begin(event)
        if action == MotionEvent.ACTION_MOVE:
            return self._move(event)
        if action == MotionEvent.ACTION_UP:
            return self._finish(event)
        if action in (MotionEvent.ACTION_CANCEL, MotionEvent.ACTION_POINTER_DOWN):
            self._cancel('_long_press')
            self._cancel('_confirmation')
            self._down = None
        return False
