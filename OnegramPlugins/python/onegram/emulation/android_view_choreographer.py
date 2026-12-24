import contextlib
import threading
import time
import weakref

from onegram import jcollections, jvm, lifecycle, scope
from onegram.emulation.android_view_input import abstract, call
from onegram.jvm import JavaObject, java_class, java_interface

NANOS_PER_MS = 1000000
DEFAULT_REFRESH_RATE = 60.0


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _now_nanos():
    return time.monotonic_ns()


def _uptime_millis():
    return int(time.monotonic() * 1000)


class _Token(object):
    def __init__(self, name):
        self._name = name

    def toString(self):
        return self._name

    def __repr__(self):
        return self._name


FRAME_CALLBACK_TOKEN = _Token('FRAME_CALLBACK_TOKEN')
VSYNC_CALLBACK_TOKEN = _Token('VSYNC_CALLBACK_TOKEN')


@java_interface('android.view.Choreographer$FrameCallback')
class FrameCallback(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def doFrame(self, frame_time_nanos):
        raise abstract('void android.view.Choreographer$FrameCallback.doFrame(long)')


@java_interface('android.view.Choreographer$VsyncCallback')
class VsyncCallback(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onVsync(self, data):
        raise abstract('void android.view.Choreographer$VsyncCallback.onVsync(android.view.Choreographer$FrameData)')


@java_class('android.view.Choreographer$FrameTimeline')
class FrameTimeline(JavaObject):
    def __init__(self):
        self.mVsyncId = -1
        self.mExpectedPresentationTimeNanos = -1
        self.mDeadlineNanos = -1
        self.mInCallback = False

    def _check(self):
        if not self.mInCallback:
            raise _exc('java.lang.IllegalStateException', 'FrameTimeline is not valid outside of the vsync callback')

    def update(self, vsync_id, expected_presentation, deadline):
        self.mVsyncId = vsync_id
        self.mExpectedPresentationTimeNanos = expected_presentation
        self.mDeadlineNanos = deadline

    def getVsyncId(self):
        self._check()
        return self.mVsyncId

    def getExpectedPresentationTimeNanos(self):
        self._check()
        return self.mExpectedPresentationTimeNanos

    def getDeadlineNanos(self):
        self._check()
        return self.mDeadlineNanos


@java_class('android.view.Choreographer$FrameData')
class FrameData(JavaObject):
    def __init__(self):
        self.mFrameTimeNanos = 0
        self.mInCallback = False
        self.mFrameTimeline = FrameTimeline()

    def _check(self):
        if not self.mInCallback:
            raise _exc('java.lang.IllegalStateException', 'FrameData is not valid outside of the vsync callback')

    def getFrameTimeNanos(self):
        self._check()
        return self.mFrameTimeNanos

    def getFrameTimelines(self):
        self._check()
        return jvm.array_type('android.view.Choreographer$FrameTimeline')([self.mFrameTimeline])

    def getPreferredFrameTimeline(self):
        self._check()
        return self.mFrameTimeline

    def _set_in_callback(self, value):
        self.mInCallback = value
        self.mFrameTimeline.mInCallback = value

    def _update(self, frame_time_nanos, vsync_id, interval):
        self.mFrameTimeNanos = frame_time_nanos
        self.mFrameTimeline.update(vsync_id, frame_time_nanos + interval, frame_time_nanos + interval)


class _CallbackRecord(object):
    __slots__ = ('next', 'dueTime', 'action', 'token', 'plugin_token', 'context')

    def __init__(self):
        self.next = None
        self.dueTime = 0
        self.action = None
        self.token = None
        self.plugin_token = None
        self.context = None

    def run(self, frame_data):
        if not lifecycle.active(self.plugin_token):
            return
        def invoke():
            frame_data._set_in_callback(True)
            try:
                if self.token is VSYNC_CALLBACK_TOKEN:
                    call(self.action, 'onVsync', frame_data)
                elif self.token is FRAME_CALLBACK_TOKEN:
                    call(self.action, 'doFrame', frame_data.getFrameTimeNanos())
                else:
                    call(self.action, 'run')
            finally:
                frame_data._set_in_callback(False)
        if self.context is not None:
            self.context.run(invoke)
        else:
            invoke()


class _CallbackQueue(object):
    def __init__(self, owner):
        self._owner = owner
        self.head = None

    def has_due_callbacks(self, now):
        return self.head is not None and self.head.dueTime <= now

    def extract_due_callbacks(self, now):
        callbacks = self.head
        if callbacks is None or callbacks.dueTime > now:
            return None
        last = callbacks
        following = last.next
        while following is not None:
            if following.dueTime > now:
                last.next = None
                break
            last = following
            following = following.next
        self.head = following
        return callbacks

    def add_callback(self, due_time, action, token, plugin_token, context):
        callback = self._owner._obtain_callback(due_time, action, token, plugin_token, context)
        entry = self.head
        if entry is None:
            self.head = callback
            return
        if due_time < entry.dueTime:
            callback.next = entry
            self.head = callback
            return
        while entry.next is not None:
            if due_time < entry.next.dueTime:
                callback.next = entry.next
                break
            entry = entry.next
        entry.next = callback

    def remove_callbacks(self, action, token):
        predecessor = None
        callback = self.head
        while callback is not None:
            following = callback.next
            if (action is None or callback.action is action) and (token is None or callback.token is token):
                if predecessor is not None:
                    predecessor.next = following
                else:
                    self.head = following
                self._owner._recycle_callback(callback)
            else:
                predecessor = callback
            callback = following

    def remove_owner(self, record):
        predecessor = None
        callback = self.head
        while callback is not None:
            following = callback.next
            if lifecycle.belongs(callback.plugin_token, record):
                if predecessor is None:
                    self.head = following
                else:
                    predecessor.next = following
                self._owner._recycle_callback(callback)
            else:
                predecessor = callback
            callback = following


class _FrameDisplayEventReceiver(object):
    def __init__(self, choreographer):
        self._choreographer = weakref.ref(choreographer)
        self._lock = threading.Lock()
        self._requested = False
        self._pending = False
        self._timestamp = 0
        self._frame = 0
        self._fallback_scheduled = False

    def schedule_vsync(self):
        choreographer = self._choreographer()
        with self._lock:
            self._requested = True
            sources = list(choreographer._vsync_sources)
        if sources:
            for source in sources:
                source.request_vsync()
            return
        self._schedule_fallback(choreographer)

    def _schedule_fallback(self, choreographer):
        with self._lock:
            if self._fallback_scheduled:
                return
            self._fallback_scheduled = True
        interval = choreographer.mFrameIntervalNanos
        now = _now_nanos()
        last = choreographer.mLastFrameTimeNanos
        target = now if last <= 0 else max(now, last + interval)
        with scope.plugin(None), scope.account(None):
            choreographer.mHandler.postAtTime(self._fallback_tick, target // NANOS_PER_MS)

    def _fallback_tick(self):
        with self._lock:
            self._fallback_scheduled = False
        self.deliver(_now_nanos())

    def deliver(self, timestamp_nanos):
        choreographer = self._choreographer()
        if choreographer is None:
            return
        with self._lock:
            if not self._requested:
                return
            self._requested = False
        self.on_vsync(int(timestamp_nanos))

    def on_vsync(self, timestamp_nanos):
        choreographer = self._choreographer()
        now = _now_nanos()
        if timestamp_nanos > now:
            timestamp_nanos = now
        with self._lock:
            self._pending = True
            self._timestamp = timestamp_nanos
            self._frame += 1
        from onegram.emulation.android_os import Message
        message = Message.obtain(choreographer.mHandler, self.run)
        message.setAsynchronous(True)
        with scope.plugin(None), scope.account(None):
            choreographer.mHandler.sendMessageAtTime(message, timestamp_nanos // NANOS_PER_MS)

    def run(self):
        with self._lock:
            self._pending = False
            timestamp, frame = self._timestamp, self._frame
        choreographer = self._choreographer()
        if choreographer is not None:
            choreographer.doFrame(timestamp, frame)


def _frame_handler_class():
    from onegram.emulation.android_os import Handler

    class FrameHandler(Handler):
        def __init__(self, looper, owner):
            Handler.__init__(self, looper)
            self._owner = weakref.ref(owner)

        def handleMessage(self, message):
            owner = self._owner()
            if owner is None:
                return
            if message.what == Choreographer.MSG_DO_FRAME:
                owner.doFrame(_now_nanos(), 0)
            elif message.what == Choreographer.MSG_DO_SCHEDULE_VSYNC:
                owner._do_schedule_vsync()
            elif message.what == Choreographer.MSG_DO_SCHEDULE_CALLBACK:
                owner._do_schedule_callback(message.arg1)
    return FrameHandler


_frame_handler = []


def _animation_utils():
    return jvm.find_class('android.view.animation.AnimationUtils')


@java_class('android.view.Choreographer')
class Choreographer(JavaObject):
    CALLBACK_INPUT = 0
    CALLBACK_ANIMATION = 1
    CALLBACK_INSETS_ANIMATION = 2
    CALLBACK_TRAVERSAL = 3
    CALLBACK_COMMIT = 4
    CALLBACK_LAST = CALLBACK_COMMIT
    MSG_DO_FRAME = 0
    MSG_DO_SCHEDULE_VSYNC = 1
    MSG_DO_SCHEDULE_CALLBACK = 2
    DEFAULT_FRAME_DELAY = 10
    SKIPPED_FRAME_WARNING_LIMIT = 30
    FrameCallback = FrameCallback
    VsyncCallback = VsyncCallback
    FrameData = FrameData
    FrameTimeline = FrameTimeline
    _instances = {}
    _instances_lock = threading.Lock()
    _main_instance = None
    sFrameDelay = DEFAULT_FRAME_DELAY

    def __init__(self, looper):
        if not _frame_handler:
            _frame_handler.append(_frame_handler_class())
        self.mLock = threading.RLock()
        self.mLooper = looper
        with scope.plugin(None), scope.account(None):
            self.mHandler = _frame_handler[0](looper, self)
        self.mDisplayEventReceiver = _FrameDisplayEventReceiver(self)
        self.mCallbackPool = None
        self.mCallbackQueues = [_CallbackQueue(self) for _index in range(Choreographer.CALLBACK_LAST + 1)]
        self.mFrameScheduled = False
        self.mCallbacksRunning = False
        self.mLastFrameTimeNanos = -9223372036854775808
        self.mFrameIntervalNanos = int(1000000000 / DEFAULT_REFRESH_RATE)
        self.mLastFrameIntervalNanos = 0
        self.mFrameData = FrameData()
        self.mFPSDivisor = 1
        self._vsync_sources = []
        self._vsync_id = 0

    @staticmethod
    def getInstance():
        from onegram.emulation.android_os import Looper
        looper = Looper.myLooper()
        if looper is None:
            raise _exc('java.lang.IllegalStateException', 'The current thread must have a looper!')
        return Choreographer.for_looper(looper)

    @staticmethod
    def for_looper(looper):
        from onegram.emulation.android_os import Looper
        with Choreographer._instances_lock:
            instance = Choreographer._instances.get(id(looper))
            if instance is None or instance.mLooper is not looper:
                instance = Choreographer(looper)
                Choreographer._instances[id(looper)] = instance
                if looper is Looper.getMainLooper():
                    Choreographer._main_instance = instance
            return instance

    @staticmethod
    def getSfInstance():
        return Choreographer.getInstance()

    @staticmethod
    def getMainThreadInstance():
        return Choreographer._main_instance

    @staticmethod
    def releaseInstance():
        from onegram.emulation.android_os import Looper
        looper = Looper.myLooper()
        with Choreographer._instances_lock:
            Choreographer._instances.pop(id(looper), None)

    def add_vsync_source(self, source):
        with self.mLock:
            if source not in self._vsync_sources:
                self._vsync_sources.append(source)
            scheduled = self.mFrameScheduled
        if scheduled:
            self.mDisplayEventReceiver.schedule_vsync()

    def remove_vsync_source(self, source):
        with self.mLock:
            if source in self._vsync_sources:
                self._vsync_sources.remove(source)

    def on_vsync(self, frame_time_nanos):
        self.mDisplayEventReceiver.deliver(frame_time_nanos)

    def set_refresh_rate(self, rate):
        with self.mLock:
            self.mFrameIntervalNanos = int(1000000000 / float(rate)) if rate > 0 else self.mFrameIntervalNanos

    def isTheLooperSame(self, looper):
        return self.mLooper is looper

    @staticmethod
    def getFrameDelay():
        return Choreographer.sFrameDelay

    @staticmethod
    def setFrameDelay(delay):
        Choreographer.sFrameDelay = int(delay)

    @staticmethod
    def subtractFrameDelay(delay):
        frame_delay = Choreographer.sFrameDelay
        return 0 if delay <= frame_delay else delay - frame_delay

    def getFrameIntervalNanos(self):
        with self.mLock:
            return self.mLastFrameIntervalNanos

    def postCallback(self, callback_type, action, token):
        self.postCallbackDelayed(callback_type, action, token, 0)

    def postCallbackDelayed(self, callback_type, action, token, delay):
        if action is None:
            raise _exc('java.lang.IllegalArgumentException', 'action must not be null')
        if callback_type < 0 or callback_type > Choreographer.CALLBACK_LAST:
            raise _exc('java.lang.IllegalArgumentException', 'callbackType is invalid')
        self._post_callback(int(callback_type), action, token, int(delay))

    def _post_callback(self, callback_type, action, token, delay):
        plugin_token = lifecycle.capture()
        record = lifecycle.owner(plugin_token)
        guard = record.thread_lock if record is not None else contextlib.nullcontext()
        with guard:
            if not lifecycle.active(plugin_token):
                return
            with self.mLock:
                now = _uptime_millis()
                due = now + delay
                self.mCallbackQueues[callback_type].add_callback(due, action, token, plugin_token, scope.capture())
                if due <= now:
                    self._schedule_frame(now)
                else:
                    message = self.mHandler.obtainMessage(Choreographer.MSG_DO_SCHEDULE_CALLBACK, action)
                    message.arg1 = callback_type
                    message.setAsynchronous(True)
                    message._associated_token = plugin_token
                    with scope.plugin(None), scope.account(None):
                        self.mHandler.sendMessageAtTime(message, due)

    def postVsyncCallback(self, callback):
        if callback is None:
            raise _exc('java.lang.IllegalArgumentException', 'callback must not be null')
        self._post_callback(Choreographer.CALLBACK_ANIMATION, callback, VSYNC_CALLBACK_TOKEN, 0)

    def removeCallbacks(self, callback_type, action, token):
        if callback_type < 0 or callback_type > Choreographer.CALLBACK_LAST:
            raise _exc('java.lang.IllegalArgumentException', 'callbackType is invalid')
        self._remove_callbacks(int(callback_type), action, token)

    def _remove_callbacks(self, callback_type, action, token):
        with self.mLock:
            self.mCallbackQueues[callback_type].remove_callbacks(action, token)
            if action is not None and token is None:
                self.mHandler.removeMessages(Choreographer.MSG_DO_SCHEDULE_CALLBACK, action)

    def postFrameCallback(self, callback):
        self.postFrameCallbackDelayed(callback, 0)

    def postFrameCallbackDelayed(self, callback, delay):
        if callback is None:
            raise _exc('java.lang.IllegalArgumentException', 'callback must not be null')
        self._post_callback(Choreographer.CALLBACK_ANIMATION, callback, FRAME_CALLBACK_TOKEN, int(delay))

    def removeFrameCallback(self, callback):
        if callback is None:
            raise _exc('java.lang.IllegalArgumentException', 'callback must not be null')
        self._remove_callbacks(Choreographer.CALLBACK_ANIMATION, callback, FRAME_CALLBACK_TOKEN)

    def removeVsyncCallback(self, callback):
        if callback is None:
            raise _exc('java.lang.IllegalArgumentException', 'callback must not be null')
        self._remove_callbacks(Choreographer.CALLBACK_ANIMATION, callback, VSYNC_CALLBACK_TOKEN)

    def getFrameTime(self):
        return self.getFrameTimeNanos() // NANOS_PER_MS

    def getFrameTimeNanos(self):
        with self.mLock:
            if not self.mCallbacksRunning:
                raise _exc('java.lang.IllegalStateException', 'This method must only be called as part of a callback while a frame is '
                           'in progress.')
            return self.mLastFrameTimeNanos

    def getLastFrameTimeNanos(self):
        with self.mLock:
            return self.mLastFrameTimeNanos

    def getVsyncId(self):
        return self._vsync_id

    def getFrameDeadline(self):
        return self.mLastFrameTimeNanos + self.mFrameIntervalNanos

    def _schedule_frame(self, now):
        if not self.mFrameScheduled:
            self.mFrameScheduled = True
            if self._is_running_on_looper_thread():
                self._schedule_vsync()
            else:
                message = self.mHandler.obtainMessage(Choreographer.MSG_DO_SCHEDULE_VSYNC)
                message.setAsynchronous(True)
                with scope.plugin(None), scope.account(None):
                    self.mHandler.sendMessageAtFrontOfQueue(message)

    def _is_running_on_looper_thread(self):
        from onegram.emulation.android_os import Looper
        return Looper.myLooper() is self.mLooper

    def _schedule_vsync(self):
        self.mDisplayEventReceiver.schedule_vsync()

    def _do_schedule_vsync(self):
        with self.mLock:
            if self.mFrameScheduled:
                self._schedule_vsync()

    def _do_schedule_callback(self, callback_type):
        with self.mLock:
            if not self.mFrameScheduled:
                now = _uptime_millis()
                if self.mCallbackQueues[callback_type].has_due_callbacks(now):
                    self._schedule_frame(now)

    def doFrame(self, frame_time_nanos, frame=0):
        interval = self.mFrameIntervalNanos
        with self.mLock:
            if not self.mFrameScheduled:
                return
            start = _now_nanos()
            jitter = start - frame_time_nanos
            if jitter >= interval:
                frame_time_nanos = start - jitter % interval if interval else start
            if frame_time_nanos < self.mLastFrameTimeNanos:
                self._schedule_vsync()
                return
            if self.mFPSDivisor > 1:
                since = frame_time_nanos - self.mLastFrameTimeNanos
                if 0 < since < interval * self.mFPSDivisor:
                    self._schedule_vsync()
                    return
            self._vsync_id += 1
            self.mFrameData._update(frame_time_nanos, self._vsync_id, interval)
            self.mFrameScheduled = False
            self.mLastFrameTimeNanos = frame_time_nanos
            self.mLastFrameIntervalNanos = interval
        utils = _animation_utils()
        if utils is not None:
            utils._python_class.lockAnimationClock(frame_time_nanos // NANOS_PER_MS)
        try:
            for callback_type in range(Choreographer.CALLBACK_LAST + 1):
                self._do_callbacks(callback_type, interval)
        finally:
            if utils is not None:
                utils._python_class.unlockAnimationClock()

    def _do_callbacks(self, callback_type, interval):
        with self.mLock:
            now = _now_nanos()
            callbacks = self.mCallbackQueues[callback_type].extract_due_callbacks(now // NANOS_PER_MS)
            if callbacks is None:
                return
            self.mCallbacksRunning = True
            if callback_type == Choreographer.CALLBACK_COMMIT:
                frame_time = self.mFrameData.mFrameTimeNanos
                jitter = now - frame_time
                if interval and jitter >= 2 * interval:
                    last_offset = jitter % interval + interval
                    frame_time = now - last_offset
                    self.mLastFrameTimeNanos = frame_time
                    self.mFrameData._update(frame_time, self._vsync_id, interval)
        try:
            callback = callbacks
            while callback is not None:
                callback.run(self.mFrameData)
                callback = callback.next
        finally:
            with self.mLock:
                self.mCallbacksRunning = False
                while callbacks is not None:
                    following = callbacks.next
                    self._recycle_callback(callbacks)
                    callbacks = following

    def _obtain_callback(self, due_time, action, token, plugin_token, context):
        callback = self.mCallbackPool
        if callback is None:
            callback = _CallbackRecord()
        else:
            self.mCallbackPool = callback.next
            callback.next = None
        callback.dueTime = due_time
        callback.action = action
        callback.token = token
        callback.plugin_token = plugin_token
        callback.context = context
        return callback

    def _recycle_callback(self, callback):
        callback.action = None
        callback.token = None
        callback.plugin_token = None
        callback.context = None
        callback.next = self.mCallbackPool
        self.mCallbackPool = callback


def _release_plugin_frames(record):
    with Choreographer._instances_lock:
        instances = tuple(Choreographer._instances.values())
    for choreographer in instances:
        with choreographer.mLock:
            for queue in choreographer.mCallbackQueues:
                queue.remove_owner(record)


lifecycle.on_release(_release_plugin_frames)
