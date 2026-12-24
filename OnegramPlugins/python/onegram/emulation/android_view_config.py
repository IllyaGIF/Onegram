import random
import threading

from onegram import jcollections
from onegram.jvm import JavaObject, java_class

_INT_MAX = 2147483647
_INT_MIN = -2147483648


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _i32(value):
    return jcollections._int32(int(value))


@java_class('android.view.View$MeasureSpec')
class MeasureSpec(JavaObject):
    MODE_SHIFT = 30
    MODE_MASK = _i32(0x3 << 30)
    UNSPECIFIED = 0 << 30
    EXACTLY = 1 << 30
    AT_MOST = _i32(2 << 30)

    @staticmethod
    def makeMeasureSpec(size, mode):
        return _i32((int(size) & ~MeasureSpec.MODE_MASK) | (int(mode) & MeasureSpec.MODE_MASK))

    @staticmethod
    def makeSafeMeasureSpec(size, mode):
        return MeasureSpec.makeMeasureSpec(size, mode)

    @staticmethod
    def getMode(spec):
        return _i32(int(spec) & MeasureSpec.MODE_MASK)

    @staticmethod
    def getSize(spec):
        return int(spec) & ~MeasureSpec.MODE_MASK & 0xffffffff

    @staticmethod
    def adjust(spec, delta):
        mode = MeasureSpec.getMode(spec)
        size = MeasureSpec.getSize(spec)
        if mode == MeasureSpec.UNSPECIFIED:
            return MeasureSpec.makeMeasureSpec(size, MeasureSpec.UNSPECIFIED)
        size += int(delta)
        if size < 0:
            size = 0
        return MeasureSpec.makeMeasureSpec(size, mode)

    @staticmethod
    def toString(spec):
        mode = MeasureSpec.getMode(spec)
        size = MeasureSpec.getSize(spec)
        if mode == MeasureSpec.UNSPECIFIED:
            label = 'UNSPECIFIED '
        elif mode == MeasureSpec.EXACTLY:
            label = 'EXACTLY '
        elif mode == MeasureSpec.AT_MOST:
            label = 'AT_MOST '
        else:
            label = '%d ' % mode
        return 'MeasureSpec: %s%d' % (label, size)


