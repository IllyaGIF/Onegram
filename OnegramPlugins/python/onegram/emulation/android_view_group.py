import functools
import threading

from onegram import jcollections, jvm
from onegram.emulation.android_graphics_rect import Rect, RectF
from onegram.emulation.android_os import SystemClock
from onegram.emulation.android_view_config import MeasureSpec
from onegram.emulation.android_view_input import InputDevice, MotionEvent, abstract, call
from onegram.emulation.android_view_view import View, ViewManager, ViewParent, _trunc
from onegram.jvm import JavaObject, java_class, java_interface


def _exc(name, message=None):
    return jcollections._exc(name, message)


@java_interface('android.view.ViewGroup$OnHierarchyChangeListener')
class OnHierarchyChangeListener(JavaObject):
    def onChildViewAdded(self, parent, child):
        raise abstract('void android.view.ViewGroup$OnHierarchyChangeListener.onChildViewAdded(android.view.View, android.view.View)')

    def onChildViewRemoved(self, parent, child):
        raise abstract('void android.view.ViewGroup$OnHierarchyChangeListener.onChildViewRemoved(android.view.View, android.view.View)')


@java_class('android.view.ViewGroup$LayoutParams')
class LayoutParams(JavaObject):
    FILL_PARENT = -1
    MATCH_PARENT = -1
    WRAP_CONTENT = -2

    def __init__(self, *arguments):
        self.width = 0
        self.height = 0
        self.layoutAnimationParameters = None
        if len(arguments) == 2 and not _is_context(arguments[0]):
            self.width = int(arguments[0])
            self.height = int(arguments[1])
        elif len(arguments) == 1:
            self.width = arguments[0].width
            self.height = arguments[0].height
        elif len(arguments) == 2:
            self._set_attributes(arguments[0], arguments[1])

    def _set_attributes(self, context, attrs):
        if attrs is None:
            raise _exc('java.lang.RuntimeException', 'Binary XML file line #-1: You must supply a layout_width attribute.')
        width = _attribute(attrs, 'layout_width')
        height = _attribute(attrs, 'layout_height')
        if width is None:
            raise _exc('java.lang.UnsupportedOperationException', 'Binary XML file line #-1: You must supply a layout_width attribute.')
        if height is None:
            raise _exc('java.lang.UnsupportedOperationException', 'Binary XML file line #-1: You must supply a layout_height attribute.')
        self.width = _layout_dimension(context, width)
        self.height = _layout_dimension(context, height)

    def setBaseAttributes(self, typed_array, width_attribute, height_attribute):
        self.width = typed_array.getLayoutDimension(width_attribute, 'layout_width')
        self.height = typed_array.getLayoutDimension(height_attribute, 'layout_height')

    def resolveLayoutDirection(self, layout_direction):
        return None

    def debug(self, output):
        return output + 'ViewGroup.LayoutParams={ width=' + LayoutParams.sizeToString(self.width) + ', height=' + LayoutParams.sizeToString(self.height) + ' }'

    def onDebugDraw(self, view, canvas, paint):
        return None

    @staticmethod
    def sizeToString(size):
        if size == LayoutParams.WRAP_CONTENT:
            return 'wrap-content'
        if size == LayoutParams.MATCH_PARENT:
            return 'match-parent'
        return str(int(size))


def _is_context(value):
    context = jvm.find_class('android.content.Context')
    return context is not None and context._python_class is not None and isinstance(value, context._python_class)


def _attribute(attrs, name):
    value = attrs.getAttributeValue('http://schemas.android.com/apk/res/android', name)
    return None if value is None else str(value)


def _layout_dimension(context, value):
    if value in ('match_parent', 'fill_parent', '-1'):
        return LayoutParams.MATCH_PARENT
    if value in ('wrap_content', '-2'):
        return LayoutParams.WRAP_CONTENT
    from onegram.emulation.android_util import TypedValue
    metrics = context.getResources().getDisplayMetrics()
    for suffix, unit in (('dip', TypedValue.COMPLEX_UNIT_DIP), ('dp', TypedValue.COMPLEX_UNIT_DIP), ('sp', TypedValue.COMPLEX_UNIT_SP),
                         ('px', TypedValue.COMPLEX_UNIT_PX), ('pt', TypedValue.COMPLEX_UNIT_PT), ('in', TypedValue.COMPLEX_UNIT_IN),
                         ('mm', TypedValue.COMPLEX_UNIT_MM)):
        if value.endswith(suffix):
            pixels = TypedValue.applyDimension(unit, float(value[:-len(suffix)]), metrics)
            result = _trunc(pixels + 0.5 if pixels >= 0 else pixels - 0.5)
            if result != 0:
                return result
            return 0 if pixels == 0 else (1 if pixels > 0 else -1)
    return int(value)


@java_class('android.view.ViewGroup$MarginLayoutParams')
class MarginLayoutParams(LayoutParams):
    DEFAULT_MARGIN_RELATIVE = -2147483648
    LAYOUT_DIRECTION_MASK = 0x00000003
    LEFT_MARGIN_UNDEFINED_MASK = 0x00000004
    RIGHT_MARGIN_UNDEFINED_MASK = 0x00000008
    RTL_COMPATIBILITY_MODE_MASK = 0x00000010
    NEED_RESOLUTION_MASK = 0x00000020
    DEFAULT_MARGIN_RESOLVED = 0
    UNDEFINED_MARGIN = -2147483648

    def __init__(self, *arguments):
        self.leftMargin = 0
        self.topMargin = 0
        self.rightMargin = 0
        self.bottomMargin = 0
        self.startMargin = MarginLayoutParams.DEFAULT_MARGIN_RELATIVE
        self.endMargin = MarginLayoutParams.DEFAULT_MARGIN_RELATIVE
        self.mMarginFlags = 0
        if len(arguments) == 1 and isinstance(arguments[0], MarginLayoutParams):
            LayoutParams.__init__(self)
            self.copy_all_from(arguments[0])
            self.width = arguments[0].width
            self.height = arguments[0].height
            return
        if len(arguments) == 2 and _is_context(arguments[0]):
            LayoutParams.__init__(self, *arguments)
            self._read_margins(arguments[0], arguments[1])
            return
        LayoutParams.__init__(self, *arguments)
        self.mMarginFlags |= MarginLayoutParams.LEFT_MARGIN_UNDEFINED_MASK
        self.mMarginFlags |= MarginLayoutParams.RIGHT_MARGIN_UNDEFINED_MASK
        self.mMarginFlags &= ~MarginLayoutParams.NEED_RESOLUTION_MASK
        self.mMarginFlags &= ~MarginLayoutParams.RTL_COMPATIBILITY_MODE_MASK

    def _read_margins(self, context, attrs):
        def dimension(name, default):
            value = _attribute(attrs, name)
            return default if value is None else _layout_dimension(context, value)
        margin = dimension('layout_margin', -1)
        if margin >= 0:
            self.leftMargin = self.topMargin = self.rightMargin = self.bottomMargin = margin
        else:
            horizontal = dimension('layout_marginHorizontal', -1)
            vertical = dimension('layout_marginVertical', -1)
            if horizontal >= 0:
                self.leftMargin = self.rightMargin = horizontal
            else:
                self.leftMargin = dimension('layout_marginLeft', MarginLayoutParams.UNDEFINED_MARGIN)
                if self.leftMargin == MarginLayoutParams.UNDEFINED_MARGIN:
                    self.mMarginFlags |= MarginLayoutParams.LEFT_MARGIN_UNDEFINED_MASK
                    self.leftMargin = MarginLayoutParams.DEFAULT_MARGIN_RESOLVED
                self.rightMargin = dimension('layout_marginRight', MarginLayoutParams.UNDEFINED_MARGIN)
                if self.rightMargin == MarginLayoutParams.UNDEFINED_MARGIN:
                    self.mMarginFlags |= MarginLayoutParams.RIGHT_MARGIN_UNDEFINED_MASK
                    self.rightMargin = MarginLayoutParams.DEFAULT_MARGIN_RESOLVED
            self.startMargin = dimension('layout_marginStart', MarginLayoutParams.DEFAULT_MARGIN_RELATIVE)
            self.endMargin = dimension('layout_marginEnd', MarginLayoutParams.DEFAULT_MARGIN_RELATIVE)
            if vertical >= 0:
                self.topMargin = self.bottomMargin = vertical
            else:
                self.topMargin = dimension('layout_marginTop', MarginLayoutParams.DEFAULT_MARGIN_RESOLVED)
                self.bottomMargin = dimension('layout_marginBottom', MarginLayoutParams.DEFAULT_MARGIN_RESOLVED)
            if self.isMarginRelative():
                self.mMarginFlags |= MarginLayoutParams.NEED_RESOLUTION_MASK
        if context.getApplicationInfo().targetSdkVersion < 17:
            self.mMarginFlags |= MarginLayoutParams.RTL_COMPATIBILITY_MODE_MASK
        self.mMarginFlags |= View.LAYOUT_DIRECTION_LTR

    def copy_all_from(self, source):
        self.leftMargin = source.leftMargin
        self.topMargin = source.topMargin
        self.rightMargin = source.rightMargin
        self.bottomMargin = source.bottomMargin
        self.startMargin = source.startMargin
        self.endMargin = source.endMargin
        self.mMarginFlags = source.mMarginFlags

    def copyMarginsFrom(self, source):
        self.copy_all_from(source)

    def setMargins(self, left, top, right, bottom):
        self.leftMargin = int(left)
        self.topMargin = int(top)
        self.rightMargin = int(right)
        self.bottomMargin = int(bottom)
        self.mMarginFlags &= ~MarginLayoutParams.LEFT_MARGIN_UNDEFINED_MASK
        self.mMarginFlags &= ~MarginLayoutParams.RIGHT_MARGIN_UNDEFINED_MASK
        if self.isMarginRelative():
            self.mMarginFlags |= MarginLayoutParams.NEED_RESOLUTION_MASK
        else:
            self.mMarginFlags &= ~MarginLayoutParams.NEED_RESOLUTION_MASK

    def setMarginsRelative(self, start, top, end, bottom):
        self.startMargin = int(start)
        self.topMargin = int(top)
        self.endMargin = int(end)
        self.bottomMargin = int(bottom)
        self.mMarginFlags |= MarginLayoutParams.NEED_RESOLUTION_MASK

    def setMarginStart(self, start):
        self.startMargin = int(start)
        self.mMarginFlags |= MarginLayoutParams.NEED_RESOLUTION_MASK

    def getMarginStart(self):
        if self.startMargin != MarginLayoutParams.DEFAULT_MARGIN_RELATIVE:
            return self.startMargin
        if (self.mMarginFlags & MarginLayoutParams.NEED_RESOLUTION_MASK) == MarginLayoutParams.NEED_RESOLUTION_MASK:
            self._do_resolve_margins()
        if (self.mMarginFlags & MarginLayoutParams.LAYOUT_DIRECTION_MASK) == View.LAYOUT_DIRECTION_RTL:
            return self.rightMargin
        return self.leftMargin

    def setMarginEnd(self, end):
        self.endMargin = int(end)
        self.mMarginFlags |= MarginLayoutParams.NEED_RESOLUTION_MASK

    def getMarginEnd(self):
        if self.endMargin != MarginLayoutParams.DEFAULT_MARGIN_RELATIVE:
            return self.endMargin
        if (self.mMarginFlags & MarginLayoutParams.NEED_RESOLUTION_MASK) == MarginLayoutParams.NEED_RESOLUTION_MASK:
            self._do_resolve_margins()
        if (self.mMarginFlags & MarginLayoutParams.LAYOUT_DIRECTION_MASK) == View.LAYOUT_DIRECTION_RTL:
            return self.leftMargin
        return self.rightMargin

    def isMarginRelative(self):
        return self.startMargin != MarginLayoutParams.DEFAULT_MARGIN_RELATIVE or self.endMargin != MarginLayoutParams.DEFAULT_MARGIN_RELATIVE

    def setLayoutDirection(self, layout_direction):
        if layout_direction != View.LAYOUT_DIRECTION_LTR and layout_direction != View.LAYOUT_DIRECTION_RTL:
            return
        if layout_direction != (self.mMarginFlags & MarginLayoutParams.LAYOUT_DIRECTION_MASK):
            self.mMarginFlags &= ~MarginLayoutParams.LAYOUT_DIRECTION_MASK
            self.mMarginFlags |= layout_direction & MarginLayoutParams.LAYOUT_DIRECTION_MASK
            if self.isMarginRelative():
                self.mMarginFlags |= MarginLayoutParams.NEED_RESOLUTION_MASK
            else:
                self.mMarginFlags &= ~MarginLayoutParams.NEED_RESOLUTION_MASK

    def getLayoutDirection(self):
        return self.mMarginFlags & MarginLayoutParams.LAYOUT_DIRECTION_MASK

    def resolveLayoutDirection(self, layout_direction):
        self.setLayoutDirection(layout_direction)
        if not self.isMarginRelative() or (self.mMarginFlags & MarginLayoutParams.NEED_RESOLUTION_MASK) != MarginLayoutParams.NEED_RESOLUTION_MASK:
            return
        self._do_resolve_margins()

    def _do_resolve_margins(self):
        relative = MarginLayoutParams.DEFAULT_MARGIN_RELATIVE
        if (self.mMarginFlags & MarginLayoutParams.RTL_COMPATIBILITY_MODE_MASK) == MarginLayoutParams.RTL_COMPATIBILITY_MODE_MASK:
            if (self.mMarginFlags & MarginLayoutParams.LEFT_MARGIN_UNDEFINED_MASK) == MarginLayoutParams.LEFT_MARGIN_UNDEFINED_MASK and self.startMargin > relative:
                self.leftMargin = self.startMargin
            if (self.mMarginFlags & MarginLayoutParams.RIGHT_MARGIN_UNDEFINED_MASK) == MarginLayoutParams.RIGHT_MARGIN_UNDEFINED_MASK and self.endMargin > relative:
                self.rightMargin = self.endMargin
        elif (self.mMarginFlags & MarginLayoutParams.LAYOUT_DIRECTION_MASK) == View.LAYOUT_DIRECTION_RTL:
            self.leftMargin = self.endMargin if self.endMargin > relative else MarginLayoutParams.DEFAULT_MARGIN_RESOLVED
            self.rightMargin = self.startMargin if self.startMargin > relative else MarginLayoutParams.DEFAULT_MARGIN_RESOLVED
        else:
            self.leftMargin = self.startMargin if self.startMargin > relative else MarginLayoutParams.DEFAULT_MARGIN_RESOLVED
            self.rightMargin = self.endMargin if self.endMargin > relative else MarginLayoutParams.DEFAULT_MARGIN_RESOLVED
        self.mMarginFlags &= ~MarginLayoutParams.NEED_RESOLUTION_MASK

    def isLayoutRtl(self):
        return (self.mMarginFlags & MarginLayoutParams.LAYOUT_DIRECTION_MASK) == View.LAYOUT_DIRECTION_RTL


