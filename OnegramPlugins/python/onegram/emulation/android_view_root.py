import math
import threading
import time
import weakref

from onegram import jcollections, jvm
from onegram.emulation import java_lang
from onegram.emulation.android_graphics_geometry import Matrix
from onegram.emulation.android_graphics_rect import PixelFormat, Rect, RectF
from onegram.emulation.android_graphics_rendernode import RenderNode, immediate_canvas
from onegram.emulation.android_os import Handler, Looper, Parcelable
from onegram.emulation.android_os_parcel import Parcel
from onegram.emulation.android_view_choreographer import Choreographer
from onegram.emulation.android_view_config import Gravity, MeasureSpec, SoundEffectConstants
from onegram.emulation.android_view_group import FocusFinder, LayoutParams as GroupLayoutParams, ViewGroup
from onegram.emulation.android_view_input import InputDevice, KeyEvent, MotionEvent, abstract
from onegram.emulation.android_view_insets import WindowInsets, from_host
from onegram.emulation.android_view_view import AttachInfo, HandlerActionQueue, View, ViewManager, ViewParent
from onegram.emulation.java_lang_core import Runnable, float32, float_string
from onegram.jvm import JavaObject, java_class, java_interface


def _exc(name, message=None):
    return jcollections._exc(name, message)


class HeadlessWindowHost(object):
    def __init__(self, width, height, density=2.0, insets=None, auto_frames=True, refresh_rate=60.0, compositor=None):
        self._size = (int(width), int(height))
        self.compositor = compositor
        self._density = float(density)
        self._insets = dict(insets or {})
        self._auto_frames = bool(auto_frames)
        self._interval = 1.0 / float(refresh_rate)
        self._lock = threading.Lock()
        self._timer = None
        self.root = None
        self.frame_requests = 0
        self.presented = []
        self.bitmap = None
        self.frame = None
        self.keyboard_view = None
        self.keyboard_visible = False
        self.haptics = []
        self.sounds = []
        self.keep_screen_on = False
        self.destroyed = False

    def size(self):
        return self._size

    def density(self):
        return self._density

    def set_size(self, width, height):
        self._size = (int(width), int(height))
        if self.root is not None:
            self.root.size_changed()

    def set_insets(self, insets):
        self._insets = dict(insets)
        if self.root is not None:
            self.root.insets_changed()

    def request_frame(self):
        with self._lock:
            self.frame_requests += 1
            if not self._auto_frames or self._timer is not None or self.destroyed:
                return
            self._timer = threading.Timer(self._interval, self._tick)
            self._timer.daemon = True
            self._timer.start()

    def _tick(self):
        with self._lock:
            self._timer = None
            root = self.root
        if root is not None:
            root.do_frame(time.monotonic_ns())

    def create_renderer(self, view_root):
        if self.compositor is None:
            return ThreadedRenderer(view_root)
        from onegram.emulation.android_view_renderer import LayerRenderer
        return LayerRenderer(view_root, self.compositor)

    def present(self, bitmap, dirty):
        self.bitmap = self.compositor.composite() if bitmap is None and self.compositor is not None else bitmap
        self.presented.append(tuple(dirty))

    def layout_window(self, left, top, right, bottom):
        self.frame = (left, top, right, bottom)

    def show_keyboard(self, view):
        self.keyboard_view = view
        self.keyboard_visible = True

    def hide_keyboard(self):
        self.keyboard_view = None
        self.keyboard_visible = False

    def perform_haptic(self, feedback):
        self.haptics.append(int(feedback))
        return True

    def play_sound_effect(self, effect):
        self.sounds.append(int(effect))

    def window_insets(self):
        return dict(self._insets)

    def set_keep_screen_on(self, keep_screen_on):
        self.keep_screen_on = bool(keep_screen_on)

    def destroy(self):
        with self._lock:
            self.destroyed = True
            if self._timer is not None:
                self._timer.cancel()
                self._timer = None
        self.root = None


class _MatrixTracker(object):
    def __init__(self, matrix, walker):
        self._stack = [Matrix(matrix)]
        self._walker = walker

    def _top(self):
        return self._stack[-1]

    def save(self, *arguments):
        self._stack.append(Matrix(self._stack[-1]))
        return len(self._stack) - 1

    saveLayer = save
    saveLayerAlpha = save

    def restore(self):
        if len(self._stack) > 1:
            self._stack.pop()

    def restoreToCount(self, count):
        while len(self._stack) > max(1, int(count)):
            self._stack.pop()

    def translate(self, dx, dy):
        self._top().preTranslate(float(dx), float(dy))

    def scale(self, *arguments):
        self._top().preScale(*(float(value) for value in arguments))

    def rotate(self, *arguments):
        self._top().preRotate(*(float(value) for value in arguments))

    def skew(self, sx, sy):
        self._top().preSkew(float(sx), float(sy))

    def concat(self, matrix):
        if matrix is not None:
            self._top().preConcat(matrix)

    def setMatrix(self, matrix):
        if matrix is None:
            self._top().reset()
        else:
            self._top().set(matrix)

    def drawRenderNode(self, node):
        self._walker(node, self._top())

    def __getattr__(self, name):
        return _ignore


def _ignore(*arguments):
    return None


def _bounds(matrix, width, height):
    rect = RectF(0.0, 0.0, float(width), float(height))
    matrix.mapRect(rect)
    return (int(math.floor(rect.left)), int(math.floor(rect.top)), int(math.ceil(rect.right)), int(math.ceil(rect.bottom)))


class ThreadedRenderer(object):
    def __init__(self, view_root):
        self._view_root = weakref.ref(view_root)
        self.mRootNode = RenderNode('RootRenderNode')
        self.mRootNodeNeedsUpdate = True
        self.mWidth = 0
        self.mHeight = 0
        self.mBitmap = None
        self._changed = set()
        self._entries = {}
        self._full = True

    def isEnabled(self):
        return True

    def getWidth(self):
        return self.mWidth

    def getHeight(self):
        return self.mHeight

    def setup(self, width, height):
        from onegram.emulation.android_graphics_bitmap import Bitmap, Config
        if width != self.mWidth or height != self.mHeight or self.mBitmap is None:
            self.mWidth = int(width)
            self.mHeight = int(height)
            self.mBitmap = Bitmap.createBitmap(max(1, self.mWidth), max(1, self.mHeight), Config.ARGB_8888) if width > 0 and height > 0 else None
            self._entries = {}
            self._full = True
            self.mRootNodeNeedsUpdate = True

    def invalidateRoot(self):
        self.mRootNodeNeedsUpdate = True

    def note_recorded(self, node):
        self._changed.add(id(node))

    def note_property_change(self, node):
        self._changed.add(id(node))

    def destroyHardwareResources(self, view):
        view.destroyHardwareResources()
        self.mRootNode.discardDisplayList()
        self.mRootNodeNeedsUpdate = True

    def destroy(self):
        self.mRootNode.discardDisplayList()
        self.mBitmap = None
        self._entries = {}

    def _update_root_display_list(self, view):
        view.mPrivateFlags |= View.PFLAG_DRAWN
        view.mRecreateDisplayList = (view.mPrivateFlags & View.PFLAG_INVALIDATED) == View.PFLAG_INVALIDATED
        view.mPrivateFlags &= ~View.PFLAG_INVALIDATED
        view.updateDisplayListIfDirty()
        view.mRecreateDisplayList = False
        if self.mRootNodeNeedsUpdate or not self.mRootNode.hasDisplayList():
            self.mRootNode.setPosition(0, 0, self.mWidth, self.mHeight)
            canvas = self.mRootNode.beginRecording(self.mWidth, self.mHeight)
            try:
                save = canvas.save()
                canvas.enableZ()
                canvas.drawRenderNode(view.updateDisplayListIfDirty())
                canvas.disableZ()
                canvas.restoreToCount(save)
                self.mRootNodeNeedsUpdate = False
            finally:
                self.mRootNode.endRecording()
            self._changed.add(id(self.mRootNode))

    def _compute_damage(self):
        entries = {}
        damage = [None]
        changed = self._changed
        previous = self._entries
        width, height = self.mWidth, self.mHeight

        def add(box):
            left, top, right, bottom = max(0, box[0]), max(0, box[1]), min(width, box[2]), min(height, box[3])
            if left >= right or top >= bottom:
                return
            current = damage[0]
            damage[0] = (left, top, right, bottom) if current is None else (min(current[0], left), min(current[1], top), max(current[2], right), max(current[3], bottom))

        def walk(node, parent_matrix):
            if not node.hasDisplayList():
                return
            local = Matrix(parent_matrix)
            local.preTranslate(float(node.getLeft()), float(node.getTop()))
            animation = node.getAnimationMatrix()
            if animation is not None:
                local.preConcat(animation)
            transform = Matrix()
            node.getMatrix(transform)
            local.preConcat(transform)
            box = _bounds(local, node.getWidth(), node.getHeight())
            signature = (box, tuple(_values(local)), float(node.getAlpha()), bool(node.getClipToBounds()), bool(node.getClipToOutline()))
            key = id(node)
            old = previous.get(key)
            entries[key] = signature
            if old is None or old != signature or key in changed:
                add(box)
                if old is not None:
                    add(old[0])
            node.replay(_MatrixTracker(local, walk))
        walk(self.mRootNode, Matrix())
        for key, old in previous.items():
            if key not in entries:
                add(old[0])
        self._entries = entries
        self._changed = set()
        if self._full:
            self._full = False
            return (0, 0, width, height)
        return damage[0]

    def draw(self, view, attach_info, view_root):
        self._update_root_display_list(view)
        if self.mBitmap is None:
            return
        damage = self._compute_damage()
        if damage is None:
            return
        from onegram.emulation.android_graphics_color import BlendMode
        canvas = immediate_canvas(self.mBitmap)
        save = canvas.save()
        canvas.clipRect(float(damage[0]), float(damage[1]), float(damage[2]), float(damage[3]))
        canvas.drawColor(0, BlendMode.CLEAR)
        canvas.drawRenderNode(self.mRootNode)
        canvas.restoreToCount(save)
        view_root._present(self.mBitmap, damage)


def _values(matrix):
    values = jvm.array_type('float')([0.0] * 9)
    matrix.getValues(values)
    return [float(value) for value in values]


class _TraversalRunnable(Runnable):
    def __init__(self, root):
        self._root = root

    def run(self):
        self._root.doTraversal()


class _ConsumeBatchedInputRunnable(Runnable):
    def __init__(self, root):
        self._root = root

    def run(self):
        self._root._consume_batched_input()


class _InvalidateOnAnimationRunnable(Runnable):
    def __init__(self, root):
        self._root = root
        self.mPosted = False
        self.mViews = []
        self.mViewRects = []

    def addView(self, view):
        self.mViews.append(view)
        self._post_if_needed()

    def addViewRect(self, info):
        self.mViewRects.append(info)
        self._post_if_needed()

    def removeView(self, view):
        self.mViews = [item for item in self.mViews if item is not view]
        kept = []
        for info in self.mViewRects:
            if info.target is view:
                info.recycle()
            else:
                kept.append(info)
        self.mViewRects = kept
        if self.mPosted and not self.mViews and not self.mViewRects:
            self._root.mChoreographer.removeCallbacks(Choreographer.CALLBACK_ANIMATION, self, None)
            self.mPosted = False

    def run(self):
        self.mPosted = False
        views, rects = self.mViews, self.mViewRects
        self.mViews, self.mViewRects = [], []
        for view in views:
            view.invalidate()
        for info in rects:
            info.target.invalidate(info.left, info.top, info.right, info.bottom)
            info.recycle()

    def _post_if_needed(self):
        if not self.mPosted:
            self._root.mChoreographer.postCallback(Choreographer.CALLBACK_ANIMATION, self, None)
            self.mPosted = True


class _VsyncSource(object):
    def __init__(self, root):
        self._root = weakref.ref(root)

    def request_vsync(self):
        root = self._root()
        if root is not None and root.mHost is not None:
            root.mHost.request_frame()


class _ViewRootHandler(Handler):
    MSG_INVALIDATE = 1
    MSG_INVALIDATE_RECT = 2
    MSG_DIE = 3
    MSG_WINDOW_FOCUS_CHANGED = 6
    MSG_DISPATCH_INPUT_EVENT = 7
    MSG_RESIZED = 4
    MSG_INSETS_CHANGED = 30
    MSG_VISIBILITY = 5

    def __init__(self, looper, root):
        Handler.__init__(self, looper)
        self._root = weakref.ref(root)

    def handleMessage(self, message):
        root = self._root()
        if root is None:
            return
        what = message.what
        if what == _ViewRootHandler.MSG_INVALIDATE:
            message.obj.invalidate()
        elif what == _ViewRootHandler.MSG_INVALIDATE_RECT:
            info = message.obj
            info.target.invalidate(info.left, info.top, info.right, info.bottom)
            info.recycle()
        elif what == _ViewRootHandler.MSG_DIE:
            root._do_die()
        elif what == _ViewRootHandler.MSG_WINDOW_FOCUS_CHANGED:
            root._handle_window_focus_changed(bool(message.arg1))
        elif what == _ViewRootHandler.MSG_DISPATCH_INPUT_EVENT:
            root._enqueue_on_thread(message.obj)
        elif what == _ViewRootHandler.MSG_RESIZED:
            root._handle_resized()
        elif what == _ViewRootHandler.MSG_INSETS_CHANGED:
            root._handle_insets_changed()
        elif what == _ViewRootHandler.MSG_VISIBILITY:
            root._handle_app_visibility(bool(message.arg1))


_run_queues = threading.local()


def _run_queue():
    queue = getattr(_run_queues, 'queue', None)
    if queue is None:
        queue = HandlerActionQueue()
        _run_queues.queue = queue
    return queue


_INSET_NAMES = (('status_bars', 1 << 0), ('navigation_bars', 1 << 1), ('caption_bar', 1 << 2), ('ime', 1 << 3), ('system_gestures', 1 << 4),
                ('mandatory_system_gestures', 1 << 5), ('tappable_element', 1 << 6))


