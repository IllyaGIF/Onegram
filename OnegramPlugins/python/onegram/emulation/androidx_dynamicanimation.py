import math
import threading

from onegram import jcollections, jvm
from onegram.emulation.android_animation_values import _abstract, _exc, _f, _F, _invoke, _l, _ldiv, _to_int
from onegram.jvm import Float32, JavaObject, java_class, java_interface

_FLOAT_MAX = 3.4028234663852886e38
_DOUBLE_MAX = 1.7976931348623157e308


def _uptime():
    return int(jvm.python_class('android.os.SystemClock').uptimeMillis())


def _require_main_thread(message):
    looper = jvm.python_class('android.os.Looper')
    if looper.myLooper() is not looper.getMainLooper():
        raise _exc('android.util.AndroidRuntimeException', message)


@java_class('androidx.dynamicanimation.animation.FloatPropertyCompat')
class FloatPropertyCompat(JavaObject):
    def __init__(self, name):
        self._property_name = name

    @staticmethod
    def createFloatPropertyCompat(property):
        return _FloatPropertyAdapter(property)

    def getValue(self, object):
        raise _abstract('float androidx.dynamicanimation.animation.FloatPropertyCompat.getValue(java.lang.Object)')

    def setValue(self, object, value):
        raise _abstract('void androidx.dynamicanimation.animation.FloatPropertyCompat.setValue(java.lang.Object, float)')


class _FloatPropertyAdapter(FloatPropertyCompat):
    def __init__(self, property):
        FloatPropertyCompat.__init__(self, property.getName())
        self._property = property

    def getValue(self, object):
        return _F(self._property.get(object))

    def setValue(self, object, value):
        self._property.setValue(object, _F(value))


jvm.register(_FloatPropertyAdapter, 'androidx.dynamicanimation.animation.FloatPropertyCompat$1')


@java_class('androidx.dynamicanimation.animation.FloatValueHolder')
class FloatValueHolder(JavaObject):
    def __init__(self, *value):
        self._value = 0.0
        if value:
            self.setValue(value[0])

    def setValue(self, value):
        self._value = _f(value)

    def getValue(self):
        return Float32(self._value)


@java_interface('androidx.dynamicanimation.animation.Force')
class Force(JavaObject):
    def getAcceleration(self, position, velocity):
        raise _abstract('float androidx.dynamicanimation.animation.Force.getAcceleration(float, float)')

    def isAtEquilibrium(self, value, velocity):
        raise _abstract('boolean androidx.dynamicanimation.animation.Force.isAtEquilibrium(float, float)')


@java_interface('androidx.dynamicanimation.animation.AnimationHandler$AnimationFrameCallback')
class _AnimationFrameCallback(JavaObject):
    def doAnimationFrame(self, frameTime):
        raise _abstract('boolean androidx.dynamicanimation.animation.AnimationHandler$AnimationFrameCallback.doAnimationFrame(long)')


class _AnimationCallbackDispatcher(object):
    def __init__(self, handler):
        self._handler = handler

    def dispatch_animation_frame(self):
        handler = self._handler
        handler._current_frame_time = _uptime()
        handler._do_animation_frame(handler._current_frame_time)
        if len(handler._animation_callbacks) > 0:
            handler._get_provider()._post_frame_callback()


class _FrameCallbackProvider(object):
    def __init__(self, dispatcher):
        self._dispatcher = dispatcher

    def _post_frame_callback(self):
        raise _abstract('void androidx.dynamicanimation.animation.AnimationHandler$AnimationFrameCallbackProvider.postFrameCallback()')


class _FrameCallbackProvider16(_FrameCallbackProvider):
    def __init__(self, dispatcher):
        _FrameCallbackProvider.__init__(self, dispatcher)
        choreographer = jvm.python_class('android.view.Choreographer')
        self._choreographer = choreographer.getInstance()
        self._callback = _choreographer_callback(dispatcher)

    def _post_frame_callback(self):
        self._choreographer.postFrameCallback(self._callback)


_choreographer_callback_class = []
_choreographer_lock = threading.Lock()


def _choreographer_callback(dispatcher):
    with _choreographer_lock:
        if not _choreographer_callback_class:
            base = jvm.python_class('android.view.Choreographer$FrameCallback')

            class _DispatchFrameCallback(base):
                def __init__(self, target):
                    self._target = target

                def doFrame(self, frameTimeNanos):
                    self._target.dispatch_animation_frame()
            jvm.register(_DispatchFrameCallback, 'androidx.dynamicanimation.animation.AnimationHandler$FrameCallbackProvider16$1')
            _choreographer_callback_class.append(_DispatchFrameCallback)
    return _choreographer_callback_class[0](dispatcher)


