import functools
import math
import threading
import weakref

from onegram import jcollections, jvm
from onegram.emulation.android_animation_values import (
    ArgbEvaluator, KeyframeSet, PropertyValuesHolder, _abstract, _exc, _f, _fdiv, _i, _interpolate, _invoke, _is_instance, _l, _ldiv,
    _log, _object_varargs, _to_int, _to_long, _varargs)
from onegram.emulation.android_color_state import ConstantState
from onegram.emulation.android_view_animation import AccelerateDecelerateInterpolator, AnimationUtils, LinearInterpolator
from onegram.emulation.java_lang_core import Runnable
from onegram.jvm import Float32, JavaObject, java_class, java_interface

_DURATION_INFINITE = -1
_PAUSE_BG_ANIMATIONS_DEFAULT = True
_LONG_MAX = 0x7fffffffffffffff
_INT_MAX = 0x7fffffff


def _rem(numerator, denominator):
    return int(math.fmod(numerator, denominator))


def _require_looper(message):
    if jvm.python_class('android.os.Looper').myLooper() is None:
        raise _exc('android.util.AndroidRuntimeException', message)


def _uptime():
    return int(jvm.python_class('android.os.SystemClock').uptimeMillis())


def _shallow_clone(source):
    clone = type(source).__new__(type(source))
    clone.__dict__.update(source.__dict__)
    return clone


class _Reference(object):
    __slots__ = ('_reference', '_strong')

    def __init__(self, value):
        try:
            self._reference = weakref.ref(value)
            self._strong = None
        except TypeError:
            self._reference = None
            self._strong = value

    def get(self):
        if self._reference is not None:
            return self._reference()
        return self._strong


@java_interface('android.animation.Animator$AnimatorListener')
class AnimatorListener(JavaObject):
    def onAnimationStart(self, animation, *isReverse):
        if isReverse:
            return self.onAnimationStart(animation)
        raise _abstract('void android.animation.Animator$AnimatorListener.onAnimationStart(android.animation.Animator)')

    def onAnimationEnd(self, animation, *isReverse):
        if isReverse:
            return self.onAnimationEnd(animation)
        raise _abstract('void android.animation.Animator$AnimatorListener.onAnimationEnd(android.animation.Animator)')

    def onAnimationCancel(self, animation):
        raise _abstract('void android.animation.Animator$AnimatorListener.onAnimationCancel(android.animation.Animator)')

    def onAnimationRepeat(self, animation):
        raise _abstract('void android.animation.Animator$AnimatorListener.onAnimationRepeat(android.animation.Animator)')


@java_interface('android.animation.Animator$AnimatorPauseListener')
class AnimatorPauseListener(JavaObject):
    def onAnimationPause(self, animation):
        raise _abstract('void android.animation.Animator$AnimatorPauseListener.onAnimationPause(android.animation.Animator)')

    def onAnimationResume(self, animation):
        raise _abstract('void android.animation.Animator$AnimatorPauseListener.onAnimationResume(android.animation.Animator)')


def _on_start(listener, animator, is_reverse):
    _invoke(listener, 'onAnimationStart', animator, is_reverse)


def _on_end(listener, animator, is_reverse):
    _invoke(listener, 'onAnimationEnd', animator, is_reverse)


def _on_cancel(listener, animator, is_reverse):
    _invoke(listener, 'onAnimationCancel', animator)


def _on_repeat(listener, animator, is_reverse):
    _invoke(listener, 'onAnimationRepeat', animator)


def _on_pause(listener, animator, is_reverse):
    _invoke(listener, 'onAnimationPause', animator)


def _on_resume(listener, animator, is_reverse):
    _invoke(listener, 'onAnimationResume', animator)


def _on_update(listener, animator, is_reverse):
    _invoke(listener, 'onAnimationUpdate', animator)


@java_class('android.animation.Animator')
class Animator(JavaObject):
    DURATION_INFINITE = _DURATION_INFINITE
    _background_pause_delay = 1000
    AnimatorListener = AnimatorListener
    AnimatorPauseListener = AnimatorPauseListener

    def __init__(self):
        self._listeners = None
        self._pause_listeners = None
        self._paused = False
        self._changing_configurations = 0
        self._constant_state = None
        self._start_listeners_called = False

    @staticmethod
    def setBackgroundPauseDelay(value):
        Animator._background_pause_delay = _l(value)

    @staticmethod
    def getBackgroundPauseDelay():
        return Animator._background_pause_delay

    @staticmethod
    def setAnimatorPausingEnabled(enable):
        AnimationHandler.setAnimatorPausingEnabled(enable)
        AnimationHandler.setOverrideAnimatorPausingSystemProperty(not enable)

    def start(self):
        pass

    def cancel(self):
        pass

    def end(self):
        pass

    def pause(self):
        if (self.isStarted() or self._start_listeners_called) and not self._paused:
            self._paused = True
            self._notify_pause_listeners(_on_pause)

    def resume(self):
        if self._paused:
            self._paused = False
            self._notify_pause_listeners(_on_resume)

    def isPaused(self):
        return self._paused

    def getStartDelay(self):
        raise _abstract('long android.animation.Animator.getStartDelay()')

    def setStartDelay(self, startDelay):
        raise _abstract('void android.animation.Animator.setStartDelay(long)')

    def setDuration(self, duration):
        raise _abstract('android.animation.Animator android.animation.Animator.setDuration(long)')

    def getDuration(self):
        raise _abstract('long android.animation.Animator.getDuration()')

    def getTotalDuration(self):
        duration = self.getDuration()
        if duration == _DURATION_INFINITE:
            return _DURATION_INFINITE
        return self.getStartDelay() + duration

    def setInterpolator(self, value):
        raise _abstract('void android.animation.Animator.setInterpolator(android.animation.TimeInterpolator)')

    def getInterpolator(self):
        return None

    def isRunning(self):
        raise _abstract('boolean android.animation.Animator.isRunning()')

    def isStarted(self):
        return self.isRunning()

    def addListener(self, listener):
        if self._listeners is None:
            self._listeners = jcollections.ArrayList()
        self._listeners.add(listener)

    def removeListener(self, listener):
        if self._listeners is None:
            return
        self._listeners.remove(listener)
        if self._listeners.size() == 0:
            self._listeners = None

    def getListeners(self):
        return self._listeners

    def addPauseListener(self, listener):
        if self._pause_listeners is None:
            self._pause_listeners = jcollections.ArrayList()
        self._pause_listeners.add(listener)

    def removePauseListener(self, listener):
        if self._pause_listeners is None:
            return
        self._pause_listeners.remove(listener)
        if self._pause_listeners.size() == 0:
            self._pause_listeners = None

    def removeAllListeners(self):
        if self._listeners is not None:
            self._listeners.clear()
            self._listeners = None
        if self._pause_listeners is not None:
            self._pause_listeners.clear()
            self._pause_listeners = None

    def getChangingConfigurations(self):
        return self._changing_configurations

    def setChangingConfigurations(self, configs):
        self._changing_configurations = _i(configs)

    def appendChangingConfigurations(self, configs):
        self._changing_configurations |= _i(configs)

    def createConstantState(self):
        return AnimatorConstantState(self)

    def clone(self):
        clone = _shallow_clone(self)
        if self._listeners is not None:
            clone._listeners = jcollections.ArrayList(self._listeners)
        if self._pause_listeners is not None:
            clone._pause_listeners = jcollections.ArrayList(self._pause_listeners)
        clone._start_listeners_called = False
        return clone

    def setupStartValues(self):
        pass

    def setupEndValues(self):
        pass

    def setTarget(self, target):
        pass

    def canReverse(self):
        return False

    def reverse(self):
        raise _exc('java.lang.IllegalStateException', 'Reverse is not supported')

    def _pulse_animation_frame(self, frame_time):
        return False

    def _start_without_pulsing(self, in_reverse):
        if in_reverse:
            self.reverse()
        else:
            self.start()

    def _skip_to_end_value(self, in_reverse):
        pass

    def _is_initialized(self):
        return True

    def _animate_values_in_range(self, current_play_time, last_play_time):
        pass

    def _animate_skip_to_ends(self, current_play_time, last_play_time):
        pass

    def _get_start_and_end_times(self, times, offset):
        start_time = offset + self.getStartDelay()
        if start_time not in times:
            times.append(start_time)
        duration = self.getTotalDuration()
        if duration != _DURATION_INFINITE:
            end_time = duration + offset
            if end_time not in times:
                times.append(end_time)

    def _notify_listeners(self, notification, is_reverse):
        self._call_on_list(self._listeners, notification, self, is_reverse)

    def _notify_pause_listeners(self, notification):
        self._call_on_list(self._pause_listeners, notification, self, False)

    def _notify_start_listeners(self, is_reversing):
        called = self._start_listeners_called
        self._start_listeners_called = True
        if self._listeners is not None and not called:
            self._notify_listeners(_on_start, is_reversing)

    def _notify_end_listeners(self, is_reversing):
        called = self._start_listeners_called
        self._start_listeners_called = False
        if self._listeners is not None and called:
            self._notify_listeners(_on_end, is_reversing)

    def _call_on_list(self, values, call, animator, is_reverse):
        size = 0 if values is None else values.size()
        if size > 0:
            items = [values.get(index) for index in range(size)]
            for item in items:
                call(item, animator, is_reverse)

    def setAllowRunningAsynchronously(self, mayRunAsync):
        pass


@java_class('android.animation.Animator$AnimatorConstantState')
class AnimatorConstantState(ConstantState):
    def __init__(self, animator):
        self._animator = animator
        animator._constant_state = self
        self._changing_configurations = animator.getChangingConfigurations()

    def getChangingConfigurations(self):
        return self._changing_configurations

    def newInstance(self, *arguments):
        clone = self._animator.clone()
        clone._constant_state = self
        return clone


@java_class('android.animation.AnimatorListenerAdapter')
class AnimatorListenerAdapter(AnimatorListener, AnimatorPauseListener):
    def onAnimationCancel(self, animation):
        pass

    def onAnimationEnd(self, animation, *isReverse):
        pass

    def onAnimationRepeat(self, animation):
        pass

    def onAnimationStart(self, animation, *isReverse):
        pass

    def onAnimationPause(self, animation):
        pass

    def onAnimationResume(self, animation):
        pass


_frame_callback_classes = {}
_frame_callback_lock = threading.Lock()


def _frame_callback(function):
    with _frame_callback_lock:
        cls = _frame_callback_classes.get('frame')
        if cls is None:
            base = jvm.python_class('android.view.Choreographer$FrameCallback')

            class _FrameCallback(base):
                def __init__(self, body):
                    self._body = body

                def doFrame(self, frameTimeNanos):
                    self._body(frameTimeNanos)
            _frame_callback_classes['frame'] = cls = _FrameCallback
    return cls(function)


