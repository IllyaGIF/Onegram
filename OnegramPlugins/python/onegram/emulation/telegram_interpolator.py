from onegram.emulation.android_animation_values import _exc, _f, _F, _fdiv
from onegram.emulation.android_graphics_rect import PointF
from onegram.emulation.android_view_animation import Interpolator, PathInterpolator
from onegram.emulation.androidx_path_parser import PathParser
from onegram.jvm import java_class


@java_class('org.telegram.ui.Components.CubicBezierInterpolator')
class CubicBezierInterpolator(Interpolator):
    def __init__(self, *arguments):
        if len(arguments) == 4:
            arguments = (PointF(_f(arguments[0]), _f(arguments[1])), PointF(_f(arguments[2]), _f(arguments[3])))
        start, end = arguments
        if start.x < 0 or start.x > 1:
            raise _exc('java.lang.IllegalArgumentException', 'startX value must be in the range [0, 1]')
        if end.x < 0 or end.x > 1:
            raise _exc('java.lang.IllegalArgumentException', 'endX value must be in the range [0, 1]')
        self.a = PointF()
        self.b = PointF()
        self.c = PointF()
        self.start = start
        self.end = end

    def getInterpolation(self, time):
        return _F(self.getBezierCoordinateY(self.getXForTime(_f(time))))

    def getBezierCoordinateY(self, time):
        time = _f(time)
        start_y = _f(self.start.y)
        self.c.y = _f(3 * start_y)
        self.b.y = _f(_f(3 * _f(_f(self.end.y) - start_y)) - _f(self.c.y))
        self.a.y = _f(_f(1 - _f(self.c.y)) - _f(self.b.y))
        return _F(time * _f(_f(self.c.y) + _f(time * _f(_f(self.b.y) + _f(time * _f(self.a.y))))))

    def getXForTime(self, time):
        time = _f(time)
        x = time
        for _iteration in range(1, 14):
            z = _f(_f(self._bezier_coordinate_x(x)) - time)
            if abs(z) < 1e-3:
                break
            x = _f(x - _fdiv(z, self._x_derivative(x)))
        return _F(x)

    def _x_derivative(self, t):
        return _f(_f(self.c.x) + _f(t * _f(_f(2 * _f(self.b.x)) + _f(_f(3 * _f(self.a.x)) * t))))

    def _bezier_coordinate_x(self, time):
        start_x = _f(self.start.x)
        self.c.x = _f(3 * start_x)
        self.b.x = _f(_f(3 * _f(_f(self.end.x) - start_x)) - _f(self.c.x))
        self.a.x = _f(_f(1 - _f(self.c.x)) - _f(self.b.x))
        return _f(time * _f(_f(self.c.x) + _f(time * _f(_f(self.b.x) + _f(time * _f(self.a.x))))))


CubicBezierInterpolator.DEFAULT = CubicBezierInterpolator(0.25, 0.1, 0.25, 1)
CubicBezierInterpolator.EASE_OUT = CubicBezierInterpolator(0, 0, .58, 1)
CubicBezierInterpolator.EASE_OUT_QUINT = CubicBezierInterpolator(.23, 1, .32, 1)
CubicBezierInterpolator.EASE_IN = CubicBezierInterpolator(.42, 0, 1, 1)
CubicBezierInterpolator.EASE_BOTH = CubicBezierInterpolator(.42, 0, .58, 1)
CubicBezierInterpolator.EASE_OUT_BACK = CubicBezierInterpolator(.34, 1.56, .64, 1)
CubicBezierInterpolator.Emphasized = PathInterpolator(PathParser.createPathFromPathData(
    'M 0,0 C 0.05, 0, 0.133333, 0.06, 0.166666, 0.4 C 0.208333, 0.82, 0.25, 1, 1, 1'))
CubicBezierInterpolator.EmphasizedDecelerate = PathInterpolator(0.05, 0.7, 0.1, 1.0)
CubicBezierInterpolator.EmphasizedAccelerate = PathInterpolator(0.3, 0.0, 0.8, 0.15)
CubicBezierInterpolator.StandardDecelerate = PathInterpolator(0.0, 0.0, 0.0, 1.0)