class _TouchTarget(object):
    __slots__ = ('child', 'pointerIdBits', 'next')
    ALL_POINTER_IDS = -1
    _lock = threading.Lock()
    _bin = []

    @staticmethod
    def obtain(child, pointer_id_bits):
        if child is None:
            raise _exc('java.lang.IllegalArgumentException', 'child must be non-null')
        with _TouchTarget._lock:
            target = _TouchTarget._bin.pop() if _TouchTarget._bin else _TouchTarget()
        target.child = child
        target.pointerIdBits = pointer_id_bits
        target.next = None
        return target

    def recycle(self):
        if self.child is None:
            raise _exc('java.lang.IllegalStateException', 'already recycled once')
        with _TouchTarget._lock:
            if len(_TouchTarget._bin) < 32:
                _TouchTarget._bin.append(self)
            self.next = None
            self.child = None


class _LayoutTransitionListener(JavaObject):
    def __init__(self, group):
        self._group = group

    def startTransition(self, transition, container, view, transition_type):
        from onegram.emulation.android_animation_transition import LayoutTransition
        if transition_type == LayoutTransition.DISAPPEARING:
            self._group.startViewTransition(view)

    def endTransition(self, transition, container, view, transition_type):
        from onegram.emulation.android_animation_transition import LayoutTransition
        group = self._group
        if group.mLayoutCalledWhileSuppressed and not transition.isChangingLayout():
            group.requestLayout()
            group.mLayoutCalledWhileSuppressed = False
        if transition_type == LayoutTransition.DISAPPEARING and group.mTransitioningViews is not None:
            group.endViewTransition(view)


class _AnimationListenerEnd(JavaObject):
    def __init__(self, group):
        self._group = group

    def run(self):
        self._group._notify_animation_listener()


class _AnimationListenerNotify(JavaObject):
    def __init__(self, group):
        self._group = group

    def run(self):
        group = self._group
        group.mAnimationListener.onAnimationEnd(group.mLayoutAnimationController.getAnimation())


