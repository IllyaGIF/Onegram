import math
import threading

from onegram import jcollections, jvm
from onegram.emulation.android_animation_values import TimeInterpolator, _abstract, _exc, _f, _F, _i, _interpolate, _l, _pow, _to_int, _to_long
from onegram.emulation.android_graphics_geometry import Matrix, Path
from onegram.emulation.android_graphics_rect import Insets, Rect, RectF
from onegram.emulation.java_lang_core import Runnable, float_string
from onegram.jvm import Float32, JavaObject, java_class, java_interface

_LONG_MIN = -0x8000000000000000
_LONG_MAX = 0x7fffffffffffffff


def _xml():
    from onegram.emulation import android_animation_xml
    return android_animation_xml


def _is_context(value):
    java = jvm.find_class('android.content.Context')
    return java is not None and java.isInstance(value)


def _is_resources(value):
    java = jvm.find_class('android.content.res.Resources')
    return java is not None and java.isInstance(value)


@java_interface('android.view.animation.Interpolator')
class Interpolator(TimeInterpolator):
    def getInterpolation(self, input):
        raise _abstract('float android.animation.TimeInterpolator.getInterpolation(float)')


@java_class('android.view.animation.BaseInterpolator')
class BaseInterpolator(Interpolator):
    def __init__(self):
        self._changing_configuration = 0

    def getChangingConfiguration(self):
        return self._changing_configuration

    def _set_changing_configuration(self, changing_configuration):
        self._changing_configuration = _i(changing_configuration)


def _styled(arguments, name):
    if len(arguments) == 2 and _is_context(arguments[0]):
        context = arguments[0]
        return _xml()._StyledAttributes(context.getResources(), context.getTheme(), arguments[1], name)
    if len(arguments) == 3 and (arguments[0] is None or _is_resources(arguments[0])):
        return _xml()._StyledAttributes(arguments[0], arguments[1], arguments[2], name)
    return None


@java_class('android.view.animation.LinearInterpolator')
class LinearInterpolator(BaseInterpolator):
    def __init__(self, *arguments):
        BaseInterpolator.__init__(self)

    def getInterpolation(self, input):
        return _F(input)


@java_class('android.view.animation.AccelerateDecelerateInterpolator')
class AccelerateDecelerateInterpolator(BaseInterpolator):
    def __init__(self, *arguments):
        BaseInterpolator.__init__(self)

    def getInterpolation(self, input):
        input = _f(input)
        return _F(_f(math.cos(_f(input + 1.0) * math.pi) / 2.0) + 0.5)


@java_class('android.view.animation.AccelerateInterpolator')
class AccelerateInterpolator(BaseInterpolator):
    def __init__(self, *arguments):
        BaseInterpolator.__init__(self)
        styled = _styled(arguments, 'AccelerateInterpolator')
        if styled is not None:
            self._factor = styled.get_float('factor', 1.0)
            self._double_factor = _f(2 * self._factor)
            self._set_changing_configuration(styled.getChangingConfigurations())
            styled.recycle()
        elif arguments:
            self._factor = _f(arguments[0])
            self._double_factor = _f(2 * self._factor)
        else:
            self._factor = 1.0
            self._double_factor = 2.0

    def getInterpolation(self, input):
        input = _f(input)
        if self._factor == 1.0:
            return _F(input * input)
        return _F(_pow(input, self._double_factor))


@java_class('android.view.animation.DecelerateInterpolator')
class DecelerateInterpolator(BaseInterpolator):
    def __init__(self, *arguments):
        BaseInterpolator.__init__(self)
        self._factor = 1.0
        styled = _styled(arguments, 'DecelerateInterpolator')
        if styled is not None:
            self._factor = styled.get_float('factor', 1.0)
            self._set_changing_configuration(styled.getChangingConfigurations())
            styled.recycle()
        elif arguments:
            self._factor = _f(arguments[0])

    def getInterpolation(self, input):
        input = _f(input)
        if self._factor == 1.0:
            return _F(1.0 - _f(_f(1.0 - input) * _f(1.0 - input)))
        return _F(1.0 - _pow(_f(1.0 - input), _f(2 * self._factor)))


@java_class('android.view.animation.AnticipateInterpolator')
class AnticipateInterpolator(BaseInterpolator):
    def __init__(self, *arguments):
        BaseInterpolator.__init__(self)
        styled = _styled(arguments, 'AnticipateInterpolator')
        if styled is not None:
            self._tension = styled.get_float('tension', 2.0)
            self._set_changing_configuration(styled.getChangingConfigurations())
            styled.recycle()
        else:
            self._tension = _f(arguments[0]) if arguments else 2.0

    def getInterpolation(self, t):
        t = _f(t)
        tension = self._tension
        return _F(_f(t * t) * _f(_f(_f(tension + 1) * t) - tension))


@java_class('android.view.animation.AnticipateOvershootInterpolator')
class AnticipateOvershootInterpolator(BaseInterpolator):
    def __init__(self, *arguments):
        BaseInterpolator.__init__(self)
        styled = _styled(arguments, 'AnticipateOvershootInterpolator')
        if styled is not None:
            self._tension = _f(styled.get_float('tension', 2.0) * styled.get_float('extraTension', 1.5))
            self._set_changing_configuration(styled.getChangingConfigurations())
            styled.recycle()
        elif len(arguments) == 2:
            self._tension = _f(_f(arguments[0]) * _f(arguments[1]))
        elif len(arguments) == 1:
            self._tension = _f(_f(arguments[0]) * 1.5)
        else:
            self._tension = _f(2.0 * 1.5)

    @staticmethod
    def _a(t, s):
        return _f(_f(t * t) * _f(_f(_f(s + 1) * t) - s))

    @staticmethod
    def _o(t, s):
        return _f(_f(t * t) * _f(_f(_f(s + 1) * t) + s))

    def getInterpolation(self, t):
        t = _f(t)
        if t < 0.5:
            return _F(0.5 * AnticipateOvershootInterpolator._a(_f(t * 2.0), self._tension))
        return _F(0.5 * _f(AnticipateOvershootInterpolator._o(_f(_f(t * 2.0) - 2.0), self._tension) + 2.0))


_BOUNCE_SCALE = _f(1.1226)
_BOUNCE_LIMITS = (_f(0.3535), _f(0.7408), _f(0.9644))
_BOUNCE_OFFSETS = (_f(0.54719), _f(0.8526), _f(1.0435))
_BOUNCE_HEIGHTS = (_f(0.7), _f(0.9), _f(0.95))


@java_class('android.view.animation.BounceInterpolator')
class BounceInterpolator(BaseInterpolator):
    def __init__(self, *arguments):
        BaseInterpolator.__init__(self)

    @staticmethod
    def _bounce(t):
        return _f(_f(t * t) * 8.0)

    def getInterpolation(self, t):
        t = _f(_f(t) * _BOUNCE_SCALE)
        bounce = BounceInterpolator._bounce
        if t < _BOUNCE_LIMITS[0]:
            return _F(bounce(t))
        if t < _BOUNCE_LIMITS[1]:
            return _F(bounce(_f(t - _BOUNCE_OFFSETS[0])) + _BOUNCE_HEIGHTS[0])
        if t < _BOUNCE_LIMITS[2]:
            return _F(bounce(_f(t - _BOUNCE_OFFSETS[1])) + _BOUNCE_HEIGHTS[1])
        return _F(bounce(_f(t - _BOUNCE_OFFSETS[2])) + _BOUNCE_HEIGHTS[2])


@java_class('android.view.animation.CycleInterpolator')
class CycleInterpolator(BaseInterpolator):
    def __init__(self, *arguments):
        BaseInterpolator.__init__(self)
        styled = _styled(arguments, 'CycleInterpolator')
        if styled is not None:
            self._cycles = styled.get_float('cycles', 1.0)
            self._set_changing_configuration(styled.getChangingConfigurations())
            styled.recycle()
        else:
            self._cycles = _f(arguments[0])

    def getInterpolation(self, input):
        return _F(math.sin(_f(2 * self._cycles) * math.pi * _f(input)))


@java_class('android.view.animation.OvershootInterpolator')
class OvershootInterpolator(BaseInterpolator):
    def __init__(self, *arguments):
        BaseInterpolator.__init__(self)
        styled = _styled(arguments, 'OvershootInterpolator')
        if styled is not None:
            self._tension = styled.get_float('tension', 2.0)
            self._set_changing_configuration(styled.getChangingConfigurations())
            styled.recycle()
        else:
            self._tension = _f(arguments[0]) if arguments else 2.0

    def getInterpolation(self, t):
        t = _f(_f(t) - 1.0)
        tension = self._tension
        return _F(_f(_f(t * t) * _f(_f(_f(tension + 1) * t) + tension)) + 1.0)


_PATH_PRECISION = _f(0.002)