def _choreographer():
    return jvm.python_class('android.view.Choreographer')


@java_class('android.animation.AnimationHandler')
class AnimationHandler(JavaObject):
    _local = threading.local()
    _animator_pausing_enabled = True
    _override_pausing_system_property = False

    def __init__(self):
        self._delayed_callback_start_time = {}
        self._animation_callbacks = []
        self._commit_callbacks = []
        self._provider = None
        self._paused_animators = []
        self._animator_requestors = []
        self._requestors_lock = threading.Lock()
        self._list_dirty = False
        self._frame_callback = _frame_callback(self._do_frame)
        self._pauser = _frame_callback(self._pause_animators)

    def _do_frame(self, frame_time_nanos):
        self._do_animation_frame(self._get_provider().getFrameTime())
        if len(self._animation_callbacks) > 0:
            self._get_provider().postFrameCallback(self._frame_callback)

    @staticmethod
    def getInstance():
        handler = getattr(AnimationHandler._local, 'handler', None)
        if handler is None:
            handler = AnimationHandler()
            AnimationHandler._local.handler = handler
        return handler

    @staticmethod
    def _pause_bg_animations_enabled_in_system_properties():
        if AnimationHandler._override_pausing_system_property:
            return AnimationHandler._animator_pausing_enabled
        return _PAUSE_BG_ANIMATIONS_DEFAULT

    @staticmethod
    def setAnimatorPausingEnabled(enable):
        AnimationHandler._animator_pausing_enabled = bool(enable)

    @staticmethod
    def setOverrideAnimatorPausingSystemProperty(enable):
        AnimationHandler._override_pausing_system_property = bool(enable)

    @staticmethod
    def removeRequestor(requestor):
        AnimationHandler.getInstance()._request_animators_enabled(False, requestor)

    @staticmethod
    def requestAnimatorsEnabled(enable, requestor):
        AnimationHandler.getInstance()._request_animators_enabled(bool(enable), requestor)

    def _request_animators_enabled(self, enable, requestor):
        was_empty = len(self._animator_requestors) == 0
        AnimationHandler.setAnimatorPausingEnabled(AnimationHandler._pause_bg_animations_enabled_in_system_properties())
        with self._requestors_lock:
            if enable:
                reference = None
                for index in range(len(self._animator_requestors) - 1, -1, -1):
                    referent = self._animator_requestors[index].get()
                    if referent is requestor:
                        reference = self._animator_requestors[index]
                    elif referent is None:
                        del self._animator_requestors[index]
                if reference is None:
                    self._animator_requestors.append(_Reference(requestor))
            else:
                for index in range(len(self._animator_requestors) - 1, -1, -1):
                    referent = self._animator_requestors[index].get()
                    if referent is requestor or referent is None:
                        del self._animator_requestors[index]
        if not AnimationHandler._animator_pausing_enabled:
            self._resume_animators()
            return
        is_empty = len(self._animator_requestors) == 0
        if was_empty != is_empty:
            if not is_empty:
                self._resume_animators()
            else:
                _choreographer().getInstance().postFrameCallbackDelayed(self._pauser, Animator.getBackgroundPauseDelay())

    def _resume_animators(self):
        _choreographer().getInstance().removeFrameCallback(self._pauser)
        for index in range(len(self._paused_animators) - 1, -1, -1):
            self._paused_animators[index].resume()
        del self._paused_animators[:]

    def _pause_animators(self, frame_time_nanos):
        if len(self._animator_requestors) > 0:
            return
        for callback in list(self._animation_callbacks):
            if isinstance(callback, Animator):
                if callback.getTotalDuration() == _DURATION_INFINITE and not callback.isPaused():
                    self._paused_animators.append(callback)
                    callback.pause()

    def setProvider(self, provider):
        self._provider = _MyFrameCallbackProvider() if provider is None else provider

    def _get_provider(self):
        if self._provider is None:
            self._provider = _MyFrameCallbackProvider()
        return self._provider

    def addAnimationFrameCallback(self, callback, delay):
        if len(self._animation_callbacks) == 0:
            self._get_provider().postFrameCallback(self._frame_callback)
        if not any(item is callback for item in self._animation_callbacks):
            self._animation_callbacks.append(callback)
        delay = _l(delay)
        if delay > 0:
            self._delayed_callback_start_time[id(callback)] = (callback, _uptime() + delay)

    def addOneShotCommitCallback(self, callback):
        if not any(item is callback for item in self._commit_callbacks):
            self._commit_callbacks.append(callback)

    def removeCallback(self, callback):
        self._commit_callbacks = [item for item in self._commit_callbacks if item is not callback]
        self._delayed_callback_start_time.pop(id(callback), None)
        for index, item in enumerate(self._animation_callbacks):
            if item is callback:
                self._animation_callbacks[index] = None
                self._list_dirty = True
                break

    def _do_animation_frame(self, frame_time):
        current_time = _uptime()
        size = len(self._animation_callbacks)
        for index in range(size):
            callback = self._animation_callbacks[index]
            if callback is None:
                continue
            if self._is_callback_due(callback, current_time):
                callback.doAnimationFrame(frame_time)
                if any(item is callback for item in self._commit_callbacks):
                    self._get_provider().postCommitCallback(_CommitRunnable(self, callback))
        self._clean_up_list()

    def _commit_animation_frame(self, callback, frame_time):
        if id(callback) not in self._delayed_callback_start_time and any(item is callback for item in self._commit_callbacks):
            callback.commitAnimationFrame(frame_time)
            self._commit_callbacks = [item for item in self._commit_callbacks if item is not callback]

    def _is_callback_due(self, callback, current_time):
        entry = self._delayed_callback_start_time.get(id(callback))
        if entry is None:
            return True
        if entry[1] < current_time:
            del self._delayed_callback_start_time[id(callback)]
            return True
        return False

    @staticmethod
    def getAnimationCount():
        handler = getattr(AnimationHandler._local, 'handler', None)
        if handler is None:
            return 0
        return handler._get_callback_size()

    @staticmethod
    def setFrameDelay(delay):
        AnimationHandler.getInstance()._get_provider().setFrameDelay(delay)

    @staticmethod
    def getFrameDelay():
        return AnimationHandler.getInstance()._get_provider().getFrameDelay()

    def _auto_cancel_based_on(self, object_animator):
        for index in range(len(self._animation_callbacks) - 1, -1, -1):
            callback = self._animation_callbacks[index]
            if callback is None:
                continue
            if object_animator._should_auto_cancel(callback):
                self._animation_callbacks[index].cancel()

    def _clean_up_list(self):
        if self._list_dirty:
            self._animation_callbacks = [callback for callback in self._animation_callbacks if callback is not None]
            self._list_dirty = False

    def _get_callback_size(self):
        return sum(1 for callback in self._animation_callbacks if callback is not None)

    @java_interface('android.animation.AnimationHandler$AnimationFrameCallback')
    class AnimationFrameCallback(JavaObject):
        def doAnimationFrame(self, frameTime):
            raise _abstract('boolean android.animation.AnimationHandler$AnimationFrameCallback.doAnimationFrame(long)')

        def commitAnimationFrame(self, frameTime):
            raise _abstract('void android.animation.AnimationHandler$AnimationFrameCallback.commitAnimationFrame(long)')

    @java_interface('android.animation.AnimationHandler$AnimationFrameCallbackProvider')
    class AnimationFrameCallbackProvider(JavaObject):
        def postFrameCallback(self, callback):
            raise _abstract('void android.animation.AnimationHandler$AnimationFrameCallbackProvider.postFrameCallback(android.view.Choreographer$FrameCallback)')

        def postCommitCallback(self, runnable):
            raise _abstract('void android.animation.AnimationHandler$AnimationFrameCallbackProvider.postCommitCallback(java.lang.Runnable)')

        def getFrameTime(self):
            raise _abstract('long android.animation.AnimationHandler$AnimationFrameCallbackProvider.getFrameTime()')

        def getFrameDelay(self):
            raise _abstract('long android.animation.AnimationHandler$AnimationFrameCallbackProvider.getFrameDelay()')

        def setFrameDelay(self, delay):
            raise _abstract('void android.animation.AnimationHandler$AnimationFrameCallbackProvider.setFrameDelay(long)')


class _CommitRunnable(Runnable):
    def __init__(self, handler, callback):
        self._handler = handler
        self._callback = callback

    def run(self):
        self._handler._commit_animation_frame(self._callback, self._handler._get_provider().getFrameTime())


jvm.register(_CommitRunnable, 'android.animation.AnimationHandler$1')


class _MyFrameCallbackProvider(AnimationHandler.AnimationFrameCallbackProvider):
    def __init__(self):
        self._choreographer = _choreographer().getInstance()

    def postFrameCallback(self, callback):
        self._choreographer.postFrameCallback(callback)

    def postCommitCallback(self, runnable):
        choreographer = _choreographer()
        self._choreographer.postCallback(choreographer.CALLBACK_COMMIT, runnable, None)

    def getFrameTime(self):
        return self._choreographer.getFrameTime()

    def getFrameDelay(self):
        return _choreographer().getFrameDelay()

    def setFrameDelay(self, delay):
        _choreographer().setFrameDelay(delay)


jvm.register(_MyFrameCallbackProvider, 'android.animation.AnimationHandler$MyFrameCallbackProvider')


@java_interface('android.animation.ValueAnimator$AnimatorUpdateListener')
class AnimatorUpdateListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onAnimationUpdate(self, animation):
        raise _abstract('void android.animation.ValueAnimator$AnimatorUpdateListener.onAnimationUpdate(android.animation.ValueAnimator)')


@java_interface('android.animation.ValueAnimator$DurationScaleChangeListener')
class DurationScaleChangeListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onChanged(self, scale):
        raise _abstract('void android.animation.ValueAnimator$DurationScaleChangeListener.onChanged(float)')