@java_class('android.view.ViewRootImpl')
class ViewRootImpl(ViewParent):
    def __init__(self, context, display):
        looper = Looper.myLooper()
        if looper is None:
            raise _exc('java.lang.RuntimeException', "Can't create handler inside thread " + threading.current_thread().name + ' that has not called Looper.prepare()')
        self.mContext = context
        self.mDisplay = display
        self.mThread = threading.current_thread()
        self.mHandler = _ViewRootHandler(looper, self)
        self.mChoreographer = Choreographer.getInstance()
        self.mAttachInfo = AttachInfo(display, self, self.mHandler, self, context)
        self.mWindowAttributes = WindowManager.LayoutParams()
        self.mView = None
        self.mHost = None
        self.mAdded = False
        self.mFirst = True
        self.mDirty = Rect()
        self.mWinFrame = Rect()
        self.mTempRect = Rect()
        self.mWidth = -1
        self.mHeight = -1
        self.mMeasuredWidth = 0
        self.mMeasuredHeight = 0
        self.mCurScrollY = 0
        self.mScrollY = 0
        self.mLayoutRequested = False
        self.mTraversalScheduled = False
        self.mTraversalBarrier = 0
        self.mTraversalRunnable = _TraversalRunnable(self)
        self.mConsumeBatchedInputRunnable = _ConsumeBatchedInputRunnable(self)
        self.mConsumeBatchedInputScheduled = False
        self.mPendingMove = None
        self.mInvalidateOnAnimationRunnable = _InvalidateOnAnimationRunnable(self)
        self.mWillDrawSoon = False
        self.mIsInTraversal = False
        self.mInLayout = False
        self.mHandlingLayoutInLayoutRequest = False
        self.mLayoutRequesters = []
        self.mFullRedrawNeeded = False
        self.mIsAnimating = False
        self.mIsDrawing = False
        self.mApplyInsetsRequested = False
        self.mWindowAttributesChanged = False
        self.mForceNextWindowRelayout = False
        self.mViewVisibility = View.GONE
        self.mAppVisible = True
        self.mAppVisibilityChanged = False
        self.mStopped = False
        self.mAddedTouchMode = True
        self.mLastWindowInsets = None
        self.mPendingTransitions = None
        self.mViewLayoutDirectionInitial = View.LAYOUT_DIRECTION_INHERIT
        self.mKeyboardView = None
        self.mVsyncSource = _VsyncSource(self)
        self.mRemoved = False
        self.mSoftwareBitmap = None

    def setView(self, view, attrs, panel_parent_view=None):
        if self.mView is not None:
            return
        self.mView = view
        self.mViewLayoutDirectionInitial = view.getRawLayoutDirection()
        self.mWindowAttributes.copyFrom(attrs)
        if self.mWindowAttributes.packageName is None:
            self.mWindowAttributes.packageName = self.mContext.getPackageName() if self.mContext is not None else None
        attrs = self.mWindowAttributes
        self.mAttachInfo.mRootView = view
        self.mAttachInfo.mScalingRequired = False
        self.mAttachInfo.mApplicationScale = float32(1.0)
        if panel_parent_view is not None:
            self.mAttachInfo.mPanelParentWindowToken = panel_parent_view.getApplicationWindowToken()
        self.mAdded = True
        self.requestLayout()
        try:
            self.mHost = WindowManagerGlobal.getInstance()._create_host(self, attrs)
        except BaseException:
            self.mAttachInfo.mRootView = None
            self.mAdded = False
            self.mView = None
            self.unscheduleTraversals()
            raise
        if (attrs.flags & WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED) != 0:
            self.mAttachInfo.mThreadedRenderer = self.mHost.create_renderer(self)
            self.mAttachInfo.mHardwareAccelerated = True
            self.mAttachInfo.mHardwareAccelerationRequested = True
        self.mChoreographer.add_vsync_source(self.mVsyncSource)
        view.assignParent(self)
        self.mAddedTouchMode = True

    def checkThread(self):
        if self.mThread is not threading.current_thread():
            raise _exc('android.view.ViewRootImpl$CalledFromWrongThreadException', 'Only the original thread that created a view hierarchy can touch its views.')

    def getView(self):
        return self.mView

    def getHost(self):
        return self.mHost

    def getParent(self):
        return None

    def isLayoutRequested(self):
        return self.mLayoutRequested

    def requestLayout(self):
        if not self.mHandlingLayoutInLayoutRequest:
            self.checkThread()
            self.mLayoutRequested = True
            self.scheduleTraversals()

    def isInLayout(self):
        return self.mInLayout

    def requestLayoutDuringLayout(self, view):
        if view.mParent is None or view.mAttachInfo is None:
            return True
        if not any(item is view for item in self.mLayoutRequesters):
            self.mLayoutRequesters.append(view)
        return not self.mHandlingLayoutInLayoutRequest

    def onDescendantInvalidated(self, child, descendant):
        if (descendant.mPrivateFlags & View.PFLAG_DRAW_ANIMATION) != 0:
            self.mIsAnimating = True
        self.invalidate()

    def invalidate(self):
        self.mDirty.set(0, 0, self.mWidth, self.mHeight)
        if not self.mWillDrawSoon:
            self.scheduleTraversals()

    def invalidateChild(self, child, dirty):
        self.invalidateChildInParent(None, dirty)

    def invalidateChildInParent(self, location, dirty):
        self.checkThread()
        if dirty is None:
            self.invalidate()
            return None
        if dirty.isEmpty() and not self.mIsAnimating:
            return None
        if self.mCurScrollY != 0:
            self.mTempRect.set(dirty)
            dirty = self.mTempRect
            dirty.offset(0, -self.mCurScrollY)
        local = self.mDirty
        local.union(dirty.left, dirty.top, dirty.right, dirty.bottom)
        intersected = local.intersect(0, 0, self.mWidth, self.mHeight)
        if not intersected:
            local.setEmpty()
        if not self.mWillDrawSoon and (intersected or self.mIsAnimating):
            self.scheduleTraversals()
        return None

    def requestTransparentRegion(self, child):
        self.checkThread()
        if self.mView is not child:
            return
        if (self.mView.mPrivateFlags & View.PFLAG_REQUEST_TRANSPARENT_REGIONS) == 0:
            self.mView.mPrivateFlags |= View.PFLAG_REQUEST_TRANSPARENT_REGIONS
            self.mWindowAttributesChanged = True
        self.requestLayout()

    def requestChildFocus(self, child, focused):
        self.checkThread()
        self.scheduleTraversals()

    def clearChildFocus(self, child):
        self.checkThread()
        self.scheduleTraversals()

    def recomputeViewAttributes(self, child):
        self.checkThread()
        if self.mView is child:
            self.mAttachInfo.mRecomputeGlobalAttributes = True
            if not self.mWillDrawSoon:
                self.scheduleTraversals()

    def getChildVisibleRect(self, child, rect, offset):
        if child is not self.mView:
            raise _exc('java.lang.RuntimeException', 'child is not mine, honest!')
        return rect.intersect(0, 0, self.mWidth, self.mHeight)

    def focusSearch(self, focused, direction):
        self.checkThread()
        if not isinstance(self.mView, ViewGroup):
            return None
        return FocusFinder.getInstance().findNextFocus(self.mView, focused, direction)

    def keyboardNavigationClusterSearch(self, current_cluster, direction):
        return None

    def bringChildToFront(self, child):
        return None

    def focusableViewAvailable(self, view):
        self.checkThread()
        if self.mView is not None:
            if not self.mView.hasFocus():
                if View.sAlwaysAssignFocus or not self.mAttachInfo.mInTouchMode:
                    view.requestFocus()
            else:
                focused = self.mView.findFocus()
                if isinstance(focused, ViewGroup) and focused.getDescendantFocusability() == ViewGroup.FOCUS_AFTER_DESCENDANTS \
                        and ViewRootImpl.isViewDescendantOf(view, focused):
                    view.requestFocus()

    @staticmethod
    def isViewDescendantOf(child, parent):
        if child is parent:
            return True
        ancestor = child.getParent()
        return isinstance(ancestor, View) and ViewRootImpl.isViewDescendantOf(ancestor, parent)

    def showContextMenuForChild(self, original_view, *coordinates):
        return False

    def createContextMenu(self, menu):
        return None

    def startActionModeForChild(self, original_view, callback, *mode_type):
        return None

    def childDrawableStateChanged(self, child):
        return None

    def requestDisallowInterceptTouchEvent(self, disallow_intercept):
        return None

    def requestChildRectangleOnScreen(self, child, rectangle, immediate):
        return False

    def requestSendAccessibilityEvent(self, child, event):
        return False

    def childHasTransientStateChanged(self, child, has_transient_state):
        return None

    def requestFitSystemWindows(self):
        self.checkThread()
        self.mApplyInsetsRequested = True
        self.scheduleTraversals()

    def getParentForAccessibility(self):
        return None

    def notifySubtreeAccessibilityStateChanged(self, child, source, change_type):
        return None

    def canResolveLayoutDirection(self):
        return True

    def isLayoutDirectionResolved(self):
        return True

    def getLayoutDirection(self):
        return View.LAYOUT_DIRECTION_RESOLVED_DEFAULT

    def canResolveTextDirection(self):
        return True

    def isTextDirectionResolved(self):
        return True

    def getTextDirection(self):
        return View.TEXT_DIRECTION_RESOLVED_DEFAULT

    def canResolveTextAlignment(self):
        return True

    def isTextAlignmentResolved(self):
        return True

    def getTextAlignment(self):
        return View.TEXT_ALIGNMENT_RESOLVED_DEFAULT

    def onStartNestedScroll(self, child, target, axes):
        return False

    def onNestedScrollAccepted(self, child, target, axes):
        return None

    def onStopNestedScroll(self, target):
        return None

    def onNestedScroll(self, target, dx_consumed, dy_consumed, dx_unconsumed, dy_unconsumed):
        return None

    def onNestedPreScroll(self, target, dx, dy, consumed):
        return None

    def onNestedFling(self, target, velocity_x, velocity_y, consumed):
        return False

    def onNestedPreFling(self, target, velocity_x, velocity_y):
        return False

    def onNestedPrePerformAccessibilityAction(self, target, action, arguments):
        return False

    def onDescendantUnbufferedRequested(self):
        return None

    def requestTransitionStart(self, transition):
        if self.mPendingTransitions is None:
            self.mPendingTransitions = []
        if not any(item is transition for item in self.mPendingTransitions):
            self.mPendingTransitions.append(transition)

    def transformMatrixToGlobal(self, matrix):
        matrix.preTranslate(float(self.mAttachInfo.mWindowLeft), float(self.mAttachInfo.mWindowTop))

    def transformMatrixToLocal(self, matrix):
        matrix.postTranslate(float(-self.mAttachInfo.mWindowLeft), float(-self.mAttachInfo.mWindowTop))

    def scheduleTraversals(self):
        if not self.mTraversalScheduled:
            self.mTraversalScheduled = True
            self.mTraversalBarrier = self.mHandler.getLooper().getQueue().postSyncBarrier()
            self.mChoreographer.postCallback(Choreographer.CALLBACK_TRAVERSAL, self.mTraversalRunnable, None)

    def unscheduleTraversals(self):
        if self.mTraversalScheduled:
            self.mTraversalScheduled = False
            self.mHandler.getLooper().getQueue().removeSyncBarrier(self.mTraversalBarrier)
            self.mChoreographer.removeCallbacks(Choreographer.CALLBACK_TRAVERSAL, self.mTraversalRunnable, None)

    def doTraversal(self):
        if self.mTraversalScheduled:
            self.mTraversalScheduled = False
            self.mHandler.getLooper().getQueue().removeSyncBarrier(self.mTraversalBarrier)
            self._perform_traversals()

    def do_frame(self, frame_time_nanos):
        self.mChoreographer.on_vsync(int(frame_time_nanos))

    def _get_host_visibility(self):
        return self.mView.getVisibility() if self.mAppVisible else View.GONE

    def _display_size(self):
        width, height = self.mHost.size()
        return int(width), int(height)

    def _host_insets(self):
        data = self.mHost.window_insets()
        return data if data is not None else {}

    def _fit_parent_frame(self, attrs):
        width, height = self._display_size()
        frame = Rect(0, 0, width, height)
        flags = attrs.flags
        if (flags & (WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS)) != 0:
            return frame
        types = attrs.getFitInsetsTypes()
        sides = attrs.getFitInsetsSides()
        data = self._host_insets()
        left = top = right = bottom = 0
        for name, mask in _INSET_NAMES:
            value = data.get(name)
            if value is None or (types & mask) == 0:
                continue
            if mask == (1 << 3) and not attrs.isFitInsetsIgnoringVisibility() and not data.get('ime_visible', any(value)):
                continue
            left, top, right, bottom = max(left, value[0]), max(top, value[1]), max(right, value[2]), max(bottom, value[3])
        frame.set(frame.left + (left if sides & 1 else 0), frame.top + (top if sides & 2 else 0), frame.right - (right if sides & 4 else 0),
                  frame.bottom - (bottom if sides & 8 else 0))
        return frame

    def _relayout_window(self, attrs, requested_width, requested_height):
        parent = self._fit_parent_frame(attrs)
        width = parent.width() if attrs.width == GroupLayoutParams.MATCH_PARENT else (requested_width if attrs.width == GroupLayoutParams.WRAP_CONTENT else attrs.width)
        height = parent.height() if attrs.height == GroupLayoutParams.MATCH_PARENT else (requested_height if attrs.height == GroupLayoutParams.WRAP_CONTENT else attrs.height)
        width = min(width, parent.width())
        height = min(height, parent.height())
        frame = Rect()
        Gravity.apply(attrs.gravity, width, height, parent, int(attrs.x + attrs.horizontalMargin * parent.width()),
                      int(attrs.y + attrs.verticalMargin * parent.height()), frame)
        Gravity.applyDisplay(attrs.gravity, parent, frame)
        self.mWinFrame.set(frame)
        self.mHost.layout_window(frame.left, frame.top, frame.right, frame.bottom)
        self.mHost.set_keep_screen_on(self.mAttachInfo.mKeepScreenOn or (attrs.flags & WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) != 0)

    def getWindowInsets(self, force_construct=False):
        if self.mLastWindowInsets is None or force_construct:
            width, height = self._display_size()
            frame = self.mWinFrame
            data = {}
            for name, value in self._host_insets().items():
                if isinstance(value, (tuple, list)) and len(value) == 4:
                    data[name] = (max(0, value[0] - frame.left), max(0, value[1] - frame.top), max(0, value[2] - (width - frame.right)),
                                  max(0, value[3] - (height - frame.bottom)))
                else:
                    data[name] = value
            self.mLastWindowInsets = from_host(data)
            self.mAttachInfo.mContentInsets.set(self.mLastWindowInsets.getSystemWindowInsets().toRect())
            self.mAttachInfo.mStableInsets.set(self.mLastWindowInsets.getStableInsets().toRect())
        return self.mLastWindowInsets

    def dispatchApplyInsets(self, host):
        self.mApplyInsetsRequested = False
        insets = self.getWindowInsets(True)
        if self.mWindowAttributes.layoutInDisplayCutoutMode not in (WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS,
                                                                      WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES):
            insets = insets.consumeDisplayCutout()
        host.dispatchApplyWindowInsets(insets)

    def getWindowVisibleDisplayFrame(self, rect):
        width, height = self._display_size()
        insets = self.getWindowInsets(False)
        visible = insets.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.ime())
        rect.set(visible.left, visible.top, width - visible.right, height - visible.bottom)

    @staticmethod
    def _root_measure_spec(window_size, measurement):
        if measurement == GroupLayoutParams.MATCH_PARENT:
            return MeasureSpec.makeMeasureSpec(window_size, MeasureSpec.EXACTLY)
        if measurement == GroupLayoutParams.WRAP_CONTENT:
            return MeasureSpec.makeMeasureSpec(window_size, MeasureSpec.AT_MOST)
        return MeasureSpec.makeMeasureSpec(measurement, MeasureSpec.EXACTLY)

    def _measure_hierarchy(self, host, attrs, desired_width, desired_height):
        good = False
        size_may_change = False
        if attrs.width == GroupLayoutParams.WRAP_CONTENT:
            metrics = self.mContext.getResources().getDisplayMetrics()
            base = int(320 * metrics.density + 0.5)
            if base != 0 and desired_width > base:
                width_spec = ViewRootImpl._root_measure_spec(base, attrs.width)
                height_spec = ViewRootImpl._root_measure_spec(desired_height, attrs.height)
                self._perform_measure(width_spec, height_spec)
                if (host.getMeasuredWidthAndState() & View.MEASURED_STATE_TOO_SMALL) == 0:
                    good = True
                else:
                    base = (base + desired_width) // 2
                    width_spec = ViewRootImpl._root_measure_spec(base, attrs.width)
                    self._perform_measure(width_spec, height_spec)
                    if (host.getMeasuredWidthAndState() & View.MEASURED_STATE_TOO_SMALL) == 0:
                        good = True
        if not good:
            self._perform_measure(ViewRootImpl._root_measure_spec(desired_width, attrs.width), ViewRootImpl._root_measure_spec(desired_height, attrs.height))
            if self.mWidth != host.getMeasuredWidth() or self.mHeight != host.getMeasuredHeight():
                size_may_change = True
        return size_may_change

    def _perform_measure(self, width_spec, height_spec):
        if self.mView is None:
            return
        self.mView.measure(width_spec, height_spec)
        self.mMeasuredWidth = self.mView.getMeasuredWidth()
        self.mMeasuredHeight = self.mView.getMeasuredHeight()

    def _perform_layout(self, attrs, desired_width, desired_height):
        self.mInLayout = True
        host = self.mView
        if host is None:
            return
        try:
            host.layout(0, 0, host.getMeasuredWidth(), host.getMeasuredHeight())
            self.mInLayout = False
            if self.mLayoutRequesters:
                valid = self._get_valid_layout_requesters(self.mLayoutRequesters, False)
                if valid is not None:
                    self.mHandlingLayoutInLayoutRequest = True
                    for view in valid:
                        jvm.find_class('android.util.Log')._python_class.w('View', 'requestLayout() improperly called by %s during layout: running second layout pass'
                                                                             % view.toString())
                        view.requestLayout()
                    self._measure_hierarchy(host, attrs, desired_width, desired_height)
                    self.mInLayout = True
                    host.layout(0, 0, host.getMeasuredWidth(), host.getMeasuredHeight())
                    self.mHandlingLayoutInLayoutRequest = False
                    valid = self._get_valid_layout_requesters(self.mLayoutRequesters, True)
                    if valid is not None:
                        _run_queue().post(_DeferredLayoutRequests(valid))
        finally:
            self.mInLayout = False

    def _get_valid_layout_requesters(self, requesters, second_requests):
        valid = None
        for view in list(requesters):
            if view is not None and view.mAttachInfo is not None and view.mParent is not None \
                    and (second_requests or (view.mPrivateFlags & View.PFLAG_FORCE_LAYOUT) == View.PFLAG_FORCE_LAYOUT):
                gone = False
                parent = view
                while parent is not None:
                    if (parent.mViewFlags & View.VISIBILITY_MASK) == View.GONE:
                        gone = True
                        break
                    parent = parent.mParent if isinstance(parent.mParent, View) else None
                if not gone:
                    if valid is None:
                        valid = []
                    valid.append(view)
        if not second_requests:
            for view in list(requesters):
                while view is not None and (view.mPrivateFlags & View.PFLAG_FORCE_LAYOUT) != 0:
                    view.mPrivateFlags &= ~View.PFLAG_FORCE_LAYOUT
                    view = view.mParent if isinstance(view.mParent, View) else None
        requesters.clear()
        return valid

    def _collect_view_attributes(self):
        info = self.mAttachInfo
        if info.mRecomputeGlobalAttributes:
            info.mRecomputeGlobalAttributes = False
            old_screen_on = info.mKeepScreenOn
            info.mKeepScreenOn = False
            info.mSystemUiVisibility = 0
            info.mHasSystemUiListeners = False
            self.mView._dispatch_collect_view_attributes(info, 0)
            info.mSystemUiVisibility &= ~info.mDisabledSystemUiVisibility
            params = self.mWindowAttributes
            info.mSystemUiVisibility |= params.subtreeSystemUiVisibility
            if info.mKeepScreenOn != old_screen_on or info.mSystemUiVisibility != params.subtreeSystemUiVisibility \
                    or info.mHasSystemUiListeners != params.hasSystemUiListeners:
                if info.mKeepScreenOn:
                    params.flags |= WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                else:
                    params.flags &= ~WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                params.subtreeSystemUiVisibility = info.mSystemUiVisibility
                params.hasSystemUiListeners = info.mHasSystemUiListeners
                return True
        return False

    def _perform_traversals(self):
        host = self.mView
        if host is None or not self.mAdded:
            return
        self.mIsInTraversal = True
        self.mWillDrawSoon = True
        window_size_may_change = False
        attrs = self.mWindowAttributes
        view_visibility = self._get_host_visibility()
        visibility_changed = not self.mFirst and (self.mViewVisibility != view_visibility or self.mAppVisibilityChanged)
        self.mAppVisibilityChanged = False
        user_visibility_changed = not self.mFirst and ((self.mViewVisibility == View.VISIBLE) != (view_visibility == View.VISIBLE))
        params = None
        frame = self.mWinFrame
        display_width, display_height = self._display_size()
        if self.mFirst:
            self.mFullRedrawNeeded = True
            self.mLayoutRequested = True
            parent = self._fit_parent_frame(attrs)
            if attrs.width == GroupLayoutParams.WRAP_CONTENT or attrs.height == GroupLayoutParams.WRAP_CONTENT:
                desired_width, desired_height = parent.width(), parent.height()
            else:
                self._relayout_window(attrs, display_width, display_height)
                desired_width, desired_height = frame.width(), frame.height()
            self.mAttachInfo.mUse32BitDrawingCache = True
            self.mAttachInfo.mWindowVisibility = view_visibility
            self.mAttachInfo.mRecomputeGlobalAttributes = False
            if self.mViewLayoutDirectionInitial == View.LAYOUT_DIRECTION_INHERIT:
                host.setLayoutDirection(View.LAYOUT_DIRECTION_LTR)
            host._dispatch_attached_to_window(self.mAttachInfo, 0)
            self.mAttachInfo.mTreeObserver.dispatchOnWindowAttachedChange(True)
            self.dispatchApplyInsets(host)
        else:
            desired_width, desired_height = frame.width(), frame.height()
            if desired_width != self.mWidth or desired_height != self.mHeight:
                self.mFullRedrawNeeded = True
                self.mLayoutRequested = True
                window_size_may_change = True
        if visibility_changed:
            self.mAttachInfo.mWindowVisibility = view_visibility
            host.dispatchWindowVisibilityChanged(view_visibility)
            self.mAttachInfo.mTreeObserver.dispatchOnWindowVisibilityChange(view_visibility)
            if user_visibility_changed:
                host._dispatch_visibility_aggregated(view_visibility == View.VISIBLE)
            if view_visibility != View.VISIBLE:
                self._destroy_hardware_resources()
        _run_queue().executeActions(self.mAttachInfo.mHandler)
        if self.mFirst:
            self.mAttachInfo.mInTouchMode = not self.mAddedTouchMode
            self._ensure_touch_mode_locally(self.mAddedTouchMode)
        layout_requested = self.mLayoutRequested and not self.mStopped
        if layout_requested:
            if not self.mFirst and (attrs.width == GroupLayoutParams.WRAP_CONTENT or attrs.height == GroupLayoutParams.WRAP_CONTENT):
                window_size_may_change = True
                parent = self._fit_parent_frame(attrs)
                desired_width, desired_height = parent.width(), parent.height()
            window_size_may_change = self._measure_hierarchy(host, attrs, desired_width, desired_height) or window_size_may_change
        if self._collect_view_attributes():
            params = attrs
        if self.mAttachInfo.mForceReportNewAttributes:
            self.mAttachInfo.mForceReportNewAttributes = False
            params = attrs
        if self.mFirst or self.mAttachInfo.mViewVisibilityChanged:
            self.mAttachInfo.mViewVisibilityChanged = False
            resize_mode = attrs.softInputMode & WindowManager.LayoutParams.SOFT_INPUT_MASK_ADJUST
            if resize_mode == WindowManager.LayoutParams.SOFT_INPUT_ADJUST_UNSPECIFIED:
                for container in self.mAttachInfo.mScrollContainers:
                    if container.isShown():
                        resize_mode = WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE
                if resize_mode == 0:
                    resize_mode = WindowManager.LayoutParams.SOFT_INPUT_ADJUST_PAN
                if (attrs.softInputMode & WindowManager.LayoutParams.SOFT_INPUT_MASK_ADJUST) != resize_mode:
                    attrs.softInputMode = (attrs.softInputMode & ~WindowManager.LayoutParams.SOFT_INPUT_MASK_ADJUST) | resize_mode
                    params = attrs
        if self.mApplyInsetsRequested:
            self.dispatchApplyInsets(host)
            if self.mLayoutRequested:
                window_size_may_change = self._measure_hierarchy(host, attrs, desired_width, desired_height) or window_size_may_change
        if layout_requested:
            self.mLayoutRequested = False
        window_should_resize = layout_requested and window_size_may_change and (
            self.mWidth != host.getMeasuredWidth() or self.mHeight != host.getMeasuredHeight()
            or (attrs.width == GroupLayoutParams.WRAP_CONTENT and frame.width() < desired_width and frame.width() != self.mWidth)
            or (attrs.height == GroupLayoutParams.WRAP_CONTENT and frame.height() < desired_height and frame.height() != self.mHeight))
        if self.mWindowAttributesChanged:
            self.mWindowAttributesChanged = False
            params = attrs
        if self.mFirst or window_should_resize or visibility_changed or params is not None or self.mForceNextWindowRelayout:
            self.mForceNextWindowRelayout = False
            insets_dispatched = False
            self._relayout_window(attrs, host.getMeasuredWidth(), host.getMeasuredHeight())
            if self.mLastWindowInsets is None or not self.mLastWindowInsets.equals(self._peek_insets()):
                self.dispatchApplyInsets(host)
                insets_dispatched = True
            self.mAttachInfo.mWindowLeft = frame.left
            self.mAttachInfo.mWindowTop = frame.top
            if self.mWidth != frame.width() or self.mHeight != frame.height():
                self.mWidth = frame.width()
                self.mHeight = frame.height()
                self.mFullRedrawNeeded = True
            renderer = self.mAttachInfo.mThreadedRenderer
            if renderer is not None:
                renderer.setup(self.mWidth, self.mHeight)
            else:
                self._setup_software_surface()
            if not self.mStopped:
                if self.mWidth != host.getMeasuredWidth() or self.mHeight != host.getMeasuredHeight() or insets_dispatched:
                    width_spec = ViewRootImpl._root_measure_spec(self.mWidth, attrs.width)
                    height_spec = ViewRootImpl._root_measure_spec(self.mHeight, attrs.height)
                    self._perform_measure(width_spec, height_spec)
                    width = host.getMeasuredWidth()
                    height = host.getMeasuredHeight()
                    again = False
                    if attrs.horizontalWeight > 0.0:
                        width += int((self.mWidth - width) * attrs.horizontalWeight)
                        width_spec = MeasureSpec.makeMeasureSpec(width, MeasureSpec.EXACTLY)
                        again = True
                    if attrs.verticalWeight > 0.0:
                        height += int((self.mHeight - height) * attrs.verticalWeight)
                        height_spec = MeasureSpec.makeMeasureSpec(height, MeasureSpec.EXACTLY)
                        again = True
                    if again:
                        self._perform_measure(width_spec, height_spec)
                    layout_requested = True
        did_layout = layout_requested and not self.mStopped
        trigger_global_layout = did_layout or self.mAttachInfo.mRecomputeGlobalAttributes
        if did_layout:
            self._perform_layout(attrs, self.mWidth, self.mHeight)
        if trigger_global_layout:
            self.mAttachInfo.mRecomputeGlobalAttributes = False
            self.mAttachInfo.mTreeObserver.dispatchOnGlobalLayout()
        if self.mFirst:
            if View.sAlwaysAssignFocus or not self.isInTouchMode():
                if self.mView is not None and not self.mView.hasFocus():
                    self.mView.restoreDefaultFocus()
            else:
                focused = self.mView.findFocus()
                if isinstance(focused, ViewGroup) and focused.getDescendantFocusability() == ViewGroup.FOCUS_AFTER_DESCENDANTS:
                    focused.restoreDefaultFocus()
        self.mFirst = False
        self.mWillDrawSoon = False
        self.mViewVisibility = view_visibility
        visible = view_visibility == View.VISIBLE
        cancel_draw = self.mAttachInfo.mTreeObserver.dispatchOnPreDraw()
        if not visible:
            if self.mPendingTransitions:
                for transition in self.mPendingTransitions:
                    transition.endChangingAnimations()
                self.mPendingTransitions = []
        elif cancel_draw:
            self.scheduleTraversals()
        else:
            if self.mPendingTransitions:
                for transition in self.mPendingTransitions:
                    transition.startChangingAnimations()
                self.mPendingTransitions = []
            self._perform_draw()
        self.mIsInTraversal = False

    def _peek_insets(self):
        current = self.mLastWindowInsets
        fresh = self.getWindowInsets(True)
        self.mLastWindowInsets = current
        return fresh

    def _setup_software_surface(self):
        from onegram.emulation.android_graphics_bitmap import Bitmap, Config
        bitmap = self.mSoftwareBitmap
        if self.mWidth > 0 and self.mHeight > 0 and (bitmap is None or bitmap.getWidth() != self.mWidth or bitmap.getHeight() != self.mHeight):
            self.mSoftwareBitmap = Bitmap.createBitmap(self.mWidth, self.mHeight, Config.ARGB_8888)

    def _destroy_hardware_resources(self):
        renderer = self.mAttachInfo.mThreadedRenderer
        if renderer is not None:
            renderer.destroyHardwareResources(self.mView)
            renderer.destroy()

    def _perform_draw(self):
        if self.mView is None:
            return False
        full_redraw = self.mFullRedrawNeeded
        self.mFullRedrawNeeded = False
        self.mIsDrawing = True
        try:
            self._draw(full_redraw)
        finally:
            self.mIsDrawing = False
        return True

    def _draw(self, full_redraw):
        info = self.mAttachInfo
        if info.mViewScrollChanged:
            info.mViewScrollChanged = False
            info.mTreeObserver.dispatchOnScrollChanged()
        dirty = self.mDirty
        if full_redraw:
            dirty.set(0, 0, self.mWidth, self.mHeight)
            if info.mThreadedRenderer is not None:
                info.mThreadedRenderer._full = True
        info.mTreeObserver.dispatchOnDraw()
        info.mDrawingTime = self.mChoreographer.getFrameTimeNanos() // 1000000
        if not dirty.isEmpty() or self.mIsAnimating:
            if info.mThreadedRenderer is not None:
                self.mIsAnimating = False
                dirty.setEmpty()
                info.mThreadedRenderer.draw(self.mView, info, self)
            else:
                self._draw_software(dirty)

    def _draw_software(self, dirty):
        from onegram.emulation.android_graphics_canvas import Canvas
        from onegram.emulation.android_graphics_color import BlendMode
        bitmap = self.mSoftwareBitmap
        if bitmap is None:
            return
        canvas = Canvas(bitmap)
        region = (dirty.left, dirty.top, dirty.right, dirty.bottom)
        canvas.clipRect(dirty)
        canvas.drawColor(0, BlendMode.CLEAR)
        dirty.setEmpty()
        self.mIsAnimating = False
        self.mView.mPrivateFlags |= View.PFLAG_DRAWN
        self.mView.draw(canvas)
        self._present(bitmap, region)

    def _present(self, bitmap, dirty):
        if self.mHost is not None:
            self.mHost.present(bitmap, dirty)

    def dispatchInvalidateDelayed(self, view, delay):
        message = self.mHandler.obtainMessage(_ViewRootHandler.MSG_INVALIDATE, view)
        self.mHandler.sendMessageDelayed(message, delay)

    def dispatchInvalidateRectDelayed(self, info, delay):
        message = self.mHandler.obtainMessage(_ViewRootHandler.MSG_INVALIDATE_RECT, info)
        self.mHandler.sendMessageDelayed(message, delay)

    def dispatchInvalidateOnAnimation(self, view):
        self.mInvalidateOnAnimationRunnable.addView(view)

    def dispatchInvalidateRectOnAnimation(self, info):
        self.mInvalidateOnAnimationRunnable.addViewRect(info)

    def cancelInvalidate(self, view):
        self.mHandler.removeMessages(_ViewRootHandler.MSG_INVALIDATE, view)
        self.mHandler.removeMessages(_ViewRootHandler.MSG_INVALIDATE_RECT, view)
        self.mInvalidateOnAnimationRunnable.removeView(view)

    def isInTouchMode(self):
        return self.mAttachInfo.mInTouchMode

    def ensureTouchMode(self, in_touch_mode):
        if self.mAttachInfo.mInTouchMode == bool(in_touch_mode):
            return False
        result = False
        for root in WindowManagerGlobal.getInstance()._roots_snapshot():
            if root is self:
                result = root._ensure_touch_mode_locally(in_touch_mode)
            else:
                root.mHandler.post(_TouchModeRunnable(root, in_touch_mode))
        return result

    def _ensure_touch_mode_locally(self, in_touch_mode):
        in_touch_mode = bool(in_touch_mode)
        if self.mAttachInfo.mInTouchMode == in_touch_mode:
            return False
        self.mAttachInfo.mInTouchMode = in_touch_mode
        self.mAttachInfo.mTreeObserver.dispatchOnTouchModeChanged(in_touch_mode)
        return self._enter_touch_mode() if in_touch_mode else self._leave_touch_mode()

    def _enter_touch_mode(self):
        if self.mView is not None and self.mView.hasFocus():
            focused = self.mView.findFocus()
            if focused is not None and not focused.isFocusableInTouchMode():
                ancestor = ViewRootImpl._find_ancestor_to_take_focus_in_touch_mode(focused)
                if ancestor is not None:
                    return ancestor.requestFocus()
                focused._clear_focus_internal(None, True, False)
                return True
        return False

    @staticmethod
    def _find_ancestor_to_take_focus_in_touch_mode(focused):
        parent = focused.getParent()
        while isinstance(parent, ViewGroup):
            if parent.getDescendantFocusability() == ViewGroup.FOCUS_AFTER_DESCENDANTS and parent.isFocusableInTouchMode():
                return parent
            if parent.isRootNamespace():
                return None
            parent = parent.getParent()
        return None

    def _leave_touch_mode(self):
        if self.mView is not None:
            if self.mView.hasFocus():
                focused = self.mView.findFocus()
                if not isinstance(focused, ViewGroup) or focused.getDescendantFocusability() != ViewGroup.FOCUS_AFTER_DESCENDANTS:
                    return False
            return self.mView.restoreDefaultFocus()
        return False

    def window_focus_changed(self, has_focus):
        message = self.mHandler.obtainMessage(_ViewRootHandler.MSG_WINDOW_FOCUS_CHANGED, 1 if has_focus else 0, 0)
        message.setAsynchronous(True)
        self.mHandler.sendMessage(message)

    def windowFocusChanged(self, has_focus):
        self.window_focus_changed(has_focus)

    def _handle_window_focus_changed(self, has_focus):
        if not self.mAdded:
            return
        if has_focus and self.mAttachInfo.mThreadedRenderer is not None:
            self.mFullRedrawNeeded = True
        self.mAttachInfo.mHasWindowFocus = has_focus
        if self.mView is not None:
            self.mAttachInfo.mKeyDispatchState.reset()
            self.mView.dispatchWindowFocusChanged(has_focus)
            self.mAttachInfo.mTreeObserver.dispatchOnWindowFocusChange(has_focus)
        if not has_focus and self.mKeyboardView is not None:
            self.hide_soft_input()

    def size_changed(self):
        self.mHandler.sendMessage(self.mHandler.obtainMessage(_ViewRootHandler.MSG_RESIZED))

    def _handle_resized(self):
        if not self.mAdded:
            return
        self.mForceNextWindowRelayout = True
        self.requestLayout()

    def insets_changed(self):
        self.mHandler.sendMessage(self.mHandler.obtainMessage(_ViewRootHandler.MSG_INSETS_CHANGED))

    def _handle_insets_changed(self):
        if not self.mAdded:
            return
        self.mApplyInsetsRequested = True
        self.mForceNextWindowRelayout = True
        self.requestLayout()

    def visibility_changed(self, visible):
        self.mHandler.sendMessage(self.mHandler.obtainMessage(_ViewRootHandler.MSG_VISIBILITY, 1 if visible else 0, 0))

    def _handle_app_visibility(self, visible):
        if self.mAppVisible != visible:
            self.mAppVisible = visible
            self.mAppVisibilityChanged = True
            self.scheduleTraversals()

    def playSoundEffect(self, effect):
        self.checkThread()
        if effect not in (SoundEffectConstants.CLICK, SoundEffectConstants.NAVIGATION_LEFT, SoundEffectConstants.NAVIGATION_UP,
                          SoundEffectConstants.NAVIGATION_RIGHT, SoundEffectConstants.NAVIGATION_DOWN, SoundEffectConstants.NAVIGATION_REPEAT_LEFT,
                          SoundEffectConstants.NAVIGATION_REPEAT_UP, SoundEffectConstants.NAVIGATION_REPEAT_RIGHT, SoundEffectConstants.NAVIGATION_REPEAT_DOWN):
            raise _exc('java.lang.IllegalArgumentException', 'unknown effect id %d not defined in %s' % (effect, 'android.view.SoundEffectConstants'))
        if self.mHost is not None:
            self.mHost.play_sound_effect(effect)

    def performHapticFeedback(self, effect, always):
        if self.mHost is None:
            return False
        return bool(self.mHost.perform_haptic(effect))

    def show_soft_input(self, view):
        self.mKeyboardView = view
        if self.mHost is not None:
            self.mHost.show_keyboard(view)
        return True

    def hide_soft_input(self):
        had = self.mKeyboardView is not None
        self.mKeyboardView = None
        if self.mHost is not None:
            self.mHost.hide_keyboard()
        return had

    def _on_view_focus_changed(self, view, has_focus):
        if has_focus and self.mKeyboardView is not None and view is not self.mKeyboardView and not view.onCheckIsTextEditor():
            self.hide_soft_input()

    def _on_view_detached(self, view):
        if view is self.mKeyboardView:
            self.hide_soft_input()

    def enqueueInputEvent(self, event):
        if threading.current_thread() is self.mThread:
            self._enqueue_on_thread(event)
            return
        message = self.mHandler.obtainMessage(_ViewRootHandler.MSG_DISPATCH_INPUT_EVENT, event)
        message.setAsynchronous(True)
        self.mHandler.sendMessage(message)

    def dispatch_input_event(self, event):
        self.enqueueInputEvent(event)

    def _enqueue_on_thread(self, event):
        if isinstance(event, MotionEvent) and event.getActionMasked() == MotionEvent.ACTION_MOVE:
            pending = self.mPendingMove
            if pending is not None and pending.getPointerCount() == event.getPointerCount() and pending.getSource() == event.getSource() \
                    and all(pending.getPointerId(index) == event.getPointerId(index) for index in range(event.getPointerCount())):
                pending.addBatch(event)
                event.recycle()
            else:
                self._flush_pending_move()
                self.mPendingMove = event
            self._schedule_consume_batched_input()
            return
        self._flush_pending_move()
        self._deliver_input_event(event)

    def _schedule_consume_batched_input(self):
        if not self.mConsumeBatchedInputScheduled:
            self.mConsumeBatchedInputScheduled = True
            self.mChoreographer.postCallback(Choreographer.CALLBACK_INPUT, self.mConsumeBatchedInputRunnable, None)

    def _consume_batched_input(self):
        self.mConsumeBatchedInputScheduled = False
        self._flush_pending_move()

    def _flush_pending_move(self):
        pending = self.mPendingMove
        if pending is not None:
            self.mPendingMove = None
            if self.mConsumeBatchedInputScheduled:
                self.mConsumeBatchedInputScheduled = False
                self.mChoreographer.removeCallbacks(Choreographer.CALLBACK_INPUT, self.mConsumeBatchedInputRunnable, None)
            self._deliver_input_event(pending)

    def _deliver_input_event(self, event):
        if self.mView is None or not self.mAdded:
            event.recycle()
            return False
        try:
            if isinstance(event, KeyEvent):
                return self._process_key_event(event)
            return self._process_motion_event(event)
        finally:
            event.recycleIfNeededAfterDispatch()

    def _process_motion_event(self, event):
        if event.isFromSource(InputDevice.SOURCE_CLASS_POINTER):
            action = event.getAction()
            if action == MotionEvent.ACTION_DOWN or action == MotionEvent.ACTION_SCROLL:
                self.ensureTouchMode(True)
            if action == MotionEvent.ACTION_DOWN and self.mAttachInfo.mTooltipHost is not None:
                self.mAttachInfo.mTooltipHost.hideTooltip()
            if self.mCurScrollY != 0:
                event.offsetLocation(0.0, float(self.mCurScrollY))
            self.mAttachInfo.mUnbufferedDispatchRequested = False
            self.mAttachInfo.mHandlingPointerEvent = True
            handled = self.mView.dispatchPointerEvent(event)
            self.mAttachInfo.mHandlingPointerEvent = False
            return bool(handled)
        action = event.getActionMasked()
        if action in (MotionEvent.ACTION_DOWN, MotionEvent.ACTION_SCROLL) and event.isFromSource(InputDevice.SOURCE_CLASS_POSITION):
            self.ensureTouchMode(False)
        if (event.getSource() & InputDevice.SOURCE_CLASS_TRACKBALL) != 0:
            return bool(self.mView.dispatchTrackballEvent(event))
        return bool(self.mView.dispatchGenericMotionEvent(event))

    def _process_key_event(self, event):
        if self._check_for_leaving_touch_mode_and_consume(event):
            return True
        if self.mView.dispatchKeyEventPreIme(event):
            return True
        if self.mView.dispatchKeyEvent(event):
            return True
        if self.mView.dispatchUnhandledKeyEvent(event) is not None:
            return True
        group_direction = 0
        if event.getAction() == KeyEvent.ACTION_DOWN and event.getKeyCode() == KeyEvent.KEYCODE_TAB:
            if KeyEvent.metaStateHasModifiers(event.getMetaState(), KeyEvent.META_CTRL_ON):
                group_direction = View.FOCUS_FORWARD
            elif KeyEvent.metaStateHasModifiers(event.getMetaState(), KeyEvent.META_CTRL_ON | KeyEvent.META_SHIFT_ON):
                group_direction = View.FOCUS_BACKWARD
        if event.getAction() == KeyEvent.ACTION_DOWN and not KeyEvent.metaStateHasNoModifiers(event.getMetaState()) and event.getRepeatCount() == 0 \
                and not KeyEvent.isModifierKey(event.getKeyCode()) and group_direction == 0:
            if self.mView.dispatchKeyShortcutEvent(event):
                return True
        if event.getAction() == KeyEvent.ACTION_DOWN and group_direction == 0:
            if self._perform_focus_navigation(event):
                return True
        return False

    def _perform_focus_navigation(self, event):
        direction = 0
        code = event.getKeyCode()
        if code == KeyEvent.KEYCODE_DPAD_LEFT and event.hasNoModifiers():
            direction = View.FOCUS_LEFT
        elif code == KeyEvent.KEYCODE_DPAD_RIGHT and event.hasNoModifiers():
            direction = View.FOCUS_RIGHT
        elif code == KeyEvent.KEYCODE_DPAD_UP and event.hasNoModifiers():
            direction = View.FOCUS_UP
        elif code == KeyEvent.KEYCODE_DPAD_DOWN and event.hasNoModifiers():
            direction = View.FOCUS_DOWN
        elif code == KeyEvent.KEYCODE_TAB:
            if event.hasNoModifiers():
                direction = View.FOCUS_FORWARD
            elif event.hasModifiers(KeyEvent.META_SHIFT_ON):
                direction = View.FOCUS_BACKWARD
        if direction != 0:
            focused = self.mView.findFocus()
            if focused is not None:
                target = focused.focusSearch(direction)
                if target is not None and target is not focused:
                    focused.getFocusedRect(self.mTempRect)
                    if isinstance(self.mView, ViewGroup):
                        self.mView.offsetDescendantRectToMyCoords(focused, self.mTempRect)
                        self.mView.offsetRectIntoDescendantCoords(target, self.mTempRect)
                    if target.requestFocus(direction, self.mTempRect):
                        self.playSoundEffect(SoundEffectConstants.getConstantForFocusDirection(direction, event.getRepeatCount() > 0))
                        return True
                if self.mView.dispatchUnhandledMove(focused, direction):
                    return True
            elif self.mView.restoreDefaultFocus():
                return True
        return False

    def _check_for_leaving_touch_mode_and_consume(self, event):
        if not self.mAttachInfo.mInTouchMode:
            return False
        action = event.getAction()
        if action != KeyEvent.ACTION_DOWN and action != KeyEvent.ACTION_MULTIPLE:
            return False
        if (event.getFlags() & KeyEvent.FLAG_KEEP_TOUCH_MODE) != 0:
            return False
        if event.hasNoModifiers() and event.getKeyCode() in (KeyEvent.KEYCODE_DPAD_LEFT, KeyEvent.KEYCODE_DPAD_RIGHT, KeyEvent.KEYCODE_DPAD_UP,
                                                            KeyEvent.KEYCODE_DPAD_DOWN, KeyEvent.KEYCODE_DPAD_CENTER, KeyEvent.KEYCODE_PAGE_UP,
                                                            KeyEvent.KEYCODE_PAGE_DOWN, KeyEvent.KEYCODE_MOVE_HOME, KeyEvent.KEYCODE_MOVE_END,
                                                            KeyEvent.KEYCODE_TAB, KeyEvent.KEYCODE_SPACE, KeyEvent.KEYCODE_ENTER):
            return self.ensureTouchMode(False)
        if event.getUnicodeChar() > 0:
            self.ensureTouchMode(False)
        return False

    def setLayoutParams(self, attrs, new_view):
        changes = self.mWindowAttributes.copyFrom(attrs)
        if (changes & WindowManager.LayoutParams.SOFT_INPUT_MODE_CHANGED) != 0:
            self.mAttachInfo.mRecomputeGlobalAttributes = True
        self.mWindowAttributesChanged = True
        self.scheduleTraversals()

    def die(self, immediate):
        if immediate and not self.mIsInTraversal:
            self._do_die()
            return False
        if not self.mIsDrawing:
            self._destroy_hardware_resources()
        self.mHandler.sendEmptyMessage(_ViewRootHandler.MSG_DIE)
        return True

    def _do_die(self):
        self.checkThread()
        if self.mRemoved:
            return
        self.mRemoved = True
        if self.mAdded:
            self._dispatch_detached_from_window()
        self.mAdded = False
        WindowManagerGlobal.getInstance()._do_remove_view(self)

    def _dispatch_detached_from_window(self):
        if self.mView is not None and self.mView.mAttachInfo is not None:
            self.mAttachInfo.mTreeObserver.dispatchOnWindowAttachedChange(False)
            self.mView._dispatch_detached_from_window()
        if self.mAttachInfo.mThreadedRenderer is not None:
            self.mAttachInfo.mThreadedRenderer.destroy()
        if self.mView is not None:
            self.mView.assignParent(None)
        self.mView = None
        self.mAttachInfo.mRootView = None
        self.unscheduleTraversals()
        self.mChoreographer.remove_vsync_source(self.mVsyncSource)
        if self.mHost is not None:
            self.mHost.destroy()
        self.mHost = None


