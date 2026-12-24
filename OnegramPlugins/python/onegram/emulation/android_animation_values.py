import inspect
import math
import struct
import threading

from onegram import jcollections, jvm
from onegram.emulation.android_graphics_rect import PointF, Rect
from onegram.jvm import Float32, JavaObject, java_class, java_interface

_FLOAT = struct.Struct('<f')
_INT_MIN = -0x80000000
_INT_MAX = 0x7fffffff
_LONG_MIN = -0x8000000000000000
_LONG_MAX = 0x7fffffffffffffff


def _f(value):
    value = float(jvm.unwrap(value))
    try:
        return _FLOAT.unpack(_FLOAT.pack(value))[0]
    except OverflowError:
        return math.copysign(math.inf, value)


def _F(value):
    return Float32(_f(value))


def _i(value):
    value = int(jvm.unwrap(value)) & 0xffffffff
    return value - 0x100000000 if value & 0x80000000 else value


def _l(value):
    value = int(jvm.unwrap(value)) & 0xffffffffffffffff
    return value - 0x10000000000000000 if value & 0x8000000000000000 else value


def _to_int(value):
    value = float(value)
    if value != value:
        return 0
    if value >= _INT_MAX:
        return _INT_MAX
    if value <= _INT_MIN:
        return _INT_MIN
    return int(value)


def _to_long(value):
    value = float(value)
    if value != value:
        return 0
    if value >= _LONG_MAX:
        return _LONG_MAX
    if value <= _LONG_MIN:
        return _LONG_MIN
    return int(value)


def _round(value):
    value = _f(value)
    if value != value:
        return 0
    return _to_int(math.floor(value + 0.5))


def _fdiv(numerator, denominator):
    if denominator == 0:
        if numerator == 0 or numerator != numerator:
            return math.nan
        return math.copysign(math.inf, numerator) * math.copysign(1.0, denominator)
    return _f(numerator / denominator)


def _ldiv(numerator, denominator):
    quotient = abs(numerator) // abs(denominator)
    return quotient if (numerator < 0) == (denominator < 0) else -quotient


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _log(priority, tag, message):
    log = jvm.python_class('android.util.Log')
    if priority == 'w':
        log.w(tag, message)
    elif priority == 'e':
        log.e(tag, message)
    else:
        log.d(tag, message)


def _varargs(arguments):
    if len(arguments) == 1 and isinstance(arguments[0], (list, tuple)):
        return list(arguments[0])
    return list(arguments)


def _object_varargs(arguments):
    if len(arguments) == 1 and isinstance(arguments[0], (list, tuple)):
        single = arguments[0]
        element = getattr(type(single), 'element', None)
        if not isinstance(single, jvm.JavaArray) or element.getComponentType() is not None or not element.isPrimitive():
            return list(single)
    return list(arguments)


def _is_instance(value, name):
    java = jvm.find_class(name)
    return java is not None and java.isInstance(value)


def _primitive(name):
    return jvm.PRIMITIVES[name][0].java_class


def _class(name):
    return jvm.require_class(name)


def _class_of(value):
    if isinstance(value, JavaObject):
        return value.getClass()
    if isinstance(value, bool):
        return _class('java.lang.Boolean')
    if isinstance(value, Float32):
        return _class('java.lang.Float')
    if isinstance(value, float):
        return _class('java.lang.Double')
    if isinstance(value, int):
        return _class('java.lang.Long') if isinstance(value, jvm.python_class('java.lang.Long')) else _class('java.lang.Integer')
    if isinstance(value, str):
        return _class('java.lang.String')
    return jvm.find_class(type(value)) or _class('java.lang.Object')


def _is_java_int(value):
    value = jvm.unwrap(value)
    return isinstance(value, int) and not isinstance(value, bool)


def _is_java_float(value):
    value = jvm.unwrap(value)
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def _abstract(signature):
    return _exc('java.lang.AbstractMethodError', 'abstract method "%s"' % signature)


_ARITY_CACHE = {}
_ARITY_LOCK = threading.Lock()


def _function_arity(function):
    code = getattr(function, '__code__', None)
    key = code if code is not None else function
    with _ARITY_LOCK:
        if key in _ARITY_CACHE:
            return _ARITY_CACHE[key]
    try:
        parameters = list(inspect.signature(function).parameters.values())
    except (TypeError, ValueError):
        count = None
    else:
        if any(parameter.kind == parameter.VAR_POSITIONAL for parameter in parameters):
            count = None
        else:
            count = sum(1 for parameter in parameters if parameter.kind in (parameter.POSITIONAL_ONLY, parameter.POSITIONAL_OR_KEYWORD))
    with _ARITY_LOCK:
        _ARITY_CACHE[key] = count
    return count


def _method_arity(owner, name):
    for klass in type(owner).__mro__:
        attribute = klass.__dict__.get(name)
        if attribute is None:
            continue
        if isinstance(attribute, (staticmethod, classmethod)):
            return _function_arity(attribute.__func__)
        if isinstance(attribute, jvm._Dispatcher):
            counts = []
            for member in attribute.members:
                if member.parameter_types is not None:
                    counts.append(len(member.parameter_types))
                    continue
                count = _function_arity(member.function)
                if count is None:
                    return None
                counts.append(count - 1)
            return max(counts) if counts else None
        if inspect.isfunction(attribute):
            count = _function_arity(attribute)
            return None if count is None else count - 1
        return None
    return None


def _invoke(listener, name, *arguments):
    if isinstance(listener, JavaObject) or not callable(listener):
        count = _method_arity(listener, name)
        method = getattr(listener, name)
    else:
        method = listener
        count = _function_arity(listener)
    if count is not None and count < len(arguments):
        arguments = arguments[:count]
    return method(*arguments)


def _interpolate(interpolator, fraction):
    return _f(_invoke(interpolator, 'getInterpolation', _F(fraction)))