@java_class('android.animation.ValueAnimator')
class ValueAnimator(Animator, AnimationHandler.AnimationFrameCallback):
    RESTART = 1
    REVERSE = 2
    INFINITE = -1
    AnimatorUpdateListener = AnimatorUpdateListener
    DurationScaleChangeListener = DurationScaleChangeListener
    _duration_scale = 1.0
    _duration_scale_listeners = []
    _duration_scale_lock = threading.Lock()
    _default_interpolator = None

    def __init__(self):
        Animator.__init__(self)
        self._start_time = -1
        self._start_time_committed = False
        self._seek_fraction = -1.0
        self._pause_time = 0
        self._resumed = False
        self._reversing = False
        self._overall_fraction = 0.0
        self._current_fraction = 0.0
        self._last_frame_time = -1
        self._first_frame_time = -1
        self._running = False
        self._started = False
        self._initialized = False
        self._animation_end_requested = False
        self._duration = 300
        self._start_delay = 0
        self._repeat_count = 0
        self._repeat_mode = ValueAnimator.RESTART
        self._self_pulse = True
        self._suppress_self_pulse_requested = False
        self._interpolator = ValueAnimator._default_interpolator
        self._update_listeners = None
        self._values = None
        self._values_map = None
        self._own_duration_scale = -1.0
        self._animation_handler = None

    @staticmethod
    def setDurationScale(durationScale):
        ValueAnimator._duration_scale = _f(durationScale)
        with ValueAnimator._duration_scale_lock:
            listeners = list(ValueAnimator._duration_scale_listeners)
        for reference in listeners:
            listener = reference.get()
            if listener is not None:
                _invoke(listener, 'onChanged', Float32(ValueAnimator._duration_scale))

    @staticmethod
    def getDurationScale():
        return Float32(ValueAnimator._duration_scale)

    @staticmethod
    def registerDurationScaleChangeListener(listener):
        position = -1
        with ValueAnimator._duration_scale_lock:
            listeners = ValueAnimator._duration_scale_listeners
            for index, reference in enumerate(listeners):
                referent = reference.get()
                if referent is None:
                    if position == -1:
                        position = index
                elif referent is listener:
                    return False
            if position != -1:
                listeners[position] = _Reference(listener)
                return True
            listeners.append(_Reference(listener))
            return True

    @staticmethod
    def unregisterDurationScaleChangeListener(listener):
        with ValueAnimator._duration_scale_lock:
            listeners = ValueAnimator._duration_scale_listeners
            for index, reference in enumerate(listeners):
                if reference.get() is listener:
                    del listeners[index]
                    return True
            return False

    @staticmethod
    def areAnimatorsEnabled():
        return not (ValueAnimator._duration_scale == 0)

    @staticmethod
    def ofInt(*values):
        animator = ValueAnimator()
        animator.setIntValues(*values)
        return animator

    @staticmethod
    def ofArgb(*values):
        animator = ValueAnimator()
        animator.setIntValues(*values)
        animator.setEvaluator(ArgbEvaluator.getInstance())
        return animator

    @staticmethod
    def ofFloat(*values):
        animator = ValueAnimator()
        animator.setFloatValues(*values)
        return animator

    @staticmethod
    def ofPropertyValuesHolder(*values):
        animator = ValueAnimator()
        animator.setValues(*values)
        return animator

    @staticmethod
    def ofObject(evaluator, *values):
        animator = ValueAnimator()
        animator.setObjectValues(*values)
        animator.setEvaluator(evaluator)
        return animator

    def setIntValues(self, *values):
        values = _varargs(values)
        if len(values) == 0:
            return
        if self._values is None or len(self._values) == 0:
            self.setValues(PropertyValuesHolder.ofInt('', values))
        else:
            self._values[0].setIntValues(values)
        self._initialized = False

    def setFloatValues(self, *values):
        values = _varargs(values)
        if len(values) == 0:
            return
        if self._values is None or len(self._values) == 0:
            self.setValues(PropertyValuesHolder.ofFloat('', values))
        else:
            self._values[0].setFloatValues(values)
        self._initialized = False

    def setObjectValues(self, *values):
        values = _object_varargs(values)
        if len(values) == 0:
            return
        if self._values is None or len(self._values) == 0:
            self.setValues(PropertyValuesHolder.ofObject('', None, values))
        else:
            self._values[0]._assign_object_values(values)
        self._initialized = False

    def setValues(self, *values):
        values = _varargs(values)
        self._values = jvm.array_type('android.animation.PropertyValuesHolder')(values)
        self._values_map = {}
        for holder in values:
            self._values_map[holder.getPropertyName()] = holder
        self._initialized = False

    def getValues(self):
        return self._values

    def _init_animation(self):
        if not self._initialized:
            if self._values is not None:
                for holder in self._values:
                    holder._init()
            self._initialized = True

    def setDuration(self, duration):
        duration = _l(duration)
        if duration < 0:
            raise _exc('java.lang.IllegalArgumentException', 'Animators cannot have negative duration: %d' % duration)
        self._duration = duration
        return self

    def overrideDurationScale(self, durationScale):
        self._own_duration_scale = _f(durationScale)

    def _resolve_duration_scale(self):
        return self._own_duration_scale if self._own_duration_scale >= 0.0 else ValueAnimator._duration_scale

    def _scaled_duration(self):
        return _to_long(_f(_f(self._duration) * self._resolve_duration_scale()))

    def getDuration(self):
        return self._duration

    def getTotalDuration(self):
        if self._repeat_count == ValueAnimator.INFINITE:
            return _DURATION_INFINITE
        return self._start_delay + self._duration * (self._repeat_count + 1)

    def setCurrentPlayTime(self, playTime):
        play_time = _l(playTime)
        fraction = _f(_f(play_time) / _f(self._duration)) if self._duration > 0 else 1.0
        self.setCurrentFraction(fraction)

    def setCurrentFraction(self, fraction):
        self._init_animation()
        fraction = self._clamp_fraction(_f(fraction))
        self._start_time_committed = True
        if self._is_pulsing_internal():
            seek_time = _to_long(_f(_f(self._scaled_duration()) * fraction))
            current_time = AnimationUtils.currentAnimationTimeMillis()
            self._start_time = current_time - seek_time
        else:
            self._seek_fraction = fraction
        self._overall_fraction = fraction
        self._animate_value(self._current_iteration_fraction(fraction, self._reversing))

    def _current_iteration(self, fraction):
        fraction = self._clamp_fraction(fraction)
        iteration = math.floor(fraction) if math.isfinite(fraction) else fraction
        if fraction == iteration and fraction > 0:
            iteration -= 1
        return _to_int(iteration)

    def _current_iteration_fraction(self, fraction, in_reverse):
        fraction = self._clamp_fraction(fraction)
        iteration = self._current_iteration(fraction)
        current = _f(fraction - iteration)
        return _f(1.0 - current) if self._should_play_backward(iteration, in_reverse) else current

    def _clamp_fraction(self, fraction):
        if fraction < 0:
            fraction = 0.0
        elif self._repeat_count != ValueAnimator.INFINITE:
            fraction = min(fraction, _f(self._repeat_count + 1))
        return fraction

    def _should_play_backward(self, iteration, in_reverse):
        if iteration > 0 and self._repeat_mode == ValueAnimator.REVERSE and (
                iteration < self._repeat_count + 1 or self._repeat_count == ValueAnimator.INFINITE):
            if in_reverse:
                return _rem(iteration, 2) == 0
            return _rem(iteration, 2) != 0
        return in_reverse

    def getCurrentPlayTime(self):
        if not self._initialized or (not self._started and self._seek_fraction < 0):
            return 0
        if self._seek_fraction >= 0:
            return _to_long(_f(_f(self._duration) * self._seek_fraction))
        scale = self._resolve_duration_scale()
        if scale == 0.0:
            scale = 1.0
        return _to_long(_f(_f(AnimationUtils.currentAnimationTimeMillis() - self._start_time) / scale))

    def getStartDelay(self):
        return self._start_delay

    def setStartDelay(self, startDelay):
        start_delay = _l(startDelay)
        if start_delay < 0:
            _log('w', 'ValueAnimator', 'Start delay should always be non-negative')
            start_delay = 0
        self._start_delay = start_delay

    @staticmethod
    def getFrameDelay():
        return AnimationHandler.getFrameDelay()

    @staticmethod
    def setFrameDelay(frameDelay):
        AnimationHandler.setFrameDelay(frameDelay)

    def getAnimatedValue(self, *propertyName):
        if propertyName:
            holder = None if self._values_map is None else self._values_map.get(propertyName[0])
            if holder is not None:
                return holder._get_animated_value()
            if self._values_map is None:
                raise _exc('java.lang.NullPointerException', "Attempt to invoke virtual method 'java.lang.Object java.util.HashMap.get(java.lang.Object)' on a null object reference")
            return None
        if self._values is not None and len(self._values) > 0:
            return self._values[0]._get_animated_value()
        return None

    def setRepeatCount(self, value):
        self._repeat_count = _i(value)

    def getRepeatCount(self):
        return self._repeat_count

    def setRepeatMode(self, value):
        self._repeat_mode = _i(value)

    def getRepeatMode(self):
        return self._repeat_mode

    def addUpdateListener(self, listener):
        if self._update_listeners is None:
            self._update_listeners = jcollections.ArrayList()
        self._update_listeners.add(listener)

    def removeAllUpdateListeners(self):
        if self._update_listeners is None:
            return
        self._update_listeners.clear()
        self._update_listeners = None

    def removeUpdateListener(self, listener):
        if self._update_listeners is None:
            return
        self._update_listeners.remove(listener)
        if self._update_listeners.size() == 0:
            self._update_listeners = None

    def setInterpolator(self, value):
        self._interpolator = value if value is not None else LinearInterpolator()

    def getInterpolator(self):
        return self._interpolator

    def setEvaluator(self, value):
        if value is not None and self._values is not None and len(self._values) > 0:
            self._values[0].setEvaluator(value)

    def _start(self, play_backwards):
        _require_looper('Animators may only be run on Looper threads')
        self._reversing = play_backwards
        self._self_pulse = not self._suppress_self_pulse_requested
        if play_backwards and self._seek_fraction != -1 and self._seek_fraction != 0:
            if self._repeat_count == ValueAnimator.INFINITE:
                fraction = _f(self._seek_fraction - math.floor(self._seek_fraction))
                self._seek_fraction = _f(1 - fraction)
            else:
                self._seek_fraction = _f(_f(1 + self._repeat_count) - self._seek_fraction)
        self._started = True
        self._paused = False
        self._running = False
        self._animation_end_requested = False
        self._last_frame_time = -1
        self._first_frame_time = -1
        self._start_time = -1
        self._add_animation_callback(0)
        if self._start_delay == 0 or self._seek_fraction >= 0 or self._reversing:
            self._start_animation()
            if self._seek_fraction == -1:
                self.setCurrentPlayTime(0)
            else:
                self.setCurrentFraction(self._seek_fraction)

    def _start_without_pulsing(self, in_reverse):
        self._suppress_self_pulse_requested = True
        if in_reverse:
            self.reverse()
        else:
            self.start()
        self._suppress_self_pulse_requested = False

    def start(self):
        self._start(False)

    def cancel(self):
        _require_looper('Animators may only be run on Looper threads')
        if self._animation_end_requested:
            return
        if (self._started or self._running or self._start_listeners_called) and self._listeners is not None:
            if not self._running:
                self._notify_start_listeners(self._reversing)
            self._notify_listeners(_on_cancel, False)
        self._end_animation()

    def end(self):
        _require_looper('Animators may only be run on Looper threads')
        if not self._running:
            self._start_animation()
            self._started = True
        elif not self._initialized:
            self._init_animation()
        self._animate_value(0.0 if self._should_play_backward(self._repeat_count, self._reversing) else 1.0)
        self._end_animation()

    def resume(self):
        _require_looper('Animators may only be resumed from the same thread that the animator was started on')
        if self._paused and not self._resumed:
            self._resumed = True
            if self._pause_time > 0:
                self._add_animation_callback(0)
        Animator.resume(self)

    def pause(self):
        previously_paused = self._paused
        Animator.pause(self)
        if not previously_paused and self._paused:
            self._pause_time = -1
            self._resumed = False

    def isRunning(self):
        return self._running

    def isStarted(self):
        return self._started

    def reverse(self):
        if self._is_pulsing_internal():
            current_time = AnimationUtils.currentAnimationTimeMillis()
            current_play_time = current_time - self._start_time
            time_left = self._scaled_duration() - current_play_time
            self._start_time = current_time - time_left
            self._start_time_committed = True
            self._reversing = not self._reversing
        elif self._started:
            self._reversing = not self._reversing
            self.end()
        else:
            self._start(True)

    def canReverse(self):
        return True

    def _end_animation(self):
        if self._animation_end_requested:
            return
        self._remove_animation_callback()
        self._animation_end_requested = True
        self._paused = False
        notify = (self._started or self._running) and self._listeners is not None
        if notify and not self._running:
            self._notify_start_listeners(self._reversing)
        self._last_frame_time = -1
        self._first_frame_time = -1
        self._start_time = -1
        self._running = False
        self._started = False
        self._notify_end_listeners(self._reversing)
        self._reversing = False

    def _start_animation(self):
        self._animation_end_requested = False
        self._init_animation()
        self._running = True
        if self._seek_fraction >= 0:
            self._overall_fraction = self._seek_fraction
        else:
            self._overall_fraction = 0.0
        self._notify_start_listeners(self._reversing)

    def _is_pulsing_internal(self):
        return self._last_frame_time >= 0

    def _name_for_trace(self):
        return 'animator'

    def commitAnimationFrame(self, frameTime):
        if not self._start_time_committed:
            self._start_time_committed = True
            adjustment = _l(frameTime) - self._last_frame_time
            if adjustment > 0:
                self._start_time += adjustment

    def _animate_based_on_time(self, current_time):
        done = False
        if self._running:
            scaled_duration = self._scaled_duration()
            fraction = _f(_f(current_time - self._start_time) / _f(scaled_duration)) if scaled_duration > 0 else 1.0
            last_fraction = self._overall_fraction
            new_iteration = _to_int(fraction) > _to_int(last_fraction)
            last_iteration_finished = fraction >= self._repeat_count + 1 and self._repeat_count != ValueAnimator.INFINITE
            if scaled_duration == 0:
                done = True
            elif new_iteration and not last_iteration_finished:
                self._notify_listeners(_on_repeat, False)
            elif last_iteration_finished:
                done = True
            self._overall_fraction = self._clamp_fraction(fraction)
            self._animate_value(self._current_iteration_fraction(self._overall_fraction, self._reversing))
        return done

    def _animate_values_in_range(self, current_play_time, last_play_time):
        if current_play_time < 0 or last_play_time < -1:
            raise _exc('java.lang.UnsupportedOperationException', 'Error: Play time should never be negative.')
        self._init_animation()
        duration = self.getTotalDuration()
        if last_play_time < 0 or (last_play_time == 0 and current_play_time > 0):
            self._notify_start_listeners(False)
        elif last_play_time > duration or (last_play_time == duration and current_play_time < duration):
            self._notify_start_listeners(True)
        if duration >= 0:
            last_play_time = min(duration, last_play_time)
        last_play_time -= self._start_delay
        current_play_time -= self._start_delay
        if self._repeat_count > 0:
            iteration = max(0, _i(_ldiv(current_play_time, self._duration)))
            last_iteration = max(0, _i(_ldiv(last_play_time, self._duration)))
            iteration = min(iteration, self._repeat_count)
            last_iteration = min(last_iteration, self._repeat_count)
            if iteration != last_iteration:
                self._notify_listeners(_on_repeat, False)
        if self._repeat_count != ValueAnimator.INFINITE and current_play_time > (self._repeat_count + 1) * self._duration:
            raise _exc('java.lang.IllegalStateException', "Can't animate a value outside of the duration")
        fraction = _fdiv(_f(max(0, current_play_time)), _f(self._duration))
        self._animate_value(self._current_iteration_fraction(fraction, False))

    def _animate_skip_to_ends(self, current_play_time, last_play_time):
        in_reverse = current_play_time < last_play_time
        if current_play_time <= 0 and last_play_time > 0:
            do_skip = True
        else:
            duration = self.getTotalDuration()
            do_skip = duration >= 0 and current_play_time >= duration and last_play_time < duration
        if do_skip:
            self._notify_start_listeners(in_reverse)
            self._skip_to_end_value(in_reverse)
            self._notify_end_listeners(in_reverse)

    def _skip_to_end_value(self, in_reverse):
        self._init_animation()
        end_fraction = 0.0 if in_reverse else 1.0
        if _rem(self._repeat_count, 2) == 1 and self._repeat_mode == ValueAnimator.REVERSE:
            end_fraction = 0.0
        self._animate_value(end_fraction)

    def _is_initialized(self):
        return self._initialized

    def doAnimationFrame(self, frameTime):
        frame_time = _l(frameTime)
        if self._start_time < 0:
            self._start_time = frame_time if self._reversing else frame_time + _to_long(_f(_f(self._start_delay) * self._resolve_duration_scale()))
        if self._paused:
            self._pause_time = frame_time
            self._remove_animation_callback()
            return False
        if self._resumed:
            self._resumed = False
            if self._pause_time > 0:
                self._start_time += frame_time - self._pause_time
        if not self._running:
            if self._start_time > frame_time and self._seek_fraction == -1:
                return False
            self._running = True
            self._start_animation()
        if self._last_frame_time < 0:
            if self._seek_fraction >= 0:
                seek_time = _to_long(_f(_f(self._scaled_duration()) * self._seek_fraction))
                self._start_time = frame_time - seek_time
                self._seek_fraction = -1.0
            self._start_time_committed = False
        self._last_frame_time = frame_time
        current_time = max(frame_time, self._start_time)
        finished = self._animate_based_on_time(current_time)
        if finished:
            self._end_animation()
        return finished

    def _pulse_animation_frame(self, frame_time):
        if self._self_pulse:
            return False
        return self.doAnimationFrame(frame_time)

    def _remove_animation_callback(self):
        if not self._self_pulse:
            return
        self.getAnimationHandler().removeCallback(self)

    def _add_animation_callback(self, delay):
        if not self._self_pulse:
            return
        self.getAnimationHandler().addAnimationFrameCallback(self, delay)

    def getAnimatedFraction(self):
        return Float32(self._current_fraction)

    def _animate_value(self, fraction):
        if self._values is None:
            return
        fraction = _interpolate(self._interpolator, fraction)
        self._current_fraction = fraction
        for holder in self._values:
            holder._calculate_value(fraction)
        if self._seek_fraction >= 0 or self._start_listeners_called:
            self._call_on_list(self._update_listeners, _on_update, self, False)

    def clone(self):
        clone = Animator.clone(self)
        if self._update_listeners is not None:
            clone._update_listeners = jcollections.ArrayList(self._update_listeners)
        clone._seek_fraction = -1.0
        clone._reversing = False
        clone._initialized = False
        clone._started = False
        clone._running = False
        clone._paused = False
        clone._resumed = False
        clone._start_time = -1
        clone._start_time_committed = False
        clone._animation_end_requested = False
        clone._pause_time = -1
        clone._last_frame_time = -1
        clone._first_frame_time = -1
        clone._overall_fraction = 0.0
        clone._current_fraction = 0.0
        clone._self_pulse = True
        clone._suppress_self_pulse_requested = False
        if self._values is not None:
            holders = [holder.clone() for holder in self._values]
            clone._values = jvm.array_type('android.animation.PropertyValuesHolder')(holders)
            clone._values_map = {}
            for holder in holders:
                clone._values_map[holder.getPropertyName()] = holder
        return clone

    @staticmethod
    def getCurrentAnimationsCount():
        return AnimationHandler.getAnimationCount()

    def toString(self):
        text = 'ValueAnimator@%x' % self.hashCode()
        if self._values is not None:
            for holder in self._values:
                text += '\n    ' + holder.toString()
        return text

    def setAllowRunningAsynchronously(self, mayRunAsync):
        pass

    def getAnimationHandler(self):
        return self._animation_handler if self._animation_handler is not None else AnimationHandler.getInstance()

    def setAnimationHandler(self, animationHandler):
        self._animation_handler = animationHandler