@java_class('android.view.ViewGroup')
class ViewGroup(View, ViewParent, ViewManager):
    FLAG_CLIP_CHILDREN = 0x1
    FLAG_CLIP_TO_PADDING = 0x2
    FLAG_INVALIDATE_REQUIRED = 0x4
    FLAG_RUN_ANIMATION = 0x8
    FLAG_ANIMATION_DONE = 0x10
    FLAG_PADDING_NOT_NULL = 0x20
    FLAG_ANIMATION_CACHE = 0x40
    FLAG_OPTIMIZE_INVALIDATE = 0x80
    FLAG_CLEAR_TRANSFORMATION = 0x100
    FLAG_NOTIFY_ANIMATION_LISTENER = 0x200
    FLAG_USE_CHILD_DRAWING_ORDER = 0x400
    FLAG_SUPPORT_STATIC_TRANSFORMATIONS = 0x800
    FLAG_ADD_STATES_FROM_CHILDREN = 0x2000
    FLAG_ALWAYS_DRAWN_WITH_CACHE = 0x4000
    FLAG_CHILDREN_DRAWN_WITH_CACHE = 0x8000
    FLAG_NOTIFY_CHILDREN_ON_DRAWABLE_STATE_CHANGE = 0x10000
    FLAG_MASK_FOCUSABILITY = 0x60000
    FOCUS_BEFORE_DESCENDANTS = 0x20000
    FOCUS_AFTER_DESCENDANTS = 0x40000
    FOCUS_BLOCK_DESCENDANTS = 0x60000
    FLAG_DISALLOW_INTERCEPT = 0x80000
    FLAG_SPLIT_MOTION_EVENTS = 0x200000
    FLAG_PREVENT_DISPATCH_ATTACHED_TO_WINDOW = 0x400000
    FLAG_LAYOUT_MODE_WAS_EXPLICITLY_SET = 0x800000
    FLAG_IS_TRANSITION_GROUP = 0x1000000
    FLAG_IS_TRANSITION_GROUP_SET = 0x2000000
    FLAG_TOUCHSCREEN_BLOCKS_FOCUS = 0x4000000
    FLAG_SHOW_CONTEXT_MENU_WITH_COORDS = 0x20000000
    PERSISTENT_NO_CACHE = 0x0
    PERSISTENT_ANIMATION_CACHE = 0x1
    PERSISTENT_SCROLLING_CACHE = 0x2
    PERSISTENT_ALL_CACHES = 0x3
    LAYOUT_MODE_UNDEFINED = -1
    LAYOUT_MODE_CLIP_BOUNDS = 0
    LAYOUT_MODE_OPTICAL_BOUNDS = 1
    LAYOUT_MODE_DEFAULT = 0
    CLIP_TO_PADDING_MASK = 0x2 | 0x20
    LayoutParams = LayoutParams
    MarginLayoutParams = MarginLayoutParams
    OnHierarchyChangeListener = OnHierarchyChangeListener

    def __init__(self, context, *arguments):
        View.__init__(self, context, *arguments)
        self.mGroupFlags = 0
        self.mLayoutMode = ViewGroup.LAYOUT_MODE_UNDEFINED
        self.mChildren = []
        self.mDisappearingChildren = None
        self.mOnHierarchyChangeListener = None
        self.mFocused = None
        self.mDefaultFocus = None
        self.mFocusedInCluster = None
        self.mChildTransformation = None
        self.mInvalidateRegion = None
        self.mInvalidationTransformation = None
        self.mTempPosition = None
        self.mTempPoint = None
        self.mTempRect = None
        self.mLayoutAnimationController = None
        self.mAnimationListener = None
        self.mFirstTouchTarget = None
        self.mLastTouchDownTime = 0
        self.mLastTouchDownIndex = -1
        self.mLastTouchDownX = 0.0
        self.mLastTouchDownY = 0.0
        self.mFirstHoverTarget = None
        self.mHoveredSelf = False
        self.mSuppressLayout = False
        self.mLayoutCalledWhileSuppressed = False
        self.mCachePaint = None
        self.mTransition = None
        self.mTransitioningViews = None
        self.mVisibilityChangingChildren = None
        self.mChildCountWithTransientState = 0
        self.mNestedScrollAxes = 0
        self.mTransientIndices = None
        self.mTransientViews = None
        self.mChildUnhandledKeyListeners = 0
        self.mPersistentDrawingCache = ViewGroup.PERSISTENT_SCROLLING_CACHE
        self.mLayoutTransitionListener = _LayoutTransitionListener(self)
        self.setFlags(View.WILL_NOT_DRAW, View.DRAW_MASK)
        self.mGroupFlags |= ViewGroup.FLAG_CLIP_CHILDREN | ViewGroup.FLAG_CLIP_TO_PADDING | ViewGroup.FLAG_ANIMATION_DONE \
            | ViewGroup.FLAG_ANIMATION_CACHE | ViewGroup.FLAG_ALWAYS_DRAWN_WITH_CACHE
        from onegram.emulation.android_view_view import _target_sdk
        if _target_sdk(context) >= 11:
            self.mGroupFlags |= ViewGroup.FLAG_SPLIT_MOTION_EVENTS
        self.setDescendantFocusability(ViewGroup.FOCUS_BEFORE_DESCENDANTS)

    def getDescendantFocusability(self):
        return self.mGroupFlags & ViewGroup.FLAG_MASK_FOCUSABILITY

    def setDescendantFocusability(self, focusability):
        if focusability not in (ViewGroup.FOCUS_BEFORE_DESCENDANTS, ViewGroup.FOCUS_AFTER_DESCENDANTS, ViewGroup.FOCUS_BLOCK_DESCENDANTS):
            raise _exc('java.lang.IllegalArgumentException', 'must be one of FOCUS_BEFORE_DESCENDANTS, FOCUS_AFTER_DESCENDANTS, FOCUS_BLOCK_DESCENDANTS')
        self.mGroupFlags &= ~ViewGroup.FLAG_MASK_FOCUSABILITY
        self.mGroupFlags |= focusability & ViewGroup.FLAG_MASK_FOCUSABILITY

    def _handle_focus_gain_internal(self, direction, previously_focused_rect):
        if self.mFocused is not None:
            self.mFocused._un_focus(self)
            self.mFocused = None
            self.mFocusedInCluster = None
        View._handle_focus_gain_internal(self, direction, previously_focused_rect)

    def requestChildFocus(self, child, focused):
        if self.getDescendantFocusability() == ViewGroup.FOCUS_BLOCK_DESCENDANTS:
            return
        View._un_focus(self, focused)
        if self.mFocused is not child:
            if self.mFocused is not None:
                self.mFocused._un_focus(focused)
            self.mFocused = child
        if self.mParent is not None:
            self.mParent.requestChildFocus(self, focused)

    def _set_default_focus(self, child):
        if self.mDefaultFocus is not None and self.mDefaultFocus.isFocusedByDefault():
            return
        self.mDefaultFocus = child
        if isinstance(self.mParent, ViewGroup):
            self.mParent._set_default_focus(self)

    def _clear_default_focus(self, child):
        if self.mDefaultFocus is not child and self.mDefaultFocus is not None and self.mDefaultFocus.isFocusedByDefault():
            return
        self.mDefaultFocus = None
        for sibling in self.mChildren:
            if sibling.isFocusedByDefault():
                self.mDefaultFocus = sibling
                return
            if self.mDefaultFocus is None and sibling._has_default_focus():
                self.mDefaultFocus = sibling
        if isinstance(self.mParent, ViewGroup):
            self.mParent._clear_default_focus(self)

    def _has_default_focus(self):
        return self.mDefaultFocus is not None or View._has_default_focus(self)

    def _clear_focused_in_cluster(self, *child):
        if child and self.mFocusedInCluster is not child[0]:
            return
        top = self._find_keyboard_navigation_cluster()
        parent = self
        while isinstance(parent, ViewGroup):
            parent.mFocusedInCluster = None
            if parent is top:
                break
            parent = parent.getParent()

    def focusableViewAvailable(self, view):
        if self.mParent is not None and self.getDescendantFocusability() != ViewGroup.FOCUS_BLOCK_DESCENDANTS \
                and (self.mViewFlags & View.VISIBILITY_MASK) == View.VISIBLE \
                and (self.isFocusableInTouchMode() or not self._should_block_focus_for_touchscreen()) \
                and not (self.isFocused() and self.getDescendantFocusability() != ViewGroup.FOCUS_AFTER_DESCENDANTS):
            self.mParent.focusableViewAvailable(view)

    def showContextMenuForChild(self, original_view, *coordinates):
        if coordinates:
            try:
                self.mGroupFlags |= ViewGroup.FLAG_SHOW_CONTEXT_MENU_WITH_COORDS
                if self.showContextMenuForChild(original_view):
                    return True
            finally:
                self.mGroupFlags &= ~ViewGroup.FLAG_SHOW_CONTEXT_MENU_WITH_COORDS
            return self.mParent is not None and bool(self.mParent.showContextMenuForChild(original_view, coordinates[0], coordinates[1]))
        if self.isShowingContextMenuWithCoords():
            return False
        return self.mParent is not None and bool(self.mParent.showContextMenuForChild(original_view))

    def isShowingContextMenuWithCoords(self):
        return (self.mGroupFlags & ViewGroup.FLAG_SHOW_CONTEXT_MENU_WITH_COORDS) != 0

    def startActionModeForChild(self, original_view, callback, *mode_type):
        if self.mParent is None:
            return None
        return self.mParent.startActionModeForChild(original_view, callback, *mode_type)

    def createContextMenu(self, menu):
        View.createContextMenu(self, menu)

    def focusSearch(self, *arguments):
        if len(arguments) == 1:
            return View.focusSearch(self, arguments[0])
        focused, direction = arguments
        if self.isRootNamespace():
            return FocusFinder.getInstance().findNextFocus(self, focused, direction)
        if self.mParent is not None:
            return self.mParent.focusSearch(focused, direction)
        return None

    def requestChildRectangleOnScreen(self, child, rectangle, immediate):
        return False

    def requestSendAccessibilityEvent(self, child, event):
        return False

    def childHasTransientStateChanged(self, child, child_has_transient_state):
        old = self.hasTransientState()
        if child_has_transient_state:
            self.mChildCountWithTransientState += 1
        else:
            self.mChildCountWithTransientState -= 1
        new = self.hasTransientState()
        if self.mParent is not None and old != new:
            self.mParent.childHasTransientStateChanged(self, new)

    def hasTransientState(self):
        return self.mChildCountWithTransientState > 0 or View.hasTransientState(self)

    def dispatchUnhandledMove(self, focused, direction):
        return self.mFocused is not None and bool(self.mFocused.dispatchUnhandledMove(focused, direction))

    def clearChildFocus(self, child):
        self.mFocused = None
        if self.mParent is not None:
            self.mParent.clearChildFocus(self)

    def clearFocus(self):
        if self.mFocused is None:
            View.clearFocus(self)
        else:
            focused = self.mFocused
            self.mFocused = None
            focused.clearFocus()

    def _un_focus(self, focused):
        if self.mFocused is None:
            View._un_focus(self, focused)
        else:
            self.mFocused._un_focus(focused)
            self.mFocused = None

    def getFocusedChild(self):
        return self.mFocused

    def _get_deepest_focused_child(self):
        view = self
        while view is not None:
            if view.isFocused():
                return view
            view = view.getFocusedChild() if isinstance(view, ViewGroup) else None
        return None

    def hasFocus(self):
        return (self.mPrivateFlags & View.PFLAG_FOCUSED) != 0 or self.mFocused is not None

    def findFocus(self):
        if self.isFocused():
            return self
        if self.mFocused is not None:
            return self.mFocused.findFocus()
        return None

    def _has_focusable(self, allow_auto_focus, dispatch_explicit):
        if (self.mViewFlags & View.VISIBILITY_MASK) != View.VISIBLE:
            return False
        if (allow_auto_focus or self.getFocusable() != View.FOCUSABLE_AUTO) and self.isFocusable():
            return True
        if self.getDescendantFocusability() != ViewGroup.FOCUS_BLOCK_DESCENDANTS:
            return self._has_focusable_child(dispatch_explicit)
        return False

    def _has_focusable_child(self, dispatch_explicit):
        for child in self.mChildren:
            if (dispatch_explicit and child.hasExplicitFocusable()) or (not dispatch_explicit and child.hasFocusable()):
                return True
        return False

    def addFocusables(self, views, direction, *focusable_mode):
        if not focusable_mode:
            View.addFocusables(self, views, direction)
            return
        mode = focusable_mode[0]
        count_before = views.size()
        focusability = self.getDescendantFocusability()
        block = self._should_block_focus_for_touchscreen()
        focus_self = self.isFocusableInTouchMode() or not block
        if focusability == ViewGroup.FOCUS_BLOCK_DESCENDANTS:
            if focus_self:
                View.addFocusables(self, views, direction, mode)
            return
        if block:
            mode |= View.FOCUSABLES_TOUCH_MODE
        if focusability == ViewGroup.FOCUS_BEFORE_DESCENDANTS and focus_self:
            View.addFocusables(self, views, direction, mode)
        children = [child for child in self.mChildren if (child.mViewFlags & View.VISIBILITY_MASK) == View.VISIBLE]
        FocusFinder.sort(children, 0, len(children), self, self.isLayoutRtl())
        for child in children:
            child.addFocusables(views, direction, mode)
        if focusability == ViewGroup.FOCUS_AFTER_DESCENDANTS and focus_self and count_before == views.size():
            View.addFocusables(self, views, direction, mode)

    def setTouchscreenBlocksFocus(self, blocks):
        if blocks:
            self.mGroupFlags |= ViewGroup.FLAG_TOUCHSCREEN_BLOCKS_FOCUS
            if self.hasFocus() and not self.isKeyboardNavigationCluster():
                focused = self._get_deepest_focused_child()
                if not focused.isFocusableInTouchMode():
                    new_focus = self.focusSearch(View.FOCUS_FORWARD)
                    if new_focus is not None:
                        new_focus.requestFocus()
        else:
            self.mGroupFlags &= ~ViewGroup.FLAG_TOUCHSCREEN_BLOCKS_FOCUS

    def getTouchscreenBlocksFocus(self):
        return (self.mGroupFlags & ViewGroup.FLAG_TOUCHSCREEN_BLOCKS_FOCUS) != 0

    def _should_block_focus_for_touchscreen(self):
        return self.getTouchscreenBlocksFocus() and not (self.isKeyboardNavigationCluster() and (self.hasFocus() or self._find_keyboard_navigation_cluster() is not self))

    def dispatchWindowFocusChanged(self, has_focus):
        View.dispatchWindowFocusChanged(self, has_focus)
        for child in list(self.mChildren):
            child.dispatchWindowFocusChanged(has_focus)

    def addTouchables(self, views):
        View.addTouchables(self, views)
        for child in self.mChildren:
            if (child.mViewFlags & View.VISIBILITY_MASK) == View.VISIBLE:
                child.addTouchables(views)

    def makeOptionalFitsSystemWindows(self):
        View.makeOptionalFitsSystemWindows(self)
        for child in self.mChildren:
            child.makeOptionalFitsSystemWindows()

    def makeFrameworkOptionalFitsSystemWindows(self):
        View.makeFrameworkOptionalFitsSystemWindows(self)
        for child in self.mChildren:
            child.makeFrameworkOptionalFitsSystemWindows()

    def dispatchDisplayHint(self, hint):
        View.dispatchDisplayHint(self, hint)
        for child in list(self.mChildren):
            child.dispatchDisplayHint(hint)

    def onChildVisibilityChanged(self, child, old_visibility, new_visibility):
        if self.mTransition is not None:
            if new_visibility == View.VISIBLE:
                self.mTransition.showChild(self, child, old_visibility)
            else:
                self.mTransition.hideChild(self, child, new_visibility)
                if self.mTransitioningViews is not None and child in self.mTransitioningViews:
                    if self.mVisibilityChangingChildren is None:
                        self.mVisibilityChangingChildren = []
                    self.mVisibilityChangingChildren.append(child)
                    self._add_disappearing_view(child)

    def dispatchVisibilityChanged(self, changed_view, visibility):
        View.dispatchVisibilityChanged(self, changed_view, visibility)
        for child in list(self.mChildren):
            child.dispatchVisibilityChanged(changed_view, visibility)

    def dispatchWindowVisibilityChanged(self, visibility):
        View.dispatchWindowVisibilityChanged(self, visibility)
        for child in list(self.mChildren):
            child.dispatchWindowVisibilityChanged(visibility)

    def _dispatch_visibility_aggregated(self, is_visible):
        is_visible = View._dispatch_visibility_aggregated(self, is_visible)
        for child in list(self.mChildren):
            if child.getVisibility() == View.VISIBLE:
                child._dispatch_visibility_aggregated(is_visible)
        return is_visible

    def dispatchConfigurationChanged(self, configuration):
        View.dispatchConfigurationChanged(self, configuration)
        for child in list(self.mChildren):
            child.dispatchConfigurationChanged(configuration)

    def recomputeViewAttributes(self, child):
        if self.mAttachInfo is not None and not self.mAttachInfo.mRecomputeGlobalAttributes:
            if self.mParent is not None:
                self.mParent.recomputeViewAttributes(self)

    def _dispatch_collect_view_attributes(self, attach_info, visibility):
        if (visibility & View.VISIBILITY_MASK) == View.VISIBLE:
            View._dispatch_collect_view_attributes(self, attach_info, visibility)
            for child in self.mChildren:
                child._dispatch_collect_view_attributes(attach_info, visibility | (child.mViewFlags & View.VISIBILITY_MASK))

    def bringChildToFront(self, child):
        index = self.indexOfChild(child)
        if index >= 0:
            self._remove_from_array(index)
            self._add_in_array(child, len(self.mChildren))
            child.mParent = self
            self.requestLayout()
            self.invalidate()

    def dispatchWindowSystemUiVisiblityChanged(self, visible):
        View.dispatchWindowSystemUiVisiblityChanged(self, visible)
        for child in list(self.mChildren):
            child.dispatchWindowSystemUiVisiblityChanged(visible)

    def dispatchSystemUiVisibilityChanged(self, visible):
        View.dispatchSystemUiVisibilityChanged(self, visible)
        for child in list(self.mChildren):
            child.dispatchSystemUiVisibilityChanged(visible)

    def dispatchKeyEventPreIme(self, event):
        if (self.mPrivateFlags & (View.PFLAG_FOCUSED | View.PFLAG_HAS_BOUNDS)) == (View.PFLAG_FOCUSED | View.PFLAG_HAS_BOUNDS):
            return View.dispatchKeyEventPreIme(self, event)
        if self.mFocused is not None and (self.mFocused.mPrivateFlags & View.PFLAG_HAS_BOUNDS) == View.PFLAG_HAS_BOUNDS:
            return self.mFocused.dispatchKeyEventPreIme(event)
        return False

    def dispatchKeyEvent(self, event):
        if (self.mPrivateFlags & (View.PFLAG_FOCUSED | View.PFLAG_HAS_BOUNDS)) == (View.PFLAG_FOCUSED | View.PFLAG_HAS_BOUNDS):
            if View.dispatchKeyEvent(self, event):
                return True
        elif self.mFocused is not None and (self.mFocused.mPrivateFlags & View.PFLAG_HAS_BOUNDS) == View.PFLAG_HAS_BOUNDS:
            if self.mFocused.dispatchKeyEvent(event):
                return True
        return False

    def dispatchKeyShortcutEvent(self, event):
        if (self.mPrivateFlags & (View.PFLAG_FOCUSED | View.PFLAG_HAS_BOUNDS)) == (View.PFLAG_FOCUSED | View.PFLAG_HAS_BOUNDS):
            return View.dispatchKeyShortcutEvent(self, event)
        if self.mFocused is not None and (self.mFocused.mPrivateFlags & View.PFLAG_HAS_BOUNDS) == View.PFLAG_HAS_BOUNDS:
            return self.mFocused.dispatchKeyShortcutEvent(event)
        return False

    def hasUnhandledKeyListener(self):
        return self.mChildUnhandledKeyListeners > 0 or View.hasUnhandledKeyListener(self)

    def dispatchUnhandledKeyEvent(self, event):
        if not self.hasUnhandledKeyListener():
            return None
        ordered = self._build_ordered_child_list()
        for child in reversed(ordered if ordered is not None else list(self.mChildren)):
            consumer = child.dispatchUnhandledKeyEvent(event)
            if consumer is not None:
                return consumer
        if self.onUnhandledKeyEvent(event):
            return self
        return None

    def _get_and_verify_preordered_index(self, count, index, custom_order):
        if custom_order:
            child_index = self.getChildDrawingOrder(count, index)
            if child_index >= count:
                raise _exc('java.lang.IndexOutOfBoundsException', 'getChildDrawingOrder() returned invalid index %d (child count is %d)' % (child_index, count))
            return child_index
        return index

    @staticmethod
    def _get_and_verify_preordered_view(preordered, children, index):
        if preordered is not None:
            child = preordered[index]
            if child is None:
                raise _exc('java.lang.RuntimeException', 'Invalid preorderedList contained null child at index %d' % index)
            return child
        return children[index]

    def dispatchTouchEvent(self, event):
        if event.isTargetAccessibilityFocus():
            event.setTargetAccessibilityFocus(False)
        handled = False
        if self.onFilterTouchEventForSecurity(event):
            action = event.getAction()
            action_masked = action & MotionEvent.ACTION_MASK
            if action_masked == MotionEvent.ACTION_DOWN:
                self._cancel_and_clear_touch_targets(event)
                self._reset_touch_state()
            if action_masked == MotionEvent.ACTION_DOWN or self.mFirstTouchTarget is not None:
                disallow = (self.mGroupFlags & ViewGroup.FLAG_DISALLOW_INTERCEPT) != 0
                if not disallow:
                    intercepted = bool(self.onInterceptTouchEvent(event))
                    event.setAction(action)
                else:
                    intercepted = False
            else:
                intercepted = True
            canceled = ViewGroup._reset_cancel_next_up_flag(self) or action_masked == MotionEvent.ACTION_CANCEL
            mouse = event.getSource() == InputDevice.SOURCE_MOUSE
            split = (self.mGroupFlags & ViewGroup.FLAG_SPLIT_MOTION_EVENTS) != 0 and not mouse
            new_target = None
            already_dispatched = False
            if not canceled and not intercepted:
                if action_masked == MotionEvent.ACTION_DOWN or (split and action_masked == MotionEvent.ACTION_POINTER_DOWN) or action_masked == MotionEvent.ACTION_HOVER_MOVE:
                    action_index = event.getActionIndex()
                    id_bits = (1 << event.getPointerId(action_index)) if split else _TouchTarget.ALL_POINTER_IDS
                    self._remove_pointers_from_touch_targets(id_bits)
                    count = len(self.mChildren)
                    if count != 0:
                        x = event.getXDispatchLocation(action_index)
                        y = event.getYDispatchLocation(action_index)
                        preordered = self.buildTouchDispatchChildList()
                        custom_order = preordered is None and self.isChildrenDrawingOrderEnabled()
                        children = list(self.mChildren)
                        for i in range(count - 1, -1, -1):
                            child_index = self._get_and_verify_preordered_index(count, i, custom_order)
                            child = ViewGroup._get_and_verify_preordered_view(preordered, children, child_index)
                            if not child.canReceivePointerEvents() or not self.isTransformedTouchPointInView(x, y, child, None):
                                continue
                            new_target = self._get_touch_target(child)
                            if new_target is not None:
                                new_target.pointerIdBits |= id_bits
                                break
                            ViewGroup._reset_cancel_next_up_flag(child)
                            if self._dispatch_transformed_touch_event(event, False, child, id_bits):
                                self.mLastTouchDownTime = event.getDownTime()
                                if preordered is not None:
                                    self.mLastTouchDownIndex = next((j for j, item in enumerate(self.mChildren) if item is children[child_index]), -1)
                                else:
                                    self.mLastTouchDownIndex = child_index
                                self.mLastTouchDownX = x
                                self.mLastTouchDownY = y
                                new_target = self._add_touch_target(child, id_bits)
                                already_dispatched = True
                                break
                    if new_target is None and self.mFirstTouchTarget is not None:
                        new_target = self.mFirstTouchTarget
                        while new_target.next is not None:
                            new_target = new_target.next
                        new_target.pointerIdBits |= id_bits
            if self.mFirstTouchTarget is None:
                handled = self._dispatch_transformed_touch_event(event, canceled, None, _TouchTarget.ALL_POINTER_IDS)
            else:
                predecessor = None
                target = self.mFirstTouchTarget
                while target is not None:
                    following = target.next
                    if already_dispatched and target is new_target:
                        handled = True
                    else:
                        cancel_child = ViewGroup._reset_cancel_next_up_flag(target.child) or intercepted
                        if self._dispatch_transformed_touch_event(event, cancel_child, target.child, target.pointerIdBits):
                            handled = True
                        if cancel_child:
                            if predecessor is None:
                                self.mFirstTouchTarget = following
                            else:
                                predecessor.next = following
                            target.recycle()
                            target = following
                            continue
                    predecessor = target
                    target = following
            if canceled or action_masked == MotionEvent.ACTION_UP or action_masked == MotionEvent.ACTION_HOVER_MOVE:
                self._reset_touch_state()
            elif split and action_masked == MotionEvent.ACTION_POINTER_UP:
                self._remove_pointers_from_touch_targets(1 << event.getPointerId(event.getActionIndex()))
        return bool(handled)

    def buildTouchDispatchChildList(self):
        return self._build_ordered_child_list()

    def _reset_touch_state(self):
        self._clear_touch_targets()
        ViewGroup._reset_cancel_next_up_flag(self)
        self.mGroupFlags &= ~ViewGroup.FLAG_DISALLOW_INTERCEPT
        self.mNestedScrollAxes = View.SCROLL_AXIS_NONE

    @staticmethod
    def _reset_cancel_next_up_flag(view):
        if (view.mPrivateFlags & View.PFLAG_CANCEL_NEXT_UP_EVENT) != 0:
            view.mPrivateFlags &= ~View.PFLAG_CANCEL_NEXT_UP_EVENT
            return True
        return False

    def _clear_touch_targets(self):
        target = self.mFirstTouchTarget
        if target is not None:
            while target is not None:
                following = target.next
                target.recycle()
                target = following
            self.mFirstTouchTarget = None

    def _cancel_and_clear_touch_targets(self, event):
        if self.mFirstTouchTarget is not None:
            synthetic = False
            if event is None:
                now = SystemClock.uptimeMillis()
                event = MotionEvent.obtain(now, now, MotionEvent.ACTION_CANCEL, 0.0, 0.0, 0)
                event.setSource(InputDevice.SOURCE_TOUCHSCREEN)
                synthetic = True
            target = self.mFirstTouchTarget
            while target is not None:
                ViewGroup._reset_cancel_next_up_flag(target.child)
                self._dispatch_transformed_touch_event(event, True, target.child, target.pointerIdBits)
                target = target.next
            self._clear_touch_targets()
            if synthetic:
                event.recycle()

    def _get_touch_target(self, child):
        target = self.mFirstTouchTarget
        while target is not None:
            if target.child is child:
                return target
            target = target.next
        return None

    def _add_touch_target(self, child, pointer_id_bits):
        target = _TouchTarget.obtain(child, pointer_id_bits)
        target.next = self.mFirstTouchTarget
        self.mFirstTouchTarget = target
        return target

    def _remove_pointers_from_touch_targets(self, pointer_id_bits):
        predecessor = None
        target = self.mFirstTouchTarget
        while target is not None:
            following = target.next
            if (target.pointerIdBits & pointer_id_bits) != 0:
                target.pointerIdBits &= ~pointer_id_bits
                if target.pointerIdBits == 0:
                    if predecessor is None:
                        self.mFirstTouchTarget = following
                    else:
                        predecessor.next = following
                    target.recycle()
                    target = following
                    continue
            predecessor = target
            target = following

    def _cancel_touch_target(self, view):
        predecessor = None
        target = self.mFirstTouchTarget
        while target is not None:
            following = target.next
            if target.child is view:
                if predecessor is None:
                    self.mFirstTouchTarget = following
                else:
                    predecessor.next = following
                target.recycle()
                now = SystemClock.uptimeMillis()
                event = MotionEvent.obtain(now, now, MotionEvent.ACTION_CANCEL, 0.0, 0.0, 0)
                event.setSource(InputDevice.SOURCE_TOUCHSCREEN)
                view.dispatchTouchEvent(event)
                event.recycle()
                return
            predecessor = target
            target = following

    def _get_temp_location_f(self):
        if self.mTempPosition is None:
            self.mTempPosition = [0.0, 0.0]
        return self.mTempPosition

    def isTransformedTouchPointInView(self, x, y, child, out_local_point):
        point = self._get_temp_location_f()
        point[0] = x
        point[1] = y
        self.transformPointToViewLocal(point, child)
        inside = child.pointInView(point[0], point[1])
        if inside and out_local_point is not None:
            out_local_point.set(point[0], point[1])
        return inside

    def transformPointToViewLocal(self, point, child):
        point[0] = float(point[0]) + self.mScrollX - child.mLeft
        point[1] = float(point[1]) + self.mScrollY - child.mTop
        if not child.hasIdentityMatrix():
            child.getInverseMatrix().mapPoints(point)

    def _dispatch_transformed_touch_event(self, event, cancel, child, desired_pointer_id_bits):
        old_action = event.getAction()
        if cancel or old_action == MotionEvent.ACTION_CANCEL:
            event.setAction(MotionEvent.ACTION_CANCEL)
            if child is None:
                handled = View.dispatchTouchEvent(self, event)
            else:
                handled = child.dispatchTouchEvent(event)
            event.setAction(old_action)
            return bool(handled)
        old_bits = event.getPointerIdBits()
        new_bits = old_bits & desired_pointer_id_bits
        if new_bits == 0:
            return False
        if new_bits == old_bits:
            if child is None or child.hasIdentityMatrix():
                if child is None:
                    handled = View.dispatchTouchEvent(self, event)
                else:
                    offset_x = float(self.mScrollX - child.mLeft)
                    offset_y = float(self.mScrollY - child.mTop)
                    event.offsetLocation(offset_x, offset_y)
                    handled = child.dispatchTouchEvent(event)
                    event.offsetLocation(-offset_x, -offset_y)
                return bool(handled)
            transformed = MotionEvent.obtain(event)
        else:
            transformed = event.split(new_bits)
        if child is None:
            handled = View.dispatchTouchEvent(self, transformed)
        else:
            transformed.offsetLocation(float(self.mScrollX - child.mLeft), float(self.mScrollY - child.mTop))
            if not child.hasIdentityMatrix():
                transformed.transform(child.getInverseMatrix())
            handled = child.dispatchTouchEvent(transformed)
        transformed.recycle()
        return bool(handled)

    def setMotionEventSplittingEnabled(self, split):
        if split:
            self.mGroupFlags |= ViewGroup.FLAG_SPLIT_MOTION_EVENTS
        else:
            self.mGroupFlags &= ~ViewGroup.FLAG_SPLIT_MOTION_EVENTS

    def isMotionEventSplittingEnabled(self):
        return (self.mGroupFlags & ViewGroup.FLAG_SPLIT_MOTION_EVENTS) == ViewGroup.FLAG_SPLIT_MOTION_EVENTS

    def isTransitionGroup(self):
        if (self.mGroupFlags & ViewGroup.FLAG_IS_TRANSITION_GROUP_SET) != 0:
            return (self.mGroupFlags & ViewGroup.FLAG_IS_TRANSITION_GROUP) != 0
        from onegram.emulation.android_view_view import ViewOutlineProvider
        provider = self.getOutlineProvider()
        return self.getBackground() is not None or self.getTransitionName() is not None or (provider is not None and provider is not ViewOutlineProvider.BACKGROUND)

    def setTransitionGroup(self, is_transition_group):
        self.mGroupFlags |= ViewGroup.FLAG_IS_TRANSITION_GROUP_SET
        if is_transition_group:
            self.mGroupFlags |= ViewGroup.FLAG_IS_TRANSITION_GROUP
        else:
            self.mGroupFlags &= ~ViewGroup.FLAG_IS_TRANSITION_GROUP

    def requestDisallowInterceptTouchEvent(self, disallow):
        disallow = bool(disallow)
        if disallow == ((self.mGroupFlags & ViewGroup.FLAG_DISALLOW_INTERCEPT) != 0):
            return
        if disallow:
            self.mGroupFlags |= ViewGroup.FLAG_DISALLOW_INTERCEPT
        else:
            self.mGroupFlags &= ~ViewGroup.FLAG_DISALLOW_INTERCEPT
        if self.mParent is not None:
            self.mParent.requestDisallowInterceptTouchEvent(disallow)

    def onInterceptTouchEvent(self, event):
        return False

    def requestFocus(self, direction=None, previously_focused_rect=None):
        if direction is None:
            direction = View.FOCUS_DOWN
        focusability = self.getDescendantFocusability()
        if focusability == ViewGroup.FOCUS_BLOCK_DESCENDANTS:
            result = View.requestFocus(self, direction, previously_focused_rect)
        elif focusability == ViewGroup.FOCUS_BEFORE_DESCENDANTS:
            took = View.requestFocus(self, direction, previously_focused_rect)
            result = took or self.onRequestFocusInDescendants(direction, previously_focused_rect)
        elif focusability == ViewGroup.FOCUS_AFTER_DESCENDANTS:
            took = self.onRequestFocusInDescendants(direction, previously_focused_rect)
            result = took or View.requestFocus(self, direction, previously_focused_rect)
        else:
            raise _exc('java.lang.IllegalStateException', 'descendant focusability must be one of FOCUS_BEFORE_DESCENDANTS, FOCUS_AFTER_DESCENDANTS, '
                       'FOCUS_BLOCK_DESCENDANTS but is %d' % focusability)
        if result and not self._is_layout_valid() and (self.mPrivateFlags & View.PFLAG_WANTS_FOCUS) == 0:
            self.mPrivateFlags |= View.PFLAG_WANTS_FOCUS
        return bool(result)

    def onRequestFocusInDescendants(self, direction, previously_focused_rect):
        children = list(self.mChildren)
        if (direction & View.FOCUS_FORWARD) == 0:
            children.reverse()
        for child in children:
            if (child.mViewFlags & View.VISIBILITY_MASK) == View.VISIBLE and child.requestFocus(direction, previously_focused_rect):
                return True
        return False

    def restoreDefaultFocus(self):
        if self.mDefaultFocus is not None and self.getDescendantFocusability() != ViewGroup.FOCUS_BLOCK_DESCENDANTS \
                and (self.mDefaultFocus.mViewFlags & View.VISIBILITY_MASK) == View.VISIBLE and self.mDefaultFocus.restoreDefaultFocus():
            return True
        return View.restoreDefaultFocus(self)

    def dispatchStartTemporaryDetach(self):
        View.dispatchStartTemporaryDetach(self)
        for child in list(self.mChildren):
            child.dispatchStartTemporaryDetach()

    def dispatchFinishTemporaryDetach(self):
        View.dispatchFinishTemporaryDetach(self)
        for child in list(self.mChildren):
            child.dispatchFinishTemporaryDetach()

    def _dispatch_attached_to_window(self, info, visibility):
        self.mGroupFlags |= ViewGroup.FLAG_PREVENT_DISPATCH_ATTACHED_TO_WINDOW
        View._dispatch_attached_to_window(self, info, visibility)
        self.mGroupFlags &= ~ViewGroup.FLAG_PREVENT_DISPATCH_ATTACHED_TO_WINDOW
        for child in list(self.mChildren):
            child._dispatch_attached_to_window(info, self.combineVisibility(visibility, child.getVisibility()))
        for view in list(self.mTransientViews or ()):
            view._dispatch_attached_to_window(info, self.combineVisibility(visibility, view.getVisibility()))

    def combineVisibility(self, first, second):
        return max(first, second)

    def _dispatch_detached_from_window(self):
        self._cancel_and_clear_touch_targets(None)
        self.mLayoutCalledWhileSuppressed = False
        for child in list(self.mChildren):
            child._dispatch_detached_from_window()
        self.clearDisappearingChildren()
        for view in list(self.mTransientViews or ()):
            view._dispatch_detached_from_window()
        View._dispatch_detached_from_window(self)

    def internalSetPadding(self, left, top, right, bottom):
        View.internalSetPadding(self, left, top, right, bottom)
        if (self.mPaddingLeft | self.mPaddingTop | self.mPaddingRight | self.mPaddingBottom) != 0:
            self.mGroupFlags |= ViewGroup.FLAG_PADDING_NOT_NULL
        else:
            self.mGroupFlags &= ~ViewGroup.FLAG_PADDING_NOT_NULL

    def dispatchSaveInstanceState(self, container):
        View.dispatchSaveInstanceState(self, container)
        for child in list(self.mChildren):
            if (child.mViewFlags & View.PARENT_SAVE_DISABLED_MASK) != View.PARENT_SAVE_DISABLED:
                child.dispatchSaveInstanceState(container)

    def dispatchFreezeSelfOnly(self, container):
        View.dispatchSaveInstanceState(self, container)

    def dispatchRestoreInstanceState(self, container):
        View.dispatchRestoreInstanceState(self, container)
        for child in list(self.mChildren):
            if (child.mViewFlags & View.PARENT_SAVE_DISABLED_MASK) != View.PARENT_SAVE_DISABLED:
                child.dispatchRestoreInstanceState(container)

    def dispatchThawSelfOnly(self, container):
        View.dispatchRestoreInstanceState(self, container)

    def isLayoutModeOptical(self):
        return self.mLayoutMode == ViewGroup.LAYOUT_MODE_OPTICAL_BOUNDS

    def dispatchDraw(self, canvas):
        children = list(self.mChildren)
        count = len(children)
        flags = self.mGroupFlags
        if (flags & ViewGroup.FLAG_RUN_ANIMATION) != 0 and self.canAnimate():
            for index, child in enumerate(children):
                if (child.mViewFlags & View.VISIBILITY_MASK) == View.VISIBLE:
                    self.attachLayoutAnimationParameters(child, child.getLayoutParams(), index, count)
                    child.setAnimation(self.mLayoutAnimationController.getAnimationForView(child))
            controller = self.mLayoutAnimationController
            if controller.willOverlap():
                self.mGroupFlags |= ViewGroup.FLAG_OPTIMIZE_INVALIDATE
            controller.start()
            self.mGroupFlags &= ~ViewGroup.FLAG_RUN_ANIMATION
            self.mGroupFlags &= ~ViewGroup.FLAG_ANIMATION_DONE
            if self.mAnimationListener is not None:
                call(self.mAnimationListener, 'onAnimationStart', controller.getAnimation())
        clip_save = 0
        clip_to_padding = (flags & ViewGroup.CLIP_TO_PADDING_MASK) == ViewGroup.CLIP_TO_PADDING_MASK
        if clip_to_padding:
            clip_save = canvas.save()
            canvas.clipRect(float(self.mScrollX + self.mPaddingLeft), float(self.mScrollY + self.mPaddingTop),
                            float(self.mScrollX + self.mRight - self.mLeft - self.mPaddingRight), float(self.mScrollY + self.mBottom - self.mTop - self.mPaddingBottom))
        self.mPrivateFlags &= ~View.PFLAG_DRAW_ANIMATION
        self.mGroupFlags &= ~ViewGroup.FLAG_INVALIDATE_REQUIRED
        more = False
        drawing_time = self.getDrawingTime()
        canvas.enableZ()
        transient_count = len(self.mTransientIndices) if self.mTransientIndices is not None else 0
        transient_index = 0 if transient_count != 0 else -1
        preordered = self._build_ordered_child_list()
        custom_order = preordered is None and self.isChildrenDrawingOrderEnabled()
        for i in range(count):
            while transient_index >= 0 and self.mTransientIndices[transient_index] == i:
                transient = self.mTransientViews[transient_index]
                if (transient.mViewFlags & View.VISIBILITY_MASK) == View.VISIBLE or transient.getAnimation() is not None:
                    more = bool(self.drawChild(canvas, transient, drawing_time)) or more
                transient_index += 1
                if transient_index >= transient_count:
                    transient_index = -1
            child_index = self._get_and_verify_preordered_index(count, i, custom_order)
            child = ViewGroup._get_and_verify_preordered_view(preordered, children, child_index)
            if (child.mViewFlags & View.VISIBILITY_MASK) == View.VISIBLE or child.getAnimation() is not None:
                more = bool(self.drawChild(canvas, child, drawing_time)) or more
        while transient_index >= 0:
            transient = self.mTransientViews[transient_index]
            if (transient.mViewFlags & View.VISIBILITY_MASK) == View.VISIBLE or transient.getAnimation() is not None:
                more = bool(self.drawChild(canvas, transient, drawing_time)) or more
            transient_index += 1
            if transient_index >= transient_count:
                break
        if self.mDisappearingChildren is not None:
            for child in reversed(list(self.mDisappearingChildren)):
                more = bool(self.drawChild(canvas, child, drawing_time)) or more
        canvas.disableZ()
        if clip_to_padding:
            canvas.restoreToCount(clip_save)
        flags = self.mGroupFlags
        if (flags & ViewGroup.FLAG_INVALIDATE_REQUIRED) == ViewGroup.FLAG_INVALIDATE_REQUIRED:
            self.invalidate(True)
        if (flags & ViewGroup.FLAG_ANIMATION_DONE) == 0 and (flags & ViewGroup.FLAG_NOTIFY_ANIMATION_LISTENER) == 0 \
                and self.mLayoutAnimationController is not None and self.mLayoutAnimationController.isDone() and not more:
            self.mGroupFlags |= ViewGroup.FLAG_NOTIFY_ANIMATION_LISTENER
            self.post(_AnimationListenerEnd(self))

    def _notify_animation_listener(self):
        self.mGroupFlags &= ~ViewGroup.FLAG_NOTIFY_ANIMATION_LISTENER
        self.mGroupFlags |= ViewGroup.FLAG_ANIMATION_DONE
        if self.mAnimationListener is not None:
            self.post(_AnimationListenerNotify(self))
        self.invalidate(True)

    def getOverlay(self):
        if self.mOverlay is None:
            from onegram.emulation.android_view_overlay import ViewGroupOverlay
            self.mOverlay = ViewGroupOverlay(self.mContext, self)
        return self.mOverlay

    def getChildDrawingOrder(self, *arguments):
        if len(arguments) == 1:
            return self.getChildDrawingOrder(self.getChildCount(), arguments[0])
        return int(arguments[1])

    def _has_child_with_z(self):
        return any(child.getZ() != 0 for child in self.mChildren)

    def _build_ordered_child_list(self):
        count = len(self.mChildren)
        if count <= 1 or not self._has_child_with_z():
            return None
        ordered = []
        custom_order = self.isChildrenDrawingOrderEnabled()
        for i in range(count):
            child = self.mChildren[self._get_and_verify_preordered_index(count, i, custom_order)]
            z = child.getZ()
            insert = i
            while insert > 0 and ordered[insert - 1].getZ() > z:
                insert -= 1
            ordered.insert(insert, child)
        return ordered

    def dispatchGetDisplayList(self):
        for child in list(self.mChildren):
            if (child.mViewFlags & View.VISIBILITY_MASK) == View.VISIBLE or child.getAnimation() is not None:
                ViewGroup._recreate_child_display_list(child)
        for child in list(self.mTransientViews or ()):
            if (child.mViewFlags & View.VISIBILITY_MASK) == View.VISIBLE or child.getAnimation() is not None:
                ViewGroup._recreate_child_display_list(child)
        if self.mOverlay is not None:
            ViewGroup._recreate_child_display_list(self.mOverlay.getOverlayView())
        for child in list(self.mDisappearingChildren or ()):
            ViewGroup._recreate_child_display_list(child)

    @staticmethod
    def _recreate_child_display_list(child):
        child.mRecreateDisplayList = (child.mPrivateFlags & View.PFLAG_INVALIDATED) != 0
        child.mPrivateFlags &= ~View.PFLAG_INVALIDATED
        child.updateDisplayListIfDirty()
        child.mRecreateDisplayList = False

    def drawChild(self, canvas, child, drawing_time):
        return child._draw_with_parent(canvas, self, drawing_time)

    def _get_scroll_indicator_bounds(self, out):
        View._get_scroll_indicator_bounds(self, out)
        if (self.mGroupFlags & ViewGroup.CLIP_TO_PADDING_MASK) == ViewGroup.CLIP_TO_PADDING_MASK:
            out.left += self.mPaddingLeft
            out.right -= self.mPaddingRight
            out.top += self.mPaddingTop
            out.bottom -= self.mPaddingBottom

    def getClipChildren(self):
        return (self.mGroupFlags & ViewGroup.FLAG_CLIP_CHILDREN) != 0

    def setClipChildren(self, clip_children):
        clip_children = bool(clip_children)
        if clip_children != ((self.mGroupFlags & ViewGroup.FLAG_CLIP_CHILDREN) == ViewGroup.FLAG_CLIP_CHILDREN):
            self._set_boolean_flag(ViewGroup.FLAG_CLIP_CHILDREN, clip_children)
            for child in self.mChildren:
                child.mRenderNode.setClipToBounds(clip_children)
                child.damageInParent()
            self.invalidate(True)

    def setClipToPadding(self, clip_to_padding):
        if self._has_boolean_flag(ViewGroup.FLAG_CLIP_TO_PADDING) != bool(clip_to_padding):
            self._set_boolean_flag(ViewGroup.FLAG_CLIP_TO_PADDING, bool(clip_to_padding))
            self.invalidate(True)

    def getClipToPadding(self):
        return self._has_boolean_flag(ViewGroup.FLAG_CLIP_TO_PADDING)

    def dispatchSetSelected(self, selected):
        for child in list(self.mChildren):
            child.setSelected(selected)

    def dispatchSetActivated(self, activated):
        for child in list(self.mChildren):
            child.setActivated(activated)

    def dispatchSetPressed(self, pressed):
        for child in list(self.mChildren):
            if not pressed or (not child.isClickable() and not child.isLongClickable()):
                child.setPressed(pressed)

    def dispatchDrawableHotspotChanged(self, x, y):
        for child in list(self.mChildren):
            non_actionable = not child.isClickable() and not child.isLongClickable()
            duplicates = (child.mViewFlags & View.DUPLICATE_PARENT_STATE) != 0
            if non_actionable or duplicates:
                point = self._get_temp_location_f()
                point[0] = x
                point[1] = y
                self.transformPointToViewLocal(point, child)
                child.drawableHotspotChanged(point[0], point[1])

    def dispatchCancelPendingInputEvents(self):
        View.dispatchCancelPendingInputEvents(self)
        for child in list(self.mChildren):
            child.dispatchCancelPendingInputEvents()

    def setStaticTransformationsEnabled(self, enabled):
        self._set_boolean_flag(ViewGroup.FLAG_SUPPORT_STATIC_TRANSFORMATIONS, bool(enabled))

    def getChildStaticTransformation(self, child, transformation):
        return False

    def _get_child_transformation(self):
        if self.mChildTransformation is None:
            from onegram.emulation.android_view_animation import Transformation
            self.mChildTransformation = Transformation()
        return self.mChildTransformation

    def findViewTraversal(self, identifier):
        pending = [self]
        while pending:
            view = pending.pop()
            if identifier == view.mID:
                return view
            if isinstance(view, ViewGroup):
                pending.extend(child for child in reversed(view.mChildren)
                               if (child.mPrivateFlags & View.PFLAG_IS_ROOT_NAMESPACE) == 0)
        return None

    def findViewWithTagTraversal(self, tag):
        pending = [self]
        while pending:
            view = pending.pop()
            if tag is not None and jcollections.jequals(tag, view.mTag):
                return view
            if isinstance(view, ViewGroup):
                pending.extend(child for child in reversed(view.mChildren)
                               if (child.mPrivateFlags & View.PFLAG_IS_ROOT_NAMESPACE) == 0)
        return None

    def findViewByPredicateTraversal(self, predicate, child_to_skip):
        pending = [self]
        while pending:
            view = pending.pop()
            if jcollections._call(predicate, view, method='test'):
                return view
            if isinstance(view, ViewGroup):
                pending.extend(child for child in reversed(view.mChildren)
                               if (view is not self or child is not child_to_skip) and
                               (child.mPrivateFlags & View.PFLAG_IS_ROOT_NAMESPACE) == 0)
        return None

    def addTransientView(self, view, index):
        if index < 0 or view is None:
            return
        if view.mParent is not None:
            raise _exc('java.lang.IllegalStateException', 'The specified view already has a parent %s' % _describe(view.mParent))
        if self.mTransientIndices is None:
            self.mTransientIndices = []
            self.mTransientViews = []
        position = 0
        while position < len(self.mTransientIndices) and index >= self.mTransientIndices[position]:
            position += 1
        self.mTransientIndices.insert(position, int(index))
        self.mTransientViews.insert(position, view)
        view.mParent = self
        if self.mAttachInfo is not None:
            view._dispatch_attached_to_window(self.mAttachInfo, self.mViewFlags & View.VISIBILITY_MASK)
        self.invalidate(True)

    def removeTransientView(self, view):
        if self.mTransientViews is None:
            return
        for position, item in enumerate(self.mTransientViews):
            if item is view:
                del self.mTransientViews[position]
                del self.mTransientIndices[position]
                view.mParent = None
                if view.mAttachInfo is not None:
                    view._dispatch_detached_from_window()
                self.invalidate(True)
                return

    def getTransientViewCount(self):
        return 0 if self.mTransientIndices is None else len(self.mTransientIndices)

    def getTransientViewIndex(self, position):
        if position < 0 or self.mTransientIndices is None or position >= len(self.mTransientIndices):
            return -1
        return self.mTransientIndices[position]

    def getTransientView(self, position):
        if self.mTransientViews is None or position >= len(self.mTransientViews):
            return None
        return self.mTransientViews[position]

    def addView(self, child, *arguments):
        if not arguments:
            self.addView(child, -1)
            return
        if len(arguments) == 1 and not isinstance(arguments[0], LayoutParams):
            if child is None:
                raise _exc('java.lang.IllegalArgumentException', 'Cannot add a null child view to a ViewGroup')
            params = child.getLayoutParams()
            if params is None:
                params = self.generateDefaultLayoutParams()
                if params is None:
                    raise _exc('java.lang.IllegalArgumentException', 'generateDefaultLayoutParams() cannot return null  ')
            self.addView(child, int(arguments[0]), params)
            return
        if len(arguments) == 1:
            self.addView(child, -1, arguments[0])
            return
        if len(arguments) == 2 and not isinstance(arguments[1], LayoutParams):
            params = self.generateDefaultLayoutParams()
            params.width = int(arguments[0])
            params.height = int(arguments[1])
            self.addView(child, -1, params)
            return
        index, params = arguments
        if child is None:
            raise _exc('java.lang.IllegalArgumentException', 'Cannot add a null child view to a ViewGroup')
        self.requestLayout()
        self.invalidate(True)
        self._add_view_inner(child, int(index), params, False)

    def updateViewLayout(self, view, params):
        if not self.checkLayoutParams(params):
            raise _exc('java.lang.IllegalArgumentException', 'Invalid LayoutParams supplied to ' + self.toString())
        if view.mParent is not self:
            raise _exc('java.lang.IllegalArgumentException', 'Given view not a child of ' + self.toString())
        view.setLayoutParams(params)

    def checkLayoutParams(self, params):
        return params is not None

    def setOnHierarchyChangeListener(self, listener):
        self.mOnHierarchyChangeListener = listener

    def _dispatch_view_added(self, child):
        self.onViewAdded(child)
        if self.mOnHierarchyChangeListener is not None:
            call(self.mOnHierarchyChangeListener, 'onChildViewAdded', self, child)

    def onViewAdded(self, child):
        return None

    def _dispatch_view_removed(self, child):
        self.onViewRemoved(child)
        if self.mOnHierarchyChangeListener is not None:
            call(self.mOnHierarchyChangeListener, 'onChildViewRemoved', self, child)

    def onViewRemoved(self, child):
        return None

    def _clear_cached_layout_mode(self):
        if not self._has_boolean_flag(ViewGroup.FLAG_LAYOUT_MODE_WAS_EXPLICITLY_SET):
            self.mLayoutMode = ViewGroup.LAYOUT_MODE_UNDEFINED

    def onAttachedToWindow(self):
        View.onAttachedToWindow(self)
        self._clear_cached_layout_mode()

    def onDetachedFromWindow(self):
        View.onDetachedFromWindow(self)
        self._clear_cached_layout_mode()

    def addViewInLayout(self, child, index, params, prevent_request_layout=False):
        if child is None:
            raise _exc('java.lang.IllegalArgumentException', 'Cannot add a null child view to a ViewGroup')
        child.mParent = None
        self._add_view_inner(child, int(index), params, bool(prevent_request_layout))
        child.mPrivateFlags = (child.mPrivateFlags & ~View.PFLAG_DIRTY_MASK) | View.PFLAG_DRAWN
        return True

    def cleanupLayoutState(self, child):
        child.mPrivateFlags &= ~View.PFLAG_FORCE_LAYOUT

    def _add_view_inner(self, child, index, params, prevent_request_layout):
        from onegram.emulation.android_animation_transition import LayoutTransition
        if self.mTransition is not None:
            self.mTransition.cancel(LayoutTransition.DISAPPEARING)
        if child.getParent() is not None:
            raise _exc('java.lang.IllegalStateException', "The specified child already has a parent. You must call removeView() on the child's parent first.")
        if self.mTransition is not None:
            self.mTransition.addChild(self, child)
        if not self.checkLayoutParams(params):
            params = self.generateLayoutParams(params)
        if prevent_request_layout:
            child.mLayoutParams = params
        else:
            child.setLayoutParams(params)
        if index < 0:
            index = len(self.mChildren)
        self._add_in_array(child, index)
        if prevent_request_layout:
            child.assignParent(self)
        else:
            child.mParent = self
        if child.hasUnhandledKeyListener():
            self.mChildUnhandledKeyListeners += 1
        if child.hasFocus():
            self.requestChildFocus(child, child.findFocus())
        info = self.mAttachInfo
        if info is not None and (self.mGroupFlags & ViewGroup.FLAG_PREVENT_DISPATCH_ATTACHED_TO_WINDOW) == 0:
            last_keep_on = info.mKeepScreenOn
            info.mKeepScreenOn = False
            child._dispatch_attached_to_window(self.mAttachInfo, self.mViewFlags & View.VISIBILITY_MASK)
            if info.mKeepScreenOn:
                self._need_global_attributes_update(True)
            info.mKeepScreenOn = last_keep_on
        if child.isLayoutDirectionInherited():
            child.resetRtlProperties()
        self._dispatch_view_added(child)
        if (child.mViewFlags & View.DUPLICATE_PARENT_STATE) == View.DUPLICATE_PARENT_STATE:
            self.mGroupFlags |= ViewGroup.FLAG_NOTIFY_CHILDREN_ON_DRAWABLE_STATE_CHANGE
        if child.hasTransientState():
            self.childHasTransientStateChanged(child, True)
        if self.mTransientIndices is not None:
            for position, old_index in enumerate(self.mTransientIndices):
                if index <= old_index:
                    self.mTransientIndices[position] = old_index + 1
        if child._has_default_focus():
            self._set_default_focus(child)

    def _add_in_array(self, child, index):
        count = len(self.mChildren)
        if index == count:
            self.mChildren.append(child)
        elif index < count:
            self.mChildren.insert(index, child)
            if self.mLastTouchDownIndex >= index:
                self.mLastTouchDownIndex += 1
        else:
            raise _exc('java.lang.IndexOutOfBoundsException', 'index=%d count=%d' % (index, count))

    def _remove_from_array(self, index, *count):
        if count:
            start = max(0, index)
            end = min(len(self.mChildren), start + count[0])
            if start == end:
                return
            for child in self.mChildren[start:end]:
                child.mParent = None
            del self.mChildren[start:end]
            return
        if index < 0 or index >= len(self.mChildren):
            raise _exc('java.lang.IndexOutOfBoundsException')
        child = self.mChildren[index]
        if not (self.mTransitioningViews is not None and child in self.mTransitioningViews):
            child.mParent = None
        del self.mChildren[index]
        if self.mLastTouchDownIndex == index:
            self.mLastTouchDownTime = 0
            self.mLastTouchDownIndex = -1
        elif self.mLastTouchDownIndex > index:
            self.mLastTouchDownIndex -= 1

    def attachLayoutAnimationParameters(self, child, params, index, count):
        from onegram.emulation.android_view_animation import LayoutAnimationController
        parameters = params.layoutAnimationParameters
        if parameters is None:
            parameters = LayoutAnimationController.AnimationParameters()
            params.layoutAnimationParameters = parameters
        parameters.count = count
        parameters.index = index

    def removeView(self, view):
        if self._remove_view_internal(view):
            self.requestLayout()
            self.invalidate(True)

    def removeViewInLayout(self, view):
        self._remove_view_internal(view)

    def removeViewsInLayout(self, start, count):
        self._remove_views_internal(int(start), int(count))

    def removeViewAt(self, index):
        self._remove_view_internal_at(int(index), self.getChildAt(index))
        self.requestLayout()
        self.invalidate(True)

    def removeViews(self, start, count):
        self._remove_views_internal(int(start), int(count))
        self.requestLayout()
        self.invalidate(True)

    def _remove_view_internal(self, view):
        index = self.indexOfChild(view)
        if index >= 0:
            self._remove_view_internal_at(index, view)
            return True
        return False

    def _remove_view_internal_at(self, index, view):
        if self.mTransition is not None:
            self.mTransition.removeChild(self, view)
        clear_child_focus = False
        if view is self.mFocused:
            view._un_focus(None)
            clear_child_focus = True
        if view is self.mFocusedInCluster:
            self._clear_focused_in_cluster(view)
        self._cancel_touch_target(view)
        if view.getAnimation() is not None or (self.mTransitioningViews is not None and view in self.mTransitioningViews):
            self._add_disappearing_view(view)
        elif view.mAttachInfo is not None:
            view._dispatch_detached_from_window()
        if view.hasTransientState():
            self.childHasTransientStateChanged(view, False)
        self._need_global_attributes_update(False)
        self._remove_from_array(index)
        if view.hasUnhandledKeyListener():
            self.mChildUnhandledKeyListeners -= 1
        if view is self.mDefaultFocus:
            self._clear_default_focus(view)
        if clear_child_focus:
            self.clearChildFocus(view)
            if not self._root_view_request_focus():
                self._notify_global_focus_cleared(self)
        self._dispatch_view_removed(view)
        if self.mTransientIndices is not None:
            for position, old_index in enumerate(self.mTransientIndices):
                if index < old_index:
                    self.mTransientIndices[position] = old_index - 1

    def setLayoutTransition(self, transition):
        if self.mTransition is not None:
            previous = self.mTransition
            previous.cancel()
            previous.removeTransitionListener(self.mLayoutTransitionListener)
        self.mTransition = transition
        if self.mTransition is not None:
            self.mTransition.addTransitionListener(self.mLayoutTransitionListener)

    def getLayoutTransition(self):
        return self.mTransition

    def _remove_views_internal(self, start, count):
        end = start + count
        if start < 0 or count < 0 or end > len(self.mChildren):
            raise _exc('java.lang.IndexOutOfBoundsException')
        focused = self.mFocused
        detach = self.mAttachInfo is not None
        clear_child_focus = False
        clear_default = None
        for view in list(self.mChildren[start:end]):
            if self.mTransition is not None:
                self.mTransition.removeChild(self, view)
            if view is focused:
                view._un_focus(None)
                clear_child_focus = True
            if view is self.mDefaultFocus:
                clear_default = view
            if view is self.mFocusedInCluster:
                self._clear_focused_in_cluster(view)
            self._cancel_touch_target(view)
            if view.getAnimation() is not None or (self.mTransitioningViews is not None and view in self.mTransitioningViews):
                self._add_disappearing_view(view)
            elif detach:
                view._dispatch_detached_from_window()
            if view.hasTransientState():
                self.childHasTransientStateChanged(view, False)
            self._need_global_attributes_update(False)
            self._dispatch_view_removed(view)
        self._remove_from_array(start, count)
        if clear_default is not None:
            self._clear_default_focus(clear_default)
        if clear_child_focus:
            self.clearChildFocus(focused)
            if not self._root_view_request_focus():
                self._notify_global_focus_cleared(focused)

    def removeAllViews(self):
        self.removeAllViewsInLayout()
        self.requestLayout()
        self.invalidate(True)

    def removeAllViewsInLayout(self):
        count = len(self.mChildren)
        if count <= 0:
            return
        children = self.mChildren
        self.mChildren = []
        focused = self.mFocused
        detach = self.mAttachInfo is not None
        clear_child_focus = False
        self._need_global_attributes_update(False)
        for view in reversed(children):
            if self.mTransition is not None:
                self.mTransition.removeChild(self, view)
            if view is focused:
                view._un_focus(None)
                clear_child_focus = True
            self._cancel_touch_target(view)
            if view.getAnimation() is not None or (self.mTransitioningViews is not None and view in self.mTransitioningViews):
                self._add_disappearing_view(view)
            elif detach:
                view._dispatch_detached_from_window()
            if view.hasTransientState():
                self.childHasTransientStateChanged(view, False)
            self._dispatch_view_removed(view)
            view.mParent = None
        if self.mDefaultFocus is not None:
            self._clear_default_focus(self.mDefaultFocus)
        if self.mFocusedInCluster is not None:
            self._clear_focused_in_cluster(self.mFocusedInCluster)
        if clear_child_focus:
            self.clearChildFocus(focused)
            if not self._root_view_request_focus():
                self._notify_global_focus_cleared(focused)

    def removeDetachedView(self, child, animate):
        if self.mTransition is not None:
            self.mTransition.removeChild(self, child)
        if child is self.mFocused:
            child.clearFocus()
        if child is self.mDefaultFocus:
            self._clear_default_focus(child)
        if child is self.mFocusedInCluster:
            self._clear_focused_in_cluster(child)
        self._cancel_touch_target(child)
        if (animate and child.getAnimation() is not None) or (self.mTransitioningViews is not None and child in self.mTransitioningViews):
            self._add_disappearing_view(child)
        elif child.mAttachInfo is not None:
            child._dispatch_detached_from_window()
        if child.hasTransientState():
            self.childHasTransientStateChanged(child, False)
        self._dispatch_view_removed(child)

    def attachViewToParent(self, child, index, params):
        child.mLayoutParams = params
        if index < 0:
            index = len(self.mChildren)
        self._add_in_array(child, int(index))
        child.mParent = self
        child.mPrivateFlags = (child.mPrivateFlags & ~View.PFLAG_DIRTY_MASK & ~View.PFLAG_DRAWING_CACHE_VALID) | View.PFLAG_DRAWN | View.PFLAG_INVALIDATED
        child.setDetached(False)
        self.mPrivateFlags |= View.PFLAG_INVALIDATED
        if child.hasFocus():
            self.requestChildFocus(child, child.findFocus())
        self._dispatch_visibility_aggregated(self.isAttachedToWindow() and self.getWindowVisibility() == View.VISIBLE and self.isShown())

    def detachViewFromParent(self, child):
        if isinstance(child, View):
            child.setDetached(True)
            self._remove_from_array(self.indexOfChild(child))
            return
        index = int(child)
        if 0 <= index < len(self.mChildren):
            self.mChildren[index].setDetached(True)
        self._remove_from_array(index)

    def detachViewsFromParent(self, start, count):
        start = max(0, int(start))
        end = min(len(self.mChildren), start + int(count))
        for child in self.mChildren[start:end]:
            child.setDetached(True)
        self._remove_from_array(start, int(count))

    def detachAllViewsFromParent(self):
        children = self.mChildren
        self.mChildren = []
        for child in reversed(children):
            child.mParent = None
            child.setDetached(True)

    def onDescendantInvalidated(self, child, target):
        self.mPrivateFlags |= target.mPrivateFlags & View.PFLAG_DRAW_ANIMATION
        if (target.mPrivateFlags & ~View.PFLAG_DIRTY_MASK) != 0:
            self.mPrivateFlags = (self.mPrivateFlags & ~View.PFLAG_DIRTY_MASK) | View.PFLAG_DIRTY
            self.mPrivateFlags &= ~View.PFLAG_DRAWING_CACHE_VALID
        if self.mLayerType == View.LAYER_TYPE_SOFTWARE:
            self.mPrivateFlags |= View.PFLAG_INVALIDATED | View.PFLAG_DIRTY
            target = self
        if self.mParent is not None:
            self.mParent.onDescendantInvalidated(self, target)

    def invalidateChild(self, child, dirty):
        info = self.mAttachInfo
        if info is not None and info.mHardwareAccelerated:
            self.onDescendantInvalidated(child, child)
            return
        parent = self
        if info is not None:
            draw_animation = (child.mPrivateFlags & View.PFLAG_DRAW_ANIMATION) != 0
            child_matrix = child.getMatrix()
            if child.mLayerType != View.LAYER_TYPE_NONE:
                self.mPrivateFlags |= View.PFLAG_INVALIDATED
                self.mPrivateFlags &= ~View.PFLAG_DRAWING_CACHE_VALID
            location = info.mInvalidateChildLocation
            location[0] = child.mLeft
            location[1] = child.mTop
            if not child_matrix.isIdentity() or (self.mGroupFlags & ViewGroup.FLAG_SUPPORT_STATIC_TRANSFORMATIONS) != 0:
                bounding = info.mTmpTransformRect
                bounding.set(dirty)
                transform = child_matrix
                if (self.mGroupFlags & ViewGroup.FLAG_SUPPORT_STATIC_TRANSFORMATIONS) != 0:
                    from onegram.emulation.android_view_animation import Transformation
                    transformation = Transformation()
                    if self.getChildStaticTransformation(child, transformation):
                        transform = info.mTmpMatrix
                        transform.set(transformation.getMatrix())
                        if not child_matrix.isIdentity():
                            transform.preConcat(child_matrix)
                transform.mapRect(bounding)
                dirty.set(_floor(bounding.left), _floor(bounding.top), _ceil(bounding.right), _ceil(bounding.bottom))
            while parent is not None:
                view = parent if isinstance(parent, View) else None
                if draw_animation:
                    if view is not None:
                        view.mPrivateFlags |= View.PFLAG_DRAW_ANIMATION
                    else:
                        parent.mIsAnimating = True
                if view is not None and (view.mPrivateFlags & View.PFLAG_DIRTY_MASK) != View.PFLAG_DIRTY:
                    view.mPrivateFlags = (view.mPrivateFlags & ~View.PFLAG_DIRTY_MASK) | View.PFLAG_DIRTY
                parent = parent.invalidateChildInParent(location, dirty)
                if view is not None:
                    matrix = view.getMatrix()
                    if not matrix.isIdentity():
                        bounding = info.mTmpTransformRect
                        bounding.set(dirty)
                        matrix.mapRect(bounding)
                        dirty.set(_floor(bounding.left), _floor(bounding.top), _ceil(bounding.right), _ceil(bounding.bottom))

    def invalidateChildInParent(self, location, dirty):
        if (self.mPrivateFlags & (View.PFLAG_DRAWN | View.PFLAG_DRAWING_CACHE_VALID)) != 0:
            if (self.mGroupFlags & (ViewGroup.FLAG_OPTIMIZE_INVALIDATE | ViewGroup.FLAG_ANIMATION_DONE)) != ViewGroup.FLAG_OPTIMIZE_INVALIDATE:
                dirty.offset(location[0] - self.mScrollX, location[1] - self.mScrollY)
                if (self.mGroupFlags & ViewGroup.FLAG_CLIP_CHILDREN) == 0:
                    dirty.union(0, 0, self.mRight - self.mLeft, self.mBottom - self.mTop)
                left, top = self.mLeft, self.mTop
                if (self.mGroupFlags & ViewGroup.FLAG_CLIP_CHILDREN) == ViewGroup.FLAG_CLIP_CHILDREN:
                    if not dirty.intersect(0, 0, self.mRight - left, self.mBottom - top):
                        dirty.setEmpty()
                location[0] = left
                location[1] = top
            else:
                if (self.mGroupFlags & ViewGroup.FLAG_CLIP_CHILDREN) == ViewGroup.FLAG_CLIP_CHILDREN:
                    dirty.set(0, 0, self.mRight - self.mLeft, self.mBottom - self.mTop)
                else:
                    dirty.union(0, 0, self.mRight - self.mLeft, self.mBottom - self.mTop)
                location[0] = self.mLeft
                location[1] = self.mTop
                self.mPrivateFlags &= ~View.PFLAG_DRAWN
            self.mPrivateFlags &= ~View.PFLAG_DRAWING_CACHE_VALID
            if self.mLayerType != View.LAYER_TYPE_NONE:
                self.mPrivateFlags |= View.PFLAG_INVALIDATED
            return self.mParent
        return None

    def offsetDescendantRectToMyCoords(self, descendant, rect):
        self._offset_rect_between_parent_and_child(descendant, rect, True, False)

    def offsetRectIntoDescendantCoords(self, descendant, rect):
        self._offset_rect_between_parent_and_child(descendant, rect, False, False)

    def _offset_rect_between_parent_and_child(self, descendant, rect, from_child_to_parent, clip_to_bounds):
        if descendant is self:
            return
        parent = descendant.mParent
        while parent is not None and isinstance(parent, View) and parent is not self:
            if from_child_to_parent:
                rect.offset(descendant.mLeft - descendant.mScrollX, descendant.mTop - descendant.mScrollY)
                if clip_to_bounds and not rect.intersect(0, 0, parent.mRight - parent.mLeft, parent.mBottom - parent.mTop):
                    rect.setEmpty()
            else:
                if clip_to_bounds and not rect.intersect(0, 0, parent.mRight - parent.mLeft, parent.mBottom - parent.mTop):
                    rect.setEmpty()
                rect.offset(descendant.mScrollX - descendant.mLeft, descendant.mScrollY - descendant.mTop)
            descendant = parent
            parent = descendant.mParent
        if parent is self:
            if from_child_to_parent:
                rect.offset(descendant.mLeft - descendant.mScrollX, descendant.mTop - descendant.mScrollY)
            else:
                rect.offset(descendant.mScrollX - descendant.mLeft, descendant.mScrollY - descendant.mTop)
        else:
            raise _exc('java.lang.IllegalArgumentException', 'parameter must be a descendant of this view')

    def offsetChildrenTopAndBottom(self, offset):
        invalidate = False
        for child in self.mChildren:
            child.mTop += offset
            child.mBottom += offset
            invalidate = True
            child.mRenderNode.offsetTopAndBottom(offset)
        if invalidate:
            self.invalidateViewProperty(False, False)

    def getChildVisibleRect(self, child, rect, offset, force_parent_check=False):
        transformed = self.mAttachInfo.mTmpTransformRect if self.mAttachInfo is not None else RectF()
        transformed.set(rect)
        if not child.hasIdentityMatrix():
            child.getMatrix().mapRect(transformed)
        dx = child.mLeft - self.mScrollX
        dy = child.mTop - self.mScrollY
        transformed.offset(dx, dy)
        if offset is not None:
            if not child.hasIdentityMatrix():
                position = [float(offset.x), float(offset.y)]
                child.getMatrix().mapPoints(position)
                offset.x = int(round(position[0]))
                offset.y = int(round(position[1]))
            offset.x += dx
            offset.y += dy
        width = self.mRight - self.mLeft
        height = self.mBottom - self.mTop
        visible = True
        if self.mParent is None or (isinstance(self.mParent, ViewGroup) and self.mParent.getClipChildren()):
            visible = transformed.intersect(0.0, 0.0, float(width), float(height))
        if (force_parent_check or visible) and (self.mGroupFlags & ViewGroup.CLIP_TO_PADDING_MASK) == ViewGroup.CLIP_TO_PADDING_MASK:
            visible = transformed.intersect(float(self.mPaddingLeft), float(self.mPaddingTop), float(width - self.mPaddingRight), float(height - self.mPaddingBottom))
        if (force_parent_check or visible) and self.mClipBounds is not None:
            visible = transformed.intersect(float(self.mClipBounds.left), float(self.mClipBounds.top), float(self.mClipBounds.right), float(self.mClipBounds.bottom))
        rect.set(_floor(transformed.left), _floor(transformed.top), _ceil(transformed.right), _ceil(transformed.bottom))
        if (force_parent_check or visible) and self.mParent is not None:
            if isinstance(self.mParent, ViewGroup):
                visible = self.mParent.getChildVisibleRect(self, rect, offset, force_parent_check)
            else:
                visible = self.mParent.getChildVisibleRect(self, rect, offset)
        return bool(visible)

    def layout(self, left, top, right, bottom):
        if not self.mSuppressLayout and (self.mTransition is None or not self.mTransition.isChangingLayout()):
            if self.mTransition is not None:
                self.mTransition.layoutChange(self)
            View.layout(self, left, top, right, bottom)
        else:
            self.mLayoutCalledWhileSuppressed = True

    def onLayout(self, changed, left, top, right, bottom):
        raise abstract('void android.view.ViewGroup.onLayout(boolean, int, int, int, int)')

    def canAnimate(self):
        return self.mLayoutAnimationController is not None

    def startLayoutAnimation(self):
        if self.mLayoutAnimationController is not None:
            self.mGroupFlags |= ViewGroup.FLAG_RUN_ANIMATION
            self.requestLayout()

    def scheduleLayoutAnimation(self):
        self.mGroupFlags |= ViewGroup.FLAG_RUN_ANIMATION

    def setLayoutAnimation(self, controller):
        self.mLayoutAnimationController = controller
        if controller is not None:
            self.mGroupFlags |= ViewGroup.FLAG_RUN_ANIMATION

    def getLayoutAnimation(self):
        return self.mLayoutAnimationController

    def setLayoutAnimationListener(self, listener):
        self.mAnimationListener = listener

    def getLayoutAnimationListener(self):
        return self.mAnimationListener

    def isAnimationCacheEnabled(self):
        return (self.mGroupFlags & ViewGroup.FLAG_ANIMATION_CACHE) == ViewGroup.FLAG_ANIMATION_CACHE

    def setAnimationCacheEnabled(self, enabled):
        self._set_boolean_flag(ViewGroup.FLAG_ANIMATION_CACHE, bool(enabled))

    def isAlwaysDrawnWithCacheEnabled(self):
        return (self.mGroupFlags & ViewGroup.FLAG_ALWAYS_DRAWN_WITH_CACHE) == ViewGroup.FLAG_ALWAYS_DRAWN_WITH_CACHE

    def setAlwaysDrawnWithCacheEnabled(self, enabled):
        self._set_boolean_flag(ViewGroup.FLAG_ALWAYS_DRAWN_WITH_CACHE, bool(enabled))

    def isChildrenDrawnWithCacheEnabled(self):
        return (self.mGroupFlags & ViewGroup.FLAG_CHILDREN_DRAWN_WITH_CACHE) == ViewGroup.FLAG_CHILDREN_DRAWN_WITH_CACHE

    def setChildrenDrawnWithCacheEnabled(self, enabled):
        self._set_boolean_flag(ViewGroup.FLAG_CHILDREN_DRAWN_WITH_CACHE, bool(enabled))

    def isChildrenDrawingOrderEnabled(self):
        return (self.mGroupFlags & ViewGroup.FLAG_USE_CHILD_DRAWING_ORDER) == ViewGroup.FLAG_USE_CHILD_DRAWING_ORDER

    def setChildrenDrawingOrderEnabled(self, enabled):
        self._set_boolean_flag(ViewGroup.FLAG_USE_CHILD_DRAWING_ORDER, bool(enabled))

    def _has_boolean_flag(self, flag):
        return (self.mGroupFlags & flag) == flag

    def _set_boolean_flag(self, flag, value):
        if value:
            self.mGroupFlags |= flag
        else:
            self.mGroupFlags &= ~flag

    def getPersistentDrawingCache(self):
        return self.mPersistentDrawingCache

    def setPersistentDrawingCache(self, cache):
        self.mPersistentDrawingCache = int(cache) & ViewGroup.PERSISTENT_ALL_CACHES

    def getLayoutMode(self):
        if self.mLayoutMode == ViewGroup.LAYOUT_MODE_UNDEFINED:
            inherited = self.mParent.getLayoutMode() if isinstance(self.mParent, ViewGroup) else ViewGroup.LAYOUT_MODE_DEFAULT
            self._set_layout_mode(inherited, False)
        return self.mLayoutMode

    def setLayoutMode(self, layout_mode):
        if self.mLayoutMode != layout_mode:
            self._invalidate_inherited_layout_mode(layout_mode)
            self._set_layout_mode(int(layout_mode), layout_mode != ViewGroup.LAYOUT_MODE_UNDEFINED)
            self.requestLayout()

    def _set_layout_mode(self, layout_mode, explicitly):
        self.mLayoutMode = layout_mode
        self._set_boolean_flag(ViewGroup.FLAG_LAYOUT_MODE_WAS_EXPLICITLY_SET, explicitly)

    def _invalidate_inherited_layout_mode(self, root_mode):
        if self.mLayoutMode == ViewGroup.LAYOUT_MODE_UNDEFINED or self.mLayoutMode == root_mode or self._has_boolean_flag(ViewGroup.FLAG_LAYOUT_MODE_WAS_EXPLICITLY_SET):
            return
        self._set_layout_mode(ViewGroup.LAYOUT_MODE_UNDEFINED, False)
        for child in self.mChildren:
            if isinstance(child, ViewGroup):
                child._invalidate_inherited_layout_mode(root_mode)

    def generateLayoutParams(self, value):
        if isinstance(value, LayoutParams):
            return value
        return LayoutParams(self.getContext(), value)

    def generateDefaultLayoutParams(self):
        return LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT)

    def indexOfChild(self, child):
        for index, item in enumerate(self.mChildren):
            if item is child:
                return index
        return -1

    def getChildCount(self):
        return len(self.mChildren)

    def getChildAt(self, index):
        if index < 0 or index >= len(self.mChildren):
            return None
        return self.mChildren[index]

    def measureChildren(self, width_measure_spec, height_measure_spec):
        for child in list(self.mChildren):
            if (child.mViewFlags & View.VISIBILITY_MASK) != View.GONE:
                self.measureChild(child, width_measure_spec, height_measure_spec)

    def measureChild(self, child, parent_width_measure_spec, parent_height_measure_spec):
        params = child.getLayoutParams()
        width_spec = ViewGroup.getChildMeasureSpec(parent_width_measure_spec, self.mPaddingLeft + self.mPaddingRight, params.width)
        height_spec = ViewGroup.getChildMeasureSpec(parent_height_measure_spec, self.mPaddingTop + self.mPaddingBottom, params.height)
        child.measure(width_spec, height_spec)

    def measureChildWithMargins(self, child, parent_width_measure_spec, width_used, parent_height_measure_spec, height_used):
        params = child.getLayoutParams()
        width_spec = ViewGroup.getChildMeasureSpec(parent_width_measure_spec, self.mPaddingLeft + self.mPaddingRight + params.leftMargin + params.rightMargin + width_used,
                                                   params.width)
        height_spec = ViewGroup.getChildMeasureSpec(parent_height_measure_spec, self.mPaddingTop + self.mPaddingBottom + params.topMargin + params.bottomMargin + height_used,
                                                    params.height)
        child.measure(width_spec, height_spec)

    @staticmethod
    def getChildMeasureSpec(spec, padding, child_dimension):
        mode = MeasureSpec.getMode(spec)
        size = max(0, MeasureSpec.getSize(spec) - padding)
        result_size = 0
        result_mode = 0
        if mode == MeasureSpec.EXACTLY:
            if child_dimension >= 0:
                result_size, result_mode = child_dimension, MeasureSpec.EXACTLY
            elif child_dimension == LayoutParams.MATCH_PARENT:
                result_size, result_mode = size, MeasureSpec.EXACTLY
            elif child_dimension == LayoutParams.WRAP_CONTENT:
                result_size, result_mode = size, MeasureSpec.AT_MOST
        elif mode == MeasureSpec.AT_MOST:
            if child_dimension >= 0:
                result_size, result_mode = child_dimension, MeasureSpec.EXACTLY
            elif child_dimension == LayoutParams.MATCH_PARENT:
                result_size, result_mode = size, MeasureSpec.AT_MOST
            elif child_dimension == LayoutParams.WRAP_CONTENT:
                result_size, result_mode = size, MeasureSpec.AT_MOST
        elif mode == MeasureSpec.UNSPECIFIED:
            if child_dimension >= 0:
                result_size, result_mode = child_dimension, MeasureSpec.EXACTLY
            elif child_dimension in (LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT):
                result_size, result_mode = (0 if View.sUseZeroUnspecifiedMeasureSpec else size), MeasureSpec.UNSPECIFIED
        return MeasureSpec.makeMeasureSpec(result_size, result_mode)

    def clearDisappearingChildren(self):
        disappearing = self.mDisappearingChildren
        if disappearing is not None:
            for view in list(disappearing):
                if view.mAttachInfo is not None:
                    view._dispatch_detached_from_window()
                view.clearAnimation()
            disappearing.clear()
            self.invalidate()

    def _add_disappearing_view(self, view):
        if self.mDisappearingChildren is None:
            self.mDisappearingChildren = []
        self.mDisappearingChildren.append(view)

    def _finish_animating_view(self, view, animation):
        disappearing = self.mDisappearingChildren
        if disappearing is not None and view in disappearing:
            disappearing.remove(view)
            if view.mAttachInfo is not None:
                view._dispatch_detached_from_window()
            view.clearAnimation()
            self.mGroupFlags |= ViewGroup.FLAG_INVALIDATE_REQUIRED
        if animation is not None and not animation.getFillAfter():
            view.clearAnimation()
        if (view.mPrivateFlags & View.PFLAG_ANIMATION_STARTED) == View.PFLAG_ANIMATION_STARTED:
            view.onAnimationEnd()
            view.mPrivateFlags &= ~View.PFLAG_ANIMATION_STARTED
            self.mGroupFlags |= ViewGroup.FLAG_INVALIDATE_REQUIRED

    def _is_view_transitioning(self, view):
        return self.mTransitioningViews is not None and view in self.mTransitioningViews

    def startViewTransition(self, view):
        if view.mParent is self:
            if self.mTransitioningViews is None:
                self.mTransitioningViews = []
            self.mTransitioningViews.append(view)

    def endViewTransition(self, view):
        if self.mTransitioningViews is not None:
            if view in self.mTransitioningViews:
                self.mTransitioningViews.remove(view)
            disappearing = self.mDisappearingChildren
            if disappearing is not None and view in disappearing:
                disappearing.remove(view)
                if self.mVisibilityChangingChildren is not None and view in self.mVisibilityChangingChildren:
                    self.mVisibilityChangingChildren.remove(view)
                else:
                    if view.mAttachInfo is not None:
                        view._dispatch_detached_from_window()
                    if view.mParent is not None:
                        view.mParent = None
                self.invalidate()

    def suppressLayout(self, suppress):
        self.mSuppressLayout = bool(suppress)
        if not suppress and self.mLayoutCalledWhileSuppressed:
            self.requestLayout()
            self.mLayoutCalledWhileSuppressed = False

    def isLayoutSuppressed(self):
        return self.mSuppressLayout

    def requestTransparentRegion(self, child):
        if child is not None:
            child.mPrivateFlags |= View.PFLAG_REQUEST_TRANSPARENT_REGIONS
            if self.mParent is not None:
                self.mParent.requestTransparentRegion(self)

    def dispatchApplyWindowInsets(self, insets):
        insets = View.dispatchApplyWindowInsets(self, insets)
        if insets.isConsumed():
            return insets
        if View.sBrokenInsetsDispatch:
            for child in list(self.mChildren):
                insets = child.dispatchApplyWindowInsets(insets)
                if insets.isConsumed():
                    break
            return insets
        for child in list(self.mChildren):
            child.dispatchApplyWindowInsets(insets)
        return insets

    def drawableStateChanged(self):
        View.drawableStateChanged(self)
        if (self.mGroupFlags & ViewGroup.FLAG_NOTIFY_CHILDREN_ON_DRAWABLE_STATE_CHANGE) != 0:
            if (self.mGroupFlags & ViewGroup.FLAG_ADD_STATES_FROM_CHILDREN) != 0:
                raise _exc('java.lang.IllegalStateException', 'addStateFromChildren cannot be enabled if a child has duplicateParentState set to true')
            for child in list(self.mChildren):
                if (child.mViewFlags & View.DUPLICATE_PARENT_STATE) != 0:
                    child.refreshDrawableState()

    def jumpDrawablesToCurrentState(self):
        View.jumpDrawablesToCurrentState(self)
        for child in list(self.mChildren):
            child.jumpDrawablesToCurrentState()

    def onCreateDrawableState(self, extra_space):
        if (self.mGroupFlags & ViewGroup.FLAG_ADD_STATES_FROM_CHILDREN) == 0:
            return View.onCreateDrawableState(self, extra_space)
        need = 0
        for child in self.mChildren:
            state = child.getDrawableState()
            if state is not None:
                need += len(state)
        state = View.onCreateDrawableState(self, extra_space + need)
        for child in self.mChildren:
            child_state = child.getDrawableState()
            if child_state is not None:
                state = View.mergeDrawableStates(state, child_state)
        return state

    def setAddStatesFromChildren(self, adds_states):
        self._set_boolean_flag(ViewGroup.FLAG_ADD_STATES_FROM_CHILDREN, bool(adds_states))
        self.refreshDrawableState()

    def addStatesFromChildren(self):
        return (self.mGroupFlags & ViewGroup.FLAG_ADD_STATES_FROM_CHILDREN) != 0

    def childDrawableStateChanged(self, child):
        if (self.mGroupFlags & ViewGroup.FLAG_ADD_STATES_FROM_CHILDREN) != 0:
            self.refreshDrawableState()

    def requestTransitionStart(self, transition):
        view_root = self.getViewRootImpl()
        if view_root is not None:
            view_root.requestTransitionStart(transition)

    def resolveRtlPropertiesIfNeeded(self):
        result = View.resolveRtlPropertiesIfNeeded(self)
        if result:
            self.requestLayout()
            self.invalidate(True)
            for child in self.mChildren:
                if child.isLayoutDirectionInherited():
                    child.resolveRtlPropertiesIfNeeded()
        return result

    def resolveLayoutDirection(self):
        result = View.resolveLayoutDirection(self)
        if result:
            for child in self.mChildren:
                if child.isLayoutDirectionInherited():
                    child.resolveLayoutDirection()
        return result

    def resolveTextDirection(self):
        result = View.resolveTextDirection(self)
        if result:
            for child in self.mChildren:
                if child.isTextDirectionInherited():
                    child.resolveTextDirection()
        return result

    def resolveTextAlignment(self):
        result = View.resolveTextAlignment(self)
        if result:
            for child in self.mChildren:
                if child.isTextAlignmentInherited():
                    child.resolveTextAlignment()
        return result

    def resolvePadding(self):
        View.resolvePadding(self)
        for child in self.mChildren:
            if child.isLayoutDirectionInherited() and not child.isPaddingResolved():
                child.resolvePadding()

    def resolveDrawables(self):
        View.resolveDrawables(self)
        for child in self.mChildren:
            if child.isLayoutDirectionInherited() and not child._are_drawables_resolved():
                child.resolveDrawables()

    def resolveLayoutParams(self):
        View.resolveLayoutParams(self)
        for child in self.mChildren:
            child.resolveLayoutParams()

    def resetResolvedLayoutDirection(self):
        View.resetResolvedLayoutDirection(self)
        for child in self.mChildren:
            if child.isLayoutDirectionInherited():
                child.resetResolvedLayoutDirection()

    def resetResolvedTextDirection(self):
        View.resetResolvedTextDirection(self)
        for child in self.mChildren:
            if child.isTextDirectionInherited():
                child.resetResolvedTextDirection()

    def resetResolvedTextAlignment(self):
        View.resetResolvedTextAlignment(self)
        for child in self.mChildren:
            if child.isTextAlignmentInherited():
                child.resetResolvedTextAlignment()

    def resetResolvedPadding(self):
        View.resetResolvedPadding(self)
        for child in self.mChildren:
            if child.isLayoutDirectionInherited():
                child.resetResolvedPadding()

    def destroyHardwareResources(self):
        View.destroyHardwareResources(self)
        for index in range(self.getChildCount()):
            self.getChildAt(index).destroyHardwareResources()

    def resetResolvedDrawables(self):
        View.resetResolvedDrawables(self)
        for child in self.mChildren:
            if child.isLayoutDirectionInherited():
                child.resetResolvedDrawables()

    def shouldDelayChildPressedState(self):
        return True

    def onStartNestedScroll(self, child, target, axes):
        return False

    def onNestedScrollAccepted(self, child, target, axes):
        self.mNestedScrollAxes = axes

    def onStopNestedScroll(self, child):
        self.stopNestedScroll()
        self.mNestedScrollAxes = 0

    def onNestedScroll(self, target, dx_consumed, dy_consumed, dx_unconsumed, dy_unconsumed):
        self.dispatchNestedScroll(dx_consumed, dy_consumed, dx_unconsumed, dy_unconsumed, None)

    def onNestedPreScroll(self, target, dx, dy, consumed):
        self.dispatchNestedPreScroll(dx, dy, consumed, None)

    def onNestedFling(self, target, velocity_x, velocity_y, consumed):
        return self.dispatchNestedFling(velocity_x, velocity_y, consumed)

    def onNestedPreFling(self, target, velocity_x, velocity_y):
        return self.dispatchNestedPreFling(velocity_x, velocity_y)

    def onNestedPrePerformAccessibilityAction(self, target, action, arguments):
        return False

    def getNestedScrollAxes(self):
        return self.mNestedScrollAxes

    def onSetLayoutParams(self, child, params):
        self.requestLayout()

    def isLayoutRequested(self):
        return View.isLayoutRequested(self)

    def requestFitSystemWindows(self):
        if self.mParent is not None:
            self.mParent.requestFitSystemWindows()

    def getParentForAccessibility(self):
        return self.mParent

    def notifySubtreeAccessibilityStateChanged(self, child, source, change_type):
        return None

    def canResolveLayoutDirection(self):
        return View.canResolveLayoutDirection(self)

    def onDescendantUnbufferedRequested(self):
        if self.mParent is not None:
            self.mParent.onDescendantUnbufferedRequested()


