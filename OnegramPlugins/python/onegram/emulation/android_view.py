import itertools
import time
import weakref

from onegram import jvm
from onegram.jvm import JavaObject, java_class, java_interface
from onegram.emulation import android_view_input as _input
from onegram.native import native_views

_view_ids = itertools.count(0x00ff0000)


def _call_listener(listener, method, *arguments):
    if listener is None:
        return None
    handler = getattr(listener, method, None)
    if handler is not None and not isinstance(listener, type):
        return handler(*arguments)
    if callable(listener):
        return listener(*arguments)
    raise TypeError('%r is not a valid %s listener' % (listener, method))


class _CalledFromWrongThread(jvm.JavaException):
    java_name = 'android.view.ViewRootImpl$CalledFromWrongThreadException'


@java_class('android.view.View$MeasureSpec')
class MeasureSpec(JavaObject):
    MODE_SHIFT = 30
    MODE_MASK = 0x3 << 30
    UNSPECIFIED = 0
    EXACTLY = 1 << 30
    AT_MOST = 2 << 30

    @staticmethod
    def makeMeasureSpec(size, mode):
        return (int(size) & ~MeasureSpec.MODE_MASK) | (int(mode) & MeasureSpec.MODE_MASK)

    @staticmethod
    def makeSafeMeasureSpec(size, mode):
        return MeasureSpec.makeMeasureSpec(0 if mode == MeasureSpec.UNSPECIFIED else size, mode)

    @staticmethod
    def getMode(spec):
        return int(spec) & MeasureSpec.MODE_MASK

    @staticmethod
    def getSize(spec):
        size = int(spec) & ~MeasureSpec.MODE_MASK
        return size & 0x3fffffff

    @staticmethod
    def toString(spec):
        mode = MeasureSpec.getMode(spec)
        name = {MeasureSpec.UNSPECIFIED: 'UNSPECIFIED', MeasureSpec.EXACTLY: 'EXACTLY', MeasureSpec.AT_MOST: 'AT_MOST'}[mode]
        return 'MeasureSpec: %s %d' % (name, MeasureSpec.getSize(spec))


@java_class('android.view.Gravity')
class Gravity(JavaObject):
    NO_GRAVITY = 0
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
    def getAbsoluteGravity(gravity, layout_direction=0):
        result = int(gravity)
        if result & Gravity.RELATIVE_LAYOUT_DIRECTION:
            rtl = int(layout_direction) == 1
            if result & Gravity.START == Gravity.START:
                result &= ~Gravity.START
                result |= Gravity.RIGHT if rtl else Gravity.LEFT
            elif result & Gravity.END == Gravity.END:
                result &= ~Gravity.END
                result |= Gravity.LEFT if rtl else Gravity.RIGHT
            result &= ~Gravity.RELATIVE_LAYOUT_DIRECTION
        return result

    @staticmethod
    def isHorizontal(gravity):
        return gravity > 0 and (gravity & Gravity.RELATIVE_HORIZONTAL_GRAVITY_MASK) != 0

    @staticmethod
    def isVertical(gravity):
        return gravity > 0 and (gravity & Gravity.VERTICAL_GRAVITY_MASK) != 0

    @staticmethod
    def apply(gravity, width, height, container, *arguments):
        layout_direction = 0
        if len(arguments) == 1:
            x_adjust, y_adjust, out_rect = 0, 0, arguments[0]
        elif len(arguments) == 2:
            x_adjust, y_adjust, out_rect, layout_direction = 0, 0, arguments[0], arguments[1]
        elif len(arguments) == 3:
            x_adjust, y_adjust, out_rect = arguments[0], arguments[1], arguments[2]
        else:
            x_adjust, y_adjust, out_rect, layout_direction = arguments[0], arguments[1], arguments[2], arguments[3]
        gravity = Gravity.getAbsoluteGravity(gravity, layout_direction)
        horizontal = gravity & ((Gravity.AXIS_PULL_BEFORE | Gravity.AXIS_PULL_AFTER) << Gravity.AXIS_X_SHIFT)
        if gravity & Gravity.AXIS_SPECIFIED << Gravity.AXIS_X_SHIFT == 0:
            left = container.left + x_adjust
            right = left + width
        elif horizontal == Gravity.AXIS_PULL_BEFORE << Gravity.AXIS_X_SHIFT:
            left = container.left + x_adjust
            right = left + width
        elif horizontal == Gravity.AXIS_PULL_AFTER << Gravity.AXIS_X_SHIFT:
            right = container.right - x_adjust
            left = right - width
        elif horizontal == (Gravity.AXIS_PULL_BEFORE | Gravity.AXIS_PULL_AFTER) << Gravity.AXIS_X_SHIFT:
            left = container.left
            right = container.right
        else:
            left = container.left + (container.right - container.left - width) // 2 + x_adjust
            right = left + width
        vertical = gravity & ((Gravity.AXIS_PULL_BEFORE | Gravity.AXIS_PULL_AFTER) << Gravity.AXIS_Y_SHIFT)
        if gravity & Gravity.AXIS_SPECIFIED << Gravity.AXIS_Y_SHIFT == 0:
            top = container.top + y_adjust
            bottom = top + height
        elif vertical == Gravity.AXIS_PULL_BEFORE << Gravity.AXIS_Y_SHIFT:
            top = container.top + y_adjust
            bottom = top + height
        elif vertical == Gravity.AXIS_PULL_AFTER << Gravity.AXIS_Y_SHIFT:
            bottom = container.bottom - y_adjust
            top = bottom - height
        elif vertical == (Gravity.AXIS_PULL_BEFORE | Gravity.AXIS_PULL_AFTER) << Gravity.AXIS_Y_SHIFT:
            top = container.top
            bottom = container.bottom
        else:
            top = container.top + (container.bottom - container.top - height) // 2 + y_adjust
            bottom = top + height
        out_rect.set(left, top, right, bottom)


@java_class('android.view.ViewConfiguration')
class ViewConfiguration(JavaObject):
    def __init__(self, context=None):
        self._context = context

    @staticmethod
    def get(context):
        return ViewConfiguration(context)

    @staticmethod
    def getLongPressTimeout():
        return 400

    @staticmethod
    def getTapTimeout():
        return 100

    @staticmethod
    def getDoubleTapTimeout():
        return 300

    def getScaledTouchSlop(self):
        from onegram.native import uikit
        return int(8 * uikit.screen_scale())

    def getScaledMinimumFlingVelocity(self):
        return 50

    def getScaledMaximumFlingVelocity(self):
        return 8000


class MotionEvent(_input._MotionEventFeatures):
    ACTION_DOWN = 0
    ACTION_UP = 1
    ACTION_MOVE = 2
    ACTION_CANCEL = 3
    ACTION_OUTSIDE = 4
    ACTION_POINTER_DOWN = 5
    ACTION_POINTER_UP = 6
    ACTION_MASK = 0xff
    ACTION_POINTER_INDEX_SHIFT = 8

    def __init__(self, action=0, x=0, y=0, down_time=None, event_time=None, pointers=None):
        now = int(time.monotonic() * 1000)
        down = int(down_time) if down_time is not None else now
        when = int(event_time) if event_time is not None else now
        points = pointers if pointers is not None else [(0, x, y)]
        properties = []
        coords = []
        for pointer_id, pointer_x, pointer_y in points:
            property_value = _input.PointerProperties()
            property_value.id = int(pointer_id)
            property_value.toolType = MotionEvent.TOOL_TYPE_FINGER
            coordinate = _input.PointerCoords()
            coordinate.x = float(pointer_x)
            coordinate.y = float(pointer_y)
            coordinate.pressure = 1.0
            properties.append(property_value)
            coords.append(coordinate)
        _input._MotionEventFeatures.__init__(self)
        self._initialize(0, _input.InputDevice.SOURCE_TOUCHSCREEN, 0, action, 0, 0, 0, 0,
                         MotionEvent.CLASSIFICATION_NONE, 0.0, 0.0, 1.0, 1.0,
                         down * MotionEvent.NS_PER_MS, when * MotionEvent.NS_PER_MS,
                         len(points), properties, coords)

    @staticmethod
    def obtain(*arguments):
        if len(arguments) == 5:
            down, when, action, x, y = arguments
            return MotionEvent(action, x, y, down, when)
        return _input._MotionEventFeatures.obtain(*arguments)


class KeyEvent(_input._KeyEventFeatures):
    def __init__(self, *arguments):
        _input._KeyEventFeatures.__init__(self, *arguments)


def _extend_input_api(cls, source):
    for name, value in vars(source).items():
        if not name.startswith('__') and name not in vars(cls):
            setattr(cls, name, value)


_extend_input_api(MotionEvent, _input._MotionEventFeatures)
_extend_input_api(KeyEvent, _input._KeyEventFeatures)
MotionEvent = java_class('android.view.MotionEvent')(MotionEvent)
KeyEvent = java_class('android.view.KeyEvent')(KeyEvent)
_input.MotionEvent = MotionEvent
_input.KeyEvent = KeyEvent


@java_class('android.view.HapticFeedbackConstants')
class HapticFeedbackConstants(JavaObject):
    LONG_PRESS = 0
    VIRTUAL_KEY = 1
    KEYBOARD_TAP = 3
    CLOCK_TICK = 4
    CONTEXT_CLICK = 6
    KEYBOARD_PRESS = 3
    KEYBOARD_RELEASE = 7
    VIRTUAL_KEY_RELEASE = 8
    TEXT_HANDLE_MOVE = 9
    CONFIRM = 16
    REJECT = 17
    FLAG_IGNORE_VIEW_SETTING = 1
    FLAG_IGNORE_GLOBAL_SETTING = 2


@java_interface('android.view.ViewParent')
class ViewParent(JavaObject):
    def requestLayout(self):
        pass

    def getParent(self):
        return None

    def requestDisallowInterceptTouchEvent(self, disallow):
        pass