ValueAnimator._default_interpolator = AccelerateDecelerateInterpolator()


@java_class('android.animation.ObjectAnimator')
class ObjectAnimator(ValueAnimator):
    def __init__(self, *arguments):
        ValueAnimator.__init__(self)
        self._target = None
        self._property_name = None
        self._property = None
        self._auto_cancel = False
        if len(arguments) == 2:
            self.setTarget(arguments[0])
            if isinstance(arguments[1], str):
                self.setPropertyName(arguments[1])
            else:
                self.setProperty(arguments[1])

    def setPropertyName(self, propertyName):
        if self._values is not None:
            holder = self._values[0]
            old_name = holder.getPropertyName()
            holder.setPropertyName(propertyName)
            self._values_map.pop(old_name, None)
            self._values_map[propertyName] = holder
        self._property_name = propertyName
        self._initialized = False

    def setProperty(self, property):
        if self._values is not None:
            holder = self._values[0]
            old_name = holder.getPropertyName()
            holder.setProperty(property)
            self._values_map.pop(old_name, None)
            self._values_map[self._property_name] = holder
        if self._property is not None:
            self._property_name = property.getName()
        self._property = property
        self._initialized = False

    def getPropertyName(self):
        if self._property_name is not None:
            return self._property_name
        if self._property is not None:
            return self._property.getName()
        name = None
        if self._values is not None and len(self._values) > 0:
            for index, holder in enumerate(self._values):
                name = '' if index == 0 else name + ','
                name += jcollections.jstr(holder.getPropertyName())
        return name

    def _name_for_trace(self):
        return 'animator:' + jcollections.jstr(self.getPropertyName())

    @staticmethod
    def _path_holders(target, x_name, y_name, path, integer):
        keyframes = KeyframeSet.ofPath(path)
        if integer:
            x = PropertyValuesHolder._of_keyframes(x_name, keyframes.createXIntKeyframes())
            y = PropertyValuesHolder._of_keyframes(y_name, keyframes.createYIntKeyframes())
        else:
            x = PropertyValuesHolder._of_keyframes(x_name, keyframes.createXFloatKeyframes())
            y = PropertyValuesHolder._of_keyframes(y_name, keyframes.createYFloatKeyframes())
        return ObjectAnimator.ofPropertyValuesHolder(target, x, y)

    @staticmethod
    def ofInt(target, nameOrProperty, *values):
        if len(values) == 2 and _is_instance(values[1], 'android.graphics.Path'):
            return ObjectAnimator._path_holders(target, nameOrProperty, values[0], values[1], True)
        animator = ObjectAnimator(target, nameOrProperty)
        animator.setIntValues(*values)
        return animator

    @staticmethod
    def ofMultiInt(target, propertyName, *arguments):
        return ObjectAnimator.ofPropertyValuesHolder(target, PropertyValuesHolder.ofMultiInt(propertyName, *arguments))

    @staticmethod
    def ofArgb(target, nameOrProperty, *values):
        animator = ObjectAnimator.ofInt(target, nameOrProperty, *values)
        animator.setEvaluator(ArgbEvaluator.getInstance())
        return animator

    @staticmethod
    def ofFloat(target, nameOrProperty, *values):
        if len(values) == 2 and _is_instance(values[1], 'android.graphics.Path'):
            return ObjectAnimator._path_holders(target, nameOrProperty, values[0], values[1], False)
        animator = ObjectAnimator(target, nameOrProperty)
        animator.setFloatValues(*values)
        return animator

    @staticmethod
    def ofMultiFloat(target, propertyName, *arguments):
        return ObjectAnimator.ofPropertyValuesHolder(target, PropertyValuesHolder.ofMultiFloat(propertyName, *arguments))

    @staticmethod
    def ofObject(target, nameOrProperty, *arguments):
        if len(arguments) == 2 and _is_instance(arguments[1], 'android.graphics.Path') and (
                arguments[0] is None or _is_instance(arguments[0], 'android.animation.TypeConverter')):
            return ObjectAnimator.ofPropertyValuesHolder(target, PropertyValuesHolder.ofObject(nameOrProperty, arguments[0], arguments[1]))
        if not isinstance(nameOrProperty, str) and arguments and _is_instance(arguments[0], 'android.animation.TypeConverter'):
            return ObjectAnimator.ofPropertyValuesHolder(target, PropertyValuesHolder.ofObject(nameOrProperty, *arguments))
        animator = ObjectAnimator(target, nameOrProperty)
        animator.setObjectValues(*arguments[1:])
        animator.setEvaluator(arguments[0])
        return animator

    @staticmethod
    def ofPropertyValuesHolder(target, *values):
        animator = ObjectAnimator()
        animator.setTarget(target)
        animator.setValues(*values)
        return animator

    def setIntValues(self, *values):
        values = _varargs(values)
        if self._values is None or len(self._values) == 0:
            if self._property is not None:
                self.setValues(PropertyValuesHolder.ofInt(self._property, values))
            else:
                self.setValues(PropertyValuesHolder.ofInt(self._property_name, values))
        else:
            ValueAnimator.setIntValues(self, values)

    def setFloatValues(self, *values):
        values = _varargs(values)
        if self._values is None or len(self._values) == 0:
            if self._property is not None:
                self.setValues(PropertyValuesHolder.ofFloat(self._property, values))
            else:
                self.setValues(PropertyValuesHolder.ofFloat(self._property_name, values))
        else:
            ValueAnimator.setFloatValues(self, values)

    def setObjectValues(self, *values):
        values = _object_varargs(values)
        if self._values is None or len(self._values) == 0:
            if self._property is not None:
                self.setValues(PropertyValuesHolder.ofObject(self._property, None, values))
            else:
                self.setValues(PropertyValuesHolder.ofObject(self._property_name, None, values))
        else:
            ValueAnimator.setObjectValues(self, values)

    def setAutoCancel(self, cancel):
        self._auto_cancel = bool(cancel)

    def _has_same_target_and_properties(self, animator):
        if isinstance(animator, ObjectAnimator):
            theirs = animator.getValues()
            if animator.getTarget() is self.getTarget() and len(self._values) == len(theirs):
                for mine, other in zip(self._values, theirs):
                    if mine.getPropertyName() is None or mine.getPropertyName() != other.getPropertyName():
                        return False
                return True
        return False

    def start(self):
        AnimationHandler.getInstance()._auto_cancel_based_on(self)
        ValueAnimator.start(self)

    def _should_auto_cancel(self, animator):
        if animator is None:
            return False
        if isinstance(animator, ObjectAnimator):
            if animator._auto_cancel and self._has_same_target_and_properties(animator):
                return True
        return False

    def _init_animation(self):
        if not self._initialized:
            target = self.getTarget()
            if target is not None:
                for holder in self._values:
                    holder._setup_setter_and_getter(target)
            ValueAnimator._init_animation(self)

    def setDuration(self, duration):
        ValueAnimator.setDuration(self, duration)
        return self

    def getTarget(self):
        return None if self._target is None else self._target.get()

    def setTarget(self, target):
        old_target = self.getTarget()
        if old_target is not target:
            if self.isStarted():
                self.cancel()
            self._target = None if target is None else _Reference(target)
            self._initialized = False

    def setupStartValues(self):
        self._init_animation()
        target = self.getTarget()
        if target is not None:
            for holder in self._values:
                holder._setup_start_value(target)

    def setupEndValues(self):
        self._init_animation()
        target = self.getTarget()
        if target is not None:
            for holder in self._values:
                holder._setup_end_value(target)

    def _animate_value(self, fraction):
        target = self.getTarget()
        if self._target is not None and target is None:
            self.cancel()
            return
        ValueAnimator._animate_value(self, fraction)
        for holder in self._values:
            holder._set_animated_value(target)

    def clone(self):
        return ValueAnimator.clone(self)

    def toString(self):
        text = 'ObjectAnimator@%x, target %s' % (self.hashCode(), jcollections.jstr(self.getTarget()))
        if self._values is not None:
            for holder in self._values:
                text += '\n    ' + holder.toString()
        return text