def _floor(value):
    import math
    return _trunc(math.floor(value))


def _ceil(value):
    import math
    return _trunc(math.ceil(value))


def _describe(value):
    return value.toString() if isinstance(value, JavaObject) else str(value)


@java_class('android.view.FocusFinder')
class FocusFinder(JavaObject):
    _local = threading.local()

    def __init__(self):
        self.mFocusedRect = Rect()
        self.mOtherRect = Rect()
        self.mBestCandidateRect = Rect()

    @staticmethod
    def getInstance():
        instance = getattr(FocusFinder._local, 'instance', None)
        if instance is None:
            instance = FocusFinder()
            FocusFinder._local.instance = instance
        return instance

    def findNextFocus(self, root, focused, direction):
        return self._find_next_focus(root, focused, None, direction)

    def findNextFocusFromRect(self, root, focused_rect, direction):
        self.mFocusedRect.set(focused_rect)
        return self._find_next_focus(root, None, self.mFocusedRect, direction)

    def _find_next_focus(self, root, focused, focused_rect, direction):
        effective_root = self._get_effective_root(root, focused)
        if focused is not None:
            following = self._find_next_user_specified_focus(effective_root, focused, direction)
            if following is not None:
                return following
        focusables = jcollections.ArrayList()
        effective_root.addFocusables(focusables, direction)
        if focusables.isEmpty():
            return None
        return self._find_next_focus_in(effective_root, focused, focused_rect, direction, list(focusables))

    def _get_effective_root(self, root, focused):
        if focused is None or focused is root:
            return root
        effective = None
        parent = focused.getParent()
        while isinstance(parent, ViewGroup):
            if parent is root:
                return effective if effective is not None else root
            if parent.getTouchscreenBlocksFocus() and parent.isKeyboardNavigationCluster():
                effective = parent
            parent = parent.getParent()
        return root

    def _find_next_user_specified_focus(self, root, focused, direction):
        user_set = _find_user_set_next_focus(focused, root, direction)
        cycle_check = user_set
        cycle_step = True
        while user_set is not None:
            if user_set.isFocusable() and user_set.getVisibility() == View.VISIBLE and (not user_set.isInTouchMode() or user_set.isFocusableInTouchMode()):
                return user_set
            user_set = _find_user_set_next_focus(user_set, root, direction)
            cycle_step = not cycle_step
            if cycle_step:
                cycle_check = _find_user_set_next_focus(cycle_check, root, direction)
                if cycle_check is user_set:
                    break
        return None

    def _find_next_focus_in(self, root, focused, focused_rect, direction, focusables):
        if focused is not None:
            if focused_rect is None:
                focused_rect = self.mFocusedRect
            focused.getFocusedRect(focused_rect)
            root.offsetDescendantRectToMyCoords(focused, focused_rect)
        elif focused_rect is None:
            focused_rect = self.mFocusedRect
            if direction in (View.FOCUS_RIGHT, View.FOCUS_DOWN):
                _set_focus_top_left(root, focused_rect)
            elif direction == View.FOCUS_FORWARD:
                (_set_focus_bottom_right if root.isLayoutRtl() else _set_focus_top_left)(root, focused_rect)
            elif direction in (View.FOCUS_LEFT, View.FOCUS_UP):
                _set_focus_bottom_right(root, focused_rect)
            elif direction == View.FOCUS_BACKWARD:
                (_set_focus_top_left if root.isLayoutRtl() else _set_focus_bottom_right)(root, focused_rect)
        if direction in (View.FOCUS_FORWARD, View.FOCUS_BACKWARD):
            return self._find_next_focus_in_relative_direction(focusables, root, focused, direction)
        if direction in (View.FOCUS_UP, View.FOCUS_DOWN, View.FOCUS_LEFT, View.FOCUS_RIGHT):
            return self.findNextFocusInAbsoluteDirection(focusables, root, focused, focused_rect, direction)
        raise _exc('java.lang.IllegalArgumentException', 'Unknown direction: %d' % direction)

    def _find_next_focus_in_relative_direction(self, focusables, root, focused, direction):
        _sort_user_specified(focusables, root)
        count = len(focusables)
        if count < 2:
            return None
        if direction == View.FOCUS_FORWARD:
            if focused is not None:
                position = max((index for index, item in enumerate(focusables) if item is focused), default=-1)
                if position >= 0 and position + 1 < count:
                    return focusables[position + 1]
            return focusables[0]
        if focused is not None:
            position = next((index for index, item in enumerate(focusables) if item is focused), -1)
            if position > 0:
                return focusables[position - 1]
        return focusables[count - 1]

    def findNextFocusInAbsoluteDirection(self, focusables, root, focused, focused_rect, direction):
        best = self.mBestCandidateRect
        best.set(focused_rect)
        if direction == View.FOCUS_LEFT:
            best.offset(focused_rect.width() + 1, 0)
        elif direction == View.FOCUS_RIGHT:
            best.offset(-(focused_rect.width() + 1), 0)
        elif direction == View.FOCUS_UP:
            best.offset(0, focused_rect.height() + 1)
        elif direction == View.FOCUS_DOWN:
            best.offset(0, -(focused_rect.height() + 1))
        closest = None
        for focusable in focusables:
            if focusable is focused or focusable is root:
                continue
            focusable.getFocusedRect(self.mOtherRect)
            root.offsetDescendantRectToMyCoords(focusable, self.mOtherRect)
            if self.isBetterCandidate(direction, focused_rect, self.mOtherRect, best):
                best.set(self.mOtherRect)
                closest = focusable
        return closest

    def isBetterCandidate(self, direction, source, first, second):
        if not self.isCandidate(source, first, direction):
            return False
        if not self.isCandidate(source, second, direction):
            return True
        if self.beamBeats(direction, source, first, second):
            return True
        if self.beamBeats(direction, source, second, first):
            return False
        return (FocusFinder.getWeightedDistanceFor(_major_axis_distance(direction, source, first), _minor_axis_distance(direction, source, first))
                < FocusFinder.getWeightedDistanceFor(_major_axis_distance(direction, source, second), _minor_axis_distance(direction, source, second)))

    def beamBeats(self, direction, source, first, second):
        first_in = self.beamsOverlap(direction, source, first)
        second_in = self.beamsOverlap(direction, source, second)
        if second_in or not first_in:
            return False
        if not self.isToDirectionOf(direction, source, second):
            return True
        if direction in (View.FOCUS_LEFT, View.FOCUS_RIGHT):
            return True
        return _major_axis_distance(direction, source, first) < max(1, _major_axis_distance_to_far_edge_raw(direction, source, second))

    @staticmethod
    def getWeightedDistanceFor(major, minor):
        return 13 * major * major + minor * minor

    def isCandidate(self, source, destination, direction):
        if direction == View.FOCUS_LEFT:
            return (source.right > destination.right or source.left >= destination.right) and source.left > destination.left
        if direction == View.FOCUS_RIGHT:
            return (source.left < destination.left or source.right <= destination.left) and source.right < destination.right
        if direction == View.FOCUS_UP:
            return (source.bottom > destination.bottom or source.top >= destination.bottom) and source.top > destination.top
        if direction == View.FOCUS_DOWN:
            return (source.top < destination.top or source.bottom <= destination.top) and source.bottom < destination.bottom
        raise _exc('java.lang.IllegalArgumentException', 'direction must be one of {FOCUS_UP, FOCUS_DOWN, FOCUS_LEFT, FOCUS_RIGHT}.')

    def beamsOverlap(self, direction, first, second):
        if direction in (View.FOCUS_LEFT, View.FOCUS_RIGHT):
            return second.bottom > first.top and second.top < first.bottom
        if direction in (View.FOCUS_UP, View.FOCUS_DOWN):
            return second.right > first.left and second.left < first.right
        raise _exc('java.lang.IllegalArgumentException', 'direction must be one of {FOCUS_UP, FOCUS_DOWN, FOCUS_LEFT, FOCUS_RIGHT}.')

    def isToDirectionOf(self, direction, source, destination):
        if direction == View.FOCUS_LEFT:
            return source.left >= destination.right
        if direction == View.FOCUS_RIGHT:
            return source.right <= destination.left
        if direction == View.FOCUS_UP:
            return source.top >= destination.bottom
        if direction == View.FOCUS_DOWN:
            return source.bottom <= destination.top
        raise _exc('java.lang.IllegalArgumentException', 'direction must be one of {FOCUS_UP, FOCUS_DOWN, FOCUS_LEFT, FOCUS_RIGHT}.')

    @staticmethod
    def sort(views, start, end, root, is_rtl):
        count = end - start
        if count < 2:
            return
        rects = {}
        for index in range(start, end):
            rect = Rect()
            views[index].getDrawingRect(rect)
            root.offsetDescendantRectToMyCoords(views[index], rect)
            rects[id(views[index])] = rect
        multiplier = -1 if is_rtl else 1

        def tops(first, second):
            if first is second:
                return 0
            a, b = rects[id(first)], rects[id(second)]
            result = a.top - b.top
            return a.bottom - b.bottom if result == 0 else result

        def sides(first, second):
            if first is second:
                return 0
            a, b = rects[id(first)], rects[id(second)]
            result = a.left - b.left
            return multiplier * (a.right - b.right if result == 0 else result)
        views[start:count] = sorted(views[start:count], key=functools.cmp_to_key(tops))
        sweep_bottom = rects[id(views[start])].bottom
        row_start = start
        sweep = start + 1
        while sweep < end:
            current = rects[id(views[sweep])]
            if current.top >= sweep_bottom:
                if sweep - row_start > 1:
                    views[row_start:sweep] = sorted(views[row_start:sweep], key=functools.cmp_to_key(sides))
                sweep_bottom = current.bottom
                row_start = sweep
            else:
                sweep_bottom = max(sweep_bottom, current.bottom)
            sweep += 1
        if sweep - row_start > 1:
            views[row_start:sweep] = sorted(views[row_start:sweep], key=functools.cmp_to_key(sides))