@java_class('androidx.dynamicanimation.animation.AnimationHandler')
class AnimationHandler(JavaObject):
    AnimationFrameCallback = _AnimationFrameCallback
    _local = threading.local()

    def __init__(self):
        self._delayed_callback_start_time = {}
        self._animation_callbacks = []
        self._callback_dispatcher = _AnimationCallbackDispatcher(self)
        self._provider = None
        self._current_frame_time = 0
        self._list_dirty = False

    @staticmethod
    def getInstance():
        handler = getattr(AnimationHandler._local, 'handler', None)
        if handler is None:
            handler = AnimationHandler()
            AnimationHandler._local.handler = handler
        return handler

    @staticmethod
    def getFrameTime():
        handler = getattr(AnimationHandler._local, 'handler', None)
        if handler is None:
            return 0
        return handler._current_frame_time

    def setProvider(self, provider):
        self._provider = provider

    def _get_provider(self):
        if self._provider is None:
            self._provider = _FrameCallbackProvider16(self._callback_dispatcher)
        return self._provider

    def addAnimationFrameCallback(self, callback, delay):
        if len(self._animation_callbacks) == 0:
            self._get_provider()._post_frame_callback()
        if not any(item is callback for item in self._animation_callbacks):
            self._animation_callbacks.append(callback)
        delay = _l(delay)
        if delay > 0:
            self._delayed_callback_start_time[id(callback)] = (callback, _uptime() + delay)

    def removeCallback(self, callback):
        self._delayed_callback_start_time.pop(id(callback), None)
        for index, item in enumerate(self._animation_callbacks):
            if item is callback:
                self._animation_callbacks[index] = None
                self._list_dirty = True
                break

    def _do_animation_frame(self, frame_time):
        current_time = _uptime()
        index = 0
        while index < len(self._animation_callbacks):
            callback = self._animation_callbacks[index]
            index += 1
            if callback is None:
                continue
            if self._is_callback_due(callback, current_time):
                callback.doAnimationFrame(frame_time)
        self._clean_up_list()

    def _is_callback_due(self, callback, current_time):
        entry = self._delayed_callback_start_time.get(id(callback))
        if entry is None:
            return True
        if entry[1] < current_time:
            del self._delayed_callback_start_time[id(callback)]
            return True
        return False

    def _clean_up_list(self):
        if self._list_dirty:
            self._animation_callbacks = [callback for callback in self._animation_callbacks if callback is not None]
            self._list_dirty = False


class _MassState(object):
    __slots__ = ('value', 'velocity')

    def __init__(self):
        self.value = 0.0
        self.velocity = 0.0


class _ViewPropertyBase(FloatPropertyCompat):
    pass


jvm.register(_ViewPropertyBase, 'androidx.dynamicanimation.animation.DynamicAnimation$ViewProperty')


class _ViewProperty(_ViewPropertyBase):
    def __init__(self, name, getter, setter):
        FloatPropertyCompat.__init__(self, name)
        self._getter = getter
        self._setter = setter

    def setValue(self, view, value):
        self._setter(view, _F(value))

    def getValue(self, view):
        return _F(self._getter(view))


@java_interface('androidx.dynamicanimation.animation.DynamicAnimation$OnAnimationEndListener')
class OnAnimationEndListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onAnimationEnd(self, animation, canceled, value, velocity):
        raise _abstract('void androidx.dynamicanimation.animation.DynamicAnimation$OnAnimationEndListener.onAnimationEnd(androidx.dynamicanimation.animation.DynamicAnimation, boolean, float, float)')