@java_interface('android.animation.TimeAnimator$TimeListener')
class TimeListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onTimeUpdate(self, animation, totalTime, deltaTime):
        raise _abstract('void android.animation.TimeAnimator$TimeListener.onTimeUpdate(android.animation.TimeAnimator, long, long)')


@java_class('android.animation.TimeAnimator')
class TimeAnimator(ValueAnimator):
    TimeListener = TimeListener

    def __init__(self):
        ValueAnimator.__init__(self)
        self._time_listener = None
        self._previous_time = -1

    def start(self):
        self._previous_time = -1
        ValueAnimator.start(self)

    def _animate_based_on_time(self, current_time):
        if self._time_listener is not None:
            total_time = current_time - self._start_time
            delta_time = 0 if self._previous_time < 0 else current_time - self._previous_time
            self._previous_time = current_time
            _invoke(self._time_listener, 'onTimeUpdate', self, total_time, delta_time)
        return False

    def setCurrentPlayTime(self, playTime):
        current_time = AnimationUtils.currentAnimationTimeMillis()
        self._start_time = max(self._start_time, current_time - _l(playTime))
        self._start_time_committed = True
        self._animate_based_on_time(current_time)

    def setTimeListener(self, listener):
        self._time_listener = listener

    def _animate_value(self, fraction):
        pass

    def _init_animation(self):
        pass


class _Node(object):
    def __init__(self, animation):
        self.animation = animation
        self.child_nodes = None
        self.ended = False
        self.siblings = None
        self.parents = None
        self.latest_parent = None
        self.parents_added = False
        self.start_time = 0
        self.end_time = 0
        self.total_duration = 0

    def clone(self):
        node = _Node.__new__(_Node)
        node.__dict__.update(self.__dict__)
        node.animation = self.animation.clone()
        if self.child_nodes is not None:
            node.child_nodes = list(self.child_nodes)
        if self.siblings is not None:
            node.siblings = list(self.siblings)
        if self.parents is not None:
            node.parents = list(self.parents)
        node.ended = False
        return node

    def add_child(self, node):
        if self.child_nodes is None:
            self.child_nodes = []
        if node not in self.child_nodes:
            self.child_nodes.append(node)
            node.add_parent(self)

    def add_sibling(self, node):
        if self.siblings is None:
            self.siblings = []
        if node not in self.siblings:
            self.siblings.append(node)
            node.add_sibling(self)

    def add_parent(self, node):
        if self.parents is None:
            self.parents = []
        if node not in self.parents:
            self.parents.append(node)
            node.add_child(self)

    def add_parents(self, parents):
        if parents is None:
            return
        for parent in list(parents):
            self.add_parent(parent)


class _AnimationEvent(object):
    START = 0
    DELAY_ENDED = 1
    END = 2

    def __init__(self, node, event):
        self.node = node
        self.event = event

    def time(self):
        if self.event == _AnimationEvent.START:
            return self.node.start_time
        if self.event == _AnimationEvent.DELAY_ENDED:
            if self.node.start_time == _DURATION_INFINITE:
                return _DURATION_INFINITE
            return self.node.start_time + self.node.animation.getStartDelay()
        return self.node.end_time


def _compare_events(first, second):
    t1 = first.time()
    t2 = second.time()
    if t1 == t2:
        if second.event + first.event == _AnimationEvent.START + _AnimationEvent.DELAY_ENDED:
            return first.event - second.event
        return second.event - first.event
    if t2 == _DURATION_INFINITE:
        return -1
    if t1 == _DURATION_INFINITE:
        return 1
    return _i(t1 - t2)