@java_interface('android.view.View$OnClickListener')
class OnClickListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onClick(self, view):
        pass


@java_interface('android.view.View$OnLongClickListener')
class OnLongClickListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onLongClick(self, view):
        return False


@java_interface('android.view.View$OnTouchListener')
class OnTouchListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onTouch(self, view, event):
        return False


@java_interface('android.view.View$OnKeyListener')
class OnKeyListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onKey(self, view, code, event):
        return False


@java_interface('android.view.View$OnDragListener')
class OnDragListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onDrag(self, view, event):
        return False


@java_interface('android.view.View$OnScrollChangeListener')
class OnScrollChangeListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onScrollChange(self, view, x, y, old_x, old_y):
        pass


@java_interface('android.view.View$OnAttachStateChangeListener')
class OnAttachStateChangeListener(JavaObject):
    def onViewAttachedToWindow(self, view):
        pass

    def onViewDetachedFromWindow(self, view):
        pass


@java_interface('android.view.View$OnLayoutChangeListener')
class OnLayoutChangeListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onLayoutChange(self, view, left, top, right, bottom, old_left, old_top, old_right, old_bottom):
        pass


@java_interface('android.view.View$OnFocusChangeListener')
class OnFocusChangeListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onFocusChange(self, view, focused):
        pass


@java_interface('android.view.ViewTreeObserver$OnGlobalLayoutListener')
class OnGlobalLayoutListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onGlobalLayout(self):
        pass


@java_interface('android.view.ViewTreeObserver$OnPreDrawListener')
class OnPreDrawListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onPreDraw(self):
        return True


@java_interface('android.view.ViewTreeObserver$OnScrollChangedListener')
class OnScrollChangedListener(JavaObject):
    def onScrollChanged(self):
        raise NotImplementedError


@java_class('android.view.ViewTreeObserver')
class ViewTreeObserver(JavaObject):
    OnScrollChangedListener = OnScrollChangedListener
    OnGlobalLayoutListener = OnGlobalLayoutListener
    OnPreDrawListener = OnPreDrawListener

    def __init__(self):
        self._global_layout = []
        self._pre_draw = []
        self._scroll_changed = []
        self._alive = True

    def isAlive(self):
        return self._alive

    def addOnGlobalLayoutListener(self, listener):
        self._global_layout.append(listener)

    def removeOnGlobalLayoutListener(self, listener):
        if listener in self._global_layout:
            self._global_layout.remove(listener)

    def removeGlobalOnLayoutListener(self, listener):
        self.removeOnGlobalLayoutListener(listener)

    def addOnPreDrawListener(self, listener):
        self._pre_draw.append(listener)

    def removeOnPreDrawListener(self, listener):
        if listener in self._pre_draw:
            self._pre_draw.remove(listener)

    def addOnScrollChangedListener(self, listener):
        self._scroll_changed.append(listener)

    def removeOnScrollChangedListener(self, listener):
        if listener in self._scroll_changed:
            self._scroll_changed.remove(listener)

    def dispatchOnScrollChanged(self):
        for listener in list(self._scroll_changed):
            _call_listener(listener, 'onScrollChanged')

    def dispatchOnGlobalLayout(self):
        for listener in list(self._global_layout):
            _call_listener(listener, 'onGlobalLayout')

    def dispatchOnPreDraw(self):
        proceed = True
        for listener in list(self._pre_draw):
            result = _call_listener(listener, 'onPreDraw')
            if result is False:
                proceed = False
        return proceed


class _LayoutParamsBase(JavaObject):
    MATCH_PARENT = -1
    FILL_PARENT = -1
    WRAP_CONTENT = -2

    def __init__(self, width=-2, height=-2):
        if isinstance(width, _LayoutParamsBase):
            source = width
            self.width = source.width
            self.height = source.height
            return
        self.width = int(width)
        self.height = int(height)


@java_class('android.view.ViewGroup$LayoutParams')
class LayoutParams(_LayoutParamsBase):
    pass


@java_class('android.view.ViewGroup$MarginLayoutParams')
class MarginLayoutParams(LayoutParams):
    def __init__(self, width=-2, height=-2):
        LayoutParams.__init__(self, width, height)
        source = width if isinstance(width, _LayoutParamsBase) else None
        self.leftMargin = getattr(source, 'leftMargin', 0)
        self.topMargin = getattr(source, 'topMargin', 0)
        self.rightMargin = getattr(source, 'rightMargin', 0)
        self.bottomMargin = getattr(source, 'bottomMargin', 0)

    def setMargins(self, left, top, right, bottom):
        self.leftMargin = int(left)
        self.topMargin = int(top)
        self.rightMargin = int(right)
        self.bottomMargin = int(bottom)

    def setMarginStart(self, value):
        self.leftMargin = int(value)

    def setMarginEnd(self, value):
        self.rightMargin = int(value)

    def getMarginStart(self):
        return self.leftMargin

    def getMarginEnd(self):
        return self.rightMargin


@java_class('android.view.ViewPropertyAnimator')
class ViewPropertyAnimator(JavaObject):
    def __init__(self, view):
        self._view = weakref.ref(view)
        self._targets = {}
        self._duration = 300
        self._delay = 0
        self._interpolator = None
        self._end_actions = []
        self._start_actions = []
        self._listener = None
        self._update_listener = None
        self._started = False

    def _target(self, name, value):
        self._targets[name] = float(value)
        native_views.schedule_animation(self)
        return self

    def alpha(self, value):
        return self._target('alpha', value)

    def alphaBy(self, value):
        view = self._view()
        return self._target('alpha', (view.getAlpha() if view else 0.0) + value)

    def translationX(self, value):
        return self._target('translationX', value)

    def translationY(self, value):
        return self._target('translationY', value)

    def translationXBy(self, value):
        view = self._view()
        return self._target('translationX', (view.getTranslationX() if view else 0.0) + value)

    def translationYBy(self, value):
        view = self._view()
        return self._target('translationY', (view.getTranslationY() if view else 0.0) + value)

    def _current(self, name):
        view = self._view()
        if view is None:
            return 0.0
        if name in self._targets:
            return self._targets[name]
        return ViewPropertyAnimator._current_value(view, name)

    def translationZ(self, value):
        return self._target('translationZ', value)

    def translationZBy(self, value):
        return self._target('translationZ', self._current('translationZ') + value)

    def z(self, value):
        view = self._view()
        return self._target('translationZ', value - (view.getElevation() if view else 0.0))

    def zBy(self, value):
        return self.translationZBy(value)

    def scaleX(self, value):
        return self._target('scaleX', value)

    def scaleXBy(self, value):
        return self._target('scaleX', self._current('scaleX') + value)

    def scaleY(self, value):
        return self._target('scaleY', value)

    def scaleYBy(self, value):
        return self._target('scaleY', self._current('scaleY') + value)

    def rotation(self, value):
        return self._target('rotation', value)

    def rotationBy(self, value):
        return self._target('rotation', self._current('rotation') + value)

    def rotationX(self, value):
        return self._target('rotationX', value)

    def rotationXBy(self, value):
        return self._target('rotationX', self._current('rotationX') + value)

    def rotationY(self, value):
        return self._target('rotationY', value)

    def rotationYBy(self, value):
        return self._target('rotationY', self._current('rotationY') + value)

    def xBy(self, value):
        return self._target('translationX', self._current('translationX') + value)

    def yBy(self, value):
        return self._target('translationY', self._current('translationY') + value)

    def x(self, value):
        view = self._view()
        return self._target('translationX', value - (view.getLeft() if view else 0))

    def y(self, value):
        view = self._view()
        return self._target('translationY', value - (view.getTop() if view else 0))

    def setDuration(self, duration):
        self._duration = max(0, int(duration))
        return self

    def getDuration(self):
        return self._duration

    def setStartDelay(self, delay):
        self._delay = max(0, int(delay))
        return self

    def getStartDelay(self):
        return self._delay

    def setInterpolator(self, interpolator):
        self._interpolator = interpolator
        return self

    def getInterpolator(self):
        return self._interpolator

    def setListener(self, listener):
        self._listener = listener
        return self

    def setUpdateListener(self, listener):
        self._update_listener = listener
        return self

    def withEndAction(self, action):
        self._end_actions.append(action)
        return self

    def withStartAction(self, action):
        self._start_actions.append(action)
        return self

    def withLayer(self):
        return self

    @staticmethod
    def _current_value(view, name):
        return {'alpha': view.getAlpha, 'translationX': view.getTranslationX, 'translationY': view.getTranslationY,
                'translationZ': view.getTranslationZ, 'scaleX': view.getScaleX, 'scaleY': view.getScaleY,
                'rotation': view.getRotation, 'rotationX': view.getRotationX, 'rotationY': view.getRotationY}[name]()

    def start(self):
        native_views.run_animation(self)

    def cancel(self):
        self._targets = {}
        driver = self.__dict__.pop('_driver', None)
        if driver is not None:
            driver.cancel()
        view = self._view()
        if view is not None:
            native_views.cancel_animations(view)