@java_class('android.view.Gravity')
class Gravity(JavaObject):
    NO_GRAVITY = 0x0000
    AXIS_SPECIFIED = 0x0001
    AXIS_PULL_BEFORE = 0x0002
    AXIS_PULL_AFTER = 0x0004
    AXIS_CLIP = 0x0008
    AXIS_X_SHIFT = 0
    AXIS_Y_SHIFT = 4
    TOP = (AXIS_PULL_BEFORE | AXIS_SPECIFIED) << AXIS_Y_SHIFT
    BOTTOM = (AXIS_PULL_AFTER | AXIS_SPECIFIED) << AXIS_Y_SHIFT
    LEFT = (AXIS_PULL_BEFORE | AXIS_SPECIFIED) << AXIS_X_SHIFT
    RIGHT = (AXIS_PULL_AFTER | AXIS_SPECIFIED) << AXIS_X_SHIFT
    CENTER_VERTICAL = AXIS_SPECIFIED << AXIS_Y_SHIFT
    FILL_VERTICAL = TOP | BOTTOM
    CENTER_HORIZONTAL = AXIS_SPECIFIED << AXIS_X_SHIFT
    FILL_HORIZONTAL = LEFT | RIGHT
    CENTER = CENTER_VERTICAL | CENTER_HORIZONTAL
    FILL = FILL_VERTICAL | FILL_HORIZONTAL
    CLIP_VERTICAL = AXIS_CLIP << AXIS_Y_SHIFT
    CLIP_HORIZONTAL = AXIS_CLIP << AXIS_X_SHIFT
    RELATIVE_LAYOUT_DIRECTION = 0x00800000
    HORIZONTAL_GRAVITY_MASK = (AXIS_SPECIFIED | AXIS_PULL_BEFORE | AXIS_PULL_AFTER) << AXIS_X_SHIFT
    VERTICAL_GRAVITY_MASK = (AXIS_SPECIFIED | AXIS_PULL_BEFORE | AXIS_PULL_AFTER) << AXIS_Y_SHIFT
    DISPLAY_CLIP_VERTICAL = 0x10000000
    DISPLAY_CLIP_HORIZONTAL = 0x01000000
    START = RELATIVE_LAYOUT_DIRECTION | LEFT
    END = RELATIVE_LAYOUT_DIRECTION | RIGHT
    RELATIVE_HORIZONTAL_GRAVITY_MASK = START | END

    @staticmethod
    def apply(gravity, width, height, container, *arguments):
        count = len(arguments)
        if count == 1:
            Gravity._apply(int(gravity), int(width), int(height), container, 0, 0, arguments[0])
        elif count == 2:
            Gravity._apply(Gravity.getAbsoluteGravity(gravity, arguments[1]), int(width), int(height), container, 0, 0, arguments[0])
        elif count == 3:
            Gravity._apply(int(gravity), int(width), int(height), container, int(arguments[0]), int(arguments[1]), arguments[2])
        else:
            Gravity._apply(Gravity.getAbsoluteGravity(gravity, arguments[3]), int(width), int(height), container, int(arguments[0]),
                           int(arguments[1]), arguments[2])

    @staticmethod
    def _apply(gravity, w, h, container, x_adjust, y_adjust, out):
        horizontal = gravity & ((Gravity.AXIS_PULL_BEFORE | Gravity.AXIS_PULL_AFTER) << Gravity.AXIS_X_SHIFT)
        clip_x = (gravity & (Gravity.AXIS_CLIP << Gravity.AXIS_X_SHIFT)) == (Gravity.AXIS_CLIP << Gravity.AXIS_X_SHIFT)
        if horizontal == 0:
            out.left = container.left + _idiv(container.right - container.left - w, 2) + x_adjust
            out.right = out.left + w
            if clip_x:
                if out.left < container.left:
                    out.left = container.left
                if out.right > container.right:
                    out.right = container.right
        elif horizontal == Gravity.AXIS_PULL_BEFORE << Gravity.AXIS_X_SHIFT:
            out.left = container.left + x_adjust
            out.right = out.left + w
            if clip_x and out.right > container.right:
                out.right = container.right
        elif horizontal == Gravity.AXIS_PULL_AFTER << Gravity.AXIS_X_SHIFT:
            out.right = container.right - x_adjust
            out.left = out.right - w
            if clip_x and out.left < container.left:
                out.left = container.left
        else:
            out.left = container.left + x_adjust
            out.right = container.right + x_adjust
        vertical = gravity & ((Gravity.AXIS_PULL_BEFORE | Gravity.AXIS_PULL_AFTER) << Gravity.AXIS_Y_SHIFT)
        clip_y = (gravity & (Gravity.AXIS_CLIP << Gravity.AXIS_Y_SHIFT)) == (Gravity.AXIS_CLIP << Gravity.AXIS_Y_SHIFT)
        if vertical == 0:
            out.top = container.top + _idiv(container.bottom - container.top - h, 2) + y_adjust
            out.bottom = out.top + h
            if clip_y:
                if out.top < container.top:
                    out.top = container.top
                if out.bottom > container.bottom:
                    out.bottom = container.bottom
        elif vertical == Gravity.AXIS_PULL_BEFORE << Gravity.AXIS_Y_SHIFT:
            out.top = container.top + y_adjust
            out.bottom = out.top + h
            if clip_y and out.bottom > container.bottom:
                out.bottom = container.bottom
        elif vertical == Gravity.AXIS_PULL_AFTER << Gravity.AXIS_Y_SHIFT:
            out.bottom = container.bottom - y_adjust
            out.top = out.bottom - h
            if clip_y and out.top < container.top:
                out.top = container.top
        else:
            out.top = container.top + y_adjust
            out.bottom = container.bottom + y_adjust

    @staticmethod
    def applyDisplay(gravity, display, inout, *layout_direction):
        gravity = Gravity.getAbsoluteGravity(gravity, layout_direction[0]) if layout_direction else int(gravity)
        if gravity & Gravity.DISPLAY_CLIP_VERTICAL:
            if inout.top < display.top:
                inout.top = display.top
            if inout.bottom > display.bottom:
                inout.bottom = display.bottom
        else:
            offset = 0
            if inout.top < display.top:
                offset = display.top - inout.top
            elif inout.bottom > display.bottom:
                offset = display.bottom - inout.bottom
            if offset != 0:
                if inout.height() > display.bottom - display.top:
                    inout.top = display.top
                    inout.bottom = display.bottom
                else:
                    inout.top += offset
                    inout.bottom += offset
        if gravity & Gravity.DISPLAY_CLIP_HORIZONTAL:
            if inout.left < display.left:
                inout.left = display.left
            if inout.right > display.right:
                inout.right = display.right
        else:
            offset = 0
            if inout.left < display.left:
                offset = display.left - inout.left
            elif inout.right > display.right:
                offset = display.right - inout.right
            if offset != 0:
                if inout.width() > display.right - display.left:
                    inout.left = display.left
                    inout.right = display.right
                else:
                    inout.left += offset
                    inout.right += offset

    @staticmethod
    def isVertical(gravity):
        return int(gravity) > 0 and (int(gravity) & Gravity.VERTICAL_GRAVITY_MASK) != 0

    @staticmethod
    def isHorizontal(gravity):
        return int(gravity) > 0 and (int(gravity) & Gravity.RELATIVE_HORIZONTAL_GRAVITY_MASK) != 0

    @staticmethod
    def getAbsoluteGravity(gravity, layout_direction):
        result = int(gravity)
        if (result & Gravity.RELATIVE_LAYOUT_DIRECTION) > 0:
            if (result & Gravity.START) == Gravity.START:
                result &= ~Gravity.START
                result |= Gravity.RIGHT if int(layout_direction) == 1 else Gravity.LEFT
            elif (result & Gravity.END) == Gravity.END:
                result &= ~Gravity.END
                result |= Gravity.LEFT if int(layout_direction) == 1 else Gravity.RIGHT
            result &= ~Gravity.RELATIVE_LAYOUT_DIRECTION
        return result

    @staticmethod
    def toString(gravity):
        gravity = int(gravity)
        result = []
        if (gravity & Gravity.FILL) == Gravity.FILL:
            result.append('FILL')
        else:
            if (gravity & Gravity.FILL_VERTICAL) == Gravity.FILL_VERTICAL:
                result.append('FILL_VERTICAL')
            else:
                if (gravity & Gravity.TOP) == Gravity.TOP:
                    result.append('TOP')
                if (gravity & Gravity.BOTTOM) == Gravity.BOTTOM:
                    result.append('BOTTOM')
            if (gravity & Gravity.FILL_HORIZONTAL) == Gravity.FILL_HORIZONTAL:
                result.append('FILL_HORIZONTAL')
            else:
                if (gravity & Gravity.START) == Gravity.START:
                    result.append('START')
                elif (gravity & Gravity.LEFT) == Gravity.LEFT:
                    result.append('LEFT')
                if (gravity & Gravity.END) == Gravity.END:
                    result.append('END')
                elif (gravity & Gravity.RIGHT) == Gravity.RIGHT:
                    result.append('RIGHT')
        if (gravity & Gravity.CENTER) == Gravity.CENTER:
            result.append('CENTER')
        else:
            if (gravity & Gravity.CENTER_VERTICAL) == Gravity.CENTER_VERTICAL:
                result.append('CENTER_VERTICAL')
            if (gravity & Gravity.CENTER_HORIZONTAL) == Gravity.CENTER_HORIZONTAL:
                result.append('CENTER_HORIZONTAL')
        if not result:
            result.append('NO GRAVITY')
        if (gravity & Gravity.DISPLAY_CLIP_VERTICAL) == Gravity.DISPLAY_CLIP_VERTICAL:
            result.append('DISPLAY_CLIP_VERTICAL')
        if (gravity & Gravity.DISPLAY_CLIP_HORIZONTAL) == Gravity.DISPLAY_CLIP_HORIZONTAL:
            result.append('DISPLAY_CLIP_HORIZONTAL')
        return ' '.join(result)