@java_interface('androidx.dynamicanimation.animation.DynamicAnimation$OnAnimationUpdateListener')
class OnAnimationUpdateListener(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def onAnimationUpdate(self, animation, value, velocity):
        raise _abstract('void androidx.dynamicanimation.animation.DynamicAnimation$OnAnimationUpdateListener.onAnimationUpdate(androidx.dynamicanimation.animation.DynamicAnimation, float, float)')


class _HolderProperty(FloatPropertyCompat):
    def __init__(self, holder):
        FloatPropertyCompat.__init__(self, 'FloatValueHolder')
        self._holder = holder

    def getValue(self, object):
        return self._holder.getValue()

    def setValue(self, object, value):
        self._holder.setValue(value)


jvm.register(_HolderProperty, 'androidx.dynamicanimation.animation.DynamicAnimation$15')

_MIN_VISIBLE_CHANGE_PIXELS = 1.0
_MIN_VISIBLE_CHANGE_ROTATION_DEGREES = _f(1.0 / 10.0)
_MIN_VISIBLE_CHANGE_ALPHA = _f(1.0 / 256.0)
_MIN_VISIBLE_CHANGE_SCALE = _f(1.0 / 500.0)
_THRESHOLD_MULTIPLIER = _f(0.75)


@java_class('androidx.dynamicanimation.animation.DynamicAnimation')
class DynamicAnimation(_AnimationFrameCallback):
    ViewProperty = _ViewPropertyBase
    OnAnimationEndListener = OnAnimationEndListener
    OnAnimationUpdateListener = OnAnimationUpdateListener
    MIN_VISIBLE_CHANGE_PIXELS = Float32(_MIN_VISIBLE_CHANGE_PIXELS)
    MIN_VISIBLE_CHANGE_ROTATION_DEGREES = Float32(_MIN_VISIBLE_CHANGE_ROTATION_DEGREES)
    MIN_VISIBLE_CHANGE_ALPHA = Float32(_MIN_VISIBLE_CHANGE_ALPHA)
    MIN_VISIBLE_CHANGE_SCALE = Float32(_MIN_VISIBLE_CHANGE_SCALE)

    def __init__(self, *arguments):
        self._velocity = 0.0
        self._value = _FLOAT_MAX
        self._start_value_is_set = False
        self._running = False
        self._max_value = _FLOAT_MAX
        self._min_value = -self._max_value
        self._last_frame_time = 0
        self._end_listeners = []
        self._update_listeners = []
        if len(arguments) == 1:
            self._target = None
            self._property = _HolderProperty(arguments[0])
            self._min_visible_change = _MIN_VISIBLE_CHANGE_PIXELS
            return
        self._target, self._property = arguments
        if self._property in (DynamicAnimation.ROTATION, DynamicAnimation.ROTATION_X, DynamicAnimation.ROTATION_Y):
            self._min_visible_change = _MIN_VISIBLE_CHANGE_ROTATION_DEGREES
        elif self._property is DynamicAnimation.ALPHA:
            self._min_visible_change = _MIN_VISIBLE_CHANGE_ALPHA
        elif self._property in (DynamicAnimation.SCALE_X, DynamicAnimation.SCALE_Y):
            self._min_visible_change = _MIN_VISIBLE_CHANGE_ALPHA
        else:
            self._min_visible_change = _MIN_VISIBLE_CHANGE_PIXELS

    def setStartValue(self, startValue):
        self._value = _f(startValue)
        self._start_value_is_set = True
        return self

    def setStartVelocity(self, startVelocity):
        self._velocity = _f(startVelocity)
        return self

    def setMaxValue(self, max):
        self._max_value = _f(max)
        return self

    def setMinValue(self, min):
        self._min_value = _f(min)
        return self

    def addEndListener(self, listener):
        if not any(jcollections.jequals(item, listener) for item in self._end_listeners):
            self._end_listeners.append(listener)
        return self

    def removeEndListener(self, listener):
        DynamicAnimation._remove_entry(self._end_listeners, listener)

    def addUpdateListener(self, listener):
        if self.isRunning():
            raise _exc('java.lang.UnsupportedOperationException', 'Error: Update listeners must be added beforethe animation.')
        if not any(jcollections.jequals(item, listener) for item in self._update_listeners):
            self._update_listeners.append(listener)
        return self

    def removeUpdateListener(self, listener):
        DynamicAnimation._remove_entry(self._update_listeners, listener)

    def setMinimumVisibleChange(self, minimumVisibleChange):
        minimum = _f(minimumVisibleChange)
        if minimum <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'Minimum visible change must be positive.')
        self._min_visible_change = minimum
        self._set_value_threshold(_f(minimum * _THRESHOLD_MULTIPLIER))
        return self

    def getMinimumVisibleChange(self):
        return Float32(self._min_visible_change)

    @staticmethod
    def _remove_null_entries(values):
        values[:] = [item for item in values if item is not None]

    @staticmethod
    def _remove_entry(values, entry):
        for index, item in enumerate(values):
            if item is not None and jcollections.jequals(item, entry):
                values[index] = None
                return

    def start(self):
        _require_main_thread('Animations may only be started on the main thread')
        if not self._running:
            self._start_animation_internal()

    def cancel(self):
        _require_main_thread('Animations may only be canceled on the main thread')
        if self._running:
            self._end_animation_internal(True)

    def isRunning(self):
        return self._running

    def _start_animation_internal(self):
        if not self._running:
            self._running = True
            if not self._start_value_is_set:
                self._value = self._get_property_value()
            if self._value > self._max_value or self._value < self._min_value:
                raise _exc('java.lang.IllegalArgumentException', 'Starting value need to be in between min value and max value')
            AnimationHandler.getInstance().addAnimationFrameCallback(self, 0)

    def doAnimationFrame(self, frameTime):
        frame_time = _l(frameTime)
        if self._last_frame_time == 0:
            self._last_frame_time = frame_time
            self._set_property_value(self._value)
            return False
        delta = frame_time - self._last_frame_time
        self._last_frame_time = frame_time
        finished = self._update_value_and_velocity(delta)
        self._value = min(self._value, self._max_value)
        self._value = max(self._value, self._min_value)
        self._set_property_value(self._value)
        if finished:
            self._end_animation_internal(False)
        return finished

    def _update_value_and_velocity(self, delta):
        raise _abstract('boolean androidx.dynamicanimation.animation.DynamicAnimation.updateValueAndVelocity(long)')

    def _end_animation_internal(self, canceled):
        self._running = False
        AnimationHandler.getInstance().removeCallback(self)
        self._last_frame_time = 0
        self._start_value_is_set = False
        index = 0
        while index < len(self._end_listeners):
            listener = self._end_listeners[index]
            if listener is not None:
                _invoke(listener, 'onAnimationEnd', self, bool(canceled), Float32(self._value), Float32(self._velocity))
            index += 1
        DynamicAnimation._remove_null_entries(self._end_listeners)

    def _set_property_value(self, value):
        self._property.setValue(self._target, Float32(value))
        index = 0
        while index < len(self._update_listeners):
            listener = self._update_listeners[index]
            if listener is not None:
                _invoke(listener, 'onAnimationUpdate', self, Float32(self._value), Float32(self._velocity))
            index += 1
        DynamicAnimation._remove_null_entries(self._update_listeners)

    def _value_threshold(self):
        return _f(self._min_visible_change * _THRESHOLD_MULTIPLIER)

    def _get_property_value(self):
        return _f(self._property.getValue(self._target))

    def _get_acceleration(self, value, velocity):
        raise _abstract('float androidx.dynamicanimation.animation.DynamicAnimation.getAcceleration(float, float)')

    def _is_at_equilibrium(self, value, velocity):
        raise _abstract('boolean androidx.dynamicanimation.animation.DynamicAnimation.isAtEquilibrium(float, float)')

    def _set_value_threshold(self, threshold):
        raise _abstract('void androidx.dynamicanimation.animation.DynamicAnimation.setValueThreshold(float)')