class _TouchModeRunnable(Runnable):
    def __init__(self, root, in_touch_mode):
        self._root = root
        self._mode = bool(in_touch_mode)

    def run(self):
        self._root._ensure_touch_mode_locally(self._mode)


class _DeferredLayoutRequests(Runnable):
    def __init__(self, views):
        self._views = list(views)

    def run(self):
        for view in self._views:
            jvm.find_class('android.util.Log')._python_class.w('View', 'requestLayout() improperly called by %s during second layout pass: posting in next frame'
                                                                 % view.toString())
            view.requestLayout()


@java_class('android.view.WindowManager$BadTokenException')
class BadTokenException(java_lang.RuntimeException):
    java_name = 'android.view.WindowManager$BadTokenException'


@java_class('android.view.WindowManager$InvalidDisplayException')
class InvalidDisplayException(java_lang.RuntimeException):
    java_name = 'android.view.WindowManager$InvalidDisplayException'


_TYPE_NAMES = {1: 'BASE_APPLICATION', 2: 'APPLICATION', 3: 'APPLICATION_STARTING', 4: 'DRAWN_APPLICATION', 1000: 'APPLICATION_PANEL', 1001: 'APPLICATION_MEDIA',
               1002: 'APPLICATION_SUB_PANEL', 1005: 'APPLICATION_ABOVE_SUB_PANEL', 1003: 'APPLICATION_ATTACHED_DIALOG', 1004: 'APPLICATION_MEDIA_OVERLAY',
               2000: 'STATUS_BAR', 2001: 'SEARCH_BAR', 2002: 'PHONE', 2003: 'SYSTEM_ALERT', 2005: 'TOAST', 2006: 'SYSTEM_OVERLAY', 2007: 'PRIORITY_PHONE',
               2008: 'SYSTEM_DIALOG', 2009: 'KEYGUARD_DIALOG', 2010: 'SYSTEM_ERROR', 2011: 'INPUT_METHOD', 2012: 'INPUT_METHOD_DIALOG', 2013: 'WALLPAPER',
               2014: 'STATUS_BAR_PANEL', 2015: 'SECURE_SYSTEM_OVERLAY', 2016: 'DRAG', 2017: 'STATUS_BAR_SUB_PANEL', 2018: 'POINTER', 2019: 'NAVIGATION_BAR',
               2020: 'VOLUME_OVERLAY', 2021: 'BOOT_PROGRESS', 2022: 'INPUT_CONSUMER', 2024: 'NAVIGATION_BAR_PANEL', 2026: 'DISPLAY_OVERLAY',
               2027: 'MAGNIFICATION_OVERLAY', 2037: 'PRESENTATION', 2030: 'PRIVATE_PRESENTATION', 2031: 'VOICE_INTERACTION',
               2033: 'VOICE_INTERACTION_STARTING', 2034: 'DOCK_DIVIDER', 2035: 'QS_DIALOG', 2036: 'SCREENSHOT', 2038: 'APPLICATION_OVERLAY'}