def _set_focus_bottom_right(root, rect):
    bottom = root.getScrollY() + root.getHeight()
    right = root.getScrollX() + root.getWidth()
    rect.set(right, bottom, right, bottom)


def _set_focus_top_left(root, rect):
    top = root.getScrollY()
    left = root.getScrollX()
    rect.set(left, top, left, top)


def _major_axis_distance(direction, source, destination):
    return max(0, _major_axis_distance_raw(direction, source, destination))


def _major_axis_distance_raw(direction, source, destination):
    if direction == View.FOCUS_LEFT:
        return source.left - destination.right
    if direction == View.FOCUS_RIGHT:
        return destination.left - source.right
    if direction == View.FOCUS_UP:
        return source.top - destination.bottom
    if direction == View.FOCUS_DOWN:
        return destination.top - source.bottom
    raise _exc('java.lang.IllegalArgumentException', 'direction must be one of {FOCUS_UP, FOCUS_DOWN, FOCUS_LEFT, FOCUS_RIGHT}.')


def _major_axis_distance_to_far_edge_raw(direction, source, destination):
    if direction == View.FOCUS_LEFT:
        return source.left - destination.left
    if direction == View.FOCUS_RIGHT:
        return destination.right - source.right
    if direction == View.FOCUS_UP:
        return source.top - destination.top
    if direction == View.FOCUS_DOWN:
        return destination.bottom - source.bottom
    raise _exc('java.lang.IllegalArgumentException', 'direction must be one of {FOCUS_UP, FOCUS_DOWN, FOCUS_LEFT, FOCUS_RIGHT}.')