def _view_property(index, name, getter, setter):
    cls = jvm.JavaType('ViewProperty%d' % index, (_ViewProperty,), {'__module__': __name__})
    jvm.register(cls, 'androidx.dynamicanimation.animation.DynamicAnimation$%d' % index)
    return cls(name, getter, setter)


DynamicAnimation.TRANSLATION_X = _view_property(1, 'translationX', lambda view: view.getTranslationX(), lambda view, value: view.setTranslationX(value))
DynamicAnimation.TRANSLATION_Y = _view_property(2, 'translationY', lambda view: view.getTranslationY(), lambda view, value: view.setTranslationY(value))
DynamicAnimation.TRANSLATION_Z = _view_property(3, 'translationZ', lambda view: view.getTranslationZ(), lambda view, value: view.setTranslationZ(value))
DynamicAnimation.SCALE_X = _view_property(4, 'scaleX', lambda view: view.getScaleX(), lambda view, value: view.setScaleX(value))
DynamicAnimation.SCALE_Y = _view_property(5, 'scaleY', lambda view: view.getScaleY(), lambda view, value: view.setScaleY(value))
DynamicAnimation.ROTATION = _view_property(6, 'rotation', lambda view: view.getRotation(), lambda view, value: view.setRotation(value))
DynamicAnimation.ROTATION_X = _view_property(7, 'rotationX', lambda view: view.getRotationX(), lambda view, value: view.setRotationX(value))
DynamicAnimation.ROTATION_Y = _view_property(8, 'rotationY', lambda view: view.getRotationY(), lambda view, value: view.setRotationY(value))
DynamicAnimation.X = _view_property(9, 'x', lambda view: view.getX(), lambda view, value: view.setX(value))
DynamicAnimation.Y = _view_property(10, 'y', lambda view: view.getY(), lambda view, value: view.setY(value))
DynamicAnimation.Z = _view_property(11, 'z', lambda view: view.getZ(), lambda view, value: view.setZ(value))
DynamicAnimation.ALPHA = _view_property(12, 'alpha', lambda view: view.getAlpha(), lambda view, value: view.setAlpha(value))
DynamicAnimation.SCROLL_X = _view_property(13, 'scrollX', lambda view: view.getScrollX(), lambda view, value: view.setScrollX(_to_int(value)))
DynamicAnimation.SCROLL_Y = _view_property(14, 'scrollY', lambda view: view.getScrollY(), lambda view, value: view.setScrollY(_to_int(value)))

