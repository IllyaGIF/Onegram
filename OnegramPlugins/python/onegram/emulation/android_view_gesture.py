import math
import weakref

from onegram import jcollections
from onegram.emulation.android_view_config import ViewConfiguration
from onegram.emulation.android_view_input import MotionEvent, VelocityTracker, abstract, call, java_int
from onegram.emulation.java_lang_core import float32
from onegram.jvm import JavaObject, java_class, java_interface


def _exc(name, message=None):
    return jcollections._exc(name, message)


@java_interface('android.view.GestureDetector$OnGestureListener')
class OnGestureListener(JavaObject):
    def onDown(self, event):
        raise abstract('boolean android.view.GestureDetector$OnGestureListener.onDown(android.view.MotionEvent)')

    def onShowPress(self, event):
        raise abstract('void android.view.GestureDetector$OnGestureListener.onShowPress(android.view.MotionEvent)')

    def onSingleTapUp(self, event):
        raise abstract('boolean android.view.GestureDetector$OnGestureListener.onSingleTapUp(android.view.MotionEvent)')

    def onScroll(self, first, second, distance_x, distance_y):
        raise abstract('boolean android.view.GestureDetector$OnGestureListener.onScroll(android.view.MotionEvent, '
                       'android.view.MotionEvent, float, float)')

    def onLongPress(self, event):
        raise abstract('void android.view.GestureDetector$OnGestureListener.onLongPress(android.view.MotionEvent)')

    def onFling(self, first, second, velocity_x, velocity_y):
        raise abstract('boolean android.view.GestureDetector$OnGestureListener.onFling(android.view.MotionEvent, '
                       'android.view.MotionEvent, float, float)')


@java_interface('android.view.GestureDetector$OnDoubleTapListener')
class OnDoubleTapListener(JavaObject):
    def onSingleTapConfirmed(self, event):
        raise abstract('boolean android.view.GestureDetector$OnDoubleTapListener.onSingleTapConfirmed(android.view.MotionEvent)')

    def onDoubleTap(self, event):
        raise abstract('boolean android.view.GestureDetector$OnDoubleTapListener.onDoubleTap(android.view.MotionEvent)')

    def onDoubleTapEvent(self, event):
        raise abstract('boolean android.view.GestureDetector$OnDoubleTapListener.onDoubleTapEvent(android.view.MotionEvent)')


@java_interface('android.view.GestureDetector$OnContextClickListener')
class OnContextClickListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onContextClick(self, event):
        raise abstract('boolean android.view.GestureDetector$OnContextClickListener.onContextClick(android.view.MotionEvent)')


@java_class('android.view.GestureDetector$SimpleOnGestureListener')
class SimpleOnGestureListener(OnGestureListener, OnDoubleTapListener, OnContextClickListener):
    def onSingleTapUp(self, event):
        return False

    def onLongPress(self, event):
        pass

    def onScroll(self, first, second, distance_x, distance_y):
        return False

    def onFling(self, first, second, velocity_x, velocity_y):
        return False

    def onShowPress(self, event):
        pass

    def onDown(self, event):
        return False

    def onDoubleTap(self, event):
        return False

    def onDoubleTapEvent(self, event):
        return False

    def onSingleTapConfirmed(self, event):
        return False

    def onContextClick(self, event):
        return False


def _gesture_handler_class():
    from onegram.emulation.android_os import Handler

    class GestureHandler(Handler):
        def __init__(self, owner, handler):
            if handler is not None:
                Handler.__init__(self, handler.getLooper())
            else:
                Handler.__init__(self)
            self._owner = weakref.ref(owner)

        def handleMessage(self, message):
            owner = self._owner()
            if owner is None:
                return
            if message.what == GestureDetector.SHOW_PRESS:
                owner.mListener.onShowPress(owner.mCurrentDownEvent)
            elif message.what == GestureDetector.LONG_PRESS:
                owner._dispatch_long_press()
            elif message.what == GestureDetector.TAP:
                if owner.mDoubleTapListener is not None:
                    if not owner.mStillDown:
                        owner.mDoubleTapListener.onSingleTapConfirmed(owner.mCurrentDownEvent)
                    else:
                        owner.mDeferConfirmSingleTap = True
            else:
                raise _exc('java.lang.RuntimeException', 'Unknown message ' + message.toString())
    return GestureHandler


_handler_class = []


