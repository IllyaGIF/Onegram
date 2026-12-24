from onegram import jcollections
from onegram.emulation.android_view_input import abstract, call, class_name
from onegram.jvm import JavaObject, java_class, java_interface


def _exc(name, message=None):
    return jcollections._exc(name, message)


@java_interface('android.view.ViewTreeObserver$OnWindowAttachListener')
class OnWindowAttachListener(JavaObject):
    def onWindowAttached(self):
        raise abstract('void android.view.ViewTreeObserver$OnWindowAttachListener.onWindowAttached()')

    def onWindowDetached(self):
        raise abstract('void android.view.ViewTreeObserver$OnWindowAttachListener.onWindowDetached()')


@java_interface('android.view.ViewTreeObserver$OnWindowFocusChangeListener')
class OnWindowFocusChangeListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onWindowFocusChanged(self, has_focus):
        raise abstract('void android.view.ViewTreeObserver$OnWindowFocusChangeListener.onWindowFocusChanged(boolean)')


@java_interface('android.view.ViewTreeObserver$OnWindowVisibilityChangeListener')
class OnWindowVisibilityChangeListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onWindowVisibilityChanged(self, visibility):
        raise abstract('void android.view.ViewTreeObserver$OnWindowVisibilityChangeListener.onWindowVisibilityChanged(int)')


@java_interface('android.view.ViewTreeObserver$OnGlobalFocusChangeListener')
class OnGlobalFocusChangeListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onGlobalFocusChanged(self, old_focus, new_focus):
        raise abstract('void android.view.ViewTreeObserver$OnGlobalFocusChangeListener.onGlobalFocusChanged(android.view.View, '
                       'android.view.View)')


@java_interface('android.view.ViewTreeObserver$OnGlobalLayoutListener')
class OnGlobalLayoutListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onGlobalLayout(self):
        raise abstract('void android.view.ViewTreeObserver$OnGlobalLayoutListener.onGlobalLayout()')


@java_interface('android.view.ViewTreeObserver$OnPreDrawListener')
class OnPreDrawListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onPreDraw(self):
        raise abstract('boolean android.view.ViewTreeObserver$OnPreDrawListener.onPreDraw()')


@java_interface('android.view.ViewTreeObserver$OnDrawListener')
class OnDrawListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onDraw(self):
        raise abstract('void android.view.ViewTreeObserver$OnDrawListener.onDraw()')


@java_interface('android.view.ViewTreeObserver$OnTouchModeChangeListener')
class OnTouchModeChangeListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onTouchModeChanged(self, in_touch_mode):
        raise abstract('void android.view.ViewTreeObserver$OnTouchModeChangeListener.onTouchModeChanged(boolean)')


@java_interface('android.view.ViewTreeObserver$OnScrollChangedListener')
class OnScrollChangedListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onScrollChanged(self):
        raise abstract('void android.view.ViewTreeObserver$OnScrollChangedListener.onScrollChanged()')


@java_interface('android.view.ViewTreeObserver$OnWindowShownListener')
class OnWindowShownListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onWindowShown(self):
        raise abstract('void android.view.ViewTreeObserver$OnWindowShownListener.onWindowShown()')


@java_interface('android.view.ViewTreeObserver$OnComputeInternalInsetsListener')
class OnComputeInternalInsetsListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onComputeInternalInsets(self, info):
        raise abstract('void android.view.ViewTreeObserver$OnComputeInternalInsetsListener.onComputeInternalInsets('
                       'android.view.ViewTreeObserver$InternalInsetsInfo)')


@java_interface('android.view.ViewTreeObserver$OnEnterAnimationCompleteListener')
class OnEnterAnimationCompleteListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onEnterAnimationComplete(self):
        raise abstract('void android.view.ViewTreeObserver$OnEnterAnimationCompleteListener.onEnterAnimationComplete()')