_VELOCITY_THRESHOLD_MULTIPLIER = 1000.0 / 16.0


@java_class('androidx.dynamicanimation.animation.SpringForce')
class SpringForce(Force):
    STIFFNESS_HIGH = Float32(10000.0)
    STIFFNESS_MEDIUM = Float32(1500.0)
    STIFFNESS_LOW = Float32(200.0)
    STIFFNESS_VERY_LOW = Float32(50.0)
    DAMPING_RATIO_HIGH_BOUNCY = Float32(_f(0.2))
    DAMPING_RATIO_MEDIUM_BOUNCY = Float32(0.5)
    DAMPING_RATIO_LOW_BOUNCY = Float32(0.75)
    DAMPING_RATIO_NO_BOUNCY = Float32(1.0)

    def __init__(self, *finalPosition):
        self._natural_frequency = math.sqrt(1500.0)
        self._damping_ratio = 0.5
        self._initialized = False
        self._value_threshold = 0.0
        self._velocity_threshold = 0.0
        self._gamma_plus = 0.0
        self._gamma_minus = 0.0
        self._damped_frequency = 0.0
        self._final_position = _DOUBLE_MAX
        self._mass_state = _MassState()
        if finalPosition:
            self._final_position = _f(finalPosition[0])

    def setStiffness(self, stiffness):
        stiffness = _f(stiffness)
        if stiffness <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'Spring stiffness constant must be positive.')
        self._natural_frequency = math.sqrt(stiffness)
        self._initialized = False
        return self

    def getStiffness(self):
        return _F(self._natural_frequency * self._natural_frequency)

    def setDampingRatio(self, dampingRatio):
        damping_ratio = _f(dampingRatio)
        if damping_ratio < 0:
            raise _exc('java.lang.IllegalArgumentException', 'Damping ratio must be non-negative')
        self._damping_ratio = damping_ratio
        self._initialized = False
        return self

    def getDampingRatio(self):
        return _F(self._damping_ratio)

    def setFinalPosition(self, finalPosition):
        self._final_position = _f(finalPosition)
        return self

    def getFinalPosition(self):
        return _F(self._final_position)

    def getAcceleration(self, lastDisplacement, lastVelocity):
        displacement = _f(_f(lastDisplacement) - _f(self.getFinalPosition()))
        k = self._natural_frequency * self._natural_frequency
        c = 2 * self._natural_frequency * self._damping_ratio
        return _F(-k * displacement - c * _f(lastVelocity))

    def isAtEquilibrium(self, value, velocity):
        return abs(_f(velocity)) < self._velocity_threshold and abs(_f(_f(value) - _f(self.getFinalPosition()))) < self._value_threshold

    def _init(self):
        if self._initialized:
            return
        if self._final_position == _DOUBLE_MAX:
            raise _exc('java.lang.IllegalStateException', 'Error: Final position of the spring must be set before the animation starts')
        ratio = self._damping_ratio
        frequency = self._natural_frequency
        if ratio > 1:
            self._gamma_plus = -ratio * frequency + frequency * math.sqrt(ratio * ratio - 1)
            self._gamma_minus = -ratio * frequency - frequency * math.sqrt(ratio * ratio - 1)
        elif 0 <= ratio < 1:
            self._damped_frequency = frequency * math.sqrt(1 - ratio * ratio)
        self._initialized = True

    def _update_values(self, last_displacement, last_velocity, time_elapsed):
        self._init()
        delta = time_elapsed / 1000.0
        last_displacement -= self._final_position
        ratio = self._damping_ratio
        frequency = self._natural_frequency
        if ratio > 1:
            gamma_minus = self._gamma_minus
            gamma_plus = self._gamma_plus
            coefficient_a = last_displacement - (gamma_minus * last_displacement - last_velocity) / (gamma_minus - gamma_plus)
            coefficient_b = (gamma_minus * last_displacement - last_velocity) / (gamma_minus - gamma_plus)
            displacement = coefficient_a * math.pow(math.e, gamma_minus * delta) + coefficient_b * math.pow(math.e, gamma_plus * delta)
            velocity = coefficient_a * gamma_minus * math.pow(math.e, gamma_minus * delta) + coefficient_b * gamma_plus * math.pow(math.e, gamma_plus * delta)
        elif ratio == 1:
            coefficient_a = last_displacement
            coefficient_b = last_velocity + frequency * last_displacement
            displacement = (coefficient_a + coefficient_b * delta) * math.pow(math.e, -frequency * delta)
            velocity = (coefficient_a + coefficient_b * delta) * math.pow(math.e, -frequency * delta) * (-frequency) + coefficient_b * math.pow(math.e, -frequency * delta)
        else:
            damped = self._damped_frequency
            cos_coefficient = last_displacement
            sin_coefficient = (1 / damped) * (ratio * frequency * last_displacement + last_velocity)
            decay = math.pow(math.e, -ratio * frequency * delta)
            displacement = decay * (cos_coefficient * math.cos(damped * delta) + sin_coefficient * math.sin(damped * delta))
            velocity = displacement * (-frequency) * ratio + decay * (-damped * cos_coefficient * math.sin(damped * delta) + damped * sin_coefficient * math.cos(damped * delta))
        self._mass_state.value = _f(displacement + self._final_position)
        self._mass_state.velocity = _f(velocity)
        return self._mass_state

    def _set_value_threshold(self, threshold):
        self._value_threshold = abs(threshold)
        self._velocity_threshold = self._value_threshold * _VELOCITY_THRESHOLD_MULTIPLIER