_FLAG_NAMES = ((0x00000001, 'ALLOW_LOCK_WHILE_SCREEN_ON'), (0x00000002, 'DIM_BEHIND'), (0x00000004, 'BLUR_BEHIND'), (0x00000008, 'NOT_FOCUSABLE'),
               (0x00000010, 'NOT_TOUCHABLE'), (0x00000020, 'NOT_TOUCH_MODAL'), (0x00000040, 'TOUCHABLE_WHEN_WAKING'), (0x00000080, 'KEEP_SCREEN_ON'),
               (0x00000100, 'LAYOUT_IN_SCREEN'), (0x00000200, 'LAYOUT_NO_LIMITS'), (0x00000400, 'FULLSCREEN'), (0x00000800, 'FORCE_NOT_FULLSCREEN'),
               (0x00001000, 'DITHER'), (0x00002000, 'SECURE'), (0x00004000, 'SCALED'), (0x00008000, 'IGNORE_CHEEK_PRESSES'), (0x00010000, 'LAYOUT_INSET_DECOR'),
               (0x00020000, 'ALT_FOCUSABLE_IM'), (0x00040000, 'WATCH_OUTSIDE_TOUCH'), (0x00080000, 'SHOW_WHEN_LOCKED'), (0x00100000, 'SHOW_WALLPAPER'),
               (0x00200000, 'TURN_SCREEN_ON'), (0x00400000, 'DISMISS_KEYGUARD'), (0x00800000, 'SPLIT_TOUCH'), (0x01000000, 'HARDWARE_ACCELERATED'),
               (0x02000000, 'LOCAL_FOCUS_MODE'), (0x04000000, 'TRANSLUCENT_STATUS'), (0x08000000, 'TRANSLUCENT_NAVIGATION'), (0x10000000, 'LOCAL_FOCUS_MODE'),
               (0x20000000, 'FLAG_SLIPPERY'), (0x40000000, 'FLAG_LAYOUT_ATTACHED_IN_DECOR'), (0x80000000, 'DRAWS_SYSTEM_BAR_BACKGROUNDS'))