@java_class('android.view.View')
class View(JavaObject):
    _native_external = False
    VISIBLE = 0
    INVISIBLE = 4
    GONE = 8
    NO_ID = -1
    SYSTEM_UI_FLAG_VISIBLE = 0
    LAYER_TYPE_NONE = 0
    LAYER_TYPE_SOFTWARE = 1
    LAYER_TYPE_HARDWARE = 2
    OVER_SCROLL_ALWAYS = 0
    OVER_SCROLL_IF_CONTENT_SCROLLS = 1
    OVER_SCROLL_NEVER = 2
    FOCUSABLE = 1
    NOT_FOCUSABLE = 0
    IMPORTANT_FOR_ACCESSIBILITY_AUTO = 0
    IMPORTANT_FOR_ACCESSIBILITY_YES = 1
    IMPORTANT_FOR_ACCESSIBILITY_NO = 2
    LAYOUT_DIRECTION_LTR = 0
    LAYOUT_DIRECTION_RTL = 1
    LAYOUT_DIRECTION_INHERIT = 2
    LAYOUT_DIRECTION_LOCALE = 3
    TEXT_DIRECTION_INHERIT = 0
    TEXT_DIRECTION_FIRST_STRONG = 1
    TEXT_DIRECTION_ANY_RTL = 2
    TEXT_DIRECTION_LTR = 3
    TEXT_DIRECTION_RTL = 4
    TEXT_DIRECTION_LOCALE = 5
    TEXT_DIRECTION_FIRST_STRONG_LTR = 6
    TEXT_DIRECTION_FIRST_STRONG_RTL = 7
    TEXT_ALIGNMENT_INHERIT = 0
    TEXT_ALIGNMENT_GRAVITY = 1
    TEXT_ALIGNMENT_TEXT_START = 2
    TEXT_ALIGNMENT_TEXT_END = 3
    TEXT_ALIGNMENT_CENTER = 4
    TEXT_ALIGNMENT_VIEW_START = 5
    TEXT_ALIGNMENT_VIEW_END = 6
    SYSTEM_UI_FLAG_LOW_PROFILE = 0x00000001
    SYSTEM_UI_FLAG_HIDE_NAVIGATION = 0x00000002
    SYSTEM_UI_FLAG_FULLSCREEN = 0x00000004
    SYSTEM_UI_FLAG_LAYOUT_STABLE = 0x00000100
    SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION = 0x00000200
    SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN = 0x00000400
    SYSTEM_UI_FLAG_IMMERSIVE = 0x00000800
    SYSTEM_UI_FLAG_IMMERSIVE_STICKY = 0x00001000
    SYSTEM_UI_FLAG_LIGHT_STATUS_BAR = 0x00002000
    SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR = 0x00000010
    SOUND_EFFECT_CLICK = 0
    SCROLLBARS_OUTSIDE_OVERLAY = 0x02000000
    MEASURED_STATE_TOO_SMALL = 0x01000000
    MEASURED_SIZE_MASK = 0x00ffffff
    MEASURED_STATE_MASK = 0xff000000
    SCROLLBARS_INSIDE_OVERLAY = 0
    ALPHA = 'alpha'
    TRANSLATION_X = 'translationX'
    TRANSLATION_Y = 'translationY'
    SCALE_X = 'scaleX'
    SCALE_Y = 'scaleY'
    ROTATION = 'rotation'
    PRESSED_STATE_SET = [16842919]
    EMPTY_STATE_SET = []

    MeasureSpec = MeasureSpec
    OnClickListener = OnClickListener
    OnLongClickListener = OnLongClickListener
    OnTouchListener = OnTouchListener
    OnKeyListener = OnKeyListener
    OnDragListener = OnDragListener
    OnScrollChangeListener = OnScrollChangeListener
    OnAttachStateChangeListener = OnAttachStateChangeListener
    OnLayoutChangeListener = OnLayoutChangeListener
    OnFocusChangeListener = OnFocusChangeListener

    def __init__(self, context=None, attributes=None, style=0, style_resource=0):
        self.mContext = context
        self.mParent = None
        self.mLayoutParams = None
        self.mLeft = 0
        self.mTop = 0
        self.mRight = 0
        self.mBottom = 0
        self.mMeasuredWidth = 0
        self.mMeasuredHeight = 0
        self.mPaddingLeft = 0
        self.mPaddingTop = 0
        self.mPaddingRight = 0
        self.mPaddingBottom = 0
        self.mScrollX = 0
        self.mScrollY = 0
        self._id = View.NO_ID
        self._visibility = View.VISIBLE
        self._alpha = 1.0
        self._translation = [0.0, 0.0]
        self._scale = [1.0, 1.0]
        self._rotation = 0.0
        self._rotation_3d = [0.0, 0.0]
        self._camera_distance = None
        self._translation_z = 0.0
        self._pivot = None
        self._background = None
        self._foreground = None
        self._enabled = True
        self._clickable = False
        self._long_clickable = False
        self._pressed = False
        self._selected = False
        self._activated = False
        self._focusable = False
        self._focused = False
        self._will_not_draw = False
        self._minimum = [0, 0]
        self._tags = {}
        self._tag = None
        self._click_listener = None
        self._long_click_listener = None
        self._touch_listener = None
        self._key_listener = None
        self._drag_listener = None
        self._scroll_listener = None
        self._insets_listener = None
        self._state_animators = []
        self._attach_listeners = []
        self._layout_listeners = []
        self._focus_listener = None
        self._layout_requested = True
        self._measure_cache = None
        self._attached = False
        self._native = None
        self._animator = None
        self._posted = {}
        self._animation_callbacks = {}
        self._clip_to_outline = False
        self._elevation = 0.0
        self._content_description = None
        self._haptic = True
        self._sound_effects = True
        self._long_press_token = None
        self._has_performed_long_press = False
        self._touch_down = None
        self._layer_type = View.LAYER_TYPE_NONE
        from onegram.emulation.android_view_outline import ViewOutlineProvider
        self._outline_provider = ViewOutlineProvider.BACKGROUND
        self._view_tree_observer = None
        self._important_for_accessibility = 0
        self._scroll_container = False
        self._scrollbars = [False, False]
        self._over_scroll_mode = View.OVER_SCROLL_IF_CONTENT_SCROLLS
        self._layout_direction = View.LAYOUT_DIRECTION_INHERIT
        self._text_direction = View.TEXT_DIRECTION_INHERIT
        self._text_alignment = View.TEXT_ALIGNMENT_INHERIT
        self._save_enabled = True
        self._fits_system_windows = False
        self._system_ui_visibility = 0
        self._system_ui_listener = None
        self._accessibility_delegate = None
        self._clip_children = True
        self._key = None

    @staticmethod
    def generateViewId():
        return next(_view_ids)

    @staticmethod
    def resolveSize(size, measure_spec):
        return View.resolveSizeAndState(size, measure_spec, 0) & View.MEASURED_SIZE_MASK

    @staticmethod
    def resolveSizeAndState(size, measure_spec, child_measured_state):
        mode = MeasureSpec.getMode(measure_spec)
        spec_size = MeasureSpec.getSize(measure_spec)
        if mode == MeasureSpec.AT_MOST:
            result = spec_size | View.MEASURED_STATE_TOO_SMALL if spec_size < size else size
        elif mode == MeasureSpec.EXACTLY:
            result = spec_size
        else:
            result = size
        return result | (child_measured_state & 0xff000000)

    @staticmethod
    def getDefaultSize(size, measure_spec):
        mode = MeasureSpec.getMode(measure_spec)
        if mode == MeasureSpec.UNSPECIFIED:
            return size
        return MeasureSpec.getSize(measure_spec)

    @staticmethod
    def combineMeasuredStates(current, new_state):
        return current | new_state

    def getContext(self):
        return self.mContext

    def getResources(self):
        return self.mContext.getResources() if self.mContext is not None else None

    def getParent(self):
        return self.mParent

    def getRootView(self):
        view = self
        while isinstance(view.mParent, View):
            view = view.mParent
        return view

    def getId(self):
        return self._id

    def setId(self, identifier):
        self._id = int(identifier)

    def getTag(self, key=None):
        if key is None:
            return self._tag
        return self._tags.get(int(key))

    def setTag(self, key, value=jvm.JNone):
        if value is jvm.JNone:
            self._tag = key
        else:
            self._tags[int(key)] = value

    def findViewById(self, identifier):
        return self if self._id == identifier else None

    def findViewWithTag(self, tag):
        return self if self._tag == tag else None

    def setLayoutParams(self, params):
        if params is None:
            raise jvm.require_class('java.lang.NullPointerException')._python_class('Layout parameters cannot be null')
        self.mLayoutParams = params
        self.requestLayout()

    def getLayoutParams(self):
        return self.mLayoutParams

    def getLeft(self):
        return self.mLeft

    def getTop(self):
        return self.mTop

    def getRight(self):
        return self.mRight

    def getBottom(self):
        return self.mBottom

    def getWidth(self):
        return self.mRight - self.mLeft

    def getHeight(self):
        return self.mBottom - self.mTop

    def getX(self):
        return self.mLeft + self._translation[0]

    def getY(self):
        return self.mTop + self._translation[1]

    def setX(self, x):
        self.setTranslationX(float(x) - self.mLeft)

    def setY(self, y):
        self.setTranslationY(float(y) - self.mTop)

    def setLeft(self, value):
        self.setFrame(value, self.mTop, self.mRight, self.mBottom)

    def setTop(self, value):
        self.setFrame(self.mLeft, value, self.mRight, self.mBottom)

    def setRight(self, value):
        self.setFrame(self.mLeft, self.mTop, value, self.mBottom)

    def setBottom(self, value):
        self.setFrame(self.mLeft, self.mTop, self.mRight, value)

    def offsetTopAndBottom(self, offset):
        self.setFrame(self.mLeft, self.mTop + offset, self.mRight, self.mBottom + offset)

    def offsetLeftAndRight(self, offset):
        self.setFrame(self.mLeft + offset, self.mTop, self.mRight + offset, self.mBottom)

    def getMeasuredWidth(self):
        return self.mMeasuredWidth & View.MEASURED_SIZE_MASK

    def getMeasuredHeight(self):
        return self.mMeasuredHeight & View.MEASURED_SIZE_MASK

    def getMeasuredWidthAndState(self):
        return self.mMeasuredWidth

    def getMeasuredHeightAndState(self):
        return self.mMeasuredHeight

    def getMeasuredState(self):
        return (self.mMeasuredWidth & 0xff000000) | ((self.mMeasuredHeight >> 16) & (0xff000000 >> 16))

    def getBaseline(self):
        return -1

    def setMeasuredDimension(self, width, height):
        self.mMeasuredWidth = int(width)
        self.mMeasuredHeight = int(height)

    def getSuggestedMinimumWidth(self):
        background = self._background
        return max(self._minimum[0], background.getMinimumWidth() if background is not None else 0)

    def getSuggestedMinimumHeight(self):
        background = self._background
        return max(self._minimum[1], background.getMinimumHeight() if background is not None else 0)

    def setMinimumWidth(self, value):
        self._minimum[0] = int(value)
        self.requestLayout()

    def setMinimumHeight(self, value):
        self._minimum[1] = int(value)
        self.requestLayout()

    def getMinimumWidth(self):
        return self._minimum[0]

    def getMinimumHeight(self):
        return self._minimum[1]

    def measure(self, width_spec, height_spec):
        key = (int(width_spec), int(height_spec))
        if not self._layout_requested and self._measure_cache == key:
            return
        self.onMeasure(key[0], key[1])
        self._measure_cache = key

    def onMeasure(self, width_spec, height_spec):
        self.setMeasuredDimension(View.getDefaultSize(self.getSuggestedMinimumWidth(), width_spec),
                                  View.getDefaultSize(self.getSuggestedMinimumHeight(), height_spec))

    def layout(self, left, top, right, bottom):
        old = (self.mLeft, self.mTop, self.mRight, self.mBottom)
        changed = self.setFrame(left, top, right, bottom)
        if changed or self._layout_requested:
            self.onLayout(changed, int(left), int(top), int(right), int(bottom))
            self._layout_requested = False
            for listener in list(self._layout_listeners):
                _call_listener(listener, 'onLayoutChange', self, self.mLeft, self.mTop, self.mRight, self.mBottom, *old)
        self._layout_requested = False

    def onLayout(self, changed, left, top, right, bottom):
        pass

    def setFrame(self, left, top, right, bottom):
        left, top, right, bottom = int(left), int(top), int(right), int(bottom)
        changed = (self.mLeft, self.mTop, self.mRight, self.mBottom) != (left, top, right, bottom)
        if changed:
            old_width, old_height = self.getWidth(), self.getHeight()
            self.mLeft, self.mTop, self.mRight, self.mBottom = left, top, right, bottom
            if self._background is not None:
                self._background.setBounds(0, 0, right - left, bottom - top)
            if (right - left, bottom - top) != (old_width, old_height):
                self.onSizeChanged(right - left, bottom - top, old_width, old_height)
            native_views.frame_changed(self)
        return changed

    def onSizeChanged(self, width, height, old_width, old_height):
        pass

    def requestLayout(self):
        self._layout_requested = True
        self._measure_cache = None
        parent = self.mParent
        if parent is not None and not getattr(parent, '_layout_requested', False):
            parent.requestLayout()
        elif parent is None:
            native_views.root_layout_requested(self)

    def forceLayout(self):
        self._layout_requested = True
        self._measure_cache = None

    def isLayoutRequested(self):
        return self._layout_requested

    def isInLayout(self):
        return False

    def isLaidOut(self):
        return self._attached and not self._layout_requested

    def invalidate(self, *arguments):
        native_views.invalidate(self)

    def postInvalidate(self, *arguments):
        self.post(self.invalidate)

    def postInvalidateOnAnimation(self, *arguments):
        if self.__dict__.get('_animation_invalidation_pending', False):
            return
        self.__dict__['_animation_invalidation_pending'] = True

        def invalidate():
            self.__dict__['_animation_invalidation_pending'] = False
            self.invalidate(*arguments)
        self.postOnAnimation(invalidate)

    def getVisibility(self):
        return self._visibility

    def setVisibility(self, visibility):
        visibility = int(visibility)
        if visibility == self._visibility:
            return
        previous = self._visibility
        self._visibility = visibility
        if (previous == View.GONE) != (visibility == View.GONE):
            self.requestLayout()
        native_views.properties_changed(self)
        self.onVisibilityChanged(self, visibility)

    def onVisibilityChanged(self, changed_view, visibility):
        pass

    def isShown(self):
        view = self
        while isinstance(view, View):
            if view._visibility != View.VISIBLE:
                return False
            view = view.mParent
        return self._attached

    def getAlpha(self):
        return self._alpha

    def setAlpha(self, alpha):
        self._alpha = max(0.0, min(1.0, float(alpha)))
        native_views.properties_changed(self)

    def getTranslationX(self):
        return self._translation[0]

    def getTranslationY(self):
        return self._translation[1]

    def setTranslationX(self, value):
        self._translation[0] = float(value)
        native_views.transform_changed(self)

    def setTranslationY(self, value):
        self._translation[1] = float(value)
        native_views.transform_changed(self)

    def setTranslationZ(self, value):
        self._translation_z = float(value)
        native_views.properties_changed(self)

    def getTranslationZ(self):
        return self._translation_z

    def setZ(self, value):
        self.setTranslationZ(float(value) - self._elevation)

    def getZ(self):
        return self._elevation + self._translation_z

    def getScaleX(self):
        return self._scale[0]

    def getScaleY(self):
        return self._scale[1]

    def setScaleX(self, value):
        self._scale[0] = float(value)
        native_views.transform_changed(self)

    def setScaleY(self, value):
        self._scale[1] = float(value)
        native_views.transform_changed(self)

    def getRotation(self):
        return self._rotation

    def setRotation(self, value):
        self._rotation = float(value)
        native_views.transform_changed(self)

    def setRotationX(self, value):
        self._rotation_3d[0] = float(value)
        native_views.transform_changed(self)

    def getRotationX(self):
        return self._rotation_3d[0]

    def setRotationY(self, value):
        self._rotation_3d[1] = float(value)
        native_views.transform_changed(self)

    def getRotationY(self):
        return self._rotation_3d[1]

    def setCameraDistance(self, distance):
        self._camera_distance = abs(float(distance))
        native_views.transform_changed(self)

    def getCameraDistance(self):
        if self._camera_distance is not None:
            return self._camera_distance
        return 1280.0 * native_views.scale()

    def setPivotX(self, value):
        self._pivot = (float(value), self._pivot[1] if self._pivot else self.getHeight() / 2.0)
        native_views.transform_changed(self)

    def setPivotY(self, value):
        self._pivot = (self._pivot[0] if self._pivot else self.getWidth() / 2.0, float(value))
        native_views.transform_changed(self)

    def getPivotX(self):
        return self._pivot[0] if self._pivot else self.getWidth() / 2.0

    def getPivotY(self):
        return self._pivot[1] if self._pivot else self.getHeight() / 2.0

    def setElevation(self, value):
        self._elevation = float(value)
        native_views.properties_changed(self)

    def getElevation(self):
        return self._elevation

    def setClipToOutline(self, value):
        self._clip_to_outline = bool(value)
        native_views.properties_changed(self)

    def setOutlineProvider(self, provider):
        self._outline_provider = provider
        native_views.properties_changed(self)

    def getOutlineProvider(self):
        return self._outline_provider

    def animate(self):
        if self._animator is None:
            self._animator = ViewPropertyAnimator(self)
        return self._animator

    def clearAnimation(self):
        if self._animator is not None:
            self._animator.cancel()
        if self.__dict__.get('_view_animation') is not None:
            from onegram.emulation import android_view_animation
            android_view_animation.clear_view_animation(self)

    def setPadding(self, left, top, right, bottom):
        values = (int(left), int(top), int(right), int(bottom))
        if values != (self.mPaddingLeft, self.mPaddingTop, self.mPaddingRight, self.mPaddingBottom):
            self.mPaddingLeft, self.mPaddingTop, self.mPaddingRight, self.mPaddingBottom = values
            self.requestLayout()
            native_views.properties_changed(self)

    def setPaddingRelative(self, start, top, end, bottom):
        self.setPadding(start, top, end, bottom)

    def getPaddingLeft(self):
        return self.mPaddingLeft

    def getPaddingTop(self):
        return self.mPaddingTop

    def getPaddingRight(self):
        return self.mPaddingRight

    def getPaddingBottom(self):
        return self.mPaddingBottom

    def getPaddingStart(self):
        return self.mPaddingLeft

    def getPaddingEnd(self):
        return self.mPaddingRight

    def getBackground(self):
        return self._background

    def setBackground(self, drawable):
        previous = self._background
        if previous is not None and previous.getCallback() is self:
            previous.setCallback(None)
        self._background = drawable
        if drawable is not None:
            drawable.setCallback(self)
            drawable.setBounds(0, 0, self.getWidth(), self.getHeight())
            if drawable.isStateful():
                drawable.setState(self.getDrawableState())
            padding = jvm.python_class('android.graphics.Rect')()
            if drawable.getPadding(padding):
                self.setPadding(padding.left, padding.top, padding.right, padding.bottom)
        self.requestLayout()
        native_views.properties_changed(self)

    def setBackgroundDrawable(self, drawable):
        self.setBackground(drawable)

    def setBackgroundColor(self, color):
        ColorDrawable = jvm.python_class('android.graphics.drawable.ColorDrawable')
        if isinstance(self._background, ColorDrawable):
            self._background.setColor(color)
            native_views.properties_changed(self)
        else:
            self.setBackground(ColorDrawable(color))

    def setBackgroundResource(self, identifier):
        from onegram.emulation import android_resources
        self.setBackground(android_resources.drawable(identifier) if identifier else None)

    def setForeground(self, drawable):
        self._foreground = drawable
        if drawable is not None:
            drawable.setCallback(self)
        native_views.properties_changed(self)

    def getForeground(self):
        return self._foreground

    def invalidateDrawable(self, drawable):
        native_views.properties_changed(self)
        self.invalidate()

    def verifyDrawable(self, drawable):
        return drawable is self._background or drawable is self._foreground

    def getDrawableState(self):
        state = []
        if self._pressed:
            state.append(16842919)
        if self._enabled:
            state.append(16842910)
        if self._selected:
            state.append(16842913)
        if self._focused:
            state.append(16842908)
        if self._activated:
            state.append(16843518)
        return state

    def refreshDrawableState(self):
        self.drawableStateChanged()

    def drawableStateChanged(self):
        state = self.getDrawableState()
        for animator in tuple(self._state_animators):
            animator(self)
        for drawable in (self._background, self._foreground):
            if drawable is not None and drawable.isStateful() and drawable.setState(state):
                native_views.properties_changed(self)
        parent = self.mParent
        if parent is not None and hasattr(parent, 'childDrawableStateChanged'):
            parent.childDrawableStateChanged(self)

    def setHasTransientState(self, value):
        previous = self.__dict__.get('_transient_state', 0)
        current = max(0, previous + (1 if value else -1))
        self.__dict__['_transient_state'] = current
        if (previous > 0) != (current > 0) and self.mParent is not None and hasattr(self.mParent, 'childHasTransientStateChanged'):
            self.mParent.childHasTransientStateChanged(self, current > 0)

    def hasTransientState(self):
        return self.__dict__.get('_transient_state', 0) > 0

    def jumpDrawablesToCurrentState(self):
        for drawable in (self._background, self._foreground):
            if drawable is not None:
                drawable.jumpToCurrentState()

    def setWillNotDraw(self, value):
        self._will_not_draw = bool(value)
        native_views.properties_changed(self)

    def willNotDraw(self):
        return self._will_not_draw

    def setLayerType(self, layer_type, paint=None):
        self._layer_type = int(layer_type)

    def getDrawingTime(self):
        return int(time.monotonic() * 1000)

    def getLayerType(self):
        return self._layer_type

    def draw(self, canvas):
        background = self._background
        if background is not None and (native_views.draw_phase() is None or not native_views.background_is_native(self)):
            background.setBounds(0, 0, self.getWidth(), self.getHeight())
            background.draw(canvas)
        self.onDraw(canvas)
        if native_views.draw_phase() is None:
            self.dispatchDraw(canvas)
        self.onDrawForeground(canvas)

    def onDraw(self, canvas):
        pass

    def dispatchDraw(self, canvas):
        pass

    def onDrawForeground(self, canvas):
        foreground = self._foreground
        if foreground is not None:
            foreground.setBounds(0, 0, self.getWidth(), self.getHeight())
            foreground.draw(canvas)

    def isEnabled(self):
        return self._enabled

    def setEnabled(self, enabled):
        self._enabled = bool(enabled)
        self.refreshDrawableState()
        native_views.properties_changed(self)

    def isClickable(self):
        return self._clickable

    def setClickable(self, clickable):
        self._clickable = bool(clickable)
        native_views.properties_changed(self)

    def isLongClickable(self):
        return self._long_clickable

    def setLongClickable(self, value):
        self._long_clickable = bool(value)
        native_views.properties_changed(self)

    def isPressed(self):
        return self._pressed

    def setPressed(self, pressed):
        pressed = bool(pressed)
        if pressed != self._pressed:
            self._pressed = pressed
            self.refreshDrawableState()
            self.dispatchSetPressed(pressed)

    def addStateAnimator(self, animator):
        if animator not in self._state_animators:
            self._state_animators.append(animator)

    def dispatchSetPressed(self, pressed):
        pass

    def isSelected(self):
        return self._selected

    def setSelected(self, selected):
        self._selected = bool(selected)
        self.refreshDrawableState()

    def isActivated(self):
        return self._activated

    def setActivated(self, value):
        self._activated = bool(value)
        self.refreshDrawableState()

    def setFocusable(self, value):
        self._focusable = bool(value)

    def setFocusableInTouchMode(self, value):
        self._focusable = bool(value)

    def isFocusable(self):
        return self._focusable

    def isFocused(self):
        return self._focused

    def hasFocus(self):
        return self._focused

    def findFocus(self):
        return self if self._focused else None

    def _focus_blocked(self):
        parent = self.mParent
        while parent is not None and hasattr(parent, 'getDescendantFocusability'):
            if parent.getDescendantFocusability() == ViewGroup.FOCUS_BLOCK_DESCENDANTS:
                return True
            parent = parent.mParent
        return False

    def _set_focused(self, focused):
        focused = bool(focused)
        if focused == self._focused:
            return
        if focused:
            root = self.getRootView()
            previous = root.findFocus() if root is not None and root is not self else None
            if previous is not None and previous is not self:
                previous.clearFocus()
                if previous._focused:
                    previous._set_focused(False)
            self._focused = True
            parent = self.mParent
            if parent is not None and hasattr(parent, 'requestChildFocus'):
                parent.requestChildFocus(self, self)
        else:
            self._focused = False
            parent = self.mParent
            if parent is not None and hasattr(parent, 'clearChildFocus'):
                parent.clearChildFocus(self)
        self.refreshDrawableState()
        self.onFocusChanged(focused, 0, None)
        if self._focus_listener is not None:
            _call_listener(self._focus_listener, 'onFocusChange', self, focused)

    def onFocusChanged(self, gained, direction, previously_focused_rect):
        native_views.properties_changed(self)

    def requestFocus(self, *arguments):
        if not self._focusable or self._visibility != View.VISIBLE or self._focus_blocked():
            return False
        self._set_focused(True)
        return True

    def clearFocus(self):
        if self._focused:
            self._set_focused(False)

    def setOnFocusChangeListener(self, listener):
        self._focus_listener = listener

    def getOnFocusChangeListener(self):
        return self._focus_listener

    def setOnClickListener(self, listener):
        if not self._clickable:
            self._clickable = True
        self._click_listener = listener
        native_views.properties_changed(self)

    def hasOnClickListeners(self):
        return self._click_listener is not None

    def setOnLongClickListener(self, listener):
        if not self._long_clickable:
            self._long_clickable = True
        self._long_click_listener = listener
        native_views.properties_changed(self)

    def setOnTouchListener(self, listener):
        self._touch_listener = listener
        native_views.properties_changed(self)

    def setOnKeyListener(self, listener):
        self._key_listener = listener

    def setOnDragListener(self, listener):
        self._drag_listener = listener

    def setOnScrollChangeListener(self, listener):
        self._scroll_listener = listener

    def dispatchDragEvent(self, event):
        listener = self._drag_listener
        return bool(_call_listener(listener, 'onDrag', self, event)) if listener is not None else False

    def dispatchKeyEvent(self, event):
        listener = self._key_listener
        code = event.getKeyCode() if hasattr(event, 'getKeyCode') else getattr(event, 'keyCode', 0)
        if listener is not None and _call_listener(listener, 'onKey', self, code, event):
            return True
        action = event.getAction() if hasattr(event, 'getAction') else getattr(event, 'action', 0)
        return self.onKeyDown(code, event) if action == 0 else self.onKeyUp(code, event)

    def performClick(self):
        listener = self._click_listener
        if listener is None:
            return False
        _call_listener(listener, 'onClick', self)
        return True

    def callOnClick(self):
        return self.performClick()

    def performLongClick(self, *arguments):
        listener = self._long_click_listener
        handled = bool(_call_listener(listener, 'onLongClick', self)) if listener is not None else False
        if handled and self._haptic:
            self.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
        return handled

    def performHapticFeedback(self, constant, flags=0):
        return native_views.haptic(constant)

    def setHapticFeedbackEnabled(self, enabled):
        self._haptic = bool(enabled)

    def setSoundEffectsEnabled(self, enabled):
        self._sound_effects = bool(enabled)

    def playSoundEffect(self, effect):
        if self._sound_effects:
            native_views.play_sound_effect(int(effect))

    def isSoundEffectsEnabled(self):
        return self._sound_effects

    def setContentDescription(self, text):
        self._content_description = None if text is None else str(text)
        native_views.properties_changed(self)

    def getContentDescription(self):
        return self._content_description

    def setImportantForAccessibility(self, mode):
        self._important_for_accessibility = int(mode)

    def setAccessibilityDelegate(self, delegate):
        self._accessibility_delegate = delegate

    def getAccessibilityDelegate(self):
        return self._accessibility_delegate

    def dispatchTouchEvent(self, event):
        if self._touch_listener is not None and self._enabled:
            if _call_listener(self._touch_listener, 'onTouch', self, event):
                return True
        return bool(self.onTouchEvent(event))

    def onTouchEvent(self, event):
        clickable = self._clickable or self._long_clickable
        if not self._enabled:
            return clickable
        if not clickable:
            return False
        action = event.getActionMasked()
        if action == MotionEvent.ACTION_DOWN:
            self._has_performed_long_press = False
            self._touch_down = (event.getX(), event.getY())
            self.setPressed(True)
            if self._long_clickable:
                self._schedule_long_press()
        elif action == MotionEvent.ACTION_MOVE:
            if self._touch_down is not None:
                slop = ViewConfiguration.get(self.mContext).getScaledTouchSlop()
                x, y = event.getX(), event.getY()
                if x < -slop or y < -slop or x >= self.getWidth() + slop or y >= self.getHeight() + slop:
                    self._cancel_long_press()
                    self.setPressed(False)
                    self._touch_down = None
        elif action == MotionEvent.ACTION_UP:
            was_pressed = self._pressed
            self._cancel_long_press()
            if was_pressed and not self._has_performed_long_press:
                self.post(self.performClick)
            self.setPressed(False)
            self._touch_down = None
        elif action == MotionEvent.ACTION_CANCEL:
            self._cancel_long_press()
            self.setPressed(False)
            self._touch_down = None
        return True

    def _schedule_long_press(self):
        token = object()
        self._long_press_token = token

        def check():
            if self._long_press_token is token and self._pressed:
                self._has_performed_long_press = self.performLongClick()
                if self._has_performed_long_press:
                    self.setPressed(False)
        self.postDelayed(check, ViewConfiguration.getLongPressTimeout())

    def _cancel_long_press(self):
        self._long_press_token = None

    def cancelLongPress(self):
        self._cancel_long_press()

    def onInterceptTouchEvent(self, event):
        return False

    def post(self, action):
        return self.postDelayed(action, 0)

    def postDelayed(self, action, delay):
        token = object()
        self._posted.setdefault(id(action), []).append(token)

        def run():
            tokens = self._posted.get(id(action))
            if not tokens or token not in tokens:
                return
            tokens.remove(token)
            if not tokens:
                self._posted.pop(id(action), None)
            _call_listener(action, 'run')
        native_views.post(run, max(0, int(delay)) / 1000.0)
        return True

    def postOnAnimation(self, action):
        self.postOnAnimationDelayed(action, 0)

    def postOnAnimationDelayed(self, action, delay):
        from onegram import host, scope
        from onegram.emulation.android_view_choreographer import Choreographer
        token = object()
        self._posted.setdefault(id(action), []).append(token)
        context = scope.capture()

        def run():
            records = self._animation_callbacks.get(id(action), ())
            remaining = [record for record in records if record[0] is not token]
            if remaining:
                self._animation_callbacks[id(action)] = remaining
            else:
                self._animation_callbacks.pop(id(action), None)
            tokens = self._posted.get(id(action))
            if not tokens or token not in tokens:
                return
            tokens.remove(token)
            if not tokens:
                self._posted.pop(id(action), None)
            context.run(_call_listener, action, 'run')

        def schedule():
            if token not in self._posted.get(id(action), ()):
                return
            choreographer = Choreographer.getInstance()
            if host.DARWIN:
                from onegram.emulation import android_view_frameclock_ios
                android_view_frameclock_ios.install(choreographer)
            self._animation_callbacks.setdefault(id(action), []).append((token, choreographer, run))
            choreographer.postCallbackDelayed(Choreographer.CALLBACK_ANIMATION, run, None, max(0, int(delay)))
        native_views.post(schedule)

    def removeCallbacks(self, action):
        self._posted.pop(id(action), None)
        records = self._animation_callbacks.pop(id(action), ())
        if records:
            from onegram.emulation.android_view_choreographer import Choreographer
            for _token, choreographer, callback in records:
                choreographer.removeCallbacks(Choreographer.CALLBACK_ANIMATION, callback, None)
        return True

    def getViewTreeObserver(self):
        root = self.getRootView()
        if root._view_tree_observer is None:
            root._view_tree_observer = ViewTreeObserver()
        return root._view_tree_observer

    def addOnAttachStateChangeListener(self, listener):
        self._attach_listeners.append(listener)

    def removeOnAttachStateChangeListener(self, listener):
        if listener in self._attach_listeners:
            self._attach_listeners.remove(listener)

    def addOnLayoutChangeListener(self, listener):
        self._layout_listeners.append(listener)

    def removeOnLayoutChangeListener(self, listener):
        if listener in self._layout_listeners:
            self._layout_listeners.remove(listener)

    def isAttachedToWindow(self):
        return self._attached

    def dispatchAttachedToWindow(self):
        if self._attached:
            return
        self._attached = True
        self.onAttachedToWindow()
        for listener in list(self._attach_listeners):
            _call_listener(listener, 'onViewAttachedToWindow', self)

    def dispatchDetachedFromWindow(self):
        if not self._attached:
            return
        self._attached = False
        self._cancel_long_press()
        self.onDetachedFromWindow()
        for listener in list(self._attach_listeners):
            _call_listener(listener, 'onViewDetachedFromWindow', self)

    def onAttachedToWindow(self):
        pass

    def onDetachedFromWindow(self):
        pass

    def getLocationOnScreen(self, location):
        x, y = native_views.location_on_screen(self)
        location[0] = x
        location[1] = y

    def getLocationInWindow(self, location):
        self.getLocationOnScreen(location)

    def getGlobalVisibleRect(self, rect, offset=None):
        location = [0, 0]
        self.getLocationOnScreen(location)
        rect.set(location[0], location[1], location[0] + self.getWidth(), location[1] + self.getHeight())
        if offset is not None:
            offset.set(location[0], location[1])
        return self.isShown()

    def getHitRect(self, rect):
        rect.set(self.mLeft, self.mTop, self.mRight, self.mBottom)

    def getDrawingRect(self, rect):
        rect.set(self.mScrollX, self.mScrollY, self.mScrollX + self.getWidth(), self.mScrollY + self.getHeight())

    def getScrollX(self):
        return self.mScrollX

    def getScrollY(self):
        return self.mScrollY

    def scrollTo(self, x, y):
        if (self.mScrollX, self.mScrollY) != (int(x), int(y)):
            old = (self.mScrollX, self.mScrollY)
            self.mScrollX, self.mScrollY = int(x), int(y)
            self.onScrollChanged(self.mScrollX, self.mScrollY, old[0], old[1])
            native_views.scroll_changed(self)

    def scrollBy(self, dx, dy):
        self.scrollTo(self.mScrollX + dx, self.mScrollY + dy)

    def onScrollChanged(self, left, top, old_left, old_top):
        if self._scroll_listener is not None:
            _call_listener(self._scroll_listener, 'onScrollChange', self, left, top, old_left, old_top)
        observer = self._scroll_observer()
        if observer is not None:
            observer.dispatchOnScrollChanged()

    def _scroll_observer(self):
        observer = self.getRootView()._view_tree_observer
        return observer if observer is not None and observer._scroll_changed else None

    def setVerticalScrollBarEnabled(self, value):
        self._scrollbars[1] = bool(value)
        native_views.properties_changed(self)

    def isVerticalScrollBarEnabled(self):
        return self._scrollbars[1]

    def setHorizontalScrollBarEnabled(self, value):
        self._scrollbars[0] = bool(value)
        native_views.properties_changed(self)

    def isHorizontalScrollBarEnabled(self):
        return self._scrollbars[0]

    def setOverScrollMode(self, mode):
        self._over_scroll_mode = int(mode)
        native_views.properties_changed(self)

    def getOverScrollMode(self):
        return self._over_scroll_mode

    def setScrollContainer(self, value):
        self._scroll_container = bool(value)

    def setLayoutDirection(self, direction):
        direction = int(direction)
        if direction != self._layout_direction:
            self._layout_direction = direction
            self.requestLayout()
            self.invalidate()

    def getRawLayoutDirection(self):
        return self._layout_direction

    def getLayoutDirection(self):
        direction = self._layout_direction
        if direction == View.LAYOUT_DIRECTION_INHERIT:
            parent = self.mParent
            if parent is not None and hasattr(parent, 'getLayoutDirection'):
                return parent.getLayoutDirection()
            direction = View.LAYOUT_DIRECTION_LOCALE
        if direction == View.LAYOUT_DIRECTION_LOCALE:
            from onegram.emulation import telegram_locale
            return View.LAYOUT_DIRECTION_RTL if telegram_locale.is_rtl() else View.LAYOUT_DIRECTION_LTR
        return direction

    def isLayoutRtl(self):
        return self.getLayoutDirection() == View.LAYOUT_DIRECTION_RTL

    def setTextDirection(self, direction):
        direction = int(direction)
        if direction != self._text_direction:
            self._text_direction = direction
            self.requestLayout()
            self.invalidate()

    def getTextDirection(self):
        direction = self._text_direction
        if direction == View.TEXT_DIRECTION_INHERIT:
            parent = self.mParent
            if parent is not None and hasattr(parent, 'getTextDirection'):
                return parent.getTextDirection()
            return View.TEXT_DIRECTION_FIRST_STRONG
        return direction

    def setTextAlignment(self, alignment):
        alignment = int(alignment)
        if alignment != self._text_alignment:
            self._text_alignment = alignment
            self.requestLayout()
            self.invalidate()
            native_views.properties_changed(self)

    def getTextAlignment(self):
        alignment = self._text_alignment
        if alignment == View.TEXT_ALIGNMENT_INHERIT:
            parent = self.mParent
            if parent is not None and hasattr(parent, 'getTextAlignment'):
                return parent.getTextAlignment()
            return View.TEXT_ALIGNMENT_GRAVITY
        return alignment

    def setSaveEnabled(self, enabled):
        self._save_enabled = bool(enabled)

    def isSaveEnabled(self):
        return self._save_enabled

    def setKeepScreenOn(self, keep):
        native_views.keep_screen_on(bool(keep))

    def setFitsSystemWindows(self, value):
        value = bool(value)
        if value != self._fits_system_windows:
            self._fits_system_windows = value
            self.requestApplyInsets()

    def getFitsSystemWindows(self):
        return self._fits_system_windows

    def requestApplyInsets(self):
        from onegram.emulation.android_view_extra import WindowInsets
        top, left, bottom, right = native_views.safe_area_px()
        insets = self.dispatchApplyWindowInsets(WindowInsets(left, top, right, bottom))
        if self._fits_system_windows and self._attached:
            self.setPadding(insets.getSystemWindowInsetLeft(), insets.getSystemWindowInsetTop(),
                            insets.getSystemWindowInsetRight(), insets.getSystemWindowInsetBottom())

    def setOnApplyWindowInsetsListener(self, listener):
        self._insets_listener = listener
        if self._attached:
            self.requestApplyInsets()

    def dispatchApplyWindowInsets(self, insets):
        from onegram.emulation.android_view_extra import WindowInsets
        if self._insets_listener is None:
            return insets
        result = _call_listener(self._insets_listener, 'onApplyWindowInsets', self, insets)
        return result if isinstance(result, WindowInsets) else insets

    def getRootWindowInsets(self):
        from onegram.emulation.android_view_extra import WindowInsets
        top, left, bottom, right = native_views.safe_area_px()
        return WindowInsets(left, top, right, bottom)

    def setSystemUiVisibility(self, value):
        value = int(value)
        previous = self._system_ui_visibility
        self._system_ui_visibility = value
        if (previous ^ value) & View.SYSTEM_UI_FLAG_FULLSCREEN:
            native_views.set_status_bar_hidden(bool(value & View.SYSTEM_UI_FLAG_FULLSCREEN))
        if (previous ^ value) & View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR:
            native_views.set_light_status_bar(bool(value & View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR))
        if previous != value and self._system_ui_listener is not None:
            _call_listener(self._system_ui_listener, 'onSystemUiVisibilityChange', value)

    def getSystemUiVisibility(self):
        return self._system_ui_visibility

    def getWindowSystemUiVisibility(self):
        return self.getRootView()._system_ui_visibility

    def setOnSystemUiVisibilityChangeListener(self, listener):
        self._system_ui_listener = listener

    def bringToFront(self):
        parent = self.mParent
        if parent is not None and hasattr(parent, '_children'):
            parent._children.remove(self)
            parent._children.append(self)
            native_views.reorder(parent)
            parent.requestLayout()

    def startAnimation(self, animation):
        from onegram.emulation import android_view_animation
        android_view_animation.run_view_animation(self, animation)

    def setAnimation(self, animation):
        self._pending_view_animation = animation

    def getAnimation(self):
        return self.__dict__.get('_view_animation')

    def onCreateDrawableState(self, extra):
        return self.getDrawableState()

    def onKeyDown(self, code, event):
        return False

    def onKeyUp(self, code, event):
        return False

    def hasWindowFocus(self):
        return self._attached

    def getWindowToken(self):
        return self.getRootView() if self._attached else None

    def getApplicationWindowToken(self):
        return self.getWindowToken()

    def getDisplay(self):
        return None

    def toString(self):
        return '%s{%x %d,%d-%d,%d}' % (type(self).__javaclass__.getName() if hasattr(type(self), '__javaclass__') else type(self).__name__, id(self) & 0xffffff, self.mLeft, self.mTop, self.mRight, self.mBottom)


