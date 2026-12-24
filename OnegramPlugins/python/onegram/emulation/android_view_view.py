import math
import threading

from onegram import jcollections, jvm
from onegram.emulation.android_color_state import StateSet
from onegram.emulation.android_graphics_drawable import Callback as DrawableCallback, ColorDrawable
from onegram.emulation.android_graphics_geometry import Matrix
from onegram.emulation.android_graphics_rect import Insets, Outline, PixelFormat, Point, Rect, RectF
from onegram.emulation.android_graphics_rendernode import RenderNode
from onegram.emulation.android_os import Parcelable, SystemClock
from onegram.emulation.android_view_choreographer import Choreographer
from onegram.emulation.android_view_config import Gravity, HapticFeedbackConstants, MeasureSpec, SoundEffectConstants, ViewConfiguration
from onegram.emulation.android_view_input import InputDevice, KeyEvent, KeyEventCallback, MotionEvent, abstract, call, class_name
from onegram.emulation.android_view_insets import OnApplyWindowInsetsListener, WindowInsets
from onegram.emulation.android_view_observer import ViewTreeObserver
from onegram.emulation.android_view_outline import ViewOutlineProvider
from onegram.emulation.java_lang_core import Runnable, float32
from onegram.jvm import JavaObject, java_class, java_interface

_FLOAT_MAX = 3.4028234663852886e38
_INT_MIN = -2147483648


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _i32(value):
    value = int(value) & 0xffffffff
    return value - 0x100000000 if value & 0x80000000 else value


def _f(value):
    return float32(value)


def _trunc(value):
    value = float(value)
    if value != value:
        return 0
    if value >= 2147483647.0:
        return 2147483647
    if value <= -2147483648.0:
        return -2147483648
    return int(value)


def _round(value):
    value = float(value)
    if value != value:
        return 0
    return _trunc(math.floor(value + 0.5))


_group_type = []


def _view_group():
    if not _group_type:
        from onegram.emulation.android_view_group import ViewGroup
        _group_type.append(ViewGroup)
    return _group_type[0]


def _is_group(value):
    return isinstance(value, _view_group())


def _log():
    return jvm.find_class('android.util.Log')._python_class


def _target_sdk(context):
    if context is None:
        return 10000
    return int(context.getApplicationInfo().targetSdkVersion)


_FLAG_SUPPORTS_RTL = 1 << 22


def _has_rtl_support(context):
    if context is None:
        return True
    return (context.getApplicationInfo().flags & _FLAG_SUPPORTS_RTL) == _FLAG_SUPPORTS_RTL


def _locale_is_rtl():
    from onegram.emulation.java_locale import Locale
    locale = Locale.getDefault()
    language = str(locale.getLanguage())
    script = str(locale.getScript())
    if script in ('Arab', 'Hebr', 'Syrc', 'Thaa', 'Nkoo', 'Adlm', 'Rohg'):
        return True
    return language in ('ar', 'fa', 'he', 'iw', 'ur', 'yi', 'ji', 'ps', 'sd', 'ug', 'dv', 'ckb', 'ks', 'ku', 'syr')


@java_interface('android.view.ViewParent')
class ViewParent(JavaObject):
    def requestLayout(self):
        raise abstract('void android.view.ViewParent.requestLayout()')

    def isLayoutRequested(self):
        raise abstract('boolean android.view.ViewParent.isLayoutRequested()')

    def requestTransparentRegion(self, child):
        raise abstract('void android.view.ViewParent.requestTransparentRegion(android.view.View)')

    def invalidateChild(self, child, rect):
        raise abstract('void android.view.ViewParent.invalidateChild(android.view.View, android.graphics.Rect)')

    def invalidateChildInParent(self, location, rect):
        raise abstract('android.view.ViewParent android.view.ViewParent.invalidateChildInParent(int[], android.graphics.Rect)')

    def getParent(self):
        raise abstract('android.view.ViewParent android.view.ViewParent.getParent()')

    def requestChildFocus(self, child, focused):
        raise abstract('void android.view.ViewParent.requestChildFocus(android.view.View, android.view.View)')

    def recomputeViewAttributes(self, child):
        raise abstract('void android.view.ViewParent.recomputeViewAttributes(android.view.View)')

    def clearChildFocus(self, child):
        raise abstract('void android.view.ViewParent.clearChildFocus(android.view.View)')

    def getChildVisibleRect(self, child, rect, offset):
        raise abstract('boolean android.view.ViewParent.getChildVisibleRect(android.view.View, android.graphics.Rect, android.graphics.Point)')

    def focusSearch(self, focused, direction):
        raise abstract('android.view.View android.view.ViewParent.focusSearch(android.view.View, int)')

    def keyboardNavigationClusterSearch(self, current_cluster, direction):
        raise abstract('android.view.View android.view.ViewParent.keyboardNavigationClusterSearch(android.view.View, int)')

    def bringChildToFront(self, child):
        raise abstract('void android.view.ViewParent.bringChildToFront(android.view.View)')

    def focusableViewAvailable(self, view):
        raise abstract('void android.view.ViewParent.focusableViewAvailable(android.view.View)')

    def showContextMenuForChild(self, original_view, *coordinates):
        raise abstract('boolean android.view.ViewParent.showContextMenuForChild(android.view.View)')

    def createContextMenu(self, menu):
        raise abstract('void android.view.ViewParent.createContextMenu(android.view.ContextMenu)')

    def startActionModeForChild(self, original_view, callback, *mode_type):
        raise abstract('android.view.ActionMode android.view.ViewParent.startActionModeForChild(android.view.View, android.view.ActionMode$Callback)')

    def childDrawableStateChanged(self, child):
        raise abstract('void android.view.ViewParent.childDrawableStateChanged(android.view.View)')

    def requestDisallowInterceptTouchEvent(self, disallow_intercept):
        raise abstract('void android.view.ViewParent.requestDisallowInterceptTouchEvent(boolean)')

    def requestChildRectangleOnScreen(self, child, rectangle, immediate):
        raise abstract('boolean android.view.ViewParent.requestChildRectangleOnScreen(android.view.View, android.graphics.Rect, boolean)')

    def requestSendAccessibilityEvent(self, child, event):
        raise abstract('boolean android.view.ViewParent.requestSendAccessibilityEvent(android.view.View, android.view.accessibility.AccessibilityEvent)')

    def childHasTransientStateChanged(self, child, has_transient_state):
        raise abstract('void android.view.ViewParent.childHasTransientStateChanged(android.view.View, boolean)')

    def requestFitSystemWindows(self):
        raise abstract('void android.view.ViewParent.requestFitSystemWindows()')

    def getParentForAccessibility(self):
        raise abstract('android.view.ViewParent android.view.ViewParent.getParentForAccessibility()')

    def notifySubtreeAccessibilityStateChanged(self, child, source, change_type):
        raise abstract('void android.view.ViewParent.notifySubtreeAccessibilityStateChanged(android.view.View, android.view.View, int)')

    def canResolveLayoutDirection(self):
        raise abstract('boolean android.view.ViewParent.canResolveLayoutDirection()')

    def isLayoutDirectionResolved(self):
        raise abstract('boolean android.view.ViewParent.isLayoutDirectionResolved()')

    def getLayoutDirection(self):
        raise abstract('int android.view.ViewParent.getLayoutDirection()')

    def canResolveTextDirection(self):
        raise abstract('boolean android.view.ViewParent.canResolveTextDirection()')

    def isTextDirectionResolved(self):
        raise abstract('boolean android.view.ViewParent.isTextDirectionResolved()')

    def getTextDirection(self):
        raise abstract('int android.view.ViewParent.getTextDirection()')

    def canResolveTextAlignment(self):
        raise abstract('boolean android.view.ViewParent.canResolveTextAlignment()')

    def isTextAlignmentResolved(self):
        raise abstract('boolean android.view.ViewParent.isTextAlignmentResolved()')

    def getTextAlignment(self):
        raise abstract('int android.view.ViewParent.getTextAlignment()')

    def onStartNestedScroll(self, child, target, nested_scroll_axes):
        raise abstract('boolean android.view.ViewParent.onStartNestedScroll(android.view.View, android.view.View, int)')

    def onNestedScrollAccepted(self, child, target, nested_scroll_axes):
        raise abstract('void android.view.ViewParent.onNestedScrollAccepted(android.view.View, android.view.View, int)')

    def onStopNestedScroll(self, target):
        raise abstract('void android.view.ViewParent.onStopNestedScroll(android.view.View)')

    def onNestedScroll(self, target, dx_consumed, dy_consumed, dx_unconsumed, dy_unconsumed):
        raise abstract('void android.view.ViewParent.onNestedScroll(android.view.View, int, int, int, int)')

    def onNestedPreScroll(self, target, dx, dy, consumed):
        raise abstract('void android.view.ViewParent.onNestedPreScroll(android.view.View, int, int, int[])')

    def onNestedFling(self, target, velocity_x, velocity_y, consumed):
        raise abstract('boolean android.view.ViewParent.onNestedFling(android.view.View, float, float, boolean)')

    def onNestedPreFling(self, target, velocity_x, velocity_y):
        raise abstract('boolean android.view.ViewParent.onNestedPreFling(android.view.View, float, float)')

    def onNestedPrePerformAccessibilityAction(self, target, action, arguments):
        raise abstract('boolean android.view.ViewParent.onNestedPrePerformAccessibilityAction(android.view.View, int, android.os.Bundle)')

    def onDescendantInvalidated(self, child, target):
        if self.getParent() is not None:
            self.getParent().onDescendantInvalidated(child, target)

    def onDescendantUnbufferedRequested(self):
        if self.getParent() is not None:
            self.getParent().onDescendantUnbufferedRequested()

    def subtractObscuredTouchableRegion(self, touchable_region, view):
        return False

    def getChildLocalHitRegion(self, child, region, matrix, is_hover):
        region.setEmpty()
        return False


@java_interface('android.view.ViewManager')
class ViewManager(JavaObject):
    def addView(self, view, params):
        raise abstract('void android.view.ViewManager.addView(android.view.View, android.view.ViewGroup$LayoutParams)')

    def updateViewLayout(self, view, params):
        raise abstract('void android.view.ViewManager.updateViewLayout(android.view.View, android.view.ViewGroup$LayoutParams)')

    def removeView(self, view):
        raise abstract('void android.view.ViewManager.removeView(android.view.View)')


def _listener(java_name, method, signature):
    def invoke(self, *arguments):
        raise abstract(signature)
    invoke.__name__ = method
    cls = type(java_name.rpartition('$')[2], (JavaObject,), {method: invoke})
    return java_interface(java_name)(cls)


OnClickListener = _listener('android.view.View$OnClickListener', 'onClick', 'void android.view.View$OnClickListener.onClick(android.view.View)')
OnContextClickListener = _listener('android.view.View$OnContextClickListener', 'onContextClick',
                                   'boolean android.view.View$OnContextClickListener.onContextClick(android.view.View)')
OnTouchListener = _listener('android.view.View$OnTouchListener', 'onTouch',
                            'boolean android.view.View$OnTouchListener.onTouch(android.view.View, android.view.MotionEvent)')
OnKeyListener = _listener('android.view.View$OnKeyListener', 'onKey',
                          'boolean android.view.View$OnKeyListener.onKey(android.view.View, int, android.view.KeyEvent)')
OnHoverListener = _listener('android.view.View$OnHoverListener', 'onHover',
                            'boolean android.view.View$OnHoverListener.onHover(android.view.View, android.view.MotionEvent)')
OnGenericMotionListener = _listener('android.view.View$OnGenericMotionListener', 'onGenericMotion',
                                    'boolean android.view.View$OnGenericMotionListener.onGenericMotion(android.view.View, android.view.MotionEvent)')
OnFocusChangeListener = _listener('android.view.View$OnFocusChangeListener', 'onFocusChange',
                                  'void android.view.View$OnFocusChangeListener.onFocusChange(android.view.View, boolean)')
OnCreateContextMenuListener = _listener('android.view.View$OnCreateContextMenuListener', 'onCreateContextMenu',
                                        'void android.view.View$OnCreateContextMenuListener.onCreateContextMenu(android.view.ContextMenu, '
                                        'android.view.View, android.view.ContextMenu$ContextMenuInfo)')
OnSystemUiVisibilityChangeListener = _listener('android.view.View$OnSystemUiVisibilityChangeListener', 'onSystemUiVisibilityChange',
                                               'void android.view.View$OnSystemUiVisibilityChangeListener.onSystemUiVisibilityChange(int)')
OnScrollChangeListener = _listener('android.view.View$OnScrollChangeListener', 'onScrollChange',
                                   'void android.view.View$OnScrollChangeListener.onScrollChange(android.view.View, int, int, int, int)')
OnLayoutChangeListener = _listener('android.view.View$OnLayoutChangeListener', 'onLayoutChange',
                                   'void android.view.View$OnLayoutChangeListener.onLayoutChange(android.view.View, int, int, int, int, int, int, int, int)')
OnUnhandledKeyEventListener = _listener('android.view.View$OnUnhandledKeyEventListener', 'onUnhandledKeyEvent',
                                        'boolean android.view.View$OnUnhandledKeyEventListener.onUnhandledKeyEvent(android.view.View, android.view.KeyEvent)')


@java_interface('android.view.View$OnLongClickListener')
class OnLongClickListener(JavaObject):
    def onLongClick(self, view):
        raise abstract('boolean android.view.View$OnLongClickListener.onLongClick(android.view.View)')

    def onLongClickUseDefaultHapticFeedback(self, view):
        return True


@java_interface('android.view.View$OnAttachStateChangeListener')
class OnAttachStateChangeListener(JavaObject):
    def onViewAttachedToWindow(self, view):
        raise abstract('void android.view.View$OnAttachStateChangeListener.onViewAttachedToWindow(android.view.View)')

    def onViewDetachedFromWindow(self, view):
        raise abstract('void android.view.View$OnAttachStateChangeListener.onViewDetachedFromWindow(android.view.View)')


def _long_click_haptics(listener, view):
    if isinstance(listener, OnLongClickListener):
        return bool(listener.onLongClickUseDefaultHapticFeedback(view))
    return True


class _ListenerInfo(object):
    def __init__(self):
        self.mOnFocusChangeListener = None
        self.mOnLayoutChangeListeners = None
        self.mOnScrollChangeListener = None
        self.mOnAttachStateChangeListeners = None
        self.mOnClickListener = None
        self.mOnLongClickListener = None
        self.mOnContextClickListener = None
        self.mOnCreateContextMenuListener = None
        self.mOnKeyListener = None
        self.mOnTouchListener = None
        self.mOnHoverListener = None
        self.mOnGenericMotionListener = None
        self.mOnDragListener = None
        self.mOnSystemUiVisibilityChangeListener = None
        self.mOnApplyWindowInsetsListener = None
        self.mUnhandledKeyListeners = None


class _TransformationInfo(object):
    def __init__(self):
        self.mMatrix = Matrix()
        self.mInverseMatrix = None
        self.mAlpha = _f(1.0)
        self.mTransitionAlpha = _f(1.0)


class _TintInfo(object):
    def __init__(self):
        self.mTintList = None
        self.mBlendMode = None
        self.mHasTintMode = False
        self.mHasTintList = False


class _ForegroundInfo(object):
    def __init__(self):
        self.mDrawable = None
        self.mTintInfo = None
        self.mGravity = Gravity.FILL
        self.mInsidePadding = True
        self.mBoundsChanged = True
        self.mSelfBounds = Rect()
        self.mOverlayBounds = Rect()


class _ScrollabilityCache(Runnable):
    OFF = 0
    ON = 1
    FADING = 2
    NOT_DRAGGING = 0
    DRAGGING_VERTICAL_SCROLL_BAR = 1
    DRAGGING_HORIZONTAL_SCROLL_BAR = 2

    def __init__(self, configuration, host):
        from onegram.emulation.android_graphics_color import PorterDuff, PorterDuffXfermode
        from onegram.emulation.android_graphics_paint import Paint
        from onegram.emulation.android_graphics_shader import LinearGradient, TileMode
        from onegram.emulation.android_widget_scrollbar import Interpolator
        self.fadingEdgeLength = configuration.getScaledFadingEdgeLength()
        self.scrollBarSize = configuration.getScaledScrollBarSize()
        self.scrollBarMinTouchTarget = configuration.getScaledMinScrollbarTouchTarget()
        self.scrollBarDefaultDelayBeforeFade = ViewConfiguration.getScrollDefaultDelay()
        self.scrollBarFadeDuration = ViewConfiguration.getScrollBarFadeDuration()
        self.fadeScrollBars = True
        self.scrollBar = None
        self.interpolatorValues = None
        self.host = host
        self.paint = Paint()
        self.matrix = Matrix()
        self._linear_gradient = LinearGradient
        self._tile_clamp = TileMode.CLAMP
        self._dst_out = PorterDuffXfermode(PorterDuff.Mode.DST_OUT)
        self.shader = LinearGradient(0.0, 0.0, 0.0, 1.0, _i32(0xFF000000), 0, TileMode.CLAMP)
        self.paint.setShader(self.shader)
        self.paint.setXfermode(self._dst_out)
        self.scrollBarInterpolator = Interpolator(1, 2)
        self.fadeStartTime = 0
        self.state = _ScrollabilityCache.OFF
        self.mLastColor = 0
        self.mScrollBarBounds = Rect()
        self.mScrollBarTouchBounds = Rect()
        self.mScrollBarDraggingState = _ScrollabilityCache.NOT_DRAGGING
        self.mScrollBarDraggingPos = _f(0.0)

    def setFadeColor(self, color):
        if color != self.mLastColor:
            self.mLastColor = color
            if color != 0:
                self.shader = self._linear_gradient(0.0, 0.0, 0.0, 1.0, _i32(color | 0xFF000000), color & 0x00FFFFFF, self._tile_clamp)
                self.paint.setShader(self.shader)
                self.paint.setXfermode(None)
            else:
                self.shader = self._linear_gradient(0.0, 0.0, 0.0, 1.0, _i32(0xFF000000), 0, self._tile_clamp)
                self.paint.setShader(self.shader)
                self.paint.setXfermode(self._dst_out)

    def run(self):
        from onegram.emulation.android_view_animation import AnimationUtils
        now = AnimationUtils.currentAnimationTimeMillis()
        if now >= self.fadeStartTime:
            next_frame = int(now)
            interpolator = self.scrollBarInterpolator
            interpolator.setKeyFrame(0, next_frame, [255.0])
            next_frame += self.scrollBarFadeDuration
            interpolator.setKeyFrame(1, next_frame, [0.0])
            self.state = _ScrollabilityCache.FADING
            self.host.invalidate(True)


class _HandlerAction(object):
    __slots__ = ('action', 'delay')

    def __init__(self, action, delay):
        self.action = action
        self.delay = delay

    def matches(self, other):
        return (other is None and self.action is None) or (self.action is not None and (self.action is other or jcollections.jequals(self.action, other)))


@java_class('android.view.HandlerActionQueue')
class HandlerActionQueue(JavaObject):
    def __init__(self):
        self._lock = threading.Lock()
        self.mActions = []

    def post(self, action):
        self.postDelayed(action, 0)

    def postDelayed(self, action, delay):
        with self._lock:
            self.mActions.append(_HandlerAction(action, int(delay)))

    def removeCallbacks(self, action):
        with self._lock:
            self.mActions = [item for item in self.mActions if not item.matches(action)]

    def executeActions(self, handler):
        with self._lock:
            actions = self.mActions
            self.mActions = []
        for item in actions:
            handler.postDelayed(item.action, item.delay)

    def size(self):
        return len(self.mActions)

    def getRunnable(self, index):
        if index >= len(self.mActions):
            raise _exc('java.lang.IndexOutOfBoundsException')
        return self.mActions[index].action

    def getDelay(self, index):
        if index >= len(self.mActions):
            raise _exc('java.lang.IndexOutOfBoundsException')
        return self.mActions[index].delay


class _AbsSavedStateCreator(Parcelable.Creator):
    def createFromParcel(self, source, *loader):
        if source.readParcelable(loader[0] if loader else None) is not None:
            raise _exc('java.lang.IllegalStateException', 'superState must be null')
        return AbsSavedState.EMPTY_STATE

    def newArray(self, size):
        return jvm.array_type('android.view.AbsSavedState')([None] * int(size))


@java_class('android.view.AbsSavedState')
class AbsSavedState(Parcelable):
    EMPTY_STATE = None

    def __init__(self, *arguments):
        if not arguments:
            self.mSuperState = None
            return
        source = arguments[0]
        if source is None:
            raise _exc('java.lang.IllegalArgumentException', 'superState must not be null')
        if isinstance(source, Parcelable):
            self.mSuperState = source if source is not AbsSavedState.EMPTY_STATE else None
            return
        loader = arguments[1] if len(arguments) > 1 else None
        state = source.readParcelable(loader)
        self.mSuperState = state if state is not None else AbsSavedState.EMPTY_STATE

    def getSuperState(self):
        return self.mSuperState

    def describeContents(self):
        return 0

    def writeToParcel(self, destination, flags):
        destination.writeParcelable(self.mSuperState, flags)


class _EmptyState(AbsSavedState):
    pass


AbsSavedState.EMPTY_STATE = _EmptyState()
AbsSavedState.CREATOR = _AbsSavedStateCreator()


class _BaseSavedStateCreator(Parcelable.Creator):
    def createFromParcel(self, source, *loader):
        return BaseSavedState(source, *loader)

    def newArray(self, size):
        return jvm.array_type('android.view.View$BaseSavedState')([None] * int(size))


@java_class('android.view.View$BaseSavedState')
class BaseSavedState(AbsSavedState):
    START_ACTIVITY_REQUESTED_WHO_SAVED = 0b1
    IS_AUTOFILLED = 0b10
    AUTOFILL_ID = 0b100

    def __init__(self, source, *loader):
        AbsSavedState.__init__(self, source, *loader)
        self.mSavedData = 0
        self.mStartActivityRequestWhoSaved = None
        self.mIsAutofilled = False
        self.mHideHighlight = False
        self.mAutofillViewId = 0
        if not isinstance(source, Parcelable):
            self.mSavedData = source.readInt()
            self.mStartActivityRequestWhoSaved = source.readString()
            self.mIsAutofilled = bool(source.readBoolean())
            self.mHideHighlight = bool(source.readBoolean())
            self.mAutofillViewId = source.readInt()

    def writeToParcel(self, destination, flags):
        AbsSavedState.writeToParcel(self, destination, flags)
        destination.writeInt(self.mSavedData)
        destination.writeString(self.mStartActivityRequestWhoSaved)
        destination.writeBoolean(self.mIsAutofilled)
        destination.writeBoolean(self.mHideHighlight)
        destination.writeInt(self.mAutofillViewId)


BaseSavedState.CREATOR = _BaseSavedStateCreator()
BaseSavedState.EMPTY_STATE = AbsSavedState.EMPTY_STATE