@java_class('androidx.dynamicanimation.animation.SpringAnimation')
class SpringAnimation(DynamicAnimation):
    def __init__(self, *arguments):
        self._spring = None
        self._pending_position = _FLOAT_MAX
        self._end_requested = False
        if len(arguments) == 3:
            DynamicAnimation.__init__(self, arguments[0], arguments[1])
            self._spring = SpringForce(arguments[2])
        else:
            DynamicAnimation.__init__(self, *arguments)

    def getSpring(self):
        return self._spring

    def setSpring(self, force):
        self._spring = force
        return self

    def start(self):
        self._sanity_check()
        self._spring._set_value_threshold(self._value_threshold())
        DynamicAnimation.start(self)

    def animateToFinalPosition(self, finalPosition):
        final_position = _f(finalPosition)
        if self.isRunning():
            self._pending_position = final_position
        else:
            if self._spring is None:
                self._spring = SpringForce(final_position)
            self._spring.setFinalPosition(final_position)
            self.start()

    def skipToEnd(self):
        if not self.canSkipToEnd():
            raise _exc('java.lang.UnsupportedOperationException', 'Spring animations can only come to an end when there is damping')
        _require_main_thread('Animations may only be started on the main thread')
        if self._running:
            self._end_requested = True

    def canSkipToEnd(self):
        return self._spring._damping_ratio > 0

    def _sanity_check(self):
        if self._spring is None:
            raise _exc('java.lang.UnsupportedOperationException', 'Incomplete SpringAnimation: Either final position or a spring force needs to be set.')
        final_position = _f(self._spring.getFinalPosition())
        if final_position > self._max_value:
            raise _exc('java.lang.UnsupportedOperationException', 'Final position of the spring cannot be greater than the max value.')
        if final_position < self._min_value:
            raise _exc('java.lang.UnsupportedOperationException', 'Final position of the spring cannot be less than the min value.')

    def _update_value_and_velocity(self, delta):
        spring = self._spring
        if self._end_requested:
            if self._pending_position != _FLOAT_MAX:
                spring.setFinalPosition(self._pending_position)
                self._pending_position = _FLOAT_MAX
            self._value = _f(spring.getFinalPosition())
            self._velocity = 0.0
            self._end_requested = False
            return True
        if self._pending_position != _FLOAT_MAX:
            state = spring._update_values(self._value, self._velocity, _ldiv(delta, 2))
            spring.setFinalPosition(self._pending_position)
            self._pending_position = _FLOAT_MAX
            state = spring._update_values(state.value, state.velocity, _ldiv(delta, 2))
        else:
            state = spring._update_values(self._value, self._velocity, delta)
        self._value = state.value
        self._velocity = state.velocity
        self._value = max(self._value, self._min_value)
        self._value = min(self._value, self._max_value)
        if self._is_at_equilibrium(self._value, self._velocity):
            self._value = _f(spring.getFinalPosition())
            self._velocity = 0.0
            return True
        return False

    def _get_acceleration(self, value, velocity):
        return self._spring.getAcceleration(value, velocity)

    def _is_at_equilibrium(self, value, velocity):
        return self._spring.isAtEquilibrium(value, velocity)

    def _set_value_threshold(self, threshold):
        pass