_PRIVATE_FLAG_NAMES = ((1 << 1, 'FORCE_HARDWARE_ACCELERATED'), (1 << 2, 'WANTS_OFFSET_NOTIFICATIONS'), (1 << 4, 'SHOW_FOR_ALL_USERS'),
                       (1 << 5, 'UNRESTRICTED_GESTURE_EXCLUSION'), (1 << 6, 'NO_MOVE_ANIMATION'), (1 << 7, 'COMPATIBLE_WINDOW'), (1 << 8, 'SYSTEM_ERROR'),
                       (1 << 9, 'OPTIMIZE_MEASURE'), (1 << 10, 'DISABLE_WALLPAPER_TOUCH_EVENTS'), (1 << 11, 'FORCE_STATUS_BAR_VISIBLE'),
                       (1 << 12, 'LAYOUT_SIZE_EXTENDED_BY_CUTOUT'), (1 << 13, 'FORCE_DECOR_VIEW_VISIBILITY'), (1 << 14, 'LAYOUT_CHILD_WINDOW_IN_PARENT_FRAME'),
                       (1 << 15, 'FORCE_DRAW_STATUS_BAR_BACKGROUND'), (1 << 16, 'SUSTAINED_PERFORMANCE_MODE'), (1 << 19, 'HIDE_NON_SYSTEM_OVERLAY_WINDOWS'),
                       (1 << 20, 'IS_ROUNDED_CORNERS_OVERLAY'), (1 << 21, 'EXCLUDE_FROM_SCREEN_MAGNIFICATION'), (1 << 22, 'NOT_MAGNIFIABLE'),
                       (1 << 23, 'STATUS_FORCE_SHOW_NAVIGATION'), (1 << 24, 'COLOR_SPACE_AGNOSTIC'), (1 << 25, 'USE_BLAST'), (1 << 26, 'APPEARANCE_CONTROLLED'),
                       (1 << 27, 'BEHAVIOR_CONTROLLED'), (1 << 28, 'FIT_INSETS_CONTROLLED'), (1 << 29, 'TRUSTED_OVERLAY'), (1 << 30, 'INSET_PARENT_FRAME_BY_IME'),
                       (1 << 31, 'INTERCEPT_GLOBAL_DRAG_AND_DROP'), (1 << 3, 'PRIVATE_FLAG_SYSTEM_APPLICATION_OVERLAY'))
_FIT_TYPE_NAMES = ((1 << 0, 'STATUS_BARS'), (1 << 1, 'NAVIGATION_BARS'), (1 << 2, 'CAPTION_BAR'), (1 << 3, 'IME'), (1 << 4, 'SYSTEM_GESTURES'),
                   (1 << 5, 'MANDATORY_SYSTEM_GESTURES'), (1 << 6, 'TAPPABLE_ELEMENT'), (1 << 8, 'WINDOW_DECOR'))
_FIT_SIDE_NAMES = ((1, 'LEFT'), (2, 'TOP'), (4, 'RIGHT'), (8, 'BOTTOM'))


def _flags_to_string(mapping, flags):
    return ' '.join(name for mask, name in mapping if (flags & mask) == mask)


class _LayoutParamsCreator(Parcelable.Creator):
    def createFromParcel(self, source, *loader):
        return WindowManager.LayoutParams(source)

    def newArray(self, size):
        return jvm.array_type('android.view.WindowManager$LayoutParams')([None] * int(size))


@java_interface('android.view.WindowManager')
class WindowManager(ViewManager):
    BadTokenException = BadTokenException
    InvalidDisplayException = InvalidDisplayException

    def getDefaultDisplay(self):
        raise abstract('android.view.Display android.view.WindowManager.getDefaultDisplay()')

    def removeViewImmediate(self, view):
        raise abstract('void android.view.WindowManager.removeViewImmediate(android.view.View)')