@java_class('android.view.TouchDelegate')
class TouchDelegate(JavaObject):
    ABOVE = 1
    BELOW = 2
    TO_LEFT = 4
    TO_RIGHT = 8

    def __init__(self, bounds, delegate_view):
        self.mBounds = bounds
        self.mSlop = ViewConfiguration.get(delegate_view.getContext()).getScaledTouchSlop()
        self.mSlopBounds = Rect(bounds)
        self.mSlopBounds.inset(-self.mSlop, -self.mSlop)
        self.mDelegateView = delegate_view
        self.mDelegateTargeted = False

    def onTouchEvent(self, event):
        x = _trunc(event.getX())
        y = _trunc(event.getY())
        send_to_delegate = False
        hit = True
        handled = False
        action = event.getActionMasked()
        if action == MotionEvent.ACTION_DOWN:
            self.mDelegateTargeted = self.mBounds.contains(x, y)
            send_to_delegate = self.mDelegateTargeted
        elif action in (MotionEvent.ACTION_POINTER_DOWN, MotionEvent.ACTION_POINTER_UP, MotionEvent.ACTION_UP, MotionEvent.ACTION_MOVE):
            send_to_delegate = self.mDelegateTargeted
            if send_to_delegate and not self.mSlopBounds.contains(x, y):
                hit = False
        elif action == MotionEvent.ACTION_CANCEL:
            send_to_delegate = self.mDelegateTargeted
            self.mDelegateTargeted = False
        if send_to_delegate:
            if hit:
                event.setLocation(float(self.mDelegateView.getWidth() // 2), float(self.mDelegateView.getHeight() // 2))
            else:
                slop = self.mSlop
                event.setLocation(float(-(slop * 2)), float(-(slop * 2)))
            handled = self.mDelegateView.dispatchTouchEvent(event)
        return handled

    def onTouchExplorationHoverEvent(self, event):
        if self.mBounds is None:
            return False
        x = _trunc(event.getX())
        y = _trunc(event.getY())
        hit = True
        handled = False
        inbound = self.mBounds.contains(x, y)
        action = event.getActionMasked()
        if action == MotionEvent.ACTION_HOVER_ENTER:
            self.mDelegateTargeted = inbound
        elif action == MotionEvent.ACTION_HOVER_MOVE:
            if inbound:
                self.mDelegateTargeted = True
            elif self.mDelegateTargeted and not self.mSlopBounds.contains(x, y):
                hit = False
        elif action == MotionEvent.ACTION_HOVER_EXIT:
            self.mDelegateTargeted = True
        if self.mDelegateTargeted:
            if hit:
                event.setLocation(float(self.mDelegateView.getWidth() // 2), float(self.mDelegateView.getHeight() // 2))
            else:
                self.mDelegateTargeted = False
            handled = self.mDelegateView.dispatchHoverEvent(event)
        return handled


class _InvalidateInfo(object):
    __slots__ = ('target', 'left', 'top', 'right', 'bottom')

    def __init__(self):
        self.target = None
        self.left = self.top = self.right = self.bottom = 0

    @staticmethod
    def obtain():
        return _InvalidateInfo()

    def recycle(self):
        self.target = None
        self.left = self.top = self.right = self.bottom = 0


class AttachInfo(object):
    InvalidateInfo = _InvalidateInfo

    def __init__(self, display, view_root_impl, handler, root_callbacks, context):
        self.mDisplay = display
        self.mViewRootImpl = view_root_impl
        self.mHandler = handler
        self.mRootCallbacks = root_callbacks
        self.mTreeObserver = ViewTreeObserver(context)
        self.mWindowToken = view_root_impl
        self.mRootView = None
        self.mPanelParentWindowToken = None
        self.mHardwareAccelerated = False
        self.mHardwareAccelerationRequested = False
        self.mThreadedRenderer = None
        self.mPendingAnimatingRenderNodes = None
        self.mDisplayState = 2
        self.mApplicationScale = _f(1.0)
        self.mScalingRequired = False
        self.mWindowLeft = 0
        self.mWindowTop = 0
        self.mUse32BitDrawingCache = False
        self.mAlwaysConsumeSystemBars = False
        self.mHasNonEmptyGivenInternalInsets = False
        self.mHasWindowFocus = False
        self.mWindowVisibility = View.GONE
        self.mDrawingTime = 0
        self.mInTouchMode = True
        self.mUnbufferedDispatchRequested = False
        self.mRecomputeGlobalAttributes = False
        self.mForceReportNewAttributes = False
        self.mKeepScreenOn = False
        self.mSystemUiVisibility = 0
        self.mDisabledSystemUiVisibility = 0
        self.mHasSystemUiListeners = False
        self.mViewVisibilityChanged = False
        self.mViewScrollChanged = False
        self.mHandlingPointerEvent = False
        self.mTransparentLocation = [0, 0]
        self.mInvalidateChildLocation = [0, 0]
        self.mTmpLocation = [0, 0]
        self.mTmpTransformLocation = [0.0, 0.0]
        self.mTmpInvalRect = Rect()
        self.mTmpTransformRect = RectF()
        self.mTmpTransformRect1 = RectF()
        self.mTmpRectList = []
        self.mTmpMatrix = Matrix()
        self.mTmpOutline = Outline()
        self.mPoint = Point()
        self.mCanvas = None
        self.mScrollContainers = []
        from onegram.emulation.android_view_input import DispatcherState
        self.mKeyDispatchState = DispatcherState()
        self.mGivenInternalInsets = ViewTreeObserver.InternalInsetsInfo()
        self.mContentInsets = Rect()
        self.mVisibleInsets = Rect()
        self.mStableInsets = Rect()
        self.mViewRequestingLayout = None
        self.mContentOnApplyWindowInsetsListener = None
        self.mTooltipHost = None
        self.mAccessibilityFocusDrawable = None


class _CheckForLongPress(Runnable):
    def __init__(self, view):
        self._view = view
        self.mOriginalWindowAttachCount = 0
        self.mX = _f(0.0)
        self.mY = _f(0.0)
        self.mOriginalPressedState = False
        self.mClassification = 0

    def run(self):
        view = self._view
        if self.mOriginalPressedState == view.isPressed() and view.mParent is not None and self.mOriginalWindowAttachCount == view.mWindowAttachCount:
            if view.performLongClick(self.mX, self.mY):
                view.mHasPerformedLongPress = True

    def setAnchor(self, x, y):
        self.mX = _f(x)
        self.mY = _f(y)

    def rememberWindowAttachCount(self):
        self.mOriginalWindowAttachCount = self._view.mWindowAttachCount

    def rememberPressedState(self):
        self.mOriginalPressedState = self._view.isPressed()

    def setClassification(self, classification):
        self.mClassification = classification


class _CheckForTap(Runnable):
    def __init__(self, view):
        self._view = view
        self.x = _f(0.0)
        self.y = _f(0.0)

    def run(self):
        view = self._view
        view.mPrivateFlags &= ~View.PFLAG_PREPRESSED
        view._set_pressed(True, self.x, self.y)
        delay = ViewConfiguration.getLongPressTimeout() - ViewConfiguration.getTapTimeout()
        view._check_for_long_click(delay, self.x, self.y, 0)


class _PerformClick(Runnable):
    def __init__(self, view):
        self._view = view

    def run(self):
        self._view._perform_click_internal()


class _UnsetPressedState(Runnable):
    def __init__(self, view):
        self._view = view

    def run(self):
        self._view.setPressed(False)


_next_generated_id = [1]
_generated_id_lock = threading.Lock()
_compat = {}


@java_class('android.view.View')
class View(DrawableCallback, KeyEventCallback):
    VIEW_LOG_TAG = 'View'
    NO_ID = -1
    LAST_APP_AUTOFILL_ID = 2147483647 // 2
    NOT_FOCUSABLE = 0x00000000
    FOCUSABLE = 0x00000001
    FOCUSABLE_AUTO = 0x00000010
    FOCUSABLE_MASK = 0x00000011
    FITS_SYSTEM_WINDOWS = 0x00000002
    VISIBLE = 0x00000000
    INVISIBLE = 0x00000004
    GONE = 0x00000008
    VISIBILITY_MASK = 0x0000000C
    ENABLED = 0x00000000
    DISABLED = 0x00000020
    ENABLED_MASK = 0x00000020
    WILL_NOT_DRAW = 0x00000080
    DRAW_MASK = 0x00000080
    SCROLLBARS_NONE = 0x00000000
    SCROLLBARS_HORIZONTAL = 0x00000100
    SCROLLBARS_VERTICAL = 0x00000200
    SCROLLBARS_MASK = 0x00000300
    FILTER_TOUCHES_WHEN_OBSCURED = 0x00000400
    OPTIONAL_FITS_SYSTEM_WINDOWS = 0x00000800
    FADING_EDGE_NONE = 0x00000000
    FADING_EDGE_HORIZONTAL = 0x00001000
    FADING_EDGE_VERTICAL = 0x00002000
    FADING_EDGE_MASK = 0x00003000
    CLICKABLE = 0x00004000
    DRAWING_CACHE_ENABLED = 0x00008000
    SAVE_DISABLED = 0x000010000
    SAVE_DISABLED_MASK = 0x000010000
    WILL_NOT_CACHE_DRAWING = 0x000020000
    FOCUSABLE_IN_TOUCH_MODE = 0x00040000
    DRAWING_CACHE_QUALITY_LOW = 0x00080000
    DRAWING_CACHE_QUALITY_HIGH = 0x00100000
    DRAWING_CACHE_QUALITY_AUTO = 0x00000000
    DRAWING_CACHE_QUALITY_MASK = 0x00180000
    LONG_CLICKABLE = 0x00200000
    DUPLICATE_PARENT_STATE = 0x00400000
    CONTEXT_CLICKABLE = 0x00800000
    SCROLLBARS_INSIDE_OVERLAY = 0
    SCROLLBARS_INSIDE_INSET = 0x01000000
    SCROLLBARS_OUTSIDE_OVERLAY = 0x02000000
    SCROLLBARS_OUTSIDE_INSET = 0x03000000
    SCROLLBARS_INSET_MASK = 0x01000000
    SCROLLBARS_OUTSIDE_MASK = 0x02000000
    SCROLLBARS_STYLE_MASK = 0x03000000
    KEEP_SCREEN_ON = 0x04000000
    SOUND_EFFECTS_ENABLED = 0x08000000
    HAPTIC_FEEDBACK_ENABLED = 0x10000000
    PARENT_SAVE_DISABLED = 0x20000000
    PARENT_SAVE_DISABLED_MASK = 0x20000000
    TOOLTIP = 0x40000000
    FOCUSABLES_ALL = 0x00000000
    FOCUSABLES_TOUCH_MODE = 0x00000001
    FOCUS_BACKWARD = 0x00000001
    FOCUS_FORWARD = 0x00000002
    FOCUS_LEFT = 0x00000011
    FOCUS_UP = 0x00000021
    FOCUS_RIGHT = 0x00000042
    FOCUS_DOWN = 0x00000082
    MEASURED_SIZE_MASK = 0x00ffffff
    MEASURED_STATE_MASK = -16777216
    MEASURED_HEIGHT_STATE_SHIFT = 16
    MEASURED_STATE_TOO_SMALL = 0x01000000
    PFLAG_WANTS_FOCUS = 0x00000001
    PFLAG_FOCUSED = 0x00000002
    PFLAG_SELECTED = 0x00000004
    PFLAG_IS_ROOT_NAMESPACE = 0x00000008
    PFLAG_HAS_BOUNDS = 0x00000010
    PFLAG_DRAWN = 0x00000020
    PFLAG_DRAW_ANIMATION = 0x00000040
    PFLAG_SKIP_DRAW = 0x00000080
    PFLAG_REQUEST_TRANSPARENT_REGIONS = 0x00000200
    PFLAG_DRAWABLE_STATE_DIRTY = 0x00000400
    PFLAG_MEASURED_DIMENSION_SET = 0x00000800
    PFLAG_FORCE_LAYOUT = 0x00001000
    PFLAG_LAYOUT_REQUIRED = 0x00002000
    PFLAG_PRESSED = 0x00004000
    PFLAG_DRAWING_CACHE_VALID = 0x00008000
    PFLAG_ANIMATION_STARTED = 0x00010000
    PFLAG_SAVE_STATE_CALLED = 0x00020000
    PFLAG_ALPHA_SET = 0x00040000
    PFLAG_SCROLL_CONTAINER = 0x00080000
    PFLAG_SCROLL_CONTAINER_ADDED = 0x00100000
    PFLAG_DIRTY = 0x00200000
    PFLAG_DIRTY_MASK = 0x00200000
    PFLAG_OPAQUE_BACKGROUND = 0x00800000
    PFLAG_OPAQUE_SCROLLBARS = 0x01000000
    PFLAG_OPAQUE_MASK = 0x01800000
    PFLAG_PREPRESSED = 0x02000000
    PFLAG_CANCEL_NEXT_UP_EVENT = 0x04000000
    PFLAG_AWAKEN_SCROLL_BARS_ON_ATTACH = 0x08000000
    PFLAG_HOVERED = 0x10000000
    PFLAG_NOTIFY_AUTOFILL_MANAGER_ON_CLICK = 0x20000000
    PFLAG_ACTIVATED = 0x40000000
    PFLAG_INVALIDATED = 0x80000000
    PFLAG2_DRAG_CAN_ACCEPT = 0x00000001
    PFLAG2_DRAG_HOVERED = 0x00000002
    LAYOUT_DIRECTION_UNDEFINED = -1
    LAYOUT_DIRECTION_LTR = 0
    LAYOUT_DIRECTION_RTL = 1
    LAYOUT_DIRECTION_INHERIT = 2
    LAYOUT_DIRECTION_LOCALE = 3
    PFLAG2_LAYOUT_DIRECTION_MASK_SHIFT = 2
    PFLAG2_LAYOUT_DIRECTION_MASK = 0x00000003 << 2
    PFLAG2_LAYOUT_DIRECTION_RESOLVED_RTL = 4 << 2
    PFLAG2_LAYOUT_DIRECTION_RESOLVED = 8 << 2
    PFLAG2_LAYOUT_DIRECTION_RESOLVED_MASK = 0x0000000C << 2
    LAYOUT_DIRECTION_DEFAULT = 2
    LAYOUT_DIRECTION_RESOLVED_DEFAULT = 0
    TEXT_DIRECTION_INHERIT = 0
    TEXT_DIRECTION_FIRST_STRONG = 1
    TEXT_DIRECTION_ANY_RTL = 2
    TEXT_DIRECTION_LTR = 3
    TEXT_DIRECTION_RTL = 4
    TEXT_DIRECTION_LOCALE = 5
    TEXT_DIRECTION_FIRST_STRONG_LTR = 6
    TEXT_DIRECTION_FIRST_STRONG_RTL = 7
    TEXT_DIRECTION_DEFAULT = 0
    TEXT_DIRECTION_RESOLVED_DEFAULT = 1
    PFLAG2_TEXT_DIRECTION_MASK_SHIFT = 6
    PFLAG2_TEXT_DIRECTION_MASK = 0x00000007 << 6
    PFLAG2_TEXT_DIRECTION_RESOLVED = 0x00000008 << 6
    PFLAG2_TEXT_DIRECTION_RESOLVED_MASK_SHIFT = 10
    PFLAG2_TEXT_DIRECTION_RESOLVED_MASK = 0x00000007 << 10
    PFLAG2_TEXT_DIRECTION_RESOLVED_DEFAULT = 1 << 10
    TEXT_ALIGNMENT_INHERIT = 0
    TEXT_ALIGNMENT_GRAVITY = 1
    TEXT_ALIGNMENT_TEXT_START = 2
    TEXT_ALIGNMENT_TEXT_END = 3
    TEXT_ALIGNMENT_CENTER = 4
    TEXT_ALIGNMENT_VIEW_START = 5
    TEXT_ALIGNMENT_VIEW_END = 6
    TEXT_ALIGNMENT_DEFAULT = 1
    TEXT_ALIGNMENT_RESOLVED_DEFAULT = 1
    PFLAG2_TEXT_ALIGNMENT_MASK_SHIFT = 13
    PFLAG2_TEXT_ALIGNMENT_MASK = 0x00000007 << 13
    PFLAG2_TEXT_ALIGNMENT_RESOLVED = 0x00000008 << 13
    PFLAG2_TEXT_ALIGNMENT_RESOLVED_MASK_SHIFT = 17
    PFLAG2_TEXT_ALIGNMENT_RESOLVED_MASK = 0x00000007 << 17
    PFLAG2_TEXT_ALIGNMENT_RESOLVED_DEFAULT = 1 << 17
    PFLAG2_IMPORTANT_FOR_ACCESSIBILITY_SHIFT = 20
    IMPORTANT_FOR_ACCESSIBILITY_AUTO = 0x00000000
    IMPORTANT_FOR_ACCESSIBILITY_YES = 0x00000001
    IMPORTANT_FOR_ACCESSIBILITY_NO = 0x00000002
    IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS = 0x00000004
    IMPORTANT_FOR_ACCESSIBILITY_DEFAULT = 0
    PFLAG2_IMPORTANT_FOR_ACCESSIBILITY_MASK = 0x00000007 << 20
    ACCESSIBILITY_LIVE_REGION_NONE = 0
    ACCESSIBILITY_LIVE_REGION_POLITE = 1
    ACCESSIBILITY_LIVE_REGION_ASSERTIVE = 2
    PFLAG2_ACCESSIBILITY_LIVE_REGION_SHIFT = 23
    PFLAG2_ACCESSIBILITY_LIVE_REGION_MASK = 0x00000003 << 23
    PFLAG2_ACCESSIBILITY_FOCUSED = 0x04000000
    PFLAG2_SUBTREE_ACCESSIBILITY_STATE_CHANGED = 0x08000000
    PFLAG2_VIEW_QUICK_REJECTED = 0x10000000
    PFLAG2_PADDING_RESOLVED = 0x20000000
    PFLAG2_DRAWABLE_RESOLVED = 0x40000000
    PFLAG2_HAS_TRANSIENT_STATE = 0x80000000
    ALL_RTL_PROPERTIES_RESOLVED = (8 << 2) | (0x00000008 << 6) | (0x00000008 << 13) | 0x20000000 | 0x40000000
    PFLAG3_VIEW_IS_ANIMATING_TRANSFORM = 0x1
    PFLAG3_VIEW_IS_ANIMATING_ALPHA = 0x2
    PFLAG3_IS_LAID_OUT = 0x4
    PFLAG3_MEASURE_NEEDED_BEFORE_LAYOUT = 0x8
    PFLAG3_CALLED_SUPER = 0x10
    PFLAG3_APPLYING_INSETS = 0x20
    PFLAG3_FITTING_SYSTEM_WINDOWS = 0x40
    PFLAG3_NESTED_SCROLLING_ENABLED = 0x80
    PFLAG3_SCROLL_INDICATOR_TOP = 0x0100
    PFLAG3_SCROLL_INDICATOR_BOTTOM = 0x0200
    PFLAG3_SCROLL_INDICATOR_LEFT = 0x0400
    PFLAG3_SCROLL_INDICATOR_RIGHT = 0x0800
    PFLAG3_SCROLL_INDICATOR_START = 0x1000
    PFLAG3_SCROLL_INDICATOR_END = 0x2000
    SCROLL_INDICATORS_NONE = 0x0000
    SCROLL_INDICATORS_PFLAG3_MASK = 0x3f00
    SCROLL_INDICATORS_TO_PFLAGS3_LSHIFT = 8
    SCROLL_INDICATOR_TOP = 0x01
    SCROLL_INDICATOR_BOTTOM = 0x02
    SCROLL_INDICATOR_LEFT = 0x04
    SCROLL_INDICATOR_RIGHT = 0x08
    SCROLL_INDICATOR_START = 0x10
    SCROLL_INDICATOR_END = 0x20
    PFLAG3_ASSIST_BLOCKED = 0x4000
    PFLAG3_CLUSTER = 0x8000
    PFLAG3_IS_AUTOFILLED = 0x10000
    PFLAG3_FINGER_DOWN = 0x20000
    PFLAG3_FOCUSED_BY_DEFAULT = 0x40000
    PFLAG3_OVERLAPPING_RENDERING_FORCED_VALUE = 0x800000
    PFLAG3_HAS_OVERLAPPING_RENDERING_FORCED = 0x1000000
    PFLAG3_TEMPORARY_DETACH = 0x2000000
    PFLAG3_NO_REVEAL_ON_FOCUS = 0x4000000
    PFLAG3_SCREEN_READER_FOCUSABLE = 0x10000000
    PFLAG3_AGGREGATED_VISIBLE = 0x20000000
    PFLAG3_ACCESSIBILITY_HEADING = 0x80000000
    PFLAG4_FRAMEWORK_OPTIONAL_FITS_SYSTEM_WINDOWS = 0x000000100
    PFLAG4_ALLOW_CLICK_WHEN_DISABLED = 0x000001000
    PFLAG4_DETACHED = 0x000002000
    PFLAG4_AUTO_HANDWRITING_ENABLED = 0x000010000
    OVER_SCROLL_ALWAYS = 0
    OVER_SCROLL_IF_CONTENT_SCROLLS = 1
    OVER_SCROLL_NEVER = 2
    SYSTEM_UI_FLAG_VISIBLE = 0
    SYSTEM_UI_FLAG_LOW_PROFILE = 0x00000001
    SYSTEM_UI_FLAG_HIDE_NAVIGATION = 0x00000002
    SYSTEM_UI_FLAG_FULLSCREEN = 0x00000004
    SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR = 0x00000010
    SYSTEM_UI_FLAG_LAYOUT_STABLE = 0x00000100
    SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION = 0x00000200
    SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN = 0x00000400
    SYSTEM_UI_FLAG_IMMERSIVE = 0x00000800
    SYSTEM_UI_FLAG_IMMERSIVE_STICKY = 0x00001000
    SYSTEM_UI_FLAG_LIGHT_STATUS_BAR = 0x00002000
    STATUS_BAR_HIDDEN = 0x00000001
    STATUS_BAR_VISIBLE = 0
    PUBLIC_STATUS_BAR_VISIBILITY_MASK = 0x00003FF7
    SYSTEM_UI_CLEARABLE_FLAGS = 0x00000001 | 0x00000002 | 0x00000004
    SYSTEM_UI_LAYOUT_FLAGS = 0x00000200 | 0x00000400
    FIND_VIEWS_WITH_TEXT = 0x00000001
    FIND_VIEWS_WITH_CONTENT_DESCRIPTION = 0x00000002
    FIND_VIEWS_WITH_ACCESSIBILITY_NODE_PROVIDERS = 0x00000004
    SCREEN_STATE_OFF = 0x0
    SCREEN_STATE_ON = 0x1
    SCROLL_AXIS_NONE = 0
    SCROLL_AXIS_HORIZONTAL = 1
    SCROLL_AXIS_VERTICAL = 2
    UNDEFINED_PADDING = _INT_MIN
    SCROLLBAR_POSITION_DEFAULT = 0
    SCROLLBAR_POSITION_LEFT = 1
    SCROLLBAR_POSITION_RIGHT = 2
    LAYER_TYPE_NONE = 0
    LAYER_TYPE_SOFTWARE = 1
    LAYER_TYPE_HARDWARE = 2
    AUTOFILL_TYPE_NONE = 0
    AUTOFILL_TYPE_TEXT = 1
    AUTOFILL_TYPE_TOGGLE = 2
    AUTOFILL_TYPE_LIST = 3
    AUTOFILL_TYPE_DATE = 4
    IMPORTANT_FOR_AUTOFILL_AUTO = 0x0
    IMPORTANT_FOR_AUTOFILL_YES = 0x1
    IMPORTANT_FOR_AUTOFILL_NO = 0x2
    IMPORTANT_FOR_AUTOFILL_YES_EXCLUDE_DESCENDANTS = 0x4
    IMPORTANT_FOR_AUTOFILL_NO_EXCLUDE_DESCENDANTS = 0x8
    DRAG_FLAG_GLOBAL = 1 << 8
    DRAG_FLAG_GLOBAL_URI_READ = 1
    DRAG_FLAG_GLOBAL_URI_WRITE = 2
    DRAG_FLAG_GLOBAL_PERSISTABLE_URI_PERMISSION = 0x40
    DRAG_FLAG_GLOBAL_PREFIX_URI_PERMISSION = 0x80
    DRAG_FLAG_OPAQUE = 1 << 9
    DRAG_FLAG_ACCESSIBILITY_ACTION = 1 << 10

    MeasureSpec = MeasureSpec
    OnClickListener = OnClickListener
    OnLongClickListener = OnLongClickListener
    OnContextClickListener = OnContextClickListener
    OnTouchListener = OnTouchListener
    OnKeyListener = OnKeyListener
    OnHoverListener = OnHoverListener
    OnGenericMotionListener = OnGenericMotionListener
    OnFocusChangeListener = OnFocusChangeListener
    OnCreateContextMenuListener = OnCreateContextMenuListener
    OnSystemUiVisibilityChangeListener = OnSystemUiVisibilityChangeListener
    OnAttachStateChangeListener = OnAttachStateChangeListener
    OnApplyWindowInsetsListener = OnApplyWindowInsetsListener
    OnScrollChangeListener = OnScrollChangeListener
    OnLayoutChangeListener = OnLayoutChangeListener
    OnUnhandledKeyEventListener = OnUnhandledKeyEventListener
    BaseSavedState = BaseSavedState

    sThreadLocal = Rect()
    sUseZeroUnspecifiedMeasureSpec = False
    sAlwaysRemeasureExactly = False
    sIgnoreMeasureCache = False
    sBrokenInsetsDispatch = False
    sAlwaysAssignFocus = False
    sCanFocusZeroSized = False
    sHasFocusableExcludeAutoFocusable = False
    sUseDefaultFocusHighlight = False
    sCompatibilityDone = False
    sPreserveMarginParamsInLayoutParamConversion = False
    sThrowOnInvalidFloatProperties = False

    def __init__(self, context, *arguments):
        if len(arguments) > 3:
            raise _exc('java.lang.IllegalArgumentException', 'View(Context, AttributeSet, int, int) takes at most four arguments')
        self.mContext = context
        self.mResources = context.getResources() if context is not None else None
        self.mViewFlags = View.SOUND_EFFECTS_ENABLED | View.HAPTIC_FEEDBACK_ENABLED | View.FOCUSABLE_AUTO
        self.mPrivateFlags = 0
        self.mPrivateFlags2 = ((View.LAYOUT_DIRECTION_DEFAULT << View.PFLAG2_LAYOUT_DIRECTION_MASK_SHIFT)
                               | (View.TEXT_DIRECTION_DEFAULT << View.PFLAG2_TEXT_DIRECTION_MASK_SHIFT)
                               | View.PFLAG2_TEXT_DIRECTION_RESOLVED_DEFAULT
                               | (View.TEXT_ALIGNMENT_DEFAULT << View.PFLAG2_TEXT_ALIGNMENT_MASK_SHIFT)
                               | View.PFLAG2_TEXT_ALIGNMENT_RESOLVED_DEFAULT
                               | (View.IMPORTANT_FOR_ACCESSIBILITY_DEFAULT << View.PFLAG2_IMPORTANT_FOR_ACCESSIBILITY_SHIFT))
        self.mPrivateFlags3 = 0
        self.mPrivateFlags4 = View.PFLAG4_AUTO_HANDWRITING_ENABLED
        configuration = ViewConfiguration.get(context)
        self.mTouchSlop = configuration.getScaledTouchSlop()
        self.mAmbiguousGestureMultiplier = configuration.getScaledAmbiguousGestureMultiplier()
        self.mID = View.NO_ID
        self.mTag = None
        self.mKeyedTags = None
        self.mParent = None
        self.mAttachInfo = None
        self.mLayoutParams = None
        self.mLeft = self.mTop = self.mRight = self.mBottom = 0
        self.mScrollX = self.mScrollY = 0
        self.mPaddingLeft = self.mPaddingTop = self.mPaddingRight = self.mPaddingBottom = 0
        self.mUserPaddingLeft = self.mUserPaddingRight = self.mUserPaddingBottom = 0
        self.mUserPaddingLeftInitial = self.mUserPaddingRightInitial = 0
        self.mUserPaddingStart = View.UNDEFINED_PADDING
        self.mUserPaddingEnd = View.UNDEFINED_PADDING
        self.mLeftPaddingDefined = False
        self.mRightPaddingDefined = False
        self.mLayoutInsets = None
        self.mMeasuredWidth = self.mMeasuredHeight = 0
        self.mOldWidthMeasureSpec = self.mOldHeightMeasureSpec = _INT_MIN
        self.mMeasureCache = None
        self.mMinWidth = self.mMinHeight = 0
        self.mBackground = None
        self.mBackgroundResource = 0
        self.mBackgroundSizeChanged = False
        self.mBackgroundTint = None
        self.mBackgroundRenderNode = None
        self.mForegroundInfo = None
        self.mDefaultFocusHighlight = None
        self.mDefaultFocusHighlightCache = None
        self.mDefaultFocusHighlightSizeChanged = False
        self.mDefaultFocusHighlightEnabled = True
        self.mDrawableState = None
        self.mStateListAnimator = None
        self.mListenerInfo = None
        self.mTransformationInfo = None
        self.mScrollCache = None
        self.mScrollIndicatorDrawable = None
        self.mVerticalScrollbarPosition = View.SCROLLBAR_POSITION_DEFAULT
        self.mOverScrollMode = View.OVER_SCROLL_IF_CONTENT_SCROLLS
        self.mOutlineProvider = ViewOutlineProvider.BACKGROUND
        self.mClipBounds = None
        self.mLayerType = View.LAYER_TYPE_NONE
        self.mLayerPaint = None
        self.mDrawingCache = None
        self.mUnscaledDrawingCache = None
        self.mDrawingCacheBackgroundColor = 0
        self.mCachingFailed = False
        self.mRecreateDisplayList = False
        self.mLastIsOpaque = False
        self.mCurrentAnimation = None
        self.mOverlay = None
        self.mGhostView = None
        self.mWindowAttachCount = 0
        self.mFloatingTreeObserver = None
        self.mRunQueue = None
        self.mTouchDelegate = None
        self.mPendingCheckForLongPress = None
        self.mPendingCheckForTap = None
        self.mPerformClick = None
        self.mUnsetPressedState = None
        self.mHasPerformedLongPress = False
        self.mInContextButtonPress = False
        self.mIgnoreNextUpEvent = False
        self.mLongClickX = _f(float('nan'))
        self.mLongClickY = _f(float('nan'))
        self.mTransientStateCount = 0
        self.mSystemUiVisibility = 0
        self.mNestedScrollingParent = None
        self.mTempNestedScrollConsumed = None
        self.mContentDescription = None
        self.mNextFocusLeftId = self.mNextFocusRightId = self.mNextFocusUpId = self.mNextFocusDownId = View.NO_ID
        self.mNextFocusForwardId = self.mNextClusterForwardId = View.NO_ID
        self.mLabelForId = View.NO_ID
        self.mTransitionName = None
        self.mAnimator = None
        self.mRenderNode = RenderNode(class_name(self))
        if not View.sCompatibilityDone and context is not None:
            target = _target_sdk(context)
            View.sIgnoreMeasureCache = target < 19
            View.sUseZeroUnspecifiedMeasureSpec = target < 23
            View.sAlwaysRemeasureExactly = target <= 23
            View.sBrokenInsetsDispatch = target < 30
            View.sAlwaysAssignFocus = target < 28
            View.sCanFocusZeroSized = target < 28
            View.sHasFocusableExcludeAutoFocusable = target < 26
            View.sThrowOnInvalidFloatProperties = target >= 28
            View.sPreserveMarginParamsInLayoutParamConversion = target >= 24
            View.sCompatibilityDone = True
        self.setOverScrollMode(View.OVER_SCROLL_IF_CONTENT_SCROLLS)
        if arguments:
            self.internalSetPadding(self.mUserPaddingLeftInitial, self.mPaddingTop, self.mUserPaddingRightInitial, self.mPaddingBottom)
            self.computeOpaqueFlags()

    def toString(self):
        flags = self.mViewFlags
        private = self.mPrivateFlags
        out = [self.getClass().getName(), '{', '%x' % (id(self) & 0x7fffffff), ' ']
        visibility = flags & View.VISIBILITY_MASK
        out.append({View.VISIBLE: 'V', View.INVISIBLE: 'I', View.GONE: 'G'}.get(visibility, '.'))
        out.append('F' if (flags & View.FOCUSABLE) == View.FOCUSABLE else '.')
        out.append('E' if (flags & View.ENABLED_MASK) == View.ENABLED else '.')
        out.append('.' if (flags & View.DRAW_MASK) == View.WILL_NOT_DRAW else 'D')
        out.append('H' if flags & View.SCROLLBARS_HORIZONTAL else '.')
        out.append('V' if flags & View.SCROLLBARS_VERTICAL else '.')
        out.append('C' if flags & View.CLICKABLE else '.')
        out.append('L' if flags & View.LONG_CLICKABLE else '.')
        out.append('X' if flags & View.CONTEXT_CLICKABLE else '.')
        out.append(' ')
        out.append('R' if private & View.PFLAG_IS_ROOT_NAMESPACE else '.')
        out.append('F' if private & View.PFLAG_FOCUSED else '.')
        out.append('S' if private & View.PFLAG_SELECTED else '.')
        if private & View.PFLAG_PREPRESSED:
            out.append('p')
        else:
            out.append('P' if private & View.PFLAG_PRESSED else '.')
        out.append('H' if private & View.PFLAG_HOVERED else '.')
        out.append('A' if private & View.PFLAG_ACTIVATED else '.')
        out.append('I' if private & View.PFLAG_INVALIDATED else '.')
        out.append('D' if private & View.PFLAG_DIRTY_MASK else '.')
        out.append(' %d,%d-%d,%d' % (self.mLeft, self.mTop, self.mRight, self.mBottom))
        out.append(self._append_id())
        out.append('}')
        return ''.join(out)

    def _append_id(self):
        identifier = self.getId()
        if identifier == View.NO_ID:
            return ''
        text = ' #%x' % (identifier & 0xffffffff)
        resources = self.mResources
        if identifier > 0 and (identifier >> 24) != 0 and resources is not None:
            try:
                top = identifier & 0xff000000
                if top == 0x7f000000:
                    package = 'app'
                elif top == 0x01000000:
                    package = 'android'
                else:
                    package = resources.getResourcePackageName(identifier)
                text += ' %s:%s/%s' % (package, resources.getResourceTypeName(identifier), resources.getResourceEntryName(identifier))
            except Exception as error:
                if not _is_not_found(error):
                    raise
        return text

    def getContext(self):
        return self.mContext

    def getResources(self):
        return self.mResources

    def getId(self):
        return self.mID

    def setId(self, identifier):
        self.mID = int(identifier)
        if self.mID == View.NO_ID and self.mLabelForId != View.NO_ID:
            self.mID = View.generateViewId()

    @staticmethod
    def generateViewId():
        with _generated_id_lock:
            result = _next_generated_id[0]
            following = result + 1
            if following > 0x00FFFFFF:
                following = 1
            _next_generated_id[0] = following
            return result

    def setIsRootNamespace(self, is_root):
        if is_root:
            self.mPrivateFlags |= View.PFLAG_IS_ROOT_NAMESPACE
        else:
            self.mPrivateFlags &= ~View.PFLAG_IS_ROOT_NAMESPACE

    def isRootNamespace(self):
        return (self.mPrivateFlags & View.PFLAG_IS_ROOT_NAMESPACE) != 0

    def getUniqueDrawingId(self):
        return self.mRenderNode.getUniqueId()

    def getTag(self, *key):
        if not key:
            return self.mTag
        if self.mKeyedTags is not None:
            return self.mKeyedTags.get(int(key[0]))
        return None

    def setTag(self, *arguments):
        if len(arguments) == 1:
            self.mTag = arguments[0]
            return
        key, tag = int(arguments[0]), arguments[1]
        if ((key & 0xffffffff) >> 24) < 2:
            raise _exc('java.lang.IllegalArgumentException', 'The key must be an application-specific resource id.')
        self._set_keyed_tag(key, tag)

    def setTagInternal(self, key, tag):
        if ((int(key) & 0xffffffff) >> 24) != 0x1:
            raise _exc('java.lang.IllegalArgumentException', 'The key must be a framework-specific resource id.')
        self._set_keyed_tag(int(key), tag)

    def _set_keyed_tag(self, key, tag):
        if self.mKeyedTags is None:
            self.mKeyedTags = {}
        self.mKeyedTags[key] = tag

    def findViewTraversal(self, identifier):
        if identifier == self.mID:
            return self
        return None

    def findViewWithTagTraversal(self, tag):
        if tag is not None and jcollections.jequals(tag, self.mTag):
            return self
        return None

    def findViewByPredicateTraversal(self, predicate, child_to_skip):
        if jcollections._call(predicate, self, method='test'):
            return self
        return None

    def findViewById(self, identifier):
        if identifier == View.NO_ID:
            return None
        return self.findViewTraversal(int(identifier))

    def requireViewById(self, identifier):
        view = self.findViewById(identifier)
        if view is None:
            raise _exc('java.lang.IllegalArgumentException', 'ID does not reference a View inside this View')
        return view

    def findViewWithTag(self, tag):
        if tag is None:
            return None
        return self.findViewWithTagTraversal(tag)

    def findViewByPredicate(self, predicate):
        return self.findViewByPredicateTraversal(predicate, None)

    def findViewByPredicateInsideOut(self, start, predicate):
        child_to_skip = None
        while True:
            view = start.findViewByPredicateTraversal(predicate, child_to_skip)
            if view is not None or start is self:
                return view
            parent = start.getParent()
            if parent is None or not isinstance(parent, View):
                return None
            child_to_skip = start
            start = parent

    def getParent(self):
        return self.mParent

    def assignParent(self, parent):
        if self.mParent is None:
            self.mParent = parent
        elif parent is None:
            self.mParent = None
        else:
            raise _exc('java.lang.RuntimeException', 'view %s being added, but it already has a parent' % self.toString())

    def getRootView(self):
        if self.mAttachInfo is not None and self.mAttachInfo.mRootView is not None:
            return self.mAttachInfo.mRootView
        view = self
        while isinstance(view.mParent, View):
            view = view.mParent
        return view

    def getViewRootImpl(self):
        return self.mAttachInfo.mViewRootImpl if self.mAttachInfo is not None else None

    def getThreadedRenderer(self):
        return self.mAttachInfo.mThreadedRenderer if self.mAttachInfo is not None else None

    def getHandler(self):
        return self.mAttachInfo.mHandler if self.mAttachInfo is not None else None

    def getWindowToken(self):
        return self.mAttachInfo.mWindowToken if self.mAttachInfo is not None else None

    def getApplicationWindowToken(self):
        info = self.mAttachInfo
        if info is None:
            return None
        return info.mPanelParentWindowToken if info.mPanelParentWindowToken is not None else info.mWindowToken

    def getDisplay(self):
        return self.mAttachInfo.mDisplay if self.mAttachInfo is not None else None

    def getWindowAttachCount(self):
        return self.mWindowAttachCount

    def isAttachedToWindow(self):
        return self.mAttachInfo is not None

    def getViewTreeObserver(self):
        if self.mAttachInfo is not None:
            return self.mAttachInfo.mTreeObserver
        if self.mFloatingTreeObserver is None:
            self.mFloatingTreeObserver = ViewTreeObserver(self.mContext)
        return self.mFloatingTreeObserver

    def _listener_info(self):
        if self.mListenerInfo is None:
            self.mListenerInfo = _ListenerInfo()
        return self.mListenerInfo

    def getListenerInfo(self):
        return self._listener_info()

    def setOnScrollChangeListener(self, listener):
        self._listener_info().mOnScrollChangeListener = listener

    def setOnFocusChangeListener(self, listener):
        self._listener_info().mOnFocusChangeListener = listener

    def getOnFocusChangeListener(self):
        return self.mListenerInfo.mOnFocusChangeListener if self.mListenerInfo is not None else None

    def addOnLayoutChangeListener(self, listener):
        info = self._listener_info()
        if info.mOnLayoutChangeListeners is None:
            info.mOnLayoutChangeListeners = []
        if not any(item is listener for item in info.mOnLayoutChangeListeners):
            info.mOnLayoutChangeListeners.append(listener)

    def removeOnLayoutChangeListener(self, listener):
        info = self.mListenerInfo
        if info is None or info.mOnLayoutChangeListeners is None:
            return
        for index, item in enumerate(info.mOnLayoutChangeListeners):
            if item is listener:
                del info.mOnLayoutChangeListeners[index]
                return

    def addOnAttachStateChangeListener(self, listener):
        info = self._listener_info()
        if info.mOnAttachStateChangeListeners is None:
            info.mOnAttachStateChangeListeners = []
        info.mOnAttachStateChangeListeners = info.mOnAttachStateChangeListeners + [listener]

    def removeOnAttachStateChangeListener(self, listener):
        info = self.mListenerInfo
        if info is None or info.mOnAttachStateChangeListeners is None:
            return
        items = list(info.mOnAttachStateChangeListeners)
        for index, item in enumerate(items):
            if item is listener or jcollections.jequals(item, listener):
                del items[index]
                break
        info.mOnAttachStateChangeListeners = items

    def setOnClickListener(self, listener):
        if not self.isClickable():
            self.setClickable(True)
        self._listener_info().mOnClickListener = listener

    def hasOnClickListeners(self):
        return self.mListenerInfo is not None and self.mListenerInfo.mOnClickListener is not None

    def setOnLongClickListener(self, listener):
        if not self.isLongClickable():
            self.setLongClickable(True)
        self._listener_info().mOnLongClickListener = listener

    def hasOnLongClickListeners(self):
        return self.mListenerInfo is not None and self.mListenerInfo.mOnLongClickListener is not None

    def getOnLongClickListener(self):
        return self.mListenerInfo.mOnLongClickListener if self.mListenerInfo is not None else None

    def setOnContextClickListener(self, listener):
        if not self.isContextClickable():
            self.setContextClickable(True)
        self._listener_info().mOnContextClickListener = listener

    def setOnCreateContextMenuListener(self, listener):
        if not self.isLongClickable():
            self.setLongClickable(True)
        self._listener_info().mOnCreateContextMenuListener = listener

    def setOnKeyListener(self, listener):
        self._listener_info().mOnKeyListener = listener

    def setOnTouchListener(self, listener):
        self._listener_info().mOnTouchListener = listener

    def setOnGenericMotionListener(self, listener):
        self._listener_info().mOnGenericMotionListener = listener

    def setOnHoverListener(self, listener):
        self._listener_info().mOnHoverListener = listener

    def setOnSystemUiVisibilityChangeListener(self, listener):
        self._listener_info().mOnSystemUiVisibilityChangeListener = listener
        if self.mParent is not None and self.mAttachInfo is not None and not self.mAttachInfo.mRecomputeGlobalAttributes:
            self.mParent.recomputeViewAttributes(self)

    def setOnApplyWindowInsetsListener(self, listener):
        self._listener_info().mOnApplyWindowInsetsListener = listener

    def addOnUnhandledKeyEventListener(self, listener):
        info = self._listener_info()
        if info.mUnhandledKeyListeners is None:
            info.mUnhandledKeyListeners = []
        info.mUnhandledKeyListeners.append(listener)

    def removeOnUnhandledKeyEventListener(self, listener):
        info = self.mListenerInfo
        if info is not None and info.mUnhandledKeyListeners:
            info.mUnhandledKeyListeners = [item for item in info.mUnhandledKeyListeners if item is not listener]
            if not info.mUnhandledKeyListeners:
                info.mUnhandledKeyListeners = None

    def hasUnhandledKeyListener(self):
        return self.mListenerInfo is not None and bool(self.mListenerInfo.mUnhandledKeyListeners)

    def dispatchUnhandledKeyEvent(self, event):
        if self.onUnhandledKeyEvent(event):
            return self
        return None

    def onUnhandledKeyEvent(self, event):
        info = self.mListenerInfo
        if info is not None and info.mUnhandledKeyListeners:
            for listener in reversed(list(info.mUnhandledKeyListeners)):
                if call(listener, 'onUnhandledKeyEvent', self, event):
                    return True
        return False

    def setFlags(self, flags, mask):
        old = self.mViewFlags
        self.mViewFlags = (self.mViewFlags & ~mask) | (flags & mask)
        changed = self.mViewFlags ^ old
        if changed == 0:
            return
        private_flags = self.mPrivateFlags
        notify_focusable = False
        if (self.mViewFlags & View.FOCUSABLE_AUTO) != 0 and (changed & (View.FOCUSABLE_MASK | View.CLICKABLE)) != 0:
            new_focus = View.FOCUSABLE if (self.mViewFlags & View.CLICKABLE) != 0 else View.NOT_FOCUSABLE
            self.mViewFlags = (self.mViewFlags & ~View.FOCUSABLE) | new_focus
            focusable_changed_by_auto = (old & View.FOCUSABLE) ^ (new_focus & View.FOCUSABLE)
            changed = (changed & ~View.FOCUSABLE) | focusable_changed_by_auto
        if (changed & View.FOCUSABLE) != 0 and (private_flags & View.PFLAG_HAS_BOUNDS) != 0:
            if (old & View.FOCUSABLE) == View.FOCUSABLE and (private_flags & View.PFLAG_FOCUSED) != 0:
                self.clearFocus()
                if _is_group(self.mParent):
                    self.mParent._clear_focused_in_cluster()
            elif (old & View.FOCUSABLE) == View.NOT_FOCUSABLE and (private_flags & View.PFLAG_FOCUSED) == 0:
                if self.mParent is not None:
                    notify_focusable = self._can_take_focus()
        new_visibility = flags & View.VISIBILITY_MASK
        if new_visibility == View.VISIBLE and (changed & View.VISIBILITY_MASK) != 0:
            self.mPrivateFlags |= View.PFLAG_DRAWN
            self.invalidate(True)
            self._need_global_attributes_update(True)
            notify_focusable = self._has_size()
        if (changed & View.ENABLED_MASK) != 0:
            if (self.mViewFlags & View.ENABLED_MASK) == View.ENABLED:
                notify_focusable = self._can_take_focus()
            elif self.isFocused():
                self.clearFocus()
        if notify_focusable and self.mParent is not None:
            self.mParent.focusableViewAvailable(self)
        if (changed & View.GONE) != 0:
            self._need_global_attributes_update(False)
            self.requestLayout()
            if (self.mViewFlags & View.VISIBILITY_MASK) == View.GONE:
                if self.hasFocus():
                    self.clearFocus()
                    if _is_group(self.mParent):
                        self.mParent._clear_focused_in_cluster()
                self.destroyDrawingCache()
                if isinstance(self.mParent, View):
                    self.mParent.invalidate(True)
                self.mPrivateFlags |= View.PFLAG_DRAWN
            if self.mAttachInfo is not None:
                self.mAttachInfo.mViewVisibilityChanged = True
        if (changed & View.INVISIBLE) != 0:
            self._need_global_attributes_update(False)
            self.mPrivateFlags |= View.PFLAG_DRAWN
            if (self.mViewFlags & View.VISIBILITY_MASK) == View.INVISIBLE:
                if self.getRootView() is not self and self.hasFocus():
                    self.clearFocus()
                    if _is_group(self.mParent):
                        self.mParent._clear_focused_in_cluster()
            if self.mAttachInfo is not None:
                self.mAttachInfo.mViewVisibilityChanged = True
        if (changed & View.VISIBILITY_MASK) != 0:
            if new_visibility != View.VISIBLE and self.mAttachInfo is not None:
                self._cleanup_draw()
            if _is_group(self.mParent):
                parent = self.mParent
                parent.onChildVisibilityChanged(self, changed & View.VISIBILITY_MASK, new_visibility)
                parent.invalidate(True)
            elif self.mParent is not None:
                self.mParent.invalidateChild(self, None)
            if self.mAttachInfo is not None:
                self.dispatchVisibilityChanged(self, new_visibility)
                if self.mParent is not None and self.getWindowVisibility() == View.VISIBLE and (not _is_group(self.mParent) or self.mParent.isShown()):
                    self._dispatch_visibility_aggregated(new_visibility == View.VISIBLE)
        if (changed & View.WILL_NOT_CACHE_DRAWING) != 0:
            self.destroyDrawingCache()
        if (changed & View.DRAWING_CACHE_ENABLED) != 0:
            self.destroyDrawingCache()
            self.mPrivateFlags &= ~View.PFLAG_DRAWING_CACHE_VALID
            self.invalidateParentCaches()
        if (changed & View.DRAWING_CACHE_QUALITY_MASK) != 0:
            self.destroyDrawingCache()
            self.mPrivateFlags &= ~View.PFLAG_DRAWING_CACHE_VALID
        if (changed & View.DRAW_MASK) != 0:
            if (self.mViewFlags & View.WILL_NOT_DRAW) != 0:
                if self.mBackground is not None or self.mDefaultFocusHighlight is not None or (self.mForegroundInfo is not None and self.mForegroundInfo.mDrawable is not None):
                    self.mPrivateFlags &= ~View.PFLAG_SKIP_DRAW
                else:
                    self.mPrivateFlags |= View.PFLAG_SKIP_DRAW
            else:
                self.mPrivateFlags &= ~View.PFLAG_SKIP_DRAW
            self.requestLayout()
            self.invalidate(True)
        if (changed & View.KEEP_SCREEN_ON) != 0:
            if self.mParent is not None and self.mAttachInfo is not None and not self.mAttachInfo.mRecomputeGlobalAttributes:
                self.mParent.recomputeViewAttributes(self)

    def bringToFront(self):
        if self.mParent is not None:
            self.mParent.bringChildToFront(self)

    def getVisibility(self):
        return self.mViewFlags & View.VISIBILITY_MASK

    def setVisibility(self, visibility):
        self.setFlags(int(visibility), View.VISIBILITY_MASK)

    def isEnabled(self):
        return (self.mViewFlags & View.ENABLED_MASK) == View.ENABLED

    def setEnabled(self, enabled):
        enabled = bool(enabled)
        if enabled == self.isEnabled():
            return
        self.setFlags(View.ENABLED if enabled else View.DISABLED, View.ENABLED_MASK)
        self.refreshDrawableState()
        self.invalidate(True)
        if not enabled:
            self.cancelPendingInputEvents()

    def setFocusable(self, focusable):
        if isinstance(focusable, bool):
            focusable = View.FOCUSABLE if focusable else View.NOT_FOCUSABLE
        focusable = int(focusable)
        if (focusable & (View.FOCUSABLE_AUTO | View.FOCUSABLE)) == 0:
            self.setFlags(0, View.FOCUSABLE_IN_TOUCH_MODE)
        self.setFlags(focusable, View.FOCUSABLE_MASK)

    def setFocusableInTouchMode(self, focusable_in_touch_mode):
        self.setFlags(View.FOCUSABLE_IN_TOUCH_MODE if focusable_in_touch_mode else 0, View.FOCUSABLE_IN_TOUCH_MODE)
        if focusable_in_touch_mode:
            self.setFlags(View.FOCUSABLE, View.FOCUSABLE_MASK)

    def isFocusable(self):
        return View.FOCUSABLE == (self.mViewFlags & View.FOCUSABLE)

    def getFocusable(self):
        return View.FOCUSABLE_AUTO if (self.mViewFlags & View.FOCUSABLE_AUTO) > 0 else self.mViewFlags & View.FOCUSABLE

    def isFocusableInTouchMode(self):
        return View.FOCUSABLE_IN_TOUCH_MODE == (self.mViewFlags & View.FOCUSABLE_IN_TOUCH_MODE)

    def isClickable(self):
        return (self.mViewFlags & View.CLICKABLE) == View.CLICKABLE

    def setClickable(self, clickable):
        self.setFlags(View.CLICKABLE if clickable else 0, View.CLICKABLE)

    def setAllowClickWhenDisabled(self, allow):
        if allow:
            self.mPrivateFlags4 |= View.PFLAG4_ALLOW_CLICK_WHEN_DISABLED
        else:
            self.mPrivateFlags4 &= ~View.PFLAG4_ALLOW_CLICK_WHEN_DISABLED

    def isLongClickable(self):
        return (self.mViewFlags & View.LONG_CLICKABLE) == View.LONG_CLICKABLE

    def setLongClickable(self, long_clickable):
        self.setFlags(View.LONG_CLICKABLE if long_clickable else 0, View.LONG_CLICKABLE)

    def isContextClickable(self):
        return (self.mViewFlags & View.CONTEXT_CLICKABLE) == View.CONTEXT_CLICKABLE

    def setContextClickable(self, context_clickable):
        self.setFlags(View.CONTEXT_CLICKABLE if context_clickable else 0, View.CONTEXT_CLICKABLE)

    def setWillNotDraw(self, will_not_draw):
        self.setFlags(View.WILL_NOT_DRAW if will_not_draw else 0, View.DRAW_MASK)

    def willNotDraw(self):
        return (self.mViewFlags & View.DRAW_MASK) == View.WILL_NOT_DRAW

    def setWillNotCacheDrawing(self, will_not_cache):
        self.setFlags(View.WILL_NOT_CACHE_DRAWING if will_not_cache else 0, View.WILL_NOT_CACHE_DRAWING)

    def willNotCacheDrawing(self):
        return (self.mViewFlags & View.WILL_NOT_CACHE_DRAWING) == View.WILL_NOT_CACHE_DRAWING

    def setSoundEffectsEnabled(self, enabled):
        self.setFlags(View.SOUND_EFFECTS_ENABLED if enabled else 0, View.SOUND_EFFECTS_ENABLED)

    def isSoundEffectsEnabled(self):
        return View.SOUND_EFFECTS_ENABLED == (self.mViewFlags & View.SOUND_EFFECTS_ENABLED)

    def setHapticFeedbackEnabled(self, enabled):
        self.setFlags(View.HAPTIC_FEEDBACK_ENABLED if enabled else 0, View.HAPTIC_FEEDBACK_ENABLED)

    def isHapticFeedbackEnabled(self):
        return View.HAPTIC_FEEDBACK_ENABLED == (self.mViewFlags & View.HAPTIC_FEEDBACK_ENABLED)

    def setKeepScreenOn(self, keep_screen_on):
        self.setFlags(View.KEEP_SCREEN_ON if keep_screen_on else 0, View.KEEP_SCREEN_ON)

    def getKeepScreenOn(self):
        return (self.mViewFlags & View.KEEP_SCREEN_ON) != 0

    def setDuplicateParentStateEnabled(self, enabled):
        self.setFlags(View.DUPLICATE_PARENT_STATE if enabled else 0, View.DUPLICATE_PARENT_STATE)

    def isDuplicateParentStateEnabled(self):
        return (self.mViewFlags & View.DUPLICATE_PARENT_STATE) == View.DUPLICATE_PARENT_STATE

    def setSaveEnabled(self, enabled):
        self.setFlags(0 if enabled else View.SAVE_DISABLED, View.SAVE_DISABLED_MASK)

    def isSaveEnabled(self):
        return (self.mViewFlags & View.SAVE_DISABLED_MASK) != View.SAVE_DISABLED

    def setSaveFromParentEnabled(self, enabled):
        self.setFlags(0 if enabled else View.PARENT_SAVE_DISABLED, View.PARENT_SAVE_DISABLED_MASK)

    def isSaveFromParentEnabled(self):
        return (self.mViewFlags & View.PARENT_SAVE_DISABLED_MASK) != View.PARENT_SAVE_DISABLED

    def setFilterTouchesWhenObscured(self, enabled):
        self.setFlags(View.FILTER_TOUCHES_WHEN_OBSCURED if enabled else 0, View.FILTER_TOUCHES_WHEN_OBSCURED)

    def getFilterTouchesWhenObscured(self):
        return (self.mViewFlags & View.FILTER_TOUCHES_WHEN_OBSCURED) != 0

    def setScrollContainer(self, is_scroll_container):
        if is_scroll_container:
            if self.mAttachInfo is not None and (self.mPrivateFlags & View.PFLAG_SCROLL_CONTAINER_ADDED) == 0:
                self.mAttachInfo.mScrollContainers.append(self)
                self.mPrivateFlags |= View.PFLAG_SCROLL_CONTAINER_ADDED
            self.mPrivateFlags |= View.PFLAG_SCROLL_CONTAINER
        else:
            if (self.mPrivateFlags & View.PFLAG_SCROLL_CONTAINER_ADDED) != 0:
                self.mAttachInfo.mScrollContainers.remove(self)
            self.mPrivateFlags &= ~(View.PFLAG_SCROLL_CONTAINER | View.PFLAG_SCROLL_CONTAINER_ADDED)

    def isScrollContainer(self):
        return (self.mPrivateFlags & View.PFLAG_SCROLL_CONTAINER_ADDED) != 0

    def setDrawingCacheQuality(self, quality):
        self.setFlags(int(quality), View.DRAWING_CACHE_QUALITY_MASK)

    def getDrawingCacheQuality(self):
        return self.mViewFlags & View.DRAWING_CACHE_QUALITY_MASK

    def isShown(self):
        current = self
        while current is not None:
            if (current.mViewFlags & View.VISIBILITY_MASK) != View.VISIBLE:
                return False
            parent = current.mParent
            if parent is None:
                return False
            if not isinstance(parent, View):
                return True
            current = parent
        return False

    def setDetached(self, detached):
        if detached:
            self.mPrivateFlags4 |= View.PFLAG4_DETACHED
        else:
            self.mPrivateFlags4 &= ~View.PFLAG4_DETACHED

    def hasTransientState(self):
        return (self.mPrivateFlags2 & View.PFLAG2_HAS_TRANSIENT_STATE) == View.PFLAG2_HAS_TRANSIENT_STATE

    def setHasTransientState(self, has_transient_state):
        old = self.hasTransientState()
        self.mTransientStateCount = self.mTransientStateCount + 1 if has_transient_state else self.mTransientStateCount - 1
        if self.mTransientStateCount < 0:
            self.mTransientStateCount = 0
            _log().e(View.VIEW_LOG_TAG, 'hasTransientState decremented below 0: unmatched pair of setHasTransientState calls')
        elif (has_transient_state and self.mTransientStateCount == 1) or (not has_transient_state and self.mTransientStateCount == 0):
            self.mPrivateFlags2 = (self.mPrivateFlags2 & ~View.PFLAG2_HAS_TRANSIENT_STATE) | (View.PFLAG2_HAS_TRANSIENT_STATE if has_transient_state else 0)
            new = self.hasTransientState()
            if self.mParent is not None and new != old:
                self.mParent.childHasTransientStateChanged(self, new)

    def isLaidOut(self):
        return (self.mPrivateFlags3 & View.PFLAG3_IS_LAID_OUT) == View.PFLAG3_IS_LAID_OUT

    def _is_layout_valid(self):
        return self.isLaidOut() and (self.mPrivateFlags & View.PFLAG_FORCE_LAYOUT) == 0

    def isLayoutValid(self):
        return self._is_layout_valid()

    def isInEditMode(self):
        return False

    def isHardwareAccelerated(self):
        return self.mAttachInfo is not None and self.mAttachInfo.mHardwareAccelerated

    def isInTouchMode(self):
        if self.mAttachInfo is not None:
            return self.mAttachInfo.mInTouchMode
        return True

    def getContentDescription(self):
        return self.mContentDescription

    def setContentDescription(self, description):
        self.mContentDescription = description

    def getImportantForAccessibility(self):
        return (self.mPrivateFlags2 & View.PFLAG2_IMPORTANT_FOR_ACCESSIBILITY_MASK) >> View.PFLAG2_IMPORTANT_FOR_ACCESSIBILITY_SHIFT

    def setImportantForAccessibility(self, mode):
        self.mPrivateFlags2 &= ~View.PFLAG2_IMPORTANT_FOR_ACCESSIBILITY_MASK
        self.mPrivateFlags2 |= (int(mode) << View.PFLAG2_IMPORTANT_FOR_ACCESSIBILITY_SHIFT) & View.PFLAG2_IMPORTANT_FOR_ACCESSIBILITY_MASK

    def sendAccessibilityEvent(self, event_type):
        return None

    def announceForAccessibility(self, text):
        return None

    def getTransitionName(self):
        return self.mTransitionName

    def setTransitionName(self, name):
        self.mTransitionName = name

    def getNextFocusLeftId(self):
        return self.mNextFocusLeftId

    def setNextFocusLeftId(self, identifier):
        self.mNextFocusLeftId = int(identifier)

    def getNextFocusRightId(self):
        return self.mNextFocusRightId

    def setNextFocusRightId(self, identifier):
        self.mNextFocusRightId = int(identifier)

    def getNextFocusUpId(self):
        return self.mNextFocusUpId

    def setNextFocusUpId(self, identifier):
        self.mNextFocusUpId = int(identifier)

    def getNextFocusDownId(self):
        return self.mNextFocusDownId

    def setNextFocusDownId(self, identifier):
        self.mNextFocusDownId = int(identifier)

    def getNextFocusForwardId(self):
        return self.mNextFocusForwardId

    def setNextFocusForwardId(self, identifier):
        self.mNextFocusForwardId = int(identifier)

    def requestLayout(self):
        if self.mMeasureCache is not None:
            self.mMeasureCache.clear()
        if self.mAttachInfo is not None and self.mAttachInfo.mViewRequestingLayout is None:
            view_root = self.getViewRootImpl()
            if view_root is not None and view_root.isInLayout():
                if not view_root.requestLayoutDuringLayout(self):
                    return
            self.mAttachInfo.mViewRequestingLayout = self
        self.mPrivateFlags |= View.PFLAG_FORCE_LAYOUT
        self.mPrivateFlags |= View.PFLAG_INVALIDATED
        if self.mParent is not None and not self.mParent.isLayoutRequested():
            self.mParent.requestLayout()
        if self.mAttachInfo is not None and self.mAttachInfo.mViewRequestingLayout is self:
            self.mAttachInfo.mViewRequestingLayout = None

    def forceLayout(self):
        if self.mMeasureCache is not None:
            self.mMeasureCache.clear()
        self.mPrivateFlags |= View.PFLAG_FORCE_LAYOUT
        self.mPrivateFlags |= View.PFLAG_INVALIDATED

    def isLayoutRequested(self):
        return (self.mPrivateFlags & View.PFLAG_FORCE_LAYOUT) == View.PFLAG_FORCE_LAYOUT

    def isInLayout(self):
        view_root = self.getViewRootImpl()
        return view_root is not None and view_root.isInLayout()

    @staticmethod
    def isLayoutModeOptical(value):
        return _is_group(value) and value.isLayoutModeOptical()

    def measure(self, width_measure_spec, height_measure_spec):
        width_measure_spec = _i32(width_measure_spec)
        height_measure_spec = _i32(height_measure_spec)
        optical = View.isLayoutModeOptical(self)
        if optical != View.isLayoutModeOptical(self.mParent):
            insets = self.getOpticalInsets()
            width = insets.left + insets.right
            height = insets.top + insets.bottom
            width_measure_spec = MeasureSpec.adjust(width_measure_spec, -width if optical else width)
            height_measure_spec = MeasureSpec.adjust(height_measure_spec, -height if optical else height)
        key = (width_measure_spec, height_measure_spec)
        if self.mMeasureCache is None:
            self.mMeasureCache = {}
        force_layout = (self.mPrivateFlags & View.PFLAG_FORCE_LAYOUT) == View.PFLAG_FORCE_LAYOUT
        spec_changed = width_measure_spec != self.mOldWidthMeasureSpec or height_measure_spec != self.mOldHeightMeasureSpec
        exactly = MeasureSpec.getMode(width_measure_spec) == MeasureSpec.EXACTLY and MeasureSpec.getMode(height_measure_spec) == MeasureSpec.EXACTLY
        matches = self.getMeasuredWidth() == MeasureSpec.getSize(width_measure_spec) and self.getMeasuredHeight() == MeasureSpec.getSize(height_measure_spec)
        needs_layout = spec_changed and (View.sAlwaysRemeasureExactly or not exactly or not matches)
        if force_layout or needs_layout:
            self.mPrivateFlags &= ~View.PFLAG_MEASURED_DIMENSION_SET
            self.resolveRtlPropertiesIfNeeded()
            cached = None if force_layout else self.mMeasureCache.get(key)
            if cached is None or View.sIgnoreMeasureCache:
                self.onMeasure(width_measure_spec, height_measure_spec)
                self.mPrivateFlags3 &= ~View.PFLAG3_MEASURE_NEEDED_BEFORE_LAYOUT
            else:
                self._set_measured_dimension_raw(cached[0], cached[1])
                self.mPrivateFlags3 |= View.PFLAG3_MEASURE_NEEDED_BEFORE_LAYOUT
            if (self.mPrivateFlags & View.PFLAG_MEASURED_DIMENSION_SET) != View.PFLAG_MEASURED_DIMENSION_SET:
                raise _exc('java.lang.IllegalStateException', 'View with id %d: %s#onMeasure() did not set the measured dimension by calling setMeasuredDimension()'
                           % (self.getId(), self.getClass().getName()))
            self.mPrivateFlags |= View.PFLAG_LAYOUT_REQUIRED
        self.mOldWidthMeasureSpec = width_measure_spec
        self.mOldHeightMeasureSpec = height_measure_spec
        self.mMeasureCache[key] = (self.mMeasuredWidth, self.mMeasuredHeight)

    def onMeasure(self, width_measure_spec, height_measure_spec):
        self.setMeasuredDimension(View.getDefaultSize(self.getSuggestedMinimumWidth(), width_measure_spec),
                                  View.getDefaultSize(self.getSuggestedMinimumHeight(), height_measure_spec))

    def setMeasuredDimension(self, measured_width, measured_height):
        measured_width = _i32(measured_width)
        measured_height = _i32(measured_height)
        optical = View.isLayoutModeOptical(self)
        if optical != View.isLayoutModeOptical(self.mParent):
            insets = self.getOpticalInsets()
            width = insets.left + insets.right
            height = insets.top + insets.bottom
            measured_width += width if optical else -width
            measured_height += height if optical else -height
        self._set_measured_dimension_raw(measured_width, measured_height)

    def _set_measured_dimension_raw(self, measured_width, measured_height):
        self.mMeasuredWidth = _i32(measured_width)
        self.mMeasuredHeight = _i32(measured_height)
        self.mPrivateFlags |= View.PFLAG_MEASURED_DIMENSION_SET

    @staticmethod
    def combineMeasuredStates(current, new):
        return _i32(current | new)

    @staticmethod
    def resolveSize(size, measure_spec):
        return View.resolveSizeAndState(size, measure_spec, 0) & View.MEASURED_SIZE_MASK

    @staticmethod
    def resolveSizeAndState(size, measure_spec, child_measured_state):
        mode = MeasureSpec.getMode(measure_spec)
        spec_size = MeasureSpec.getSize(measure_spec)
        if mode == MeasureSpec.AT_MOST:
            result = spec_size | View.MEASURED_STATE_TOO_SMALL if spec_size < size else int(size)
        elif mode == MeasureSpec.EXACTLY:
            result = spec_size
        else:
            result = int(size)
        return _i32(result | (int(child_measured_state) & View.MEASURED_STATE_MASK))

    @staticmethod
    def getDefaultSize(size, measure_spec):
        mode = MeasureSpec.getMode(measure_spec)
        if mode == MeasureSpec.AT_MOST or mode == MeasureSpec.EXACTLY:
            return MeasureSpec.getSize(measure_spec)
        return int(size)

    def getSuggestedMinimumHeight(self):
        return self.mMinHeight if self.mBackground is None else max(self.mMinHeight, self.mBackground.getMinimumHeight())

    def getSuggestedMinimumWidth(self):
        return self.mMinWidth if self.mBackground is None else max(self.mMinWidth, self.mBackground.getMinimumWidth())

    def getMinimumHeight(self):
        return self.mMinHeight

    def setMinimumHeight(self, min_height):
        self.mMinHeight = int(min_height)
        self.requestLayout()

    def getMinimumWidth(self):
        return self.mMinWidth

    def setMinimumWidth(self, min_width):
        self.mMinWidth = int(min_width)
        self.requestLayout()

    def getMeasuredWidth(self):
        return self.mMeasuredWidth & View.MEASURED_SIZE_MASK

    def getMeasuredWidthAndState(self):
        return self.mMeasuredWidth

    def getMeasuredHeight(self):
        return self.mMeasuredHeight & View.MEASURED_SIZE_MASK

    def getMeasuredHeightAndState(self):
        return self.mMeasuredHeight

    def getMeasuredState(self):
        return _i32((self.mMeasuredWidth & View.MEASURED_STATE_MASK)
                    | ((self.mMeasuredHeight >> View.MEASURED_HEIGHT_STATE_SHIFT) & (View.MEASURED_STATE_MASK >> View.MEASURED_HEIGHT_STATE_SHIFT)))

    def getBaseline(self):
        return -1

    def _set_optical_frame(self, left, top, right, bottom):
        parent_insets = self.mParent.getOpticalInsets() if isinstance(self.mParent, View) else Insets.NONE
        child_insets = self.getOpticalInsets()
        return self.setFrame(left + parent_insets.left - child_insets.left, top + parent_insets.top - child_insets.top,
                             right + parent_insets.left + child_insets.right, bottom + parent_insets.top + child_insets.bottom)

    def layout(self, left, top, right, bottom):
        left, top, right, bottom = int(left), int(top), int(right), int(bottom)
        if (self.mPrivateFlags3 & View.PFLAG3_MEASURE_NEEDED_BEFORE_LAYOUT) != 0:
            self.onMeasure(self.mOldWidthMeasureSpec, self.mOldHeightMeasureSpec)
            self.mPrivateFlags3 &= ~View.PFLAG3_MEASURE_NEEDED_BEFORE_LAYOUT
        old_left, old_top, old_bottom, old_right = self.mLeft, self.mTop, self.mBottom, self.mRight
        if View.isLayoutModeOptical(self.mParent):
            changed = self._set_optical_frame(left, top, right, bottom)
        else:
            changed = self.setFrame(left, top, right, bottom)
        if changed or (self.mPrivateFlags & View.PFLAG_LAYOUT_REQUIRED) == View.PFLAG_LAYOUT_REQUIRED:
            self.onLayout(bool(changed), left, top, right, bottom)
            self.mPrivateFlags &= ~View.PFLAG_LAYOUT_REQUIRED
            info = self.mListenerInfo
            if info is not None and info.mOnLayoutChangeListeners is not None:
                for listener in list(info.mOnLayoutChangeListeners):
                    call(listener, 'onLayoutChange', self, left, top, right, bottom, old_left, old_top, old_right, old_bottom)
        was_layout_valid = self._is_layout_valid()
        self.mPrivateFlags &= ~View.PFLAG_FORCE_LAYOUT
        self.mPrivateFlags3 |= View.PFLAG3_IS_LAID_OUT
        if not was_layout_valid and self.isFocused():
            self.mPrivateFlags &= ~View.PFLAG_WANTS_FOCUS
            if self._can_take_focus():
                self._clear_parents_want_focus()
            elif self.getViewRootImpl() is None or not self.getViewRootImpl().isInLayout():
                self._clear_focus_internal(None, True, False)
                self._clear_parents_want_focus()
            elif not self._has_parent_wants_focus():
                self._clear_focus_internal(None, True, False)
        elif (self.mPrivateFlags & View.PFLAG_WANTS_FOCUS) != 0:
            self.mPrivateFlags &= ~View.PFLAG_WANTS_FOCUS
            focused = self.findFocus()
            if focused is not None:
                if not self.restoreDefaultFocus() and not self._has_parent_wants_focus():
                    focused._clear_focus_internal(None, True, False)

    def _has_parent_wants_focus(self):
        parent = self.mParent
        while _is_group(parent):
            if (parent.mPrivateFlags & View.PFLAG_WANTS_FOCUS) != 0:
                return True
            parent = parent.mParent
        return False

    def onLayout(self, changed, left, top, right, bottom):
        return None

    def setFrame(self, left, top, right, bottom):
        left, top, right, bottom = int(left), int(top), int(right), int(bottom)
        changed = False
        if self.mLeft != left or self.mRight != right or self.mTop != top or self.mBottom != bottom:
            changed = True
            drawn = self.mPrivateFlags & View.PFLAG_DRAWN
            old_width = self.mRight - self.mLeft
            old_height = self.mBottom - self.mTop
            new_width = right - left
            new_height = bottom - top
            size_changed = new_width != old_width or new_height != old_height
            self.invalidate(size_changed)
            self.mLeft, self.mTop, self.mRight, self.mBottom = left, top, right, bottom
            self.mRenderNode.setPosition(left, top, right, bottom)
            self.mPrivateFlags |= View.PFLAG_HAS_BOUNDS
            if size_changed:
                self._size_change(new_width, new_height, old_width, old_height)
            if (self.mViewFlags & View.VISIBILITY_MASK) == View.VISIBLE or self.mGhostView is not None:
                self.mPrivateFlags |= View.PFLAG_DRAWN
                self.invalidate(size_changed)
                self.invalidateParentCaches()
            self.mPrivateFlags |= drawn
            self.mBackgroundSizeChanged = True
            self.mDefaultFocusHighlightSizeChanged = True
            if self.mForegroundInfo is not None:
                self.mForegroundInfo.mBoundsChanged = True
        return changed

    def setLeftTopRightBottom(self, left, top, right, bottom):
        self.setFrame(left, top, right, bottom)

    def _size_change(self, new_width, new_height, old_width, old_height):
        self.onSizeChanged(new_width, new_height, old_width, old_height)
        if self.mOverlay is not None:
            self.mOverlay.getOverlayView().setRight(new_width)
            self.mOverlay.getOverlayView().setBottom(new_height)
        if not View.sCanFocusZeroSized and self._is_layout_valid() and not (_is_group(self.mParent) and self.mParent.isLayoutSuppressed()):
            if new_width <= 0 or new_height <= 0:
                if self.hasFocus():
                    self.clearFocus()
                    if _is_group(self.mParent):
                        self.mParent._clear_focused_in_cluster()
            elif old_width <= 0 or old_height <= 0:
                if self.mParent is not None and self._can_take_focus():
                    self.mParent.focusableViewAvailable(self)
        self._rebuild_outline()

    def onSizeChanged(self, width, height, old_width, old_height):
        return None

    def onFinishInflate(self):
        return None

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

    def _has_size(self):
        return self.mBottom > self.mTop and self.mRight > self.mLeft

    def _sync_node_position(self):
        self.mRenderNode.setPosition(self.mLeft, self.mTop, self.mRight, self.mBottom)

    def setTop(self, top):
        top = int(top)
        if top != self.mTop:
            identity = self.hasIdentityMatrix()
            if identity:
                if self.mAttachInfo is not None:
                    if top < self.mTop:
                        min_top, y_location = top, top - self.mTop
                    else:
                        min_top, y_location = self.mTop, 0
                    self.invalidate(0, y_location, self.mRight - self.mLeft, self.mBottom - min_top)
            else:
                self.invalidate(True)
            width = self.mRight - self.mLeft
            old_height = self.mBottom - self.mTop
            self.mTop = top
            self._sync_node_position()
            self._size_change(width, self.mBottom - self.mTop, width, old_height)
            if not identity:
                self.mPrivateFlags |= View.PFLAG_DRAWN
                self.invalidate(True)
            self._bounds_changed()
            self.invalidateParentIfNeeded()

    def setBottom(self, bottom):
        bottom = int(bottom)
        if bottom != self.mBottom:
            identity = self.hasIdentityMatrix()
            if identity:
                if self.mAttachInfo is not None:
                    max_bottom = bottom if bottom >= self.mBottom else self.mBottom
                    self.invalidate(0, 0, self.mRight - self.mLeft, max_bottom - self.mTop)
            else:
                self.invalidate(True)
            width = self.mRight - self.mLeft
            old_height = self.mBottom - self.mTop
            self.mBottom = bottom
            self._sync_node_position()
            self._size_change(width, self.mBottom - self.mTop, width, old_height)
            if not identity:
                self.mPrivateFlags |= View.PFLAG_DRAWN
                self.invalidate(True)
            self._bounds_changed()
            self.invalidateParentIfNeeded()

    def setLeft(self, left):
        left = int(left)
        if left != self.mLeft:
            identity = self.hasIdentityMatrix()
            if identity:
                if self.mAttachInfo is not None:
                    if left < self.mLeft:
                        min_left, x_location = left, left - self.mLeft
                    else:
                        min_left, x_location = self.mLeft, 0
                    self.invalidate(x_location, 0, self.mRight - min_left, self.mBottom - self.mTop)
            else:
                self.invalidate(True)
            old_width = self.mRight - self.mLeft
            height = self.mBottom - self.mTop
            self.mLeft = left
            self._sync_node_position()
            self._size_change(self.mRight - self.mLeft, height, old_width, height)
            if not identity:
                self.mPrivateFlags |= View.PFLAG_DRAWN
                self.invalidate(True)
            self._bounds_changed()
            self.invalidateParentIfNeeded()

    def setRight(self, right):
        right = int(right)
        if right != self.mRight:
            identity = self.hasIdentityMatrix()
            if identity:
                if self.mAttachInfo is not None:
                    max_right = right if right >= self.mRight else self.mRight
                    self.invalidate(0, 0, max_right - self.mLeft, self.mBottom - self.mTop)
            else:
                self.invalidate(True)
            old_width = self.mRight - self.mLeft
            height = self.mBottom - self.mTop
            self.mRight = right
            self._sync_node_position()
            self._size_change(self.mRight - self.mLeft, height, old_width, height)
            if not identity:
                self.mPrivateFlags |= View.PFLAG_DRAWN
                self.invalidate(True)
            self._bounds_changed()
            self.invalidateParentIfNeeded()

    def _bounds_changed(self):
        self.mBackgroundSizeChanged = True
        self.mDefaultFocusHighlightSizeChanged = True
        if self.mForegroundInfo is not None:
            self.mForegroundInfo.mBoundsChanged = True

    def offsetTopAndBottom(self, offset):
        offset = int(offset)
        if offset != 0:
            identity = self.hasIdentityMatrix()
            if identity:
                if self.isHardwareAccelerated():
                    self.invalidateViewProperty(False, False)
                elif self.mParent is not None and self.mAttachInfo is not None:
                    rect = self.mAttachInfo.mTmpInvalRect
                    if offset < 0:
                        min_top, max_bottom, y_location = self.mTop + offset, self.mBottom, offset
                    else:
                        min_top, max_bottom, y_location = self.mTop, self.mBottom + offset, 0
                    rect.set(0, y_location, self.mRight - self.mLeft, max_bottom - min_top)
                    self.mParent.invalidateChild(self, rect)
            else:
                self.invalidateViewProperty(False, False)
            self.mTop += offset
            self.mBottom += offset
            self.mRenderNode.offsetTopAndBottom(offset)
            if self.isHardwareAccelerated():
                self.invalidateViewProperty(False, False)
                self.invalidateParentIfNeededAndWasQuickRejected()
            else:
                if not identity:
                    self.invalidateViewProperty(False, True)
                self.invalidateParentIfNeeded()

    def offsetLeftAndRight(self, offset):
        offset = int(offset)
        if offset != 0:
            identity = self.hasIdentityMatrix()
            if identity:
                if self.isHardwareAccelerated():
                    self.invalidateViewProperty(False, False)
                elif self.mParent is not None and self.mAttachInfo is not None:
                    rect = self.mAttachInfo.mTmpInvalRect
                    if offset < 0:
                        min_left, max_right = self.mLeft + offset, self.mRight
                    else:
                        min_left, max_right = self.mLeft, self.mRight + offset
                    rect.set(0, 0, max_right - min_left, self.mBottom - self.mTop)
                    self.mParent.invalidateChild(self, rect)
            else:
                self.invalidateViewProperty(False, False)
            self.mLeft += offset
            self.mRight += offset
            self.mRenderNode.offsetLeftAndRight(offset)
            if self.isHardwareAccelerated():
                self.invalidateViewProperty(False, False)
                self.invalidateParentIfNeededAndWasQuickRejected()
            else:
                if not identity:
                    self.invalidateViewProperty(False, True)
                self.invalidateParentIfNeeded()

    def getLayoutParams(self):
        return self.mLayoutParams

    def setLayoutParams(self, params):
        if params is None:
            raise _exc('java.lang.NullPointerException', 'Layout parameters cannot be null')
        self.mLayoutParams = params
        self.resolveLayoutParams()
        if _is_group(self.mParent):
            self.mParent.onSetLayoutParams(self, params)
        self.requestLayout()

    def resolveLayoutParams(self):
        if self.mLayoutParams is not None:
            self.mLayoutParams.resolveLayoutDirection(self.getLayoutDirection())

    def setPadding(self, left, top, right, bottom):
        self._reset_resolved_padding_internal()
        self.mUserPaddingStart = View.UNDEFINED_PADDING
        self.mUserPaddingEnd = View.UNDEFINED_PADDING
        self.mUserPaddingLeftInitial = int(left)
        self.mUserPaddingRightInitial = int(right)
        self.mLeftPaddingDefined = True
        self.mRightPaddingDefined = True
        self.internalSetPadding(int(left), int(top), int(right), int(bottom))

    def internalSetPadding(self, left, top, right, bottom):
        self.mUserPaddingLeft = left
        self.mUserPaddingRight = right
        self.mUserPaddingBottom = bottom
        flags = self.mViewFlags
        changed = False
        if (flags & (View.SCROLLBARS_VERTICAL | View.SCROLLBARS_HORIZONTAL)) != 0:
            if (flags & View.SCROLLBARS_VERTICAL) != 0:
                offset = 0 if (flags & View.SCROLLBARS_INSET_MASK) == 0 else self.getVerticalScrollbarWidth()
                position = self.mVerticalScrollbarPosition
                if position == View.SCROLLBAR_POSITION_DEFAULT:
                    if self.isLayoutRtl():
                        left += offset
                    else:
                        right += offset
                elif position == View.SCROLLBAR_POSITION_RIGHT:
                    right += offset
                elif position == View.SCROLLBAR_POSITION_LEFT:
                    left += offset
            if (flags & View.SCROLLBARS_HORIZONTAL) != 0:
                bottom += 0 if (flags & View.SCROLLBARS_INSET_MASK) == 0 else self.getHorizontalScrollbarHeight()
        if self.mPaddingLeft != left:
            changed = True
            self.mPaddingLeft = left
        if self.mPaddingTop != top:
            changed = True
            self.mPaddingTop = top
        if self.mPaddingRight != right:
            changed = True
            self.mPaddingRight = right
        if self.mPaddingBottom != bottom:
            changed = True
            self.mPaddingBottom = bottom
        if changed:
            self.requestLayout()
            self.invalidateOutline()

    def setPaddingRelative(self, start, top, end, bottom):
        self._reset_resolved_padding_internal()
        self.mUserPaddingStart = int(start)
        self.mUserPaddingEnd = int(end)
        self.mLeftPaddingDefined = True
        self.mRightPaddingDefined = True
        if self.getLayoutDirection() == View.LAYOUT_DIRECTION_RTL:
            self.mUserPaddingLeftInitial = int(end)
            self.mUserPaddingRightInitial = int(start)
            self.internalSetPadding(int(end), int(top), int(start), int(bottom))
        else:
            self.mUserPaddingLeftInitial = int(start)
            self.mUserPaddingRightInitial = int(end)
            self.internalSetPadding(int(start), int(top), int(end), int(bottom))

    def getPaddingTop(self):
        return self.mPaddingTop

    def getPaddingBottom(self):
        return self.mPaddingBottom

    def getPaddingLeft(self):
        if not self._is_padding_resolved():
            self.resolvePadding()
        return self.mPaddingLeft

    def getPaddingStart(self):
        if not self._is_padding_resolved():
            self.resolvePadding()
        return self.mPaddingRight if self.getLayoutDirection() == View.LAYOUT_DIRECTION_RTL else self.mPaddingLeft

    def getPaddingRight(self):
        if not self._is_padding_resolved():
            self.resolvePadding()
        return self.mPaddingRight

    def getPaddingEnd(self):
        if not self._is_padding_resolved():
            self.resolvePadding()
        return self.mPaddingLeft if self.getLayoutDirection() == View.LAYOUT_DIRECTION_RTL else self.mPaddingRight

    def isPaddingRelative(self):
        return self.mUserPaddingStart != View.UNDEFINED_PADDING or self.mUserPaddingEnd != View.UNDEFINED_PADDING

    def getOpticalInsets(self):
        if self.mLayoutInsets is None:
            self.mLayoutInsets = Insets.NONE if self.mBackground is None else self.mBackground.getOpticalInsets()
        return self.mLayoutInsets

    def setOpticalInsets(self, insets):
        self.mLayoutInsets = insets

    def resetPaddingToInitialValues(self):
        if self._is_rtl_compatibility_mode():
            self.mPaddingLeft = self.mUserPaddingLeftInitial
            self.mPaddingRight = self.mUserPaddingRightInitial
            return
        if self.isLayoutRtl():
            self.mPaddingLeft = self.mUserPaddingEnd if self.mUserPaddingEnd >= 0 else self.mUserPaddingLeftInitial
            self.mPaddingRight = self.mUserPaddingStart if self.mUserPaddingStart >= 0 else self.mUserPaddingRightInitial
        else:
            self.mPaddingLeft = self.mUserPaddingStart if self.mUserPaddingStart >= 0 else self.mUserPaddingLeftInitial
            self.mPaddingRight = self.mUserPaddingEnd if self.mUserPaddingEnd >= 0 else self.mUserPaddingRightInitial

    def _is_padding_resolved(self):
        return (self.mPrivateFlags2 & View.PFLAG2_PADDING_RESOLVED) == View.PFLAG2_PADDING_RESOLVED

    def isPaddingResolved(self):
        return self._is_padding_resolved()

    def resolvePadding(self):
        direction = self.getLayoutDirection()
        if not self._is_rtl_compatibility_mode():
            if self.mBackground is not None and (not self.mLeftPaddingDefined or not self.mRightPaddingDefined):
                padding = Rect()
                self.mBackground.getPadding(padding)
                if not self.mLeftPaddingDefined:
                    self.mUserPaddingLeftInitial = padding.left
                if not self.mRightPaddingDefined:
                    self.mUserPaddingRightInitial = padding.right
            if direction == View.LAYOUT_DIRECTION_RTL:
                self.mUserPaddingRight = self.mUserPaddingStart if self.mUserPaddingStart != View.UNDEFINED_PADDING else self.mUserPaddingRightInitial
                self.mUserPaddingLeft = self.mUserPaddingEnd if self.mUserPaddingEnd != View.UNDEFINED_PADDING else self.mUserPaddingLeftInitial
            else:
                self.mUserPaddingLeft = self.mUserPaddingStart if self.mUserPaddingStart != View.UNDEFINED_PADDING else self.mUserPaddingLeftInitial
                self.mUserPaddingRight = self.mUserPaddingEnd if self.mUserPaddingEnd != View.UNDEFINED_PADDING else self.mUserPaddingRightInitial
            self.mUserPaddingBottom = self.mUserPaddingBottom if self.mUserPaddingBottom >= 0 else self.mPaddingBottom
        self.internalSetPadding(self.mUserPaddingLeft, self.mPaddingTop, self.mUserPaddingRight, self.mUserPaddingBottom)
        self.onRtlPropertiesChanged(direction)
        self.mPrivateFlags2 |= View.PFLAG2_PADDING_RESOLVED

    def resetResolvedPadding(self):
        self._reset_resolved_padding_internal()

    def _reset_resolved_padding_internal(self):
        self.mPrivateFlags2 &= ~View.PFLAG2_PADDING_RESOLVED

    def _is_rtl_compatibility_mode(self):
        return _target_sdk(self.mContext) < 17 or not _has_rtl_support(self.mContext)

    def getRawLayoutDirection(self):
        return (self.mPrivateFlags2 & View.PFLAG2_LAYOUT_DIRECTION_MASK) >> View.PFLAG2_LAYOUT_DIRECTION_MASK_SHIFT

    def setLayoutDirection(self, layout_direction):
        if self.getRawLayoutDirection() != layout_direction:
            self.mPrivateFlags2 &= ~View.PFLAG2_LAYOUT_DIRECTION_MASK
            self.resetRtlProperties()
            self.mPrivateFlags2 |= (int(layout_direction) << View.PFLAG2_LAYOUT_DIRECTION_MASK_SHIFT) & View.PFLAG2_LAYOUT_DIRECTION_MASK
            self.resolveRtlPropertiesIfNeeded()
            self.requestLayout()
            self.invalidate(True)

    def getLayoutDirection(self):
        if _target_sdk(self.mContext) < 17:
            self.mPrivateFlags2 |= View.PFLAG2_LAYOUT_DIRECTION_RESOLVED
            return View.LAYOUT_DIRECTION_RESOLVED_DEFAULT
        resolved = (self.mPrivateFlags2 & View.PFLAG2_LAYOUT_DIRECTION_RESOLVED_RTL) == View.PFLAG2_LAYOUT_DIRECTION_RESOLVED_RTL
        return View.LAYOUT_DIRECTION_RTL if resolved else View.LAYOUT_DIRECTION_LTR

    def isLayoutRtl(self):
        return self.getLayoutDirection() == View.LAYOUT_DIRECTION_RTL

    def resolveRtlPropertiesIfNeeded(self):
        if not self._need_rtl_properties_resolution():
            return False
        if not self.isLayoutDirectionResolved():
            self.resolveLayoutDirection()
            self.resolveLayoutParams()
        if not self.isTextDirectionResolved():
            self.resolveTextDirection()
        if not self.isTextAlignmentResolved():
            self.resolveTextAlignment()
        if not self._are_drawables_resolved():
            self.resolveDrawables()
        if not self._is_padding_resolved():
            self.resolvePadding()
        self.onRtlPropertiesChanged(self.getLayoutDirection())
        return True

    def resetRtlProperties(self):
        self.resetResolvedLayoutDirection()
        self.resetResolvedTextDirection()
        self.resetResolvedTextAlignment()
        self.resetResolvedPadding()
        self.resetResolvedDrawables()

    def _need_rtl_properties_resolution(self):
        return (self.mPrivateFlags2 & View.ALL_RTL_PROPERTIES_RESOLVED) != View.ALL_RTL_PROPERTIES_RESOLVED

    def onRtlPropertiesChanged(self, layout_direction):
        return None

    def resolveLayoutDirection(self):
        self.mPrivateFlags2 &= ~View.PFLAG2_LAYOUT_DIRECTION_RESOLVED_MASK
        if _has_rtl_support(self.mContext):
            raw = (self.mPrivateFlags2 & View.PFLAG2_LAYOUT_DIRECTION_MASK) >> View.PFLAG2_LAYOUT_DIRECTION_MASK_SHIFT
            if raw == View.LAYOUT_DIRECTION_INHERIT:
                if not self.canResolveLayoutDirection():
                    return False
                if not self.mParent.isLayoutDirectionResolved():
                    return False
                if self.mParent.getLayoutDirection() == View.LAYOUT_DIRECTION_RTL:
                    self.mPrivateFlags2 |= View.PFLAG2_LAYOUT_DIRECTION_RESOLVED_RTL
            elif raw == View.LAYOUT_DIRECTION_RTL:
                self.mPrivateFlags2 |= View.PFLAG2_LAYOUT_DIRECTION_RESOLVED_RTL
            elif raw == View.LAYOUT_DIRECTION_LOCALE:
                if _locale_is_rtl():
                    self.mPrivateFlags2 |= View.PFLAG2_LAYOUT_DIRECTION_RESOLVED_RTL
        self.mPrivateFlags2 |= View.PFLAG2_LAYOUT_DIRECTION_RESOLVED
        return True

    def canResolveLayoutDirection(self):
        if self.getRawLayoutDirection() == View.LAYOUT_DIRECTION_INHERIT:
            if self.mParent is not None:
                return bool(self.mParent.canResolveLayoutDirection())
            return False
        return True

    def resetResolvedLayoutDirection(self):
        self.mPrivateFlags2 &= ~View.PFLAG2_LAYOUT_DIRECTION_RESOLVED_MASK

    def isLayoutDirectionInherited(self):
        return self.getRawLayoutDirection() == View.LAYOUT_DIRECTION_INHERIT

    def isLayoutDirectionResolved(self):
        return (self.mPrivateFlags2 & View.PFLAG2_LAYOUT_DIRECTION_RESOLVED) == View.PFLAG2_LAYOUT_DIRECTION_RESOLVED

    def getRawTextDirection(self):
        return (self.mPrivateFlags2 & View.PFLAG2_TEXT_DIRECTION_MASK) >> View.PFLAG2_TEXT_DIRECTION_MASK_SHIFT

    def setTextDirection(self, text_direction):
        if self.getRawTextDirection() != text_direction:
            self.mPrivateFlags2 &= ~View.PFLAG2_TEXT_DIRECTION_MASK
            self.resetResolvedTextDirection()
            self.mPrivateFlags2 |= (int(text_direction) << View.PFLAG2_TEXT_DIRECTION_MASK_SHIFT) & View.PFLAG2_TEXT_DIRECTION_MASK
            self.resolveTextDirection()
            self.onRtlPropertiesChanged(self.getLayoutDirection())
            self.requestLayout()
            self.invalidate(True)

    def getTextDirection(self):
        return (self.mPrivateFlags2 & View.PFLAG2_TEXT_DIRECTION_RESOLVED_MASK) >> View.PFLAG2_TEXT_DIRECTION_RESOLVED_MASK_SHIFT

    def resolveTextDirection(self):
        self.mPrivateFlags2 &= ~(View.PFLAG2_TEXT_DIRECTION_RESOLVED | View.PFLAG2_TEXT_DIRECTION_RESOLVED_MASK)
        if _has_rtl_support(self.mContext):
            raw = self.getRawTextDirection()
            if raw == View.TEXT_DIRECTION_INHERIT:
                if not self.canResolveTextDirection():
                    self.mPrivateFlags2 |= View.PFLAG2_TEXT_DIRECTION_RESOLVED_DEFAULT
                    return False
                if not self.mParent.isTextDirectionResolved():
                    self.mPrivateFlags2 |= View.PFLAG2_TEXT_DIRECTION_RESOLVED_DEFAULT
                    return False
                parent_direction = self.mParent.getTextDirection()
                if parent_direction in (View.TEXT_DIRECTION_FIRST_STRONG, View.TEXT_DIRECTION_ANY_RTL, View.TEXT_DIRECTION_LTR,
                                        View.TEXT_DIRECTION_RTL, View.TEXT_DIRECTION_LOCALE, View.TEXT_DIRECTION_FIRST_STRONG_LTR,
                                        View.TEXT_DIRECTION_FIRST_STRONG_RTL):
                    self.mPrivateFlags2 |= parent_direction << View.PFLAG2_TEXT_DIRECTION_RESOLVED_MASK_SHIFT
                else:
                    self.mPrivateFlags2 |= View.PFLAG2_TEXT_DIRECTION_RESOLVED_DEFAULT
            elif raw in (View.TEXT_DIRECTION_FIRST_STRONG, View.TEXT_DIRECTION_ANY_RTL, View.TEXT_DIRECTION_LTR, View.TEXT_DIRECTION_RTL,
                         View.TEXT_DIRECTION_LOCALE, View.TEXT_DIRECTION_FIRST_STRONG_LTR, View.TEXT_DIRECTION_FIRST_STRONG_RTL):
                self.mPrivateFlags2 |= raw << View.PFLAG2_TEXT_DIRECTION_RESOLVED_MASK_SHIFT
            else:
                self.mPrivateFlags2 |= View.PFLAG2_TEXT_DIRECTION_RESOLVED_DEFAULT
        else:
            self.mPrivateFlags2 |= View.PFLAG2_TEXT_DIRECTION_RESOLVED_DEFAULT
        self.mPrivateFlags2 |= View.PFLAG2_TEXT_DIRECTION_RESOLVED
        return True

    def canResolveTextDirection(self):
        if self.getRawTextDirection() == View.TEXT_DIRECTION_INHERIT:
            if self.mParent is not None:
                return bool(self.mParent.canResolveTextDirection())
            return False
        return True

    def resetResolvedTextDirection(self):
        self.mPrivateFlags2 &= ~(View.PFLAG2_TEXT_DIRECTION_RESOLVED | View.PFLAG2_TEXT_DIRECTION_RESOLVED_MASK)
        self.mPrivateFlags2 |= View.PFLAG2_TEXT_DIRECTION_RESOLVED_DEFAULT

    def isTextDirectionInherited(self):
        return self.getRawTextDirection() == View.TEXT_DIRECTION_INHERIT

    def isTextDirectionResolved(self):
        return (self.mPrivateFlags2 & View.PFLAG2_TEXT_DIRECTION_RESOLVED) == View.PFLAG2_TEXT_DIRECTION_RESOLVED

    def getRawTextAlignment(self):
        return (self.mPrivateFlags2 & View.PFLAG2_TEXT_ALIGNMENT_MASK) >> View.PFLAG2_TEXT_ALIGNMENT_MASK_SHIFT

    def setTextAlignment(self, text_alignment):
        if text_alignment != self.getRawTextAlignment():
            self.mPrivateFlags2 &= ~View.PFLAG2_TEXT_ALIGNMENT_MASK
            self.resetResolvedTextAlignment()
            self.mPrivateFlags2 |= (int(text_alignment) << View.PFLAG2_TEXT_ALIGNMENT_MASK_SHIFT) & View.PFLAG2_TEXT_ALIGNMENT_MASK
            self.resolveTextAlignment()
            self.onRtlPropertiesChanged(self.getLayoutDirection())
            self.requestLayout()
            self.invalidate(True)

    def getTextAlignment(self):
        return (self.mPrivateFlags2 & View.PFLAG2_TEXT_ALIGNMENT_RESOLVED_MASK) >> View.PFLAG2_TEXT_ALIGNMENT_RESOLVED_MASK_SHIFT

    def resolveTextAlignment(self):
        self.mPrivateFlags2 &= ~(View.PFLAG2_TEXT_ALIGNMENT_RESOLVED | View.PFLAG2_TEXT_ALIGNMENT_RESOLVED_MASK)
        known = (View.TEXT_ALIGNMENT_GRAVITY, View.TEXT_ALIGNMENT_TEXT_START, View.TEXT_ALIGNMENT_TEXT_END, View.TEXT_ALIGNMENT_CENTER,
                 View.TEXT_ALIGNMENT_VIEW_START, View.TEXT_ALIGNMENT_VIEW_END)
        if _has_rtl_support(self.mContext):
            raw = self.getRawTextAlignment()
            if raw == View.TEXT_ALIGNMENT_INHERIT:
                if not self.canResolveTextAlignment():
                    self.mPrivateFlags2 |= View.PFLAG2_TEXT_ALIGNMENT_RESOLVED_DEFAULT
                    return False
                if not self.mParent.isTextAlignmentResolved():
                    self.mPrivateFlags2 |= View.PFLAG2_TEXT_ALIGNMENT_RESOLVED_DEFAULT
                    return False
                parent_alignment = self.mParent.getTextAlignment()
                if parent_alignment in known:
                    self.mPrivateFlags2 |= parent_alignment << View.PFLAG2_TEXT_ALIGNMENT_RESOLVED_MASK_SHIFT
                else:
                    self.mPrivateFlags2 |= View.PFLAG2_TEXT_ALIGNMENT_RESOLVED_DEFAULT
            elif raw in known:
                self.mPrivateFlags2 |= raw << View.PFLAG2_TEXT_ALIGNMENT_RESOLVED_MASK_SHIFT
            else:
                self.mPrivateFlags2 |= View.PFLAG2_TEXT_ALIGNMENT_RESOLVED_DEFAULT
        else:
            self.mPrivateFlags2 |= View.PFLAG2_TEXT_ALIGNMENT_RESOLVED_DEFAULT
        self.mPrivateFlags2 |= View.PFLAG2_TEXT_ALIGNMENT_RESOLVED
        return True

    def canResolveTextAlignment(self):
        if self.getRawTextAlignment() == View.TEXT_ALIGNMENT_INHERIT:
            if self.mParent is not None:
                return bool(self.mParent.canResolveTextAlignment())
            return False
        return True

    def resetResolvedTextAlignment(self):
        self.mPrivateFlags2 &= ~(View.PFLAG2_TEXT_ALIGNMENT_RESOLVED | View.PFLAG2_TEXT_ALIGNMENT_RESOLVED_MASK)
        self.mPrivateFlags2 |= View.PFLAG2_TEXT_ALIGNMENT_RESOLVED_DEFAULT

    def isTextAlignmentInherited(self):
        return self.getRawTextAlignment() == View.TEXT_ALIGNMENT_INHERIT

    def isTextAlignmentResolved(self):
        return (self.mPrivateFlags2 & View.PFLAG2_TEXT_ALIGNMENT_RESOLVED) == View.PFLAG2_TEXT_ALIGNMENT_RESOLVED

    def resolveDrawables(self):
        if not self.isLayoutDirectionResolved() and self.getRawLayoutDirection() == View.LAYOUT_DIRECTION_INHERIT:
            return
        direction = self.getLayoutDirection() if self.isLayoutDirectionResolved() else self.getRawLayoutDirection()
        if self.mBackground is not None:
            self.mBackground.setLayoutDirection(direction)
        if self.mForegroundInfo is not None and self.mForegroundInfo.mDrawable is not None:
            self.mForegroundInfo.mDrawable.setLayoutDirection(direction)
        if self.mDefaultFocusHighlight is not None:
            self.mDefaultFocusHighlight.setLayoutDirection(direction)
        self.mPrivateFlags2 |= View.PFLAG2_DRAWABLE_RESOLVED
        self.onResolveDrawables(direction)

    def _are_drawables_resolved(self):
        return (self.mPrivateFlags2 & View.PFLAG2_DRAWABLE_RESOLVED) == View.PFLAG2_DRAWABLE_RESOLVED

    def onResolveDrawables(self, layout_direction):
        return None

    def resetResolvedDrawables(self):
        self.mPrivateFlags2 &= ~View.PFLAG2_DRAWABLE_RESOLVED

    def fitSystemWindows(self, insets):
        if (self.mPrivateFlags3 & View.PFLAG3_APPLYING_INSETS) == 0:
            if insets is None:
                return False
            try:
                self.mPrivateFlags3 |= View.PFLAG3_FITTING_SYSTEM_WINDOWS
                return self.dispatchApplyWindowInsets(WindowInsets(insets)).isConsumed()
            finally:
                self.mPrivateFlags3 &= ~View.PFLAG3_FITTING_SYSTEM_WINDOWS
        return self._fit_system_windows_int(insets)

    def _fit_system_windows_int(self, insets):
        if (self.mViewFlags & View.FITS_SYSTEM_WINDOWS) == View.FITS_SYSTEM_WINDOWS:
            local = Rect()
            result = self.computeFitSystemWindows(insets, local)
            self._apply_insets(local)
            return result
        return False

    def _apply_insets(self, insets):
        self.mUserPaddingStart = View.UNDEFINED_PADDING
        self.mUserPaddingEnd = View.UNDEFINED_PADDING
        self.mUserPaddingLeftInitial = insets.left
        self.mUserPaddingRightInitial = insets.right
        self.internalSetPadding(insets.left, insets.top, insets.right, insets.bottom)

    def onApplyWindowInsets(self, insets):
        if (self.mPrivateFlags4 & View.PFLAG4_FRAMEWORK_OPTIONAL_FITS_SYSTEM_WINDOWS) != 0 and (self.mViewFlags & View.FITS_SYSTEM_WINDOWS) != 0:
            local = Rect()
            result = self.computeSystemWindowInsets(insets, local)
            self._apply_insets(local)
            return result
        if (self.mPrivateFlags3 & View.PFLAG3_FITTING_SYSTEM_WINDOWS) == 0:
            if self.fitSystemWindows(insets.getSystemWindowInsetsAsRect()):
                return insets.consumeSystemWindowInsets()
        elif self._fit_system_windows_int(insets.getSystemWindowInsetsAsRect()):
            return insets.consumeSystemWindowInsets()
        return insets

    def dispatchApplyWindowInsets(self, insets):
        try:
            self.mPrivateFlags3 |= View.PFLAG3_APPLYING_INSETS
            if self.mListenerInfo is not None and self.mListenerInfo.mOnApplyWindowInsetsListener is not None:
                return call(self.mListenerInfo.mOnApplyWindowInsetsListener, 'onApplyWindowInsets', self, insets)
            return self.onApplyWindowInsets(insets)
        finally:
            self.mPrivateFlags3 &= ~View.PFLAG3_APPLYING_INSETS

    def getRootWindowInsets(self):
        if self.mAttachInfo is not None:
            return self.mAttachInfo.mViewRootImpl.getWindowInsets(False)
        return None

    def computeFitSystemWindows(self, inout_insets, out_local_insets):
        inner = self.computeSystemWindowInsets(WindowInsets(inout_insets), out_local_insets)
        inout_insets.set(inner.getSystemWindowInsetsAsRect())
        return inner.isSystemWindowInsetsConsumed()

    def computeSystemWindowInsets(self, insets, out_local_insets):
        optional = (self.mViewFlags & View.OPTIONAL_FITS_SYSTEM_WINDOWS) != 0 or (self.mPrivateFlags4 & View.PFLAG4_FRAMEWORK_OPTIONAL_FITS_SYSTEM_WINDOWS) != 0
        if optional and self.mAttachInfo is not None:
            listener = self.mAttachInfo.mContentOnApplyWindowInsetsListener
            if listener is None:
                out_local_insets.setEmpty()
                return insets
            applied, remaining = listener(self, insets)
            out_local_insets.set(applied.toRect())
            return remaining
        out_local_insets.set(insets.getSystemWindowInsetsAsRect())
        return insets.consumeSystemWindowInsets().inset(out_local_insets)

    def setFitsSystemWindows(self, fit):
        self.setFlags(View.FITS_SYSTEM_WINDOWS if fit else 0, View.FITS_SYSTEM_WINDOWS)

    def getFitsSystemWindows(self):
        return (self.mViewFlags & View.FITS_SYSTEM_WINDOWS) == View.FITS_SYSTEM_WINDOWS

    def fitsSystemWindows(self):
        return self.getFitsSystemWindows()

    def requestFitSystemWindows(self):
        if self.mParent is not None:
            self.mParent.requestFitSystemWindows()

    def requestApplyInsets(self):
        self.requestFitSystemWindows()

    def makeOptionalFitsSystemWindows(self):
        self.setFlags(View.OPTIONAL_FITS_SYSTEM_WINDOWS, View.OPTIONAL_FITS_SYSTEM_WINDOWS)

    def makeFrameworkOptionalFitsSystemWindows(self):
        self.mPrivateFlags4 |= View.PFLAG4_FRAMEWORK_OPTIONAL_FITS_SYSTEM_WINDOWS

    def isFrameworkOptionalFitsSystemWindows(self):
        return (self.mPrivateFlags4 & View.PFLAG4_FRAMEWORK_OPTIONAL_FITS_SYSTEM_WINDOWS) != 0

    def setSystemUiVisibility(self, visibility):
        if visibility != self.mSystemUiVisibility:
            self.mSystemUiVisibility = int(visibility)
            if self.mParent is not None and self.mAttachInfo is not None and not self.mAttachInfo.mRecomputeGlobalAttributes:
                self.mParent.recomputeViewAttributes(self)

    def getSystemUiVisibility(self):
        return self.mSystemUiVisibility

    def getWindowSystemUiVisibility(self):
        return self.mAttachInfo.mSystemUiVisibility if self.mAttachInfo is not None else 0

    def onWindowSystemUiVisibilityChanged(self, visible):
        return None

    def dispatchWindowSystemUiVisiblityChanged(self, visible):
        self.onWindowSystemUiVisibilityChanged(visible)

    def dispatchSystemUiVisibilityChanged(self, visibility):
        info = self.mListenerInfo
        if info is not None and info.mOnSystemUiVisibilityChangeListener is not None:
            call(info.mOnSystemUiVisibilityChangeListener, 'onSystemUiVisibilityChange', visibility & View.PUBLIC_STATUS_BAR_VISIBILITY_MASK)

    def _need_global_attributes_update(self, force):
        info = self.mAttachInfo
        if info is not None and not info.mRecomputeGlobalAttributes:
            if force or info.mKeepScreenOn or info.mSystemUiVisibility != 0 or info.mHasSystemUiListeners:
                info.mRecomputeGlobalAttributes = True

    def _dispatch_collect_view_attributes(self, attach_info, visibility):
        self._perform_collect_view_attributes(attach_info, visibility)

    def _perform_collect_view_attributes(self, attach_info, visibility):
        if (visibility & View.VISIBILITY_MASK) == View.VISIBLE:
            if (self.mViewFlags & View.KEEP_SCREEN_ON) == View.KEEP_SCREEN_ON:
                attach_info.mKeepScreenOn = True
            attach_info.mSystemUiVisibility |= self.mSystemUiVisibility
            info = self.mListenerInfo
            if info is not None and info.mOnSystemUiVisibilityChangeListener is not None:
                attach_info.mHasSystemUiListeners = True

    def _can_take_focus(self):
        return (self.mViewFlags & View.VISIBILITY_MASK) == View.VISIBLE and (self.mViewFlags & View.FOCUSABLE) == View.FOCUSABLE \
            and (self.mViewFlags & View.ENABLED_MASK) == View.ENABLED and (View.sCanFocusZeroSized or not self._is_layout_valid() or self._has_size())

    def isFocused(self):
        return (self.mPrivateFlags & View.PFLAG_FOCUSED) != 0

    def hasFocus(self):
        return (self.mPrivateFlags & View.PFLAG_FOCUSED) != 0

    def findFocus(self):
        return self if (self.mPrivateFlags & View.PFLAG_FOCUSED) != 0 else None

    def hasFocusable(self, *arguments):
        if arguments:
            allow_auto_focus, dispatch_explicit = arguments
        else:
            allow_auto_focus, dispatch_explicit = not View.sHasFocusableExcludeAutoFocusable, False
        return self._has_focusable(allow_auto_focus, dispatch_explicit)

    def hasExplicitFocusable(self):
        return self._has_focusable(False, True)

    def _has_focusable(self, allow_auto_focus, dispatch_explicit):
        if not self.isFocusableInTouchMode():
            parent = self.mParent
            while _is_group(parent):
                if parent._should_block_focus_for_touchscreen():
                    return False
                parent = parent.getParent()
        if (self.mViewFlags & View.VISIBILITY_MASK) != View.VISIBLE or (self.mViewFlags & View.ENABLED_MASK) != View.ENABLED:
            return False
        return (allow_auto_focus or self.getFocusable() != View.FOCUSABLE_AUTO) and self.isFocusable()

    def _handle_focus_gain_internal(self, direction, previously_focused_rect):
        if (self.mPrivateFlags & View.PFLAG_FOCUSED) == 0:
            self.mPrivateFlags |= View.PFLAG_FOCUSED
            old_focus = self.getRootView().findFocus() if self.mAttachInfo is not None else None
            if self.mParent is not None:
                self.mParent.requestChildFocus(self, self)
            if self.mAttachInfo is not None:
                self.mAttachInfo.mTreeObserver.dispatchOnGlobalFocusChange(old_focus, self)
            self.onFocusChanged(True, direction, previously_focused_rect)
            self.refreshDrawableState()

    def requestFocus(self, direction=None, previously_focused_rect=None):
        if direction is None:
            direction = View.FOCUS_DOWN
        return self._request_focus_no_search(int(direction), previously_focused_rect)

    def _request_focus_no_search(self, direction, previously_focused_rect):
        if not self._can_take_focus():
            return False
        if self.isInTouchMode() and View.FOCUSABLE_IN_TOUCH_MODE != (self.mViewFlags & View.FOCUSABLE_IN_TOUCH_MODE):
            return False
        if self._has_ancestor_that_blocks_descendant_focus():
            return False
        if not self._is_layout_valid():
            self.mPrivateFlags |= View.PFLAG_WANTS_FOCUS
        else:
            self._clear_parents_want_focus()
        self._handle_focus_gain_internal(direction, previously_focused_rect)
        return True

    def requestFocusFromTouch(self):
        if self.isInTouchMode():
            view_root = self.getViewRootImpl()
            if view_root is not None:
                view_root.ensureTouchMode(False)
        return self.requestFocus(View.FOCUS_DOWN)

    def restoreDefaultFocus(self):
        return self.requestFocus(View.FOCUS_DOWN)

    def restoreFocusInCluster(self, direction):
        if self.restoreDefaultFocus():
            return True
        return self.requestFocus(direction)

    def restoreFocusNotInCluster(self):
        return self.requestFocus(View.FOCUS_DOWN)

    def _clear_parents_want_focus(self):
        if isinstance(self.mParent, View):
            self.mParent.mPrivateFlags &= ~View.PFLAG_WANTS_FOCUS
            self.mParent._clear_parents_want_focus()

    def _has_ancestor_that_blocks_descendant_focus(self):
        focusable_in_touch_mode = self.isFocusableInTouchMode()
        ancestor = self.mParent
        group = _view_group()
        while isinstance(ancestor, group):
            if ancestor.getDescendantFocusability() == group.FOCUS_BLOCK_DESCENDANTS or (not focusable_in_touch_mode and ancestor._should_block_focus_for_touchscreen()):
                return True
            ancestor = ancestor.getParent()
        return False

    def clearFocus(self):
        refocus = View.sAlwaysAssignFocus or not self.isInTouchMode()
        self._clear_focus_internal(None, True, refocus)

    def _clear_focus_internal(self, focused, propagate, refocus):
        if (self.mPrivateFlags & View.PFLAG_FOCUSED) != 0:
            self.mPrivateFlags &= ~View.PFLAG_FOCUSED
            self._clear_parents_want_focus()
            if propagate and self.mParent is not None:
                self.mParent.clearChildFocus(self)
            self.onFocusChanged(False, 0, None)
            self.refreshDrawableState()
            if propagate and (not refocus or not self._root_view_request_focus()):
                self._notify_global_focus_cleared(self)

    def _notify_global_focus_cleared(self, old_focus):
        if old_focus is not None and self.mAttachInfo is not None:
            self.mAttachInfo.mTreeObserver.dispatchOnGlobalFocusChange(old_focus, None)

    def _root_view_request_focus(self):
        root = self.getRootView()
        return root is not None and root.requestFocus()

    def _un_focus(self, focused):
        self._clear_focus_internal(focused, False, False)

    def onFocusChanged(self, gain_focus, direction, previously_focused_rect):
        if not gain_focus:
            if self.isPressed():
                self.setPressed(False)
            if self.hasWindowFocus() and self.mAttachInfo is not None:
                self.mAttachInfo.mViewRootImpl._on_view_focus_changed(self, False)
            self.onFocusLost()
        elif self.hasWindowFocus() and self.mAttachInfo is not None:
            self.mAttachInfo.mViewRootImpl._on_view_focus_changed(self, True)
        self.invalidate(True)
        info = self.mListenerInfo
        if info is not None and info.mOnFocusChangeListener is not None:
            call(info.mOnFocusChangeListener, 'onFocusChange', self, bool(gain_focus))
        if self.mAttachInfo is not None:
            self.mAttachInfo.mKeyDispatchState.reset(self)

    def onFocusLost(self):
        self._reset_pressed_state()

    def _reset_pressed_state(self):
        if (self.mViewFlags & View.ENABLED_MASK) == View.DISABLED:
            return
        if self.isPressed():
            self.setPressed(False)
            if not self.mHasPerformedLongPress:
                self._remove_long_press_callback()

    def focusSearch(self, direction):
        if self.mParent is not None:
            return self.mParent.focusSearch(self, direction)
        return None

    def dispatchUnhandledMove(self, focused, direction):
        return False

    def isKeyboardNavigationCluster(self):
        return (self.mPrivateFlags3 & View.PFLAG3_CLUSTER) != 0

    def setKeyboardNavigationCluster(self, is_cluster):
        if is_cluster:
            self.mPrivateFlags3 |= View.PFLAG3_CLUSTER
        else:
            self.mPrivateFlags3 &= ~View.PFLAG3_CLUSTER

    def _find_keyboard_navigation_cluster(self):
        if isinstance(self.mParent, View):
            cluster = self.mParent._find_keyboard_navigation_cluster()
            if cluster is not None:
                return cluster
            if self.isKeyboardNavigationCluster():
                return self
        return None

    def isFocusedByDefault(self):
        return (self.mPrivateFlags3 & View.PFLAG3_FOCUSED_BY_DEFAULT) != 0

    def setFocusedByDefault(self, focused_by_default):
        if bool(focused_by_default) == ((self.mPrivateFlags3 & View.PFLAG3_FOCUSED_BY_DEFAULT) != 0):
            return
        if focused_by_default:
            self.mPrivateFlags3 |= View.PFLAG3_FOCUSED_BY_DEFAULT
        else:
            self.mPrivateFlags3 &= ~View.PFLAG3_FOCUSED_BY_DEFAULT
        if _is_group(self.mParent):
            if focused_by_default:
                self.mParent._set_default_focus(self)
            else:
                self.mParent._clear_default_focus(self)

    def _has_default_focus(self):
        return self.isFocusedByDefault()

    def setDefaultFocusHighlightEnabled(self, enabled):
        self.mDefaultFocusHighlightEnabled = bool(enabled)

    def getDefaultFocusHighlightEnabled(self):
        return self.mDefaultFocusHighlightEnabled

    def getFocusables(self, direction):
        result = jcollections.ArrayList()
        self.addFocusables(result, direction)
        return result

    def addFocusables(self, views, direction, *focusable_mode):
        if not focusable_mode:
            self.addFocusables(views, direction, View.FOCUSABLES_TOUCH_MODE if self.isInTouchMode() else View.FOCUSABLES_ALL)
            return
        if views is None:
            return
        if not self._can_take_focus():
            return
        if (focusable_mode[0] & View.FOCUSABLES_TOUCH_MODE) == View.FOCUSABLES_TOUCH_MODE and not self.isFocusableInTouchMode():
            return
        views.add(self)

    def getTouchables(self):
        result = jcollections.ArrayList()
        self.addTouchables(result)
        return result

    def addTouchables(self, views):
        flags = self.mViewFlags
        if ((flags & View.CLICKABLE) == View.CLICKABLE or (flags & View.LONG_CLICKABLE) == View.LONG_CLICKABLE
                or (flags & View.CONTEXT_CLICKABLE) == View.CONTEXT_CLICKABLE) and (flags & View.ENABLED_MASK) == View.ENABLED:
            views.add(self)

    def getFocusedRect(self, rect):
        self.getDrawingRect(rect)

    def requestRectangleOnScreen(self, rectangle, immediate=False):
        if self.mParent is None:
            return False
        child = self
        position = RectF()
        position.set(rectangle)
        parent = self.mParent
        scrolled = False
        while parent is not None:
            rectangle.set(_trunc(position.left), _trunc(position.top), _trunc(position.right), _trunc(position.bottom))
            scrolled = bool(parent.requestChildRectangleOnScreen(child, rectangle, bool(immediate))) or scrolled
            if not isinstance(parent, View):
                break
            position.offset(child.mLeft - child.getScrollX(), child.mTop - child.getScrollY())
            child = parent
            parent = child.getParent()
        return scrolled

    def dispatchWindowFocusChanged(self, has_focus):
        self.onWindowFocusChanged(has_focus)

    def onWindowFocusChanged(self, has_window_focus):
        if not has_window_focus:
            if self.isPressed():
                self.setPressed(False)
            self.mPrivateFlags3 &= ~View.PFLAG3_FINGER_DOWN
            self._remove_long_press_callback()
            self._remove_tap_callback()
            self.onFocusLost()
        self.refreshDrawableState()

    def hasWindowFocus(self):
        return self.mAttachInfo is not None and self.mAttachInfo.mHasWindowFocus

    def dispatchVisibilityChanged(self, changed_view, visibility):
        self.onVisibilityChanged(changed_view, visibility)

    def onVisibilityChanged(self, changed_view, visibility):
        return None

    def dispatchDisplayHint(self, hint):
        self.onDisplayHint(hint)

    def onDisplayHint(self, hint):
        return None

    def dispatchWindowVisibilityChanged(self, visibility):
        self.onWindowVisibilityChanged(visibility)

    def onWindowVisibilityChanged(self, visibility):
        if visibility == View.VISIBLE:
            self._initial_awaken_scroll_bars()

    def isAggregatedVisible(self):
        return (self.mPrivateFlags3 & View.PFLAG3_AGGREGATED_VISIBLE) != 0

    def _dispatch_visibility_aggregated(self, is_visible):
        this_visible = self.getVisibility() == View.VISIBLE
        if this_visible or not is_visible:
            self.onVisibilityAggregated(is_visible)
        return this_visible and is_visible

    def onVisibilityAggregated(self, is_visible):
        is_visible = bool(is_visible)
        self.mPrivateFlags3 = (self.mPrivateFlags3 | View.PFLAG3_AGGREGATED_VISIBLE) if is_visible else (self.mPrivateFlags3 & ~View.PFLAG3_AGGREGATED_VISIBLE)
        if is_visible and self.mAttachInfo is not None:
            self._initial_awaken_scroll_bars()
        for drawable in (self.mBackground, self.mDefaultFocusHighlight, self.mForegroundInfo.mDrawable if self.mForegroundInfo is not None else None):
            if drawable is not None and is_visible != drawable.isVisible():
                drawable.setVisible(is_visible, False)

    def getWindowVisibility(self):
        return self.mAttachInfo.mWindowVisibility if self.mAttachInfo is not None else View.GONE

    def getWindowVisibleDisplayFrame(self, rect):
        if self.mAttachInfo is not None:
            self.mAttachInfo.mViewRootImpl.getWindowVisibleDisplayFrame(rect)
            return
        metrics = self.mResources.getDisplayMetrics() if self.mResources is not None else None
        rect.set(0, 0, metrics.widthPixels if metrics is not None else 0, metrics.heightPixels if metrics is not None else 0)

    def dispatchConfigurationChanged(self, configuration):
        self.onConfigurationChanged(configuration)

    def onConfigurationChanged(self, configuration):
        return None

    def dispatchKeyEventPreIme(self, event):
        return self.onKeyPreIme(event.getKeyCode(), event)

    def dispatchKeyEvent(self, event):
        info = self.mListenerInfo
        if info is not None and info.mOnKeyListener is not None and (self.mViewFlags & View.ENABLED_MASK) == View.ENABLED \
                and call(info.mOnKeyListener, 'onKey', self, event.getKeyCode(), event):
            return True
        if event.dispatch(self, self.mAttachInfo.mKeyDispatchState if self.mAttachInfo is not None else None, self):
            return True
        return False

    def dispatchKeyShortcutEvent(self, event):
        return self.onKeyShortcut(event.getKeyCode(), event)

    def getKeyDispatcherState(self):
        return self.mAttachInfo.mKeyDispatchState if self.mAttachInfo is not None else None

    def onKeyPreIme(self, key_code, event):
        return False

    def onKeyDown(self, key_code, event):
        if KeyEvent.isConfirmKey(key_code) and event.hasNoModifiers():
            if (self.mViewFlags & View.ENABLED_MASK) == View.DISABLED:
                return True
            if event.getRepeatCount() == 0:
                clickable = (self.mViewFlags & View.CLICKABLE) == View.CLICKABLE or (self.mViewFlags & View.LONG_CLICKABLE) == View.LONG_CLICKABLE
                if clickable or (self.mViewFlags & View.TOOLTIP) == View.TOOLTIP:
                    x = _f(self.getWidth() / 2.0)
                    y = _f(self.getHeight() / 2.0)
                    if clickable:
                        self._set_pressed(True, x, y)
                    self._check_for_long_click(ViewConfiguration.getLongPressTimeout(), x, y, 0)
                    return True
        return False

    def onKeyLongPress(self, key_code, event):
        return False

    def onKeyUp(self, key_code, event):
        if KeyEvent.isConfirmKey(key_code) and event.hasNoModifiers():
            if (self.mViewFlags & View.ENABLED_MASK) == View.DISABLED:
                return True
            if (self.mViewFlags & View.CLICKABLE) == View.CLICKABLE and self.isPressed():
                self.setPressed(False)
                if not self.mHasPerformedLongPress:
                    self._remove_long_press_callback()
                    if not event.isCanceled():
                        return self._perform_click_internal()
        return False

    def onKeyMultiple(self, key_code, repeat_count, event):
        return False

    def onKeyShortcut(self, key_code, event):
        return False

    def onCheckIsTextEditor(self):
        return False

    def onCreateInputConnection(self, out_attrs):
        return None

    def checkInputConnectionProxy(self, view):
        return False

    def dispatchPointerEvent(self, event):
        if event.isTouchEvent():
            return self.dispatchTouchEvent(event)
        return self.dispatchGenericMotionEvent(event)

    def dispatchTouchEvent(self, event):
        result = False
        action_masked = event.getActionMasked()
        if action_masked == MotionEvent.ACTION_DOWN:
            self.stopNestedScroll()
        if self.onFilterTouchEventForSecurity(event):
            info = self.mListenerInfo
            if info is not None and info.mOnTouchListener is not None and (self.mViewFlags & View.ENABLED_MASK) == View.ENABLED \
                    and call(info.mOnTouchListener, 'onTouch', self, event):
                result = True
            if not result and self.onTouchEvent(event):
                result = True
        if action_masked == MotionEvent.ACTION_UP or action_masked == MotionEvent.ACTION_CANCEL or (action_masked == MotionEvent.ACTION_DOWN and not result):
            self.stopNestedScroll()
        return bool(result)

    def canReceivePointerEvents(self):
        return (self.mViewFlags & View.VISIBILITY_MASK) == View.VISIBLE or self.getAnimation() is not None

    def onFilterTouchEventForSecurity(self, event):
        if (self.mViewFlags & View.FILTER_TOUCHES_WHEN_OBSCURED) != 0 and (event.getFlags() & MotionEvent.FLAG_WINDOW_IS_OBSCURED) != 0:
            return False
        return True

    def dispatchGenericMotionEvent(self, event):
        source = event.getSource()
        if (source & InputDevice.SOURCE_CLASS_POINTER) != 0:
            action = event.getAction()
            if action in (MotionEvent.ACTION_HOVER_ENTER, MotionEvent.ACTION_HOVER_MOVE, MotionEvent.ACTION_HOVER_EXIT):
                if self.dispatchHoverEvent(event):
                    return True
            elif self.dispatchGenericPointerEvent(event):
                return True
        elif self.dispatchGenericFocusedEvent(event):
            return True
        if self._dispatch_generic_motion_event_internal(event):
            return True
        return False

    def _dispatch_generic_motion_event_internal(self, event):
        info = self.mListenerInfo
        if info is not None and info.mOnGenericMotionListener is not None and (self.mViewFlags & View.ENABLED_MASK) == View.ENABLED \
                and call(info.mOnGenericMotionListener, 'onGenericMotion', self, event):
            return True
        return bool(self.onGenericMotionEvent(event))

    def dispatchGenericPointerEvent(self, event):
        return False

    def dispatchGenericFocusedEvent(self, event):
        return False

    def onGenericMotionEvent(self, event):
        return False

    def dispatchHoverEvent(self, event):
        info = self.mListenerInfo
        if info is not None and info.mOnHoverListener is not None and (self.mViewFlags & View.ENABLED_MASK) == View.ENABLED \
                and call(info.mOnHoverListener, 'onHover', self, event):
            return True
        return bool(self.onHoverEvent(event))

    def onHoverEvent(self, event):
        action = event.getActionMasked()
        if not self._has_hovered_child():
            if self._is_hoverable():
                if action == MotionEvent.ACTION_HOVER_ENTER:
                    self.setHovered(True)
                elif action == MotionEvent.ACTION_HOVER_EXIT:
                    self.setHovered(False)
            return self._is_hoverable() or (self.mViewFlags & View.TOOLTIP) == View.TOOLTIP
        return False

    def _has_hovered_child(self):
        return False

    def _is_hoverable(self):
        flags = self.mViewFlags
        if (flags & View.ENABLED_MASK) == View.DISABLED:
            return False
        return (flags & View.CLICKABLE) == View.CLICKABLE or (flags & View.LONG_CLICKABLE) == View.LONG_CLICKABLE or (flags & View.CONTEXT_CLICKABLE) == View.CONTEXT_CLICKABLE

    def isHovered(self):
        return (self.mPrivateFlags & View.PFLAG_HOVERED) != 0

    def setHovered(self, hovered):
        if hovered:
            if (self.mPrivateFlags & View.PFLAG_HOVERED) == 0:
                self.mPrivateFlags |= View.PFLAG_HOVERED
                self.refreshDrawableState()
                self.onHoverChanged(True)
        elif (self.mPrivateFlags & View.PFLAG_HOVERED) != 0:
            self.mPrivateFlags &= ~View.PFLAG_HOVERED
            self.refreshDrawableState()
            self.onHoverChanged(False)

    def onHoverChanged(self, hovered):
        return None

    def onTouchEvent(self, event):
        x = event.getX()
        y = event.getY()
        flags = self.mViewFlags
        action = event.getAction()
        clickable = (flags & View.CLICKABLE) == View.CLICKABLE or (flags & View.LONG_CLICKABLE) == View.LONG_CLICKABLE or (flags & View.CONTEXT_CLICKABLE) == View.CONTEXT_CLICKABLE
        if (flags & View.ENABLED_MASK) == View.DISABLED and (self.mPrivateFlags4 & View.PFLAG4_ALLOW_CLICK_WHEN_DISABLED) == 0:
            if action == MotionEvent.ACTION_UP and (self.mPrivateFlags & View.PFLAG_PRESSED) != 0:
                self.setPressed(False)
            self.mPrivateFlags3 &= ~View.PFLAG3_FINGER_DOWN
            return clickable
        if self.mTouchDelegate is not None and self.mTouchDelegate.onTouchEvent(event):
            return True
        if not (clickable or (flags & View.TOOLTIP) == View.TOOLTIP):
            return False
        if action == MotionEvent.ACTION_UP:
            self.mPrivateFlags3 &= ~View.PFLAG3_FINGER_DOWN
            if not clickable:
                self._remove_tap_callback()
                self._remove_long_press_callback()
                self.mInContextButtonPress = False
                self.mHasPerformedLongPress = False
                self.mIgnoreNextUpEvent = False
                return True
            prepressed = (self.mPrivateFlags & View.PFLAG_PREPRESSED) != 0
            if (self.mPrivateFlags & View.PFLAG_PRESSED) != 0 or prepressed:
                focus_taken = False
                if self.isFocusable() and self.isFocusableInTouchMode() and not self.isFocused():
                    focus_taken = self.requestFocus()
                if prepressed:
                    self._set_pressed(True, x, y)
                if not self.mHasPerformedLongPress and not self.mIgnoreNextUpEvent:
                    self._remove_long_press_callback()
                    if not focus_taken:
                        if self.mPerformClick is None:
                            self.mPerformClick = _PerformClick(self)
                        if not self.post(self.mPerformClick):
                            self._perform_click_internal()
                if self.mUnsetPressedState is None:
                    self.mUnsetPressedState = _UnsetPressedState(self)
                if prepressed:
                    self.postDelayed(self.mUnsetPressedState, ViewConfiguration.getPressedStateDuration())
                elif not self.post(self.mUnsetPressedState):
                    self.mUnsetPressedState.run()
                self._remove_tap_callback()
            self.mIgnoreNextUpEvent = False
        elif action == MotionEvent.ACTION_DOWN:
            if event.getSource() == InputDevice.SOURCE_TOUCHSCREEN:
                self.mPrivateFlags3 |= View.PFLAG3_FINGER_DOWN
            self.mHasPerformedLongPress = False
            if not clickable:
                self._check_for_long_click(ViewConfiguration.getLongPressTimeout(), x, y, 0)
                return True
            if self.performButtonActionOnTouchDown(event):
                return True
            if self.isInScrollingContainer():
                self.mPrivateFlags |= View.PFLAG_PREPRESSED
                if self.mPendingCheckForTap is None:
                    self.mPendingCheckForTap = _CheckForTap(self)
                self.mPendingCheckForTap.x = event.getX()
                self.mPendingCheckForTap.y = event.getY()
                self.postDelayed(self.mPendingCheckForTap, ViewConfiguration.getTapTimeout())
            else:
                self._set_pressed(True, x, y)
                self._check_for_long_click(ViewConfiguration.getLongPressTimeout(), x, y, 0)
        elif action == MotionEvent.ACTION_CANCEL:
            if clickable:
                self.setPressed(False)
            self._remove_tap_callback()
            self._remove_long_press_callback()
            self.mInContextButtonPress = False
            self.mHasPerformedLongPress = False
            self.mIgnoreNextUpEvent = False
            self.mPrivateFlags3 &= ~View.PFLAG3_FINGER_DOWN
        elif action == MotionEvent.ACTION_MOVE:
            if clickable:
                self.drawableHotspotChanged(x, y)
            classification = event.getClassification()
            ambiguous = classification == MotionEvent.CLASSIFICATION_AMBIGUOUS_GESTURE
            touch_slop = self.mTouchSlop
            if ambiguous and self._has_pending_long_press_callback():
                if not self.pointInView(x, y, touch_slop):
                    self._remove_long_press_callback()
                    delay = int(ViewConfiguration.getLongPressTimeout() * self.mAmbiguousGestureMultiplier)
                    delay -= event.getEventTime() - event.getDownTime()
                    self._check_for_long_click(delay, x, y, 0)
                touch_slop = touch_slop * self.mAmbiguousGestureMultiplier
            if not self.pointInView(x, y, touch_slop):
                self._remove_tap_callback()
                self._remove_long_press_callback()
                if (self.mPrivateFlags & View.PFLAG_PRESSED) != 0:
                    self.setPressed(False)
                self.mPrivateFlags3 &= ~View.PFLAG3_FINGER_DOWN
            if classification == MotionEvent.CLASSIFICATION_DEEP_PRESS and self._has_pending_long_press_callback():
                self._remove_long_press_callback()
                self._check_for_long_click(0, x, y, 0)
        return True

    def isInScrollingContainer(self):
        parent = self.getParent()
        while _is_group(parent):
            if parent.shouldDelayChildPressedState():
                return True
            parent = parent.getParent()
        return False

    def _remove_long_press_callback(self):
        if self.mPendingCheckForLongPress is not None:
            self.removeCallbacks(self.mPendingCheckForLongPress)

    def _has_pending_long_press_callback(self):
        if self.mPendingCheckForLongPress is None or self.mAttachInfo is None:
            return False
        return self.mAttachInfo.mHandler.hasCallbacks(self.mPendingCheckForLongPress)

    def _remove_perform_click_callback(self):
        if self.mPerformClick is not None:
            self.removeCallbacks(self.mPerformClick)

    def _remove_unset_press_callback(self):
        if (self.mPrivateFlags & View.PFLAG_PRESSED) != 0 and self.mUnsetPressedState is not None:
            self.setPressed(False)
            self.removeCallbacks(self.mUnsetPressedState)

    def _remove_tap_callback(self):
        if self.mPendingCheckForTap is not None:
            self.mPrivateFlags &= ~View.PFLAG_PREPRESSED
            self.removeCallbacks(self.mPendingCheckForTap)

    def cancelLongPress(self):
        self._remove_long_press_callback()
        self._remove_tap_callback()

    def _check_for_long_click(self, delay, x, y, classification):
        if (self.mViewFlags & View.LONG_CLICKABLE) == View.LONG_CLICKABLE or (self.mViewFlags & View.TOOLTIP) == View.TOOLTIP:
            self.mHasPerformedLongPress = False
            if self.mPendingCheckForLongPress is None:
                self.mPendingCheckForLongPress = _CheckForLongPress(self)
            self.mPendingCheckForLongPress.setAnchor(x, y)
            self.mPendingCheckForLongPress.rememberWindowAttachCount()
            self.mPendingCheckForLongPress.rememberPressedState()
            self.mPendingCheckForLongPress.setClassification(classification)
            self.postDelayed(self.mPendingCheckForLongPress, int(delay))

    def setTouchDelegate(self, delegate):
        self.mTouchDelegate = delegate

    def getTouchDelegate(self):
        return self.mTouchDelegate

    def pointInView(self, local_x, local_y, slop=0.0):
        return local_x >= -slop and local_y >= -slop and local_x < (self.mRight - self.mLeft) + slop and local_y < (self.mBottom - self.mTop) + slop

    def _perform_click_internal(self):
        return self.performClick()

    def performClick(self):
        info = self.mListenerInfo
        if info is not None and info.mOnClickListener is not None:
            self.playSoundEffect(SoundEffectConstants.CLICK)
            call(info.mOnClickListener, 'onClick', self)
            result = True
        else:
            result = False
        return result

    def callOnClick(self):
        info = self.mListenerInfo
        if info is not None and info.mOnClickListener is not None:
            call(info.mOnClickListener, 'onClick', self)
            return True
        return False

    def performLongClick(self, *arguments):
        if arguments:
            self.mLongClickX = _f(arguments[0])
            self.mLongClickY = _f(arguments[1])
            handled = self.performLongClick()
            self.mLongClickX = _f(float('nan'))
            self.mLongClickY = _f(float('nan'))
            return handled
        return self._perform_long_click_internal(self.mLongClickX, self.mLongClickY)

    def _perform_long_click_internal(self, x, y):
        handled = False
        listener = self.mListenerInfo.mOnLongClickListener if self.mListenerInfo is not None else None
        haptics = True
        if listener is not None:
            handled = bool(call(listener, 'onLongClick', self))
            if handled:
                haptics = _long_click_haptics(listener, self)
        if not handled:
            anchored = not math.isnan(x) and not math.isnan(y)
            handled = self.showContextMenu(x, y) if anchored else self.showContextMenu()
        if handled and haptics:
            self.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
        return handled

    def performContextClick(self, *coordinates):
        handled = False
        info = self.mListenerInfo
        if info is not None and info.mOnContextClickListener is not None:
            handled = bool(call(info.mOnContextClickListener, 'onContextClick', self))
        if handled:
            self.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
        return handled

    def performButtonActionOnTouchDown(self, event):
        if event.isFromSource(InputDevice.SOURCE_MOUSE) and (event.getButtonState() & MotionEvent.BUTTON_SECONDARY) != 0:
            self.showContextMenu(event.getX(), event.getY())
            self.mPrivateFlags |= View.PFLAG_CANCEL_NEXT_UP_EVENT
            return True
        return False

    def showContextMenu(self, *coordinates):
        parent = self.getParent()
        if parent is None:
            return False
        if coordinates:
            return bool(parent.showContextMenuForChild(self, coordinates[0], coordinates[1]))
        return bool(parent.showContextMenuForChild(self))

    def createContextMenu(self, menu):
        self.onCreateContextMenu(menu)
        info = self.mListenerInfo
        if info is not None and info.mOnCreateContextMenuListener is not None:
            call(info.mOnCreateContextMenuListener, 'onCreateContextMenu', menu, self, self.getContextMenuInfo())
        if self.mParent is not None:
            self.mParent.createContextMenu(menu)

    def getContextMenuInfo(self):
        return None

    def onCreateContextMenu(self, menu):
        return None

    def playSoundEffect(self, sound_constant):
        if self.mAttachInfo is None or self.mAttachInfo.mRootCallbacks is None or not self.isSoundEffectsEnabled():
            return
        self.mAttachInfo.mRootCallbacks.playSoundEffect(int(sound_constant))

    def performHapticFeedback(self, feedback_constant, flags=0):
        if feedback_constant == HapticFeedbackConstants.NO_HAPTICS or self.mAttachInfo is None:
            return False
        if (flags & HapticFeedbackConstants.FLAG_IGNORE_VIEW_SETTING) == 0 and not self.isHapticFeedbackEnabled():
            return False
        return bool(self.mAttachInfo.mRootCallbacks.performHapticFeedback(int(feedback_constant), (flags & HapticFeedbackConstants.FLAG_IGNORE_GLOBAL_SETTING) != 0))

    def setPressed(self, pressed):
        pressed = bool(pressed)
        needs_refresh = pressed != ((self.mPrivateFlags & View.PFLAG_PRESSED) == View.PFLAG_PRESSED)
        if pressed:
            self.mPrivateFlags |= View.PFLAG_PRESSED
        else:
            self.mPrivateFlags &= ~View.PFLAG_PRESSED
        if needs_refresh:
            self.refreshDrawableState()
        self.dispatchSetPressed(pressed)

    def _set_pressed(self, pressed, x, y):
        if pressed:
            self.drawableHotspotChanged(x, y)
        self.setPressed(pressed)

    def dispatchSetPressed(self, pressed):
        return None

    def isPressed(self):
        return (self.mPrivateFlags & View.PFLAG_PRESSED) == View.PFLAG_PRESSED

    def setSelected(self, selected):
        selected = bool(selected)
        if ((self.mPrivateFlags & View.PFLAG_SELECTED) != 0) != selected:
            self.mPrivateFlags = (self.mPrivateFlags & ~View.PFLAG_SELECTED) | (View.PFLAG_SELECTED if selected else 0)
            if not selected:
                self._reset_pressed_state()
            self.invalidate(True)
            self.refreshDrawableState()
            self.dispatchSetSelected(selected)

    def dispatchSetSelected(self, selected):
        return None

    def isSelected(self):
        return (self.mPrivateFlags & View.PFLAG_SELECTED) != 0

    def setActivated(self, activated):
        activated = bool(activated)
        if ((self.mPrivateFlags & View.PFLAG_ACTIVATED) != 0) != activated:
            self.mPrivateFlags = (self.mPrivateFlags & ~View.PFLAG_ACTIVATED) | (View.PFLAG_ACTIVATED if activated else 0)
            self.invalidate(True)
            self.refreshDrawableState()
            self.dispatchSetActivated(activated)

    def dispatchSetActivated(self, activated):
        return None

    def isActivated(self):
        return (self.mPrivateFlags & View.PFLAG_ACTIVATED) != 0

    def cancelPendingInputEvents(self):
        self.dispatchCancelPendingInputEvents()

    def dispatchCancelPendingInputEvents(self):
        self.mPrivateFlags3 &= ~View.PFLAG3_CALLED_SUPER
        self.onCancelPendingInputEvents()
        if (self.mPrivateFlags3 & View.PFLAG3_CALLED_SUPER) != View.PFLAG3_CALLED_SUPER:
            raise _exc('android.util.SuperNotCalledException', 'View %s did not call through to super.onCancelPendingInputEvents()' % self.getClass().getSimpleName())

    def onCancelPendingInputEvents(self):
        self._remove_perform_click_callback()
        self.cancelLongPress()
        self.mPrivateFlags3 |= View.PFLAG3_CALLED_SUPER

    def stopNestedScroll(self):
        if self.mNestedScrollingParent is not None:
            self.mNestedScrollingParent.onStopNestedScroll(self)
            self.mNestedScrollingParent = None

    def setNestedScrollingEnabled(self, enabled):
        if enabled:
            self.mPrivateFlags3 |= View.PFLAG3_NESTED_SCROLLING_ENABLED
        else:
            self.stopNestedScroll()
            self.mPrivateFlags3 &= ~View.PFLAG3_NESTED_SCROLLING_ENABLED

    def isNestedScrollingEnabled(self):
        return (self.mPrivateFlags3 & View.PFLAG3_NESTED_SCROLLING_ENABLED) == View.PFLAG3_NESTED_SCROLLING_ENABLED

    def startNestedScroll(self, axes):
        if self.hasNestedScrollingParent():
            return True
        if self.isNestedScrollingEnabled():
            parent = self.getParent()
            child = self
            while parent is not None:
                if parent.onStartNestedScroll(child, self, axes):
                    self.mNestedScrollingParent = parent
                    parent.onNestedScrollAccepted(child, self, axes)
                    return True
                if isinstance(parent, View):
                    child = parent
                parent = parent.getParent()
        return False

    def hasNestedScrollingParent(self):
        return self.mNestedScrollingParent is not None

    def dispatchNestedScroll(self, dx_consumed, dy_consumed, dx_unconsumed, dy_unconsumed, offset_in_window):
        if self.isNestedScrollingEnabled() and self.mNestedScrollingParent is not None:
            if dx_consumed != 0 or dy_consumed != 0 or dx_unconsumed != 0 or dy_unconsumed != 0:
                start_x = start_y = 0
                if offset_in_window is not None:
                    self.getLocationInWindow(offset_in_window)
                    start_x, start_y = offset_in_window[0], offset_in_window[1]
                self.mNestedScrollingParent.onNestedScroll(self, dx_consumed, dy_consumed, dx_unconsumed, dy_unconsumed)
                if offset_in_window is not None:
                    self.getLocationInWindow(offset_in_window)
                    offset_in_window[0] -= start_x
                    offset_in_window[1] -= start_y
                return True
            if offset_in_window is not None:
                offset_in_window[0] = 0
                offset_in_window[1] = 0
        return False

    def dispatchNestedPreScroll(self, dx, dy, consumed, offset_in_window):
        if self.isNestedScrollingEnabled() and self.mNestedScrollingParent is not None:
            if dx != 0 or dy != 0:
                start_x = start_y = 0
                if offset_in_window is not None:
                    self.getLocationInWindow(offset_in_window)
                    start_x, start_y = offset_in_window[0], offset_in_window[1]
                if consumed is None:
                    if self.mTempNestedScrollConsumed is None:
                        self.mTempNestedScrollConsumed = [0, 0]
                    consumed = self.mTempNestedScrollConsumed
                consumed[0] = 0
                consumed[1] = 0
                self.mNestedScrollingParent.onNestedPreScroll(self, dx, dy, consumed)
                if offset_in_window is not None:
                    self.getLocationInWindow(offset_in_window)
                    offset_in_window[0] -= start_x
                    offset_in_window[1] -= start_y
                return consumed[0] != 0 or consumed[1] != 0
            if offset_in_window is not None:
                offset_in_window[0] = 0
                offset_in_window[1] = 0
        return False

    def dispatchNestedFling(self, velocity_x, velocity_y, consumed):
        if self.isNestedScrollingEnabled() and self.mNestedScrollingParent is not None:
            return bool(self.mNestedScrollingParent.onNestedFling(self, velocity_x, velocity_y, consumed))
        return False

    def dispatchNestedPreFling(self, velocity_x, velocity_y):
        if self.isNestedScrollingEnabled() and self.mNestedScrollingParent is not None:
            return bool(self.mNestedScrollingParent.onNestedPreFling(self, velocity_x, velocity_y))
        return False

    def getDrawableState(self):
        if self.mDrawableState is not None and (self.mPrivateFlags & View.PFLAG_DRAWABLE_STATE_DIRTY) == 0:
            return self.mDrawableState
        self.mDrawableState = self.onCreateDrawableState(0)
        self.mPrivateFlags &= ~View.PFLAG_DRAWABLE_STATE_DIRTY
        return self.mDrawableState

    def onCreateDrawableState(self, extra_space):
        if (self.mViewFlags & View.DUPLICATE_PARENT_STATE) == View.DUPLICATE_PARENT_STATE and isinstance(self.mParent, View):
            return self.mParent.onCreateDrawableState(extra_space)
        private = self.mPrivateFlags
        index = 0
        if (private & View.PFLAG_PRESSED) != 0:
            index |= StateSet.VIEW_STATE_PRESSED
        if (self.mViewFlags & View.ENABLED_MASK) == View.ENABLED:
            index |= StateSet.VIEW_STATE_ENABLED
        if self.isFocused():
            index |= StateSet.VIEW_STATE_FOCUSED
        if (private & View.PFLAG_SELECTED) != 0:
            index |= StateSet.VIEW_STATE_SELECTED
        if self.hasWindowFocus():
            index |= StateSet.VIEW_STATE_WINDOW_FOCUSED
        if (private & View.PFLAG_ACTIVATED) != 0:
            index |= StateSet.VIEW_STATE_ACTIVATED
        if self.mAttachInfo is not None and self.mAttachInfo.mHardwareAccelerationRequested:
            index |= StateSet.VIEW_STATE_ACCELERATED
        if (private & View.PFLAG_HOVERED) != 0:
            index |= StateSet.VIEW_STATE_HOVERED
        if (self.mPrivateFlags2 & View.PFLAG2_DRAG_CAN_ACCEPT) != 0:
            index |= StateSet.VIEW_STATE_DRAG_CAN_ACCEPT
        if (self.mPrivateFlags2 & View.PFLAG2_DRAG_HOVERED) != 0:
            index |= StateSet.VIEW_STATE_DRAG_HOVERED
        state = StateSet.get(index)
        if extra_space == 0:
            return state
        base = list(state) if state is not None else []
        return jvm.array_type('int')(base + [0] * int(extra_space))

    @staticmethod
    def mergeDrawableStates(base_state, additional_state):
        index = len(base_state) - 1
        while index >= 0 and base_state[index] == 0:
            index -= 1
        for offset, value in enumerate(additional_state):
            base_state[index + 1 + offset] = value
        return base_state

    def refreshDrawableState(self):
        self.mPrivateFlags |= View.PFLAG_DRAWABLE_STATE_DIRTY
        self.drawableStateChanged()
        if self.mParent is not None:
            self.mParent.childDrawableStateChanged(self)

    def drawableStateChanged(self):
        state = self.getDrawableState()
        changed = False
        background = self.mBackground
        if background is not None and background.isStateful():
            changed = bool(background.setState(state)) or changed
        highlight = self.mDefaultFocusHighlight
        if highlight is not None and highlight.isStateful():
            changed = bool(highlight.setState(state)) or changed
        foreground = self.mForegroundInfo.mDrawable if self.mForegroundInfo is not None else None
        if foreground is not None and foreground.isStateful():
            changed = bool(foreground.setState(state)) or changed
        if self.mScrollCache is not None:
            scroll_bar = self.mScrollCache.scrollBar
            if scroll_bar is not None and scroll_bar.isStateful():
                changed = (bool(scroll_bar.setState(state)) and self.mScrollCache.state != _ScrollabilityCache.OFF) or changed
        if self.mStateListAnimator is not None:
            self.mStateListAnimator.setState(state)
        if not self.isAggregatedVisible():
            self.jumpDrawablesToCurrentState()
        if changed:
            self.invalidate()

    def drawableHotspotChanged(self, x, y):
        if self.mBackground is not None:
            self.mBackground.setHotspot(x, y)
        if self.mDefaultFocusHighlight is not None:
            self.mDefaultFocusHighlight.setHotspot(x, y)
        if self.mForegroundInfo is not None and self.mForegroundInfo.mDrawable is not None:
            self.mForegroundInfo.mDrawable.setHotspot(x, y)
        self.dispatchDrawableHotspotChanged(x, y)

    def dispatchDrawableHotspotChanged(self, x, y):
        return None

    def jumpDrawablesToCurrentState(self):
        if self.mBackground is not None:
            self.mBackground.jumpToCurrentState()
        if self.mStateListAnimator is not None:
            self.mStateListAnimator.jumpToCurrentState()
        if self.mDefaultFocusHighlight is not None:
            self.mDefaultFocusHighlight.jumpToCurrentState()
        if self.mForegroundInfo is not None and self.mForegroundInfo.mDrawable is not None:
            self.mForegroundInfo.mDrawable.jumpToCurrentState()

    def getStateListAnimator(self):
        return self.mStateListAnimator

    def setStateListAnimator(self, animator):
        if self.mStateListAnimator is animator:
            return
        if self.mStateListAnimator is not None:
            self.mStateListAnimator.setTarget(None)
        self.mStateListAnimator = animator
        if animator is not None:
            animator.setTarget(self)
            if self.isAttachedToWindow():
                animator.setState(self.getDrawableState())

    def verifyDrawable(self, who):
        return who is self.mBackground or (self.mForegroundInfo is not None and self.mForegroundInfo.mDrawable is who) or self.mDefaultFocusHighlight is who

    def invalidateDrawable(self, drawable):
        if self.verifyDrawable(drawable):
            dirty = drawable.getDirtyBounds()
            self.invalidate(dirty.left + self.mScrollX, dirty.top + self.mScrollY, dirty.right + self.mScrollX, dirty.bottom + self.mScrollY)
            self._rebuild_outline()

    def scheduleDrawable(self, who, what, when):
        if self.verifyDrawable(who) and what is not None:
            delay = int(when) - SystemClock.uptimeMillis()
            if self.mAttachInfo is not None:
                self.mAttachInfo.mViewRootImpl.mChoreographer.postCallbackDelayed(Choreographer.CALLBACK_ANIMATION, what, who, Choreographer.subtractFrameDelay(delay))
            else:
                self._get_run_queue().postDelayed(what, delay)

    def unscheduleDrawable(self, who, *what):
        if what:
            action = what[0]
            if self.verifyDrawable(who) and action is not None:
                if self.mAttachInfo is not None:
                    self.mAttachInfo.mViewRootImpl.mChoreographer.removeCallbacks(Choreographer.CALLBACK_ANIMATION, action, who)
                self._get_run_queue().removeCallbacks(action)
            return
        if self.mAttachInfo is not None and who is not None:
            self.mAttachInfo.mViewRootImpl.mChoreographer.removeCallbacks(Choreographer.CALLBACK_ANIMATION, None, who)

    def setBackgroundColor(self, color):
        if isinstance(self.mBackground, ColorDrawable):
            self.mBackground.mutate().setColor(int(color))
            self.computeOpaqueFlags()
            self.mBackgroundResource = 0
        else:
            self.setBackground(ColorDrawable(int(color)))

    def setBackgroundResource(self, resource):
        if resource != 0 and resource == self.mBackgroundResource:
            return
        drawable = self.mContext.getDrawable(resource) if resource != 0 else None
        self.setBackground(drawable)
        self.mBackgroundResource = int(resource)

    def setBackground(self, background):
        self.setBackgroundDrawable(background)

    def setBackgroundDrawable(self, background):
        self.computeOpaqueFlags()
        if background is self.mBackground:
            return
        request_layout = False
        self.mBackgroundResource = 0
        if self.mBackground is not None:
            if self.isAttachedToWindow():
                self.mBackground.setVisible(False, False)
            self.mBackground.setCallback(None)
            self.unscheduleDrawable(self.mBackground)
        if background is not None:
            padding = Rect()
            self.resetResolvedDrawables()
            background.setLayoutDirection(self.getLayoutDirection())
            if background.getPadding(padding):
                self._reset_resolved_padding_internal()
                if background.getLayoutDirection() == View.LAYOUT_DIRECTION_RTL:
                    self.mUserPaddingLeftInitial = padding.right
                    self.mUserPaddingRightInitial = padding.left
                    self.internalSetPadding(padding.right, padding.top, padding.left, padding.bottom)
                else:
                    self.mUserPaddingLeftInitial = padding.left
                    self.mUserPaddingRightInitial = padding.right
                    self.internalSetPadding(padding.left, padding.top, padding.right, padding.bottom)
                self.mLeftPaddingDefined = False
                self.mRightPaddingDefined = False
            if self.mBackground is None or self.mBackground.getMinimumHeight() != background.getMinimumHeight() \
                    or self.mBackground.getMinimumWidth() != background.getMinimumWidth():
                request_layout = True
            self.mBackground = background
            if background.isStateful():
                background.setState(self.getDrawableState())
            if self.isAttachedToWindow():
                background.setVisible(self.getWindowVisibility() == View.VISIBLE and self.isShown(), False)
            self._apply_background_tint()
            background.setCallback(self)
            if (self.mPrivateFlags & View.PFLAG_SKIP_DRAW) != 0:
                self.mPrivateFlags &= ~View.PFLAG_SKIP_DRAW
                request_layout = True
        else:
            self.mBackground = None
            if (self.mViewFlags & View.WILL_NOT_DRAW) != 0 and self.mDefaultFocusHighlight is None \
                    and (self.mForegroundInfo is None or self.mForegroundInfo.mDrawable is None):
                self.mPrivateFlags |= View.PFLAG_SKIP_DRAW
            request_layout = True
        self.computeOpaqueFlags()
        if request_layout:
            self.requestLayout()
        self.mBackgroundSizeChanged = True
        self.invalidate(True)
        self.invalidateOutline()

    def getBackground(self):
        return self.mBackground

    def setBackgroundTintList(self, tint):
        if self.mBackgroundTint is None:
            self.mBackgroundTint = _TintInfo()
        self.mBackgroundTint.mTintList = tint
        self.mBackgroundTint.mHasTintList = True
        self._apply_background_tint()

    def getBackgroundTintList(self):
        return self.mBackgroundTint.mTintList if self.mBackgroundTint is not None else None

    def setBackgroundTintMode(self, mode):
        self.setBackgroundTintBlendMode(_blend_from_porter_duff(mode))

    def setBackgroundTintBlendMode(self, mode):
        if self.mBackgroundTint is None:
            self.mBackgroundTint = _TintInfo()
        self.mBackgroundTint.mBlendMode = mode
        self.mBackgroundTint.mHasTintMode = True
        self._apply_background_tint()

    def getBackgroundTintMode(self):
        if self.mBackgroundTint is not None and self.mBackgroundTint.mBlendMode is not None:
            return _porter_duff_from_blend(self.mBackgroundTint.mBlendMode)
        return None

    def getBackgroundTintBlendMode(self):
        return self.mBackgroundTint.mBlendMode if self.mBackgroundTint is not None else None

    def _apply_background_tint(self):
        if self.mBackground is not None and self.mBackgroundTint is not None:
            tint = self.mBackgroundTint
            if tint.mHasTintList or tint.mHasTintMode:
                self.mBackground = self.mBackground.mutate()
                if tint.mHasTintList:
                    self.mBackground.setTintList(tint.mTintList)
                if tint.mHasTintMode:
                    self.mBackground.setTintBlendMode(tint.mBlendMode)
                if self.mBackground.isStateful():
                    self.mBackground.setState(self.getDrawableState())

    def getForeground(self):
        return self.mForegroundInfo.mDrawable if self.mForegroundInfo is not None else None

    def setForeground(self, foreground):
        if self.mForegroundInfo is None:
            if foreground is None:
                return
            self.mForegroundInfo = _ForegroundInfo()
        if foreground is self.mForegroundInfo.mDrawable:
            return
        if self.mForegroundInfo.mDrawable is not None:
            if self.isAttachedToWindow():
                self.mForegroundInfo.mDrawable.setVisible(False, False)
            self.mForegroundInfo.mDrawable.setCallback(None)
            self.unscheduleDrawable(self.mForegroundInfo.mDrawable)
        self.mForegroundInfo.mDrawable = foreground
        self.mForegroundInfo.mBoundsChanged = True
        if foreground is not None:
            if (self.mPrivateFlags & View.PFLAG_SKIP_DRAW) != 0:
                self.mPrivateFlags &= ~View.PFLAG_SKIP_DRAW
            foreground.setLayoutDirection(self.getLayoutDirection())
            if foreground.isStateful():
                foreground.setState(self.getDrawableState())
            self._apply_foreground_tint()
            if self.isAttachedToWindow():
                foreground.setVisible(self.getWindowVisibility() == View.VISIBLE and self.isShown(), False)
            foreground.setCallback(self)
        elif (self.mViewFlags & View.WILL_NOT_DRAW) != 0 and self.mBackground is None and self.mDefaultFocusHighlight is None:
            self.mPrivateFlags |= View.PFLAG_SKIP_DRAW
        self.requestLayout()
        self.invalidate()

    def isForegroundInsidePadding(self):
        return self.mForegroundInfo.mInsidePadding if self.mForegroundInfo is not None else True

    def getForegroundGravity(self):
        return self.mForegroundInfo.mGravity if self.mForegroundInfo is not None else Gravity.START | Gravity.TOP

    def setForegroundGravity(self, gravity):
        gravity = int(gravity)
        if self.mForegroundInfo is None:
            self.mForegroundInfo = _ForegroundInfo()
        if self.mForegroundInfo.mGravity != gravity:
            if (gravity & Gravity.RELATIVE_HORIZONTAL_GRAVITY_MASK) == 0:
                gravity |= Gravity.START
            if (gravity & Gravity.VERTICAL_GRAVITY_MASK) == 0:
                gravity |= Gravity.TOP
            self.mForegroundInfo.mGravity = gravity
            self.requestLayout()

    def setForegroundTintList(self, tint):
        if self.mForegroundInfo is None:
            self.mForegroundInfo = _ForegroundInfo()
        if self.mForegroundInfo.mTintInfo is None:
            self.mForegroundInfo.mTintInfo = _TintInfo()
        self.mForegroundInfo.mTintInfo.mTintList = tint
        self.mForegroundInfo.mTintInfo.mHasTintList = True
        self._apply_foreground_tint()

    def getForegroundTintList(self):
        info = self.mForegroundInfo
        return info.mTintInfo.mTintList if info is not None and info.mTintInfo is not None else None

    def setForegroundTintMode(self, mode):
        self.setForegroundTintBlendMode(_blend_from_porter_duff(mode))

    def setForegroundTintBlendMode(self, mode):
        if self.mForegroundInfo is None:
            self.mForegroundInfo = _ForegroundInfo()
        if self.mForegroundInfo.mTintInfo is None:
            self.mForegroundInfo.mTintInfo = _TintInfo()
        self.mForegroundInfo.mTintInfo.mBlendMode = mode
        self.mForegroundInfo.mTintInfo.mHasTintMode = True
        self._apply_foreground_tint()

    def getForegroundTintMode(self):
        mode = self.getForegroundTintBlendMode()
        return _porter_duff_from_blend(mode) if mode is not None else None

    def getForegroundTintBlendMode(self):
        info = self.mForegroundInfo
        return info.mTintInfo.mBlendMode if info is not None and info.mTintInfo is not None else None

    def _apply_foreground_tint(self):
        info = self.mForegroundInfo
        if info is not None and info.mDrawable is not None and info.mTintInfo is not None:
            tint = info.mTintInfo
            if tint.mHasTintList or tint.mHasTintMode:
                info.mDrawable = info.mDrawable.mutate()
                if tint.mHasTintList:
                    info.mDrawable.setTintList(tint.mTintList)
                if tint.mHasTintMode:
                    info.mDrawable.setTintBlendMode(tint.mBlendMode)
                if info.mDrawable.isStateful():
                    info.mDrawable.setState(self.getDrawableState())

    def computeOpaqueFlags(self):
        if self.mBackground is not None and self.mBackground.getOpacity() == PixelFormat.OPAQUE:
            self.mPrivateFlags |= View.PFLAG_OPAQUE_BACKGROUND
        else:
            self.mPrivateFlags &= ~View.PFLAG_OPAQUE_BACKGROUND
        flags = self.mViewFlags
        if ((flags & View.SCROLLBARS_VERTICAL) == 0 and (flags & View.SCROLLBARS_HORIZONTAL) == 0) \
                or (flags & View.SCROLLBARS_STYLE_MASK) == View.SCROLLBARS_INSIDE_OVERLAY or (flags & View.SCROLLBARS_STYLE_MASK) == View.SCROLLBARS_OUTSIDE_OVERLAY:
            self.mPrivateFlags |= View.PFLAG_OPAQUE_SCROLLBARS
        else:
            self.mPrivateFlags &= ~View.PFLAG_OPAQUE_SCROLLBARS

    def isOpaque(self):
        return (self.mPrivateFlags & View.PFLAG_OPAQUE_MASK) == View.PFLAG_OPAQUE_MASK and self._get_final_alpha() >= 1.0

    def hasOpaqueScrollbars(self):
        return (self.mPrivateFlags & View.PFLAG_OPAQUE_SCROLLBARS) == View.PFLAG_OPAQUE_SCROLLBARS

    def _get_run_queue(self):
        if self.mRunQueue is None:
            self.mRunQueue = HandlerActionQueue()
        return self.mRunQueue

    def post(self, action):
        info = self.mAttachInfo
        if info is not None:
            return bool(info.mHandler.post(action))
        self._get_run_queue().post(action)
        return True

    def postDelayed(self, action, delay):
        info = self.mAttachInfo
        if info is not None:
            return bool(info.mHandler.postDelayed(action, int(delay)))
        self._get_run_queue().postDelayed(action, int(delay))
        return True

    def postOnAnimation(self, action):
        info = self.mAttachInfo
        if info is not None:
            info.mViewRootImpl.mChoreographer.postCallback(Choreographer.CALLBACK_ANIMATION, action, None)
        else:
            self._get_run_queue().post(action)

    def postOnAnimationDelayed(self, action, delay):
        info = self.mAttachInfo
        if info is not None:
            info.mViewRootImpl.mChoreographer.postCallbackDelayed(Choreographer.CALLBACK_ANIMATION, action, None, int(delay))
        else:
            self._get_run_queue().postDelayed(action, int(delay))

    def removeCallbacks(self, action):
        if action is not None:
            info = self.mAttachInfo
            if info is not None:
                info.mHandler.removeCallbacks(action)
                info.mViewRootImpl.mChoreographer.removeCallbacks(Choreographer.CALLBACK_ANIMATION, action, None)
            self._get_run_queue().removeCallbacks(action)
        return True

    def postInvalidate(self, *rect):
        if rect:
            self.postInvalidateDelayed(0, *rect)
        else:
            self.postInvalidateDelayed(0)

    def postInvalidateDelayed(self, delay, *rect):
        info = self.mAttachInfo
        if info is None:
            return
        if rect:
            invalidate = _InvalidateInfo.obtain()
            invalidate.target = self
            invalidate.left, invalidate.top, invalidate.right, invalidate.bottom = (int(value) for value in rect)
            info.mViewRootImpl.dispatchInvalidateRectDelayed(invalidate, int(delay))
        else:
            info.mViewRootImpl.dispatchInvalidateDelayed(self, int(delay))

    def postInvalidateOnAnimation(self, *rect):
        info = self.mAttachInfo
        if info is None:
            return
        if rect:
            invalidate = _InvalidateInfo.obtain()
            invalidate.target = self
            invalidate.left, invalidate.top, invalidate.right, invalidate.bottom = (int(value) for value in rect)
            info.mViewRootImpl.dispatchInvalidateRectOnAnimation(invalidate)
        else:
            info.mViewRootImpl.dispatchInvalidateOnAnimation(self)

    def _dispatch_attached_to_window(self, info, visibility):
        self.mAttachInfo = info
        if self.mOverlay is not None:
            self.mOverlay.getOverlayView()._dispatch_attached_to_window(info, visibility)
        self.mWindowAttachCount += 1
        self.mPrivateFlags |= View.PFLAG_DRAWABLE_STATE_DIRTY
        if self.mFloatingTreeObserver is not None:
            info.mTreeObserver.merge(self.mFloatingTreeObserver)
            self.mFloatingTreeObserver = None
        if (self.mPrivateFlags & View.PFLAG_SCROLL_CONTAINER) != 0:
            info.mScrollContainers.append(self)
            self.mPrivateFlags |= View.PFLAG_SCROLL_CONTAINER_ADDED
        if self.mRunQueue is not None:
            self.mRunQueue.executeActions(info.mHandler)
            self.mRunQueue = None
        self._perform_collect_view_attributes(info, visibility)
        self.onAttachedToWindow()
        listeners = self.mListenerInfo.mOnAttachStateChangeListeners if self.mListenerInfo is not None else None
        if listeners:
            for listener in list(listeners):
                call(listener, 'onViewAttachedToWindow', self)
        window_visibility = info.mWindowVisibility
        if window_visibility != View.GONE:
            self.onWindowVisibilityChanged(window_visibility)
            if self.isShown():
                self.onVisibilityAggregated(window_visibility == View.VISIBLE)
        self.onVisibilityChanged(self, visibility)
        if (self.mPrivateFlags & View.PFLAG_DRAWABLE_STATE_DIRTY) != 0:
            self.refreshDrawableState()
        self._need_global_attributes_update(False)

    def onAttachedToWindow(self):
        if self.mParent is not None and (self.mPrivateFlags & View.PFLAG_REQUEST_TRANSPARENT_REGIONS) != 0:
            self.mParent.requestTransparentRegion(self)
        self.mPrivateFlags3 &= ~View.PFLAG3_IS_LAID_OUT
        self.jumpDrawablesToCurrentState()
        self._rebuild_outline()
        if self.isFocused() and self.mAttachInfo is not None:
            self.mAttachInfo.mViewRootImpl._on_view_focus_changed(self, True)

    def _dispatch_detached_from_window(self):
        info = self.mAttachInfo
        if info is not None:
            window_visibility = info.mWindowVisibility
            if window_visibility != View.GONE:
                self.onWindowVisibilityChanged(View.GONE)
                if self.isShown():
                    self.onVisibilityAggregated(False)
        self.onDetachedFromWindow()
        self.onDetachedFromWindowInternal()
        if info is not None:
            info.mViewRootImpl._on_view_detached(self)
        listeners = self.mListenerInfo.mOnAttachStateChangeListeners if self.mListenerInfo is not None else None
        if listeners:
            for listener in list(listeners):
                call(listener, 'onViewDetachedFromWindow', self)
        if (self.mPrivateFlags & View.PFLAG_SCROLL_CONTAINER_ADDED) != 0:
            if self in self.mAttachInfo.mScrollContainers:
                self.mAttachInfo.mScrollContainers.remove(self)
            self.mPrivateFlags &= ~View.PFLAG_SCROLL_CONTAINER_ADDED
        self.mAttachInfo = None
        if self.mOverlay is not None:
            self.mOverlay.getOverlayView()._dispatch_detached_from_window()

    def onDetachedFromWindow(self):
        return None

    def onDetachedFromWindowInternal(self):
        self.mPrivateFlags &= ~View.PFLAG_CANCEL_NEXT_UP_EVENT
        self.mPrivateFlags3 &= ~View.PFLAG3_IS_LAID_OUT
        self.mPrivateFlags3 &= ~View.PFLAG3_TEMPORARY_DETACH
        self._remove_unset_press_callback()
        self._remove_long_press_callback()
        self._remove_perform_click_callback()
        self.stopNestedScroll()
        self.jumpDrawablesToCurrentState()
        self.destroyDrawingCache()
        self._cleanup_draw()
        self.mCurrentAnimation = None

    def destroyHardwareResources(self):
        if self.mOverlay is not None:
            self.mOverlay.getOverlayView().destroyHardwareResources()
        if self.mGhostView is not None:
            self.mGhostView.destroyHardwareResources()

    def _cleanup_draw(self):
        self._reset_display_list()
        if self.mAttachInfo is not None:
            self.mAttachInfo.mViewRootImpl.cancelInvalidate(self)

    def isTemporarilyDetached(self):
        return (self.mPrivateFlags3 & View.PFLAG3_TEMPORARY_DETACH) != 0

    def dispatchStartTemporaryDetach(self):
        self.mPrivateFlags3 |= View.PFLAG3_TEMPORARY_DETACH
        self.onStartTemporaryDetach()

    def onStartTemporaryDetach(self):
        self._remove_unset_press_callback()
        self.mPrivateFlags |= View.PFLAG_CANCEL_NEXT_UP_EVENT

    def dispatchFinishTemporaryDetach(self):
        self.mPrivateFlags3 &= ~View.PFLAG3_TEMPORARY_DETACH
        self.onFinishTemporaryDetach()
        if self.hasWindowFocus() and self.hasFocus() and self.mAttachInfo is not None:
            self.mAttachInfo.mViewRootImpl._on_view_focus_changed(self.findFocus(), True)

    def onFinishTemporaryDetach(self):
        return None

    def saveHierarchyState(self, container):
        self.dispatchSaveInstanceState(container)

    def dispatchSaveInstanceState(self, container):
        if self.mID != View.NO_ID and (self.mViewFlags & View.SAVE_DISABLED_MASK) == 0:
            self.mPrivateFlags &= ~View.PFLAG_SAVE_STATE_CALLED
            state = self.onSaveInstanceState()
            if (self.mPrivateFlags & View.PFLAG_SAVE_STATE_CALLED) == 0:
                raise _exc('java.lang.IllegalStateException', 'Derived class did not call super.onSaveInstanceState()')
            if state is not None:
                container.put(self.mID, state)

    def onSaveInstanceState(self):
        self.mPrivateFlags |= View.PFLAG_SAVE_STATE_CALLED
        return BaseSavedState.EMPTY_STATE

    def restoreHierarchyState(self, container):
        self.dispatchRestoreInstanceState(container)

    def dispatchRestoreInstanceState(self, container):
        if self.mID != View.NO_ID:
            state = container.get(self.mID)
            if state is not None:
                self.mPrivateFlags &= ~View.PFLAG_SAVE_STATE_CALLED
                self.onRestoreInstanceState(state)
                if (self.mPrivateFlags & View.PFLAG_SAVE_STATE_CALLED) == 0:
                    raise _exc('java.lang.IllegalStateException', 'Derived class did not call super.onRestoreInstanceState()')

    def onRestoreInstanceState(self, state):
        self.mPrivateFlags |= View.PFLAG_SAVE_STATE_CALLED
        if state is not None and not isinstance(state, AbsSavedState):
            raise _exc('java.lang.IllegalArgumentException', 'Wrong state class, expecting View State but received %s instead. This usually happens '
                       'when two views of different type have the same id in the same hierarchy. This view\'s id is %s. Make sure other views '
                       'do not use the same id.' % (_class_string(state), _resolve_id(self.mContext, self.getId())))

    def getAnimation(self):
        return self.mCurrentAnimation

    def startAnimation(self, animation):
        from onegram.emulation.android_view_animation import Animation
        animation.setStartTime(Animation.START_ON_FIRST_FRAME)
        self.setAnimation(animation)
        self.invalidateParentCaches()
        self.invalidate(True)

    def clearAnimation(self):
        if self.mCurrentAnimation is not None:
            self.mCurrentAnimation.detach()
        self.mCurrentAnimation = None
        self.invalidateParentIfNeeded()

    def setAnimation(self, animation):
        self.mCurrentAnimation = animation
        if animation is not None:
            from onegram.emulation.android_view_animation import Animation, AnimationUtils
            if self.mAttachInfo is not None and self.mAttachInfo.mDisplayState == 1 and animation.getStartTime() == Animation.START_ON_FIRST_FRAME:
                animation.setStartTime(AnimationUtils.currentAnimationTimeMillis())
            animation.reset()

    def onAnimationStart(self):
        self.mPrivateFlags |= View.PFLAG_ANIMATION_STARTED

    def onAnimationEnd(self):
        self.mPrivateFlags &= ~View.PFLAG_ANIMATION_STARTED

    def onSetAlpha(self, alpha):
        return False

    def animate(self):
        from onegram.emulation.android_view_animator import ViewPropertyAnimator
        if self.mAnimator is None:
            self.mAnimator = ViewPropertyAnimator(self)
        return self.mAnimator

    def getOverlay(self):
        if self.mOverlay is None:
            from onegram.emulation.android_view_overlay import ViewOverlay
            self.mOverlay = ViewOverlay(self.mContext, self)
        return self.mOverlay

    def _skip_invalidate(self):
        return (self.mViewFlags & View.VISIBILITY_MASK) != View.VISIBLE and self.mCurrentAnimation is None \
            and (not _is_group(self.mParent) or not self.mParent._is_view_transitioning(self))

    def invalidate(self, *arguments):
        if not arguments:
            self._invalidate_internal(0, 0, self.mRight - self.mLeft, self.mBottom - self.mTop, True, True)
        elif len(arguments) == 1 and isinstance(arguments[0], Rect):
            dirty = arguments[0]
            self._invalidate_internal(dirty.left - self.mScrollX, dirty.top - self.mScrollY, dirty.right - self.mScrollX, dirty.bottom - self.mScrollY, True, False)
        elif len(arguments) == 1:
            self._invalidate_internal(0, 0, self.mRight - self.mLeft, self.mBottom - self.mTop, bool(arguments[0]), True)
        else:
            left, top, right, bottom = (int(value) for value in arguments)
            self._invalidate_internal(left - self.mScrollX, top - self.mScrollY, right - self.mScrollX, bottom - self.mScrollY, True, False)

    def _invalidate_internal(self, left, top, right, bottom, invalidate_cache, full_invalidate):
        if self.mGhostView is not None:
            self.mGhostView.invalidate(True)
            return
        if self._skip_invalidate():
            return
        private = self.mPrivateFlags
        if (private & (View.PFLAG_DRAWN | View.PFLAG_HAS_BOUNDS)) == (View.PFLAG_DRAWN | View.PFLAG_HAS_BOUNDS) \
                or (invalidate_cache and (private & View.PFLAG_DRAWING_CACHE_VALID) == View.PFLAG_DRAWING_CACHE_VALID) \
                or (private & View.PFLAG_INVALIDATED) != View.PFLAG_INVALIDATED \
                or (full_invalidate and self.isOpaque() != self.mLastIsOpaque):
            if full_invalidate:
                self.mLastIsOpaque = self.isOpaque()
                self.mPrivateFlags &= ~View.PFLAG_DRAWN
            self.mPrivateFlags |= View.PFLAG_DIRTY
            if invalidate_cache:
                self.mPrivateFlags |= View.PFLAG_INVALIDATED
                self.mPrivateFlags &= ~View.PFLAG_DRAWING_CACHE_VALID
            info = self.mAttachInfo
            parent = self.mParent
            if parent is not None and info is not None and left < right and top < bottom:
                damage = info.mTmpInvalRect
                damage.set(left, top, right, bottom)
                parent.invalidateChild(self, damage)
            if self.mBackground is not None and self.mBackground.isProjected():
                receiver = self._get_projection_receiver()
                if receiver is not None:
                    receiver.damageInParent()

    def _get_projection_receiver(self):
        parent = self.getParent()
        while isinstance(parent, View):
            if parent.mBackground is not None:
                return parent
            parent = parent.getParent()
        return None

    def invalidateViewProperty(self, invalidate_parent, force_redraw):
        renderer = self.mAttachInfo.mThreadedRenderer if self.mAttachInfo is not None else None
        if renderer is not None:
            renderer.note_property_change(self.mRenderNode)
        if not self.isHardwareAccelerated() or not self.mRenderNode.hasDisplayList() or (self.mPrivateFlags & View.PFLAG_DRAW_ANIMATION) != 0:
            if invalidate_parent:
                self.invalidateParentCaches()
            if force_redraw:
                self.mPrivateFlags |= View.PFLAG_DRAWN
            self.invalidate(False)
        else:
            self.damageInParent()

    def damageInParent(self):
        if self.mParent is not None and self.mAttachInfo is not None:
            if self.mAttachInfo.mThreadedRenderer is not None:
                self.mAttachInfo.mThreadedRenderer.note_property_change(self.mRenderNode)
            self.mParent.onDescendantInvalidated(self, self)

    def invalidateParentCaches(self):
        if isinstance(self.mParent, View):
            self.mParent.mPrivateFlags |= View.PFLAG_INVALIDATED

    def invalidateParentIfNeeded(self):
        if self.isHardwareAccelerated() and isinstance(self.mParent, View):
            self.mParent.invalidate(True)

    def invalidateParentIfNeededAndWasQuickRejected(self):
        if (self.mPrivateFlags2 & View.PFLAG2_VIEW_QUICK_REJECTED) != 0:
            self.invalidateParentIfNeeded()

    def isDirty(self):
        return (self.mPrivateFlags & View.PFLAG_DIRTY_MASK) != 0

    def getDrawingTime(self):
        return self.mAttachInfo.mDrawingTime if self.mAttachInfo is not None else 0

    def _ensure_transformation_info(self):
        if self.mTransformationInfo is None:
            self.mTransformationInfo = _TransformationInfo()

    def getMatrix(self):
        self._ensure_transformation_info()
        matrix = self.mTransformationInfo.mMatrix
        self.mRenderNode.getMatrix(matrix)
        return matrix

    def hasIdentityMatrix(self):
        return self.mRenderNode.hasIdentityMatrix()

    def getInverseMatrix(self):
        self._ensure_transformation_info()
        if self.mTransformationInfo.mInverseMatrix is None:
            self.mTransformationInfo.mInverseMatrix = Matrix()
        matrix = self.mTransformationInfo.mInverseMatrix
        self.mRenderNode.getInverseMatrix(matrix)
        return matrix

    def _dpi(self):
        return self.mResources.getDisplayMetrics().densityDpi

    def getCameraDistance(self):
        return _f(self.mRenderNode.getCameraDistance() * self._dpi())

    def setCameraDistance(self, distance):
        self.invalidateViewProperty(True, False)
        self.mRenderNode.setCameraDistance(abs(float(distance)) / self._dpi())
        self.invalidateViewProperty(False, False)
        self.invalidateParentIfNeededAndWasQuickRejected()

    def _set_node_property(self, getter, setter, value, force_redraw=True):
        value = _f(value)
        if value != getter():
            self.invalidateViewProperty(True, False)
            setter(value)
            self.invalidateViewProperty(False, force_redraw)
            self.invalidateParentIfNeededAndWasQuickRejected()

    def getRotation(self):
        return self.mRenderNode.getRotationZ()

    def setRotation(self, rotation):
        self._set_node_property(self.getRotation, self.mRenderNode.setRotationZ, rotation)

    def getRotationX(self):
        return self.mRenderNode.getRotationX()

    def setRotationX(self, rotation):
        self._set_node_property(self.getRotationX, self.mRenderNode.setRotationX, rotation)

    def getRotationY(self):
        return self.mRenderNode.getRotationY()

    def setRotationY(self, rotation):
        self._set_node_property(self.getRotationY, self.mRenderNode.setRotationY, rotation)

    def getScaleX(self):
        return self.mRenderNode.getScaleX()

    def setScaleX(self, scale):
        if _f(scale) != self.getScaleX():
            self._set_node_property(self.getScaleX, self.mRenderNode.setScaleX, _sanitize(scale, 'scaleX'))

    def getScaleY(self):
        return self.mRenderNode.getScaleY()

    def setScaleY(self, scale):
        if _f(scale) != self.getScaleY():
            self._set_node_property(self.getScaleY, self.mRenderNode.setScaleY, _sanitize(scale, 'scaleY'))

    def getPivotX(self):
        return self.mRenderNode.getPivotX()

    def setPivotX(self, pivot):
        if not self.mRenderNode.isPivotExplicitlySet() or _f(pivot) != self.getPivotX():
            self.invalidateViewProperty(True, False)
            self.mRenderNode.setPivotX(pivot)
            self.invalidateViewProperty(False, True)
            self.invalidateParentIfNeededAndWasQuickRejected()

    def getPivotY(self):
        return self.mRenderNode.getPivotY()

    def setPivotY(self, pivot):
        if not self.mRenderNode.isPivotExplicitlySet() or _f(pivot) != self.getPivotY():
            self.invalidateViewProperty(True, False)
            self.mRenderNode.setPivotY(pivot)
            self.invalidateViewProperty(False, True)
            self.invalidateParentIfNeededAndWasQuickRejected()

    def isPivotSet(self):
        return self.mRenderNode.isPivotExplicitlySet()

    def resetPivot(self):
        if self.mRenderNode.resetPivot():
            self.invalidateViewProperty(False, False)

    def getTranslationX(self):
        return self.mRenderNode.getTranslationX()

    def setTranslationX(self, value):
        self._set_node_property(self.getTranslationX, self.mRenderNode.setTranslationX, value)

    def getTranslationY(self):
        return self.mRenderNode.getTranslationY()

    def setTranslationY(self, value):
        self._set_node_property(self.getTranslationY, self.mRenderNode.setTranslationY, value)

    def getTranslationZ(self):
        return self.mRenderNode.getTranslationZ()

    def setTranslationZ(self, value):
        value = _f(value)
        if value != self.getTranslationZ():
            self._set_node_property(self.getTranslationZ, self.mRenderNode.setTranslationZ, _sanitize(value, 'translationZ'))

    def getElevation(self):
        return self.mRenderNode.getElevation()

    def setElevation(self, value):
        value = _f(value)
        if value != self.getElevation():
            self._set_node_property(self.getElevation, self.mRenderNode.setElevation, _sanitize(value, 'elevation'))

    def getX(self):
        return _f(self.mLeft + self.getTranslationX())

    def setX(self, x):
        self.setTranslationX(_f(x) - self.mLeft)

    def getY(self):
        return _f(self.mTop + self.getTranslationY())

    def setY(self, y):
        self.setTranslationY(_f(y) - self.mTop)

    def getZ(self):
        return _f(self.getElevation() + self.getTranslationZ())

    def setZ(self, z):
        self.setTranslationZ(_f(z) - self.getElevation())

    def setAnimationMatrix(self, matrix):
        self.invalidateViewProperty(True, False)
        self.mRenderNode.setAnimationMatrix(matrix)
        self.invalidateViewProperty(False, True)
        self.invalidateParentIfNeededAndWasQuickRejected()

    def getAnimationMatrix(self):
        return self.mRenderNode.getAnimationMatrix()

    def getAlpha(self):
        return self.mTransformationInfo.mAlpha if self.mTransformationInfo is not None else _f(1.0)

    def forceHasOverlappingRendering(self, value):
        self.mPrivateFlags3 |= View.PFLAG3_HAS_OVERLAPPING_RENDERING_FORCED
        if value:
            self.mPrivateFlags3 |= View.PFLAG3_OVERLAPPING_RENDERING_FORCED_VALUE
        else:
            self.mPrivateFlags3 &= ~View.PFLAG3_OVERLAPPING_RENDERING_FORCED_VALUE

    def getHasOverlappingRendering(self):
        if (self.mPrivateFlags3 & View.PFLAG3_HAS_OVERLAPPING_RENDERING_FORCED) != 0:
            return (self.mPrivateFlags3 & View.PFLAG3_OVERLAPPING_RENDERING_FORCED_VALUE) != 0
        return bool(self.hasOverlappingRendering())

    def hasOverlappingRendering(self):
        return True

    def setAlpha(self, alpha):
        self._ensure_transformation_info()
        alpha = _f(alpha)
        if self.mTransformationInfo.mAlpha != alpha:
            self.mTransformationInfo.mAlpha = alpha
            if self.onSetAlpha(_trunc(alpha * 255)):
                self.mPrivateFlags |= View.PFLAG_ALPHA_SET
                self.invalidateParentCaches()
                self.invalidate(True)
            else:
                self.mPrivateFlags &= ~View.PFLAG_ALPHA_SET
                self.invalidateViewProperty(True, False)
                self.mRenderNode.setAlpha(self._get_final_alpha())

    def _set_alpha_no_invalidation(self, alpha):
        self._ensure_transformation_info()
        alpha = _f(alpha)
        if self.mTransformationInfo.mAlpha != alpha:
            self.mTransformationInfo.mAlpha = alpha
            if self.onSetAlpha(_trunc(alpha * 255)):
                self.mPrivateFlags |= View.PFLAG_ALPHA_SET
                return True
            self.mPrivateFlags &= ~View.PFLAG_ALPHA_SET
            self.mRenderNode.setAlpha(self._get_final_alpha())
        return False

    def _set_alpha_internal(self, alpha):
        self._ensure_transformation_info()
        self.mTransformationInfo.mAlpha = _f(alpha)

    def setTransitionAlpha(self, alpha):
        self._ensure_transformation_info()
        alpha = _f(alpha)
        if self.mTransformationInfo.mTransitionAlpha != alpha:
            self.mTransformationInfo.mTransitionAlpha = alpha
            self.mPrivateFlags &= ~View.PFLAG_ALPHA_SET
            self.invalidateViewProperty(True, False)
            self.mRenderNode.setAlpha(self._get_final_alpha())

    def getTransitionAlpha(self):
        return self.mTransformationInfo.mTransitionAlpha if self.mTransformationInfo is not None else _f(1.0)

    def _get_final_alpha(self):
        if self.mTransformationInfo is not None:
            return _f(self.mTransformationInfo.mAlpha * self.mTransformationInfo.mTransitionAlpha)
        return _f(1.0)

    def setForceDarkAllowed(self, allow):
        if self.mRenderNode.setForceDarkAllowed(allow):
            self.invalidate()

    def isForceDarkAllowed(self):
        return self.mRenderNode.isForceDarkAllowed()

    def getClipToOutline(self):
        return self.mRenderNode.getClipToOutline()

    def setClipToOutline(self, clip_to_outline):
        self.damageInParent()
        if self.getClipToOutline() != bool(clip_to_outline):
            self.mRenderNode.setClipToOutline(bool(clip_to_outline))

    def setOutlineProvider(self, provider):
        if self.mOutlineProvider is not provider:
            self.mOutlineProvider = provider
            self.invalidateOutline()

    def getOutlineProvider(self):
        return self.mOutlineProvider

    def invalidateOutline(self):
        self._rebuild_outline()
        self.invalidateViewProperty(False, False)

    def _rebuild_outline(self):
        if self.mAttachInfo is None:
            return
        if self.mOutlineProvider is None:
            self.mRenderNode.setOutline(None)
        else:
            outline = self.mAttachInfo.mTmpOutline
            outline.setEmpty()
            outline.setAlpha(1.0)
            self.mOutlineProvider.getOutline(self, outline)
            self.mRenderNode.setOutline(outline)

    def hasShadow(self):
        return self.mRenderNode.hasShadow()

    def setOutlineSpotShadowColor(self, color):
        if self.mRenderNode.setSpotShadowColor(color):
            self.invalidateViewProperty(True, True)

    def getOutlineSpotShadowColor(self):
        return self.mRenderNode.getSpotShadowColor()

    def setOutlineAmbientShadowColor(self, color):
        if self.mRenderNode.setAmbientShadowColor(color):
            self.invalidateViewProperty(True, True)

    def getOutlineAmbientShadowColor(self):
        return self.mRenderNode.getAmbientShadowColor()

    def setClipBounds(self, clip_bounds):
        if clip_bounds is self.mClipBounds or (clip_bounds is not None and clip_bounds.equals(self.mClipBounds)):
            return
        if clip_bounds is not None:
            if self.mClipBounds is None:
                self.mClipBounds = Rect(clip_bounds)
            else:
                self.mClipBounds.set(clip_bounds)
        else:
            self.mClipBounds = None
        self.mRenderNode.setClipRect(self.mClipBounds)
        self.invalidateViewProperty(False, False)

    def getClipBounds(self, *out):
        if out:
            if self.mClipBounds is not None:
                out[0].set(self.mClipBounds)
                return True
            return False
        return Rect(self.mClipBounds) if self.mClipBounds is not None else None

    def setLayerType(self, layer_type, paint):
        layer_type = int(layer_type)
        if layer_type < View.LAYER_TYPE_NONE or layer_type > View.LAYER_TYPE_HARDWARE:
            raise _exc('java.lang.IllegalArgumentException', 'Layer type can only be one of: LAYER_TYPE_NONE, LAYER_TYPE_SOFTWARE or LAYER_TYPE_HARDWARE')
        if layer_type == self.mLayerType:
            self.setLayerPaint(paint)
            return
        if layer_type != View.LAYER_TYPE_SOFTWARE:
            self.destroyDrawingCache()
        self.mLayerType = layer_type
        self.mLayerPaint = None if layer_type == View.LAYER_TYPE_NONE else paint
        self.mRenderNode.setUseCompositingLayer(layer_type == View.LAYER_TYPE_HARDWARE, self.mLayerPaint)
        self.invalidateParentCaches()
        self.invalidate(True)

    def setRenderEffect(self, effect):
        if self.mRenderNode.setRenderEffect(effect):
            self.invalidateViewProperty(True, True)

    def setLayerPaint(self, paint):
        if self.mLayerType != View.LAYER_TYPE_NONE:
            self.mLayerPaint = paint
            if self.mLayerType == View.LAYER_TYPE_HARDWARE:
                if self.mRenderNode.setUseCompositingLayer(True, paint):
                    self.invalidateViewProperty(False, False)
            else:
                self.invalidate()

    def getLayerType(self):
        return self.mLayerType

    def buildLayer(self):
        if self.mLayerType == View.LAYER_TYPE_NONE:
            return
        if self.mAttachInfo is None:
            raise _exc('java.lang.IllegalStateException', 'This view must be attached to a window first')
        if self.getWidth() == 0 or self.getHeight() == 0:
            return
        if self.mLayerType == View.LAYER_TYPE_HARDWARE:
            self.updateDisplayListIfDirty()
        else:
            self.buildDrawingCache(True)

    def setDrawingCacheEnabled(self, enabled):
        self.mCachingFailed = False
        self.setFlags(View.DRAWING_CACHE_ENABLED if enabled else 0, View.DRAWING_CACHE_ENABLED)

    def isDrawingCacheEnabled(self):
        return (self.mViewFlags & View.DRAWING_CACHE_ENABLED) == View.DRAWING_CACHE_ENABLED

    def getDrawingCache(self, auto_scale=False):
        if (self.mViewFlags & View.WILL_NOT_CACHE_DRAWING) == View.WILL_NOT_CACHE_DRAWING:
            return None
        if (self.mViewFlags & View.DRAWING_CACHE_ENABLED) == View.DRAWING_CACHE_ENABLED:
            self.buildDrawingCache(auto_scale)
        return self.mDrawingCache if auto_scale else self.mUnscaledDrawingCache

    def destroyDrawingCache(self):
        if self.mDrawingCache is not None:
            self.mDrawingCache.recycle()
            self.mDrawingCache = None
        if self.mUnscaledDrawingCache is not None:
            self.mUnscaledDrawingCache.recycle()
            self.mUnscaledDrawingCache = None

    def setDrawingCacheBackgroundColor(self, color):
        if color != self.mDrawingCacheBackgroundColor:
            self.mDrawingCacheBackgroundColor = int(color)
            self.mPrivateFlags &= ~View.PFLAG_DRAWING_CACHE_VALID

    def getDrawingCacheBackgroundColor(self):
        return self.mDrawingCacheBackgroundColor

    def buildDrawingCache(self, auto_scale=False):
        if (self.mPrivateFlags & View.PFLAG_DRAWING_CACHE_VALID) == 0 or (self.mDrawingCache is None if auto_scale else self.mUnscaledDrawingCache is None):
            self._build_drawing_cache_impl(bool(auto_scale))

    def _build_drawing_cache_impl(self, auto_scale):
        from onegram.emulation.android_graphics_bitmap import Bitmap, Config
        from onegram.emulation.android_graphics_canvas import Canvas
        self.mCachingFailed = False
        width = self.mRight - self.mLeft
        height = self.mBottom - self.mTop
        info = self.mAttachInfo
        scaling = info is not None and info.mScalingRequired
        if auto_scale and scaling:
            width = _trunc(width * info.mApplicationScale + 0.5)
            height = _trunc(height * info.mApplicationScale + 0.5)
        background_color = self.mDrawingCacheBackgroundColor
        opaque = background_color != 0 or self.isOpaque()
        use_32_bit = info is not None and info.mUse32BitDrawingCache
        projected = width * height * (2 if opaque and not use_32_bit else 4)
        limit = ViewConfiguration.get(self.mContext).getScaledMaximumDrawingCacheSize()
        if width <= 0 or height <= 0 or projected > limit:
            if width > 0 and height > 0:
                _log().w(View.VIEW_LOG_TAG, '%s not displayed because it is too large to fit into a software layer (or drawing cache), needs %d bytes, only %d available'
                         % (self.getClass().getSimpleName(), projected, limit))
            self.destroyDrawingCache()
            self.mCachingFailed = True
            return
        clear = True
        bitmap = self.mDrawingCache if auto_scale else self.mUnscaledDrawingCache
        if bitmap is None or bitmap.getWidth() != width or bitmap.getHeight() != height:
            quality = Config.ARGB_8888 if not opaque or use_32_bit else Config.RGB_565
            if bitmap is not None:
                bitmap.recycle()
            bitmap = Bitmap.createBitmap(self.mResources.getDisplayMetrics(), width, height, quality)
            bitmap.setDensity(self.mResources.getDisplayMetrics().densityDpi)
            if auto_scale:
                self.mDrawingCache = bitmap
            else:
                self.mUnscaledDrawingCache = bitmap
            if opaque and use_32_bit:
                bitmap.setHasAlpha(False)
            clear = background_color != 0
        canvas = Canvas(bitmap)
        if clear:
            bitmap.eraseColor(background_color)
        self.computeScroll()
        restore = canvas.save()
        if auto_scale and scaling:
            canvas.scale(info.mApplicationScale, info.mApplicationScale)
        canvas.translate(float(-self.mScrollX), float(-self.mScrollY))
        self.mPrivateFlags |= View.PFLAG_DRAWN
        if self.mAttachInfo is None or not self.mAttachInfo.mHardwareAccelerated or self.mLayerType != View.LAYER_TYPE_NONE:
            self.mPrivateFlags |= View.PFLAG_DRAWING_CACHE_VALID
        if (self.mPrivateFlags & View.PFLAG_SKIP_DRAW) == View.PFLAG_SKIP_DRAW:
            self.mPrivateFlags &= ~View.PFLAG_DIRTY_MASK
            self.dispatchDraw(canvas)
            if self.mOverlay is not None and not self.mOverlay.isEmpty():
                self.mOverlay.getOverlayView().draw(canvas)
        else:
            self.draw(canvas)
        canvas.restoreToCount(restore)

    def canHaveDisplayList(self):
        return not (self.mAttachInfo is None or self.mAttachInfo.mThreadedRenderer is None)

    def dispatchGetDisplayList(self):
        return None

    def updateDisplayListIfDirty(self):
        node = self.mRenderNode
        if not self.canHaveDisplayList():
            return node
        if (self.mPrivateFlags & View.PFLAG_DRAWING_CACHE_VALID) == 0 or not node.hasDisplayList() or self.mRecreateDisplayList:
            if node.hasDisplayList() and not self.mRecreateDisplayList:
                self.mPrivateFlags |= View.PFLAG_DRAWN | View.PFLAG_DRAWING_CACHE_VALID
                self.mPrivateFlags &= ~View.PFLAG_DIRTY_MASK
                self.dispatchGetDisplayList()
                return node
            self.mRecreateDisplayList = True
            width = self.mRight - self.mLeft
            height = self.mBottom - self.mTop
            canvas = node.beginRecording(width, height)
            try:
                if self.getLayerType() == View.LAYER_TYPE_SOFTWARE:
                    self.buildDrawingCache(True)
                    cache = self.getDrawingCache(True)
                    if cache is not None:
                        canvas.drawBitmap(cache, 0.0, 0.0, self.mLayerPaint)
                else:
                    self.computeScroll()
                    canvas.translate(float(-self.mScrollX), float(-self.mScrollY))
                    self.mPrivateFlags |= View.PFLAG_DRAWN | View.PFLAG_DRAWING_CACHE_VALID
                    self.mPrivateFlags &= ~View.PFLAG_DIRTY_MASK
                    if (self.mPrivateFlags & View.PFLAG_SKIP_DRAW) == View.PFLAG_SKIP_DRAW:
                        self.dispatchDraw(canvas)
                        if self.mOverlay is not None and not self.mOverlay.isEmpty():
                            self.mOverlay.getOverlayView().draw(canvas)
                    else:
                        self.draw(canvas)
            finally:
                node.endRecording()
                self._set_display_list_properties(node)
                if self.mAttachInfo is not None and self.mAttachInfo.mThreadedRenderer is not None:
                    self.mAttachInfo.mThreadedRenderer.note_recorded(node)
        else:
            self.mPrivateFlags |= View.PFLAG_DRAWN | View.PFLAG_DRAWING_CACHE_VALID
            self.mPrivateFlags &= ~View.PFLAG_DIRTY_MASK
        return node

    def _reset_display_list(self):
        self.mRenderNode.discardDisplayList()
        if self.mBackgroundRenderNode is not None:
            self.mBackgroundRenderNode.discardDisplayList()

    def _set_display_list_properties(self, node):
        from onegram.emulation.android_view_animation import Transformation
        node.setHasOverlappingRendering(self.getHasOverlappingRendering())
        node.setClipToBounds(_is_group(self.mParent) and self.mParent.getClipChildren())
        alpha = 1.0
        parent = self.mParent
        if _is_group(parent) and (parent.mGroupFlags & parent.FLAG_SUPPORT_STATIC_TRANSFORMATIONS) != 0:
            transformation = parent._get_child_transformation()
            if parent.getChildStaticTransformation(self, transformation):
                kind = transformation.getTransformationType()
                if kind != Transformation.TYPE_IDENTITY:
                    if (kind & Transformation.TYPE_ALPHA) != 0:
                        alpha = transformation.getAlpha()
                    if (kind & Transformation.TYPE_MATRIX) != 0:
                        node.setAnimationMatrix(transformation.getMatrix())
        if self.mTransformationInfo is not None:
            alpha *= self._get_final_alpha()
            if alpha < 1 and self.onSetAlpha(_trunc(255 * alpha)):
                alpha = 1.0
            node.setAlpha(alpha)
        elif alpha < 1:
            node.setAlpha(alpha)

    def _draws_with_render_node(self, canvas):
        return self.mAttachInfo is not None and self.mAttachInfo.mHardwareAccelerated and canvas.isHardwareAccelerated()

    def _apply_legacy_animation(self, parent, drawing_time, animation, scaling_required):
        flags = parent.mGroupFlags
        if not animation.isInitialized():
            animation.initialize(self.mRight - self.mLeft, self.mBottom - self.mTop, parent.getWidth(), parent.getHeight())
            animation.initializeInvalidateRegion(0, 0, self.mRight - self.mLeft, self.mBottom - self.mTop)
            if self.mAttachInfo is not None:
                animation.setListenerHandler(self.mAttachInfo.mHandler)
            self.onAnimationStart()
        transformation = parent._get_child_transformation()
        more = animation.getTransformation(drawing_time, transformation, 1.0)
        invalidation_transform = transformation
        if more:
            if not animation.willChangeBounds():
                if (flags & (parent.FLAG_OPTIMIZE_INVALIDATE | parent.FLAG_ANIMATION_DONE)) == parent.FLAG_OPTIMIZE_INVALIDATE:
                    parent.mGroupFlags |= parent.FLAG_INVALIDATE_REQUIRED
                elif (flags & parent.FLAG_INVALIDATE_REQUIRED) == 0:
                    parent.mPrivateFlags |= View.PFLAG_DRAW_ANIMATION
                    parent.invalidate(self.mLeft, self.mTop, self.mRight, self.mBottom)
            else:
                if parent.mInvalidateRegion is None:
                    parent.mInvalidateRegion = RectF()
                region = parent.mInvalidateRegion
                animation.getInvalidateRegion(0, 0, self.mRight - self.mLeft, self.mBottom - self.mTop, region, invalidation_transform)
                parent.mPrivateFlags |= View.PFLAG_DRAW_ANIMATION
                left = self.mLeft + _trunc(region.left)
                top = self.mTop + _trunc(region.top)
                parent.invalidate(left, top, left + _trunc(region.width() + 0.5), top + _trunc(region.height() + 0.5))
        return bool(more)

    def _draw_with_parent(self, canvas, parent, drawing_time):
        from onegram.emulation.android_view_animation import Transformation
        hardware_canvas = canvas.isHardwareAccelerated()
        with_node = self._draws_with_render_node(canvas)
        more = False
        identity = self.hasIdentityMatrix()
        parent_flags = parent.mGroupFlags
        if (parent_flags & parent.FLAG_CLEAR_TRANSFORMATION) != 0:
            parent._get_child_transformation().clear()
            parent.mGroupFlags &= ~parent.FLAG_CLEAR_TRANSFORMATION
        transform_to_apply = None
        concat_matrix = False
        scaling_required = self.mAttachInfo is not None and self.mAttachInfo.mScalingRequired
        animation = self.getAnimation()
        if animation is not None:
            more = self._apply_legacy_animation(parent, drawing_time, animation, scaling_required)
            concat_matrix = animation.willChangeTransformationMatrix()
            if concat_matrix:
                self.mPrivateFlags3 |= View.PFLAG3_VIEW_IS_ANIMATING_TRANSFORM
            transform_to_apply = parent._get_child_transformation()
        else:
            if (self.mPrivateFlags3 & View.PFLAG3_VIEW_IS_ANIMATING_TRANSFORM) != 0:
                self.mRenderNode.setAnimationMatrix(None)
                self.mPrivateFlags3 &= ~View.PFLAG3_VIEW_IS_ANIMATING_TRANSFORM
            if not with_node and (parent_flags & parent.FLAG_SUPPORT_STATIC_TRANSFORMATIONS) != 0:
                transformation = parent._get_child_transformation()
                if parent.getChildStaticTransformation(self, transformation):
                    kind = transformation.getTransformationType()
                    transform_to_apply = transformation if kind != Transformation.TYPE_IDENTITY else None
                    concat_matrix = (kind & Transformation.TYPE_MATRIX) != 0
        concat_matrix = concat_matrix or not identity
        self.mPrivateFlags |= View.PFLAG_DRAWN
        if not concat_matrix and (parent_flags & (parent.FLAG_SUPPORT_STATIC_TRANSFORMATIONS | parent.FLAG_CLIP_CHILDREN)) == parent.FLAG_CLIP_CHILDREN \
                and canvas.quickReject(float(self.mLeft), float(self.mTop), float(self.mRight), float(self.mBottom)) and (self.mPrivateFlags & View.PFLAG_DRAW_ANIMATION) == 0:
            self.mPrivateFlags2 |= View.PFLAG2_VIEW_QUICK_REJECTED
            return more
        self.mPrivateFlags2 &= ~View.PFLAG2_VIEW_QUICK_REJECTED
        if hardware_canvas:
            self.mRecreateDisplayList = (self.mPrivateFlags & View.PFLAG_INVALIDATED) != 0
            self.mPrivateFlags &= ~View.PFLAG_INVALIDATED
        node = None
        cache = None
        layer_type = self.getLayerType()
        if layer_type == View.LAYER_TYPE_SOFTWARE or not with_node:
            if layer_type != View.LAYER_TYPE_NONE:
                layer_type = View.LAYER_TYPE_SOFTWARE
                self.buildDrawingCache(True)
            cache = self.getDrawingCache(True)
        if with_node:
            node = self.updateDisplayListIfDirty()
            if not node.hasDisplayList():
                node = None
                with_node = False
        sx = sy = 0
        if not with_node:
            self.computeScroll()
            sx = self.mScrollX
            sy = self.mScrollY
        with_cache = cache is not None and not with_node
        offset_for_scroll = cache is None and not with_node
        restore_to = -1
        if not with_node or transform_to_apply is not None:
            restore_to = canvas.save()
        if offset_for_scroll:
            canvas.translate(float(self.mLeft - sx), float(self.mTop - sy))
        else:
            if not with_node:
                canvas.translate(float(self.mLeft), float(self.mTop))
            if scaling_required:
                if with_node:
                    restore_to = canvas.save()
                scale = 1.0 / self.mAttachInfo.mApplicationScale
                canvas.scale(scale, scale)
        alpha = 1.0 if with_node else float(self.getAlpha() * self.getTransitionAlpha())
        if transform_to_apply is not None or alpha < 1 or not self.hasIdentityMatrix() or (self.mPrivateFlags3 & View.PFLAG3_VIEW_IS_ANIMATING_ALPHA) != 0:
            if transform_to_apply is not None or not identity:
                trans_x = trans_y = 0
                if offset_for_scroll:
                    trans_x, trans_y = -sx, -sy
                if transform_to_apply is not None:
                    if concat_matrix:
                        if with_node:
                            node.setAnimationMatrix(transform_to_apply.getMatrix())
                        else:
                            canvas.translate(float(-trans_x), float(-trans_y))
                            canvas.concat(transform_to_apply.getMatrix())
                            canvas.translate(float(trans_x), float(trans_y))
                        parent.mGroupFlags |= parent.FLAG_CLEAR_TRANSFORMATION
                    transform_alpha = transform_to_apply.getAlpha()
                    if transform_alpha < 1:
                        alpha *= transform_alpha
                        parent.mGroupFlags |= parent.FLAG_CLEAR_TRANSFORMATION
                if not identity and not with_node:
                    canvas.translate(float(-trans_x), float(-trans_y))
                    canvas.concat(self.getMatrix())
                    canvas.translate(float(trans_x), float(trans_y))
            if alpha < 1 or (self.mPrivateFlags3 & View.PFLAG3_VIEW_IS_ANIMATING_ALPHA) != 0:
                if alpha < 1:
                    self.mPrivateFlags3 |= View.PFLAG3_VIEW_IS_ANIMATING_ALPHA
                else:
                    self.mPrivateFlags3 &= ~View.PFLAG3_VIEW_IS_ANIMATING_ALPHA
                parent.mGroupFlags |= parent.FLAG_CLEAR_TRANSFORMATION
                if not with_cache:
                    multiplied = _trunc(255 * alpha)
                    if not self.onSetAlpha(multiplied):
                        if with_node:
                            node.setAlpha(alpha * self.getAlpha() * self.getTransitionAlpha())
                        elif layer_type == View.LAYER_TYPE_NONE:
                            canvas.saveLayerAlpha(float(sx), float(sy), float(sx + self.getWidth()), float(sy + self.getHeight()), multiplied)
                    else:
                        self.mPrivateFlags |= View.PFLAG_ALPHA_SET
        elif (self.mPrivateFlags & View.PFLAG_ALPHA_SET) == View.PFLAG_ALPHA_SET:
            self.onSetAlpha(255)
            self.mPrivateFlags &= ~View.PFLAG_ALPHA_SET
        if not with_node:
            if (parent_flags & parent.FLAG_CLIP_CHILDREN) != 0 and cache is None:
                if offset_for_scroll:
                    canvas.clipRect(float(sx), float(sy), float(sx + self.getWidth()), float(sy + self.getHeight()))
                else:
                    canvas.clipRect(0.0, 0.0, float(self.getWidth()), float(self.getHeight()))
            if self.mClipBounds is not None:
                canvas.clipRect(self.mClipBounds)
        if not with_cache:
            if with_node:
                self.mPrivateFlags &= ~View.PFLAG_DIRTY_MASK
                canvas.drawRenderNode(node)
            elif (self.mPrivateFlags & View.PFLAG_SKIP_DRAW) == View.PFLAG_SKIP_DRAW:
                self.mPrivateFlags &= ~View.PFLAG_DIRTY_MASK
                self.dispatchDraw(canvas)
            else:
                self.draw(canvas)
        elif cache is not None:
            from onegram.emulation.android_graphics_paint import Paint
            self.mPrivateFlags &= ~View.PFLAG_DIRTY_MASK
            if layer_type == View.LAYER_TYPE_NONE or self.mLayerPaint is None:
                cache_paint = parent.mCachePaint
                if cache_paint is None:
                    cache_paint = Paint()
                    cache_paint.setDither(False)
                    parent.mCachePaint = cache_paint
                cache_paint.setAlpha(_trunc(alpha * 255))
                canvas.drawBitmap(cache, 0.0, 0.0, cache_paint)
            else:
                layer_alpha = self.mLayerPaint.getAlpha()
                if alpha < 1:
                    self.mLayerPaint.setAlpha(_trunc(alpha * layer_alpha))
                canvas.drawBitmap(cache, 0.0, 0.0, self.mLayerPaint)
                if alpha < 1:
                    self.mLayerPaint.setAlpha(layer_alpha)
        if restore_to >= 0:
            canvas.restoreToCount(restore_to)
        if animation is not None and not more:
            if not hardware_canvas and not animation.getFillAfter():
                self.onSetAlpha(255)
            parent._finish_animating_view(self, animation)
        if more and hardware_canvas:
            if animation.hasAlpha() and (self.mPrivateFlags & View.PFLAG_ALPHA_SET) == View.PFLAG_ALPHA_SET:
                self.invalidate(True)
        self.mRecreateDisplayList = False
        return more

    def draw(self, canvas):
        private = self.mPrivateFlags
        self.mPrivateFlags = (private & ~View.PFLAG_DIRTY_MASK) | View.PFLAG_DRAWN
        self._draw_background(canvas)
        flags = self.mViewFlags
        horizontal_edges = (flags & View.FADING_EDGE_HORIZONTAL) != 0
        vertical_edges = (flags & View.FADING_EDGE_VERTICAL) != 0
        if not vertical_edges and not horizontal_edges:
            self.onDraw(canvas)
            self.dispatchDraw(canvas)
            if self.mOverlay is not None and not self.mOverlay.isEmpty():
                self.mOverlay.getOverlayView().dispatchDraw(canvas)
            self.onDrawForeground(canvas)
            self._draw_default_focus_highlight(canvas)
            return
        self._draw_with_fading_edges(canvas, horizontal_edges, vertical_edges)

    def _draw_with_fading_edges(self, canvas, horizontal_edges, vertical_edges):
        draw_top = draw_bottom = draw_left = draw_right = False
        top_strength = bottom_strength = left_strength = right_strength = 0.0
        padding_left = self.mPaddingLeft
        offset_required = self.isPaddingOffsetRequired()
        if offset_required:
            padding_left += self.getLeftPaddingOffset()
        left = self.mScrollX + padding_left
        right = left + self.mRight - self.mLeft - self.mPaddingRight - padding_left
        top = self.mScrollY + self.getFadeTop(offset_required)
        bottom = top + self.getFadeHeight(offset_required)
        if offset_required:
            right += self.getRightPaddingOffset()
            bottom += self.getBottomPaddingOffset()
        cache = self._get_scroll_cache()
        fade_height = float(cache.fadingEdgeLength)
        length = int(fade_height)
        if vertical_edges and top + length > bottom - length:
            length = _java_div(bottom - top, 2)
        if horizontal_edges and left + length > right - length:
            length = _java_div(right - left, 2)
        if vertical_edges:
            top_strength = max(0.0, min(1.0, float(self.getTopFadingEdgeStrength())))
            draw_top = top_strength * fade_height > 1.0
            bottom_strength = max(0.0, min(1.0, float(self.getBottomFadingEdgeStrength())))
            draw_bottom = bottom_strength * fade_height > 1.0
        if horizontal_edges:
            left_strength = max(0.0, min(1.0, float(self.getLeftFadingEdgeStrength())))
            draw_left = left_strength * fade_height > 1.0
            right_strength = max(0.0, min(1.0, float(self.getRightFadingEdgeStrength())))
            draw_right = right_strength * fade_height > 1.0
        save_count = canvas.getSaveCount()
        solid_color = self.getSolidColor()
        if solid_color == 0:
            if draw_top or draw_bottom or draw_left or draw_right:
                canvas.saveLayer(float(left), float(top), float(right), float(bottom), None)
        else:
            cache.setFadeColor(solid_color)
        self.onDraw(canvas)
        self.dispatchDraw(canvas)
        paint = cache.paint
        matrix = cache.matrix
        fade = cache.shader
        if draw_right:
            matrix.setScale(1.0, fade_height * right_strength)
            matrix.postRotate(90.0)
            matrix.postTranslate(float(right), float(top))
            fade.setLocalMatrix(matrix)
            paint.setShader(fade)
            canvas.drawRect(float(right - length), float(top), float(right), float(bottom), paint)
        if draw_left:
            matrix.setScale(1.0, fade_height * left_strength)
            matrix.postRotate(-90.0)
            matrix.postTranslate(float(left), float(top))
            fade.setLocalMatrix(matrix)
            paint.setShader(fade)
            canvas.drawRect(float(left), float(top), float(left + length), float(bottom), paint)
        if draw_bottom:
            matrix.setScale(1.0, fade_height * bottom_strength)
            matrix.postRotate(180.0)
            matrix.postTranslate(float(left), float(bottom))
            fade.setLocalMatrix(matrix)
            paint.setShader(fade)
            canvas.drawRect(float(left), float(bottom - length), float(right), float(bottom), paint)
        if draw_top:
            matrix.setScale(1.0, fade_height * top_strength)
            matrix.postTranslate(float(left), float(top))
            fade.setLocalMatrix(matrix)
            paint.setShader(fade)
            canvas.drawRect(float(left), float(top), float(right), float(top + length), paint)
        canvas.restoreToCount(save_count)
        if self.mOverlay is not None and not self.mOverlay.isEmpty():
            self.mOverlay.getOverlayView().dispatchDraw(canvas)
        self.onDrawForeground(canvas)
        self._draw_default_focus_highlight(canvas)

    def getSolidColor(self):
        return 0

    def isPaddingOffsetRequired(self):
        return False

    def getLeftPaddingOffset(self):
        return 0

    def getRightPaddingOffset(self):
        return 0

    def getTopPaddingOffset(self):
        return 0

    def getBottomPaddingOffset(self):
        return 0

    def getFadeTop(self, offset_required):
        top = self.mPaddingTop
        if offset_required:
            top += self.getTopPaddingOffset()
        return top

    def getFadeHeight(self, offset_required):
        padding = self.mPaddingTop
        if offset_required:
            padding += self.getTopPaddingOffset()
        return self.mBottom - self.mTop - self.mPaddingBottom - padding

    def _draw_background(self, canvas):
        background = self.mBackground
        if background is None:
            return
        self._set_background_bounds()
        if canvas.isHardwareAccelerated() and self.mAttachInfo is not None and self.mAttachInfo.mThreadedRenderer is not None:
            self.mBackgroundRenderNode = self._get_drawable_render_node(background, self.mBackgroundRenderNode)
            node = self.mBackgroundRenderNode
            if node is not None and node.hasDisplayList():
                node.setTranslationX(float(self.mScrollX))
                node.setTranslationY(float(self.mScrollY))
                canvas.drawRenderNode(node)
                return
        if (self.mScrollX | self.mScrollY) == 0:
            background.draw(canvas)
        else:
            canvas.translate(float(self.mScrollX), float(self.mScrollY))
            background.draw(canvas)
            canvas.translate(float(-self.mScrollX), float(-self.mScrollY))

    def _set_background_bounds(self):
        if self.mBackgroundSizeChanged and self.mBackground is not None:
            self.mBackground.setBounds(0, 0, self.mRight - self.mLeft, self.mBottom - self.mTop)
            self.mBackgroundSizeChanged = False
            self._rebuild_outline()

    def _get_drawable_render_node(self, drawable, node):
        if node is None:
            node = RenderNode(class_name(drawable))
        bounds = drawable.getBounds()
        canvas = node.beginRecording(bounds.width(), bounds.height())
        canvas.translate(float(-bounds.left), float(-bounds.top))
        try:
            drawable.draw(canvas)
        finally:
            node.endRecording()
        node.setPosition(bounds.left, bounds.top, bounds.right, bounds.bottom)
        node.setProjectBackwards(drawable.isProjected())
        node.setProjectionReceiver(True)
        node.setClipToBounds(False)
        if self.mAttachInfo is not None and self.mAttachInfo.mThreadedRenderer is not None:
            self.mAttachInfo.mThreadedRenderer.note_recorded(node)
        return node

    def onDraw(self, canvas):
        return None

    def dispatchDraw(self, canvas):
        return None

    def onDrawForeground(self, canvas):
        self._on_draw_scroll_indicators(canvas)
        self.onDrawScrollBars(canvas)
        foreground = self.mForegroundInfo.mDrawable if self.mForegroundInfo is not None else None
        if foreground is not None:
            info = self.mForegroundInfo
            if info.mBoundsChanged:
                info.mBoundsChanged = False
                if info.mInsidePadding:
                    info.mSelfBounds.set(0, 0, self.getWidth(), self.getHeight())
                else:
                    info.mSelfBounds.set(self.getPaddingLeft(), self.getPaddingTop(), self.getWidth() - self.getPaddingRight(), self.getHeight() - self.getPaddingBottom())
                Gravity.apply(info.mGravity, foreground.getIntrinsicWidth(), foreground.getIntrinsicHeight(), info.mSelfBounds, info.mOverlayBounds,
                              self.getLayoutDirection())
                foreground.setBounds(info.mOverlayBounds)
            foreground.draw(canvas)

    def _draw_default_focus_highlight(self, canvas):
        if self.mDefaultFocusHighlight is not None and self.isFocused():
            if self.mDefaultFocusHighlightSizeChanged:
                self.mDefaultFocusHighlightSizeChanged = False
                left = self.mScrollX
                top = self.mScrollY
                self.mDefaultFocusHighlight.setBounds(left, top, left + self.mRight - self.mLeft, top + self.mBottom - self.mTop)
            self.mDefaultFocusHighlight.draw(canvas)

    def getScrollX(self):
        return self.mScrollX

    def getScrollY(self):
        return self.mScrollY

    def setScrollX(self, value):
        self.scrollTo(value, self.mScrollY)

    def setScrollY(self, value):
        self.scrollTo(self.mScrollX, value)

    def scrollTo(self, x, y):
        x, y = int(x), int(y)
        if self.mScrollX != x or self.mScrollY != y:
            old_x, old_y = self.mScrollX, self.mScrollY
            self.mScrollX = x
            self.mScrollY = y
            self.invalidateParentCaches()
            self.onScrollChanged(self.mScrollX, self.mScrollY, old_x, old_y)
            if not self.awakenScrollBars():
                self.postInvalidateOnAnimation()

    def scrollBy(self, x, y):
        self.scrollTo(self.mScrollX + int(x), self.mScrollY + int(y))

    def onScrollChanged(self, left, top, old_left, old_top):
        self.mBackgroundSizeChanged = True
        self.mDefaultFocusHighlightSizeChanged = True
        if self.mForegroundInfo is not None:
            self.mForegroundInfo.mBoundsChanged = True
        if self.mAttachInfo is not None:
            self.mAttachInfo.mViewScrollChanged = True
        if self.mListenerInfo is not None and self.mListenerInfo.mOnScrollChangeListener is not None:
            call(self.mListenerInfo.mOnScrollChangeListener, 'onScrollChange', self, left, top, old_left, old_top)

    def computeScroll(self):
        return None

    def getDrawingRect(self, rect):
        rect.left = self.mScrollX
        rect.top = self.mScrollY
        rect.right = self.mScrollX + (self.mRight - self.mLeft)
        rect.bottom = self.mScrollY + (self.mBottom - self.mTop)

    def computeHorizontalScrollRange(self):
        return self.getWidth()

    def computeHorizontalScrollOffset(self):
        return self.mScrollX

    def computeHorizontalScrollExtent(self):
        return self.getWidth()

    def computeVerticalScrollRange(self):
        return self.getHeight()

    def computeVerticalScrollOffset(self):
        return self.mScrollY

    def computeVerticalScrollExtent(self):
        return self.getHeight()

    def canScrollHorizontally(self, direction):
        offset = self.computeHorizontalScrollOffset()
        span = self.computeHorizontalScrollRange() - self.computeHorizontalScrollExtent()
        if span == 0:
            return False
        return offset > 0 if direction < 0 else offset < span - 1

    def canScrollVertically(self, direction):
        offset = self.computeVerticalScrollOffset()
        span = self.computeVerticalScrollRange() - self.computeVerticalScrollExtent()
        if span == 0:
            return False
        return offset > 0 if direction < 0 else offset < span - 1

    def overScrollBy(self, delta_x, delta_y, scroll_x, scroll_y, range_x, range_y, max_x, max_y, is_touch_event):
        mode = self.mOverScrollMode
        can_horizontal = self.computeHorizontalScrollRange() > self.computeHorizontalScrollExtent()
        can_vertical = self.computeVerticalScrollRange() > self.computeVerticalScrollExtent()
        over_horizontal = mode == View.OVER_SCROLL_ALWAYS or (mode == View.OVER_SCROLL_IF_CONTENT_SCROLLS and can_horizontal)
        over_vertical = mode == View.OVER_SCROLL_ALWAYS or (mode == View.OVER_SCROLL_IF_CONTENT_SCROLLS and can_vertical)
        new_x = scroll_x + delta_x
        if not over_horizontal:
            max_x = 0
        new_y = scroll_y + delta_y
        if not over_vertical:
            max_y = 0
        left, right = -max_x, max_x + range_x
        top, bottom = -max_y, max_y + range_y
        clamped_x = clamped_y = False
        if new_x > right:
            new_x, clamped_x = right, True
        elif new_x < left:
            new_x, clamped_x = left, True
        if new_y > bottom:
            new_y, clamped_y = bottom, True
        elif new_y < top:
            new_y, clamped_y = top, True
        self.onOverScrolled(new_x, new_y, clamped_x, clamped_y)
        return clamped_x or clamped_y

    def onOverScrolled(self, scroll_x, scroll_y, clamped_x, clamped_y):
        return None

    def getOverScrollMode(self):
        return self.mOverScrollMode

    def setOverScrollMode(self, mode):
        if mode not in (View.OVER_SCROLL_ALWAYS, View.OVER_SCROLL_IF_CONTENT_SCROLLS, View.OVER_SCROLL_NEVER):
            raise _exc('java.lang.IllegalArgumentException', 'Invalid overscroll mode %d' % mode)
        self.mOverScrollMode = int(mode)

    def _init_scroll_cache(self):
        if self.mScrollCache is None:
            self.mScrollCache = _ScrollabilityCache(ViewConfiguration.get(self.mContext), self)

    def _get_scroll_cache(self):
        self._init_scroll_cache()
        return self.mScrollCache

    def _initialize_scroll_bar_drawable(self):
        from onegram.emulation.android_widget_scrollbar import ScrollBarDrawable, default_thumb_drawable
        cache = self.mScrollCache
        if cache.scrollBar is None:
            cache.scrollBar = ScrollBarDrawable()
            cache.scrollBar.setState(self.getDrawableState())
            cache.scrollBar.setCallback(self)
            cache.scrollBar.setVerticalThumbDrawable(default_thumb_drawable())
            cache.scrollBar.setHorizontalThumbDrawable(default_thumb_drawable())

    def initializeScrollbars(self, typed_array):
        self._init_scroll_cache()
        self._initialize_scroll_bar_drawable()
        self.resolvePadding()

    def initializeFadingEdge(self, typed_array):
        self._init_scroll_cache()

    def setVerticalFadingEdgeEnabled(self, enabled):
        if self.isVerticalFadingEdgeEnabled() != bool(enabled):
            if enabled:
                self._init_scroll_cache()
            self.mViewFlags ^= View.FADING_EDGE_VERTICAL

    def isVerticalFadingEdgeEnabled(self):
        return (self.mViewFlags & View.FADING_EDGE_VERTICAL) == View.FADING_EDGE_VERTICAL

    def setHorizontalFadingEdgeEnabled(self, enabled):
        if self.isHorizontalFadingEdgeEnabled() != bool(enabled):
            if enabled:
                self._init_scroll_cache()
            self.mViewFlags ^= View.FADING_EDGE_HORIZONTAL

    def isHorizontalFadingEdgeEnabled(self):
        return (self.mViewFlags & View.FADING_EDGE_HORIZONTAL) == View.FADING_EDGE_HORIZONTAL

    def getFadingEdge(self):
        return self.mViewFlags & View.FADING_EDGE_MASK

    def getFadingEdgeLength(self):
        if self.mScrollCache is not None and (self.mViewFlags & View.FADING_EDGE_MASK) != View.FADING_EDGE_NONE:
            return self.mScrollCache.fadingEdgeLength
        return 0

    def setFadingEdgeLength(self, length):
        self._init_scroll_cache()
        self.mScrollCache.fadingEdgeLength = int(length)

    def getVerticalFadingEdgeLength(self):
        if self.isVerticalFadingEdgeEnabled() and self.mScrollCache is not None:
            return self.mScrollCache.fadingEdgeLength
        return 0

    def getHorizontalFadingEdgeLength(self):
        if self.isHorizontalFadingEdgeEnabled() and self.mScrollCache is not None:
            return self.mScrollCache.fadingEdgeLength
        return 0

    def getTopFadingEdgeStrength(self):
        return _f(1.0) if self.computeVerticalScrollOffset() > 0 else _f(0.0)

    def getBottomFadingEdgeStrength(self):
        return _f(1.0) if self.computeVerticalScrollOffset() + self.computeVerticalScrollExtent() < self.computeVerticalScrollRange() else _f(0.0)

    def getLeftFadingEdgeStrength(self):
        return _f(1.0) if self.computeHorizontalScrollOffset() > 0 else _f(0.0)

    def getRightFadingEdgeStrength(self):
        return _f(1.0) if self.computeHorizontalScrollOffset() + self.computeHorizontalScrollExtent() < self.computeHorizontalScrollRange() else _f(0.0)

    def isHorizontalScrollBarEnabled(self):
        return (self.mViewFlags & View.SCROLLBARS_HORIZONTAL) == View.SCROLLBARS_HORIZONTAL

    def setHorizontalScrollBarEnabled(self, enabled):
        if self.isHorizontalScrollBarEnabled() != bool(enabled):
            self.mViewFlags ^= View.SCROLLBARS_HORIZONTAL
            if enabled:
                self._init_scroll_cache()
                self._initialize_scroll_bar_drawable()
            self.computeOpaqueFlags()
            self.resolvePadding()

    def isVerticalScrollBarEnabled(self):
        return (self.mViewFlags & View.SCROLLBARS_VERTICAL) == View.SCROLLBARS_VERTICAL

    def setVerticalScrollBarEnabled(self, enabled):
        if self.isVerticalScrollBarEnabled() != bool(enabled):
            self.mViewFlags ^= View.SCROLLBARS_VERTICAL
            if enabled:
                self._init_scroll_cache()
                self._initialize_scroll_bar_drawable()
            self.computeOpaqueFlags()
            self.resolvePadding()

    def setScrollbarFadingEnabled(self, fade):
        self._init_scroll_cache()
        self.mScrollCache.fadeScrollBars = bool(fade)
        self.mScrollCache.state = _ScrollabilityCache.OFF if fade else _ScrollabilityCache.ON

    def isScrollbarFadingEnabled(self):
        return self.mScrollCache is not None and self.mScrollCache.fadeScrollBars

    def getScrollBarDefaultDelayBeforeFade(self):
        return ViewConfiguration.getScrollDefaultDelay() if self.mScrollCache is None else self.mScrollCache.scrollBarDefaultDelayBeforeFade

    def setScrollBarDefaultDelayBeforeFade(self, delay):
        self._get_scroll_cache().scrollBarDefaultDelayBeforeFade = int(delay)

    def getScrollBarFadeDuration(self):
        return ViewConfiguration.getScrollBarFadeDuration() if self.mScrollCache is None else self.mScrollCache.scrollBarFadeDuration

    def setScrollBarFadeDuration(self, duration):
        self._get_scroll_cache().scrollBarFadeDuration = int(duration)

    def getScrollBarSize(self):
        return ViewConfiguration.get(self.mContext).getScaledScrollBarSize() if self.mScrollCache is None else self.mScrollCache.scrollBarSize

    def setScrollBarSize(self, size):
        self._get_scroll_cache().scrollBarSize = int(size)

    def setScrollBarStyle(self, style):
        if style != (self.mViewFlags & View.SCROLLBARS_STYLE_MASK):
            self.mViewFlags = (self.mViewFlags & ~View.SCROLLBARS_STYLE_MASK) | (int(style) & View.SCROLLBARS_STYLE_MASK)
            self.computeOpaqueFlags()
            self.resolvePadding()

    def getScrollBarStyle(self):
        return self.mViewFlags & View.SCROLLBARS_STYLE_MASK

    def setVerticalScrollbarPosition(self, position):
        if self.mVerticalScrollbarPosition != position:
            self.mVerticalScrollbarPosition = int(position)
            self.computeOpaqueFlags()
            self.resolvePadding()

    def getVerticalScrollbarPosition(self):
        return self.mVerticalScrollbarPosition

    def setScrollIndicators(self, indicators, mask=0x3f):
        mask = (int(mask) << View.SCROLL_INDICATORS_TO_PFLAGS3_LSHIFT) & View.SCROLL_INDICATORS_PFLAG3_MASK
        indicators = (int(indicators) << View.SCROLL_INDICATORS_TO_PFLAGS3_LSHIFT) & mask
        updated = (self.mPrivateFlags3 & ~mask) | indicators
        if self.mPrivateFlags3 != updated:
            self.mPrivateFlags3 = updated
            if indicators != 0 and self.mScrollIndicatorDrawable is None:
                self._initialize_scroll_indicators()
            self.invalidate()

    def getScrollIndicators(self):
        return (self.mPrivateFlags3 & View.SCROLL_INDICATORS_PFLAG3_MASK) >> View.SCROLL_INDICATORS_TO_PFLAGS3_LSHIFT

    def _initialize_scroll_indicators(self):
        from onegram.emulation.android_color_state import ColorStateList
        from onegram.emulation.android_graphics_drawable_shape import GradientDrawable
        drawable = GradientDrawable()
        drawable.setColor(_i32(0x1f000000))
        size = max(1, _trunc(self.mResources.getDisplayMetrics().density + 0.5))
        drawable.setSize(size, size)
        drawable.setTintList(ColorStateList.valueOf(_i32(0xff000000)))
        self.mScrollIndicatorDrawable = drawable

    def getVerticalScrollbarWidth(self):
        cache = self.mScrollCache
        if cache is not None and cache.scrollBar is not None:
            size = cache.scrollBar.getSize(True)
            return size if size > 0 else cache.scrollBarSize
        return 0

    def getHorizontalScrollbarHeight(self):
        cache = self.mScrollCache
        if cache is not None and cache.scrollBar is not None:
            size = cache.scrollBar.getSize(False)
            return size if size > 0 else cache.scrollBarSize
        return 0

    def awakenScrollBars(self, *arguments):
        if not arguments:
            return self.mScrollCache is not None and self.awakenScrollBars(self.mScrollCache.scrollBarDefaultDelayBeforeFade, True)
        start_delay = int(arguments[0])
        invalidate = bool(arguments[1]) if len(arguments) > 1 else True
        cache = self.mScrollCache
        if cache is None or not cache.fadeScrollBars:
            return False
        if cache.scrollBar is None:
            self._initialize_scroll_bar_drawable()
        if self.isHorizontalScrollBarEnabled() or self.isVerticalScrollBarEnabled():
            from onegram.emulation.android_view_animation import AnimationUtils
            if invalidate:
                self.postInvalidateOnAnimation()
            if cache.state == _ScrollabilityCache.OFF:
                start_delay = max(750, start_delay)
            fade_start = AnimationUtils.currentAnimationTimeMillis() + start_delay
            cache.fadeStartTime = fade_start
            cache.state = _ScrollabilityCache.ON
            if self.mAttachInfo is not None:
                self.mAttachInfo.mHandler.removeCallbacks(cache)
                self.mAttachInfo.mHandler.postAtTime(cache, fade_start)
            return True
        return False

    def _initial_awaken_scroll_bars(self):
        return self.mScrollCache is not None and self.awakenScrollBars(self.mScrollCache.scrollBarDefaultDelayBeforeFade * 4, True)

    def _get_scroll_indicator_bounds(self, out):
        out.left = self.mScrollX
        out.right = self.mScrollX + self.mRight - self.mLeft
        out.top = self.mScrollY
        out.bottom = self.mScrollY + self.mBottom - self.mTop

    def _on_draw_scroll_indicators(self, canvas):
        if (self.mPrivateFlags3 & View.SCROLL_INDICATORS_PFLAG3_MASK) == 0:
            return
        drawable = self.mScrollIndicatorDrawable
        if drawable is None or self.mAttachInfo is None:
            return
        height = drawable.getIntrinsicHeight()
        width = drawable.getIntrinsicWidth()
        rect = self.mAttachInfo.mTmpInvalRect
        self._get_scroll_indicator_bounds(rect)
        if (self.mPrivateFlags3 & View.PFLAG3_SCROLL_INDICATOR_TOP) != 0 and self.canScrollVertically(-1):
            drawable.setBounds(rect.left, rect.top, rect.right, rect.top + height)
            drawable.draw(canvas)
        if (self.mPrivateFlags3 & View.PFLAG3_SCROLL_INDICATOR_BOTTOM) != 0 and self.canScrollVertically(1):
            drawable.setBounds(rect.left, rect.bottom - height, rect.right, rect.bottom)
            drawable.draw(canvas)
        if self.getLayoutDirection() == View.LAYOUT_DIRECTION_RTL:
            left_rtl, right_rtl = View.PFLAG3_SCROLL_INDICATOR_END, View.PFLAG3_SCROLL_INDICATOR_START
        else:
            left_rtl, right_rtl = View.PFLAG3_SCROLL_INDICATOR_START, View.PFLAG3_SCROLL_INDICATOR_END
        if (self.mPrivateFlags3 & (View.PFLAG3_SCROLL_INDICATOR_LEFT | left_rtl)) != 0 and self.canScrollHorizontally(-1):
            drawable.setBounds(rect.left, rect.top, rect.left + width, rect.bottom)
            drawable.draw(canvas)
        if (self.mPrivateFlags3 & (View.PFLAG3_SCROLL_INDICATOR_RIGHT | right_rtl)) != 0 and self.canScrollHorizontally(1):
            drawable.setBounds(rect.right - width, rect.top, rect.right, rect.bottom)
            drawable.draw(canvas)

    def _get_horizontal_scroll_bar_bounds(self, bounds):
        inside = ~0 if (self.mViewFlags & View.SCROLLBARS_OUTSIDE_MASK) == 0 else 0
        draw_vertical = self.isVerticalScrollBarEnabled() and not self.isVerticalScrollBarHidden()
        size = self.getHorizontalScrollbarHeight()
        gap = self.getVerticalScrollbarWidth() if draw_vertical else 0
        width = self.mRight - self.mLeft
        height = self.mBottom - self.mTop
        bounds.top = self.mScrollY + height - size - (self.mUserPaddingBottom & inside)
        bounds.left = self.mScrollX + (self.mPaddingLeft & inside)
        bounds.right = self.mScrollX + width - (self.mUserPaddingRight & inside) - gap
        bounds.bottom = bounds.top + size

    def _get_vertical_scroll_bar_bounds(self, bounds):
        inside = ~0 if (self.mViewFlags & View.SCROLLBARS_OUTSIDE_MASK) == 0 else 0
        size = self.getVerticalScrollbarWidth()
        position = self.mVerticalScrollbarPosition
        if position == View.SCROLLBAR_POSITION_DEFAULT:
            position = View.SCROLLBAR_POSITION_LEFT if self.isLayoutRtl() else View.SCROLLBAR_POSITION_RIGHT
        width = self.mRight - self.mLeft
        height = self.mBottom - self.mTop
        if position == View.SCROLLBAR_POSITION_LEFT:
            bounds.left = self.mScrollX + (self.mUserPaddingLeft & inside)
        else:
            bounds.left = self.mScrollX + width - size - (self.mUserPaddingRight & inside)
        bounds.top = self.mScrollY + (self.mPaddingTop & inside)
        bounds.right = bounds.left + size
        bounds.bottom = self.mScrollY + height - (self.mUserPaddingBottom & inside)

    def onDrawScrollBars(self, canvas):
        cache = self.mScrollCache
        if cache is None:
            return
        state = cache.state
        if state == _ScrollabilityCache.OFF:
            return
        invalidate = False
        if state == _ScrollabilityCache.FADING:
            from onegram.emulation.android_widget_scrollbar import Result
            if cache.interpolatorValues is None:
                cache.interpolatorValues = [0.0]
            values = cache.interpolatorValues
            if cache.scrollBarInterpolator.timeToValues(values) is Result.FREEZE_END:
                cache.state = _ScrollabilityCache.OFF
            else:
                cache.scrollBar.mutate().setAlpha(_round(values[0]))
            invalidate = True
        else:
            cache.scrollBar.mutate().setAlpha(255)
        draw_horizontal = self.isHorizontalScrollBarEnabled()
        draw_vertical = self.isVerticalScrollBarEnabled() and not self.isVerticalScrollBarHidden()
        if draw_vertical or draw_horizontal:
            scroll_bar = cache.scrollBar
            if draw_horizontal:
                scroll_bar.setParameters(self.computeHorizontalScrollRange(), self.computeHorizontalScrollOffset(), self.computeHorizontalScrollExtent(), False)
                bounds = cache.mScrollBarBounds
                self._get_horizontal_scroll_bar_bounds(bounds)
                self.onDrawHorizontalScrollBar(canvas, scroll_bar, bounds.left, bounds.top, bounds.right, bounds.bottom)
                if invalidate:
                    self.invalidate(bounds)
            if draw_vertical:
                scroll_bar.setParameters(self.computeVerticalScrollRange(), self.computeVerticalScrollOffset(), self.computeVerticalScrollExtent(), True)
                bounds = cache.mScrollBarBounds
                self._get_vertical_scroll_bar_bounds(bounds)
                self.onDrawVerticalScrollBar(canvas, scroll_bar, bounds.left, bounds.top, bounds.right, bounds.bottom)
                if invalidate:
                    self.invalidate(bounds)

    def isVerticalScrollBarHidden(self):
        return False

    def onDrawHorizontalScrollBar(self, canvas, scroll_bar, left, top, right, bottom):
        scroll_bar.setBounds(left, top, right, bottom)
        scroll_bar.draw(canvas)

    def onDrawVerticalScrollBar(self, canvas, scroll_bar, left, top, right, bottom):
        scroll_bar.setBounds(left, top, right, bottom)
        scroll_bar.draw(canvas)

    def getHitRect(self, rect):
        if self.hasIdentityMatrix() or self.mAttachInfo is None:
            rect.set(self.mLeft, self.mTop, self.mRight, self.mBottom)
        else:
            transformed = self.mAttachInfo.mTmpTransformRect
            transformed.set(0.0, 0.0, float(self.getWidth()), float(self.getHeight()))
            self.getMatrix().mapRect(transformed)
            rect.set(_trunc(transformed.left) + self.mLeft, _trunc(transformed.top) + self.mTop, _trunc(transformed.right) + self.mLeft,
                     _trunc(transformed.bottom) + self.mTop)

    def getGlobalVisibleRect(self, rect, offset=None):
        width = self.mRight - self.mLeft
        height = self.mBottom - self.mTop
        if width > 0 and height > 0:
            rect.set(0, 0, width, height)
            if offset is not None:
                offset.set(-self.mScrollX, -self.mScrollY)
            return self.mParent is None or bool(self.mParent.getChildVisibleRect(self, rect, offset))
        return False

    def getLocalVisibleRect(self, rect):
        offset = self.mAttachInfo.mPoint if self.mAttachInfo is not None else Point()
        if self.getGlobalVisibleRect(rect, offset):
            rect.offset(-offset.x, -offset.y)
            return True
        return False

    def getLocationOnScreen(self, *location):
        if not location:
            result = jvm.array_type('int')([0, 0])
            self.getLocationOnScreen(result)
            return result
        out = location[0]
        self.getLocationInWindow(out)
        info = self.mAttachInfo
        if info is not None:
            out[0] += info.mWindowLeft
            out[1] += info.mWindowTop

    def getLocationInWindow(self, location):
        if location is None or len(location) < 2:
            raise _exc('java.lang.IllegalArgumentException', 'outLocation must be an array of two integers')
        location[0] = 0
        location[1] = 0
        self.transformFromViewToWindowSpace(location)

    def getLocationInSurface(self, location):
        self.getLocationInWindow(location)

    def transformFromViewToWindowSpace(self, location):
        if location is None or len(location) < 2:
            raise _exc('java.lang.IllegalArgumentException', 'inOutLocation must be an array of two integers')
        if self.mAttachInfo is None:
            location[0] = location[1] = 0
            return
        position = [_f(location[0]), _f(location[1])]
        if not self.hasIdentityMatrix():
            self.getMatrix().mapPoints(position)
        position[0] = _f(position[0] + self.mLeft)
        position[1] = _f(position[1] + self.mTop)
        parent = self.mParent
        while isinstance(parent, View):
            position[0] = _f(position[0] - parent.mScrollX)
            position[1] = _f(position[1] - parent.mScrollY)
            if not parent.hasIdentityMatrix():
                parent.getMatrix().mapPoints(position)
            position[0] = _f(position[0] + parent.mLeft)
            position[1] = _f(position[1] + parent.mTop)
            parent = parent.mParent
        if parent is not None:
            position[1] = _f(position[1] - parent.mCurScrollY)
        location[0] = _round(position[0])
        location[1] = _round(position[1])

    def transformMatrixToGlobal(self, matrix):
        parent = self.mParent
        if isinstance(parent, View):
            parent.transformMatrixToGlobal(matrix)
            matrix.preTranslate(float(-parent.mScrollX), float(-parent.mScrollY))
        elif parent is not None:
            parent.transformMatrixToGlobal(matrix)
            matrix.preTranslate(0.0, float(-parent.mCurScrollY))
        matrix.preTranslate(float(self.mLeft), float(self.mTop))
        if not self.hasIdentityMatrix():
            matrix.preConcat(self.getMatrix())

    def transformMatrixToLocal(self, matrix):
        parent = self.mParent
        if isinstance(parent, View):
            parent.transformMatrixToLocal(matrix)
            matrix.postTranslate(float(parent.mScrollX), float(parent.mScrollY))
        elif parent is not None:
            parent.transformMatrixToLocal(matrix)
            matrix.postTranslate(0.0, float(parent.mCurScrollY))
        matrix.postTranslate(float(-self.mLeft), float(-self.mTop))
        if not self.hasIdentityMatrix():
            matrix.postConcat(self.getInverseMatrix())

    def toGlobalMotionEvent(self, event):
        info = self.mAttachInfo
        if info is None:
            return False
        matrix = info.mTmpMatrix
        matrix.reset()
        self.transformMatrixToGlobal(matrix)
        event.transform(matrix)
        return True

    def toLocalMotionEvent(self, event):
        info = self.mAttachInfo
        if info is None:
            return False
        matrix = info.mTmpMatrix
        matrix.reset()
        self.transformMatrixToLocal(matrix)
        event.transform(matrix)
        return True


def _sanitize(value, name):
    value = _f(value)
    if -_FLOAT_MAX <= value <= _FLOAT_MAX:
        return value
    if value < -_FLOAT_MAX:
        if View.sThrowOnInvalidFloatProperties:
            raise _exc('java.lang.IllegalArgumentException', "Cannot set '%s' to %s, the value must be >= %s" % (name, _float_text(value), _float_text(-_FLOAT_MAX)))
        return _f(-_FLOAT_MAX)
    if value > _FLOAT_MAX:
        if View.sThrowOnInvalidFloatProperties:
            raise _exc('java.lang.IllegalArgumentException', "Cannot set '%s' to %s, the value must be <= %s" % (name, _float_text(value), _float_text(_FLOAT_MAX)))
        return _f(_FLOAT_MAX)
    if View.sThrowOnInvalidFloatProperties:
        raise _exc('java.lang.IllegalArgumentException', "Cannot set '%s' to Float.NaN" % name)
    return _f(0.0)


def _float_text(value):
    from onegram.emulation.java_lang_core import float_string
    return float_string(value)


def _java_div(numerator, denominator):
    quotient = abs(numerator) // abs(denominator)
    return quotient if (numerator >= 0) == (denominator > 0) else -quotient


def _blend_from_porter_duff(mode):
    if mode is None:
        return None
    from onegram.emulation.android_graphics_color import BlendMode
    return BlendMode.fromValue(mode.nativeInt)


def _porter_duff_from_blend(mode):
    from onegram.emulation.android_graphics_color import BlendMode
    return BlendMode.blendModeToPorterDuffMode(mode)


def _class_string(value):
    if isinstance(value, JavaObject):
        return value.getClass().toString()
    return 'class ' + class_name(value)


def _resolve_id(context, identifier):
    if identifier == View.NO_ID or context is None:
        return 'NO_ID'
    resources = context.getResources()
    if (identifier >> 24) == 0:
        return '0x%x' % identifier
    try:
        return '%s:%s/%s' % (resources.getResourcePackageName(identifier), resources.getResourceTypeName(identifier), resources.getResourceEntryName(identifier))
    except Exception as error:
        if not _is_not_found(error):
            raise
        return '0x%x' % identifier


def _is_not_found(error):
    java = jvm.find_class('android.content.res.Resources$NotFoundException')
    return java is not None and java._python_class is not None and isinstance(error, java._python_class)