@java_class('android.view.GestureDetector')
class GestureDetector(JavaObject):
    OnGestureListener = OnGestureListener
    OnDoubleTapListener = OnDoubleTapListener
    OnContextClickListener = OnContextClickListener
    SimpleOnGestureListener = SimpleOnGestureListener
    SHOW_PRESS = 1
    LONG_PRESS = 2
    TAP = 3

    def __init__(self, *arguments):
        from onegram.emulation.android_os import Handler
        context = None
        listener = None
        handler = None
        for argument in arguments:
            if isinstance(argument, Handler):
                handler = argument
            elif listener is None and argument is not None and not _is_context(argument):
                listener = argument
            elif argument is not None and _is_context(argument):
                context = argument
        if not _handler_class:
            _handler_class.append(_gesture_handler_class())
        self.mHandler = _handler_class[0](self, handler)
        self.mListener = listener
        self.mDoubleTapListener = None
        self.mContextClickListener = None
        if isinstance(listener, OnDoubleTapListener):
            self.setOnDoubleTapListener(listener)
        if isinstance(listener, OnContextClickListener):
            self.setContextClickListener(listener)
        self.mStillDown = False
        self.mDeferConfirmSingleTap = False
        self.mInLongPress = False
        self.mInContextClick = False
        self.mAlwaysInTapRegion = False
        self.mAlwaysInBiggerTapRegion = False
        self.mIgnoreNextUpEvent = False
        self.mCurrentDownEvent = None
        self.mCurrentMotionEvent = None
        self.mPreviousUpEvent = None
        self.mIsDoubleTapping = False
        self.mLastFocusX = 0.0
        self.mLastFocusY = 0.0
        self.mDownFocusX = 0.0
        self.mDownFocusY = 0.0
        self.mVelocityTracker = None
        self._init(context)

    def _init(self, context):
        if self.mListener is None:
            raise _exc('java.lang.NullPointerException', 'OnGestureListener must not be null')
        self.mIsLongpressEnabled = True
        if context is None:
            touch_slop = ViewConfiguration.getTouchSlop()
            double_tap_touch_slop = touch_slop
            double_tap_slop = ViewConfiguration.getDoubleTapSlop()
            self.mMinimumFlingVelocity = ViewConfiguration.getMinimumFlingVelocity()
            self.mMaximumFlingVelocity = ViewConfiguration.getMaximumFlingVelocity()
            self.mAmbiguousGestureMultiplier = ViewConfiguration.getAmbiguousGestureMultiplier()
        else:
            configuration = ViewConfiguration.get(context)
            touch_slop = configuration.getScaledTouchSlop()
            double_tap_touch_slop = configuration.getScaledDoubleTapTouchSlop()
            double_tap_slop = configuration.getScaledDoubleTapSlop()
            self.mMinimumFlingVelocity = configuration.getScaledMinimumFlingVelocity()
            self.mMaximumFlingVelocity = configuration.getScaledMaximumFlingVelocity()
            self.mAmbiguousGestureMultiplier = configuration.getScaledAmbiguousGestureMultiplier()
        self.mTouchSlopSquare = touch_slop * touch_slop
        self.mDoubleTapTouchSlopSquare = double_tap_touch_slop * double_tap_touch_slop
        self.mDoubleTapSlopSquare = double_tap_slop * double_tap_slop

    def setOnDoubleTapListener(self, listener):
        self.mDoubleTapListener = listener

    def setContextClickListener(self, listener):
        self.mContextClickListener = listener

    def setIsLongpressEnabled(self, enabled):
        self.mIsLongpressEnabled = bool(enabled)

    def isLongpressEnabled(self):
        return self.mIsLongpressEnabled

    def onTouchEvent(self, event):
        action = event.getAction()
        if self.mCurrentMotionEvent is not None:
            self.mCurrentMotionEvent.recycle()
        self.mCurrentMotionEvent = MotionEvent.obtain(event)
        if self.mVelocityTracker is None:
            self.mVelocityTracker = VelocityTracker.obtain()
        self.mVelocityTracker.addMovement(event)
        pointer_up = (action & MotionEvent.ACTION_MASK) == MotionEvent.ACTION_POINTER_UP
        skip_index = event.getActionIndex() if pointer_up else -1
        generated = (event.getFlags() & MotionEvent.FLAG_IS_GENERATED_GESTURE) != 0
        sum_x = 0.0
        sum_y = 0.0
        count = event.getPointerCount()
        for index in range(count):
            if skip_index == index:
                continue
            sum_x = float32(sum_x + event.getX(index))
            sum_y = float32(sum_y + event.getY(index))
        div = count - 1 if pointer_up else count
        focus_x = float32(sum_x / div)
        focus_y = float32(sum_y / div)
        handled = False
        masked = action & MotionEvent.ACTION_MASK
        if masked == MotionEvent.ACTION_POINTER_DOWN:
            self.mDownFocusX = self.mLastFocusX = focus_x
            self.mDownFocusY = self.mLastFocusY = focus_y
            self._cancel_taps()
        elif masked == MotionEvent.ACTION_POINTER_UP:
            self.mDownFocusX = self.mLastFocusX = focus_x
            self.mDownFocusY = self.mLastFocusY = focus_y
            self.mVelocityTracker.computeCurrentVelocity(1000, self.mMaximumFlingVelocity)
            up_index = event.getActionIndex()
            first_id = event.getPointerId(up_index)
            x1 = self.mVelocityTracker.getXVelocity(first_id)
            y1 = self.mVelocityTracker.getYVelocity(first_id)
            for index in range(count):
                if index == up_index:
                    continue
                second_id = event.getPointerId(index)
                x = x1 * self.mVelocityTracker.getXVelocity(second_id)
                y = y1 * self.mVelocityTracker.getYVelocity(second_id)
                if x + y < 0:
                    self.mVelocityTracker.clear()
                    break
        elif masked == MotionEvent.ACTION_DOWN:
            if self.mDoubleTapListener is not None:
                had_tap = self.mHandler.hasMessages(GestureDetector.TAP)
                if had_tap:
                    self.mHandler.removeMessages(GestureDetector.TAP)
                if (self.mCurrentDownEvent is not None and self.mPreviousUpEvent is not None and had_tap
                        and self._is_considered_double_tap(self.mCurrentDownEvent, self.mPreviousUpEvent, event)):
                    self.mIsDoubleTapping = True
                    handled |= bool(self.mDoubleTapListener.onDoubleTap(self.mCurrentDownEvent))
                    handled |= bool(self.mDoubleTapListener.onDoubleTapEvent(event))
                else:
                    self.mHandler.sendEmptyMessageDelayed(GestureDetector.TAP, ViewConfiguration.getDoubleTapTimeout())
            self.mDownFocusX = self.mLastFocusX = focus_x
            self.mDownFocusY = self.mLastFocusY = focus_y
            if self.mCurrentDownEvent is not None:
                self.mCurrentDownEvent.recycle()
            self.mCurrentDownEvent = MotionEvent.obtain(event)
            self.mAlwaysInTapRegion = True
            self.mAlwaysInBiggerTapRegion = True
            self.mStillDown = True
            self.mInLongPress = False
            self.mDeferConfirmSingleTap = False
            if self.mIsLongpressEnabled:
                self.mHandler.removeMessages(GestureDetector.LONG_PRESS)
                self.mHandler.sendMessageAtTime(self.mHandler.obtainMessage(GestureDetector.LONG_PRESS, 1, 0),
                                                self.mCurrentDownEvent.getDownTime() + ViewConfiguration.getLongPressTimeout())
            self.mHandler.sendEmptyMessageAtTime(GestureDetector.SHOW_PRESS,
                                                 self.mCurrentDownEvent.getDownTime() + ViewConfiguration.getTapTimeout())
            handled |= bool(self.mListener.onDown(event))
        elif masked == MotionEvent.ACTION_MOVE:
            if not (self.mInLongPress or self.mInContextClick):
                handled = self._on_move(event, focus_x, focus_y, generated, handled)
        elif masked == MotionEvent.ACTION_UP:
            self.mStillDown = False
            current_up = MotionEvent.obtain(event)
            if self.mIsDoubleTapping:
                handled |= bool(self.mDoubleTapListener.onDoubleTapEvent(event))
            elif self.mInLongPress:
                self.mHandler.removeMessages(GestureDetector.TAP)
                self.mInLongPress = False
            elif self.mAlwaysInTapRegion and not self.mIgnoreNextUpEvent:
                handled = bool(self.mListener.onSingleTapUp(event))
                if self.mDeferConfirmSingleTap and self.mDoubleTapListener is not None:
                    self.mDoubleTapListener.onSingleTapConfirmed(event)
            elif not self.mIgnoreNextUpEvent:
                tracker = self.mVelocityTracker
                pointer_id = event.getPointerId(0)
                tracker.computeCurrentVelocity(1000, self.mMaximumFlingVelocity)
                velocity_y = tracker.getYVelocity(pointer_id)
                velocity_x = tracker.getXVelocity(pointer_id)
                if abs(velocity_y) > self.mMinimumFlingVelocity or abs(velocity_x) > self.mMinimumFlingVelocity:
                    handled = bool(self.mListener.onFling(self.mCurrentDownEvent, event, velocity_x, velocity_y))
            if self.mPreviousUpEvent is not None:
                self.mPreviousUpEvent.recycle()
            self.mPreviousUpEvent = current_up
            if self.mVelocityTracker is not None:
                self.mVelocityTracker.recycle()
                self.mVelocityTracker = None
            self.mIsDoubleTapping = False
            self.mDeferConfirmSingleTap = False
            self.mIgnoreNextUpEvent = False
            self.mHandler.removeMessages(GestureDetector.SHOW_PRESS)
            self.mHandler.removeMessages(GestureDetector.LONG_PRESS)
        elif masked == MotionEvent.ACTION_CANCEL:
            self._cancel()
        return handled

    def _on_move(self, event, focus_x, focus_y, generated, handled):
        classification = event.getClassification()
        pending_long_press = self.mHandler.hasMessages(GestureDetector.LONG_PRESS)
        scroll_x = float32(self.mLastFocusX - focus_x)
        scroll_y = float32(self.mLastFocusY - focus_y)
        if self.mIsDoubleTapping:
            handled |= bool(self.mDoubleTapListener.onDoubleTapEvent(event))
        elif self.mAlwaysInTapRegion:
            delta_x = java_int(focus_x - self.mDownFocusX)
            delta_y = java_int(focus_y - self.mDownFocusY)
            distance = delta_x * delta_x + delta_y * delta_y
            slop_square = 0 if generated else self.mTouchSlopSquare
            ambiguous = classification == MotionEvent.CLASSIFICATION_AMBIGUOUS_GESTURE
            if pending_long_press and ambiguous:
                if distance > slop_square:
                    self.mHandler.removeMessages(GestureDetector.LONG_PRESS)
                    timeout = ViewConfiguration.getLongPressTimeout()
                    self.mHandler.sendMessageAtTime(self.mHandler.obtainMessage(GestureDetector.LONG_PRESS, 1, 0),
                                                    event.getDownTime() + int(timeout * self.mAmbiguousGestureMultiplier))
                slop_square = java_int(slop_square * self.mAmbiguousGestureMultiplier * self.mAmbiguousGestureMultiplier)
            if distance > slop_square:
                handled = bool(self.mListener.onScroll(self.mCurrentDownEvent, event, scroll_x, scroll_y))
                self.mLastFocusX = focus_x
                self.mLastFocusY = focus_y
                self.mAlwaysInTapRegion = False
                self.mHandler.removeMessages(GestureDetector.TAP)
                self.mHandler.removeMessages(GestureDetector.SHOW_PRESS)
                self.mHandler.removeMessages(GestureDetector.LONG_PRESS)
            double_tap_slop_square = 0 if generated else self.mDoubleTapTouchSlopSquare
            if distance > double_tap_slop_square:
                self.mAlwaysInBiggerTapRegion = False
        elif abs(scroll_x) >= 1 or abs(scroll_y) >= 1:
            handled = bool(self.mListener.onScroll(self.mCurrentDownEvent, event, scroll_x, scroll_y))
            self.mLastFocusX = focus_x
            self.mLastFocusY = focus_y
        if classification == MotionEvent.CLASSIFICATION_DEEP_PRESS and pending_long_press:
            self.mHandler.removeMessages(GestureDetector.LONG_PRESS)
            self.mHandler.sendMessage(self.mHandler.obtainMessage(GestureDetector.LONG_PRESS, 2, 0))
        return handled

    def onGenericMotionEvent(self, event):
        button = event.getActionButton()
        masked = event.getActionMasked()
        context_button = button in (MotionEvent.BUTTON_STYLUS_PRIMARY, MotionEvent.BUTTON_SECONDARY)
        if masked == MotionEvent.ACTION_BUTTON_PRESS:
            if self.mContextClickListener is not None and not self.mInContextClick and not self.mInLongPress and context_button:
                if call(self.mContextClickListener, 'onContextClick', event):
                    self.mInContextClick = True
                    self.mHandler.removeMessages(GestureDetector.LONG_PRESS)
                    self.mHandler.removeMessages(GestureDetector.TAP)
                    return True
        elif masked == MotionEvent.ACTION_BUTTON_RELEASE:
            if self.mInContextClick and context_button:
                self.mInContextClick = False
                self.mIgnoreNextUpEvent = True
        return False

    def _cancel(self):
        self.mHandler.removeMessages(GestureDetector.SHOW_PRESS)
        self.mHandler.removeMessages(GestureDetector.LONG_PRESS)
        self.mHandler.removeMessages(GestureDetector.TAP)
        self.mVelocityTracker.recycle()
        self.mVelocityTracker = None
        self.mIsDoubleTapping = False
        self.mStillDown = False
        self.mAlwaysInTapRegion = False
        self.mAlwaysInBiggerTapRegion = False
        self.mDeferConfirmSingleTap = False
        self.mInLongPress = False
        self.mInContextClick = False
        self.mIgnoreNextUpEvent = False

    def _cancel_taps(self):
        self.mHandler.removeMessages(GestureDetector.SHOW_PRESS)
        self.mHandler.removeMessages(GestureDetector.LONG_PRESS)
        self.mHandler.removeMessages(GestureDetector.TAP)
        self.mIsDoubleTapping = False
        self.mAlwaysInTapRegion = False
        self.mAlwaysInBiggerTapRegion = False
        self.mDeferConfirmSingleTap = False
        self.mInLongPress = False
        self.mInContextClick = False
        self.mIgnoreNextUpEvent = False

    def _is_considered_double_tap(self, first_down, first_up, second_down):
        if not self.mAlwaysInBiggerTapRegion:
            return False
        delta_time = second_down.getEventTime() - first_up.getEventTime()
        if delta_time > ViewConfiguration.getDoubleTapTimeout() or delta_time < ViewConfiguration.getDoubleTapMinTime():
            return False
        delta_x = java_int(first_down.getX()) - java_int(second_down.getX())
        delta_y = java_int(first_down.getY()) - java_int(second_down.getY())
        generated = (first_down.getFlags() & MotionEvent.FLAG_IS_GENERATED_GESTURE) != 0
        slop_square = 0 if generated else self.mDoubleTapSlopSquare
        return delta_x * delta_x + delta_y * delta_y < slop_square

    def _dispatch_long_press(self):
        self.mHandler.removeMessages(GestureDetector.TAP)
        self.mDeferConfirmSingleTap = False
        self.mInLongPress = True
        self.mListener.onLongPress(self.mCurrentDownEvent)