@java_class('android.view.ViewTreeObserver$InternalInsetsInfo')
class InternalInsetsInfo(JavaObject):
    TOUCHABLE_INSETS_FRAME = 0
    TOUCHABLE_INSETS_CONTENT = 1
    TOUCHABLE_INSETS_VISIBLE = 2
    TOUCHABLE_INSETS_REGION = 3

    def __init__(self):
        from onegram.emulation.android_graphics_geometry import Region
        from onegram.emulation.android_graphics_rect import Rect
        self.contentInsets = Rect()
        self.visibleInsets = Rect()
        self.touchableRegion = Region()
        self.mTouchableInsets = InternalInsetsInfo.TOUCHABLE_INSETS_FRAME

    def setTouchableInsets(self, value):
        self.mTouchableInsets = int(value)

    def reset(self):
        self.contentInsets.setEmpty()
        self.visibleInsets.setEmpty()
        self.touchableRegion.setEmpty()
        self.mTouchableInsets = InternalInsetsInfo.TOUCHABLE_INSETS_FRAME

    def isEmpty(self):
        return (self.contentInsets.isEmpty() and self.visibleInsets.isEmpty() and self.touchableRegion.isEmpty()
                and self.mTouchableInsets == InternalInsetsInfo.TOUCHABLE_INSETS_FRAME)

    def hashCode(self):
        result = self.contentInsets.hashCode()
        result = jcollections._int32(31 * result + self.visibleInsets.hashCode())
        result = jcollections._int32(31 * result + self.touchableRegion.hashCode())
        return jcollections._int32(31 * result + self.mTouchableInsets)

    def equals(self, other):
        if self is other:
            return True
        if other is None or type(other) is not type(self):
            return False
        return (self.mTouchableInsets == other.mTouchableInsets and self.contentInsets.equals(other.contentInsets)
                and self.visibleInsets.equals(other.visibleInsets) and self.touchableRegion.equals(other.touchableRegion))

    def set(self, other):
        self.contentInsets.set(other.contentInsets)
        self.visibleInsets.set(other.visibleInsets)
        self.touchableRegion.set(other.touchableRegion)
        self.mTouchableInsets = other.mTouchableInsets


class _CopyOnWriteArray(object):
    def __init__(self):
        self._data = []
        self._copy = None
        self._start = False

    def _array(self):
        if self._start:
            if self._copy is None:
                self._copy = list(self._data)
            return self._copy
        return self._data

    def start(self):
        if self._start:
            raise _exc('java.lang.IllegalStateException', 'Iteration already started')
        self._start = True
        self._copy = None
        return list(self._data)

    def end(self):
        if not self._start:
            raise _exc('java.lang.IllegalStateException', 'Iteration not started')
        self._start = False
        if self._copy is not None:
            self._data = self._copy
        self._copy = None

    def size(self):
        return len(self._array())

    def add(self, item):
        self._array().append(item)

    def add_all(self, other):
        self._array().extend(other._data)

    def remove(self, item):
        array = self._array()
        for index, value in enumerate(array):
            if value is item:
                del array[index]
                return

    def clear(self):
        del self._array()[:]


class _CopyOnWriteArrayList(object):
    def __init__(self):
        self._data = []

    def add(self, item):
        self._data = self._data + [item]

    def add_all(self, other):
        self._data = self._data + list(other._data)

    def remove(self, item):
        for index, value in enumerate(self._data):
            if value is item or value == item:
                self._data = self._data[:index] + self._data[index + 1:]
                return True
        return False

    def snapshot(self):
        return self._data

    def size(self):
        return len(self._data)


_ARRAY_FIELDS = ('mOnGlobalLayoutListeners', 'mOnComputeInternalInsetsListeners', 'mOnScrollChangedListeners', 'mOnPreDrawListeners',
                 'mOnWindowShownListeners', 'mGestureExclusionListeners')
_LIST_FIELDS = ('mOnWindowAttachListeners', 'mOnWindowFocusListeners', 'mOnWindowVisibilityListeners', 'mOnGlobalFocusListeners',
                'mOnTouchModeChangeListeners', 'mOnEnterAnimationCompleteListeners')