@java_class('android.view.ViewGroup')
class ViewGroup(View, ViewParent):
    FOCUS_BEFORE_DESCENDANTS = 0x20000
    FOCUS_AFTER_DESCENDANTS = 0x40000
    FOCUS_BLOCK_DESCENDANTS = 0x60000
    LayoutParams = LayoutParams
    MarginLayoutParams = MarginLayoutParams

    def __init__(self, context=None, attributes=None, style=0, style_resource=0):
        View.__init__(self, context, attributes, style, style_resource)
        self._children = []
        self._will_not_draw = True
        self._touch_target = None
        self._disallow_intercept = False
        self._clip_to_padding = True
        self._hierarchy_listener = None
        self._descendant_focusability = ViewGroup.FOCUS_BEFORE_DESCENDANTS
        self._focused_child = None
        self._split_motion_events = True
        self._layout_transition = None
        self._add_states_from_children = False
        self._transient_children = 0

    def dispatchDraw(self, canvas):
        if native_views.draw_phase() is not None:
            return
        saved = canvas.save()
        try:
            if self._clip_children:
                canvas.clipRect(0.0, 0.0, float(self.getWidth()), float(self.getHeight()))
            if self._clip_to_padding:
                canvas.clipRect(float(self.getPaddingLeft()), float(self.getPaddingTop()), float(self.getWidth() - self.getPaddingRight()), float(self.getHeight() - self.getPaddingBottom()))
            for child in sorted(self._children, key=lambda view: view.getZ()):
                if child.getVisibility() == View.VISIBLE and child.getAlpha() > 0 and not child._native_external:
                    self.drawChild(canvas, child, self.getDrawingTime())
        finally:
            canvas.restoreToCount(saved)

    def drawChild(self, canvas, child, drawing_time):
        saved = canvas.save()
        try:
            canvas.translate(child.getX() - self.getScrollX(), child.getY() - self.getScrollY())
            if child.getAlpha() < 1.0:
                canvas.saveLayerAlpha(0.0, 0.0, float(child.getWidth()), float(child.getHeight()), round(child.getAlpha() * 255))
            pivot_x, pivot_y = child.getPivotX(), child.getPivotY()
            canvas.rotate(child.getRotation(), pivot_x, pivot_y)
            canvas.scale(child.getScaleX(), child.getScaleY(), pivot_x, pivot_y)
            child.draw(canvas)
        finally:
            canvas.restoreToCount(saved)
        return False

    def getChildCount(self):
        return len(self._children)

    def getChildAt(self, index):
        if index < 0 or index >= len(self._children):
            return None
        return self._children[index]

    def indexOfChild(self, child):
        try:
            return self._children.index(child)
        except ValueError:
            return -1

    def generateDefaultLayoutParams(self):
        return LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT)

    def generateLayoutParams(self, params):
        return params if isinstance(params, MarginLayoutParams) else MarginLayoutParams(params)

    def checkLayoutParams(self, params):
        return params is not None

    def addView(self, child, *arguments):
        index = -1
        params = None
        if len(arguments) == 1:
            if isinstance(arguments[0], _LayoutParamsBase):
                params = arguments[0]
            else:
                index = int(arguments[0])
        elif len(arguments) == 2:
            if isinstance(arguments[1], _LayoutParamsBase):
                index, params = int(arguments[0]), arguments[1]
            else:
                params = self.generateDefaultLayoutParams()
                params.width, params.height = int(arguments[0]), int(arguments[1])
        elif len(arguments) == 3:
            index, params = int(arguments[0]), arguments[2] if isinstance(arguments[2], _LayoutParamsBase) else None
        if params is None:
            params = child.getLayoutParams() or self.generateDefaultLayoutParams()
        if not self.checkLayoutParams(params):
            params = self.generateLayoutParams(params)
        self._add_view_internal(child, index, params)

    def addViewInLayout(self, child, index, params, prevent_request_layout=False):
        self._add_view_internal(child, index, params)
        return True

    def _add_view_internal(self, child, index, params):
        if child.mParent is not None:
            raise jvm.require_class('java.lang.IllegalStateException')._python_class(
                'The specified child already has a parent. You must call removeView() on the child\'s parent first.')
        child.mLayoutParams = params
        child.mParent = self
        if index < 0 or index > len(self._children):
            self._children.append(child)
        else:
            self._children.insert(index, child)
        native_views.child_added(self, child)
        if self._attached:
            _dispatch_attach(child)
        self.onViewAdded(child)
        if self._hierarchy_listener is not None:
            _call_listener(self._hierarchy_listener, 'onChildViewAdded', self, child)
        transition = self._layout_transition
        if transition is not None and self._attached and hasattr(transition, 'animate_addition'):
            transition.animate_addition(self, child)
        self.requestLayout()
        self.invalidate()

    def onViewAdded(self, child):
        pass

    def onViewRemoved(self, child):
        pass

    def updateViewLayout(self, view, params):
        view.setLayoutParams(params)

    def removeView(self, child):
        if child in self._children:
            self._remove_at(self._children.index(child))

    def removeViewInLayout(self, child):
        self.removeView(child)

    def removeViewAt(self, index):
        self._remove_at(int(index))

    def removeViews(self, start, count):
        for _ in range(int(count)):
            self._remove_at(int(start))

    def removeAllViews(self):
        while self._children:
            self._remove_at(len(self._children) - 1)

    def removeAllViewsInLayout(self):
        self.removeAllViews()

    def _remove_at(self, index):
        child = self._children[index]
        if self._focused_child is child:
            focused = child.findFocus()
            if focused is not None:
                focused.clearFocus()
            self._focused_child = None
        transition = self._layout_transition
        if transition is not None and self._attached and hasattr(transition, 'animate_removal'):
            before = transition._capture_siblings(self, child)
            self._remove_at_now(index, True)
            if not transition.animate_removal(self, child, before):
                native_views.child_removed(self, child)
            return
        self._remove_at_now(index, False)

    def _remove_at_now(self, index, keep_native):
        child = self._children.pop(index)
        if self._touch_target is child:
            self._touch_target = None
        if child._attached:
            _dispatch_detach(child)
        if not keep_native:
            native_views.child_removed(self, child)
        child.mParent = None
        self.onViewRemoved(child)
        if self._hierarchy_listener is not None:
            _call_listener(self._hierarchy_listener, 'onChildViewRemoved', self, child)
        self.requestLayout()
        self.invalidate()

    def setOnHierarchyChangeListener(self, listener):
        self._hierarchy_listener = listener

    def bringChildToFront(self, child):
        child.bringToFront()

    def findViewById(self, identifier):
        if self._id == identifier:
            return self
        for child in self._children:
            found = child.findViewById(identifier)
            if found is not None:
                return found
        return None

    def findViewWithTag(self, tag):
        if self._tag == tag:
            return self
        for child in self._children:
            found = child.findViewWithTag(tag)
            if found is not None:
                return found
        return None

    def setClipChildren(self, value):
        self._clip_children = bool(value)
        native_views.properties_changed(self)

    def getClipChildren(self):
        return self._clip_children

    def setClipToPadding(self, value):
        self._clip_to_padding = bool(value)

    def getClipToPadding(self):
        return self._clip_to_padding

    def setDescendantFocusability(self, value):
        value = int(value)
        if value not in (ViewGroup.FOCUS_BEFORE_DESCENDANTS, ViewGroup.FOCUS_AFTER_DESCENDANTS, ViewGroup.FOCUS_BLOCK_DESCENDANTS):
            raise jvm.require_class('java.lang.IllegalArgumentException')._python_class('must be one of FOCUS_BEFORE_DESCENDANTS, FOCUS_AFTER_DESCENDANTS, FOCUS_BLOCK_DESCENDANTS')
        self._descendant_focusability = value
        if value == ViewGroup.FOCUS_BLOCK_DESCENDANTS and self._focused_child is not None:
            focused = self.findFocus()
            if focused is not None and focused is not self:
                focused.clearFocus()

    def getDescendantFocusability(self):
        return self._descendant_focusability

    def setMotionEventSplittingEnabled(self, value):
        self._split_motion_events = bool(value)

    def isMotionEventSplittingEnabled(self):
        return self._split_motion_events

    def setLayoutTransition(self, transition):
        self._layout_transition = transition

    def getLayoutTransition(self):
        return self._layout_transition

    def getFocusedChild(self):
        return self._focused_child

    def findFocus(self):
        if self._focused:
            return self
        child = self._focused_child
        return child.findFocus() if child is not None else None

    def hasFocus(self):
        return self._focused or self._focused_child is not None

    def clearChildFocus(self, child):
        if self._focused_child is child:
            self._focused_child = None
            parent = self.mParent
            if parent is not None and hasattr(parent, 'clearChildFocus'):
                parent.clearChildFocus(self)

    def _request_children_focus(self, arguments):
        for child in self._children:
            if child._visibility == View.VISIBLE and child.requestFocus(*arguments):
                return True
        return False

    def requestFocus(self, *arguments):
        mode = self._descendant_focusability
        if mode == ViewGroup.FOCUS_BLOCK_DESCENDANTS:
            return View.requestFocus(self, *arguments)
        if mode == ViewGroup.FOCUS_AFTER_DESCENDANTS:
            return self._request_children_focus(arguments) or View.requestFocus(self, *arguments)
        return View.requestFocus(self, *arguments) or self._request_children_focus(arguments)

    def clearFocus(self):
        if self._focused_child is not None:
            focused = self.findFocus()
            if focused is not None and focused is not self:
                focused.clearFocus()
        View.clearFocus(self)

    def requestDisallowInterceptTouchEvent(self, disallow):
        self._disallow_intercept = bool(disallow)
        if self.mParent is not None:
            self.mParent.requestDisallowInterceptTouchEvent(disallow)

    def requestChildFocus(self, child, focused):
        if self._descendant_focusability == ViewGroup.FOCUS_BLOCK_DESCENDANTS:
            return
        if self._focused:
            View._set_focused(self, False)
        self._focused_child = child
        parent = self.mParent
        if parent is not None and hasattr(parent, 'requestChildFocus'):
            parent.requestChildFocus(self, focused)

    def dispatchSetPressed(self, pressed):
        for child in self._children:
            if not pressed or (not child._clickable and not child._long_clickable):
                child.setPressed(pressed)

    def shouldDelayChildPressedState(self):
        return True

    @staticmethod
    def getChildMeasureSpec(spec, padding, child_dimension):
        spec_mode = MeasureSpec.getMode(spec)
        spec_size = MeasureSpec.getSize(spec)
        size = max(0, spec_size - padding)
        result_size = 0
        result_mode = MeasureSpec.UNSPECIFIED
        if spec_mode == MeasureSpec.EXACTLY:
            if child_dimension >= 0:
                result_size, result_mode = child_dimension, MeasureSpec.EXACTLY
            elif child_dimension == LayoutParams.MATCH_PARENT:
                result_size, result_mode = size, MeasureSpec.EXACTLY
            elif child_dimension == LayoutParams.WRAP_CONTENT:
                result_size, result_mode = size, MeasureSpec.AT_MOST
        elif spec_mode == MeasureSpec.AT_MOST:
            if child_dimension >= 0:
                result_size, result_mode = child_dimension, MeasureSpec.EXACTLY
            elif child_dimension == LayoutParams.MATCH_PARENT:
                result_size, result_mode = size, MeasureSpec.AT_MOST
            elif child_dimension == LayoutParams.WRAP_CONTENT:
                result_size, result_mode = size, MeasureSpec.AT_MOST
        else:
            if child_dimension >= 0:
                result_size, result_mode = child_dimension, MeasureSpec.EXACTLY
            elif child_dimension == LayoutParams.MATCH_PARENT:
                result_size, result_mode = size, MeasureSpec.UNSPECIFIED
            elif child_dimension == LayoutParams.WRAP_CONTENT:
                result_size, result_mode = size, MeasureSpec.UNSPECIFIED
        return MeasureSpec.makeMeasureSpec(result_size, result_mode)

    def measureChildren(self, width_spec, height_spec):
        for child in self._children:
            if child._visibility != View.GONE:
                self.measureChild(child, width_spec, height_spec)

    def measureChild(self, child, width_spec, height_spec):
        params = child.getLayoutParams()
        child_width = ViewGroup.getChildMeasureSpec(width_spec, self.mPaddingLeft + self.mPaddingRight, params.width)
        child_height = ViewGroup.getChildMeasureSpec(height_spec, self.mPaddingTop + self.mPaddingBottom, params.height)
        child.measure(child_width, child_height)

    def measureChildWithMargins(self, child, width_spec, width_used, height_spec, height_used):
        params = child.getLayoutParams()
        left = getattr(params, 'leftMargin', 0)
        right = getattr(params, 'rightMargin', 0)
        top = getattr(params, 'topMargin', 0)
        bottom = getattr(params, 'bottomMargin', 0)
        child_width = ViewGroup.getChildMeasureSpec(width_spec, self.mPaddingLeft + self.mPaddingRight + left + right + width_used, params.width)
        child_height = ViewGroup.getChildMeasureSpec(height_spec, self.mPaddingTop + self.mPaddingBottom + top + bottom + height_used, params.height)
        child.measure(child_width, child_height)

    def onLayout(self, changed, left, top, right, bottom):
        pass

    def onInterceptTouchEvent(self, event):
        return False

    def dispatchTouchEvent(self, event):
        action = event.getActionMasked()
        if action == MotionEvent.ACTION_DOWN:
            self._touch_target = None
            self._disallow_intercept = False
        intercepted = False
        if action == MotionEvent.ACTION_DOWN or self._touch_target is not None:
            if not self._disallow_intercept:
                intercepted = bool(self.onInterceptTouchEvent(event))
        if intercepted and self._touch_target is not None:
            target = self._touch_target
            self._touch_target = None
            cancel = MotionEvent.obtain(event)
            cancel.setAction(MotionEvent.ACTION_CANCEL)
            _dispatch_to_child(target, cancel)
        if not intercepted and action == MotionEvent.ACTION_DOWN:
            x, y = event.getX(), event.getY()
            for child in reversed(self._children):
                if child._visibility != View.VISIBLE:
                    continue
                child_x = x + self.mScrollX - child.mLeft - child._translation[0]
                child_y = y + self.mScrollY - child.mTop - child._translation[1]
                if 0 <= child_x < child.getWidth() and 0 <= child_y < child.getHeight():
                    if _dispatch_to_child(child, event):
                        self._touch_target = child
                        break
        if self._touch_target is not None and not intercepted:
            handled = True
            if action != MotionEvent.ACTION_DOWN:
                handled = _dispatch_to_child(self._touch_target, event)
            if action in (MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL):
                self._touch_target = None
            return handled
        return View.dispatchTouchEvent(self, event)

    def getChildVisibleRect(self, child, rect, offset):
        return True

    def offsetDescendantRectToMyCoords(self, descendant, rect):
        view = descendant
        while view is not None and view is not self:
            rect.offset(view.mLeft - view.mScrollX if view is not descendant else view.mLeft, view.mTop)
            view = view.mParent

    def setAddStatesFromChildren(self, value):
        self._add_states_from_children = bool(value)
        self.refreshDrawableState()

    def addStatesFromChildren(self):
        return self._add_states_from_children

    def getDrawableState(self):
        state = View.getDrawableState(self)
        if self._add_states_from_children:
            for child in self._children:
                for item in child.getDrawableState():
                    if item not in state:
                        state.append(item)
        return state

    def childDrawableStateChanged(self, child):
        if self._add_states_from_children:
            self.refreshDrawableState()

    def childHasTransientStateChanged(self, child, value):
        previous = self._transient_children > 0
        self._transient_children = max(0, self._transient_children + (1 if value else -1))
        current = self._transient_children > 0
        if previous != current and self.mParent is not None and hasattr(self.mParent, 'childHasTransientStateChanged'):
            self.mParent.childHasTransientStateChanged(self, current)

    def hasTransientState(self):
        return self._transient_children > 0 or View.hasTransientState(self)

    def invalidateChild(self, child, rect):
        child.invalidate()


def _dispatch_to_child(child, event):
    offset_x = child.mParent.mScrollX - child.mLeft - child._translation[0] if child.mParent is not None else -child.mLeft
    offset_y = child.mParent.mScrollY - child.mTop - child._translation[1] if child.mParent is not None else -child.mTop
    event.offsetLocation(offset_x, offset_y)
    try:
        return bool(child.dispatchTouchEvent(event))
    finally:
        event.offsetLocation(-offset_x, -offset_y)


def _dispatch_attach(view):
    view.dispatchAttachedToWindow()
    if view._fits_system_windows:
        view.requestApplyInsets()
    for child in getattr(view, '_children', ()):
        _dispatch_attach(child)


def _dispatch_detach(view):
    for child in getattr(view, '_children', ()):
        _dispatch_detach(child)
    view.dispatchDetachedFromWindow()


def attach_tree(root):
    _dispatch_attach(root)


def detach_tree(root):
    _dispatch_detach(root)




@java_interface('android.view.View$OnSystemUiVisibilityChangeListener')
class OnSystemUiVisibilityChangeListener(JavaObject):
    def onSystemUiVisibilityChange(self, visibility):
        raise NotImplementedError