_DEFAULT_FRICTION = _f(-4.2)
_DRAG_VELOCITY_THRESHOLD_MULTIPLIER = _f(1000.0 / 16.0)


class _DragForce(Force):
    def __init__(self):
        self._friction = _DEFAULT_FRICTION
        self._velocity_threshold = 0.0
        self._mass_state = _MassState()

    def _set_friction_scalar(self, scalar):
        self._friction = _f(_f(scalar) * _DEFAULT_FRICTION)

    def _get_friction_scalar(self):
        return _f(self._friction / _DEFAULT_FRICTION)

    def _update_value_and_velocity(self, value, velocity, delta):
        friction = self._friction
        self._mass_state.velocity = _f(velocity * math.exp(_f(_f(_f(delta) / 1000.0) * friction)))
        ratio = _f(velocity / friction)
        self._mass_state.value = _f(_f(value - ratio) + ratio * math.exp(_f(_f(friction * _f(delta)) / 1000.0)))
        if self.isAtEquilibrium(self._mass_state.value, self._mass_state.velocity):
            self._mass_state.velocity = 0.0
        return self._mass_state

    def getAcceleration(self, position, velocity):
        return _F(_f(velocity) * self._friction)

    def isAtEquilibrium(self, value, velocity):
        return abs(_f(velocity)) < self._velocity_threshold

    def _set_value_threshold(self, threshold):
        self._velocity_threshold = _f(_f(threshold) * _DRAG_VELOCITY_THRESHOLD_MULTIPLIER)


jvm.register(_DragForce, 'androidx.dynamicanimation.animation.FlingAnimation$DragForce')


@java_class('androidx.dynamicanimation.animation.FlingAnimation')
class FlingAnimation(DynamicAnimation):
    def __init__(self, *arguments):
        self._fling_force = _DragForce()
        DynamicAnimation.__init__(self, *arguments)
        self._fling_force._set_value_threshold(self._value_threshold())

    def setFriction(self, friction):
        friction = _f(friction)
        if friction <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'Friction must be positive')
        self._fling_force._set_friction_scalar(friction)
        return self

    def getFriction(self):
        return Float32(self._fling_force._get_friction_scalar())

    def setMinValue(self, minValue):
        DynamicAnimation.setMinValue(self, minValue)
        return self

    def setMaxValue(self, maxValue):
        DynamicAnimation.setMaxValue(self, maxValue)
        return self

    def setStartVelocity(self, startVelocity):
        DynamicAnimation.setStartVelocity(self, startVelocity)
        return self

    def _update_value_and_velocity(self, delta):
        state = self._fling_force._update_value_and_velocity(self._value, self._velocity, delta)
        self._value = state.value
        self._velocity = state.velocity
        if self._value < self._min_value:
            self._value = self._min_value
            return True
        if self._value > self._max_value:
            self._value = self._max_value
            return True
        return bool(self._is_at_equilibrium(self._value, self._velocity))

    def _get_acceleration(self, value, velocity):
        return self._fling_force.getAcceleration(value, velocity)

    def _is_at_equilibrium(self, value, velocity):
        value = _f(value)
        return value >= self._max_value or value <= self._min_value or self._fling_force.isAtEquilibrium(value, velocity)

    def _set_value_threshold(self, threshold):
        self._fling_force._set_value_threshold(threshold)