def _is_context(value):
    from onegram.emulation.android_content import Context
    return isinstance(value, Context)


@java_interface('android.view.ScaleGestureDetector$OnScaleGestureListener')
class OnScaleGestureListener(JavaObject):
    def onScale(self, detector):
        raise abstract('boolean android.view.ScaleGestureDetector$OnScaleGestureListener.onScale(android.view.ScaleGestureDetector)')

    def onScaleBegin(self, detector):
        raise abstract('boolean android.view.ScaleGestureDetector$OnScaleGestureListener.onScaleBegin('
                       'android.view.ScaleGestureDetector)')

    def onScaleEnd(self, detector):
        raise abstract('void android.view.ScaleGestureDetector$OnScaleGestureListener.onScaleEnd(android.view.ScaleGestureDetector)')


@java_class('android.view.ScaleGestureDetector$SimpleOnScaleGestureListener')
class SimpleOnScaleGestureListener(OnScaleGestureListener):
    def onScale(self, detector):
        return False

    def onScaleBegin(self, detector):
        return True

    def onScaleEnd(self, detector):
        pass


class _QuickScaleListener(SimpleOnGestureListener):
    def __init__(self, owner):
        self._owner = weakref.ref(owner)

    def onDoubleTap(self, event):
        owner = self._owner()
        owner.mAnchoredScaleStartX = event.getX()
        owner.mAnchoredScaleStartY = event.getY()
        owner.mAnchoredScaleMode = ScaleGestureDetector.ANCHORED_SCALE_MODE_DOUBLE_TAP
        return True