@java_interface('android.animation.TimeInterpolator')
class TimeInterpolator(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def getInterpolation(self, input):
        raise _abstract('float android.animation.TimeInterpolator.getInterpolation(float)')


@java_interface('android.animation.TypeEvaluator')
class TypeEvaluator(JavaObject):
    __java_isinstance__ = staticmethod(callable)

    def evaluate(self, fraction, startValue, endValue):
        raise _abstract('java.lang.Object android.animation.TypeEvaluator.evaluate(float, java.lang.Object, java.lang.Object)')


def _evaluate(evaluator, fraction, start, end):
    if evaluator is None:
        raise _exc('java.lang.NullPointerException', "Attempt to invoke interface method 'java.lang.Object android.animation.TypeEvaluator.evaluate(float, java.lang.Object, java.lang.Object)' on a null object reference")
    return _invoke(evaluator, 'evaluate', _F(fraction), start, end)


@java_class('android.animation.IntEvaluator')
class IntEvaluator(TypeEvaluator):
    def evaluate(self, fraction, startValue, endValue):
        start = _i(startValue)
        return _to_int(_f(start + _f(_f(fraction) * _f(_i(_i(endValue) - start)))))


@java_class('android.animation.FloatEvaluator')
class FloatEvaluator(TypeEvaluator):
    def evaluate(self, fraction, startValue, endValue):
        start = _f(startValue)
        return _F(start + _f(_f(fraction) * _f(_f(endValue) - start)))


@java_class('android.animation.ArgbEvaluator')
class ArgbEvaluator(TypeEvaluator):
    _instance = None

    @staticmethod
    def getInstance():
        return ArgbEvaluator._instance

    def evaluate(self, fraction, startValue, endValue):
        fraction = _f(fraction)
        start = _i(startValue)
        end = _i(endValue)
        start_a = _f(((start >> 24) & 0xff) / 255.0)
        start_r = _f(_f(((start >> 16) & 0xff) / 255.0) ** 2.2)
        start_g = _f(_f(((start >> 8) & 0xff) / 255.0) ** 2.2)
        start_b = _f(_f((start & 0xff) / 255.0) ** 2.2)
        end_a = _f(((end >> 24) & 0xff) / 255.0)
        end_r = _f(_f(((end >> 16) & 0xff) / 255.0) ** 2.2)
        end_g = _f(_f(((end >> 8) & 0xff) / 255.0) ** 2.2)
        end_b = _f(_f((end & 0xff) / 255.0) ** 2.2)
        a = _f(start_a + _f(fraction * _f(end_a - start_a)))
        r = _f(start_r + _f(fraction * _f(end_r - start_r)))
        g = _f(start_g + _f(fraction * _f(end_g - start_g)))
        b = _f(start_b + _f(fraction * _f(end_b - start_b)))
        a = _f(a * 255.0)
        r = _f(_f(_pow(r, 1.0 / 2.2)) * 255.0)
        g = _f(_f(_pow(g, 1.0 / 2.2)) * 255.0)
        b = _f(_f(_pow(b, 1.0 / 2.2)) * 255.0)
        return _i((_round(a) << 24) | (_round(r) << 16) | (_round(g) << 8) | _round(b))


def _pow(base, exponent):
    try:
        return math.pow(base, exponent)
    except OverflowError:
        return math.inf
    except ValueError:
        return math.inf if base == 0 else math.nan


ArgbEvaluator._instance = ArgbEvaluator()


def _int_array(values):
    return jvm.array_type('int')(values)


def _float_array(values):
    return jvm.array_type('float')(values)


@java_class('android.animation.IntArrayEvaluator')
class IntArrayEvaluator(TypeEvaluator):
    def __init__(self, reuseArray=None):
        self._array = reuseArray

    def evaluate(self, fraction, startValue, endValue):
        array = self._array
        if array is None:
            array = _int_array(len(startValue))
        fraction = _f(fraction)
        for index in range(len(array)):
            start = _i(startValue[index])
            end = _i(endValue[index])
            array[index] = _to_int(_f(start + _f(fraction * _f(_i(end - start)))))
        return array


@java_class('android.animation.FloatArrayEvaluator')
class FloatArrayEvaluator(TypeEvaluator):
    def __init__(self, reuseArray=None):
        self._array = reuseArray

    def evaluate(self, fraction, startValue, endValue):
        array = self._array
        if array is None:
            array = _float_array(len(startValue))
        fraction = _f(fraction)
        for index in range(len(array)):
            start = _f(startValue[index])
            end = _f(endValue[index])
            array[index] = _f(start + _f(fraction * _f(end - start)))
        return array


@java_class('android.animation.PointFEvaluator')
class PointFEvaluator(TypeEvaluator):
    def __init__(self, reuse=None):
        self._point = reuse

    def evaluate(self, fraction, startValue, endValue):
        fraction = _f(fraction)
        x = _f(_f(startValue.x) + _f(fraction * _f(_f(endValue.x) - _f(startValue.x))))
        y = _f(_f(startValue.y) + _f(fraction * _f(_f(endValue.y) - _f(startValue.y))))
        if self._point is not None:
            self._point.set(x, y)
            return self._point
        return PointF(x, y)


@java_class('android.animation.RectEvaluator')
class RectEvaluator(TypeEvaluator):
    def __init__(self, reuseRect=None):
        self._rect = reuseRect

    def evaluate(self, fraction, startValue, endValue):
        fraction = _f(fraction)

        def lerp(start, end):
            start = _i(start)
            return _i(start + _to_int(_f(_f(_i(_i(end) - start)) * fraction)))
        left = lerp(startValue.left, endValue.left)
        top = lerp(startValue.top, endValue.top)
        right = lerp(startValue.right, endValue.right)
        bottom = lerp(startValue.bottom, endValue.bottom)
        if self._rect is None:
            return Rect(left, top, right, bottom)
        self._rect.set(left, top, right, bottom)
        return self._rect


@java_class('android.animation.TypeConverter')
class TypeConverter(JavaObject):
    def __init__(self, fromClass, toClass):
        self._from_class = jvm.find_class(fromClass)
        self._to_class = jvm.find_class(toClass)

    def _target_type(self):
        return self._to_class

    def _source_type(self):
        return self._from_class

    def convert(self, value):
        raise _abstract('java.lang.Object android.animation.TypeConverter.convert(java.lang.Object)')


@java_class('android.animation.BidirectionalTypeConverter')
class BidirectionalTypeConverter(TypeConverter):
    def __init__(self, fromClass, toClass):
        TypeConverter.__init__(self, fromClass, toClass)
        self._inverted = None

    def convertBack(self, value):
        raise _abstract('java.lang.Object android.animation.BidirectionalTypeConverter.convertBack(java.lang.Object)')

    def invert(self):
        if self._inverted is None:
            self._inverted = _InvertedConverter(self)
        return self._inverted


class _InvertedConverter(BidirectionalTypeConverter):
    def __init__(self, converter):
        BidirectionalTypeConverter.__init__(self, converter._target_type(), converter._source_type())
        self._converter = converter

    def convertBack(self, value):
        return self._converter.convert(value)

    def convert(self, value):
        return self._converter.convertBack(value)


jvm.register(_InvertedConverter, 'android.animation.BidirectionalTypeConverter$InvertedConverter')


@java_class('android.animation.Keyframe')
class Keyframe(JavaObject):
    def __init__(self):
        self._has_value = False
        self._value_was_set_on_start = False
        self._fraction = 0.0
        self._value_type = None
        self._interpolator = None

    @staticmethod
    def ofInt(fraction, *value):
        return _IntKeyframe(fraction, *value)

    @staticmethod
    def ofFloat(fraction, *value):
        return _FloatKeyframe(fraction, *value)

    @staticmethod
    def ofObject(fraction, *value):
        return _ObjectKeyframe(fraction, value[0] if value else None)

    def hasValue(self):
        return self._has_value

    def _value_set_on_start(self):
        return self._value_was_set_on_start

    def _set_value_set_on_start(self, value):
        self._value_was_set_on_start = bool(value)

    def getValue(self):
        raise _abstract('java.lang.Object android.animation.Keyframe.getValue()')

    def setValue(self, value):
        raise _abstract('void android.animation.Keyframe.setValue(java.lang.Object)')

    def getFraction(self):
        return Float32(self._fraction)

    def setFraction(self, fraction):
        self._fraction = _f(fraction)

    def getInterpolator(self):
        return self._interpolator

    def setInterpolator(self, interpolator):
        self._interpolator = interpolator

    def getType(self):
        return self._value_type

    def clone(self):
        raise _abstract('android.animation.Keyframe android.animation.Keyframe.clone()')


class _ObjectKeyframe(Keyframe):
    def __init__(self, fraction, value):
        Keyframe.__init__(self)
        self._fraction = _f(fraction)
        self._value = value
        self._has_value = value is not None
        self._value_type = _class_of(value) if self._has_value else _class('java.lang.Object')

    def getValue(self):
        return self._value

    def setValue(self, value):
        self._value = value
        self._has_value = value is not None

    def clone(self):
        clone = _ObjectKeyframe(self._fraction, self._value if self.hasValue() else None)
        clone._value_was_set_on_start = self._value_was_set_on_start
        clone.setInterpolator(self.getInterpolator())
        return clone


class _IntKeyframe(Keyframe):
    def __init__(self, fraction, *value):
        Keyframe.__init__(self)
        self._fraction = _f(fraction)
        self._value_type = _primitive('int')
        self._value = 0
        if value:
            self._value = _i(value[0])
            self._has_value = True

    def getIntValue(self):
        return self._value

    def getValue(self):
        return self._value

    def setValue(self, value):
        if _is_java_int(value):
            self._value = _i(value)
            self._has_value = True

    def clone(self):
        clone = _IntKeyframe(self._fraction, self._value) if self._has_value else _IntKeyframe(self._fraction)
        clone.setInterpolator(self.getInterpolator())
        clone._value_was_set_on_start = self._value_was_set_on_start
        return clone


class _FloatKeyframe(Keyframe):
    def __init__(self, fraction, *value):
        Keyframe.__init__(self)
        self._fraction = _f(fraction)
        self._value_type = _primitive('float')
        self._value = 0.0
        if value:
            self._value = _f(value[0])
            self._has_value = True

    def getFloatValue(self):
        return Float32(self._value)

    def getValue(self):
        return Float32(self._value)

    def setValue(self, value):
        if _is_java_float(value):
            self._value = _f(value)
            self._has_value = True

    def clone(self):
        clone = _FloatKeyframe(self._fraction, self._value) if self._has_value else _FloatKeyframe(self._fraction)
        clone.setInterpolator(self.getInterpolator())
        clone._value_was_set_on_start = self._value_was_set_on_start
        return clone


jvm.register(_ObjectKeyframe, 'android.animation.Keyframe$ObjectKeyframe')
jvm.register(_IntKeyframe, 'android.animation.Keyframe$IntKeyframe')
jvm.register(_FloatKeyframe, 'android.animation.Keyframe$FloatKeyframe')


@java_interface('android.animation.Keyframes')
class Keyframes(JavaObject):
    def setEvaluator(self, evaluator):
        raise _abstract('void android.animation.Keyframes.setEvaluator(android.animation.TypeEvaluator)')

    def getType(self):
        raise _abstract('java.lang.Class android.animation.Keyframes.getType()')

    def getValue(self, fraction):
        raise _abstract('java.lang.Object android.animation.Keyframes.getValue(float)')

    def getKeyframes(self):
        raise _abstract('java.util.List android.animation.Keyframes.getKeyframes()')

    def clone(self):
        raise _abstract('android.animation.Keyframes android.animation.Keyframes.clone()')

    @java_interface('android.animation.Keyframes$IntKeyframes')
    class IntKeyframes(JavaObject):
        def getIntValue(self, fraction):
            raise _abstract('int android.animation.Keyframes$IntKeyframes.getIntValue(float)')

    @java_interface('android.animation.Keyframes$FloatKeyframes')
    class FloatKeyframes(JavaObject):
        def getFloatValue(self, fraction):
            raise _abstract('float android.animation.Keyframes$FloatKeyframes.getFloatValue(float)')


@java_class('android.animation.KeyframeSet')
class KeyframeSet(Keyframes):
    def __init__(self, *keyframes):
        keyframes = _varargs(keyframes)
        self._num_keyframes = len(keyframes)
        self._keyframes = jcollections.ArrayList(keyframes)
        self._first_keyframe = keyframes[0]
        self._last_keyframe = keyframes[self._num_keyframes - 1]
        if self._last_keyframe is None:
            raise _exc('java.lang.NullPointerException', "Attempt to invoke virtual method 'android.animation.TimeInterpolator android.animation.Keyframe.getInterpolator()' on a null object reference")
        self._interpolator = self._last_keyframe.getInterpolator()
        self._evaluator = None

    def getKeyframes(self):
        return self._keyframes

    @staticmethod
    def ofInt(*values):
        values = [_i(value) for value in _varargs(values)]
        count = len(values)
        if count == 1:
            keyframes = [Keyframe.ofInt(0.0), Keyframe.ofInt(1.0, values[0])]
        else:
            keyframes = [Keyframe.ofInt(0.0, values[0])]
            for index in range(1, count):
                keyframes.append(Keyframe.ofInt(_f(_f(index) / _f(count - 1)), values[index]))
        return IntKeyframeSet(keyframes)

    @staticmethod
    def ofFloat(*values):
        values = [_f(value) for value in _varargs(values)]
        count = len(values)
        bad_value = False
        if count == 1:
            keyframes = [Keyframe.ofFloat(0.0), Keyframe.ofFloat(1.0, values[0])]
            bad_value = values[0] != values[0]
        else:
            keyframes = [Keyframe.ofFloat(0.0, values[0])]
            for index in range(1, count):
                keyframes.append(Keyframe.ofFloat(_f(_f(index) / _f(count - 1)), values[index]))
                if values[index] != values[index]:
                    bad_value = True
        if bad_value:
            _log('w', 'Animator', 'Bad value (NaN) in float animator')
        return FloatKeyframeSet(keyframes)

    @staticmethod
    def ofKeyframe(*keyframes):
        keyframes = _varargs(keyframes)
        has_float = has_int = has_other = False
        for keyframe in keyframes:
            if isinstance(keyframe, _FloatKeyframe):
                has_float = True
            elif isinstance(keyframe, _IntKeyframe):
                has_int = True
            else:
                has_other = True
        if has_float and not has_int and not has_other:
            return FloatKeyframeSet(keyframes)
        if has_int and not has_float and not has_other:
            return IntKeyframeSet(keyframes)
        return KeyframeSet(keyframes)

    @staticmethod
    def ofObject(*values):
        values = _object_varargs(values)
        count = len(values)
        if count == 1:
            keyframes = [Keyframe.ofObject(0.0), Keyframe.ofObject(1.0, values[0])]
        else:
            keyframes = [Keyframe.ofObject(0.0, values[0])]
            for index in range(1, count):
                keyframes.append(Keyframe.ofObject(_f(_f(index) / _f(count - 1)), values[index]))
        return KeyframeSet(keyframes)

    @staticmethod
    def ofPath(path, *error):
        return PathKeyframes(path, *error)

    def setEvaluator(self, evaluator):
        self._evaluator = evaluator

    def getType(self):
        return self._first_keyframe.getType()

    def _cloned_keyframes(self):
        return [self._keyframes.get(index).clone() for index in range(self._keyframes.size())]

    def clone(self):
        return KeyframeSet(self._cloned_keyframes())

    def getValue(self, fraction):
        fraction = _f(fraction)
        keyframes = self._keyframes
        if self._num_keyframes == 2:
            if self._interpolator is not None:
                fraction = _interpolate(self._interpolator, fraction)
            return _evaluate(self._evaluator, fraction, self._first_keyframe.getValue(), self._last_keyframe.getValue())
        if fraction <= 0.0:
            next_keyframe = keyframes.get(1)
            interpolator = next_keyframe.getInterpolator()
            if interpolator is not None:
                fraction = _interpolate(interpolator, fraction)
            previous_fraction = _f(self._first_keyframe.getFraction())
            interval = _fdiv(_f(fraction - previous_fraction), _f(_f(next_keyframe.getFraction()) - previous_fraction))
            return _evaluate(self._evaluator, interval, self._first_keyframe.getValue(), next_keyframe.getValue())
        if fraction >= 1.0:
            previous_keyframe = keyframes.get(self._num_keyframes - 2)
            interpolator = self._last_keyframe.getInterpolator()
            if interpolator is not None:
                fraction = _interpolate(interpolator, fraction)
            previous_fraction = _f(previous_keyframe.getFraction())
            interval = _fdiv(_f(fraction - previous_fraction), _f(_f(self._last_keyframe.getFraction()) - previous_fraction))
            return _evaluate(self._evaluator, interval, previous_keyframe.getValue(), self._last_keyframe.getValue())
        previous_keyframe = self._first_keyframe
        for index in range(1, self._num_keyframes):
            next_keyframe = keyframes.get(index)
            if fraction < _f(next_keyframe.getFraction()):
                interpolator = next_keyframe.getInterpolator()
                previous_fraction = _f(previous_keyframe.getFraction())
                interval = _fdiv(_f(fraction - previous_fraction), _f(_f(next_keyframe.getFraction()) - previous_fraction))
                if interpolator is not None:
                    interval = _interpolate(interpolator, interval)
                return _evaluate(self._evaluator, interval, previous_keyframe.getValue(), next_keyframe.getValue())
            previous_keyframe = next_keyframe
        return self._last_keyframe.getValue()

    def toString(self):
        text = ' '
        for index in range(self._num_keyframes):
            text += jcollections.jstr(self._keyframes.get(index).getValue()) + '  '
        return text


def _segment(fraction, previous_keyframe, next_keyframe):
    interpolator = next_keyframe.getInterpolator()
    previous_fraction = _f(previous_keyframe.getFraction())
    next_fraction = _f(next_keyframe.getFraction())
    return interpolator, previous_fraction, next_fraction


@java_class('android.animation.IntKeyframeSet')
class IntKeyframeSet(KeyframeSet, Keyframes.IntKeyframes):
    def getValue(self, fraction):
        return self.getIntValue(fraction)

    def clone(self):
        return IntKeyframeSet(self._cloned_keyframes())

    def _int_result(self, interval, previous_value, next_value):
        if self._evaluator is None:
            return _i(previous_value + _to_int(_f(interval * _f(_i(next_value - previous_value)))))
        return _i(int(jvm.unwrap(_evaluate(self._evaluator, interval, previous_value, next_value))))

    def getIntValue(self, fraction):
        fraction = _f(fraction)
        keyframes = self._keyframes
        if fraction <= 0.0 or fraction >= 1.0:
            if fraction <= 0.0:
                previous_keyframe, next_keyframe = keyframes.get(0), keyframes.get(1)
            else:
                previous_keyframe, next_keyframe = keyframes.get(self._num_keyframes - 2), keyframes.get(self._num_keyframes - 1)
            previous_value = previous_keyframe.getIntValue()
            next_value = next_keyframe.getIntValue()
            interpolator, previous_fraction, next_fraction = _segment(fraction, previous_keyframe, next_keyframe)
            if interpolator is not None:
                fraction = _interpolate(interpolator, fraction)
            interval = _fdiv(_f(fraction - previous_fraction), _f(next_fraction - previous_fraction))
            return self._int_result(interval, previous_value, next_value)
        previous_keyframe = keyframes.get(0)
        for index in range(1, self._num_keyframes):
            next_keyframe = keyframes.get(index)
            if fraction < _f(next_keyframe.getFraction()):
                interpolator, previous_fraction, next_fraction = _segment(fraction, previous_keyframe, next_keyframe)
                interval = _fdiv(_f(fraction - previous_fraction), _f(next_fraction - previous_fraction))
                if interpolator is not None:
                    interval = _interpolate(interpolator, interval)
                return self._int_result(interval, previous_keyframe.getIntValue(), next_keyframe.getIntValue())
            previous_keyframe = next_keyframe
        return _i(int(jvm.unwrap(keyframes.get(self._num_keyframes - 1).getValue())))

    def getType(self):
        return _class('java.lang.Integer')


@java_class('android.animation.FloatKeyframeSet')
class FloatKeyframeSet(KeyframeSet, Keyframes.FloatKeyframes):
    def getValue(self, fraction):
        return self.getFloatValue(fraction)

    def clone(self):
        return FloatKeyframeSet(self._cloned_keyframes())

    def _float_result(self, interval, previous_value, next_value):
        if self._evaluator is None:
            return _F(previous_value + _f(interval * _f(next_value - previous_value)))
        return _F(jvm.unwrap(_evaluate(self._evaluator, interval, Float32(previous_value), Float32(next_value))))

    def getFloatValue(self, fraction):
        fraction = _f(fraction)
        keyframes = self._keyframes
        if fraction <= 0.0 or fraction >= 1.0:
            if fraction <= 0.0:
                previous_keyframe, next_keyframe = keyframes.get(0), keyframes.get(1)
            else:
                previous_keyframe, next_keyframe = keyframes.get(self._num_keyframes - 2), keyframes.get(self._num_keyframes - 1)
            previous_value = _f(previous_keyframe.getFloatValue())
            next_value = _f(next_keyframe.getFloatValue())
            interpolator, previous_fraction, next_fraction = _segment(fraction, previous_keyframe, next_keyframe)
            if interpolator is not None:
                fraction = _interpolate(interpolator, fraction)
            interval = _fdiv(_f(fraction - previous_fraction), _f(next_fraction - previous_fraction))
            return self._float_result(interval, previous_value, next_value)
        previous_keyframe = keyframes.get(0)
        for index in range(1, self._num_keyframes):
            next_keyframe = keyframes.get(index)
            if fraction < _f(next_keyframe.getFraction()):
                interpolator, previous_fraction, next_fraction = _segment(fraction, previous_keyframe, next_keyframe)
                interval = _fdiv(_f(fraction - previous_fraction), _f(next_fraction - previous_fraction))
                if interpolator is not None:
                    interval = _interpolate(interpolator, interval)
                return self._float_result(interval, _f(previous_keyframe.getFloatValue()), _f(next_keyframe.getFloatValue()))
            previous_keyframe = next_keyframe
        return _F(jvm.unwrap(keyframes.get(self._num_keyframes - 1).getValue()))

    def getType(self):
        return _class('java.lang.Float')


_EMPTY_KEYFRAMES = jcollections.ArrayList()


@java_class('android.animation.PathKeyframes')
class PathKeyframes(Keyframes):
    def __init__(self, path, error=0.5):
        if path is None or path.isEmpty():
            raise _exc('java.lang.IllegalArgumentException', 'The path must not be null or empty')
        self._temp_point = PointF()
        self._data = [_f(value) for value in path.approximate(_F(error))]

    def getKeyframes(self):
        return _EMPTY_KEYFRAMES

    def getValue(self, fraction):
        fraction = _f(fraction)
        count = len(self._data) // 3
        if fraction < 0:
            return self._interpolate_range(fraction, 0, 1)
        if fraction > 1:
            return self._interpolate_range(fraction, count - 2, count - 1)
        if fraction == 0:
            return self._point_for_index(0)
        if fraction == 1:
            return self._point_for_index(count - 1)
        low = 0
        high = count - 1
        while low <= high:
            middle = (low + high) // 2
            middle_fraction = self._data[middle * 3]
            if fraction < middle_fraction:
                high = middle - 1
            elif fraction > middle_fraction:
                low = middle + 1
            else:
                return self._point_for_index(middle)
        return self._interpolate_range(fraction, high, low)

    def _interpolate_range(self, fraction, start_index, end_index):
        data = self._data
        start_base = start_index * 3
        end_base = end_index * 3
        start_fraction = data[start_base]
        end_fraction = data[end_base]
        interval = _fdiv(_f(fraction - start_fraction), _f(end_fraction - start_fraction))
        x = _f(data[start_base + 1] + _f(_f(data[end_base + 1] - data[start_base + 1]) * interval))
        y = _f(data[start_base + 2] + _f(_f(data[end_base + 2] - data[start_base + 2]) * interval))
        self._temp_point.set(x, y)
        return self._temp_point

    def _point_for_index(self, index):
        base = index * 3
        self._temp_point.set(self._data[base + 1], self._data[base + 2])
        return self._temp_point

    def setEvaluator(self, evaluator):
        pass

    def getType(self):
        return _class('android.graphics.PointF')

    def clone(self):
        clone = PathKeyframes.__new__(PathKeyframes)
        clone.__dict__.update(self.__dict__)
        return clone

    def createXFloatKeyframes(self):
        return _PathFloatKeyframes(self, 'x')

    def createYFloatKeyframes(self):
        return _PathFloatKeyframes(self, 'y')

    def createXIntKeyframes(self):
        return _PathIntKeyframes(self, 'x')

    def createYIntKeyframes(self):
        return _PathIntKeyframes(self, 'y')

    @java_class('android.animation.PathKeyframes$SimpleKeyframes')
    class SimpleKeyframes(Keyframes):
        def setEvaluator(self, evaluator):
            pass

        def getKeyframes(self):
            return _EMPTY_KEYFRAMES

        def clone(self):
            clone = type(self).__new__(type(self))
            clone.__dict__.update(self.__dict__)
            return clone

    @java_class('android.animation.PathKeyframes$IntKeyframesBase')
    class IntKeyframesBase(SimpleKeyframes, Keyframes.IntKeyframes):
        def getType(self):
            return _class('java.lang.Integer')

        def getValue(self, fraction):
            return self.getIntValue(fraction)

    @java_class('android.animation.PathKeyframes$FloatKeyframesBase')
    class FloatKeyframesBase(SimpleKeyframes, Keyframes.FloatKeyframes):
        def getType(self):
            return _class('java.lang.Float')

        def getValue(self, fraction):
            return self.getFloatValue(fraction)


class _PathFloatKeyframes(PathKeyframes.FloatKeyframesBase):
    def __init__(self, keyframes, axis):
        self._path_keyframes = keyframes
        self._axis = axis

    def getFloatValue(self, fraction):
        point = self._path_keyframes.getValue(fraction)
        return _F(point.x if self._axis == 'x' else point.y)


class _PathIntKeyframes(PathKeyframes.IntKeyframesBase):
    def __init__(self, keyframes, axis):
        self._path_keyframes = keyframes
        self._axis = axis

    def getIntValue(self, fraction):
        point = self._path_keyframes.getValue(fraction)
        return _round(point.x if self._axis == 'x' else point.y)


_FLOAT_VARIANTS = ('float', 'java.lang.Float', 'double', 'int', 'java.lang.Double', 'java.lang.Integer')
_INTEGER_VARIANTS = ('int', 'java.lang.Integer', 'float', 'double', 'java.lang.Float', 'java.lang.Double')
_DOUBLE_VARIANTS = ('double', 'java.lang.Double', 'float', 'int', 'java.lang.Float', 'java.lang.Integer')


def _method_name(prefix, property_name):
    if property_name is None or len(property_name) == 0:
        return prefix
    return prefix + property_name[0].upper() + property_name[1:]


class _Accessor(object):
    __slots__ = ('member', 'value_type')

    def __init__(self, member, value_type):
        self.member = member
        self.value_type = value_type

    def call(self, target, arguments):
        return self.member.call(target, tuple(arguments))

    def invoke(self, target, arguments):
        return self.member.invoke(target, *arguments)


def _declared_python_member(python_class, name, parameter_count):
    for klass in python_class.__mro__:
        if '__javaclass__' in klass.__dict__:
            return None
        function = klass.__dict__.get(name)
        if function is None:
            continue
        if isinstance(function, (staticmethod, classmethod)) or not callable(function):
            return None
        count = _function_arity(function) if inspect.isfunction(function) else None
        if count is not None and count - 1 != parameter_count:
            return None
        return jvm.Method(klass, name, function, None, None, False)
    return None


def _find_accessor(target_class, python_class, name, parameter_types):
    member = _declared_python_member(python_class, name, len(parameter_types))
    if member is not None:
        return _Accessor(member, None)
    try:
        member = target_class.getMethod(name, *[jvm.require_class(item) for item in parameter_types])
    except jvm.NoSuchMethodException:
        return None
    return _Accessor(member, None)


def _target_class(target):
    if isinstance(target, JavaObject):
        return target.getClass()
    return jvm.find_class(type(target)) or _class('java.lang.Object')


def _class_key(target):
    return type(target)


@java_class('android.animation.PropertyValuesHolder')
class PropertyValuesHolder(JavaObject):
    _setter_map = {}
    _getter_map = {}
    _map_lock = threading.RLock()
    _int_evaluator = None
    _float_evaluator = None

    def __init__(self, nameOrProperty):
        self._property_name = None
        self._property = None
        self._setter = None
        self._getter = None
        self._value_type = None
        self._keyframes = None
        self._evaluator = None
        self._animated_value = None
        self._converter = None
        if isinstance(nameOrProperty, str) or nameOrProperty is None:
            self._property_name = nameOrProperty
        else:
            self._property = nameOrProperty
            self._property_name = nameOrProperty.getName()

    @staticmethod
    def ofInt(nameOrProperty, *values):
        return _IntPropertyValuesHolder(nameOrProperty, _varargs(values))

    @staticmethod
    def ofMultiInt(propertyName, *arguments):
        if len(arguments) == 1 and _is_instance(arguments[0], 'android.graphics.Path'):
            keyframes = KeyframeSet.ofPath(arguments[0])
            return _MultiIntValuesHolder(propertyName, _PointFToIntArray(), None, keyframes)
        if len(arguments) == 1:
            values = list(arguments[0])
            parameters = _check_multi_values(values)
            return _MultiIntValuesHolder(propertyName, None, IntArrayEvaluator(_int_array(parameters)), values)
        converter, evaluator = arguments[0], arguments[1]
        values = _varargs(arguments[2:])
        if values and all(isinstance(value, Keyframe) for value in values):
            return _MultiIntValuesHolder(propertyName, converter, evaluator, KeyframeSet.ofKeyframe(values))
        return _MultiIntValuesHolder(propertyName, converter, evaluator, values)

    @staticmethod
    def ofFloat(nameOrProperty, *values):
        return _FloatPropertyValuesHolder(nameOrProperty, _varargs(values))

    @staticmethod
    def ofMultiFloat(propertyName, *arguments):
        if len(arguments) == 1 and _is_instance(arguments[0], 'android.graphics.Path'):
            keyframes = KeyframeSet.ofPath(arguments[0])
            return _MultiFloatValuesHolder(propertyName, _PointFToFloatArray(), None, keyframes)
        if len(arguments) == 1:
            values = list(arguments[0])
            parameters = _check_multi_values(values)
            return _MultiFloatValuesHolder(propertyName, None, FloatArrayEvaluator(_float_array(parameters)), values)
        converter, evaluator = arguments[0], arguments[1]
        values = _varargs(arguments[2:])
        if values and all(isinstance(value, Keyframe) for value in values):
            return _MultiFloatValuesHolder(propertyName, converter, evaluator, KeyframeSet.ofKeyframe(values))
        return _MultiFloatValuesHolder(propertyName, converter, evaluator, values)

    @staticmethod
    def ofObject(nameOrProperty, *arguments):
        if len(arguments) == 2 and _is_instance(arguments[1], 'android.graphics.Path') and (arguments[0] is None or isinstance(arguments[0], TypeConverter)):
            holder = PropertyValuesHolder(nameOrProperty)
            holder._keyframes = KeyframeSet.ofPath(arguments[1])
            holder._value_type = _class('android.graphics.PointF')
            holder.setConverter(arguments[0])
            return holder
        if not isinstance(nameOrProperty, str) and nameOrProperty is not None and arguments and isinstance(arguments[0], TypeConverter):
            holder = PropertyValuesHolder(nameOrProperty)
            holder.setConverter(arguments[0])
            holder._assign_object_values(_object_varargs(arguments[2:]))
            holder.setEvaluator(arguments[1])
            return holder
        holder = PropertyValuesHolder(nameOrProperty)
        holder._assign_object_values(_object_varargs(arguments[1:]))
        holder.setEvaluator(arguments[0])
        return holder

    @staticmethod
    def ofKeyframe(nameOrProperty, *values):
        return PropertyValuesHolder._of_keyframes(nameOrProperty, KeyframeSet.ofKeyframe(_varargs(values)))

    @staticmethod
    def _of_keyframes(nameOrProperty, keyframes):
        if isinstance(keyframes, Keyframes.IntKeyframes):
            return _IntPropertyValuesHolder(nameOrProperty, keyframes)
        if isinstance(keyframes, Keyframes.FloatKeyframes):
            return _FloatPropertyValuesHolder(nameOrProperty, keyframes)
        holder = PropertyValuesHolder(nameOrProperty)
        holder._keyframes = keyframes
        holder._value_type = keyframes.getType()
        return holder

    def setIntValues(self, *values):
        self._value_type = _primitive('int')
        self._keyframes = KeyframeSet.ofInt(_varargs(values))

    def setFloatValues(self, *values):
        self._value_type = _primitive('float')
        self._keyframes = KeyframeSet.ofFloat(_varargs(values))

    def setKeyframes(self, *values):
        values = _varargs(values)
        keyframes = list(values) + [None] * max(0, 2 - len(values))
        self._value_type = values[0].getType()
        self._keyframes = KeyframeSet(keyframes)

    def setObjectValues(self, *values):
        self._assign_object_values(_object_varargs(values))

    def _assign_object_values(self, values):
        if values[0] is None:
            raise _exc('java.lang.NullPointerException', "Attempt to invoke virtual method 'java.lang.Class java.lang.Object.getClass()' on a null object reference")
        self._value_type = _class_of(values[0])
        self._keyframes = KeyframeSet.ofObject(values)
        if self._evaluator is not None:
            self._keyframes.setEvaluator(self._evaluator)

    def setConverter(self, converter):
        self._converter = converter

    def _property_function(self, target, prefix, value_type):
        method_name = _method_name(prefix, self._property_name)
        target_class = _target_class(target)
        python_class = type(target)
        if value_type is None:
            accessor = _find_accessor(target_class, python_class, method_name, ())
        else:
            value_name = value_type.getName()
            if value_name == 'java.lang.Float':
                variants = _FLOAT_VARIANTS
            elif value_name == 'java.lang.Integer':
                variants = _INTEGER_VARIANTS
            elif value_name == 'java.lang.Double':
                variants = _DOUBLE_VARIANTS
            else:
                variants = (value_name,)
            for variant in variants:
                accessor = _find_accessor(target_class, python_class, method_name, (variant,))
                if accessor is not None:
                    if self._converter is None:
                        self._value_type = jvm.require_class(variant)
                    return accessor
        if accessor is None:
            _log('w', 'PropertyValuesHolder', 'Method %s() with type %s not found on target class %s' % (
                method_name, jcollections.jstr(value_type), jcollections.jstr(target_class)))
        return accessor

    def _setup_setter_or_getter(self, target, property_map_map, prefix, value_type):
        with PropertyValuesHolder._map_lock:
            property_map = property_map_map.get(_class_key(target))
            if property_map is not None and self._property_name in property_map:
                return property_map[self._property_name]
            accessor = self._property_function(target, prefix, value_type)
            if property_map is None:
                property_map = {}
                property_map_map[_class_key(target)] = property_map
            property_map[self._property_name] = accessor
            return accessor

    def _setup_setter(self, target):
        property_type = self._value_type if self._converter is None else self._converter._target_type()
        self._setter = self._setup_setter_or_getter(target, PropertyValuesHolder._setter_map, 'set', property_type)

    def _setup_getter(self, target):
        self._getter = self._setup_setter_or_getter(target, PropertyValuesHolder._getter_map, 'get', None)

    def _setup_setter_and_getter(self, target):
        if self._property is not None:
            try:
                test_value = None
                keyframes = self._keyframes.getKeyframes()
                count = 0 if keyframes is None else keyframes.size()
                for index in range(count):
                    keyframe = keyframes.get(index)
                    if not keyframe.hasValue() or keyframe._value_set_on_start():
                        if test_value is None:
                            test_value = self._convert_back(self._property.get(target))
                        keyframe.setValue(test_value)
                        keyframe._set_value_set_on_start(True)
                return
            except jvm.ClassCastException:
                _log('w', 'PropertyValuesHolder', 'No such property (%s) on target object %s. Trying reflection instead' % (
                    self._property.getName(), jcollections.jstr(target)))
                self._property = None
        if self._setter is None:
            self._setup_setter(target)
        keyframes = self._keyframes.getKeyframes()
        count = 0 if keyframes is None else keyframes.size()
        for index in range(count):
            keyframe = keyframes.get(index)
            if not keyframe.hasValue() or keyframe._value_set_on_start():
                if self._getter is None:
                    self._setup_getter(target)
                    if self._getter is None:
                        return
                try:
                    value = self._convert_back(self._getter.invoke(target, ()))
                except jvm.InvocationTargetException as error:
                    _log('e', 'PropertyValuesHolder', jcollections.jstr(error))
                    continue
                keyframe.setValue(value)
                keyframe._set_value_set_on_start(True)

    def _convert_back(self, value):
        if self._converter is not None:
            if not isinstance(self._converter, BidirectionalTypeConverter):
                raise _exc('java.lang.IllegalArgumentException', 'Converter %s must be a BidirectionalTypeConverter' % self._converter.getClass().getName())
            value = self._converter.convertBack(value)
        return value

    def _setup_value(self, target, keyframe):
        if self._property is not None:
            keyframe.setValue(self._convert_back(self._property.get(target)))
            return
        if self._getter is None:
            self._setup_getter(target)
            if self._getter is None:
                return
        try:
            value = self._convert_back(self._getter.invoke(target, ()))
        except jvm.InvocationTargetException as error:
            _log('e', 'PropertyValuesHolder', jcollections.jstr(error))
            return
        keyframe.setValue(value)

    def _setup_start_value(self, target):
        keyframes = self._keyframes.getKeyframes()
        if not keyframes.isEmpty():
            self._setup_value(target, keyframes.get(0))

    def _setup_end_value(self, target):
        keyframes = self._keyframes.getKeyframes()
        if not keyframes.isEmpty():
            self._setup_value(target, keyframes.get(keyframes.size() - 1))

    def clone(self):
        clone = type(self).__new__(type(self))
        clone.__dict__.update(self.__dict__)
        clone._keyframes = self._keyframes.clone()
        return clone

    def _set_animated_value(self, target):
        if self._property is not None:
            self._property.set(target, self._get_animated_value())
        if self._setter is not None:
            try:
                self._setter.invoke(target, (self._get_animated_value(),))
            except jvm.InvocationTargetException as error:
                _log('e', 'PropertyValuesHolder', jcollections.jstr(error))

    def _init(self):
        if self._evaluator is None:
            name = self._value_type.getName() if self._value_type is not None else None
            if name == 'java.lang.Integer':
                self._evaluator = PropertyValuesHolder._int_evaluator
            elif name == 'java.lang.Float':
                self._evaluator = PropertyValuesHolder._float_evaluator
        if self._evaluator is not None:
            self._keyframes.setEvaluator(self._evaluator)

    def setEvaluator(self, evaluator):
        self._evaluator = evaluator
        self._keyframes.setEvaluator(evaluator)

    def _calculate_value(self, fraction):
        value = self._keyframes.getValue(fraction)
        self._animated_value = value if self._converter is None else self._converter.convert(value)

    def setPropertyName(self, propertyName):
        self._property_name = propertyName

    def setProperty(self, property):
        self._property = property

    def getPropertyName(self):
        return self._property_name

    def _get_animated_value(self):
        return self._animated_value

    def getPropertyValues(self, values):
        self._init()
        values.propertyName = self._property_name
        values.type = self._value_type
        values.startValue = self._keyframes.getValue(0.0)
        if _is_instance(values.startValue, 'android.util.PathParser$PathData'):
            values.startValue = jvm.python_class('android.util.PathParser$PathData')(values.startValue)
        values.endValue = self._keyframes.getValue(1.0)
        if _is_instance(values.endValue, 'android.util.PathParser$PathData'):
            values.endValue = jvm.python_class('android.util.PathParser$PathData')(values.endValue)
        keyframe_list = self._keyframes.getKeyframes()
        if isinstance(self._keyframes, (PathKeyframes.FloatKeyframesBase, PathKeyframes.IntKeyframesBase)) or (
                keyframe_list is not None and keyframe_list.size() > 2):
            values.dataSource = _KeyframesDataSource(self._keyframes)
        else:
            values.dataSource = None

    def getValueType(self):
        return self._value_type

    def toString(self):
        return jcollections.jstr(self._property_name) + ': ' + jcollections.jstr(self._keyframes)

    @java_class('android.animation.PropertyValuesHolder$PropertyValues')
    class PropertyValues(JavaObject):
        def __init__(self):
            self.propertyName = None
            self.type = None
            self.startValue = None
            self.endValue = None
            self.dataSource = None

        def toString(self):
            return 'property name: %s, type: %s, startValue: %s, endValue: %s' % (
                jcollections.jstr(self.propertyName), jcollections.jstr(self.type), self.startValue.toString() if isinstance(self.startValue, JavaObject) else jcollections.jstr(self.startValue),
                self.endValue.toString() if isinstance(self.endValue, JavaObject) else jcollections.jstr(self.endValue))

        @java_interface('android.animation.PropertyValuesHolder$PropertyValues$DataSource')
        class DataSource(JavaObject):
            def getValueAtFraction(self, fraction):
                raise _abstract('java.lang.Object android.animation.PropertyValuesHolder$PropertyValues$DataSource.getValueAtFraction(float)')


PropertyValuesHolder._int_evaluator = IntEvaluator()
PropertyValuesHolder._float_evaluator = FloatEvaluator()


class _KeyframesDataSource(PropertyValuesHolder.PropertyValues.DataSource):
    def __init__(self, keyframes):
        self._keyframes = keyframes

    def getValueAtFraction(self, fraction):
        return self._keyframes.getValue(fraction)


def _check_multi_values(values):
    if len(values) < 2:
        raise _exc('java.lang.IllegalArgumentException', 'At least 2 values must be supplied')
    parameters = 0
    for index, value in enumerate(values):
        if value is None:
            raise _exc('java.lang.IllegalArgumentException', 'values must not be null')
        if index == 0:
            parameters = len(value)
        elif len(value) != parameters:
            raise _exc('java.lang.IllegalArgumentException', 'Values must all have the same length')
    return parameters


def _is_property_type(value, name):
    return _is_instance(value, name)


class _PrimitiveSetterMixin(object):
    _primitive_name = None
    _direct_map = None

    def _setup_direct(self, target):
        with PropertyValuesHolder._map_lock:
            key = _class_key(target)
            property_map = self._direct_map.get(key)
            if property_map is not None and self._property_name in property_map:
                return property_map[self._property_name]
            accessor = _find_accessor(_target_class(target), type(target), _method_name('set', self._property_name), (self._primitive_name,))
            if property_map is None:
                property_map = {}
                self._direct_map[key] = property_map
            property_map[self._property_name] = accessor
            return accessor


@java_class('android.animation.PropertyValuesHolder$IntPropertyValuesHolder')
class _IntPropertyValuesHolder(_PrimitiveSetterMixin, PropertyValuesHolder):
    _primitive_name = 'int'
    _direct_map = {}

    def __init__(self, nameOrProperty, values):
        PropertyValuesHolder.__init__(self, nameOrProperty)
        self._int_property = None
        self._direct_setter = None
        self._int_animated_value = 0
        if isinstance(values, Keyframes.IntKeyframes):
            self._value_type = _primitive('int')
            self._keyframes = values
            self._int_keyframes = values
        else:
            self.setIntValues(values)
        if self._property is not None and _is_property_type(self._property, 'android.util.IntProperty'):
            self._int_property = self._property

    def setProperty(self, property):
        if _is_property_type(property, 'android.util.IntProperty'):
            self._int_property = property
        else:
            PropertyValuesHolder.setProperty(self, property)

    def setIntValues(self, *values):
        PropertyValuesHolder.setIntValues(self, *values)
        self._int_keyframes = self._keyframes

    def _calculate_value(self, fraction):
        self._int_animated_value = _i(self._int_keyframes.getIntValue(fraction))

    def _get_animated_value(self):
        return self._int_animated_value

    def clone(self):
        clone = PropertyValuesHolder.clone(self)
        clone._int_keyframes = clone._keyframes
        return clone

    def _set_animated_value(self, target):
        if self._int_property is not None:
            self._int_property.setValue(target, self._int_animated_value)
            return
        if self._property is not None:
            self._property.set(target, self._int_animated_value)
            return
        if self._direct_setter is not None:
            self._direct_setter.call(target, (self._int_animated_value,))
            return
        if self._setter is not None:
            try:
                self._setter.invoke(target, (self._int_animated_value,))
            except jvm.InvocationTargetException as error:
                _log('e', 'PropertyValuesHolder', jcollections.jstr(error))

    def _setup_setter(self, target):
        if self._property is not None:
            return
        self._direct_setter = self._setup_direct(target)
        if self._direct_setter is None:
            PropertyValuesHolder._setup_setter(self, target)


@java_class('android.animation.PropertyValuesHolder$FloatPropertyValuesHolder')
class _FloatPropertyValuesHolder(_PrimitiveSetterMixin, PropertyValuesHolder):
    _primitive_name = 'float'
    _direct_map = {}

    def __init__(self, nameOrProperty, values):
        PropertyValuesHolder.__init__(self, nameOrProperty)
        self._float_property = None
        self._direct_setter = None
        self._float_animated_value = 0.0
        if isinstance(values, Keyframes.FloatKeyframes):
            self._value_type = _primitive('float')
            self._keyframes = values
            self._float_keyframes = values
        else:
            self.setFloatValues(values)
        if self._property is not None and _is_property_type(self._property, 'android.util.FloatProperty'):
            self._float_property = self._property

    def setProperty(self, property):
        if _is_property_type(property, 'android.util.FloatProperty'):
            self._float_property = property
        else:
            PropertyValuesHolder.setProperty(self, property)

    def setFloatValues(self, *values):
        PropertyValuesHolder.setFloatValues(self, *values)
        self._float_keyframes = self._keyframes

    def _calculate_value(self, fraction):
        self._float_animated_value = _f(self._float_keyframes.getFloatValue(fraction))

    def _get_animated_value(self):
        return Float32(self._float_animated_value)

    def clone(self):
        clone = PropertyValuesHolder.clone(self)
        clone._float_keyframes = clone._keyframes
        return clone

    def _set_animated_value(self, target):
        value = Float32(self._float_animated_value)
        if self._float_property is not None:
            self._float_property.setValue(target, value)
            return
        if self._property is not None:
            self._property.set(target, value)
            return
        if self._direct_setter is not None:
            self._direct_setter.call(target, (value,))
            return
        if self._setter is not None:
            try:
                self._setter.invoke(target, (value,))
            except jvm.InvocationTargetException as error:
                _log('e', 'PropertyValuesHolder', jcollections.jstr(error))

    def _setup_setter(self, target):
        if self._property is not None:
            return
        self._direct_setter = self._setup_direct(target)
        if self._direct_setter is None:
            PropertyValuesHolder._setup_setter(self, target)


class _MultiValuesHolder(PropertyValuesHolder):
    _parameter_type = None
    _direct_map = None

    def __init__(self, propertyName, converter, evaluator, values):
        PropertyValuesHolder.__init__(self, propertyName)
        self._direct_setter = None
        self.setConverter(converter)
        if isinstance(values, Keyframes):
            self._keyframes = values
        else:
            self._assign_object_values(list(values))
        self.setEvaluator(evaluator)

    def _set_animated_value(self, target):
        values = self._get_animated_value()
        if self._direct_setter is not None:
            self._direct_setter.call(target, tuple(values))

    def _setup_setter_and_getter(self, target):
        self._setup_setter(target)

    def _setup_setter(self, target):
        if self._direct_setter is not None:
            return
        with PropertyValuesHolder._map_lock:
            key = _class_key(target)
            property_map = self._direct_map.get(key)
            if property_map is not None and self._property_name in property_map:
                self._direct_setter = property_map[self._property_name]
                return
            self._calculate_value(0.0)
            count = len(self._get_animated_value())
            types = (self._parameter_type,) * count
            target_class = _target_class(target)
            accessor = _find_accessor(target_class, type(target), _method_name('set', self._property_name), types)
            if accessor is None:
                accessor = _find_accessor(target_class, type(target), self._property_name, types)
            if property_map is None:
                property_map = {}
                self._direct_map[key] = property_map
            property_map[self._property_name] = accessor
            self._direct_setter = accessor


@java_class('android.animation.PropertyValuesHolder$MultiFloatValuesHolder')
class _MultiFloatValuesHolder(_MultiValuesHolder):
    _parameter_type = 'float'
    _direct_map = {}


@java_class('android.animation.PropertyValuesHolder$MultiIntValuesHolder')
class _MultiIntValuesHolder(_MultiValuesHolder):
    _parameter_type = 'int'
    _direct_map = {}


@java_class('android.animation.PropertyValuesHolder$PointFToFloatArray')
class _PointFToFloatArray(TypeConverter):
    def __init__(self):
        TypeConverter.__init__(self, _class('android.graphics.PointF'), jvm.array_type('float').__javaclass__)
        self._coordinates = _float_array(2)

    def convert(self, value):
        self._coordinates[0] = value.x
        self._coordinates[1] = value.y
        return self._coordinates


@java_class('android.animation.PropertyValuesHolder$PointFToIntArray')
class _PointFToIntArray(TypeConverter):
    def __init__(self):
        TypeConverter.__init__(self, _class('android.graphics.PointF'), jvm.array_type('int').__javaclass__)
        self._coordinates = _int_array(2)

    def convert(self, value):
        self._coordinates[0] = _round(value.x)
        self._coordinates[1] = _round(value.y)
        return self._coordinates