@java_class('android.view.ViewTreeObserver')
class ViewTreeObserver(JavaObject):
    OnWindowAttachListener = OnWindowAttachListener
    OnWindowFocusChangeListener = OnWindowFocusChangeListener
    OnWindowVisibilityChangeListener = OnWindowVisibilityChangeListener
    OnGlobalFocusChangeListener = OnGlobalFocusChangeListener
    OnGlobalLayoutListener = OnGlobalLayoutListener
    OnPreDrawListener = OnPreDrawListener
    OnDrawListener = OnDrawListener
    OnTouchModeChangeListener = OnTouchModeChangeListener
    OnScrollChangedListener = OnScrollChangedListener
    OnWindowShownListener = OnWindowShownListener
    OnComputeInternalInsetsListener = OnComputeInternalInsetsListener
    OnEnterAnimationCompleteListener = OnEnterAnimationCompleteListener
    InternalInsetsInfo = InternalInsetsInfo

    def __init__(self, context=None):
        for name in _ARRAY_FIELDS + _LIST_FIELDS:
            setattr(self, name, None)
        self.mInDispatchOnDraw = False
        self.mOnDrawListeners = None
        self.mOnFrameCommitListeners = None
        self.mWindowShown = False
        self.mLastDispatchOnPreDrawCanceledReason = None
        self.mAlive = True

    def merge(self, observer):
        for name in _ARRAY_FIELDS + _LIST_FIELDS:
            theirs = getattr(observer, name)
            if theirs is not None:
                mine = getattr(self, name)
                if mine is not None:
                    mine.add_all(theirs)
                else:
                    setattr(self, name, theirs)
        if observer.mOnDrawListeners is not None:
            if self.mOnDrawListeners is not None:
                self.mOnDrawListeners.extend(observer.mOnDrawListeners)
            else:
                self.mOnDrawListeners = observer.mOnDrawListeners
        if observer.mOnFrameCommitListeners is not None:
            if self.mOnFrameCommitListeners is not None:
                self.mOnFrameCommitListeners.extend(observer.captureFrameCommitCallbacks())
            else:
                self.mOnFrameCommitListeners = observer.captureFrameCommitCallbacks()
        observer._kill()

    def _check_alive(self):
        if not self.mAlive:
            raise _exc('java.lang.IllegalStateException', 'This ViewTreeObserver is not alive, call getViewTreeObserver() again')

    def isAlive(self):
        return self.mAlive

    def _kill(self):
        self.mAlive = False

    def _add_list(self, name, listener):
        self._check_alive()
        listeners = getattr(self, name)
        if listeners is None:
            listeners = _CopyOnWriteArrayList()
            setattr(self, name, listeners)
        listeners.add(listener)

    def _add_array(self, name, listener):
        self._check_alive()
        listeners = getattr(self, name)
        if listeners is None:
            listeners = _CopyOnWriteArray()
            setattr(self, name, listeners)
        listeners.add(listener)

    def _remove(self, name, listener):
        self._check_alive()
        listeners = getattr(self, name)
        if listeners is None:
            return
        listeners.remove(listener)

    def addOnWindowAttachListener(self, listener):
        self._add_list('mOnWindowAttachListeners', listener)

    def removeOnWindowAttachListener(self, listener):
        self._remove('mOnWindowAttachListeners', listener)

    def addOnWindowFocusChangeListener(self, listener):
        self._add_list('mOnWindowFocusListeners', listener)

    def removeOnWindowFocusChangeListener(self, listener):
        self._remove('mOnWindowFocusListeners', listener)

    def addOnWindowVisibilityChangeListener(self, listener):
        self._add_list('mOnWindowVisibilityListeners', listener)

    def removeOnWindowVisibilityChangeListener(self, listener):
        self._remove('mOnWindowVisibilityListeners', listener)

    def addOnGlobalFocusChangeListener(self, listener):
        self._add_list('mOnGlobalFocusListeners', listener)

    def removeOnGlobalFocusChangeListener(self, listener):
        self._remove('mOnGlobalFocusListeners', listener)

    def addOnGlobalLayoutListener(self, listener):
        self._add_array('mOnGlobalLayoutListeners', listener)

    def removeGlobalOnLayoutListener(self, listener):
        self.removeOnGlobalLayoutListener(listener)

    def removeOnGlobalLayoutListener(self, listener):
        self._remove('mOnGlobalLayoutListeners', listener)

    def addOnPreDrawListener(self, listener):
        self._add_array('mOnPreDrawListeners', listener)

    def removeOnPreDrawListener(self, listener):
        self._remove('mOnPreDrawListeners', listener)

    def addOnWindowShownListener(self, listener):
        self._add_array('mOnWindowShownListeners', listener)
        if self.mWindowShown:
            call(listener, 'onWindowShown')

    def removeOnWindowShownListener(self, listener):
        self._remove('mOnWindowShownListeners', listener)

    def addOnDrawListener(self, listener):
        self._check_alive()
        if self.mOnDrawListeners is None:
            self.mOnDrawListeners = []
        if self.mInDispatchOnDraw:
            raise _exc('java.lang.IllegalStateException', 'Cannot call addOnDrawListener inside of onDraw')
        self.mOnDrawListeners.append(listener)

    def removeOnDrawListener(self, listener):
        self._check_alive()
        if self.mOnDrawListeners is None:
            return
        if self.mInDispatchOnDraw:
            raise _exc('java.lang.IllegalStateException', 'Cannot call removeOnDrawListener inside of onDraw')
        for index, value in enumerate(self.mOnDrawListeners):
            if value is listener:
                del self.mOnDrawListeners[index]
                return

    def registerFrameCommitCallback(self, callback):
        self._check_alive()
        if callback is None:
            raise _exc('java.lang.NullPointerException')
        if self.mOnFrameCommitListeners is None:
            self.mOnFrameCommitListeners = []
        self.mOnFrameCommitListeners.append(callback)

    def captureFrameCommitCallbacks(self):
        result = self.mOnFrameCommitListeners
        self.mOnFrameCommitListeners = None
        return result

    def unregisterFrameCommitCallback(self, callback):
        self._check_alive()
        if self.mOnFrameCommitListeners is None:
            return False
        for index, value in enumerate(self.mOnFrameCommitListeners):
            if value is callback:
                del self.mOnFrameCommitListeners[index]
                return True
        return False

    def addOnScrollChangedListener(self, listener):
        self._add_array('mOnScrollChangedListeners', listener)

    def removeOnScrollChangedListener(self, listener):
        self._remove('mOnScrollChangedListeners', listener)

    def addOnTouchModeChangeListener(self, listener):
        self._add_list('mOnTouchModeChangeListeners', listener)

    def removeOnTouchModeChangeListener(self, listener):
        self._remove('mOnTouchModeChangeListeners', listener)

    def addOnComputeInternalInsetsListener(self, listener):
        self._add_array('mOnComputeInternalInsetsListeners', listener)

    def removeOnComputeInternalInsetsListener(self, listener):
        self._remove('mOnComputeInternalInsetsListeners', listener)

    def addOnEnterAnimationCompleteListener(self, listener):
        self._add_list('mOnEnterAnimationCompleteListeners', listener)

    def removeOnEnterAnimationCompleteListener(self, listener):
        self._remove('mOnEnterAnimationCompleteListeners', listener)

    def addOnSystemGestureExclusionRectsChangedListener(self, listener):
        self._add_array('mGestureExclusionListeners', listener)

    def removeOnSystemGestureExclusionRectsChangedListener(self, listener):
        self._remove('mGestureExclusionListeners', listener)

    def _dispatch_list(self, name, method, *arguments):
        listeners = getattr(self, name)
        if listeners is not None and listeners.size() > 0:
            for listener in listeners.snapshot():
                call(listener, method, *arguments)

    def _dispatch_array(self, name, method, *arguments):
        listeners = getattr(self, name)
        results = []
        if listeners is not None and listeners.size() > 0:
            access = listeners.start()
            try:
                for listener in access:
                    results.append((listener, call(listener, method, *arguments)))
            finally:
                listeners.end()
        return results

    def dispatchOnWindowAttachedChange(self, attached):
        self._dispatch_list('mOnWindowAttachListeners', 'onWindowAttached' if attached else 'onWindowDetached')

    def dispatchOnWindowFocusChange(self, has_focus):
        self._dispatch_list('mOnWindowFocusListeners', 'onWindowFocusChanged', bool(has_focus))

    def dispatchOnWindowVisibilityChange(self, visibility):
        self._dispatch_list('mOnWindowVisibilityListeners', 'onWindowVisibilityChanged', int(visibility))

    def dispatchOnGlobalFocusChange(self, old_focus, new_focus):
        self._dispatch_list('mOnGlobalFocusListeners', 'onGlobalFocusChanged', old_focus, new_focus)

    def dispatchOnGlobalLayout(self):
        self._dispatch_array('mOnGlobalLayoutListeners', 'onGlobalLayout')

    def hasOnPreDrawListeners(self):
        return self.mOnPreDrawListeners is not None and self.mOnPreDrawListeners.size() > 0

    def dispatchOnPreDraw(self):
        self.mLastDispatchOnPreDrawCanceledReason = None
        cancel = False
        listeners = self.mOnPreDrawListeners
        if listeners is not None and listeners.size() > 0:
            access = listeners.start()
            try:
                for listener in access:
                    cancel |= not call(listener, 'onPreDraw')
                    if cancel:
                        self.mLastDispatchOnPreDrawCanceledReason = class_name(listener)
            finally:
                listeners.end()
        return cancel

    def getLastDispatchOnPreDrawCanceledReason(self):
        return self.mLastDispatchOnPreDrawCanceledReason

    def dispatchOnWindowShown(self):
        self.mWindowShown = True
        self._dispatch_array('mOnWindowShownListeners', 'onWindowShown')

    def dispatchOnDraw(self):
        if self.mOnDrawListeners is not None:
            self.mInDispatchOnDraw = True
            try:
                listeners = self.mOnDrawListeners
                count = len(listeners)
                for index in range(count):
                    call(listeners[index], 'onDraw')
            finally:
                self.mInDispatchOnDraw = False

    def dispatchOnTouchModeChanged(self, in_touch_mode):
        self._dispatch_list('mOnTouchModeChangeListeners', 'onTouchModeChanged', bool(in_touch_mode))

    def dispatchOnScrollChanged(self):
        self._dispatch_array('mOnScrollChangedListeners', 'onScrollChanged')

    def hasComputeInternalInsetsListeners(self):
        return self.mOnComputeInternalInsetsListeners is not None and self.mOnComputeInternalInsetsListeners.size() > 0

    def dispatchOnComputeInternalInsets(self, info):
        self._dispatch_array('mOnComputeInternalInsetsListeners', 'onComputeInternalInsets', info)

    def dispatchOnEnterAnimationComplete(self):
        self._dispatch_list('mOnEnterAnimationCompleteListeners', 'onEnterAnimationComplete')

    def dispatchOnSystemGestureExclusionRectsChanged(self, rects):
        self._dispatch_array('mGestureExclusionListeners', 'accept', rects)