@java_class('android.view.WindowManager$LayoutParams')
class _WindowLayoutParams(GroupLayoutParams, Parcelable):
    TYPE_BASE_APPLICATION = 1
    FIRST_APPLICATION_WINDOW = 1
    TYPE_APPLICATION = 2
    TYPE_APPLICATION_STARTING = 3
    TYPE_DRAWN_APPLICATION = 4
    LAST_APPLICATION_WINDOW = 99
    FIRST_SUB_WINDOW = 1000
    TYPE_APPLICATION_PANEL = 1000
    TYPE_APPLICATION_MEDIA = 1001
    TYPE_APPLICATION_SUB_PANEL = 1002
    TYPE_APPLICATION_ATTACHED_DIALOG = 1003
    TYPE_APPLICATION_MEDIA_OVERLAY = 1004
    TYPE_APPLICATION_ABOVE_SUB_PANEL = 1005
    LAST_SUB_WINDOW = 1999
    FIRST_SYSTEM_WINDOW = 2000
    TYPE_STATUS_BAR = 2000
    TYPE_SEARCH_BAR = 2001
    TYPE_PHONE = 2002
    TYPE_SYSTEM_ALERT = 2003
    TYPE_KEYGUARD = 2004
    TYPE_TOAST = 2005
    TYPE_SYSTEM_OVERLAY = 2006
    TYPE_PRIORITY_PHONE = 2007
    TYPE_SYSTEM_DIALOG = 2008
    TYPE_KEYGUARD_DIALOG = 2009
    TYPE_SYSTEM_ERROR = 2010
    TYPE_INPUT_METHOD = 2011
    TYPE_INPUT_METHOD_DIALOG = 2012
    TYPE_WALLPAPER = 2013
    TYPE_STATUS_BAR_PANEL = 2014
    TYPE_SECURE_SYSTEM_OVERLAY = 2015
    TYPE_DRAG = 2016
    TYPE_STATUS_BAR_SUB_PANEL = 2017
    TYPE_POINTER = 2018
    TYPE_NAVIGATION_BAR = 2019
    TYPE_VOLUME_OVERLAY = 2020
    TYPE_BOOT_PROGRESS = 2021
    TYPE_INPUT_CONSUMER = 2022
    TYPE_NAVIGATION_BAR_PANEL = 2024
    TYPE_DISPLAY_OVERLAY = 2026
    TYPE_MAGNIFICATION_OVERLAY = 2027
    TYPE_PRIVATE_PRESENTATION = 2030
    TYPE_VOICE_INTERACTION = 2031
    TYPE_ACCESSIBILITY_OVERLAY = 2032
    TYPE_VOICE_INTERACTION_STARTING = 2033
    TYPE_DOCK_DIVIDER = 2034
    TYPE_QS_DIALOG = 2035
    TYPE_SCREENSHOT = 2036
    TYPE_PRESENTATION = 2037
    TYPE_APPLICATION_OVERLAY = 2038
    TYPE_ACCESSIBILITY_MAGNIFICATION_OVERLAY = 2039
    TYPE_NOTIFICATION_SHADE = 2040
    TYPE_STATUS_BAR_ADDITIONAL = 2041
    LAST_SYSTEM_WINDOW = 2999
    INVALID_WINDOW_TYPE = -1
    MEMORY_TYPE_NORMAL = 0
    MEMORY_TYPE_HARDWARE = 1
    MEMORY_TYPE_GPU = 2
    MEMORY_TYPE_PUSH_BUFFERS = 3
    FLAG_ALLOW_LOCK_WHILE_SCREEN_ON = 0x00000001
    FLAG_DIM_BEHIND = 0x00000002
    FLAG_BLUR_BEHIND = 0x00000004
    FLAG_NOT_FOCUSABLE = 0x00000008
    FLAG_NOT_TOUCHABLE = 0x00000010
    FLAG_NOT_TOUCH_MODAL = 0x00000020
    FLAG_TOUCHABLE_WHEN_WAKING = 0x00000040
    FLAG_KEEP_SCREEN_ON = 0x00000080
    FLAG_LAYOUT_IN_SCREEN = 0x00000100
    FLAG_LAYOUT_NO_LIMITS = 0x00000200
    FLAG_FULLSCREEN = 0x00000400
    FLAG_FORCE_NOT_FULLSCREEN = 0x00000800
    FLAG_DITHER = 0x00001000
    FLAG_SECURE = 0x00002000
    FLAG_SCALED = 0x00004000
    FLAG_IGNORE_CHEEK_PRESSES = 0x00008000
    FLAG_LAYOUT_INSET_DECOR = 0x00010000
    FLAG_ALT_FOCUSABLE_IM = 0x00020000
    FLAG_WATCH_OUTSIDE_TOUCH = 0x00040000
    FLAG_SHOW_WHEN_LOCKED = 0x00080000
    FLAG_SHOW_WALLPAPER = 0x00100000
    FLAG_TURN_SCREEN_ON = 0x00200000
    FLAG_DISMISS_KEYGUARD = 0x00400000
    FLAG_SPLIT_TOUCH = 0x00800000
    FLAG_HARDWARE_ACCELERATED = 0x01000000
    FLAG_LAYOUT_IN_OVERSCAN = 0x02000000
    FLAG_TRANSLUCENT_STATUS = 0x04000000
    FLAG_TRANSLUCENT_NAVIGATION = 0x08000000
    FLAG_LOCAL_FOCUS_MODE = 0x10000000
    FLAG_SLIPPERY = 0x20000000
    FLAG_LAYOUT_ATTACHED_IN_DECOR = 0x40000000
    FLAG_DRAWS_SYSTEM_BAR_BACKGROUNDS = -2147483648
    PRIVATE_FLAG_FORCE_HARDWARE_ACCELERATED = 1 << 1
    PRIVATE_FLAG_WANTS_OFFSET_NOTIFICATIONS = 1 << 2
    PRIVATE_FLAG_SYSTEM_APPLICATION_OVERLAY = 1 << 3
    SYSTEM_FLAG_SHOW_FOR_ALL_USERS = 1 << 4
    PRIVATE_FLAG_UNRESTRICTED_GESTURE_EXCLUSION = 1 << 5
    PRIVATE_FLAG_NO_MOVE_ANIMATION = 1 << 6
    PRIVATE_FLAG_COMPATIBLE_WINDOW = 1 << 7
    PRIVATE_FLAG_SYSTEM_ERROR = 1 << 8
    PRIVATE_FLAG_OPTIMIZE_MEASURE = 1 << 9
    PRIVATE_FLAG_DISABLE_WALLPAPER_TOUCH_EVENTS = 1 << 10
    PRIVATE_FLAG_FORCE_SHOW_STATUS_BAR = 1 << 11
    PRIVATE_FLAG_LAYOUT_SIZE_EXTENDED_BY_CUTOUT = 1 << 12
    PRIVATE_FLAG_FORCE_DECOR_VIEW_VISIBILITY = 1 << 13
    PRIVATE_FLAG_LAYOUT_CHILD_WINDOW_IN_PARENT_FRAME = 1 << 14
    PRIVATE_FLAG_FORCE_DRAW_BAR_BACKGROUNDS = 1 << 15
    PRIVATE_FLAG_SUSTAINED_PERFORMANCE_MODE = 1 << 16
    SYSTEM_FLAG_HIDE_NON_SYSTEM_OVERLAY_WINDOWS = 1 << 19
    PRIVATE_FLAG_IS_ROUNDED_CORNERS_OVERLAY = 1 << 20
    PRIVATE_FLAG_EXCLUDE_FROM_SCREEN_MAGNIFICATION = 1 << 21
    PRIVATE_FLAG_NOT_MAGNIFIABLE = 1 << 22
    PRIVATE_FLAG_STATUS_FORCE_SHOW_NAVIGATION = 1 << 23
    PRIVATE_FLAG_COLOR_SPACE_AGNOSTIC = 1 << 24
    PRIVATE_FLAG_USE_BLAST = 1 << 25
    PRIVATE_FLAG_APPEARANCE_CONTROLLED = 1 << 26
    PRIVATE_FLAG_BEHAVIOR_CONTROLLED = 1 << 27
    PRIVATE_FLAG_FIT_INSETS_CONTROLLED = 1 << 28
    PRIVATE_FLAG_TRUSTED_OVERLAY = 1 << 29
    PRIVATE_FLAG_INSET_PARENT_FRAME_BY_IME = 1 << 30
    PRIVATE_FLAG_INTERCEPT_GLOBAL_DRAG_AND_DROP = -2147483648
    SOFT_INPUT_MASK_STATE = 0x0f
    SOFT_INPUT_STATE_UNSPECIFIED = 0
    SOFT_INPUT_STATE_UNCHANGED = 1
    SOFT_INPUT_STATE_HIDDEN = 2
    SOFT_INPUT_STATE_ALWAYS_HIDDEN = 3
    SOFT_INPUT_STATE_VISIBLE = 4
    SOFT_INPUT_STATE_ALWAYS_VISIBLE = 5
    SOFT_INPUT_MASK_ADJUST = 0xf0
    SOFT_INPUT_ADJUST_UNSPECIFIED = 0x00
    SOFT_INPUT_ADJUST_RESIZE = 0x10
    SOFT_INPUT_ADJUST_PAN = 0x20
    SOFT_INPUT_ADJUST_NOTHING = 0x30
    SOFT_INPUT_IS_FORWARD_NAVIGATION = 0x100
    BRIGHTNESS_OVERRIDE_NONE = -1.0
    BRIGHTNESS_OVERRIDE_OFF = 0.0
    BRIGHTNESS_OVERRIDE_FULL = 1.0
    ROTATION_ANIMATION_UNSPECIFIED = -1
    ROTATION_ANIMATION_ROTATE = 0
    ROTATION_ANIMATION_CROSSFADE = 1
    ROTATION_ANIMATION_JUMPCUT = 2
    ROTATION_ANIMATION_SEAMLESS = 3
    DISPLAY_FLAG_DISABLE_HDR_CONVERSION = 1 << 0
    LAYOUT_IN_DISPLAY_CUTOUT_MODE_DEFAULT = 0
    LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES = 1
    LAYOUT_IN_DISPLAY_CUTOUT_MODE_NEVER = 2
    LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS = 3
    INPUT_FEATURE_NO_INPUT_CHANNEL = 1 << 0
    INPUT_FEATURE_DISABLE_USER_ACTIVITY = 1 << 1
    INPUT_FEATURE_SPY = 1 << 2
    LAYOUT_CHANGED = 1 << 0
    TYPE_CHANGED = 1 << 1
    FLAGS_CHANGED = 1 << 2
    FORMAT_CHANGED = 1 << 3
    ANIMATION_CHANGED = 1 << 4
    DIM_AMOUNT_CHANGED = 1 << 5
    TITLE_CHANGED = 1 << 6
    ALPHA_CHANGED = 1 << 7
    MEMORY_TYPE_CHANGED = 1 << 8
    SOFT_INPUT_MODE_CHANGED = 1 << 9
    SCREEN_ORIENTATION_CHANGED = 1 << 10
    SCREEN_BRIGHTNESS_CHANGED = 1 << 11
    ROTATION_ANIMATION_CHANGED = 1 << 12
    BUTTON_BRIGHTNESS_CHANGED = 1 << 13
    SYSTEM_UI_VISIBILITY_CHANGED = 1 << 14
    SYSTEM_UI_LISTENER_CHANGED = 1 << 15
    INPUT_FEATURES_CHANGED = 1 << 16
    PRIVATE_FLAGS_CHANGED = 1 << 17
    USER_ACTIVITY_TIMEOUT_CHANGED = 1 << 18
    TRANSLUCENT_FLAGS_CHANGED = 1 << 19
    SURFACE_INSETS_CHANGED = 1 << 20
    PREFERRED_REFRESH_RATE_CHANGED = 1 << 21
    DISPLAY_FLAGS_CHANGED = 1 << 22
    PREFERRED_DISPLAY_MODE_ID = 1 << 23
    ACCESSIBILITY_ANCHOR_CHANGED = 1 << 24
    ACCESSIBILITY_TITLE_CHANGED = 1 << 25
    COLOR_MODE_CHANGED = 1 << 26
    INSET_FLAGS_CHANGED = 1 << 27
    MINIMAL_POST_PROCESSING_PREFERENCE_CHANGED = 1 << 28
    BLUR_BEHIND_RADIUS_CHANGED = 1 << 29
    PREFERRED_MIN_DISPLAY_REFRESH_RATE = 1 << 30
    PREFERRED_MAX_DISPLAY_REFRESH_RATE = -2147483648
    EVERYTHING_CHANGED = -1

    def __init__(self, *arguments):
        GroupLayoutParams.__init__(self, GroupLayoutParams.MATCH_PARENT, GroupLayoutParams.MATCH_PARENT)
        self.x = 0
        self.y = 0
        self.horizontalWeight = float32(0.0)
        self.verticalWeight = float32(0.0)
        self.type = _WindowLayoutParams.TYPE_APPLICATION
        self.memoryType = 0
        self.flags = 0
        self.privateFlags = 0
        self.softInputMode = 0
        self.gravity = 0
        self.horizontalMargin = float32(0.0)
        self.verticalMargin = float32(0.0)
        self.format = PixelFormat.OPAQUE
        self.windowAnimations = 0
        self.alpha = float32(1.0)
        self.dimAmount = float32(1.0)
        self.screenBrightness = float32(-1.0)
        self.buttonBrightness = float32(-1.0)
        self.rotationAnimation = _WindowLayoutParams.ROTATION_ANIMATION_ROTATE
        self.token = None
        self.packageName = None
        self.screenOrientation = -1
        self.preferredRefreshRate = float32(0.0)
        self.preferredDisplayModeId = 0
        self.preferredMinDisplayRefreshRate = float32(0.0)
        self.preferredMaxDisplayRefreshRate = float32(0.0)
        self.mDisplayFlags = 0
        self.systemUiVisibility = 0
        self.subtreeSystemUiVisibility = 0
        self.hasSystemUiListeners = False
        self.inputFeatures = 0
        self.userActivityTimeout = -1
        self.accessibilityIdOfAnchor = -1
        self.accessibilityTitle = None
        self.hideTimeoutMilliseconds = -1
        self.surfaceInsets = Rect()
        self.hasManualSurfaceInsets = False
        self.receiveInsetsIgnoringZOrder = False
        self.preservePreviousSurfaceInsets = True
        self.layoutInDisplayCutoutMode = 0
        self.mColorMode = 0
        self.preferMinimalPostProcessing = False
        self.mBlurBehindRadius = 0
        self.mTitle = None
        self.mFitInsetsTypes = WindowInsets.Type.systemBars()
        self.mFitInsetsSides = WindowInsets.Side.all()
        self.mFitInsetsIgnoringVisibility = False
        self.mWallpaperTouchEventsEnabled = True
        if not arguments:
            return
        if len(arguments) == 1 and isinstance(arguments[0], Parcel):
            self._read_from_parcel(arguments[0])
            return
        values = [int(value) for value in arguments]
        if len(values) == 1:
            self.type = values[0]
        elif len(values) == 2:
            self.type, self.flags = values
        elif len(values) == 3:
            self.type, self.flags, self.format = values
        elif len(values) == 5:
            self.width, self.height, self.type, self.flags, self.format = values
        elif len(values) == 7:
            self.width, self.height, self.x, self.y, self.type, self.flags, self.format = values
        else:
            raise _exc('java.lang.IllegalArgumentException', 'No WindowManager.LayoutParams constructor takes %d arguments' % len(values))

    @staticmethod
    def mayUseInputMethod(flags):
        return ((flags & _WindowLayoutParams.FLAG_NOT_FOCUSABLE) != 0) == ((flags & _WindowLayoutParams.FLAG_ALT_FOCUSABLE_IM) != 0)

    def setTitle(self, title):
        self.mTitle = '' if title is None else title

    def getTitle(self):
        return '' if self.mTitle is None else self.mTitle

    def setFitInsetsTypes(self, types):
        self.mFitInsetsTypes = int(types)
        self.privateFlags |= _WindowLayoutParams.PRIVATE_FLAG_FIT_INSETS_CONTROLLED

    def setFitInsetsSides(self, sides):
        self.mFitInsetsSides = int(sides)
        self.privateFlags |= _WindowLayoutParams.PRIVATE_FLAG_FIT_INSETS_CONTROLLED

    def setFitInsetsIgnoringVisibility(self, ignore):
        self.mFitInsetsIgnoringVisibility = bool(ignore)
        self.privateFlags |= _WindowLayoutParams.PRIVATE_FLAG_FIT_INSETS_CONTROLLED

    def getFitInsetsTypes(self):
        return self.mFitInsetsTypes

    def getFitInsetsSides(self):
        return self.mFitInsetsSides

    def isFitInsetsIgnoringVisibility(self):
        return self.mFitInsetsIgnoringVisibility

    def setColorMode(self, mode):
        self.mColorMode = int(mode)

    def getColorMode(self):
        return self.mColorMode

    def setBlurBehindRadius(self, radius):
        self.mBlurBehindRadius = int(radius)

    def getBlurBehindRadius(self):
        return self.mBlurBehindRadius

    def setCanPlayMoveAnimation(self, enable):
        if enable:
            self.privateFlags &= ~_WindowLayoutParams.PRIVATE_FLAG_NO_MOVE_ANIMATION
        else:
            self.privateFlags |= _WindowLayoutParams.PRIVATE_FLAG_NO_MOVE_ANIMATION

    def canPlayMoveAnimation(self):
        return (self.privateFlags & _WindowLayoutParams.PRIVATE_FLAG_NO_MOVE_ANIMATION) == 0

    def setWallpaperTouchEventsEnabled(self, enable):
        self.mWallpaperTouchEventsEnabled = bool(enable)

    def areWallpaperTouchEventsEnabled(self):
        return self.mWallpaperTouchEventsEnabled

    def setSystemApplicationOverlay(self, value):
        if value:
            self.privateFlags |= _WindowLayoutParams.PRIVATE_FLAG_SYSTEM_APPLICATION_OVERLAY
        else:
            self.privateFlags &= ~_WindowLayoutParams.PRIVATE_FLAG_SYSTEM_APPLICATION_OVERLAY

    def isSystemApplicationOverlay(self):
        return (self.privateFlags & _WindowLayoutParams.PRIVATE_FLAG_SYSTEM_APPLICATION_OVERLAY) == _WindowLayoutParams.PRIVATE_FLAG_SYSTEM_APPLICATION_OVERLAY

    def copyFrom(self, other):
        changes = 0
        layout_fields = ('width', 'height', 'x', 'y', 'horizontalWeight', 'verticalWeight', 'horizontalMargin', 'verticalMargin')
        for name in layout_fields:
            if getattr(self, name) != getattr(other, name):
                setattr(self, name, getattr(other, name))
                changes |= _WindowLayoutParams.LAYOUT_CHANGED
        if self.type != other.type:
            self.type = other.type
            changes |= _WindowLayoutParams.TYPE_CHANGED
        if self.flags != other.flags:
            diff = self.flags ^ other.flags
            if (diff & (_WindowLayoutParams.FLAG_TRANSLUCENT_STATUS | _WindowLayoutParams.FLAG_TRANSLUCENT_NAVIGATION)) != 0:
                changes |= _WindowLayoutParams.TRANSLUCENT_FLAGS_CHANGED
            self.flags = other.flags
            changes |= _WindowLayoutParams.FLAGS_CHANGED
        for name, bit in (('privateFlags', _WindowLayoutParams.PRIVATE_FLAGS_CHANGED), ('softInputMode', _WindowLayoutParams.SOFT_INPUT_MODE_CHANGED),
                          ('layoutInDisplayCutoutMode', _WindowLayoutParams.LAYOUT_CHANGED), ('gravity', _WindowLayoutParams.LAYOUT_CHANGED),
                          ('format', _WindowLayoutParams.FORMAT_CHANGED), ('windowAnimations', _WindowLayoutParams.ANIMATION_CHANGED)):
            if getattr(self, name) != getattr(other, name):
                setattr(self, name, getattr(other, name))
                changes |= bit
        if self.token is None:
            self.token = other.token
        if self.packageName is None:
            self.packageName = other.packageName
        if other.mTitle is not None and not jcollections.jequals(self.mTitle, other.mTitle):
            self.mTitle = other.mTitle
            changes |= _WindowLayoutParams.TITLE_CHANGED
        for name, bit in (('alpha', _WindowLayoutParams.ALPHA_CHANGED), ('dimAmount', _WindowLayoutParams.DIM_AMOUNT_CHANGED),
                          ('screenBrightness', _WindowLayoutParams.SCREEN_BRIGHTNESS_CHANGED), ('buttonBrightness', _WindowLayoutParams.BUTTON_BRIGHTNESS_CHANGED),
                          ('rotationAnimation', _WindowLayoutParams.ROTATION_ANIMATION_CHANGED), ('screenOrientation', _WindowLayoutParams.SCREEN_ORIENTATION_CHANGED),
                          ('preferredRefreshRate', _WindowLayoutParams.PREFERRED_REFRESH_RATE_CHANGED),
                          ('preferredDisplayModeId', _WindowLayoutParams.PREFERRED_DISPLAY_MODE_ID),
                          ('preferredMinDisplayRefreshRate', _WindowLayoutParams.PREFERRED_MIN_DISPLAY_REFRESH_RATE),
                          ('preferredMaxDisplayRefreshRate', _WindowLayoutParams.PREFERRED_MAX_DISPLAY_REFRESH_RATE),
                          ('mDisplayFlags', _WindowLayoutParams.DISPLAY_FLAGS_CHANGED)):
            if getattr(self, name) != getattr(other, name):
                setattr(self, name, getattr(other, name))
                changes |= bit
        if self.systemUiVisibility != other.systemUiVisibility or self.subtreeSystemUiVisibility != other.subtreeSystemUiVisibility:
            self.systemUiVisibility = other.systemUiVisibility
            self.subtreeSystemUiVisibility = other.subtreeSystemUiVisibility
            changes |= _WindowLayoutParams.SYSTEM_UI_VISIBILITY_CHANGED
        for name, bit in (('hasSystemUiListeners', _WindowLayoutParams.SYSTEM_UI_LISTENER_CHANGED), ('inputFeatures', _WindowLayoutParams.INPUT_FEATURES_CHANGED),
                          ('userActivityTimeout', _WindowLayoutParams.USER_ACTIVITY_TIMEOUT_CHANGED)):
            if getattr(self, name) != getattr(other, name):
                setattr(self, name, getattr(other, name))
                changes |= bit
        if not self.surfaceInsets.equals(other.surfaceInsets):
            self.surfaceInsets.set(other.surfaceInsets)
            changes |= _WindowLayoutParams.SURFACE_INSETS_CHANGED
        for name in ('hasManualSurfaceInsets', 'receiveInsetsIgnoringZOrder', 'preservePreviousSurfaceInsets'):
            if getattr(self, name) != getattr(other, name):
                setattr(self, name, getattr(other, name))
                changes |= _WindowLayoutParams.SURFACE_INSETS_CHANGED
        if self.accessibilityIdOfAnchor != other.accessibilityIdOfAnchor:
            self.accessibilityIdOfAnchor = other.accessibilityIdOfAnchor
            changes |= _WindowLayoutParams.ACCESSIBILITY_ANCHOR_CHANGED
        if other.accessibilityTitle is not None and not jcollections.jequals(self.accessibilityTitle, other.accessibilityTitle):
            self.accessibilityTitle = other.accessibilityTitle
            changes |= _WindowLayoutParams.ACCESSIBILITY_TITLE_CHANGED
        for name, bit in (('mColorMode', _WindowLayoutParams.COLOR_MODE_CHANGED), ('preferMinimalPostProcessing', _WindowLayoutParams.MINIMAL_POST_PROCESSING_PREFERENCE_CHANGED),
                          ('mBlurBehindRadius', _WindowLayoutParams.BLUR_BEHIND_RADIUS_CHANGED)):
            if getattr(self, name) != getattr(other, name):
                setattr(self, name, getattr(other, name))
                changes |= bit
        self.hideTimeoutMilliseconds = other.hideTimeoutMilliseconds
        for name in ('mFitInsetsTypes', 'mFitInsetsSides', 'mFitInsetsIgnoringVisibility', 'mWallpaperTouchEventsEnabled'):
            if getattr(self, name) != getattr(other, name):
                setattr(self, name, getattr(other, name))
                changes |= _WindowLayoutParams.LAYOUT_CHANGED
        return changes

    def describeContents(self):
        return 0

    def writeToParcel(self, out, flags):
        for value in (self.width, self.height, self.x, self.y, self.type, self.flags, self.privateFlags, self.softInputMode, self.layoutInDisplayCutoutMode,
                      self.gravity):
            out.writeInt(value)
        out.writeFloat(self.horizontalMargin)
        out.writeFloat(self.verticalMargin)
        out.writeInt(self.format)
        out.writeInt(self.windowAnimations)
        out.writeFloat(self.alpha)
        out.writeFloat(self.dimAmount)
        out.writeFloat(self.screenBrightness)
        out.writeFloat(self.buttonBrightness)
        out.writeInt(self.rotationAnimation)
        out.writeString(self.packageName)
        out.writeString(str(self.getTitle()))
        out.writeInt(self.screenOrientation)
        out.writeFloat(self.preferredRefreshRate)
        out.writeInt(self.preferredDisplayModeId)
        out.writeInt(self.systemUiVisibility)
        out.writeInt(self.subtreeSystemUiVisibility)
        out.writeBoolean(self.hasSystemUiListeners)
        out.writeInt(self.inputFeatures)
        out.writeLong(self.userActivityTimeout)

    def _read_from_parcel(self, source):
        self.width, self.height, self.x, self.y, self.type, self.flags, self.privateFlags, self.softInputMode, self.layoutInDisplayCutoutMode, \
            self.gravity = (source.readInt() for _ in range(10))
        self.horizontalMargin = float32(source.readFloat())
        self.verticalMargin = float32(source.readFloat())
        self.format = source.readInt()
        self.windowAnimations = source.readInt()
        self.alpha = float32(source.readFloat())
        self.dimAmount = float32(source.readFloat())
        self.screenBrightness = float32(source.readFloat())
        self.buttonBrightness = float32(source.readFloat())
        self.rotationAnimation = source.readInt()
        self.packageName = source.readString()
        self.mTitle = source.readString()
        self.screenOrientation = source.readInt()
        self.preferredRefreshRate = float32(source.readFloat())
        self.preferredDisplayModeId = source.readInt()
        self.systemUiVisibility = source.readInt()
        self.subtreeSystemUiVisibility = source.readInt()
        self.hasSystemUiListeners = source.readBoolean()
        self.inputFeatures = source.readInt()
        self.userActivityTimeout = source.readLong()

    def debug(self, output):
        return 'Contents of %s:' % self.toString()

    @staticmethod
    def _dimension(value):
        if value == GroupLayoutParams.MATCH_PARENT:
            return 'fill'
        if value == GroupLayoutParams.WRAP_CONTENT:
            return 'wrap'
        return str(value)

    def dumpDimensions(self, builder):
        builder.append('(%d,%d)(%sx%s)' % (self.x, self.y, _WindowLayoutParams._dimension(self.width), _WindowLayoutParams._dimension(self.height)))

    def toString(self, prefix=''):
        out = ['{(%d,%d)(%sx%s)' % (self.x, self.y, _WindowLayoutParams._dimension(self.width), _WindowLayoutParams._dimension(self.height))]
        if self.horizontalMargin != 0:
            out.append(' hm=' + float_string(self.horizontalMargin))
        if self.verticalMargin != 0:
            out.append(' vm=' + float_string(self.verticalMargin))
        if self.gravity != 0:
            out.append(' gr=' + Gravity.toString(self.gravity))
        if self.softInputMode != 0:
            out.append(' sim={' + _soft_input_mode_string(self.softInputMode) + '}')
        if self.layoutInDisplayCutoutMode != 0:
            out.append(' layoutInDisplayCutoutMode=' + {1: 'shortEdges', 2: 'never', 3: 'always'}.get(self.layoutInDisplayCutoutMode,
                                                                                                         'unknown(%d)' % self.layoutInDisplayCutoutMode))
        out.append(' ty=' + _TYPE_NAMES.get(self.type, str(self.type)))
        if self.format != PixelFormat.OPAQUE:
            out.append(' fmt=' + PixelFormat.formatToString(self.format))
        if self.windowAnimations != 0:
            out.append(' wanim=0x%x' % (self.windowAnimations & 0xffffffff))
        if self.screenOrientation != -1:
            out.append(' or=' + _orientation_string(self.screenOrientation))
        if self.alpha != 1.0:
            out.append(' alpha=' + float_string(self.alpha))
        if self.screenBrightness != -1.0:
            out.append(' sbrt=' + float_string(self.screenBrightness))
        if self.buttonBrightness != -1.0:
            out.append(' bbrt=' + float_string(self.buttonBrightness))
        if self.rotationAnimation != _WindowLayoutParams.ROTATION_ANIMATION_ROTATE:
            out.append(' rotAnim=' + {-1: 'UNSPECIFIED', 1: 'CROSSFADE', 2: 'JUMPCUT', 3: 'SEAMLESS'}.get(self.rotationAnimation, str(self.rotationAnimation)))
        if self.preferredRefreshRate != 0:
            out.append(' preferredRefreshRate=' + float_string(self.preferredRefreshRate))
        if self.preferredDisplayModeId != 0:
            out.append(' preferredDisplayMode=%d' % self.preferredDisplayModeId)
        if self.preferredMinDisplayRefreshRate != 0:
            out.append(' preferredMinDisplayRefreshRate=' + float_string(self.preferredMinDisplayRefreshRate))
        if self.preferredMaxDisplayRefreshRate != 0:
            out.append(' preferredMaxDisplayRefreshRate=' + float_string(self.preferredMaxDisplayRefreshRate))
        if self.mDisplayFlags != 0:
            out.append(' displayFlags=0x%x' % self.mDisplayFlags)
        if self.hasSystemUiListeners:
            out.append(' sysuil=true')
        if self.inputFeatures != 0:
            out.append(' if=' + ' | '.join(name for mask, name in ((1, 'INPUT_FEATURE_NO_INPUT_CHANNEL'), (2, 'INPUT_FEATURE_DISABLE_USER_ACTIVITY'),
                                                                   (4, 'INPUT_FEATURE_SPY')) if self.inputFeatures & mask))
        if self.userActivityTimeout >= 0:
            out.append(' userActivityTimeout=%d' % self.userActivityTimeout)
        if self.surfaceInsets.left != 0 or self.surfaceInsets.top != 0 or self.surfaceInsets.right != 0 or self.surfaceInsets.bottom != 0 \
                or self.hasManualSurfaceInsets or not self.preservePreviousSurfaceInsets:
            out.append(' surfaceInsets=' + self.surfaceInsets.toString())
            if self.hasManualSurfaceInsets:
                out.append(' (manual)')
            if not self.preservePreviousSurfaceInsets:
                out.append(' (!preservePreviousSurfaceInsets)')
        if self.receiveInsetsIgnoringZOrder:
            out.append(' receive insets ignoring z-order')
        if self.mColorMode != 0:
            out.append(' colorMode=' + {1: 'WIDE_COLOR_GAMUT', 2: 'HDR', 3: 'A8'}.get(self.mColorMode, 'Unknown(%d)' % self.mColorMode))
        if self.preferMinimalPostProcessing:
            out.append(' preferMinimalPostProcessing=true')
        if self.mBlurBehindRadius != 0:
            out.append(' blurBehindRadius=%d' % self.mBlurBehindRadius)
        out.append('\n' + prefix + '  fl=' + _flags_to_string(_FLAG_NAMES, self.flags & 0xffffffff))
        if self.privateFlags != 0:
            out.append('\n' + prefix + '  pfl=' + _flags_to_string(_PRIVATE_FLAG_NAMES, self.privateFlags & 0xffffffff))
        if self.systemUiVisibility != 0:
            out.append('\n' + prefix + '  sysui=' + _system_ui_string(self.systemUiVisibility))
        if self.subtreeSystemUiVisibility != 0:
            out.append('\n' + prefix + '  vsysui=' + _system_ui_string(self.subtreeSystemUiVisibility))
        if self.mFitInsetsTypes != 0:
            out.append('\n' + prefix + '  fitTypes=' + _flags_to_string(_FIT_TYPE_NAMES, self.mFitInsetsTypes))
        if self.mFitInsetsSides != WindowInsets.Side.all():
            out.append('\n' + prefix + '  fitSides=' + _flags_to_string(_FIT_SIDE_NAMES, self.mFitInsetsSides))
        if self.mFitInsetsIgnoringVisibility:
            out.append('\n' + prefix + '  fitIgnoreVis')
        out.append('}')
        return ''.join(out)