class _SeekState(object):
    def __init__(self, owner):
        self._owner = owner
        self.play_time = -1
        self.seeking_in_reverse = False

    def reset(self):
        self.play_time = -1
        self.seeking_in_reverse = False

    def set_play_time(self, play_time, in_reverse):
        owner = self._owner
        if owner.getTotalDuration() != _DURATION_INFINITE:
            self.play_time = min(play_time, owner.getTotalDuration() - owner._start_delay)
        else:
            self.play_time = play_time
        self.play_time = max(0, self.play_time)
        self.seeking_in_reverse = in_reverse

    def update_seek_direction(self, in_reverse):
        owner = self._owner
        if in_reverse and owner.getTotalDuration() == _DURATION_INFINITE:
            raise _exc('java.lang.UnsupportedOperationException', 'Error: Cannot reverse infinite animator set')
        if self.play_time >= 0:
            if in_reverse != self.seeking_in_reverse:
                self.play_time = owner.getTotalDuration() - owner._start_delay - self.play_time
                self.seeking_in_reverse = in_reverse

    def get_play_time(self):
        return self.play_time

    def get_play_time_normalized(self):
        owner = self._owner
        if owner._reversing:
            return owner.getTotalDuration() - owner._start_delay - self.play_time
        return self.play_time

    def is_active(self):
        return self.play_time != -1


class _SetEndListener(AnimatorListenerAdapter):
    def __init__(self, owner):
        self._owner = owner

    def onAnimationEnd(self, animation, *isReverse):
        node = self._owner._node_map.get(animation)
        if node is None:
            raise _exc('android.util.AndroidRuntimeException', 'Error: animation ended is not in the node map')
        node.ended = True


jvm.register(_SetEndListener, 'android.animation.AnimatorSet$1')


def _target_sdk():
    application = jvm.python_class('android.app.ActivityThread').currentApplication()
    if application is None:
        return None
    info = application.getApplicationInfo()
    if info is None:
        return None
    return info.targetSdkVersion