@java_class('android.view.animation.PathInterpolator')
class PathInterpolator(BaseInterpolator):
    def __init__(self, *arguments):
        BaseInterpolator.__init__(self)
        self._x = None
        self._y = None
        styled = _styled(arguments, 'PathInterpolator')
        if styled is not None:
            self._parse_interpolator_from_type_array(styled)
            self._set_changing_configuration(styled.getChangingConfigurations())
            styled.recycle()
        elif len(arguments) == 1:
            if arguments[0] is None:
                raise _exc('java.lang.NullPointerException', "Attempt to invoke virtual method 'float[] android.graphics.Path.approximate(float)' on a null object reference")
            self._init_path(arguments[0])
        elif len(arguments) == 2:
            self._init_quad(_f(arguments[0]), _f(arguments[1]))
        else:
            self._init_cubic(_f(arguments[0]), _f(arguments[1]), _f(arguments[2]), _f(arguments[3]))

    def _parse_interpolator_from_type_array(self, styled):
        if styled.has_value('pathData'):
            path_data = styled.get_string('pathData')
            path = jvm.python_class('android.util.PathParser').createPathFromPathData(path_data)
            if path is None:
                raise _exc('android.view.InflateException', 'The path is null, which is created from ' + jcollections.jstr(path_data))
            self._init_path(path)
            return
        if not styled.has_value('controlX1'):
            raise _exc('android.view.InflateException', 'pathInterpolator requires the controlX1 attribute')
        if not styled.has_value('controlY1'):
            raise _exc('android.view.InflateException', 'pathInterpolator requires the controlY1 attribute')
        x1 = styled.get_float('controlX1', 0.0)
        y1 = styled.get_float('controlY1', 0.0)
        has_x2 = styled.has_value('controlX2')
        has_y2 = styled.has_value('controlY2')
        if has_x2 != has_y2:
            raise _exc('android.view.InflateException', 'pathInterpolator requires both controlX2 and controlY2 for cubic Beziers.')
        if not has_x2:
            self._init_quad(x1, y1)
        else:
            self._init_cubic(x1, y1, styled.get_float('controlX2', 0.0), styled.get_float('controlY2', 0.0))

    def _init_quad(self, control_x, control_y):
        path = Path()
        path.moveTo(0.0, 0.0)
        path.quadTo(control_x, control_y, 1.0, 1.0)
        self._init_path(path)

    def _init_cubic(self, x1, y1, x2, y2):
        path = Path()
        path.moveTo(0.0, 0.0)
        path.cubicTo(x1, y1, x2, y2, 1.0, 1.0)
        self._init_path(path)

    def _init_path(self, path):
        components = [_f(value) for value in path.approximate(Float32(_PATH_PRECISION))]
        count = len(components) // 3
        if components[1] != 0 or components[2] != 0 or components[-2] != 1 or components[-1] != 1:
            raise _exc('java.lang.IllegalArgumentException', 'The Path must start at (0,0) and end at (1,1)')
        xs = []
        ys = []
        previous_x = 0.0
        previous_fraction = 0.0
        index = 0
        for _point in range(count):
            fraction = components[index]
            x = components[index + 1]
            y = components[index + 2]
            index += 3
            if fraction == previous_fraction and x != previous_x:
                raise _exc('java.lang.IllegalArgumentException', 'The Path cannot have discontinuity in the X axis.')
            if x < previous_x:
                raise _exc('java.lang.IllegalArgumentException', 'The Path cannot loop back on itself.')
            xs.append(x)
            ys.append(y)
            previous_x = x
            previous_fraction = fraction
        self._x = xs
        self._y = ys

    def getInterpolation(self, t):
        t = _f(t)
        if t <= 0:
            return Float32(0.0)
        if t >= 1:
            return Float32(1.0)
        xs = self._x
        start_index = 0
        end_index = len(xs) - 1
        while end_index - start_index > 1:
            middle = (start_index + end_index) // 2
            if t < xs[middle]:
                end_index = middle
            else:
                start_index = middle
        x_range = _f(xs[end_index] - xs[start_index])
        if x_range == 0:
            return Float32(self._y[start_index])
        fraction = _f(_f(t - xs[start_index]) / x_range)
        start_y = self._y[start_index]
        end_y = self._y[end_index]
        return _F(start_y + _f(fraction * _f(end_y - start_y)))


class _AnimationState(threading.local):
    def __init__(self):
        self.animation_clock_locked = False
        self.current_vsync_time_millis = 0
        self.last_reported_time_millis = 0


_animation_state = _AnimationState()


@java_class('android.view.animation.AnimationUtils')
class AnimationUtils(JavaObject):
    @staticmethod
    def lockAnimationClock(vsyncMillis):
        _animation_state.animation_clock_locked = True
        _animation_state.current_vsync_time_millis = _l(vsyncMillis)

    @staticmethod
    def unlockAnimationClock():
        _animation_state.animation_clock_locked = False

    @staticmethod
    def currentAnimationTimeMillis():
        state = _animation_state
        if state.animation_clock_locked:
            return max(state.current_vsync_time_millis, state.last_reported_time_millis)
        state.last_reported_time_millis = int(jvm.python_class('android.os.SystemClock').uptimeMillis())
        return state.last_reported_time_millis

    @staticmethod
    def loadAnimation(context, id):
        return _xml().load_animation(context, _i(id))

    @staticmethod
    def loadLayoutAnimation(context, id):
        return _xml().load_layout_animation(context, _i(id))

    @staticmethod
    def makeInAnimation(c, fromLeft):
        animation = _xml().load_internal_animation(c, 'slide_in_left' if fromLeft else 'slide_in_right')
        animation.setInterpolator(DecelerateInterpolator())
        animation.setStartTime(AnimationUtils.currentAnimationTimeMillis())
        return animation

    @staticmethod
    def makeOutAnimation(c, toRight):
        animation = _xml().load_internal_animation(c, 'slide_out_right' if toRight else 'slide_out_left')
        animation.setInterpolator(AccelerateInterpolator())
        animation.setStartTime(AnimationUtils.currentAnimationTimeMillis())
        return animation

    @staticmethod
    def makeInChildBottomAnimation(c):
        animation = _xml().load_internal_animation(c, 'slide_in_child_bottom')
        animation.setInterpolator(AccelerateInterpolator())
        animation.setStartTime(AnimationUtils.currentAnimationTimeMillis())
        return animation

    @staticmethod
    def loadInterpolator(*arguments):
        if len(arguments) == 2:
            context, identifier = arguments
            return _xml().load_interpolator(context.getResources(), context.getTheme(), _i(identifier))
        resources, theme, identifier = arguments
        return _xml().load_interpolator(resources, theme, _i(identifier))


@java_class('android.view.animation.Transformation')
class Transformation(JavaObject):
    TYPE_IDENTITY = 0x0
    TYPE_ALPHA = 0x1
    TYPE_MATRIX = 0x2
    TYPE_BOTH = TYPE_ALPHA | TYPE_MATRIX

    def __init__(self):
        self.mMatrix = None
        self.mAlpha = 1.0
        self.mTransformationType = Transformation.TYPE_BOTH
        self._has_clip_rect = False
        self._clip_rect = Rect()
        self._insets = Insets.NONE
        self.clear()

    def clear(self):
        if self.mMatrix is None:
            self.mMatrix = Matrix()
        else:
            self.mMatrix.reset()
        self._clip_rect.setEmpty()
        self._has_clip_rect = False
        self.mAlpha = 1.0
        self.mTransformationType = Transformation.TYPE_BOTH

    def getTransformationType(self):
        return self.mTransformationType

    def setTransformationType(self, transformationType):
        self.mTransformationType = _i(transformationType)

    def set(self, t):
        self.mAlpha = _f(t.getAlpha())
        self.mMatrix.set(t.getMatrix())
        if t._has_clip_rect:
            self.setClipRect(t.getClipRect())
        else:
            self._has_clip_rect = False
            self._clip_rect.setEmpty()
        self.mTransformationType = t.getTransformationType()

    def compose(self, t):
        self.mAlpha = _f(self.mAlpha * _f(t.getAlpha()))
        self.mMatrix.preConcat(t.getMatrix())
        if t._has_clip_rect:
            bounds = t.getClipRect()
            if self._has_clip_rect:
                self.setClipRect(self._clip_rect.left + bounds.left, self._clip_rect.top + bounds.top,
                                 self._clip_rect.right + bounds.right, self._clip_rect.bottom + bounds.bottom)
            else:
                self.setClipRect(bounds)
        self.setInsets(Insets.add(self.getInsets(), t.getInsets()))

    def postCompose(self, t):
        self.mAlpha = _f(self.mAlpha * _f(t.getAlpha()))
        self.mMatrix.postConcat(t.getMatrix())
        if t._has_clip_rect:
            bounds = t.getClipRect()
            if self._has_clip_rect:
                self.setClipRect(self._clip_rect.left + bounds.left, self._clip_rect.top + bounds.top,
                                 self._clip_rect.right + bounds.right, self._clip_rect.bottom + bounds.bottom)
            else:
                self.setClipRect(bounds)

    def getMatrix(self):
        return self.mMatrix

    def setAlpha(self, alpha):
        self.mAlpha = _f(alpha)

    def getAlpha(self):
        return Float32(self.mAlpha)

    def setClipRect(self, *arguments):
        if len(arguments) == 1:
            rect = arguments[0]
            arguments = (rect.left, rect.top, rect.right, rect.bottom)
        self._clip_rect.set(*(_i(value) for value in arguments))
        self._has_clip_rect = True

    def getClipRect(self):
        return self._clip_rect

    def hasClipRect(self):
        return self._has_clip_rect

    def setInsets(self, *arguments):
        if len(arguments) == 1:
            self._insets = arguments[0]
        else:
            self._insets = Insets.of(*(_i(value) for value in arguments))

    def getInsets(self):
        return self._insets

    def toString(self):
        return 'Transformation' + self.toShortString()

    def toShortString(self, *builder):
        text = '{alpha=' + float_string(self.mAlpha) + ' matrix=' + self.mMatrix.toShortString() + '}'
        if builder:
            builder[0].append(text)
            return None
        return text

    def printShortString(self, pw):
        pw.print('{alpha=')
        pw.print(Float32(self.mAlpha))
        pw.print(' matrix=')
        self.mMatrix.dump(pw)
        pw.print('}')