def _minor_axis_distance(direction, source, destination):
    if direction in (View.FOCUS_LEFT, View.FOCUS_RIGHT):
        return abs((source.top + _half(source.height())) - (destination.top + _half(destination.height())))
    if direction in (View.FOCUS_UP, View.FOCUS_DOWN):
        return abs((source.left + _half(source.width())) - (destination.left + _half(destination.width())))
    raise _exc('java.lang.IllegalArgumentException', 'direction must be one of {FOCUS_UP, FOCUS_DOWN, FOCUS_LEFT, FOCUS_RIGHT}.')


def _half(value):
    return int(value / 2)


def _find_user_set_next_focus(view, root, direction):
    identifier = {View.FOCUS_LEFT: view.mNextFocusLeftId, View.FOCUS_RIGHT: view.mNextFocusRightId, View.FOCUS_UP: view.mNextFocusUpId,
                  View.FOCUS_DOWN: view.mNextFocusDownId, View.FOCUS_FORWARD: view.mNextFocusForwardId}.get(direction)
    if direction == View.FOCUS_BACKWARD:
        if view.mID == View.NO_ID:
            return None
        start = view
        return root.findViewByPredicateInsideOut(view, lambda candidate: _find_inside_out(root, candidate, candidate.mNextFocusForwardId) is start)
    if identifier is None or identifier == View.NO_ID:
        return None
    return _find_inside_out(root, view, identifier)