def _idiv(numerator, denominator):
    quotient = abs(numerator) // abs(denominator)
    return quotient if (numerator >= 0) == (denominator >= 0) else -quotient


def _dimension_pixel_size(value, scale):
    scaled = value * scale
    result = int(scaled + 0.5) if scaled >= 0 else -int(-scaled + 0.5)
    if result != 0:
        return result
    if value == 0:
        return 0
    return 1 if value > 0 else -1


@java_class('android.view.ViewConfiguration')
class ViewConfiguration(JavaObject):
    SCROLL_BAR_SIZE = 4
    SCROLL_BAR_FADE_DURATION = 250
    SCROLL_BAR_DEFAULT_DELAY = 300
    FADING_EDGE_LENGTH = 12
    PRESSED_STATE_DURATION = 64
    DEFAULT_LONG_PRESS_TIMEOUT = 400
    DEFAULT_MULTI_PRESS_TIMEOUT = 300
    KEY_REPEAT_DELAY = 50
    GLOBAL_ACTIONS_KEY_TIMEOUT = 500
    SCREENSHOT_CHORD_KEY_TIMEOUT = 0
    A11Y_SHORTCUT_KEY_TIMEOUT = 3000
    A11Y_SHORTCUT_KEY_TIMEOUT_AFTER_CONFIRMATION = 1000
    TAP_TIMEOUT = 100
    JUMP_TAP_TIMEOUT = 500
    DOUBLE_TAP_TIMEOUT = 300
    DOUBLE_TAP_MIN_TIME = 40
    HOVER_TAP_TIMEOUT = 150
    HOVER_TAP_SLOP = 20
    ZOOM_CONTROLS_TIMEOUT = 3000
    EDGE_SLOP = 12
    TOUCH_SLOP = 8
    HANDWRITING_SLOP = 4
    MIN_SCROLLBAR_TOUCH_TARGET = 48
    DOUBLE_TAP_TOUCH_SLOP = TOUCH_SLOP
    PAGING_TOUCH_SLOP = TOUCH_SLOP * 2
    DOUBLE_TAP_SLOP = 100
    WINDOW_TOUCH_SLOP = 16
    HANDWRITING_GESTURE_LINE_MARGIN = 16
    MINIMUM_FLING_VELOCITY = 50
    MAXIMUM_FLING_VELOCITY = 8000
    NO_FLING_MIN_VELOCITY = _INT_MAX
    NO_FLING_MAX_VELOCITY = _INT_MIN
    SEND_RECURRING_ACCESSIBILITY_EVENTS_INTERVAL_MILLIS = 100
    MAXIMUM_DRAWING_CACHE_SIZE = 480 * 800 * 4
    SCROLL_FRICTION = 0.015
    OVERSCROLL_DISTANCE = 0
    OVERFLING_DISTANCE = 6
    HORIZONTAL_SCROLL_FACTOR = 64.0
    VERTICAL_SCROLL_FACTOR = 64.0
    ACTION_MODE_HIDE_DURATION_DEFAULT = 2000
    LONG_PRESS_TOOLTIP_HIDE_TIMEOUT = 1500
    HOVER_TOOLTIP_SHOW_TIMEOUT = 500
    HOVER_TOOLTIP_HIDE_TIMEOUT = 15000
    HOVER_TOOLTIP_HIDE_SHORT_TIMEOUT = 3000
    AMBIGUOUS_GESTURE_MULTIPLIER = 2.0
    SMART_SELECTION_INITIALIZED_TIMEOUT_IN_MILLISECOND = 200
    SMART_SELECTION_INITIALIZING_TIMEOUT_IN_MILLISECOND = 500
    MIN_SCALING_SPAN_MM = 27.0
    _configurations = {}
    _configurations_lock = threading.Lock()
    _settings = {}

    def __init__(self, *context):
        if not context:
            self._init_defaults()
        else:
            self._init_context(context[0])

    def _init_defaults(self):
        self.mConstructedWithContext = False
        self.mEdgeSlop = ViewConfiguration.EDGE_SLOP
        self.mFadingEdgeLength = ViewConfiguration.FADING_EDGE_LENGTH
        self.mMinimumFlingVelocity = ViewConfiguration.MINIMUM_FLING_VELOCITY
        self.mMaximumFlingVelocity = ViewConfiguration.MAXIMUM_FLING_VELOCITY
        self.mMinimumRotaryEncoderFlingVelocity = ViewConfiguration.MINIMUM_FLING_VELOCITY
        self.mMaximumRotaryEncoderFlingVelocity = ViewConfiguration.MAXIMUM_FLING_VELOCITY
        self.mScrollbarSize = ViewConfiguration.SCROLL_BAR_SIZE
        self.mTouchSlop = ViewConfiguration.TOUCH_SLOP
        self.mHandwritingSlop = ViewConfiguration.HANDWRITING_SLOP
        self.mHoverSlop = ViewConfiguration.TOUCH_SLOP // 2
        self.mMinScrollbarTouchTarget = ViewConfiguration.MIN_SCROLLBAR_TOUCH_TARGET
        self.mDoubleTapTouchSlop = ViewConfiguration.DOUBLE_TAP_TOUCH_SLOP
        self.mPagingTouchSlop = ViewConfiguration.PAGING_TOUCH_SLOP
        self.mDoubleTapSlop = ViewConfiguration.DOUBLE_TAP_SLOP
        self.mWindowTouchSlop = ViewConfiguration.WINDOW_TOUCH_SLOP
        self.mHandwritingGestureLineMargin = ViewConfiguration.HANDWRITING_GESTURE_LINE_MARGIN
        self.mAmbiguousGestureMultiplier = ViewConfiguration.AMBIGUOUS_GESTURE_MULTIPLIER
        self.mMaximumDrawingCacheSize = ViewConfiguration.MAXIMUM_DRAWING_CACHE_SIZE
        self.mOverscrollDistance = ViewConfiguration.OVERSCROLL_DISTANCE
        self.mOverflingDistance = ViewConfiguration.OVERFLING_DISTANCE
        self.mFadingMarqueeEnabled = True
        self.mGlobalActionsKeyTimeout = ViewConfiguration.GLOBAL_ACTIONS_KEY_TIMEOUT
        self.mHorizontalScrollFactor = ViewConfiguration.HORIZONTAL_SCROLL_FACTOR
        self.mVerticalScrollFactor = ViewConfiguration.VERTICAL_SCROLL_FACTOR
        self.mShowMenuShortcutsWhenKeyboardPresent = False
        self.mScreenshotChordKeyTimeout = ViewConfiguration.SCREENSHOT_CHORD_KEY_TIMEOUT
        self.mMinScalingSpan = 0
        self.mSmartSelectionInitializedTimeout = ViewConfiguration.SMART_SELECTION_INITIALIZED_TIMEOUT_IN_MILLISECOND
        self.mSmartSelectionInitializingTimeout = ViewConfiguration.SMART_SELECTION_INITIALIZING_TIMEOUT_IN_MILLISECOND
        self.mPreferKeepClearForFocusEnabled = False
        self.sHasPermanentMenuKey = False

    def _init_context(self, context):
        self.mConstructedWithContext = True
        resources = context.getResources()
        metrics = resources.getDisplayMetrics()
        configuration = resources.getConfiguration()
        density = float(metrics.density)
        screen_size = int(configuration.screenLayout) & 0x0f
        size_and_density = density * 1.5 if screen_size != 0 and screen_size >= 4 else density
        self.mEdgeSlop = int(size_and_density * ViewConfiguration.EDGE_SLOP + 0.5)
        self.mFadingEdgeLength = int(size_and_density * ViewConfiguration.FADING_EDGE_LENGTH + 0.5)
        self.mScrollbarSize = _dimension_pixel_size(4, density)
        self.mDoubleTapSlop = int(size_and_density * ViewConfiguration.DOUBLE_TAP_SLOP + 0.5)
        self.mWindowTouchSlop = int(size_and_density * ViewConfiguration.WINDOW_TOUCH_SLOP + 0.5)
        self.mAmbiguousGestureMultiplier = max(1.0, 2.0)
        self.mMaximumDrawingCacheSize = 4 * int(metrics.widthPixels) * int(metrics.heightPixels)
        self.mOverscrollDistance = int(size_and_density * ViewConfiguration.OVERSCROLL_DISTANCE + 0.5)
        self.mOverflingDistance = int(size_and_density * ViewConfiguration.OVERFLING_DISTANCE + 0.5)
        self.sHasPermanentMenuKey = False
        self.mFadingMarqueeEnabled = False
        self.mTouchSlop = _dimension_pixel_size(8, density)
        self.mHandwritingSlop = _dimension_pixel_size(4, density)
        self.mHoverSlop = _dimension_pixel_size(4, density)
        self.mMinScrollbarTouchTarget = _dimension_pixel_size(48, density)
        self.mPagingTouchSlop = self.mTouchSlop * 2
        self.mDoubleTapTouchSlop = self.mTouchSlop
        self.mHandwritingGestureLineMargin = _dimension_pixel_size(16, density)
        self.mMinimumFlingVelocity = _dimension_pixel_size(50, density)
        self.mMaximumFlingVelocity = _dimension_pixel_size(8000, density)
        self.mMinimumRotaryEncoderFlingVelocity = ViewConfiguration.NO_FLING_MIN_VELOCITY
        self.mMaximumRotaryEncoderFlingVelocity = ViewConfiguration.NO_FLING_MAX_VELOCITY
        self.mGlobalActionsKeyTimeout = 500
        self.mHorizontalScrollFactor = float(_dimension_pixel_size(64, density))
        self.mVerticalScrollFactor = float(_dimension_pixel_size(64, density))
        self.mShowMenuShortcutsWhenKeyboardPresent = False
        self.mMinScalingSpan = _dimension_pixel_size(ViewConfiguration.MIN_SCALING_SPAN_MM, float(metrics.xdpi) / 25.4)
        self.mScreenshotChordKeyTimeout = 0
        self.mSmartSelectionInitializedTimeout = 200
        self.mSmartSelectionInitializingTimeout = 500
        self.mPreferKeepClearForFocusEnabled = False

    @staticmethod
    def get(context):
        if context is None:
            raise _exc('java.lang.NullPointerException', "Attempt to invoke virtual method 'android.content.res.Resources "
                       "android.content.Context.getResources()' on a null object reference")
        metrics = context.getResources().getDisplayMetrics()
        key = int(100.0 * float(metrics.density))
        with ViewConfiguration._configurations_lock:
            configuration = ViewConfiguration._configurations.get(key)
            if configuration is None:
                configuration = ViewConfiguration(context)
                ViewConfiguration._configurations[key] = configuration
            return configuration

    @staticmethod
    def set_core_setting(name, value):
        ViewConfiguration._settings[name] = int(value)

    @staticmethod
    def getScrollBarSize():
        return ViewConfiguration.SCROLL_BAR_SIZE

    def getScaledScrollBarSize(self):
        return self.mScrollbarSize

    def getScaledMinScrollbarTouchTarget(self):
        return self.mMinScrollbarTouchTarget

    @staticmethod
    def getScrollBarFadeDuration():
        return ViewConfiguration.SCROLL_BAR_FADE_DURATION

    @staticmethod
    def getScrollDefaultDelay():
        return ViewConfiguration.SCROLL_BAR_DEFAULT_DELAY

    @staticmethod
    def getFadingEdgeLength():
        return ViewConfiguration.FADING_EDGE_LENGTH

    def getScaledFadingEdgeLength(self):
        return self.mFadingEdgeLength

    @staticmethod
    def getPressedStateDuration():
        return ViewConfiguration.PRESSED_STATE_DURATION

    @staticmethod
    def getLongPressTimeout():
        return ViewConfiguration._settings.get('long_press_timeout', ViewConfiguration.DEFAULT_LONG_PRESS_TIMEOUT)

    @staticmethod
    def getMultiPressTimeout():
        return ViewConfiguration._settings.get('multi_press_timeout', ViewConfiguration.DEFAULT_MULTI_PRESS_TIMEOUT)

    @staticmethod
    def getKeyRepeatTimeout():
        return ViewConfiguration.getLongPressTimeout()

    @staticmethod
    def getKeyRepeatDelay():
        return ViewConfiguration.KEY_REPEAT_DELAY

    @staticmethod
    def getTapTimeout():
        return ViewConfiguration.TAP_TIMEOUT

    @staticmethod
    def getJumpTapTimeout():
        return ViewConfiguration.JUMP_TAP_TIMEOUT

    @staticmethod
    def getDoubleTapTimeout():
        return ViewConfiguration.DOUBLE_TAP_TIMEOUT

    @staticmethod
    def getDoubleTapMinTime():
        return ViewConfiguration.DOUBLE_TAP_MIN_TIME

    @staticmethod
    def getHoverTapTimeout():
        return ViewConfiguration.HOVER_TAP_TIMEOUT

    @staticmethod
    def getHoverTapSlop():
        return ViewConfiguration.HOVER_TAP_SLOP

    @staticmethod
    def getEdgeSlop():
        return ViewConfiguration.EDGE_SLOP

    def getScaledEdgeSlop(self):
        return self.mEdgeSlop

    @staticmethod
    def getTouchSlop():
        return ViewConfiguration.TOUCH_SLOP

    def getScaledTouchSlop(self):
        return self.mTouchSlop

    def getScaledHandwritingSlop(self):
        return self.mHandwritingSlop

    def getScaledHoverSlop(self):
        return self.mHoverSlop

    def getScaledDoubleTapTouchSlop(self):
        return self.mDoubleTapTouchSlop

    def getScaledPagingTouchSlop(self):
        return self.mPagingTouchSlop

    @staticmethod
    def getDoubleTapSlop():
        return ViewConfiguration.DOUBLE_TAP_SLOP

    def getScaledDoubleTapSlop(self):
        return self.mDoubleTapSlop

    def getScaledHandwritingGestureLineMargin(self):
        return self.mHandwritingGestureLineMargin

    @staticmethod
    def getSendRecurringAccessibilityEventsInterval():
        return ViewConfiguration.SEND_RECURRING_ACCESSIBILITY_EVENTS_INTERVAL_MILLIS

    @staticmethod
    def getWindowTouchSlop():
        return ViewConfiguration.WINDOW_TOUCH_SLOP

    def getScaledWindowTouchSlop(self):
        return self.mWindowTouchSlop

    @staticmethod
    def getMinimumFlingVelocity():
        return ViewConfiguration.MINIMUM_FLING_VELOCITY

    def _fling_velocity(self, arguments, regular, rotary, invalid):
        if not arguments:
            return regular
        device_id, axis, source = (int(value) for value in arguments)
        from onegram.emulation.android_view_input import InputDevice
        device = InputDevice.getDevice(device_id)
        if device is None or device.getMotionRange(axis, source) is None:
            return invalid
        if source == InputDevice.SOURCE_ROTARY_ENCODER:
            return rotary
        return regular

    def getScaledMinimumFlingVelocity(self, *arguments):
        return self._fling_velocity(arguments, self.mMinimumFlingVelocity, self.mMinimumRotaryEncoderFlingVelocity,
                                    ViewConfiguration.NO_FLING_MIN_VELOCITY)

    @staticmethod
    def getMaximumFlingVelocity():
        return ViewConfiguration.MAXIMUM_FLING_VELOCITY

    def getScaledMaximumFlingVelocity(self, *arguments):
        return self._fling_velocity(arguments, self.mMaximumFlingVelocity, self.mMaximumRotaryEncoderFlingVelocity,
                                    ViewConfiguration.NO_FLING_MAX_VELOCITY)

    def getScaledScrollFactor(self):
        return int(self.mVerticalScrollFactor)

    def getScaledHorizontalScrollFactor(self):
        return self.mHorizontalScrollFactor

    def getScaledVerticalScrollFactor(self):
        return self.mVerticalScrollFactor

    @staticmethod
    def getMaximumDrawingCacheSize():
        return ViewConfiguration.MAXIMUM_DRAWING_CACHE_SIZE

    def getScaledMaximumDrawingCacheSize(self):
        return self.mMaximumDrawingCacheSize

    def getScaledOverscrollDistance(self):
        return self.mOverscrollDistance

    def getScaledOverflingDistance(self):
        return self.mOverflingDistance

    @staticmethod
    def getZoomControlsTimeout():
        return ViewConfiguration.ZOOM_CONTROLS_TIMEOUT

    @staticmethod
    def getGlobalActionKeyTimeout():
        return ViewConfiguration.GLOBAL_ACTIONS_KEY_TIMEOUT

    def getDeviceGlobalActionKeyTimeout(self):
        return self.mGlobalActionsKeyTimeout

    def getScreenshotChordKeyTimeout(self):
        return self.mScreenshotChordKeyTimeout

    def getAccessibilityShortcutKeyTimeout(self):
        return ViewConfiguration.A11Y_SHORTCUT_KEY_TIMEOUT

    def getAccessibilityShortcutKeyTimeoutAfterConfirmation(self):
        return ViewConfiguration.A11Y_SHORTCUT_KEY_TIMEOUT_AFTER_CONFIRMATION

    @staticmethod
    def getScrollFriction():
        return ViewConfiguration.SCROLL_FRICTION

    @staticmethod
    def getDefaultActionModeHideDuration():
        return ViewConfiguration.ACTION_MODE_HIDE_DURATION_DEFAULT

    @staticmethod
    def getAmbiguousGestureMultiplier():
        return ViewConfiguration.AMBIGUOUS_GESTURE_MULTIPLIER

    def getScaledAmbiguousGestureMultiplier(self):
        return self.mAmbiguousGestureMultiplier

    def hasPermanentMenuKey(self):
        return self.sHasPermanentMenuKey

    def shouldShowMenuShortcutsWhenKeyboardPresent(self):
        return self.mShowMenuShortcutsWhenKeyboardPresent

    def getScaledMinimumScalingSpan(self):
        if not self.mConstructedWithContext:
            raise _exc('java.lang.IllegalStateException', 'Min scaling span cannot be determined when this method is called on a '
                       'ViewConfiguration that was instantiated using a constructor with no Context parameter')
        return self.mMinScalingSpan

    def isFadingMarqueeEnabled(self):
        return self.mFadingMarqueeEnabled

    def getSmartSelectionInitializedTimeout(self):
        return self.mSmartSelectionInitializedTimeout

    def getSmartSelectionInitializingTimeout(self):
        return self.mSmartSelectionInitializingTimeout

    def isPreferKeepClearForFocusEnabled(self):
        return self.mPreferKeepClearForFocusEnabled

    @staticmethod
    def getLongPressTooltipHideTimeout():
        return ViewConfiguration.LONG_PRESS_TOOLTIP_HIDE_TIMEOUT

    @staticmethod
    def getHoverTooltipShowTimeout():
        return ViewConfiguration.HOVER_TOOLTIP_SHOW_TIMEOUT

    @staticmethod
    def getHoverTooltipHideTimeout():
        return ViewConfiguration.HOVER_TOOLTIP_HIDE_TIMEOUT

    @staticmethod
    def getHoverTooltipHideShortTimeout():
        return ViewConfiguration.HOVER_TOOLTIP_HIDE_SHORT_TIMEOUT