@java_class('android.view.ScaleGestureDetector')
class ScaleGestureDetector(JavaObject):
    OnScaleGestureListener = OnScaleGestureListener
    SimpleOnScaleGestureListener = SimpleOnScaleGestureListener
    TOUCH_STABILIZE_TIME = 128
    SCALE_FACTOR = 0.5
    ANCHORED_SCALE_MODE_NONE = 0
    ANCHORED_SCALE_MODE_DOUBLE_TAP = 1
    ANCHORED_SCALE_MODE_STYLUS = 2

    def __init__(self, context, listener, handler=None):
        self.mContext = context
        self.mListener = listener
        configuration = ViewConfiguration.get(context)
        self.mSpanSlop = configuration.getScaledTouchSlop() * 2
        self.mMinSpan = configuration.getScaledMinimumScalingSpan()
        self.mHandler = handler
        self.mFocusX = 0.0
        self.mFocusY = 0.0
        self.mQuickScaleEnabled = False
        self.mStylusScaleEnabled = False
        self.mCurrSpan = 0.0
        self.mPrevSpan = 0.0
        self.mInitialSpan = 0.0
        self.mCurrSpanX = 0.0
        self.mCurrSpanY = 0.0
        self.mPrevSpanX = 0.0
        self.mPrevSpanY = 0.0
        self.mCurrTime = 0
        self.mPrevTime = 0
        self.mInProgress = False
        self.mAnchoredScaleStartX = 0.0
        self.mAnchoredScaleStartY = 0.0
        self.mAnchoredScaleMode = ScaleGestureDetector.ANCHORED_SCALE_MODE_NONE
        self.mGestureDetector = None
        self.mEventBeforeOrAboveStartingGestureEvent = False
        self.setQuickScaleEnabled(True)
        self.setStylusScaleEnabled(True)

    def onTouchEvent(self, event):
        self.mCurrTime = event.getEventTime()
        action = event.getActionMasked()
        if self.mQuickScaleEnabled:
            self.mGestureDetector.onTouchEvent(event)
        count = event.getPointerCount()
        stylus_button_down = (event.getButtonState() & MotionEvent.BUTTON_STYLUS_PRIMARY) != 0
        anchored_cancelled = self.mAnchoredScaleMode == ScaleGestureDetector.ANCHORED_SCALE_MODE_STYLUS and not stylus_button_down
        stream_complete = action in (MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL) or anchored_cancelled
        if action == MotionEvent.ACTION_DOWN or stream_complete:
            if self.mInProgress:
                self.mListener.onScaleEnd(self)
                self.mInProgress = False
                self.mInitialSpan = 0.0
                self.mAnchoredScaleMode = ScaleGestureDetector.ANCHORED_SCALE_MODE_NONE
            elif self._in_anchored_scale_mode() and stream_complete:
                self.mInProgress = False
                self.mInitialSpan = 0.0
                self.mAnchoredScaleMode = ScaleGestureDetector.ANCHORED_SCALE_MODE_NONE
            if stream_complete:
                return True
        if not self.mInProgress and self.mStylusScaleEnabled and not self._in_anchored_scale_mode() and not stream_complete \
                and stylus_button_down:
            self.mAnchoredScaleStartX = event.getX()
            self.mAnchoredScaleStartY = event.getY()
            self.mAnchoredScaleMode = ScaleGestureDetector.ANCHORED_SCALE_MODE_STYLUS
            self.mInitialSpan = 0.0
        config_changed = action in (MotionEvent.ACTION_DOWN, MotionEvent.ACTION_POINTER_UP, MotionEvent.ACTION_POINTER_DOWN) \
            or anchored_cancelled
        pointer_up = action == MotionEvent.ACTION_POINTER_UP
        skip_index = event.getActionIndex() if pointer_up else -1
        div = count - 1 if pointer_up else count
        if self._in_anchored_scale_mode():
            focus_x = self.mAnchoredScaleStartX
            focus_y = self.mAnchoredScaleStartY
            self.mEventBeforeOrAboveStartingGestureEvent = event.getY() < focus_y
        else:
            sum_x = 0.0
            sum_y = 0.0
            for index in range(count):
                if skip_index == index:
                    continue
                sum_x = float32(sum_x + event.getX(index))
                sum_y = float32(sum_y + event.getY(index))
            focus_x = float32(sum_x / div)
            focus_y = float32(sum_y / div)
        dev_sum_x = 0.0
        dev_sum_y = 0.0
        for index in range(count):
            if skip_index == index:
                continue
            dev_sum_x = float32(dev_sum_x + abs(event.getX(index) - focus_x))
            dev_sum_y = float32(dev_sum_y + abs(event.getY(index) - focus_y))
        span_x = float32(float32(dev_sum_x / div) * 2)
        span_y = float32(float32(dev_sum_y / div) * 2)
        span = span_y if self._in_anchored_scale_mode() else float32(math.hypot(span_x, span_y))
        was_in_progress = self.mInProgress
        self.mFocusX = focus_x
        self.mFocusY = focus_y
        if not self._in_anchored_scale_mode() and self.mInProgress and (span < self.mMinSpan or config_changed):
            self.mListener.onScaleEnd(self)
            self.mInProgress = False
            self.mInitialSpan = span
        if config_changed:
            self.mPrevSpanX = self.mCurrSpanX = span_x
            self.mPrevSpanY = self.mCurrSpanY = span_y
            self.mInitialSpan = self.mPrevSpan = self.mCurrSpan = span
        min_span = self.mSpanSlop if self._in_anchored_scale_mode() else self.mMinSpan
        if not self.mInProgress and span >= min_span and (was_in_progress or abs(span - self.mInitialSpan) > self.mSpanSlop):
            self.mPrevSpanX = self.mCurrSpanX = span_x
            self.mPrevSpanY = self.mCurrSpanY = span_y
            self.mPrevSpan = self.mCurrSpan = span
            self.mPrevTime = self.mCurrTime
            self.mInProgress = bool(self.mListener.onScaleBegin(self))
        if action == MotionEvent.ACTION_MOVE:
            self.mCurrSpanX = span_x
            self.mCurrSpanY = span_y
            self.mCurrSpan = span
            update_previous = True
            if self.mInProgress:
                update_previous = bool(self.mListener.onScale(self))
            if update_previous:
                self.mPrevSpanX = self.mCurrSpanX
                self.mPrevSpanY = self.mCurrSpanY
                self.mPrevSpan = self.mCurrSpan
                self.mPrevTime = self.mCurrTime
        return True

    def _in_anchored_scale_mode(self):
        return self.mAnchoredScaleMode != ScaleGestureDetector.ANCHORED_SCALE_MODE_NONE

    def setQuickScaleEnabled(self, scales):
        self.mQuickScaleEnabled = bool(scales)
        if self.mQuickScaleEnabled and self.mGestureDetector is None:
            self.mGestureDetector = GestureDetector(self.mContext, _QuickScaleListener(self), self.mHandler)

    def isQuickScaleEnabled(self):
        return self.mQuickScaleEnabled

    def setStylusScaleEnabled(self, scales):
        self.mStylusScaleEnabled = bool(scales)

    def isStylusScaleEnabled(self):
        return self.mStylusScaleEnabled

    def isInProgress(self):
        return self.mInProgress

    def getFocusX(self):
        return self.mFocusX

    def getFocusY(self):
        return self.mFocusY

    def getCurrentSpan(self):
        return self.mCurrSpan

    def getCurrentSpanX(self):
        return self.mCurrSpanX

    def getCurrentSpanY(self):
        return self.mCurrSpanY

    def getPreviousSpan(self):
        return self.mPrevSpan

    def getPreviousSpanX(self):
        return self.mPrevSpanX

    def getPreviousSpanY(self):
        return self.mPrevSpanY

    def getScaleFactor(self):
        if self._in_anchored_scale_mode():
            scale_up = ((self.mEventBeforeOrAboveStartingGestureEvent and self.mCurrSpan < self.mPrevSpan)
                        or (not self.mEventBeforeOrAboveStartingGestureEvent and self.mCurrSpan > self.mPrevSpan))
            span_diff = float32(abs(1 - self.mCurrSpan / self.mPrevSpan) * ScaleGestureDetector.SCALE_FACTOR) if self.mPrevSpan else 0.0
            if self.mPrevSpan <= self.mSpanSlop:
                return 1.0
            return float32(1 + span_diff) if scale_up else float32(1 - span_diff)
        return float32(self.mCurrSpan / self.mPrevSpan) if self.mPrevSpan > 0 else 1.0

    def getTimeDelta(self):
        return self.mCurrTime - self.mPrevTime

    def getEventTime(self):
        return self.mCurrTime