def _find_inside_out(root, start, identifier):
    result = root.findViewByPredicateInsideOut(start, lambda candidate: candidate.mID == identifier)
    if result is None:
        jvm.find_class('android.util.Log')._python_class.w(View.VIEW_LOG_TAG, "couldn't find view with id %d" % identifier)
    return result


def _sort_user_specified(focusables, root):
    ordinal = {id(view): index for index, view in enumerate(focusables)}
    next_foci = {}
    connected = set()
    for view in reversed(focusables):
        following = _find_user_set_next_focus(view, root, View.FOCUS_FORWARD) if view.mNextFocusForwardId not in (0, View.NO_ID) else None
        if following is not None and id(following) in ordinal:
            next_foci[id(view)] = following
            connected.add(id(following))
    heads = {}
    for view in reversed(focusables):
        if id(view) in next_foci and id(view) not in connected:
            head = view
            current = head
            while current is not None:
                other = heads.get(id(current))
                if other is not None:
                    if other is head:
                        break
                    current = head
                    head = other
                heads[id(current)] = head
                current = next_foci.get(id(current))

    def compare(first, second):
        if first is second:
            return 0
        first_head = heads.get(id(first))
        second_head = heads.get(id(second))
        if first_head is second_head and first_head is not None:
            if first is first_head:
                return -1
            if second is first_head:
                return 1
            return -1 if id(first) in next_foci else 1
        involves = False
        if first_head is not None:
            first = first_head
            involves = True
        if second_head is not None:
            second = second_head
            involves = True
        if involves:
            return -1 if ordinal[id(first)] < ordinal[id(second)] else 1
        return 0
    focusables.sort(key=functools.cmp_to_key(compare))