@java_interface('android.view.animation.Animation$AnimationListener')
class AnimationListener(JavaObject):
    def onAnimationStart(self, animation):
        raise _abstract('void android.view.animation.Animation$AnimationListener.onAnimationStart(android.view.animation.Animation)')

    def onAnimationEnd(self, animation):
        raise _abstract('void android.view.animation.Animation$AnimationListener.onAnimationEnd(android.view.animation.Animation)')

    def onAnimationRepeat(self, animation):
        raise _abstract('void android.view.animation.Animation$AnimationListener.onAnimationRepeat(android.view.animation.Animation)')


class _ListenerDispatch(Runnable):
    def __init__(self, animation, kind):
        self._animation = animation
        self._kind = kind

    def run(self):
        if self._kind == 0:
            self._animation._dispatch_animation_start()
        elif self._kind == 1:
            self._animation._dispatch_animation_repeat()
        else:
            self._animation._dispatch_animation_end()


jvm.register(_ListenerDispatch, 'android.view.animation.Animation$1')


@java_class('android.view.animation.Animation')
class Animation(JavaObject):
    INFINITE = -1
    RESTART = 1
    REVERSE = 2
    START_ON_FIRST_FRAME = -1
    ABSOLUTE = 0
    RELATIVE_TO_SELF = 1
    RELATIVE_TO_PARENT = 2
    ZORDER_NORMAL = 0
    ZORDER_TOP = 1
    ZORDER_BOTTOM = -1
    AnimationListener = AnimationListener

    def __init__(self, *arguments):
        self._ended = False
        self._started = False
        self._cycle_flip = False
        self._initialized = False
        self._fill_before = True
        self._fill_after = False
        self._fill_enabled = False
        self._start_time = -1
        self._start_offset = 0
        self._duration = 0
        self._repeat_count = 0
        self._repeated = 0
        self._repeat_mode = Animation.RESTART
        self._interpolator = None
        self._listener = None
        self._z_adjustment = 0
        self._backdrop_color = 0
        self._scale_factor = 1.0
        self._show_wallpaper = False
        self._has_rounded_corners = False
        self._show_backdrop = False
        self._more = True
        self._one_more_time = True
        self._previous_region = RectF()
        self._region = RectF()
        self._transformation = Transformation()
        self._previous_transformation = Transformation()
        self._listener_handler = None
        self._on_start = None
        self._on_repeat = None
        self._on_end = None
        if len(arguments) == 2:
            context, attrs = arguments
            styled = _xml()._StyledAttributes(context.getResources(), context.getTheme(), attrs, 'Animation')
            self.setDuration(styled.get_int('duration', 0))
            self.setStartOffset(styled.get_int('startOffset', 0))
            self.setFillEnabled(styled.get_boolean('fillEnabled', self._fill_enabled))
            self.setFillBefore(styled.get_boolean('fillBefore', self._fill_before))
            self.setFillAfter(styled.get_boolean('fillAfter', self._fill_after))
            self.setRepeatCount(styled.get_int('repeatCount', self._repeat_count))
            self.setRepeatMode(styled.get_int('repeatMode', Animation.RESTART))
            self.setZAdjustment(styled.get_int('zAdjustment', Animation.ZORDER_NORMAL))
            self.setBackdropColor(styled.get_int('backdropColor', 0))
            self.setDetachWallpaper(styled.get_boolean('detachWallpaper', False))
            self.setShowWallpaper(styled.get_boolean('showWallpaper', False))
            self.setHasRoundedCorners(styled.get_boolean('hasRoundedCorners', False))
            self.setShowBackdrop(styled.get_boolean('showBackdrop', False))
            resource = styled.get_resource_id('interpolator', 0)
            styled.recycle()
            if resource > 0:
                self.setInterpolator(context, resource)
        self.ensureInterpolator()

    def clone(self):
        clone = type(self).__new__(type(self))
        clone.__dict__.update(self.__dict__)
        clone._previous_region = RectF()
        clone._region = RectF()
        clone._transformation = Transformation()
        clone._previous_transformation = Transformation()
        return clone

    def reset(self):
        self._previous_region.setEmpty()
        self._previous_transformation.clear()
        self._initialized = False
        self._cycle_flip = False
        self._repeated = 0
        self._more = True
        self._one_more_time = True
        self._listener_handler = None

    def cancel(self):
        if self._started and not self._ended:
            self._fire_animation_end()
            self._ended = True
        self._start_time = _LONG_MIN
        self._more = self._one_more_time = False

    def detach(self):
        if self._started and not self._ended:
            self._ended = True
            self._fire_animation_end()

    def isInitialized(self):
        return self._initialized

    def initialize(self, width, height, parentWidth, parentHeight):
        self.reset()
        self._initialized = True

    def setListenerHandler(self, handler):
        if self._listener_handler is None:
            self._on_start = _ListenerDispatch(self, 0)
            self._on_repeat = _ListenerDispatch(self, 1)
            self._on_end = _ListenerDispatch(self, 2)
        self._listener_handler = handler

    def setInterpolator(self, *arguments):
        if len(arguments) == 2:
            self.setInterpolator(AnimationUtils.loadInterpolator(arguments[0], arguments[1]))
            return
        self._interpolator = arguments[0]

    def setStartOffset(self, startOffset):
        self._start_offset = _l(startOffset)

    def setDuration(self, durationMillis):
        duration = _l(durationMillis)
        if duration < 0:
            raise _exc('java.lang.IllegalArgumentException', 'Animation duration cannot be negative')
        self._duration = duration

    def restrictDuration(self, durationMillis):
        duration_millis = _l(durationMillis)
        if self._start_offset > duration_millis:
            self._start_offset = duration_millis
            self._duration = 0
            self._repeat_count = 0
            return
        total = self._duration + self._start_offset
        if total > duration_millis:
            self._duration = duration_millis - self._start_offset
            total = duration_millis
        if self._duration <= 0:
            self._duration = 0
            self._repeat_count = 0
            return
        if self._repeat_count < 0 or self._repeat_count > duration_millis or total * self._repeat_count > duration_millis:
            self._repeat_count = _i(_l(duration_millis // total if total > 0 else 0) - 1)
            if self._repeat_count < 0:
                self._repeat_count = 0

    def scaleCurrentDuration(self, scale):
        scale = _f(scale)
        self._duration = _to_long(_f(_f(self._duration) * scale))
        self._start_offset = _to_long(_f(_f(self._start_offset) * scale))

    def setStartTime(self, startTimeMillis):
        self._start_time = _l(startTimeMillis)
        self._started = self._ended = False
        self._cycle_flip = False
        self._repeated = 0
        self._more = True

    def start(self):
        self.setStartTime(-1)

    def startNow(self):
        self.setStartTime(AnimationUtils.currentAnimationTimeMillis())

    def setRepeatMode(self, repeatMode):
        self._repeat_mode = _i(repeatMode)

    def setRepeatCount(self, repeatCount):
        repeat_count = _i(repeatCount)
        if repeat_count < 0:
            repeat_count = Animation.INFINITE
        self._repeat_count = repeat_count

    def isFillEnabled(self):
        return self._fill_enabled

    def setFillEnabled(self, fillEnabled):
        self._fill_enabled = bool(fillEnabled)

    def setFillBefore(self, fillBefore):
        self._fill_before = bool(fillBefore)

    def setFillAfter(self, fillAfter):
        self._fill_after = bool(fillAfter)

    def setZAdjustment(self, zAdjustment):
        self._z_adjustment = _i(zAdjustment)

    def setBackgroundColor(self, bg):
        pass

    def getScaleFactor(self):
        return Float32(self._scale_factor)

    def setDetachWallpaper(self, detachWallpaper):
        pass

    def setShowWallpaper(self, showWallpaper):
        self._show_wallpaper = bool(showWallpaper)

    def setHasRoundedCorners(self, hasRoundedCorners):
        self._has_rounded_corners = bool(hasRoundedCorners)

    def setShowBackdrop(self, showBackdrop):
        self._show_backdrop = bool(showBackdrop)

    def setBackdropColor(self, backdropColor):
        self._backdrop_color = _i(backdropColor)

    def getInterpolator(self):
        return self._interpolator

    def getStartTime(self):
        return self._start_time

    def getDuration(self):
        return self._duration

    def getStartOffset(self):
        return self._start_offset

    def getRepeatMode(self):
        return self._repeat_mode

    def getRepeatCount(self):
        return self._repeat_count

    def getFillBefore(self):
        return self._fill_before

    def getFillAfter(self):
        return self._fill_after

    def getZAdjustment(self):
        return self._z_adjustment

    def getBackgroundColor(self):
        return 0

    def getDetachWallpaper(self):
        return True

    def getShowWallpaper(self):
        return self._show_wallpaper

    def hasRoundedCorners(self):
        return self._has_rounded_corners

    def hasExtension(self):
        return False

    def getShowBackdrop(self):
        return self._show_backdrop

    def getBackdropColor(self):
        return self._backdrop_color

    def willChangeTransformationMatrix(self):
        return True

    def willChangeBounds(self):
        return True

    def setAnimationListener(self, listener):
        self._listener = listener

    def ensureInterpolator(self):
        if self._interpolator is None:
            self._interpolator = AccelerateDecelerateInterpolator()

    def computeDurationHint(self):
        return (self.getStartOffset() + self.getDuration()) * (self.getRepeatCount() + 1)

    def getTransformationAt(self, normalizedTime, outTransformation):
        interpolated = _interpolate(self._interpolator, normalizedTime)
        self.applyTransformation(Float32(interpolated), outTransformation)

    def getTransformation(self, currentTime, outTransformation, *scale):
        if scale:
            self._scale_factor = _f(scale[0])
            return self.getTransformation(currentTime, outTransformation)
        current_time = _l(currentTime)
        if self._start_time == -1:
            self._start_time = current_time
        start_offset = self.getStartOffset()
        duration = self._duration
        if duration != 0:
            normalized = _f(_f(current_time - (self._start_time + start_offset)) / _f(duration))
        else:
            normalized = 0.0 if current_time < self._start_time else 1.0
        expired = normalized >= 1.0 or self._is_canceled()
        self._more = not expired
        if not self._fill_enabled:
            normalized = max(min(normalized, 1.0), 0.0)
        if (normalized >= 0.0 or self._fill_before) and (normalized <= 1.0 or self._fill_after):
            if not self._started:
                self._fire_animation_start()
                self._started = True
            if self._fill_enabled:
                normalized = max(min(normalized, 1.0), 0.0)
            if self._cycle_flip:
                normalized = _f(1.0 - normalized)
            self.getTransformationAt(Float32(normalized), outTransformation)
        if expired:
            if self._repeat_count == self._repeated or self._is_canceled():
                if not self._ended:
                    self._ended = True
                    self._fire_animation_end()
            else:
                if self._repeat_count > 0:
                    self._repeated += 1
                if self._repeat_mode == Animation.REVERSE:
                    self._cycle_flip = not self._cycle_flip
                self._start_time = -1
                self._more = True
                self._fire_animation_repeat()
        if not self._more and self._one_more_time:
            self._one_more_time = False
            return True
        return self._more

    def _is_canceled(self):
        return self._start_time == _LONG_MIN

    def _fire_animation_start(self):
        if self._listener is not None:
            if self._listener_handler is None:
                self._dispatch_animation_start()
            else:
                self._listener_handler.postAtFrontOfQueue(self._on_start)

    def _fire_animation_repeat(self):
        if self._listener is not None:
            if self._listener_handler is None:
                self._dispatch_animation_repeat()
            else:
                self._listener_handler.postAtFrontOfQueue(self._on_repeat)

    def _fire_animation_end(self):
        if self._listener is not None:
            if self._listener_handler is None:
                self._dispatch_animation_end()
            else:
                self._listener_handler.postAtFrontOfQueue(self._on_end)

    def _dispatch_animation_start(self):
        if self._listener is not None:
            self._listener.onAnimationStart(self)

    def _dispatch_animation_repeat(self):
        if self._listener is not None:
            self._listener.onAnimationRepeat(self)

    def _dispatch_animation_end(self):
        if self._listener is not None:
            self._listener.onAnimationEnd(self)

    def hasStarted(self):
        return self._started

    def hasEnded(self):
        return self._ended

    def applyTransformation(self, interpolatedTime, t):
        pass

    def resolveSize(self, type, value, size, parentSize):
        type = _i(type)
        value = _f(value)
        if type == Animation.RELATIVE_TO_SELF:
            return _F(_f(_i(size)) * value)
        if type == Animation.RELATIVE_TO_PARENT:
            return _F(_f(_i(parentSize)) * value)
        return Float32(value)

    def getInvalidateRegion(self, left, top, right, bottom, invalidate, transformation):
        temp_region = self._region
        previous_region = self._previous_region
        invalidate.set(left, top, right, bottom)
        transformation.getMatrix().mapRect(invalidate)
        invalidate.inset(-1.0, -1.0)
        temp_region.set(invalidate)
        invalidate.union(previous_region)
        previous_region.set(temp_region)
        temp = self._transformation
        previous = self._previous_transformation
        temp.set(transformation)
        transformation.set(previous)
        previous.set(temp)

    def initializeInvalidateRegion(self, left, top, right, bottom):
        region = self._previous_region
        region.set(left, top, right, bottom)
        region.inset(-1.0, -1.0)
        if self._fill_before:
            self.applyTransformation(Float32(_interpolate(self._interpolator, 0.0)), self._previous_transformation)

    def hasAlpha(self):
        return False

    @java_class('android.view.animation.Animation$Description')
    class Description(JavaObject):
        def __init__(self):
            self.type = 0
            self.value = 0.0


@java_class('android.view.animation.AlphaAnimation')
class AlphaAnimation(Animation):
    def __init__(self, *arguments):
        if len(arguments) == 2 and _is_context(arguments[0]):
            Animation.__init__(self, *arguments)
            styled = _xml()._StyledAttributes(arguments[0].getResources(), arguments[0].getTheme(), arguments[1], 'AlphaAnimation')
            self._from_alpha = styled.get_float('fromAlpha', 1.0)
            self._to_alpha = styled.get_float('toAlpha', 1.0)
            styled.recycle()
        else:
            Animation.__init__(self)
            self._from_alpha = _f(arguments[0])
            self._to_alpha = _f(arguments[1])

    def applyTransformation(self, interpolatedTime, t):
        alpha = self._from_alpha
        t.setAlpha(_f(alpha + _f(_f(self._to_alpha - alpha) * _f(interpolatedTime))))

    def willChangeTransformationMatrix(self):
        return False

    def willChangeBounds(self):
        return False

    def hasAlpha(self):
        return True


@java_class('android.view.animation.TranslateAnimation')
class TranslateAnimation(Animation):
    def __init__(self, *arguments):
        self._from_x_type = Animation.ABSOLUTE
        self._to_x_type = Animation.ABSOLUTE
        self._from_y_type = Animation.ABSOLUTE
        self._to_y_type = Animation.ABSOLUTE
        self.mFromXValue = 0.0
        self.mToXValue = 0.0
        self.mFromYValue = 0.0
        self.mToYValue = 0.0
        self.mFromXDelta = 0.0
        self.mToXDelta = 0.0
        self.mFromYDelta = 0.0
        self.mToYDelta = 0.0
        self._width = 0
        self._parent_width = 0
        if len(arguments) == 2:
            Animation.__init__(self, *arguments)
            context = arguments[0]
            styled = _xml()._StyledAttributes(context.getResources(), context.getTheme(), arguments[1], 'TranslateAnimation')
            self._from_x_type, self.mFromXValue = _xml().description_of(styled.peek_value('fromXDelta'), context)
            self._to_x_type, self.mToXValue = _xml().description_of(styled.peek_value('toXDelta'), context)
            self._from_y_type, self.mFromYValue = _xml().description_of(styled.peek_value('fromYDelta'), context)
            self._to_y_type, self.mToYValue = _xml().description_of(styled.peek_value('toYDelta'), context)
            styled.recycle()
            return
        Animation.__init__(self)
        if len(arguments) == 4:
            self.mFromXValue, self.mToXValue, self.mFromYValue, self.mToYValue = (_f(value) for value in arguments)
        else:
            self._from_x_type, self._to_x_type, self._from_y_type, self._to_y_type = (_i(arguments[index]) for index in (0, 2, 4, 6))
            self.mFromXValue, self.mToXValue, self.mFromYValue, self.mToYValue = (_f(arguments[index]) for index in (1, 3, 5, 7))

    def applyTransformation(self, interpolatedTime, t):
        interpolated = _f(interpolatedTime)
        dx = _f(self.mFromXDelta)
        dy = _f(self.mFromYDelta)
        if self.mFromXDelta != self.mToXDelta:
            dx = _f(self.mFromXDelta + _f(_f(self.mToXDelta - self.mFromXDelta) * interpolated))
        if self.mFromYDelta != self.mToYDelta:
            dy = _f(self.mFromYDelta + _f(_f(self.mToYDelta - self.mFromYDelta) * interpolated))
        t.getMatrix().setTranslate(dx, dy)

    def initialize(self, width, height, parentWidth, parentHeight):
        Animation.initialize(self, width, height, parentWidth, parentHeight)
        self.mFromXDelta = _f(self.resolveSize(self._from_x_type, self.mFromXValue, width, parentWidth))
        self.mToXDelta = _f(self.resolveSize(self._to_x_type, self.mToXValue, width, parentWidth))
        self.mFromYDelta = _f(self.resolveSize(self._from_y_type, self.mFromYValue, height, parentHeight))
        self.mToYDelta = _f(self.resolveSize(self._to_y_type, self.mToYValue, height, parentHeight))
        self._width = _i(width)
        self._parent_width = _i(parentWidth)

    def isXAxisTransition(self):
        return _f(self.mFromXDelta - self.mToXDelta) != 0 and _f(self.mFromYDelta - self.mToYDelta) == 0

    def isFullWidthTranslate(self):
        slide = self._is_slide_in_left() or self._is_slide_out_right() or self._is_slide_in_right() or self._is_slide_out_left()
        return self._width == self._parent_width and slide

    def _is_slide_in_left(self):
        return self.mFromXDelta <= -self._width and self._ends_x_enclosed_within_parent()

    def _is_slide_out_right(self):
        return self._starts_x_enclosed_within_parent() and self.mToXDelta >= self._parent_width

    def _is_slide_in_right(self):
        return self.mFromXDelta >= self._parent_width and self._ends_x_enclosed_within_parent()

    def _is_slide_out_left(self):
        return self._starts_x_enclosed_within_parent() and self.mToXDelta <= -self._width

    def _ends_x_enclosed_within_parent(self):
        return self._width <= self._parent_width and _f(self.mToXDelta + self._width) <= self._parent_width and self.mToXDelta >= 0

    def _starts_x_enclosed_within_parent(self):
        return self._width <= self._parent_width and _f(self.mFromXDelta + self._width) <= self._parent_width and self.mFromXDelta >= 0


@java_class('android.view.animation.TranslateXAnimation')
class TranslateXAnimation(TranslateAnimation):
    def __init__(self, *arguments):
        if len(arguments) == 2:
            TranslateAnimation.__init__(self, _f(arguments[0]), _f(arguments[1]), 0.0, 0.0)
        else:
            TranslateAnimation.__init__(self, arguments[0], arguments[1], arguments[2], arguments[3], Animation.ABSOLUTE, 0.0, Animation.ABSOLUTE, 0.0)
        self.mTmpValues = jvm.array_type('float')(9)

    def applyTransformation(self, interpolatedTime, t):
        t.getMatrix().getValues(self.mTmpValues)
        dx = _f(self.mFromXDelta + _f(_f(self.mToXDelta - self.mFromXDelta) * _f(interpolatedTime)))
        t.getMatrix().setTranslate(dx, self.mTmpValues[5])


@java_class('android.view.animation.TranslateYAnimation')
class TranslateYAnimation(TranslateAnimation):
    def __init__(self, *arguments):
        if len(arguments) == 2:
            TranslateAnimation.__init__(self, 0.0, 0.0, _f(arguments[0]), _f(arguments[1]))
        else:
            TranslateAnimation.__init__(self, Animation.ABSOLUTE, 0.0, Animation.ABSOLUTE, 0.0, arguments[0], arguments[1], arguments[2], arguments[3])
        self.mTmpValues = jvm.array_type('float')(9)

    def applyTransformation(self, interpolatedTime, t):
        t.getMatrix().getValues(self.mTmpValues)
        dy = _f(self.mFromYDelta + _f(_f(self.mToYDelta - self.mFromYDelta) * _f(interpolatedTime)))
        t.getMatrix().setTranslate(self.mTmpValues[2], dy)


_TYPE_NULL = 0
_TYPE_FLOAT = 4
_TYPE_DIMENSION = 5
_TYPE_FRACTION = 6


@java_class('android.view.animation.ScaleAnimation')
class ScaleAnimation(Animation):
    def __init__(self, *arguments):
        self._from_x_type = self._to_x_type = self._from_y_type = self._to_y_type = _TYPE_NULL
        self._from_x_data = self._to_x_data = self._from_y_data = self._to_y_data = 0
        self._pivot_x_type = Animation.ABSOLUTE
        self._pivot_y_type = Animation.ABSOLUTE
        self._pivot_x_value = 0.0
        self._pivot_y_value = 0.0
        self._pivot_x = 0.0
        self._pivot_y = 0.0
        if len(arguments) == 2:
            Animation.__init__(self, *arguments)
            context = arguments[0]
            self._resources = context.getResources()
            styled = _xml()._StyledAttributes(self._resources, context.getTheme(), arguments[1], 'ScaleAnimation')
            self._from_x, self._from_x_type, self._from_x_data = _scale_value(styled.peek_value('fromXScale'))
            self._to_x, self._to_x_type, self._to_x_data = _scale_value(styled.peek_value('toXScale'))
            self._from_y, self._from_y_type, self._from_y_data = _scale_value(styled.peek_value('fromYScale'))
            self._to_y, self._to_y_type, self._to_y_data = _scale_value(styled.peek_value('toYScale'))
            self._pivot_x_type, self._pivot_x_value = _xml().description_of(styled.peek_value('pivotX'), context)
            self._pivot_y_type, self._pivot_y_value = _xml().description_of(styled.peek_value('pivotY'), context)
            styled.recycle()
            self._initialize_pivot_point()
            return
        Animation.__init__(self)
        self._resources = None
        self._from_x, self._to_x, self._from_y, self._to_y = (_f(value) for value in arguments[:4])
        if len(arguments) == 6:
            self._pivot_x_value = _f(arguments[4])
            self._pivot_y_value = _f(arguments[5])
            self._initialize_pivot_point()
        elif len(arguments) == 8:
            self._pivot_x_type = _i(arguments[4])
            self._pivot_x_value = _f(arguments[5])
            self._pivot_y_type = _i(arguments[6])
            self._pivot_y_value = _f(arguments[7])
            self._initialize_pivot_point()

    def _initialize_pivot_point(self):
        if self._pivot_x_type == Animation.ABSOLUTE:
            self._pivot_x = self._pivot_x_value
        if self._pivot_y_type == Animation.ABSOLUTE:
            self._pivot_y = self._pivot_y_value

    def applyTransformation(self, interpolatedTime, t):
        interpolated = _f(interpolatedTime)
        sx = 1.0
        sy = 1.0
        scale = self._scale_factor
        if self._from_x != 1.0 or self._to_x != 1.0:
            sx = _f(self._from_x + _f(_f(self._to_x - self._from_x) * interpolated))
        if self._from_y != 1.0 or self._to_y != 1.0:
            sy = _f(self._from_y + _f(_f(self._to_y - self._from_y) * interpolated))
        if self._pivot_x == 0 and self._pivot_y == 0:
            t.getMatrix().setScale(sx, sy)
        else:
            t.getMatrix().setScale(sx, sy, _f(scale * self._pivot_x), _f(scale * self._pivot_y))

    def _resolve_scale(self, scale, kind, data, size, parent_size):
        if kind == _TYPE_FRACTION:
            target = _xml()._complex_to_fraction(data, size, parent_size)
        elif kind == _TYPE_DIMENSION:
            target = _xml()._complex_to_dimension(data, self._resources.getDisplayMetrics())
        else:
            return scale
        if size == 0:
            return 1.0
        return _f(target / _f(size))

    def initialize(self, width, height, parentWidth, parentHeight):
        Animation.initialize(self, width, height, parentWidth, parentHeight)
        width, height, parentWidth, parentHeight = _i(width), _i(height), _i(parentWidth), _i(parentHeight)
        self._from_x = self._resolve_scale(self._from_x, self._from_x_type, self._from_x_data, width, parentWidth)
        self._to_x = self._resolve_scale(self._to_x, self._to_x_type, self._to_x_data, width, parentWidth)
        self._from_y = self._resolve_scale(self._from_y, self._from_y_type, self._from_y_data, height, parentHeight)
        self._to_y = self._resolve_scale(self._to_y, self._to_y_type, self._to_y_data, height, parentHeight)
        self._pivot_x = _f(self.resolveSize(self._pivot_x_type, self._pivot_x_value, width, parentWidth))
        self._pivot_y = _f(self.resolveSize(self._pivot_y_type, self._pivot_y_value, height, parentHeight))


def _scale_value(value):
    if value is None:
        return 0.0, _TYPE_NULL, 0
    if value.type == _TYPE_FLOAT:
        return _f(value.getFloat()), _TYPE_NULL, 0
    return 0.0, value.type, value.data


@java_class('android.view.animation.RotateAnimation')
class RotateAnimation(Animation):
    def __init__(self, *arguments):
        self._pivot_x_type = Animation.ABSOLUTE
        self._pivot_y_type = Animation.ABSOLUTE
        self._pivot_x_value = 0.0
        self._pivot_y_value = 0.0
        self._pivot_x = 0.0
        self._pivot_y = 0.0
        if len(arguments) == 2 and _is_context(arguments[0]):
            Animation.__init__(self, *arguments)
            context = arguments[0]
            styled = _xml()._StyledAttributes(context.getResources(), context.getTheme(), arguments[1], 'RotateAnimation')
            self._from_degrees = styled.get_float('fromDegrees', 0.0)
            self._to_degrees = styled.get_float('toDegrees', 0.0)
            self._pivot_x_type, self._pivot_x_value = _xml().description_of(styled.peek_value('pivotX'), context)
            self._pivot_y_type, self._pivot_y_value = _xml().description_of(styled.peek_value('pivotY'), context)
            styled.recycle()
            self._initialize_pivot_point()
            return
        Animation.__init__(self)
        self._from_degrees = _f(arguments[0])
        self._to_degrees = _f(arguments[1])
        if len(arguments) == 4:
            self._pivot_x_value = _f(arguments[2])
            self._pivot_y_value = _f(arguments[3])
            self._initialize_pivot_point()
        elif len(arguments) == 6:
            self._pivot_x_type = _i(arguments[2])
            self._pivot_x_value = _f(arguments[3])
            self._pivot_y_type = _i(arguments[4])
            self._pivot_y_value = _f(arguments[5])
            self._initialize_pivot_point()

    def _initialize_pivot_point(self):
        if self._pivot_x_type == Animation.ABSOLUTE:
            self._pivot_x = self._pivot_x_value
        if self._pivot_y_type == Animation.ABSOLUTE:
            self._pivot_y = self._pivot_y_value

    def applyTransformation(self, interpolatedTime, t):
        degrees = _f(self._from_degrees + _f(_f(self._to_degrees - self._from_degrees) * _f(interpolatedTime)))
        scale = self._scale_factor
        if self._pivot_x == 0.0 and self._pivot_y == 0.0:
            t.getMatrix().setRotate(degrees)
        else:
            t.getMatrix().setRotate(degrees, _f(self._pivot_x * scale), _f(self._pivot_y * scale))

    def initialize(self, width, height, parentWidth, parentHeight):
        Animation.initialize(self, width, height, parentWidth, parentHeight)
        self._pivot_x = _f(self.resolveSize(self._pivot_x_type, self._pivot_x_value, width, parentWidth))
        self._pivot_y = _f(self.resolveSize(self._pivot_y_type, self._pivot_y_value, height, parentHeight))


_EDGES = ('Left', 'Top', 'Right', 'Bottom')


class _EdgeAnimation(Animation):
    def _init_edges(self):
        self._from_types = [Animation.ABSOLUTE] * 4
        self._to_types = [Animation.ABSOLUTE] * 4
        self._from_values = [0.0] * 4
        self._to_values = [0.0] * 4

    def _read_edges(self, arguments, styleable, from_prefix, to_prefix):
        context = arguments[0]
        styled = _xml()._StyledAttributes(context.getResources(), context.getTheme(), arguments[1], styleable)
        for index, edge in enumerate(_EDGES):
            self._from_types[index], self._from_values[index] = _xml().description_of(styled.peek_value(from_prefix + edge), context)
            self._to_types[index], self._to_values[index] = _xml().description_of(styled.peek_value(to_prefix + edge), context)
        styled.recycle()

    def _resolved(self, types, values, width, height, parent_width, parent_height):
        sizes = (width, height, width, height)
        parents = (parent_width, parent_height, parent_width, parent_height)
        return [_to_int(self.resolveSize(types[index], values[index], sizes[index], parents[index])) for index in range(4)]


@java_class('android.view.animation.ClipRectAnimation')
class ClipRectAnimation(_EdgeAnimation):
    def __init__(self, *arguments):
        self.mFromRect = Rect()
        self.mToRect = Rect()
        self._init_edges()
        if len(arguments) == 2 and _is_context(arguments[0]):
            Animation.__init__(self, *arguments)
            self._read_edges(arguments, 'ClipRectAnimation', 'from', 'to')
            return
        Animation.__init__(self)
        if len(arguments) == 8:
            from_clip = Rect(*(_i(value) for value in arguments[:4]))
            to_clip = Rect(*(_i(value) for value in arguments[4:]))
        else:
            from_clip, to_clip = arguments
        if from_clip is None or to_clip is None:
            raise _exc('java.lang.RuntimeException', 'Expected non-null animation clip rects')
        self._from_values = [_f(from_clip.left), _f(from_clip.top), _f(from_clip.right), _f(from_clip.bottom)]
        self._to_values = [_f(to_clip.left), _f(to_clip.top), _f(to_clip.right), _f(to_clip.bottom)]

    def applyTransformation(self, it, tr):
        it = _f(it)
        first = self.mFromRect
        last = self.mToRect

        def lerp(start, end):
            return _i(start + _to_int(_f(_f(_i(end - start)) * it)))
        tr.setClipRect(lerp(first.left, last.left), lerp(first.top, last.top), lerp(first.right, last.right), lerp(first.bottom, last.bottom))

    def willChangeTransformationMatrix(self):
        return False

    def initialize(self, width, height, parentWidth, parentHeight):
        Animation.initialize(self, width, height, parentWidth, parentHeight)
        self.mFromRect.set(*self._resolved(self._from_types, self._from_values, width, height, parentWidth, parentHeight))
        self.mToRect.set(*self._resolved(self._to_types, self._to_values, width, height, parentWidth, parentHeight))


@java_class('android.view.animation.ExtendAnimation')
class ExtendAnimation(_EdgeAnimation):
    def __init__(self, *arguments):
        insets = Insets
        self.mFromInsets = insets.NONE
        self.mToInsets = insets.NONE
        self._init_edges()
        if len(arguments) == 2 and _is_context(arguments[0]):
            Animation.__init__(self, *arguments)
            self._read_edges(arguments, 'ExtendAnimation', 'fromExtend', 'toExtend')
            return
        Animation.__init__(self)
        if len(arguments) == 8:
            values = [_i(value) for value in arguments]
            from_insets = insets.of(-values[0], -values[1], -values[2], -values[3])
            to_insets = insets.of(-values[4], -values[5], -values[6], -values[7])
        else:
            from_insets, to_insets = arguments
        if from_insets is None or to_insets is None:
            raise _exc('java.lang.RuntimeException', 'Expected non-null animation outsets')
        self._from_values = [_f(-from_insets.left), _f(-from_insets.top), _f(-from_insets.right), _f(-from_insets.bottom)]
        self._to_values = [_f(-to_insets.left), _f(-to_insets.top), _f(-to_insets.right), _f(-to_insets.bottom)]

    def applyTransformation(self, it, tr):
        it = _f(it)
        first = self.mFromInsets
        last = self.mToInsets

        def lerp(start, end):
            return _i(start + _to_int(_f(_f(_i(end - start)) * it)))
        tr.setInsets(lerp(first.left, last.left), lerp(first.top, last.top), lerp(first.right, last.right), lerp(first.bottom, last.bottom))

    def willChangeTransformationMatrix(self):
        return False

    def hasExtension(self):
        return self.mFromInsets.left < 0 or self.mFromInsets.top < 0 or self.mFromInsets.right < 0 or self.mFromInsets.bottom < 0

    def initialize(self, width, height, parentWidth, parentHeight):
        Animation.initialize(self, width, height, parentWidth, parentHeight)
        insets = Insets
        first = self._resolved(self._from_types, self._from_values, width, height, parentWidth, parentHeight)
        last = self._resolved(self._to_types, self._to_values, width, height, parentWidth, parentHeight)
        self.mFromInsets = insets.min(insets.of(*(-value for value in first)), insets.NONE)
        self.mToInsets = insets.min(insets.of(*(-value for value in last)), insets.NONE)


_FILL_AFTER_MASK = 0x1
_FILL_BEFORE_MASK = 0x2
_REPEAT_MODE_MASK = 0x4
_START_OFFSET_MASK = 0x8
_SHARE_INTERPOLATOR_MASK = 0x10
_DURATION_MASK = 0x20
_MORPH_MATRIX_MASK = 0x40
_CHANGE_BOUNDS_MASK = 0x80


@java_class('android.view.animation.AnimationSet')
class AnimationSet(Animation):
    def __init__(self, *arguments):
        self._flags = 0
        self._last_end = 0
        self._stored_offsets = None
        Animation.__init__(self, *(arguments if len(arguments) == 2 else ()))
        self._flags = 0
        self._dirty = False
        self._has_alpha = False
        self._animations = jcollections.ArrayList()
        self._temp_transformation = Transformation()
        if len(arguments) == 2:
            context = arguments[0]
            styled = _xml()._StyledAttributes(context.getResources(), context.getTheme(), arguments[1], 'AnimationSet')
            self._set_flag(_SHARE_INTERPOLATOR_MASK, styled.get_boolean('shareInterpolator', True))
            self._init()
            if context.getApplicationInfo().targetSdkVersion >= 14:
                if styled.has_value('duration'):
                    self._flags |= _DURATION_MASK
                if styled.has_value('fillBefore'):
                    self._flags |= _FILL_BEFORE_MASK
                if styled.has_value('fillAfter'):
                    self._flags |= _FILL_AFTER_MASK
                if styled.has_value('repeatMode'):
                    self._flags |= _REPEAT_MODE_MASK
                if styled.has_value('startOffset'):
                    self._flags |= _START_OFFSET_MASK
            styled.recycle()
            return
        self._set_flag(_SHARE_INTERPOLATOR_MASK, bool(arguments[0]))
        self._init()

    def clone(self):
        clone = Animation.clone(self)
        clone._temp_transformation = Transformation()
        clone._animations = jcollections.ArrayList()
        for index in range(self._animations.size()):
            clone._animations.add(self._animations.get(index).clone())
        return clone

    def _set_flag(self, mask, value):
        if value:
            self._flags |= mask
        else:
            self._flags &= ~mask

    def _init(self):
        self._start_time = 0

    def setFillAfter(self, fillAfter):
        self._flags |= _FILL_AFTER_MASK
        Animation.setFillAfter(self, fillAfter)

    def setFillBefore(self, fillBefore):
        self._flags |= _FILL_BEFORE_MASK
        Animation.setFillBefore(self, fillBefore)

    def setRepeatMode(self, repeatMode):
        self._flags |= _REPEAT_MODE_MASK
        Animation.setRepeatMode(self, repeatMode)

    def setStartOffset(self, startOffset):
        self._flags |= _START_OFFSET_MASK
        Animation.setStartOffset(self, startOffset)

    def hasAlpha(self):
        if self._dirty:
            self._dirty = self._has_alpha = False
            for index in range(self._animations.size()):
                if self._animations.get(index).hasAlpha():
                    self._has_alpha = True
                    break
        return self._has_alpha

    def setDuration(self, durationMillis):
        self._flags |= _DURATION_MASK
        Animation.setDuration(self, durationMillis)
        self._last_end = self._start_offset + self._duration

    def addAnimation(self, a):
        self._animations.add(a)
        if (self._flags & _MORPH_MATRIX_MASK) == 0 and a.willChangeTransformationMatrix():
            self._flags |= _MORPH_MATRIX_MASK
        if (self._flags & _CHANGE_BOUNDS_MASK) == 0 and a.willChangeBounds():
            self._flags |= _CHANGE_BOUNDS_MASK
        if (self._flags & _DURATION_MASK) == _DURATION_MASK:
            self._last_end = self._start_offset + self._duration
        elif self._animations.size() == 1:
            self._duration = a.getStartOffset() + a.getDuration()
            self._last_end = self._start_offset + self._duration
        else:
            self._last_end = max(self._last_end, self._start_offset + a.getStartOffset() + a.getDuration())
            self._duration = self._last_end - self._start_offset
        self._dirty = True

    def setStartTime(self, startTimeMillis):
        Animation.setStartTime(self, startTimeMillis)
        for index in range(self._animations.size()):
            self._animations.get(index).setStartTime(startTimeMillis)

    def getStartTime(self):
        start_time = _LONG_MAX
        for index in range(self._animations.size()):
            start_time = min(start_time, self._animations.get(index).getStartTime())
        return start_time

    def restrictDuration(self, durationMillis):
        Animation.restrictDuration(self, durationMillis)
        for index in range(self._animations.size()):
            self._animations.get(index).restrictDuration(durationMillis)

    def getDuration(self):
        if (self._flags & _DURATION_MASK) == _DURATION_MASK:
            return self._duration
        duration = 0
        for index in range(self._animations.size()):
            duration = max(duration, self._animations.get(index).getDuration())
        return duration

    def computeDurationHint(self):
        duration = 0
        for index in range(self._animations.size() - 1, -1, -1):
            hint = self._animations.get(index).computeDurationHint()
            if hint > duration:
                duration = hint
        return duration

    def initializeInvalidateRegion(self, left, top, right, bottom):
        region = self._previous_region
        region.set(left, top, right, bottom)
        region.inset(-1.0, -1.0)
        if self._fill_before:
            temp = self._temp_transformation
            previous = self._previous_transformation
            for index in range(self._animations.size() - 1, -1, -1):
                a = self._animations.get(index)
                if not a.isFillEnabled() or a.getFillBefore() or a.getStartOffset() == 0:
                    temp.clear()
                    interpolator = a._interpolator
                    a.applyTransformation(Float32(_interpolate(interpolator, 0.0)) if interpolator is not None else Float32(0.0), temp)
                    previous.compose(temp)

    def getTransformationAt(self, interpolatedTime, t):
        temp = self._temp_transformation
        for index in range(self._animations.size() - 1, -1, -1):
            a = self._animations.get(index)
            temp.clear()
            a.getTransformationAt(interpolatedTime, t)
            t.compose(temp)

    def getTransformation(self, currentTime, t, *scale):
        if scale:
            return Animation.getTransformation(self, currentTime, t, *scale)
        temp = self._temp_transformation
        more = False
        started = False
        ended = True
        t.clear()
        for index in range(self._animations.size() - 1, -1, -1):
            a = self._animations.get(index)
            temp.clear()
            more = a.getTransformation(currentTime, temp, self.getScaleFactor()) or more
            t.compose(temp)
            started = started or a.hasStarted()
            ended = a.hasEnded() and ended
        if started and not self._started:
            self._dispatch_animation_start()
            self._started = True
        if ended != self._ended:
            self._dispatch_animation_end()
            self._ended = ended
        return more

    def scaleCurrentDuration(self, scale):
        for index in range(self._animations.size()):
            self._animations.get(index).scaleCurrentDuration(scale)

    def initialize(self, width, height, parentWidth, parentHeight):
        Animation.initialize(self, width, height, parentWidth, parentHeight)
        duration_set = (self._flags & _DURATION_MASK) == _DURATION_MASK
        fill_after_set = (self._flags & _FILL_AFTER_MASK) == _FILL_AFTER_MASK
        fill_before_set = (self._flags & _FILL_BEFORE_MASK) == _FILL_BEFORE_MASK
        repeat_mode_set = (self._flags & _REPEAT_MODE_MASK) == _REPEAT_MODE_MASK
        share_interpolator = (self._flags & _SHARE_INTERPOLATOR_MASK) == _SHARE_INTERPOLATOR_MASK
        start_offset_set = (self._flags & _START_OFFSET_MASK) == _START_OFFSET_MASK
        if share_interpolator:
            self.ensureInterpolator()
        children = self._animations
        count = children.size()
        duration = self._duration
        fill_after = self._fill_after
        fill_before = self._fill_before
        repeat_mode = self._repeat_mode
        interpolator = self._interpolator
        start_offset = self._start_offset
        stored_offsets = self._stored_offsets
        if start_offset_set:
            if stored_offsets is None or len(stored_offsets) != count:
                stored_offsets = self._stored_offsets = [0] * count
        elif stored_offsets is not None:
            stored_offsets = self._stored_offsets = None
        for index in range(count):
            a = children.get(index)
            if duration_set:
                a.setDuration(duration)
            if fill_after_set:
                a.setFillAfter(fill_after)
            if fill_before_set:
                a.setFillBefore(fill_before)
            if repeat_mode_set:
                a.setRepeatMode(repeat_mode)
            if share_interpolator:
                a.setInterpolator(interpolator)
            if start_offset_set:
                offset = a.getStartOffset()
                a.setStartOffset(offset + start_offset)
                stored_offsets[index] = offset
            a.initialize(width, height, parentWidth, parentHeight)

    def reset(self):
        Animation.reset(self)
        self._restore_children_start_offset()

    def _restore_children_start_offset(self):
        offsets = self._stored_offsets
        if offsets is None:
            return
        for index in range(self._animations.size()):
            self._animations.get(index).setStartOffset(offsets[index])

    def getAnimations(self):
        return self._animations

    def willChangeTransformationMatrix(self):
        return (self._flags & _MORPH_MATRIX_MASK) == _MORPH_MATRIX_MASK

    def willChangeBounds(self):
        return (self._flags & _CHANGE_BOUNDS_MASK) == _CHANGE_BOUNDS_MASK

    def hasExtension(self):
        for index in range(self._animations.size()):
            if self._animations.get(index).hasExtension():
                return True
        return False


@java_class('android.view.animation.LayoutAnimationController')
class LayoutAnimationController(JavaObject):
    ORDER_NORMAL = 0
    ORDER_REVERSE = 1
    ORDER_RANDOM = 2

    def __init__(self, *arguments):
        self.mAnimation = None
        self.mRandomizer = None
        self.mInterpolator = None
        self._delay = 0.0
        self._order = LayoutAnimationController.ORDER_NORMAL
        self._duration = 0
        self._max_delay = 0
        if len(arguments) == 2 and _is_context(arguments[0]):
            context = arguments[0]
            styled = _xml()._StyledAttributes(context.getResources(), context.getTheme(), arguments[1], 'LayoutAnimation')
            self._delay = _xml().description_of(styled.peek_value('delay'), context)[1]
            self._order = styled.get_int('animationOrder', LayoutAnimationController.ORDER_NORMAL)
            resource = styled.get_resource_id('animation', 0)
            if resource > 0:
                self.setAnimation(context, resource)
            resource = styled.get_resource_id('interpolator', 0)
            if resource > 0:
                self.setInterpolator(context, resource)
            styled.recycle()
            return
        self._delay = _f(arguments[1]) if len(arguments) == 2 else 0.5
        self.setAnimation(arguments[0])

    def getOrder(self):
        return self._order

    def setOrder(self, order):
        self._order = _i(order)

    def setAnimation(self, *arguments):
        if len(arguments) == 2:
            self.setAnimation(AnimationUtils.loadAnimation(arguments[0], arguments[1]))
            return
        self.mAnimation = arguments[0]
        self.mAnimation.setFillBefore(True)

    def getAnimation(self):
        return self.mAnimation

    def setInterpolator(self, *arguments):
        if len(arguments) == 2:
            self.setInterpolator(AnimationUtils.loadInterpolator(arguments[0], arguments[1]))
            return
        self.mInterpolator = arguments[0]

    def getInterpolator(self):
        return self.mInterpolator

    def getDelay(self):
        return Float32(self._delay)

    def setDelay(self, delay):
        self._delay = _f(delay)

    def willOverlap(self):
        return self._delay < 1.0

    def start(self):
        self._duration = self.mAnimation.getDuration()
        self._max_delay = _LONG_MIN
        self.mAnimation.setStartTime(-1)

    def getAnimationForView(self, view):
        delay = self.getDelayForView(view) + self.mAnimation.getStartOffset()
        self._max_delay = max(self._max_delay, delay)
        animation = self.mAnimation.clone()
        animation.setStartOffset(delay)
        return animation

    def isDone(self):
        return AnimationUtils.currentAnimationTimeMillis() > self.mAnimation.getStartTime() + self._max_delay + self._duration

    def _random(self):
        if self.mRandomizer is None:
            self.mRandomizer = jvm.python_class('java.util.Random')()
        return self.mRandomizer

    def getDelayForView(self, view):
        params = view.getLayoutParams().layoutAnimationParameters
        if params is None:
            return 0
        delay = _f(self._delay * _f(self.mAnimation.getDuration()))
        view_delay = _to_long(_f(_f(self.getTransformedIndex(params)) * delay))
        total_delay = _f(delay * _f(params.count))
        if self.mInterpolator is None:
            self.mInterpolator = LinearInterpolator()
        normalized = _f(_f(view_delay) / total_delay) if total_delay != 0 else (math.nan if view_delay == 0 else math.copysign(math.inf, view_delay))
        normalized = _interpolate(self.mInterpolator, normalized)
        return _to_long(_f(normalized * total_delay))

    def getTransformedIndex(self, params):
        order = self.getOrder()
        if order == LayoutAnimationController.ORDER_REVERSE:
            return params.count - 1 - params.index
        if order == LayoutAnimationController.ORDER_RANDOM:
            return _to_int(_f(_f(params.count) * _f(self._random().nextFloat())))
        return params.index

    @java_class('android.view.animation.LayoutAnimationController$AnimationParameters')
    class AnimationParameters(JavaObject):
        def __init__(self):
            self.count = 0
            self.index = 0


@java_class('android.view.animation.GridLayoutAnimationController')
class GridLayoutAnimationController(LayoutAnimationController):
    DIRECTION_LEFT_TO_RIGHT = 0x0
    DIRECTION_RIGHT_TO_LEFT = 0x1
    DIRECTION_TOP_TO_BOTTOM = 0x0
    DIRECTION_BOTTOM_TO_TOP = 0x2
    DIRECTION_HORIZONTAL_MASK = 0x1
    DIRECTION_VERTICAL_MASK = 0x2
    PRIORITY_NONE = 0
    PRIORITY_COLUMN = 1
    PRIORITY_ROW = 2

    def __init__(self, *arguments):
        self._direction = 0
        self._direction_priority = GridLayoutAnimationController.PRIORITY_NONE
        if len(arguments) == 2 and _is_context(arguments[0]):
            LayoutAnimationController.__init__(self, *arguments)
            context = arguments[0]
            styled = _xml()._StyledAttributes(context.getResources(), context.getTheme(), arguments[1], 'GridLayoutAnimation')
            self._column_delay = _xml().description_of(styled.peek_value('columnDelay'), context)[1]
            self._row_delay = _xml().description_of(styled.peek_value('rowDelay'), context)[1]
            self._direction = styled.get_int('direction', GridLayoutAnimationController.DIRECTION_LEFT_TO_RIGHT | GridLayoutAnimationController.DIRECTION_TOP_TO_BOTTOM)
            self._direction_priority = styled.get_int('directionPriority', GridLayoutAnimationController.PRIORITY_NONE)
            styled.recycle()
            return
        LayoutAnimationController.__init__(self, arguments[0])
        if len(arguments) == 3:
            self._column_delay = _f(arguments[1])
            self._row_delay = _f(arguments[2])
        else:
            self._column_delay = 0.5
            self._row_delay = 0.5

    def getColumnDelay(self):
        return Float32(self._column_delay)

    def setColumnDelay(self, columnDelay):
        self._column_delay = _f(columnDelay)

    def getRowDelay(self):
        return Float32(self._row_delay)

    def setRowDelay(self, rowDelay):
        self._row_delay = _f(rowDelay)

    def getDirection(self):
        return self._direction

    def setDirection(self, direction):
        self._direction = _i(direction)

    def getDirectionPriority(self):
        return self._direction_priority

    def setDirectionPriority(self, directionPriority):
        self._direction_priority = _i(directionPriority)

    def willOverlap(self):
        return self._column_delay < 1.0 or self._row_delay < 1.0

    def getDelayForView(self, view):
        params = view.getLayoutParams().layoutAnimationParameters
        if params is None:
            return 0
        column = self._transformed_column_index(params)
        row = self._transformed_row_index(params)
        rows = params.rowsCount
        columns = params.columnsCount
        duration = self.mAnimation.getDuration()
        column_delay = _f(self._column_delay * _f(duration))
        row_delay = _f(self._row_delay * _f(duration))
        if self.mInterpolator is None:
            self.mInterpolator = LinearInterpolator()
        priority = self._direction_priority
        if priority == GridLayoutAnimationController.PRIORITY_COLUMN:
            view_delay = _to_long(_f(_f(row * row_delay) + _f(_f(_i(column * rows)) * row_delay)))
            total_delay = _f(_f(rows * row_delay) + _f(_f(_i(columns * rows)) * row_delay))
        elif priority == GridLayoutAnimationController.PRIORITY_ROW:
            view_delay = _to_long(_f(_f(column * column_delay) + _f(_f(_i(row * columns)) * column_delay)))
            total_delay = _f(_f(columns * column_delay) + _f(_f(_i(rows * columns)) * column_delay))
        else:
            view_delay = _to_long(_f(_f(column * column_delay) + _f(row * row_delay)))
            total_delay = _f(_f(columns * column_delay) + _f(rows * row_delay))
        normalized = _f(_f(view_delay) / total_delay) if total_delay != 0 else (math.nan if view_delay == 0 else math.copysign(math.inf, view_delay))
        normalized = _interpolate(self.mInterpolator, normalized)
        return _to_long(_f(normalized * total_delay))

    def _transformed_column_index(self, params):
        order = self.getOrder()
        if order == LayoutAnimationController.ORDER_REVERSE:
            index = params.columnsCount - 1 - params.column
        elif order == LayoutAnimationController.ORDER_RANDOM:
            index = _to_int(_f(_f(params.columnsCount) * _f(self._random().nextFloat())))
        else:
            index = params.column
        if (self._direction & GridLayoutAnimationController.DIRECTION_HORIZONTAL_MASK) == GridLayoutAnimationController.DIRECTION_RIGHT_TO_LEFT:
            index = params.columnsCount - 1 - index
        return index

    def _transformed_row_index(self, params):
        order = self.getOrder()
        if order == LayoutAnimationController.ORDER_REVERSE:
            index = params.rowsCount - 1 - params.row
        elif order == LayoutAnimationController.ORDER_RANDOM:
            index = _to_int(_f(_f(params.rowsCount) * _f(self._random().nextFloat())))
        else:
            index = params.row
        if (self._direction & GridLayoutAnimationController.DIRECTION_VERTICAL_MASK) == GridLayoutAnimationController.DIRECTION_BOTTOM_TO_TOP:
            index = params.rowsCount - 1 - index
        return index

    @java_class('android.view.animation.GridLayoutAnimationController$AnimationParameters')
    class AnimationParameters(LayoutAnimationController.AnimationParameters):
        def __init__(self):
            LayoutAnimationController.AnimationParameters.__init__(self)
            self.column = 0
            self.row = 0
            self.columnsCount = 0
            self.rowsCount = 0