@java_class('android.view.SoundEffectConstants')
class SoundEffectConstants(JavaObject):
    CLICK = 0
    NAVIGATION_LEFT = 1
    NAVIGATION_UP = 2
    NAVIGATION_RIGHT = 3
    NAVIGATION_DOWN = 4
    NAVIGATION_REPEAT_LEFT = 5
    NAVIGATION_REPEAT_UP = 6
    NAVIGATION_REPEAT_RIGHT = 7
    NAVIGATION_REPEAT_DOWN = 8
    NUM_NAVIGATION_REPEAT_SOUND_EFFECTS = 4
    _randomizer = random.Random()
    _last_repeat = -1

    @staticmethod
    def getContantForFocusDirection(direction):
        direction = int(direction)
        if direction == 0x42:
            return SoundEffectConstants.NAVIGATION_RIGHT
        if direction in (0x02, 0x82):
            return SoundEffectConstants.NAVIGATION_DOWN
        if direction == 0x11:
            return SoundEffectConstants.NAVIGATION_LEFT
        if direction in (0x01, 0x21):
            return SoundEffectConstants.NAVIGATION_UP
        raise _exc('java.lang.IllegalArgumentException', 'direction must be one of {FOCUS_UP, FOCUS_DOWN, FOCUS_LEFT, FOCUS_RIGHT, '
                   'FOCUS_FORWARD, FOCUS_BACKWARD}.')

    @staticmethod
    def getConstantForFocusDirection(direction, repeating):
        if not repeating:
            return SoundEffectConstants.getContantForFocusDirection(direction)
        direction = int(direction)
        if direction == 0x42:
            return SoundEffectConstants.NAVIGATION_REPEAT_RIGHT
        if direction in (0x02, 0x82):
            return SoundEffectConstants.NAVIGATION_REPEAT_DOWN
        if direction == 0x11:
            return SoundEffectConstants.NAVIGATION_REPEAT_LEFT
        if direction in (0x01, 0x21):
            return SoundEffectConstants.NAVIGATION_REPEAT_UP
        raise _exc('java.lang.IllegalArgumentException', 'direction must be one of {FOCUS_UP, FOCUS_DOWN, FOCUS_LEFT, FOCUS_RIGHT, '
                   'FOCUS_FORWARD, FOCUS_BACKWARD}.')

    @staticmethod
    def isNavigationRepeat(effect):
        return int(effect) in (SoundEffectConstants.NAVIGATION_REPEAT_DOWN, SoundEffectConstants.NAVIGATION_REPEAT_LEFT,
                               SoundEffectConstants.NAVIGATION_REPEAT_RIGHT, SoundEffectConstants.NAVIGATION_REPEAT_UP)

    @staticmethod
    def nextNavigationRepeatSoundEffectId():
        following = SoundEffectConstants._randomizer.randrange(SoundEffectConstants.NUM_NAVIGATION_REPEAT_SOUND_EFFECTS - 1)
        if following >= SoundEffectConstants._last_repeat:
            following += 1
        SoundEffectConstants._last_repeat = following
        return 12 + following