_SYSTEM_UI_NAMES = ((0x00000001, 'SYSTEM_UI_FLAG_LOW_PROFILE'), (0x00000002, 'SYSTEM_UI_FLAG_HIDE_NAVIGATION'), (0x00000004, 'SYSTEM_UI_FLAG_FULLSCREEN'),
                    (0x00000100, 'SYSTEM_UI_FLAG_LAYOUT_STABLE'), (0x00000200, 'SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION'),
                    (0x00000400, 'SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN'), (0x00000800, 'SYSTEM_UI_FLAG_IMMERSIVE'), (0x00001000, 'SYSTEM_UI_FLAG_IMMERSIVE_STICKY'),
                    (0x00002000, 'SYSTEM_UI_FLAG_LIGHT_STATUS_BAR'), (0x00000010, 'SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR'))


def _system_ui_string(value):
    names = [name for mask, name in _SYSTEM_UI_NAMES if (value & mask) == mask]
    if (value & (0x00000001 | 0x00000002 | 0x00000004)) == 0:
        names.insert(0, 'SYSTEM_UI_FLAG_VISIBLE')
    return ' '.join(names)


def _orientation_string(orientation):
    return {-2: 'SCREEN_ORIENTATION_UNSET', -1: 'SCREEN_ORIENTATION_UNSPECIFIED', 0: 'SCREEN_ORIENTATION_LANDSCAPE', 1: 'SCREEN_ORIENTATION_PORTRAIT',
            2: 'SCREEN_ORIENTATION_USER', 3: 'SCREEN_ORIENTATION_BEHIND', 4: 'SCREEN_ORIENTATION_SENSOR', 5: 'SCREEN_ORIENTATION_NOSENSOR',
            6: 'SCREEN_ORIENTATION_SENSOR_LANDSCAPE', 7: 'SCREEN_ORIENTATION_SENSOR_PORTRAIT', 8: 'SCREEN_ORIENTATION_REVERSE_LANDSCAPE',
            9: 'SCREEN_ORIENTATION_REVERSE_PORTRAIT', 10: 'SCREEN_ORIENTATION_FULL_SENSOR', 11: 'SCREEN_ORIENTATION_USER_LANDSCAPE',
            12: 'SCREEN_ORIENTATION_USER_PORTRAIT', 13: 'SCREEN_ORIENTATION_FULL_USER', 14: 'SCREEN_ORIENTATION_LOCKED'}.get(orientation, str(orientation))