@java_class('android.animation.AnimatorSet')
class AnimatorSet(Animator, AnimationHandler.AnimationFrameCallback):
    def __init__(self):
        Animator.__init__(self)
        self._playing_set = []
        self._node_map = {}
        self._events = []
        self._nodes = []
        self._dependency_dirty = False
        self._started = False
        self._start_delay = 0
        self._delay_anim = ValueAnimator.ofFloat(0.0, 1.0).setDuration(0)
        self._root_node = _Node(self._delay_anim)
        self._duration = -1
        self._interpolator = None
        self._total_duration = 0
        self._last_frame_time = -1
        self._first_frame = -1
        self._last_event_id = -1
        self._reversing = False
        self._self_pulse = True
        self._seek_state = _SeekState(self)
        self._children_initialized = False
        self._pause_time = -1
        self._child_start_and_stop_times = None
        self._animation_end_listener = _SetEndListener(self)
        self._node_map[self._delay_anim] = self._root_node
        self._nodes.append(self._root_node)
        target_sdk = _target_sdk()
        if target_sdk is None:
            self._should_ignore_end_without_start = True
            pre_o = True
        else:
            self._should_ignore_end_without_start = target_sdk < 24
            pre_o = target_sdk < 26
        self._should_reset_values_at_start = not pre_o
        self._end_can_be_called = not pre_o

    def playTogether(self, *items):
        items = _varargs(items) if not (len(items) == 1 and isinstance(items[0], JavaObject) and not isinstance(items[0], Animator)) else list(items[0])
        if items:
            builder = self.play(items[0])
            for item in items[1:]:
                builder.with_(item)

    def playSequentially(self, *items):
        items = _varargs(items) if not (len(items) == 1 and isinstance(items[0], JavaObject) and not isinstance(items[0], Animator)) else list(items[0])
        if items:
            if len(items) == 1:
                self.play(items[0])
            else:
                for index in range(len(items) - 1):
                    self.play(items[index]).before(items[index + 1])

    def getChildAnimations(self):
        children = jcollections.ArrayList()
        for node in self._nodes:
            if node is not self._root_node:
                children.add(node.animation)
        return children

    def setTarget(self, target):
        for node in self._nodes:
            animation = node.animation
            if isinstance(animation, (AnimatorSet, ObjectAnimator)):
                animation.setTarget(target)

    def getChangingConfigurations(self):
        configurations = Animator.getChangingConfigurations(self)
        for node in self._nodes:
            configurations |= node.animation.getChangingConfigurations()
        return configurations

    def setInterpolator(self, interpolator):
        self._interpolator = interpolator

    def getInterpolator(self):
        return self._interpolator

    def play(self, anim):
        if anim is not None:
            return AnimatorSet.Builder(self, anim)
        return None

    def cancel(self):
        _require_looper('Animators may only be run on Looper threads')
        if self.isStarted() or self._start_listeners_called:
            self._notify_listeners(_on_cancel, False)
            self._call_on_playing_set(lambda animator: animator.cancel())
            del self._playing_set[:]
            self._end_animation()

    def _call_on_playing_set(self, consumer):
        for node in list(self._playing_set):
            consumer(node.animation)

    def _force_to_end(self):
        if self._end_can_be_called:
            self.end()
            return
        if self._reversing:
            self._handle_animation_events(self._last_event_id, 0, self.getTotalDuration())
        else:
            zero_scale_play_time = self.getTotalDuration()
            if zero_scale_play_time == _DURATION_INFINITE:
                zero_scale_play_time = _INT_MAX
            self._handle_animation_events(self._last_event_id, len(self._events) - 1, zero_scale_play_time)
        del self._playing_set[:]
        self._end_animation()

    def end(self):
        _require_looper('Animators may only be run on Looper threads')
        if self._should_ignore_end_without_start and not self.isStarted():
            return
        if self.isStarted():
            self._started = False
            if self._reversing:
                self._last_event_id = len(self._events) if self._last_event_id == -1 else self._last_event_id
                for event_id in range(self._last_event_id - 1, -1, -1):
                    event = self._events[event_id]
                    animation = event.node.animation
                    if self._node_map[animation].ended:
                        continue
                    if event.event == _AnimationEvent.END:
                        animation.reverse()
                    elif event.event == _AnimationEvent.DELAY_ENDED and animation.isStarted():
                        animation.end()
            else:
                for event_id in range(self._last_event_id + 1, len(self._events)):
                    event = self._events[event_id]
                    animation = event.node.animation
                    if self._node_map[animation].ended:
                        continue
                    if event.event == _AnimationEvent.START:
                        animation.start()
                    elif event.event == _AnimationEvent.END and animation.isStarted():
                        animation.end()
        self._end_animation()

    def isRunning(self):
        if self._start_delay == 0:
            return self._started
        return self._last_frame_time > 0

    def isStarted(self):
        return self._started

    def getStartDelay(self):
        return self._start_delay

    def setStartDelay(self, startDelay):
        start_delay = _l(startDelay)
        if start_delay < 0:
            _log('w', 'AnimatorSet', 'Start delay should always be non-negative')
            start_delay = 0
        delta = start_delay - self._start_delay
        if delta == 0:
            return
        self._start_delay = start_delay
        if not self._dependency_dirty:
            for node in self._nodes:
                if node is self._root_node:
                    node.end_time = self._start_delay
                else:
                    node.start_time = _DURATION_INFINITE if node.start_time == _DURATION_INFINITE else node.start_time + delta
                    node.end_time = _DURATION_INFINITE if node.end_time == _DURATION_INFINITE else node.end_time + delta
            if self._total_duration != _DURATION_INFINITE:
                self._total_duration += delta

    def getDuration(self):
        return self._duration

    def setDuration(self, duration):
        duration = _l(duration)
        if duration < 0:
            raise _exc('java.lang.IllegalArgumentException', 'duration must be a value of zero or greater')
        self._dependency_dirty = True
        self._duration = duration
        return self

    def setupStartValues(self):
        for node in self._nodes:
            if node is not self._root_node:
                node.animation.setupStartValues()

    def setupEndValues(self):
        for node in self._nodes:
            if node is not self._root_node:
                node.animation.setupEndValues()

    def pause(self):
        _require_looper('Animators may only be run on Looper threads')
        previously_paused = self._paused
        Animator.pause(self)
        if not previously_paused and self._paused:
            self._pause_time = -1
            self._call_on_playing_set(lambda animator: animator.pause())

    def resume(self):
        _require_looper('Animators may only be run on Looper threads')
        previously_paused = self._paused
        Animator.resume(self)
        if previously_paused and not self._paused:
            if self._pause_time >= 0:
                self._add_animation_callback(0)
            self._call_on_playing_set(lambda animator: animator.resume())

    def start(self):
        self._start(False, True)

    def _start_without_pulsing(self, in_reverse):
        self._start(in_reverse, False)

    def _init_animation(self):
        if self._interpolator is not None:
            for node in self._nodes:
                node.animation.setInterpolator(self._interpolator)
        self._update_animators_duration()
        self._create_dependency_graph()

    def _start(self, in_reverse, self_pulse):
        _require_looper('Animators may only be run on Looper threads')
        if in_reverse == self._reversing and self_pulse == self._self_pulse and self._started:
            return
        self._started = True
        self._self_pulse = self_pulse
        self._paused = False
        self._pause_time = -1
        for node in self._nodes:
            node.ended = False
            node.animation.setAllowRunningAsynchronously(False)
        self._init_animation()
        if in_reverse and not self.canReverse():
            raise _exc('java.lang.UnsupportedOperationException', 'Cannot reverse infinite AnimatorSet')
        self._reversing = in_reverse
        empty = AnimatorSet._is_empty_set(self)
        if not empty:
            self._start_animation()
        self._notify_start_listeners(in_reverse)
        if empty:
            self.end()

    @staticmethod
    def _is_empty_set(animator_set):
        if animator_set.getStartDelay() > 0:
            return False
        children = animator_set.getChildAnimations()
        for index in range(children.size()):
            animation = children.get(index)
            if not isinstance(animation, AnimatorSet):
                return False
            if not AnimatorSet._is_empty_set(animation):
                return False
        return True

    def _update_animators_duration(self):
        if self._duration >= 0:
            for node in self._nodes:
                node.animation.setDuration(self._duration)
        self._delay_anim.setDuration(self._start_delay)

    def _skip_to_end_value(self, in_reverse):
        self._init_animation()
        self._init_children()
        if in_reverse:
            for index in range(len(self._events) - 1, -1, -1):
                event = self._events[index]
                if event.event == _AnimationEvent.DELAY_ENDED:
                    event.node.animation._skip_to_end_value(True)
        else:
            for event in list(self._events):
                if event.event == _AnimationEvent.END:
                    event.node.animation._skip_to_end_value(False)

    def _animate_based_on_play_time(self, current_play_time, last_play_time, in_reverse):
        if current_play_time < 0 or last_play_time < -1:
            raise _exc('java.lang.UnsupportedOperationException', 'Error: Play time should never be negative.')
        if in_reverse:
            duration = self.getTotalDuration()
            if duration == _DURATION_INFINITE:
                raise _exc('java.lang.UnsupportedOperationException', 'Cannot reverse AnimatorSet with infinite duration')
            current_play_time = min(current_play_time, duration)
            current_play_time = duration - current_play_time
            last_play_time = duration - last_play_time
        times = self._ensure_child_start_and_end_times()
        index = AnimatorSet._find_next_index(last_play_time, times)
        end_index = AnimatorSet._find_next_index(current_play_time, times)
        if current_play_time >= last_play_time:
            while index < end_index:
                play_time = times[index]
                if last_play_time != play_time:
                    self._animate_skip_to_ends(play_time, last_play_time)
                    self._animate_values_in_range(play_time, last_play_time)
                    last_play_time = play_time
                index += 1
        else:
            while index > end_index:
                index -= 1
                play_time = times[index]
                if last_play_time != play_time:
                    self._animate_skip_to_ends(play_time, last_play_time)
                    self._animate_values_in_range(play_time, last_play_time)
                    last_play_time = play_time
        if current_play_time != last_play_time:
            self._animate_skip_to_ends(current_play_time, last_play_time)
            self._animate_values_in_range(current_play_time, last_play_time)

    @staticmethod
    def _find_next_index(play_time, times):
        low, high = 0, len(times) - 1
        while low <= high:
            middle = (low + high) >> 1
            value = times[middle]
            if value < play_time:
                low = middle + 1
            elif value > play_time:
                high = middle - 1
            else:
                return middle + 1
        return low

    def _animate_skip_to_ends(self, current_play_time, last_play_time):
        self._init_animation()
        if last_play_time > current_play_time:
            self._notify_start_listeners(True)
            for index in range(len(self._events) - 1, -1, -1):
                event = self._events[index]
                node = event.node
                if event.event == _AnimationEvent.END and node.start_time != _DURATION_INFINITE:
                    animator = node.animation
                    start = node.start_time
                    end = _LONG_MAX if node.total_duration == _DURATION_INFINITE else node.end_time
                    if current_play_time <= start < last_play_time:
                        animator._animate_skip_to_ends(0, last_play_time - node.start_time)
                        if node in self._playing_set:
                            self._playing_set.remove(node)
                    elif start <= current_play_time <= end:
                        animator._animate_skip_to_ends(current_play_time - node.start_time, last_play_time - node.start_time)
                        if node not in self._playing_set:
                            self._playing_set.append(node)
            if current_play_time <= 0:
                self._notify_end_listeners(True)
        else:
            self._notify_start_listeners(False)
            for event in list(self._events):
                node = event.node
                if event.event == _AnimationEvent.DELAY_ENDED and node.start_time != _DURATION_INFINITE:
                    animator = node.animation
                    start = node.start_time
                    end = _LONG_MAX if node.total_duration == _DURATION_INFINITE else node.end_time
                    if last_play_time < end <= current_play_time:
                        animator._animate_skip_to_ends(end - node.start_time, last_play_time - node.start_time)
                        if node in self._playing_set:
                            self._playing_set.remove(node)
                    elif start <= current_play_time <= end:
                        animator._animate_skip_to_ends(current_play_time - node.start_time, last_play_time - node.start_time)
                        if node not in self._playing_set:
                            self._playing_set.append(node)
            if current_play_time >= self.getTotalDuration():
                self._notify_end_listeners(False)

    def _animate_values_in_range(self, current_play_time, last_play_time):
        self._init_animation()
        if last_play_time < 0 or (last_play_time == 0 and current_play_time > 0):
            self._notify_start_listeners(False)
        else:
            duration = self.getTotalDuration()
            if duration >= 0 and (last_play_time > duration or (last_play_time == duration and current_play_time < duration)):
                self._notify_start_listeners(True)
        for event in list(self._events):
            node = event.node
            if event.event == _AnimationEvent.DELAY_ENDED and node.start_time != _DURATION_INFINITE:
                animator = node.animation
                start = node.start_time
                end = _LONG_MAX if node.total_duration == _DURATION_INFINITE else node.end_time
                if (start < current_play_time < end) or (start == current_play_time and last_play_time < start) or (
                        end == current_play_time and last_play_time > end):
                    animator._animate_values_in_range(current_play_time - node.start_time, max(-1, last_play_time - node.start_time))

    def _ensure_child_start_and_end_times(self):
        if self._child_start_and_stop_times is None:
            times = []
            self._get_start_and_end_times(times, 0)
            times.sort()
            self._child_start_and_stop_times = times
        return self._child_start_and_stop_times

    def _get_start_and_end_times(self, times, offset):
        for event in list(self._events):
            if event.event == _AnimationEvent.DELAY_ENDED and event.node.start_time != _DURATION_INFINITE:
                event.node.animation._get_start_and_end_times(times, offset + event.node.start_time)

    def _is_initialized(self):
        if self._children_initialized:
            return True
        initialized = all(node.animation._is_initialized() for node in self._nodes)
        self._children_initialized = initialized
        return self._children_initialized

    def setCurrentPlayTime(self, playTime):
        play_time = _l(playTime)
        if self._reversing and self.getTotalDuration() == _DURATION_INFINITE:
            raise _exc('java.lang.UnsupportedOperationException', 'Error: Cannot seek in reverse in an infinite AnimatorSet')
        if (self.getTotalDuration() != _DURATION_INFINITE and play_time > self.getTotalDuration() - self._start_delay) or play_time < 0:
            raise _exc('java.lang.UnsupportedOperationException', 'Error: Play time should always be in between 0 and duration.')
        self._init_animation()
        last_play_time = self._seek_state.get_play_time()
        if not self.isStarted() or self.isPaused():
            if self._reversing and not self.isStarted():
                raise _exc('java.lang.UnsupportedOperationException', 'Error: Something went wrong. mReversing should not be set when AnimatorSet is not started.')
            if not self._seek_state.is_active():
                self._find_latest_event_id_for_time(0)
                self._init_children()
                self._skip_to_end_value(not self._reversing)
                self._seek_state.set_play_time(0, self._reversing)
        self._seek_state.set_play_time(play_time, self._reversing)
        self._animate_based_on_play_time(play_time, last_play_time, self._reversing)

    def getCurrentPlayTime(self):
        if self._seek_state.is_active():
            return self._seek_state.get_play_time()
        if self._last_frame_time == -1:
            return 0
        scale = _f(ValueAnimator.getDurationScale())
        scale = 1.0 if scale == 0 else scale
        if self._reversing:
            return _to_long(_f(_f(self._last_frame_time - self._first_frame) / scale))
        return _to_long(_f(_f(self._last_frame_time - self._first_frame - self._start_delay) / scale))

    def _init_children(self):
        if not self._is_initialized():
            self._children_initialized = True
            self._skip_to_end_value(False)

    def doAnimationFrame(self, frameTime):
        frame_time = _l(frameTime)
        scale = _f(ValueAnimator.getDurationScale())
        if scale == 0.0:
            self._force_to_end()
            return True
        if self._first_frame < 0:
            self._first_frame = frame_time
        if self._paused:
            self._pause_time = frame_time
            self._remove_animation_callback()
            return False
        if self._pause_time > 0:
            self._first_frame += frame_time - self._pause_time
            self._pause_time = -1
        if self._seek_state.is_active():
            self._seek_state.update_seek_direction(self._reversing)
            if self._reversing:
                self._first_frame = _to_long(_f(frame_time - _f(_f(self._seek_state.get_play_time()) * scale)))
            else:
                self._first_frame = _to_long(_f(frame_time - _f(_f(self._seek_state.get_play_time() + self._start_delay) * scale)))
            self._seek_state.reset()
        if not self._reversing and frame_time < _f(self._first_frame + _f(_f(self._start_delay) * scale)):
            return False
        unscaled_play_time = _to_long(_f(_f(frame_time - self._first_frame) / scale))
        self._last_frame_time = frame_time
        latest_id = self._find_latest_event_id_for_time(unscaled_play_time)
        start_id = self._last_event_id
        self._handle_animation_events(start_id, latest_id, unscaled_play_time)
        self._last_event_id = latest_id
        index = 0
        while index < len(self._playing_set):
            node = self._playing_set[index]
            if not node.ended:
                self._pulse_frame(node, self._play_time_for_node(unscaled_play_time, node))
            index += 1
        for index in range(len(self._playing_set) - 1, -1, -1):
            if self._playing_set[index].ended:
                del self._playing_set[index]
        if self._reversing:
            if len(self._playing_set) == 1 and self._playing_set[0] is self._root_node:
                finished = True
            else:
                finished = len(self._playing_set) == 0 and self._last_event_id < 3
        else:
            finished = len(self._playing_set) == 0 and self._last_event_id == len(self._events) - 1
        if finished:
            self._end_animation()
            return True
        return False

    def commitAnimationFrame(self, frameTime):
        pass

    def _pulse_animation_frame(self, frame_time):
        return self.doAnimationFrame(frame_time)

    def _handle_animation_events(self, start_id, latest_id, play_time):
        if self._reversing:
            start_id = len(self._events) if start_id == -1 else start_id
            for index in range(start_id - 1, latest_id - 1, -1):
                event = self._events[index]
                node = event.node
                if event.event == _AnimationEvent.END:
                    if node.animation.isStarted():
                        node.animation.cancel()
                    node.ended = False
                    self._playing_set.append(event.node)
                    node.animation._start_without_pulsing(True)
                    self._pulse_frame(node, 0)
                elif event.event == _AnimationEvent.DELAY_ENDED and not node.ended:
                    self._pulse_frame(node, self._play_time_for_node(play_time, node))
        else:
            for index in range(start_id + 1, latest_id + 1):
                event = self._events[index]
                node = event.node
                if event.event == _AnimationEvent.START:
                    self._playing_set.append(event.node)
                    if node.animation.isStarted():
                        node.animation.cancel()
                    node.ended = False
                    node.animation._start_without_pulsing(False)
                    self._pulse_frame(node, 0)
                elif event.event == _AnimationEvent.END and not node.ended:
                    self._pulse_frame(node, self._play_time_for_node(play_time, node))

    def _pulse_frame(self, node, play_time):
        if not node.ended:
            scale = _f(ValueAnimator.getDurationScale())
            scale = 1.0 if scale == 0 else scale
            node.ended = bool(node.animation._pulse_animation_frame(_to_long(_f(_f(play_time) * scale))))

    def _play_time_for_node(self, overall_play_time, node, *in_reverse):
        reverse = in_reverse[0] if in_reverse else self._reversing
        if reverse:
            overall_play_time = self.getTotalDuration() - overall_play_time
            return node.end_time - overall_play_time
        return overall_play_time - node.start_time

    def _start_animation(self):
        self._add_animation_end_listener()
        self._add_animation_callback(0)
        if self._seek_state.get_play_time_normalized() == 0 and self._reversing:
            self._seek_state.reset()
        if self._should_reset_values_at_start:
            self._init_children()
            self._skip_to_end_value(not self._reversing)
        if self._reversing or self._start_delay == 0 or self._seek_state.is_active():
            if self._seek_state.is_active():
                self._seek_state.update_seek_direction(self._reversing)
                play_time = self._seek_state.get_play_time()
            else:
                play_time = 0
            to_id = self._find_latest_event_id_for_time(play_time)
            self._handle_animation_events(-1, to_id, play_time)
            for index in range(len(self._playing_set) - 1, -1, -1):
                if self._playing_set[index].ended:
                    del self._playing_set[index]
            self._last_event_id = to_id

    def _add_animation_end_listener(self):
        for node in self._nodes[1:]:
            node.animation.addListener(self._animation_end_listener)

    def _remove_animation_end_listener(self):
        for node in self._nodes[1:]:
            node.animation.removeListener(self._animation_end_listener)

    def _find_latest_event_id_for_time(self, current_play_time):
        size = len(self._events)
        latest_id = self._last_event_id
        if self._reversing:
            current_play_time = self.getTotalDuration() - current_play_time
            self._last_event_id = size if self._last_event_id == -1 else self._last_event_id
            for index in range(self._last_event_id - 1, -1, -1):
                if self._events[index].time() >= current_play_time:
                    latest_id = index
        else:
            for index in range(self._last_event_id + 1, size):
                event_time = self._events[index].time()
                if event_time != _DURATION_INFINITE and event_time <= current_play_time:
                    latest_id = index
        return latest_id

    def _end_animation(self):
        self._started = False
        self._last_frame_time = -1
        self._first_frame = -1
        self._last_event_id = -1
        self._paused = False
        self._pause_time = -1
        self._seek_state.reset()
        del self._playing_set[:]
        self._remove_animation_callback()
        self._notify_end_listeners(self._reversing)
        self._remove_animation_end_listener()
        self._self_pulse = True
        self._reversing = False

    def _remove_animation_callback(self):
        if not self._self_pulse:
            return
        AnimationHandler.getInstance().removeCallback(self)

    def _add_animation_callback(self, delay):
        if not self._self_pulse:
            return
        AnimationHandler.getInstance().addAnimationFrameCallback(self, delay)

    def clone(self):
        clone = Animator.clone(self)
        clone._started = False
        clone._last_frame_time = -1
        clone._first_frame = -1
        clone._last_event_id = -1
        clone._paused = False
        clone._pause_time = -1
        clone._seek_state = _SeekState(clone)
        clone._self_pulse = True
        clone._start_listeners_called = False
        clone._playing_set = []
        clone._node_map = {}
        clone._nodes = []
        clone._events = []
        clone._animation_end_listener = _SetEndListener(clone)
        clone._reversing = False
        clone._dependency_dirty = True
        clones = {}
        for node in self._nodes:
            node_clone = node.clone()
            node_clone.animation.removeListener(self._animation_end_listener)
            clones[id(node)] = node_clone
            clone._nodes.append(node_clone)
            clone._node_map[node_clone.animation] = node_clone
        clone._root_node = clones[id(self._root_node)]
        clone._delay_anim = clone._root_node.animation
        for node in self._nodes:
            node_clone = clones[id(node)]
            node_clone.latest_parent = None if node.latest_parent is None else clones[id(node.latest_parent)]
            if node.child_nodes is not None:
                node_clone.child_nodes = [clones[id(item)] for item in node.child_nodes]
            if node.siblings is not None:
                node_clone.siblings = [clones[id(item)] for item in node.siblings]
            if node.parents is not None:
                node_clone.parents = [clones[id(item)] for item in node.parents]
        return clone

    def canReverse(self):
        return self.getTotalDuration() != _DURATION_INFINITE

    def reverse(self):
        self._start(True, True)

    def toString(self):
        text = 'AnimatorSet@%x{' % self.hashCode()
        for node in self._nodes:
            text += '\n    ' + node.animation.toString()
        return text + '\n}'

    def _create_dependency_graph(self):
        if not self._dependency_dirty:
            changed = False
            for node in self._nodes:
                if node.total_duration != node.animation.getTotalDuration():
                    changed = True
                    break
            if not changed:
                return
        self._dependency_dirty = False
        for node in self._nodes:
            node.parents_added = False
        for node in self._nodes:
            if node.parents_added:
                continue
            node.parents_added = True
            if node.siblings is None:
                continue
            AnimatorSet._find_siblings(node, node.siblings)
            node.siblings.remove(node)
            for sibling in list(node.siblings):
                node.add_parents(sibling.parents)
            for sibling in list(node.siblings):
                sibling.add_parents(node.parents)
                sibling.parents_added = True
        for node in self._nodes:
            if node is not self._root_node and node.parents is None:
                node.add_parent(self._root_node)
        visited = []
        self._root_node.start_time = 0
        self._root_node.end_time = self._delay_anim.getDuration()
        self._update_play_time(self._root_node, visited)
        self._sort_animation_events()
        self._total_duration = self._events[-1].time()

    def _sort_animation_events(self):
        events = []
        for node in self._nodes[1:]:
            events.append(_AnimationEvent(node, _AnimationEvent.START))
            events.append(_AnimationEvent(node, _AnimationEvent.DELAY_ENDED))
            events.append(_AnimationEvent(node, _AnimationEvent.END))
        events.sort(key=functools.cmp_to_key(_compare_events))
        size = len(events)
        index = 0
        while index < size:
            event = events[index]
            if event.event == _AnimationEvent.END:
                if event.node.start_time == event.node.end_time:
                    swap_start = True
                elif event.node.end_time == event.node.start_time + event.node.animation.getStartDelay():
                    swap_start = False
                else:
                    index += 1
                    continue
                start_event_id = size
                delay_end_id = size
                for other in range(index + 1, size):
                    if start_event_id < size and delay_end_id < size:
                        break
                    if events[other].node is event.node:
                        if events[other].event == _AnimationEvent.START:
                            start_event_id = other
                        elif events[other].event == _AnimationEvent.DELAY_ENDED:
                            delay_end_id = other
                if swap_start and start_event_id == len(events):
                    raise _exc('java.lang.UnsupportedOperationException', 'Something went wrong, no start isfound after stop for an animation that has the same start and endtime.')
                if delay_end_id == len(events):
                    raise _exc('java.lang.UnsupportedOperationException', 'Something went wrong, no startdelay end is found after stop for an animation')
                if swap_start:
                    start_event = events.pop(start_event_id)
                    events.insert(index, start_event)
                    index += 1
                delay_end_event = events.pop(delay_end_id)
                events.insert(index, delay_end_event)
                index += 2
            else:
                index += 1
        if events and events[0].event != _AnimationEvent.START:
            raise _exc('java.lang.UnsupportedOperationException', 'Sorting went bad, the start event should always be at index 0')
        events.insert(0, _AnimationEvent(self._root_node, _AnimationEvent.START))
        events.insert(1, _AnimationEvent(self._root_node, _AnimationEvent.DELAY_ENDED))
        events.insert(2, _AnimationEvent(self._root_node, _AnimationEvent.END))
        if events[-1].event in (_AnimationEvent.START, _AnimationEvent.DELAY_ENDED):
            raise _exc('java.lang.UnsupportedOperationException', 'Something went wrong, the last event is not an end event')
        self._events = events

    def _update_play_time(self, parent, visited):
        if parent.child_nodes is None:
            if parent is self._root_node:
                for node in self._nodes:
                    if node is not self._root_node:
                        node.start_time = _DURATION_INFINITE
                        node.end_time = _DURATION_INFINITE
            return
        visited.append(parent)
        for child in list(parent.child_nodes):
            child.total_duration = child.animation.getTotalDuration()
            if child in visited:
                for item in visited[visited.index(child):]:
                    item.latest_parent = None
                    item.start_time = _DURATION_INFINITE
                    item.end_time = _DURATION_INFINITE
                child.start_time = _DURATION_INFINITE
                child.end_time = _DURATION_INFINITE
                child.latest_parent = None
                _log('w', 'AnimatorSet', 'Cycle found in AnimatorSet: ' + self.toString())
                continue
            if child.start_time != _DURATION_INFINITE:
                if parent.end_time == _DURATION_INFINITE:
                    child.latest_parent = parent
                    child.start_time = _DURATION_INFINITE
                    child.end_time = _DURATION_INFINITE
                else:
                    if parent.end_time >= child.start_time:
                        child.latest_parent = parent
                        child.start_time = parent.end_time
                    child.end_time = _DURATION_INFINITE if child.total_duration == _DURATION_INFINITE else child.start_time + child.total_duration
            self._update_play_time(child, visited)
        visited.remove(parent)

    @staticmethod
    def _find_siblings(node, siblings):
        if node not in siblings:
            siblings.append(node)
            if node.siblings is None:
                return
            for sibling in list(node.siblings):
                AnimatorSet._find_siblings(sibling, siblings)

    def shouldPlayTogether(self):
        self._update_animators_duration()
        self._create_dependency_graph()
        return self._root_node.child_nodes is None or len(self._root_node.child_nodes) == len(self._nodes) - 1

    def getTotalDuration(self):
        self._update_animators_duration()
        self._create_dependency_graph()
        return self._total_duration

    def _node_for_animation(self, animation):
        node = self._node_map.get(animation)
        if node is None:
            node = _Node(animation)
            self._node_map[animation] = node
            self._nodes.append(node)
        return node

    @java_class('android.animation.AnimatorSet$Builder')
    class Builder(JavaObject):
        def __init__(self, owner, anim):
            self._owner = owner
            owner._dependency_dirty = True
            self._current_node = owner._node_for_animation(anim)

        @jvm.java_name('with')
        def with_(self, anim):
            node = self._owner._node_for_animation(anim)
            self._current_node.add_sibling(node)
            return self

        def before(self, anim):
            node = self._owner._node_for_animation(anim)
            self._current_node.add_child(node)
            return self

        def after(self, anim):
            if isinstance(anim, Animator):
                node = self._owner._node_for_animation(anim)
                self._current_node.add_parent(node)
                return self
            delay = ValueAnimator.ofFloat(0.0, 1.0)
            delay.setDuration(anim)
            self.after(delay)
            return self


setattr(AnimatorSet.Builder, 'with', AnimatorSet.Builder.__dict__['with_'])