@java_class('android.view.HapticFeedbackConstants')
class HapticFeedbackConstants(JavaObject):
    NO_HAPTICS = -1
    LONG_PRESS = 0
    VIRTUAL_KEY = 1
    KEYBOARD_TAP = 3
    CLOCK_TICK = 4
    CALENDAR_DATE = 5
    CONTEXT_CLICK = 6
    KEYBOARD_PRESS = KEYBOARD_TAP
    KEYBOARD_RELEASE = 7
    VIRTUAL_KEY_RELEASE = 8
    TEXT_HANDLE_MOVE = 9
    ENTRY_BUMP = 10
    DRAG_CROSSING = 11
    GESTURE_START = 12
    GESTURE_END = 13
    EDGE_SQUEEZE = 14
    EDGE_RELEASE = 15
    CONFIRM = 16
    REJECT = 17
    ROTARY_SCROLL_TICK = 18
    ROTARY_SCROLL_ITEM_FOCUS = 19
    ROTARY_SCROLL_LIMIT = 20
    TOGGLE_ON = 21
    TOGGLE_OFF = 22
    GESTURE_THRESHOLD_ACTIVATE = 23
    GESTURE_THRESHOLD_DEACTIVATE = 24
    DRAG_START = 25
    SEGMENT_TICK = 26
    SEGMENT_FREQUENT_TICK = 27
    SAFE_MODE_ENABLED = 10001
    ASSISTANT_BUTTON = 10002
    LONG_PRESS_POWER_BUTTON = 10003
    FLAG_IGNORE_VIEW_SETTING = 0x0001
    FLAG_IGNORE_GLOBAL_SETTING = 0x0002