def _soft_input_mode_string(mode):
    parts = []
    state = mode & 0x0f
    if state != 0:
        parts.append('state=' + {1: 'unchanged', 2: 'hidden', 3: 'always_hidden', 4: 'visible', 5: 'always_visible'}.get(state, str(state)))
    adjust = mode & 0xf0
    if adjust != 0:
        parts.append('adjust=' + {0x10: 'resize', 0x20: 'pan', 0x30: 'nothing'}.get(adjust, str(adjust)))
    if (mode & 0x100) != 0:
        parts.append('forwardNavigation')
    return ' '.join(parts)


_WindowLayoutParams.CREATOR = _LayoutParamsCreator()
WindowManager.LayoutParams = _WindowLayoutParams


@java_class('android.view.WindowManagerGlobal')
class WindowManagerGlobal(JavaObject):
    ADD_OKAY = 0
    _instance = None
    _instance_lock = threading.Lock()

    def __init__(self):
        self.mLock = threading.RLock()
        self.mViews = []
        self.mRoots = []
        self.mParams = []
        self.mDyingViews = []
        self.mHostFactory = None
        self.mFocusedRoot = None

    @staticmethod
    def getInstance():
        with WindowManagerGlobal._instance_lock:
            if WindowManagerGlobal._instance is None:
                WindowManagerGlobal._instance = WindowManagerGlobal()
            return WindowManagerGlobal._instance

    def set_host_factory(self, factory):
        with self.mLock:
            self.mHostFactory = factory

    def _create_host(self, root, params):
        with self.mLock:
            factory = self.mHostFactory
        if factory is None:
            raise _exc('android.view.WindowManager$BadTokenException', 'Unable to add window -- no window host factory is installed')
        host = factory(root, params)
        if host is None:
            raise _exc('android.view.WindowManager$BadTokenException', 'Unable to add window -- the window host factory refused the window')
        return host

    def _roots_snapshot(self):
        with self.mLock:
            return list(self.mRoots)

    def addView(self, view, params, display, parent_window, *user_id):
        if view is None:
            raise _exc('java.lang.IllegalArgumentException', 'view must not be null')
        if display is None:
            raise _exc('java.lang.IllegalArgumentException', 'display must not be null')
        if not isinstance(params, _WindowLayoutParams):
            raise _exc('java.lang.IllegalArgumentException', 'Params must be WindowManager.LayoutParams')
        window_params = params
        if parent_window is not None:
            parent_window.adjustLayoutParamsForSubWindow(window_params)
        else:
            context = view.getContext()
            if context is not None and context.getApplicationInfo().targetSdkVersion >= 14:
                window_params.flags |= _WindowLayoutParams.FLAG_HARDWARE_ACCELERATED
        with self.mLock:
            if any(item is view for item in self.mViews):
                if any(item is view for item in self.mDyingViews):
                    self.mRoots[self._find_view_locked(view, True)]._do_die()
                else:
                    raise _exc('java.lang.IllegalStateException', 'View %s has already been added to the window manager.' % view.toString())
            root = ViewRootImpl(view.getContext(), display)
            view.setLayoutParams(window_params)
            self.mViews.append(view)
            self.mRoots.append(root)
            self.mParams.append(window_params)
        try:
            root.setView(view, window_params, parent_window.getDecorView() if parent_window is not None else None)
        except BaseException:
            with self.mLock:
                index = self._find_view_locked(view, False)
                if index >= 0:
                    self._remove_view_locked(index, True)
            raise
        if (window_params.flags & _WindowLayoutParams.FLAG_NOT_FOCUSABLE) == 0:
            self._give_focus(root)

    def _give_focus(self, root):
        with self.mLock:
            previous = self.mFocusedRoot
            self.mFocusedRoot = root
        if previous is not None and previous is not root:
            previous.window_focus_changed(False)
        root.window_focus_changed(True)

    def updateViewLayout(self, view, params):
        if view is None:
            raise _exc('java.lang.IllegalArgumentException', 'view must not be null')
        if not isinstance(params, _WindowLayoutParams):
            raise _exc('java.lang.IllegalArgumentException', 'Params must be WindowManager.LayoutParams')
        view.setLayoutParams(params)
        with self.mLock:
            index = self._find_view_locked(view, True)
            root = self.mRoots[index]
            self.mParams[index] = params
        root.setLayoutParams(params, False)

    def removeView(self, view, immediate):
        if view is None:
            raise _exc('java.lang.IllegalArgumentException', 'view must not be null')
        with self.mLock:
            index = self._find_view_locked(view, True)
            current = self.mRoots[index].getView()
            self._remove_view_locked(index, immediate)
            if current is view:
                return
        raise _exc('java.lang.IllegalStateException', 'Calling with view %s but the ViewAncestor is attached to %s' % (view.toString(), current.toString()))

    def _remove_view_locked(self, index, immediate):
        root = self.mRoots[index]
        view = root.getView()
        if root.mKeyboardView is not None:
            root.hide_soft_input()
        deferred = root.die(immediate)
        if view is not None:
            if deferred:
                self.mDyingViews.append(view)

    def _do_remove_view(self, root):
        focus_next = None
        with self.mLock:
            for index, item in enumerate(self.mRoots):
                if item is root:
                    del self.mRoots[index]
                    del self.mParams[index]
                    view = self.mViews.pop(index)
                    self.mDyingViews = [dying for dying in self.mDyingViews if dying is not view]
                    break
            if self.mFocusedRoot is root:
                self.mFocusedRoot = None
                for index in range(len(self.mRoots) - 1, -1, -1):
                    if (self.mParams[index].flags & _WindowLayoutParams.FLAG_NOT_FOCUSABLE) == 0:
                        focus_next = self.mRoots[index]
                        break
        if focus_next is not None:
            self._give_focus(focus_next)

    def _find_view_locked(self, view, required):
        for index, item in enumerate(self.mViews):
            if item is view:
                return index
        if required:
            raise _exc('java.lang.IllegalArgumentException', 'View=%s not attached to window manager' % view.toString())
        return -1

    def getRootViews(self, token):
        with self.mLock:
            return [root.getView() for root in self.mRoots if root.getView() is not None]

    def getWindowView(self, window_token):
        with self.mLock:
            for root in self.mRoots:
                if root is window_token:
                    return root.getView()
        return None

    def closeAll(self, token, who, what):
        for root in self._roots_snapshot():
            if token is None or root.mAttachInfo.mPanelParentWindowToken is token or root is token:
                view = root.getView()
                if view is not None:
                    self.removeView(view, False)


@java_class('android.view.WindowManagerImpl')
class WindowManagerImpl(WindowManager):
    def __init__(self, context, parent_window=None):
        self.mContext = context
        self.mParentWindow = parent_window
        self.mGlobal = WindowManagerGlobal.getInstance()

    def createLocalWindowManager(self, parent_window):
        return WindowManagerImpl(self.mContext, parent_window)

    def createWindowContextWindowManager(self, context):
        return WindowManagerImpl(context, self.mParentWindow)

    def _display(self):
        return jvm.find_class('android.view.Display')._python_class()

    def addView(self, view, params):
        self.mGlobal.addView(view, params, self._display(), self.mParentWindow)

    def updateViewLayout(self, view, params):
        self.mGlobal.updateViewLayout(view, params)

    def removeView(self, view):
        self.mGlobal.removeView(view, False)

    def removeViewImmediate(self, view):
        self.mGlobal.removeView(view, True)

    def getDefaultDisplay(self):
        return self._display()

