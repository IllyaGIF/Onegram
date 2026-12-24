import bisect
import math
import struct
from array import array

from onegram import jcollections, jvm
from onegram.jvm import JavaObject, java_class
from onegram.emulation.java_lang_core import Enum, Float32, float_string

_FLOAT = struct.Struct('<f')
_UINT = struct.Struct('<I')


def _f32(value):
    try:
        return _FLOAT.unpack(_FLOAT.pack(value))[0]
    except OverflowError:
        return math.copysign(math.inf, value)


def _next_toward_zero(value):
    if value == 0.0 or value != value or math.isinf(value):
        return value
    bits = _UINT.unpack(_FLOAT.pack(value))[0]
    return _FLOAT.unpack(_UINT.pack(bits - 1))[0]


_NEARLY_ZERO = 1.0 / 4096
_ROOT2_OVER2 = _f32(0.707106781)
_PI_OVER_180 = _f32(_f32(3.14159265) / 180.0)
_MAX_T = 0x3FFFFFFF
_T_SCALE = 1.0 / 1073741824.0
_CONIC_TOLERANCE = 0.25
_OP_TOLERANCE = 0.02
_SCAN_TOLERANCE = 0.0625
_MAX_CONIC_POW2 = 5

_MOVE, _LINE, _QUAD, _CONIC, _CUBIC, _CLOSE, _DONE = range(7)
_VERB_POINTS = (1, 1, 2, 2, 3, 0)


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _npe(message=None):
    return _exc('java.lang.NullPointerException', message)


def _aioobe(message=None):
    return _exc('java.lang.ArrayIndexOutOfBoundsException', message)


def _finite(*values):
    return all(math.isfinite(value) for value in values)


def _div(numerator, denominator):
    try:
        return numerator / denominator
    except ZeroDivisionError:
        if numerator != numerator or numerator == 0:
            return math.nan
        return math.copysign(math.inf, numerator) * math.copysign(1.0, denominator)


def _round_int(value):
    return int(math.floor(value + 0.5))


def _radians(degrees):
    return _f32(degrees * _PI_OVER_180)


def _sin_snap(radians):
    value = _f32(math.sin(radians))
    return 0.0 if abs(value) <= _NEARLY_ZERO else value


def _cos_snap(radians):
    value = _f32(math.cos(radians))
    return 0.0 if abs(value) <= _NEARLY_ZERO else value


def _set_length(x, y, length):
    magnitude = math.sqrt(x * x + y * y)
    scale = _div(length, magnitude)
    x = _f32(x * scale)
    y = _f32(y * scale)
    if not _finite(x, y) or (x == 0 and y == 0):
        return 0.0, 0.0, False
    return x, y, True


def _normalize(x, y):
    return _set_length(x, y, 1.0)[:2]


def _distance(a, b):
    return _f32(math.hypot(b[0] - a[0], b[1] - a[1]))


def _lerp(a, b, t):
    return a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t


def _enumerate(cls, names):
    constants = []
    for ordinal, name in enumerate(names):
        constant = cls.__new__(cls)
        Enum.__init__(constant, name, ordinal)
        setattr(cls, name, constant)
        constants.append(constant)
    frozen = tuple(constants)

    def values():
        return jvm.array_type(cls.__javaclass__)(list(frozen))

    def value_of(*arguments):
        if len(arguments) == 2:
            return Enum.valueOf(arguments[0], arguments[1])
        name = arguments[0]
        if name is None:
            raise _npe('Name is null')
        for constant in frozen:
            if constant._enum_name == name:
                return constant
        raise _exc('java.lang.IllegalArgumentException', 'No enum constant %s.%s' % (cls.__javaname__.replace('$', '.'), name))

    cls.values = staticmethod(values)
    cls.valueOf = staticmethod(value_of)
    cls._constants = frozen


def _rect_of(rect):
    if rect is None:
        raise _npe()
    return _f32(rect.left), _f32(rect.top), _f32(rect.right), _f32(rect.bottom)


def _store_rect(target, left, top, right, bottom):
    target.left = left
    target.top = top
    target.right = right
    target.bottom = bottom


def _rect_is_empty(left, top, right, bottom):
    return not (left < right and top < bottom)


def _bounds_of(points):
    if not points:
        return 0.0, 0.0, 0.0, 0.0
    xs = [point[0] for point in points]
    ys = [point[1] for point in points]
    if not _finite(*xs) or not _finite(*ys):
        return 0.0, 0.0, 0.0, 0.0
    return min(xs), min(ys), max(xs), max(ys)


def _ordinal(value):
    if value is None:
        raise _npe()
    return value.ordinal()


_SCALE_X, _SKEW_X, _TRANS_X, _SKEW_Y, _SCALE_Y, _TRANS_Y, _PERSP_0, _PERSP_1, _PERSP_2 = range(9)
_TRANSLATE_MASK = 0x01
_SCALE_MASK = 0x02
_AFFINE_MASK = 0x04
_PERSPECTIVE_MASK = 0x08
_RECT_STAYS_RECT_MASK = 0x10
_UNKNOWN_MASK = 0x80
_IDENTITY = (1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0)


def _compute_type_mask(m):
    if m[_PERSP_0] != 0 or m[_PERSP_1] != 0 or m[_PERSP_2] != 1:
        return _TRANSLATE_MASK | _SCALE_MASK | _AFFINE_MASK | _PERSPECTIVE_MASK
    mask = 0
    if m[_TRANS_X] != 0 or m[_TRANS_Y] != 0:
        mask |= _TRANSLATE_MASK
    m00, m01, m10, m11 = m[_SCALE_X], m[_SKEW_X], m[_SKEW_Y], m[_SCALE_Y]
    if m01 != 0 or m10 != 0:
        mask |= _AFFINE_MASK | _SCALE_MASK
        if m00 == 0 and m11 == 0 and m01 != 0 and m10 != 0:
            mask |= _RECT_STAYS_RECT_MASK
    else:
        if m00 != 1 or m11 != 1:
            mask |= _SCALE_MASK
        if m00 != 0 and m11 != 0:
            mask |= _RECT_STAYS_RECT_MASK
    return mask


def _check_point_arrays(source, source_index, destination, destination_index, count):
    source_stop = source_index + (count << 1)
    destination_stop = destination_index + (count << 1)
    if min(count, source_index, destination_index, source_stop, destination_stop) < 0 or source_stop > len(source) or destination_stop > len(destination):
        raise _aioobe()


def _check_for_zero(value):
    return value * value == 0


def _poly2(points):
    (x0, y0), (x1, y1) = points[0], points[1]
    return (y1 - y0, x1 - x0, x0, x0 - x1, y1 - y0, y0, 0.0, 0.0, 1.0)


def _poly3(points):
    (x0, y0), (x1, y1), (x2, y2) = points[0], points[1], points[2]
    return (x2 - x0, x1 - x0, x0, y2 - y0, y1 - y0, y0, 0.0, 0.0, 1.0)


def _magnitude_greater(a, b):
    if a > 0:
        return a > b if b > 0 else a > -b
    return -a > b if b > 0 else a < b


def _poly4(points):
    f = _f32
    x0 = f(points[2][0] - points[0][0])
    y0 = f(points[2][1] - points[0][1])
    x1 = f(points[2][0] - points[1][0])
    y1 = f(points[2][1] - points[1][1])
    x2 = f(points[2][0] - points[3][0])
    y2 = f(points[2][1] - points[3][1])
    if _magnitude_greater(x2, y2):
        denominator = f(f(_div(f(x1 * y2), x2)) - y1)
        if _check_for_zero(denominator):
            return None
        a1 = f(_div(f(f(_div(f(f(x0 - x1) * y2), x2)) - y0 + y1), denominator))
    else:
        denominator = f(x1 - f(_div(f(y1 * x2), y2)))
        if _check_for_zero(denominator):
            return None
        a1 = f(_div(f(x0 - x1 - f(_div(f(f(y0 - y1) * x2), y2))), denominator))
    if _magnitude_greater(x1, y1):
        denominator = f(y2 - f(_div(f(x2 * y1), x1)))
        if _check_for_zero(denominator):
            return None
        a2 = f(_div(f(y0 - y2 - f(_div(f(f(x0 - x2) * y1), x1))), denominator))
    else:
        denominator = f(f(_div(f(y2 * x1), y1)) - x2)
        if _check_for_zero(denominator):
            return None
        a2 = f(_div(f(f(_div(f(f(y0 - y2) * x1), y1)) - x0 + x2), denominator))
    p0, p1, p3 = points[0], points[1], points[3]
    return (f(f(a2 * p3[0]) + p3[0] - p0[0]), f(f(a1 * p1[0]) + p1[0] - p0[0]), p0[0],
            f(f(a2 * p3[1]) + p3[1] - p0[1]), f(f(a1 * p1[1]) + p1[1] - p0[1]), p0[1],
            a2, a1, 1.0)


@java_class('android.graphics.Matrix')
class Matrix(JavaObject):
    MSCALE_X = 0
    MSKEW_X = 1
    MTRANS_X = 2
    MSKEW_Y = 3
    MSCALE_Y = 4
    MTRANS_Y = 5
    MPERSP_0 = 6
    MPERSP_1 = 7
    MPERSP_2 = 8

    class ScaleToFit(Enum):
        __javaname__ = 'android.graphics.Matrix$ScaleToFit'

    def __init__(self, source=None):
        if source is None:
            self._m = array('f', _IDENTITY)
            self._mask = _RECT_STAYS_RECT_MASK
        else:
            self._m = array('f', source._m)
            self._mask = source._mask

    def _edit(self):
        return self

    def _load(self, values, mask):
        self._m = array('f', values)
        self._mask = mask

    def _copy(self, other):
        self._m = array('f', other._m)
        self._mask = other._mask

    def _type(self):
        if self._mask & _UNKNOWN_MASK:
            self._mask = _compute_type_mask(self._m)
        return self._mask & 0x0F

    def _has_perspective(self):
        return bool(self._type() & _PERSPECTIVE_MASK)

    def _is_trivially_identity(self):
        return not self._mask & _UNKNOWN_MASK and self._mask & 0x0F == 0

    def _rect_stays_rect(self):
        if self._mask & _UNKNOWN_MASK:
            self._mask = _compute_type_mask(self._m)
        return bool(self._mask & _RECT_STAYS_RECT_MASK)

    def _reset(self):
        self._load(_IDENTITY, _RECT_STAYS_RECT_MASK)

    def _scale_translate(self, sx, sy, tx, ty):
        self._m = array('f', (sx, 0.0, tx, 0.0, sy, ty, 0.0, 0.0, 1.0))
        sx, sy, tx, ty = self._m[_SCALE_X], self._m[_SCALE_Y], self._m[_TRANS_X], self._m[_TRANS_Y]
        mask = 0
        if sx != 1 or sy != 1:
            mask |= _SCALE_MASK
        if tx != 0 or ty != 0:
            mask |= _TRANSLATE_MASK
        if sx != 0 and sy != 0:
            mask |= _RECT_STAYS_RECT_MASK
        self._mask = mask

    def _set_translate(self, dx, dy):
        if dx != 0 or dy != 0:
            self._load((1.0, 0.0, dx, 0.0, 1.0, dy, 0.0, 0.0, 1.0), _TRANSLATE_MASK | _RECT_STAYS_RECT_MASK)
        else:
            self._reset()

    def _set_scale(self, sx, sy, px=None, py=None):
        if sx == 1 and sy == 1:
            self._reset()
        elif px is None:
            self._load((sx, 0.0, 0.0, 0.0, sy, 0.0, 0.0, 0.0, 1.0), _SCALE_MASK | _RECT_STAYS_RECT_MASK)
        else:
            self._scale_translate(sx, sy, _f32(px - _f32(sx * px)), _f32(py - _f32(sy * py)))

    def _set_sin_cos(self, sine, cosine, px=None, py=None):
        if px is None:
            translate_x = translate_y = 0.0
        else:
            one_minus_cos = _f32(1 - cosine)
            translate_x = sine * py + one_minus_cos * px
            translate_y = -sine * px + one_minus_cos * py
        self._load((cosine, -sine, translate_x, sine, cosine, translate_y, 0.0, 0.0, 1.0), _UNKNOWN_MASK)

    def _set_rotate(self, degrees, px=None, py=None):
        radians = _radians(degrees)
        self._set_sin_cos(_sin_snap(radians), _cos_snap(radians), px, py)

    def _set_skew(self, kx, ky, px=None, py=None):
        if px is None:
            translate_x = translate_y = 0.0
        else:
            translate_x, translate_y = -kx * py, -ky * px
        self._load((1.0, kx, translate_x, ky, 1.0, translate_y, 0.0, 0.0, 1.0), _UNKNOWN_MASK)

    def _set_concat(self, a, b):
        a_type = a._type()
        b_type = b._type()
        if a._is_trivially_identity():
            self._copy(b)
        elif b._is_trivially_identity():
            self._copy(a)
        elif not (a_type | b_type) & ~(_SCALE_MASK | _TRANSLATE_MASK):
            p, q = a._m, b._m
            self._scale_translate(p[_SCALE_X] * q[_SCALE_X], p[_SCALE_Y] * q[_SCALE_Y],
                                  _f32(p[_SCALE_X] * q[_TRANS_X]) + p[_TRANS_X], _f32(p[_SCALE_Y] * q[_TRANS_Y]) + p[_TRANS_Y])
        else:
            p, q = list(a._m), list(b._m)
            if (a_type | b_type) & _PERSPECTIVE_MASK:
                values = [_f32(_f32(_f32(p[row] * q[column]) + _f32(p[row + 1] * q[column + 3])) + _f32(p[row + 2] * q[column + 6]))
                          for row in (0, 3, 6) for column in (0, 1, 2)]
            else:
                values = [p[0] * q[0] + p[1] * q[3], p[0] * q[1] + p[1] * q[4], _f32(p[0] * q[2] + p[1] * q[5]) + p[2],
                          p[3] * q[0] + p[4] * q[3], p[3] * q[1] + p[4] * q[4], _f32(p[3] * q[2] + p[4] * q[5]) + p[5],
                          0.0, 0.0, 1.0]
            self._load(values, _UNKNOWN_MASK)

    def _pre_concat(self, other):
        if other._type() != 0:
            self._set_concat(self, other)

    def _post_concat(self, other):
        if other._type() != 0:
            self._set_concat(other, self)

    def _update_translate_mask(self):
        if self._m[_TRANS_X] != 0 or self._m[_TRANS_Y] != 0:
            self._mask |= _TRANSLATE_MASK
        else:
            self._mask &= ~_TRANSLATE_MASK

    def _pre_translate(self, dx, dy):
        mask = self._type()
        m = self._m
        if mask <= _TRANSLATE_MASK:
            m[_TRANS_X] += dx
            m[_TRANS_Y] += dy
        elif mask & _PERSPECTIVE_MASK:
            other = Matrix()
            other._set_translate(dx, dy)
            self._pre_concat(other)
            return
        else:
            m[_TRANS_X] += _f32(m[_SCALE_X] * dx + m[_SKEW_X] * dy)
            m[_TRANS_Y] += _f32(m[_SKEW_Y] * dx + m[_SCALE_Y] * dy)
        self._update_translate_mask()

    def _post_translate(self, dx, dy):
        if self._has_perspective():
            other = Matrix()
            other._set_translate(dx, dy)
            self._post_concat(other)
        else:
            self._m[_TRANS_X] += dx
            self._m[_TRANS_Y] += dy
            self._update_translate_mask()

    def _pre_scale(self, sx, sy, px=None, py=None):
        if sx == 1 and sy == 1:
            return
        if px is not None:
            other = Matrix()
            other._set_scale(sx, sy, px, py)
            self._pre_concat(other)
            return
        m = self._m
        m[_SCALE_X] *= sx
        m[_SKEW_Y] *= sx
        m[_PERSP_0] *= sx
        m[_SKEW_X] *= sy
        m[_SCALE_Y] *= sy
        m[_PERSP_1] *= sy
        if m[_SCALE_X] == 1 and m[_SCALE_Y] == 1 and not self._mask & (_PERSPECTIVE_MASK | _AFFINE_MASK):
            self._mask &= ~_SCALE_MASK
        else:
            self._mask |= _SCALE_MASK

    def _post_scale(self, sx, sy, px=None, py=None):
        if sx == 1 and sy == 1:
            return
        other = Matrix()
        other._set_scale(sx, sy, px, py)
        self._post_concat(other)

    def _invert_into(self, target):
        mask = self._type()
        m = self._m
        if mask == 0:
            target._reset()
            return True
        if not mask & ~(_SCALE_MASK | _TRANSLATE_MASK):
            if mask & _SCALE_MASK:
                inv_x = _f32(_div(1.0, m[_SCALE_X]))
                inv_y = _f32(_div(1.0, m[_SCALE_Y]))
                if not _finite(inv_x, inv_y):
                    return False
                target._load((inv_x, 0.0, -m[_TRANS_X] * inv_x, 0.0, inv_y, -m[_TRANS_Y] * inv_y, 0.0, 0.0, 1.0), mask | _RECT_STAYS_RECT_MASK)
            else:
                target._set_translate(-m[_TRANS_X], -m[_TRANS_Y])
            return True
        perspective = mask & _PERSPECTIVE_MASK
        if perspective:
            determinant = (m[_SCALE_X] * (m[_SCALE_Y] * m[_PERSP_2] - m[_TRANS_Y] * m[_PERSP_1])
                           + m[_SKEW_X] * (m[_TRANS_Y] * m[_PERSP_0] - m[_SKEW_Y] * m[_PERSP_2])
                           + m[_TRANS_X] * (m[_SKEW_Y] * m[_PERSP_1] - m[_SCALE_Y] * m[_PERSP_0]))
        else:
            determinant = m[_SCALE_X] * m[_SCALE_Y] - m[_SKEW_X] * m[_SKEW_Y]
        if abs(_f32(determinant)) <= _NEARLY_ZERO * _NEARLY_ZERO * _NEARLY_ZERO:
            return False
        inverse = 1.0 / determinant

        def cross(a, b, c, d):
            return _f32(_f32(_f32(a * b) - _f32(c * d)) * inverse)

        if perspective:
            values = (cross(m[_SCALE_Y], m[_PERSP_2], m[_TRANS_Y], m[_PERSP_1]),
                      cross(m[_TRANS_X], m[_PERSP_1], m[_SKEW_X], m[_PERSP_2]),
                      cross(m[_SKEW_X], m[_TRANS_Y], m[_TRANS_X], m[_SCALE_Y]),
                      cross(m[_TRANS_Y], m[_PERSP_0], m[_SKEW_Y], m[_PERSP_2]),
                      cross(m[_SCALE_X], m[_PERSP_2], m[_TRANS_X], m[_PERSP_0]),
                      cross(m[_TRANS_X], m[_SKEW_Y], m[_SCALE_X], m[_TRANS_Y]),
                      cross(m[_SKEW_Y], m[_PERSP_1], m[_SCALE_Y], m[_PERSP_0]),
                      cross(m[_SKEW_X], m[_PERSP_0], m[_SCALE_X], m[_PERSP_1]),
                      cross(m[_SCALE_X], m[_SCALE_Y], m[_SKEW_X], m[_SKEW_Y]))
        else:
            values = (m[_SCALE_Y] * inverse, -m[_SKEW_X] * inverse,
                      (m[_SKEW_X] * m[_TRANS_Y] - m[_SCALE_Y] * m[_TRANS_X]) * inverse,
                      -m[_SKEW_Y] * inverse, m[_SCALE_X] * inverse,
                      (m[_SKEW_Y] * m[_TRANS_X] - m[_SCALE_X] * m[_TRANS_Y]) * inverse,
                      0.0, 0.0, 1.0)
        rounded = array('f', values)
        if not _finite(*rounded):
            return False
        target._m = rounded
        target._mask = self._mask
        return True

    def _map_xy(self, x, y):
        m = self._m
        if self._type() & _PERSPECTIVE_MASK:
            px = m[_SCALE_X] * x + m[_SKEW_X] * y + m[_TRANS_X]
            py = m[_SKEW_Y] * x + m[_SCALE_Y] * y + m[_TRANS_Y]
            z = m[_PERSP_0] * x + m[_PERSP_1] * y + m[_PERSP_2]
            if z:
                z = 1.0 / z
            return px * z, py * z
        return m[_SCALE_X] * x + m[_SKEW_X] * y + m[_TRANS_X], m[_SKEW_Y] * x + m[_SCALE_Y] * y + m[_TRANS_Y]

    def _map_vector(self, x, y):
        m = self._m
        if self._type() & _PERSPECTIVE_MASK:
            origin = self._map_xy(0.0, 0.0)
            point = self._map_xy(x, y)
            return point[0] - origin[0], point[1] - origin[1]
        return m[_SCALE_X] * x + m[_SKEW_X] * y, m[_SKEW_Y] * x + m[_SCALE_Y] * y

    def _homogeneous(self, x, y, z):
        m = self._m
        return (m[_SCALE_X] * x + m[_SKEW_X] * y + m[_TRANS_X] * z,
                m[_SKEW_Y] * x + m[_SCALE_Y] * y + m[_TRANS_Y] * z,
                m[_PERSP_0] * x + m[_PERSP_1] * y + m[_PERSP_2] * z)

    def _map_rect(self, left, top, right, bottom):
        mask = self._type()
        m = self._m
        if mask <= _TRANSLATE_MASK:
            tx, ty = m[_TRANS_X], m[_TRANS_Y]
            x0, y0, x1, y1 = _f32(left + tx), _f32(top + ty), _f32(right + tx), _f32(bottom + ty)
            return (min(x0, x1), min(y0, y1), max(x0, x1), max(y0, y1)), True
        if not mask & ~(_SCALE_MASK | _TRANSLATE_MASK):
            sx, sy, tx, ty = m[_SCALE_X], m[_SCALE_Y], m[_TRANS_X], m[_TRANS_Y]
            x0, y0 = _f32(left * sx + tx), _f32(top * sy + ty)
            x1, y1 = _f32(right * sx + tx), _f32(bottom * sy + ty)
            return (min(x0, x1), min(y0, y1), max(x0, x1), max(y0, y1)), True
        if mask & _PERSPECTIVE_MASK:
            path = Path()
            path._add_rect(left, top, right, bottom, 0, 0)
            path._transform(self, path)
            return path._bounds(), False
        corners = [self._map_xy(x, y) for x, y in ((left, top), (right, top), (right, bottom), (left, bottom))]
        corners = [(_f32(x), _f32(y)) for x, y in corners]
        return _bounds_of(corners), self._rect_stays_rect()

    def _rect_to_rect(self, source, destination, alignment):
        if _rect_is_empty(*source):
            self._reset()
            return False
        if _rect_is_empty(*destination):
            self._load((0.0,) * 8 + (1.0,), _SCALE_MASK | _RECT_STAYS_RECT_MASK)
            return True
        source_width = _f32(source[2] - source[0])
        source_height = _f32(source[3] - source[1])
        destination_width = _f32(destination[2] - destination[0])
        destination_height = _f32(destination[3] - destination[1])
        sx = _f32(destination_width / source_width)
        sy = _f32(destination_height / source_height)
        x_larger = False
        if alignment != 0:
            if sx > sy:
                x_larger = True
                sx = sy
            else:
                sy = sx
        tx = _f32(destination[0] - _f32(source[0] * sx))
        ty = _f32(destination[1] - _f32(source[1] * sy))
        if alignment in (2, 3):
            if x_larger:
                difference = _f32(destination_width - _f32(source_width * sy))
            else:
                difference = _f32(destination_height - _f32(source_height * sy))
            if alignment == 2:
                difference = _f32(difference * 0.5)
            if x_larger:
                tx = _f32(tx + difference)
            else:
                ty = _f32(ty + difference)
        self._scale_translate(sx, sy, tx, ty)
        return True

    def _poly_to_poly(self, source, destination):
        count = len(source)
        if count == 0:
            self._reset()
            return True
        if count == 1:
            self._set_translate(_f32(destination[0][0] - source[0][0]), _f32(destination[0][1] - source[0][1]))
            return True
        procedure = (_poly2, _poly3, _poly4)[count - 2]
        values = procedure(source)
        if values is None:
            return False
        temporary = Matrix()
        temporary._load(values, _UNKNOWN_MASK)
        result = Matrix()
        if not temporary._invert_into(result):
            return False
        values = procedure(destination)
        if values is None:
            return False
        temporary._load(values, _UNKNOWN_MASK)
        self._set_concat(temporary, result)
        return True

    def _floats(self, *values):
        return [_f32(value) for value in values]

    def isIdentity(self):
        return self._type() == 0

    def isAffine(self):
        return not self._has_perspective()

    def rectStaysRect(self):
        return self._rect_stays_rect()

    def set(self, source):
        self._edit()
        if source is None:
            self._reset()
        else:
            self._copy(source)

    def equals(self, other):
        return isinstance(other, Matrix) and all(a == b for a, b in zip(self._m, other._m))

    def hashCode(self):
        return 44

    def reset(self):
        self._edit()
        self._reset()

    def setTranslate(self, dx, dy):
        self._edit()
        self._set_translate(*self._floats(dx, dy))

    def setScale(self, sx, sy, *pivot):
        self._edit()
        self._set_scale(*self._floats(sx, sy, *pivot))

    def setRotate(self, degrees, *pivot):
        self._edit()
        self._set_rotate(*self._floats(degrees, *pivot))

    def setSinCos(self, sine, cosine, *pivot):
        self._edit()
        self._set_sin_cos(*self._floats(sine, cosine, *pivot))

    def setSkew(self, kx, ky, *pivot):
        self._edit()
        self._set_skew(*self._floats(kx, ky, *pivot))

    def setConcat(self, a, b):
        self._edit()
        if a is None or b is None:
            raise _npe()
        self._set_concat(a, b)
        return True

    def preTranslate(self, dx, dy):
        self._edit()
        self._pre_translate(*self._floats(dx, dy))
        return True

    def preScale(self, sx, sy, *pivot):
        self._edit()
        self._pre_scale(*self._floats(sx, sy, *pivot))
        return True

    def preRotate(self, degrees, *pivot):
        self._edit()
        other = Matrix()
        other._set_rotate(*self._floats(degrees, *pivot))
        self._pre_concat(other)
        return True

    def preSkew(self, kx, ky, *pivot):
        self._edit()
        other = Matrix()
        other._set_skew(*self._floats(kx, ky, *pivot))
        self._pre_concat(other)
        return True

    def preConcat(self, other):
        self._edit()
        if other is None:
            raise _npe()
        self._pre_concat(other)
        return True

    def postTranslate(self, dx, dy):
        self._edit()
        self._post_translate(*self._floats(dx, dy))
        return True

    def postScale(self, sx, sy, *pivot):
        self._edit()
        self._post_scale(*self._floats(sx, sy, *pivot))
        return True

    def postRotate(self, degrees, *pivot):
        self._edit()
        other = Matrix()
        other._set_rotate(*self._floats(degrees, *pivot))
        self._post_concat(other)
        return True

    def postSkew(self, kx, ky, *pivot):
        self._edit()
        other = Matrix()
        other._set_skew(*self._floats(kx, ky, *pivot))
        self._post_concat(other)
        return True

    def postConcat(self, other):
        self._edit()
        if other is None:
            raise _npe()
        self._post_concat(other)
        return True

    def setRectToRect(self, source, destination, scale_to_fit):
        self._edit()
        if source is None or destination is None:
            raise _npe()
        return self._rect_to_rect(_rect_of(source), _rect_of(destination), _ordinal(scale_to_fit))

    def setPolyToPoly(self, source, source_index, destination, destination_index, point_count):
        self._edit()
        if point_count > 4:
            raise _exc('java.lang.IllegalArgumentException')
        _check_point_arrays(source, source_index, destination, destination_index, point_count)
        sources = [(_f32(source[source_index + 2 * i]), _f32(source[source_index + 2 * i + 1])) for i in range(point_count)]
        destinations = [(_f32(destination[destination_index + 2 * i]), _f32(destination[destination_index + 2 * i + 1])) for i in range(point_count)]
        return self._poly_to_poly(sources, destinations)

    def invert(self, inverse):
        if inverse is None:
            raise _npe()
        return self._invert_into(inverse)

    def _map_arrays(self, arguments, vectors):
        if len(arguments) == 1:
            points = arguments[0]
            destination, destination_index, source, source_index, count = points, 0, points, 0, len(points) >> 1
        elif len(arguments) == 2:
            destination, source = arguments
            if len(destination) != len(source):
                raise _aioobe()
            destination_index, source_index, count = 0, 0, len(destination) >> 1
        else:
            destination, destination_index, source, source_index, count = arguments
        _check_point_arrays(source, source_index, destination, destination_index, count)
        mapper = self._map_vector if vectors else self._map_xy
        mapped = [mapper(source[source_index + 2 * i], source[source_index + 2 * i + 1]) for i in range(count)]
        for i, (x, y) in enumerate(mapped):
            destination[destination_index + 2 * i] = _f32(x)
            destination[destination_index + 2 * i + 1] = _f32(y)

    def mapPoints(self, *arguments):
        self._map_arrays(arguments, False)

    def mapVectors(self, *arguments):
        self._map_arrays(arguments, True)

    def mapRect(self, destination, source=None):
        if source is None:
            source = destination
        if destination is None:
            raise _npe()
        rect, stays = self._map_rect(*_rect_of(source))
        _store_rect(destination, *(_f32(value) for value in rect))
        return stays

    def mapRadius(self, radius):
        radius = _f32(radius)
        first = self._map_vector(radius, 0.0)
        second = self._map_vector(0.0, radius)
        return Float32(_f32(math.sqrt(_f32(math.hypot(*first)) * _f32(math.hypot(*second)))))

    def getValues(self, values):
        if len(values) < 9:
            raise _aioobe()
        for index in range(9):
            values[index] = self._m[index]

    def setValues(self, values):
        self._edit()
        if len(values) < 9:
            raise _aioobe()
        self._load([values[index] for index in range(9)], _UNKNOWN_MASK)

    def _short_string(self):
        v = [float_string(value) for value in self._m]
        return '[%s, %s, %s][%s, %s, %s][%s, %s, %s]' % tuple(v)

    def toShortString(self):
        return self._short_string()

    def toString(self):
        return 'Matrix{' + self._short_string() + '}'

    def transform(self):
        m = self._m
        return m[_SCALE_X], m[_SKEW_Y], m[_SKEW_X], m[_SCALE_Y], m[_TRANS_X], m[_TRANS_Y]


class _ImmutableMatrix(Matrix):
    def _edit(self):
        raise _exc('java.lang.IllegalStateException', 'Matrix can not be modified')


_enumerate(Matrix.ScaleToFit, ('FILL', 'START', 'CENTER', 'END'))
Matrix.IDENTITY_MATRIX = _ImmutableMatrix()


def _quad_eval(points, t):
    (x0, y0), (x1, y1), (x2, y2) = points
    bx, by = x1 - x0, y1 - y0
    ax, ay = x2 - x1 - bx, y2 - y1 - by
    return (ax * t + 2 * bx) * t + x0, (ay * t + 2 * by) * t + y0


def _quad_tangent(points, t):
    p0, p1, p2 = points
    if (t == 0 and p0 == p1) or (t == 1 and p1 == p2):
        return p2[0] - p0[0], p2[1] - p0[1]
    bx, by = p1[0] - p0[0], p1[1] - p0[1]
    ax, ay = p2[0] - p1[0] - bx, p2[1] - p1[1] - by
    return 2 * (ax * t + bx), 2 * (ay * t + by)


def _chop_quad(points, t):
    p0, p1, p2 = points
    p01 = _lerp(p0, p1, t)
    p12 = _lerp(p1, p2, t)
    return [p0, p01, _lerp(p01, p12, t), p12, p2]


def _cubic_eval(points, t):
    (x0, y0), (x1, y1), (x2, y2), (x3, y3) = points
    ax, ay = x3 + 3 * (x1 - x2) - x0, y3 + 3 * (y1 - y2) - y0
    bx, by = 3 * (x2 - 2 * x1 + x0), 3 * (y2 - 2 * y1 + y0)
    cx, cy = 3 * (x1 - x0), 3 * (y1 - y0)
    return ((ax * t + bx) * t + cx) * t + x0, ((ay * t + by) * t + cy) * t + y0


def _cubic_tangent(points, t):
    p0, p1, p2, p3 = points
    if (t == 0 and p0 == p1) or (t == 1 and p2 == p3):
        if t == 0:
            vector = p2[0] - p0[0], p2[1] - p0[1]
        else:
            vector = p3[0] - p1[0], p3[1] - p1[1]
        if not vector[0] and not vector[1]:
            vector = p3[0] - p0[0], p3[1] - p0[1]
        return vector
    ax, ay = p3[0] + 3 * (p1[0] - p2[0]) - p0[0], p3[1] + 3 * (p1[1] - p2[1]) - p0[1]
    bx, by = 2 * (p2[0] - 2 * p1[0] + p0[0]), 2 * (p2[1] - 2 * p1[1] + p0[1])
    cx, cy = p1[0] - p0[0], p1[1] - p0[1]
    return (ax * t + bx) * t + cx, (ay * t + by) * t + cy


def _chop_cubic(points, t):
    p0, p1, p2, p3 = points
    if t == 1:
        return [p0, p1, p2, p3, p3, p3, p3]
    ab = _lerp(p0, p1, t)
    bc = _lerp(p1, p2, t)
    cd = _lerp(p2, p3, t)
    abc = _lerp(ab, bc, t)
    bcd = _lerp(bc, cd, t)
    return [p0, ab, abc, _lerp(abc, bcd, t), bcd, cd, p3]


def _conic_coefficients(points, weight):
    (x0, y0), (x1, y1), (x2, y2) = points
    wx, wy = x1 * weight, y1 * weight
    numerator = ((x2 - 2 * wx + x0, y2 - 2 * wy + y0), (2 * (wx - x0), 2 * (wy - y0)), (x0, y0))
    denominator_b = 2 * (weight - 1)
    return numerator, (-denominator_b, denominator_b, 1.0)


def _conic_numerator_denominator(points, weight, t):
    (a, b, c), (da, db, dc) = _conic_coefficients(points, weight)
    return ((a[0] * t + b[0]) * t + c[0], (a[1] * t + b[1]) * t + c[1]), (da * t + db) * t + dc


def _conic_eval(points, weight, t):
    numerator, denominator = _conic_numerator_denominator(points, weight, t)
    return _div(numerator[0], denominator), _div(numerator[1], denominator)


def _conic_tangent(points, weight, t):
    p0, p1, p2 = points
    if (t == 0 and p0 == p1) or (t == 1 and p1 == p2):
        return p2[0] - p0[0], p2[1] - p0[1]
    p20 = p2[0] - p0[0], p2[1] - p0[1]
    p10 = p1[0] - p0[0], p1[1] - p0[1]
    cx, cy = weight * p10[0], weight * p10[1]
    ax, ay = weight * p20[0] - p20[0], weight * p20[1] - p20[1]
    bx, by = p20[0] - cx - cx, p20[1] - cy - cy
    return (ax * t + bx) * t + cx, (ay * t + by) * t + cy


def _conic_chop_half(points, weight):
    p0, p1, p2 = points
    scale = _f32(1.0 / (1.0 + weight))
    new_weight = _f32(math.sqrt(0.5 + weight * 0.5))
    wp1 = weight * p1[0], weight * p1[1]
    middle = ((p0[0] + 2 * wp1[0] + p2[0]) * scale * 0.5, (p0[1] + 2 * wp1[1] + p2[1]) * scale * 0.5)
    first = [p0, ((p0[0] + wp1[0]) * scale, (p0[1] + wp1[1]) * scale), middle]
    second = [middle, ((wp1[0] + p2[0]) * scale, (wp1[1] + p2[1]) * scale), p2]
    return (first, new_weight), (second, new_weight)


def _conic_chop_at(points, weight, t):
    p0, p1, p2 = points
    source = ((p0[0], p0[1], 1.0), (p1[0] * weight, p1[1] * weight, weight), (p2[0], p2[1], 1.0))
    ab = tuple(source[0][k] + (source[1][k] - source[0][k]) * t for k in range(3))
    bc = tuple(source[1][k] + (source[2][k] - source[1][k]) * t for k in range(3))
    abc = tuple(ab[k] + (bc[k] - ab[k]) * t for k in range(3))
    middle = (_div(abc[0], abc[2]), _div(abc[1], abc[2]))
    first_control = (_div(ab[0], ab[2]), _div(ab[1], ab[2]))
    second_control = (_div(bc[0], bc[2]), _div(bc[1], bc[2]))
    root = math.sqrt(abc[2]) if abc[2] >= 0 else math.nan
    first = ([p0, first_control, middle], _div(ab[2], root))
    second = ([middle, second_control, p2], _div(bc[2], root))
    values = [coordinate for point in first[0] + second[0] for coordinate in point] + [first[1], second[1]]
    if not _finite(*values):
        return None
    return first, second


def _conic_chop_range(points, weight, t1, t2):
    if t1 == 0 or t2 == 1:
        if t1 == 0 and t2 == 1:
            return list(points), weight
        pair = _conic_chop_at(points, weight, t1 if t1 else t2)
        if pair is not None:
            return pair[1] if t1 else pair[0]
    a_xy, a_z = _conic_numerator_denominator(points, weight, t1)
    d_xy, d_z = _conic_numerator_denominator(points, weight, (t1 + t2) / 2)
    c_xy, c_z = _conic_numerator_denominator(points, weight, t2)
    b_xy = (2 * d_xy[0] - (a_xy[0] + c_xy[0]) * 0.5, 2 * d_xy[1] - (a_xy[1] + c_xy[1]) * 0.5)
    b_z = 2 * d_z - (a_z + c_z) * 0.5
    product = a_z * c_z
    result = [(_div(a_xy[0], a_z), _div(a_xy[1], a_z)), (_div(b_xy[0], b_z), _div(b_xy[1], b_z)), (_div(c_xy[0], c_z), _div(c_xy[1], c_z))]
    return result, _div(b_z, math.sqrt(product) if product >= 0 else math.nan)


def _between(a, b, c):
    return (a - b) * (c - b) <= 0


def _conic_subdivide(points, weight, output, level):
    if level == 0:
        output.append(points[1])
        output.append(points[2])
        return
    (first, first_weight), (second, second_weight) = _conic_chop_half(points, weight)
    start_y = points[0][1]
    end_y = points[2][1]
    if _between(start_y, points[1][1], end_y):
        middle_y = first[2][1]
        if not _between(start_y, middle_y, end_y):
            closer = start_y if abs(middle_y - start_y) < abs(middle_y - end_y) else end_y
            first[2] = (first[2][0], closer)
            second[0] = (second[0][0], closer)
        if not _between(start_y, first[1][1], first[2][1]):
            first[1] = (first[1][0], start_y)
        if not _between(second[0][1], second[1][1], end_y):
            second[1] = (second[1][0], end_y)
    _conic_subdivide(first, first_weight, output, level - 1)
    _conic_subdivide(second, second_weight, output, level - 1)


def _conic_quad_pow2(points, weight, tolerance):
    coordinates = [coordinate for point in points for coordinate in point]
    if tolerance < 0 or not _finite(tolerance) or not _finite(*coordinates):
        return 0
    a = _f32(weight - 1)
    k = _f32(a / (4 * (2 + a)))
    x = _f32(k * (points[0][0] - 2 * points[1][0] + points[2][0]))
    y = _f32(k * (points[0][1] - 2 * points[1][1] + points[2][1]))
    error = _f32(math.sqrt(x * x + y * y))
    power = 0
    while power < _MAX_CONIC_POW2:
        if error <= tolerance:
            break
        error *= 0.25
        power += 1
    return power


def _equal_within_tolerance(a, b):
    dx, dy = a[0] - b[0], a[1] - b[1]
    return not (_finite(dx, dy) and (dx or dy))


def _conic_to_quads(points, weight, tolerance):
    power = _conic_quad_pow2(points, weight, tolerance)
    output = [points[0]]
    if power == _MAX_CONIC_POW2:
        (first, _), (second, _) = _conic_chop_half(points, weight)
        if _equal_within_tolerance(first[1], first[2]) and _equal_within_tolerance(second[0], second[1]):
            output.extend([first[1], first[1], first[1], second[2]])
            power = 1
        else:
            _conic_subdivide(points, weight, output, power)
    else:
        _conic_subdivide(points, weight, output, power)
    coordinates = [coordinate for point in output for coordinate in point]
    if not _finite(*coordinates):
        output = [output[0]] + [points[1]] * (len(output) - 2) + [output[-1]]
    return output


def _transform_weight(points, weight, matrix):
    if not matrix._has_perspective():
        return weight
    w0 = matrix._homogeneous(points[0][0], points[0][1], 1.0)[2]
    w1 = matrix._homogeneous(points[1][0] * weight, points[1][1] * weight, weight)[2]
    w2 = matrix._homogeneous(points[2][0], points[2][1], 1.0)[2]
    ratio = _div(w1 * w1, w0 * w2)
    return _f32(math.sqrt(ratio)) if ratio >= 0 else math.nan


_QUADRANT_POINTS = ((1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1))


def _build_unit_arc(start, stop, clockwise, user_matrix):
    x = _f32(start[0] * stop[0] + start[1] * stop[1])
    y = _f32(start[0] * stop[1] - start[1] * stop[0])
    absolute_y = abs(y)
    if absolute_y <= _NEARLY_ZERO and x > 0 and ((y >= 0 and clockwise) or (y <= 0 and not clockwise)):
        return []
    if not clockwise:
        y = -y
    if y == 0:
        quadrant = 2
    elif x == 0:
        quadrant = 1 if y > 0 else 3
    else:
        quadrant = 0
        if y < 0:
            quadrant += 2
        if (x < 0) != (y < 0):
            quadrant += 1
    conics = []
    for index in range(quadrant):
        conics.append(([_QUADRANT_POINTS[index * 2], _QUADRANT_POINTS[index * 2 + 1], _QUADRANT_POINTS[index * 2 + 2]], _ROOT2_OVER2))
    last = _QUADRANT_POINTS[quadrant * 2]
    dot = _f32(last[0] * x + last[1] * y)
    if dot < 1:
        cos_half = _f32(math.sqrt((1 + dot) / 2))
        off_x, off_y, _ = _set_length(_f32(last[0] + x), _f32(last[1] + y), _f32(1.0 / cos_half))
        if not _equal_within_tolerance(last, (off_x, off_y)):
            conics.append(([last, (off_x, off_y), (x, y)], cos_half))
    matrix = Matrix()
    matrix._set_sin_cos(start[1], start[0])
    if not clockwise:
        matrix._pre_scale(1.0, -1.0)
    matrix._post_concat(user_matrix)
    return [([matrix._map_xy(*point) for point in points], weight) for points, weight in conics]


def _angles_to_unit_vectors(start_angle, sweep_angle):
    start_radians = _radians(start_angle)
    stop_radians = _radians(_f32(start_angle + sweep_angle))
    start = (_cos_snap(start_radians), _sin_snap(start_radians))
    stop = (_cos_snap(stop_radians), _sin_snap(stop_radians))
    if start == stop:
        sweep = abs(sweep_angle)
        if 359 < sweep < 360:
            delta = math.copysign(1.0 / 512, sweep_angle)
            while start == stop:
                stop_radians = _f32(stop_radians - delta)
                stop = (_cos_snap(stop_radians), _sin_snap(stop_radians))
    return start, stop, sweep_angle > 0


def _flatten_quad(points, tolerance, output):
    dx = points[0][0] - 2 * points[1][0] + points[2][0]
    dy = points[0][1] - 2 * points[1][1] + points[2][1]
    count = max(1, min(1024, int(math.ceil(math.sqrt(math.hypot(dx, dy) / (4 * tolerance))))))
    for index in range(1, count):
        output.append(_quad_eval(points, index / count))
    output.append(points[2])


def _flatten_cubic(points, tolerance, output):
    p0, p1, p2, p3 = points
    first = math.hypot(p0[0] - 2 * p1[0] + p2[0], p0[1] - 2 * p1[1] + p2[1])
    second = math.hypot(p1[0] - 2 * p2[0] + p3[0], p1[1] - 2 * p2[1] + p3[1])
    count = max(1, min(1024, int(math.ceil(math.sqrt(0.75 * max(first, second) / tolerance)))))
    for index in range(1, count):
        output.append(_cubic_eval(points, index / count))
    output.append(p3)


def _flatten_conic(points, weight, tolerance, output, depth):
    (x0, y0), (x1, y1), (x2, y2) = points
    chord = math.hypot(x2 - x0, y2 - y0)
    if chord:
        deviation = abs((x2 - x0) * (y1 - y0) - (y2 - y0) * (x1 - x0)) / chord
    else:
        deviation = math.hypot(x1 - x0, y1 - y0)
    if depth == 0 or deviation <= tolerance or not _finite(x1, y1):
        output.append(points[2])
        return
    (first, first_weight), (second, second_weight) = _conic_chop_half(points, weight)
    _flatten_conic(first, first_weight, tolerance, output, depth - 1)
    _flatten_conic(second, second_weight, tolerance, output, depth - 1)


def _flatten_contours(path, tolerance):
    contours = []
    current = None
    for verb, points, weight in path._segments():
        if verb == _MOVE:
            current = [points[0]]
            contours.append(current)
        elif verb == _LINE:
            current.append(points[1])
        elif verb == _QUAD:
            _flatten_quad(points, tolerance, current)
        elif verb == _CONIC:
            _flatten_conic(points, weight, tolerance, current, 16)
        elif verb == _CUBIC:
            _flatten_cubic(points, tolerance, current)
    return contours


def flatten(segments, tolerance):
    tolerance = float(tolerance)
    if not tolerance > 0:
        raise _exc('java.lang.IllegalArgumentException', 'tolerance must be positive')
    path = Path()
    path.set_segments(segments, 0)
    polylines = []
    if not path._is_finite():
        return polylines
    for contour in _flatten_contours(path, tolerance):
        if len(contour) < 2:
            continue
        if contour[-1] != contour[0]:
            contour.append(contour[0])
        polylines.append(tuple(coordinate for point in contour for coordinate in point))
    return polylines


class _PathIter(object):
    def __init__(self, path):
        self._verbs = path._verbs
        self._pts = path._pts
        self._weights = path._weights
        self._verb = 0
        self._point = 0
        self._weight = 0
        self._move = (0.0, 0.0)
        self._last = (0.0, 0.0)
        self.weight = 1.0

    def _take(self):
        index = self._point
        self._point += 1
        return self._pts[2 * index], self._pts[2 * index + 1]

    def _auto_close(self):
        last, move = self._last, self._move
        if last != move:
            if any(value != value for value in last + move):
                return _CLOSE, [move]
            self._last = move
            return _LINE, [last, move]
        return _CLOSE, [move]

    def next(self):
        if self._verb == len(self._verbs):
            return _DONE, None
        verb = self._verbs[self._verb]
        self._verb += 1
        if verb == _MOVE:
            if self._verb == len(self._verbs):
                return _DONE, None
            self._move = self._take()
            self._last = self._move
            return _MOVE, [self._move]
        if verb == _CLOSE:
            verb, points = self._auto_close()
            if verb == _LINE:
                self._verb -= 1
            self._last = self._move
            return verb, points
        if verb == _CONIC:
            self.weight = self._weights[self._weight]
            self._weight += 1
        points = [self._last] + [self._take() for _ in range(_VERB_POINTS[verb])]
        self._last = points[-1]
        return verb, points

    def is_closed_contour(self):
        verbs = self._verbs
        index = self._verb
        if index == len(verbs):
            return False
        if verbs[index] == _MOVE:
            index += 1
        while index < len(verbs):
            verb = verbs[index]
            index += 1
            if verb == _MOVE:
                break
            if verb == _CLOSE:
                return True
        return False


class _Convexicator(object):
    def __init__(self):
        self.first_point = (0.0, 0.0)
        self.first_vector = (0.0, 0.0)
        self.last_point = (0.0, 0.0)
        self.last_vector = (0.0, 0.0)
        self.expected = None
        self.direction = None
        self.reversals = 0
        self.finite = True

    def set_move(self, point):
        self.first_point = self.last_point = point
        self.expected = None

    def add_point(self, point):
        if self.last_point == point:
            return True
        vector = (_f32(point[0] - self.last_point[0]), _f32(point[1] - self.last_point[1]))
        if self.first_point == self.last_point and self.expected is None and self.last_vector == (0.0, 0.0):
            self.last_vector = vector
            self.first_vector = vector
        elif not self.add_vector(vector):
            return False
        self.last_point = point
        return True

    def add_vector(self, vector):
        last = self.last_vector
        cross = _f32(_f32(last[0] * vector[1]) - _f32(last[1] * vector[0]))
        if not _finite(cross):
            self.finite = False
            return False
        if cross == 0:
            if last[0] * vector[0] + last[1] * vector[1] < 0:
                self.last_vector = vector
                self.reversals += 1
                return self.reversals < 3
            return True
        change = 'right' if cross > 0 else 'left'
        if self.expected is None:
            self.expected = change
            self.direction = 'cw' if change == 'right' else 'ccw'
        elif change != self.expected:
            self.direction = None
            return False
        self.last_vector = vector
        return True

    def close(self):
        return self.add_point(self.first_point) and self.add_vector(self.first_vector)

    @staticmethod
    def by_sign(points):
        count = len(points)
        if count <= 3:
            return True
        current = points[0]
        first = current
        dxes = dyes = 0
        last_sx = last_sy = 2
        sequence = list(points[1:]) + [first]
        for index, point in enumerate(sequence):
            vector = (point[0] - current[0], point[1] - current[1])
            if vector != (0.0, 0.0):
                if not _finite(*vector):
                    return False
                sx = 1 if vector[0] < 0 else 0
                sy = 1 if vector[1] < 0 else 0
                dxes += sx != last_sx
                dyes += sy != last_sy
                if dxes > 3 or dyes > 3:
                    return False
                last_sx, last_sy = sx, sy
            current = point
        return True


class _RRect(object):
    EMPTY, RECT, OVAL, SIMPLE, NINE_PATCH, COMPLEX = range(6)

    def __init__(self):
        self.rect = (0.0, 0.0, 0.0, 0.0)
        self.radii = [[0.0, 0.0] for _ in range(4)]
        self.type = _RRect.EMPTY

    def _initialize(self, left, top, right, bottom):
        if not _finite(left, top, right, bottom):
            self.__init__()
            return False
        self.rect = (min(left, right), min(top, bottom), max(left, right), max(top, bottom))
        if _rect_is_empty(*self.rect):
            self.radii = [[0.0, 0.0] for _ in range(4)]
            self.type = _RRect.EMPTY
            return False
        return True

    def width(self):
        return _f32(self.rect[2] - self.rect[0])

    def height(self):
        return _f32(self.rect[3] - self.rect[1])

    def set_rect(self, left, top, right, bottom):
        if not self._initialize(left, top, right, bottom):
            return
        self.radii = [[0.0, 0.0] for _ in range(4)]
        self.type = _RRect.RECT

    def set_rect_xy(self, left, top, right, bottom, radius_x, radius_y):
        if not self._initialize(left, top, right, bottom):
            return
        if not _finite(radius_x, radius_y):
            radius_x = radius_y = 0.0
        width, height = self.width(), self.height()
        if width < radius_x + radius_x or height < radius_y + radius_y:
            scale = min(_div(width, _f32(radius_x + radius_x)), _div(height, _f32(radius_y + radius_y)))
            radius_x = _f32(radius_x * scale)
            radius_y = _f32(radius_y * scale)
        if radius_x <= 0 or radius_y <= 0:
            self.set_rect(left, top, right, bottom)
            return
        self.radii = [[radius_x, radius_y] for _ in range(4)]
        self.type = _RRect.SIMPLE
        if radius_x >= width * 0.5 and radius_y >= height * 0.5:
            self.type = _RRect.OVAL

    def set_rect_radii(self, left, top, right, bottom, radii):
        if not self._initialize(left, top, right, bottom):
            return
        if not _finite(*radii):
            self.set_rect(left, top, right, bottom)
            return
        self.radii = [[radii[2 * i], radii[2 * i + 1]] for i in range(4)]
        if self._clamp_to_zero():
            self.set_rect(left, top, right, bottom)
            return
        self._scale_radii()
        if not self._is_valid():
            self.set_rect(left, top, right, bottom)

    def _clamp_to_zero(self):
        square = True
        for corner in self.radii:
            if corner[0] <= 0 or corner[1] <= 0:
                corner[0] = corner[1] = 0.0
            else:
                square = False
        return square

    @staticmethod
    def _min_scale(first, second, limit, current):
        if first + second > limit:
            return min(current, limit / (first + second))
        return current

    def _flush(self, first, first_axis, second, second_axis):
        a = self.radii[first][first_axis]
        b = self.radii[second][second_axis]
        total = _f32(a + b)
        if total == a:
            self.radii[second][second_axis] = 0.0
        elif total == b:
            self.radii[first][first_axis] = 0.0

    def _adjust(self, limit, scale, first, first_axis, second, second_axis):
        a = _f32(self.radii[first][first_axis] * scale)
        b = _f32(self.radii[second][second_axis] * scale)
        if _f32(a + b) > limit:
            if a > b:
                minimum, maximum, minimum_is_first = b, a, False
            else:
                minimum, maximum, minimum_is_first = a, b, True
            maximum = _f32(limit - minimum)
            while _f32(maximum + minimum) > limit:
                maximum = _next_toward_zero(maximum)
            if minimum_is_first:
                a, b = minimum, maximum
            else:
                a, b = maximum, minimum
        self.radii[first][first_axis] = a
        self.radii[second][second_axis] = b

    def _scale_radii(self):
        width = float(self.rect[2]) - float(self.rect[0])
        height = float(self.rect[3]) - float(self.rect[1])
        r = self.radii
        scale = 1.0
        scale = self._min_scale(r[0][0], r[1][0], width, scale)
        scale = self._min_scale(r[1][1], r[2][1], height, scale)
        scale = self._min_scale(r[2][0], r[3][0], width, scale)
        scale = self._min_scale(r[3][1], r[0][1], height, scale)
        self._flush(0, 0, 1, 0)
        self._flush(1, 1, 2, 1)
        self._flush(2, 0, 3, 0)
        self._flush(3, 1, 0, 1)
        if scale < 1.0:
            self._adjust(width, scale, 0, 0, 1, 0)
            self._adjust(height, scale, 1, 1, 2, 1)
            self._adjust(width, scale, 2, 0, 3, 0)
            self._adjust(height, scale, 3, 1, 0, 1)
        self._clamp_to_zero()
        self._compute_type()
        return scale < 1.0

    def _compute_type(self):
        if _rect_is_empty(*self.rect):
            self.type = _RRect.EMPTY
            return
        r = self.radii
        equal = all(r[i] == r[i - 1] for i in range(1, 4))
        square = r[0][0] == 0 or r[0][1] == 0
        for i in range(1, 4):
            if r[i][0] != 0 and r[i][1] != 0:
                square = False
        if square:
            self.type = _RRect.RECT
            return
        if equal:
            if r[0][0] >= self.width() * 0.5 and r[0][1] >= self.height() * 0.5:
                self.type = _RRect.OVAL
            else:
                self.type = _RRect.SIMPLE
            return
        nine_patch = r[0][0] == r[3][0] and r[0][1] == r[1][1] and r[1][0] == r[2][0] and r[3][1] == r[2][1]
        self.type = _RRect.NINE_PATCH if nine_patch else _RRect.COMPLEX

    def _is_valid(self):
        left, top, right, bottom = self.rect
        r = self.radii
        for corner in r:
            if corner[0] < 0 or corner[1] < 0:
                return False
        width, height = right - left, bottom - top
        return (r[0][0] + r[1][0] <= width and r[3][0] + r[2][0] <= width
                and r[0][1] + r[3][1] <= height and r[1][1] + r[2][1] <= height)


def _rect_points(left, top, right, bottom):
    return [(left, top), (right, top), (right, bottom), (left, bottom)]


def _oval_points(left, top, right, bottom):
    cx = _f32((left + right) * 0.5)
    cy = _f32((top + bottom) * 0.5)
    return [(cx, top), (right, cy), (cx, bottom), (left, cy)]


class _PointIterator(object):
    def __init__(self, points, clockwise, start):
        self._points = points
        self._current = start % len(points)
        self._advance = 1 if clockwise else len(points) - 1

    def current(self):
        return self._points[self._current]

    def next(self):
        self._current = (self._current + self._advance) % len(self._points)
        return self._points[self._current]


def _op_result(operation, a, b):
    if operation == 0:
        return a and not b
    if operation == 1:
        return a and b
    if operation == 2:
        return a or b
    if operation == 3:
        return a != b
    return b and not a


class _Snapper(object):
    def __init__(self, quantum):
        self.quantum = quantum
        self.cells = {}
        self.points = []

    def vertex(self, point):
        q = self.quantum
        cx = int(math.floor(point[0] / q))
        cy = int(math.floor(point[1] / q))
        for dx in (0, -1, 1):
            for dy in (0, -1, 1):
                for index in self.cells.get((cx + dx, cy + dy), ()):
                    other = self.points[index]
                    if abs(other[0] - point[0]) <= q and abs(other[1] - point[1]) <= q:
                        return index
        index = len(self.points)
        self.points.append(point)
        self.cells.setdefault((cx, cy), []).append(index)
        return index


def _segment_intersections(edges, quantum):
    splits = [[] for _ in edges]
    order = sorted(range(len(edges)), key=lambda index: min(edges[index][0][0], edges[index][1][0]))
    epsilon = 1e-12
    for position, i in enumerate(order):
        (ax, ay), (bx, by), _ = edges[i]
        max_x = max(ax, bx) + quantum
        min_y, max_y = min(ay, by) - quantum, max(ay, by) + quantum
        ex, ey = bx - ax, by - ay
        length_a = math.hypot(ex, ey)
        for j in order[position + 1:]:
            (cx, cy), (dx, dy), _ = edges[j]
            if min(cx, dx) > max_x:
                break
            if max(cy, dy) < min_y or min(cy, dy) > max_y:
                continue
            fx, fy = dx - cx, dy - cy
            length_b = math.hypot(fx, fy)
            denominator = ex * fy - ey * fx
            gx, gy = cx - ax, cy - ay
            if abs(denominator) <= 1e-10 * length_a * length_b:
                if abs(gx * ey - gy * ex) > 1e-10 * length_a * length_a + quantum * length_a:
                    continue
                squared_a = ex * ex + ey * ey
                squared_b = fx * fx + fy * fy
                for point in ((cx, cy), (dx, dy)):
                    t = ((point[0] - ax) * ex + (point[1] - ay) * ey) / squared_a
                    if epsilon < t < 1 - epsilon:
                        splits[i].append(point)
                for point in ((ax, ay), (bx, by)):
                    t = ((point[0] - cx) * fx + (point[1] - cy) * fy) / squared_b
                    if epsilon < t < 1 - epsilon:
                        splits[j].append(point)
                continue
            t = (gx * fy - gy * fx) / denominator
            u = (gx * ey - gy * ex) / denominator
            if t < -epsilon or t > 1 + epsilon or u < -epsilon or u > 1 + epsilon:
                continue
            if u <= epsilon:
                point = (cx, cy)
            elif u >= 1 - epsilon:
                point = (dx, dy)
            elif t <= epsilon:
                point = (ax, ay)
            elif t >= 1 - epsilon:
                point = (bx, by)
            else:
                point = (ax + t * ex, ay + t * ey)
            splits[i].append(point)
            splits[j].append(point)
    return splits


class _BandIndex(object):
    def __init__(self, segments, axis):
        self.axis = axis
        values = [segment[k][axis] for segment in segments for k in (0, 1)]
        self.low = min(values) if values else 0.0
        high = max(values) if values else 1.0
        self.count = max(1, int(math.sqrt(len(segments))))
        self.size = (high - self.low) / self.count or 1.0
        self.bands = [[] for _ in range(self.count)]
        for index, segment in enumerate(segments):
            first = self._band(min(segment[0][axis], segment[1][axis]))
            last = self._band(max(segment[0][axis], segment[1][axis]))
            for band in range(first, last + 1):
                self.bands[band].append(index)

    def _band(self, value):
        return min(self.count - 1, max(0, int((value - self.low) / self.size)))

    def candidates(self, value):
        return self.bands[self._band(value)]


def _boolean(one, two, operation):
    tolerance = _OP_TOLERANCE
    inverse_one = bool(one._fill & 2)
    inverse_two = bool(two._fill & 2)
    even_one = bool(one._fill & 1)
    even_two = bool(two._fill & 1)
    edges = []
    for owner, path in ((0, one), (1, two)):
        for contour in _flatten_contours(path, tolerance):
            for index in range(len(contour)):
                start = contour[index]
                end = contour[(index + 1) % len(contour)]
                if start != end:
                    edges.append((start, end, owner))
    coordinates = [abs(value) for edge in edges for point in edge[:2] for value in point]
    quantum = max(max(coordinates) if coordinates else 1.0, 1.0) * 1e-9
    splits = _segment_intersections(edges, quantum)
    snapper = _Snapper(quantum)
    counts = {}
    for (start, end, owner), extra in zip(edges, splits):
        ex, ey = end[0] - start[0], end[1] - start[1]
        squared = ex * ex + ey * ey
        ordered = sorted(extra, key=lambda point: (point[0] - start[0]) * ex + (point[1] - start[1]) * ey)
        chain = [snapper.vertex(start)] + [snapper.vertex(point) for point in ordered if 0 < ((point[0] - start[0]) * ex + (point[1] - start[1]) * ey) < squared] + [snapper.vertex(end)]
        for a, b in zip(chain, chain[1:]):
            if a == b:
                continue
            key = (a, b) if a < b else (b, a)
            entry = counts.setdefault(key, [0, 0])
            entry[owner] += 1 if a < b else -1
    vertices = snapper.points
    segments = [(vertices[a], vertices[b], c[0], c[1]) for (a, b), c in counts.items() if c[0] or c[1]]
    keys = [(a, b) for (a, b), c in counts.items() if c[0] or c[1]]
    horizontal = _BandIndex(segments, 1)
    vertical = _BandIndex(segments, 0)

    def inside(winding_one, winding_two):
        a = (winding_one & 1 if even_one else winding_one != 0) != inverse_one
        b = (winding_two & 1 if even_two else winding_two != 0) != inverse_two
        return _op_result(operation, bool(a), bool(b))

    kept = []
    for index, (a, b, count_one, count_two) in enumerate(segments):
        mx, my = (a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5
        dx, dy = b[0] - a[0], b[1] - a[1]
        winding_one = winding_two = 0
        if abs(dy) >= abs(dx):
            for other in horizontal.candidates(my):
                if other == index:
                    continue
                (x0, y0), (x1, y1), c1, c2 = segments[other]
                if (y0 <= my < y1) or (y1 <= my < y0):
                    if x0 + (my - y0) * (x1 - x0) / (y1 - y0) > mx:
                        sign = 1 if y1 > y0 else -1
                        winding_one += c1 * sign
                        winding_two += c2 * sign
            sign = 1 if dy > 0 else -1
            plus = inside(winding_one, winding_two)
            minus = inside(winding_one + count_one * sign, winding_two + count_two * sign)
            if plus == minus:
                continue
            forward = dy > 0 if minus else dy < 0
        else:
            for other in vertical.candidates(mx):
                if other == index:
                    continue
                (x0, y0), (x1, y1), c1, c2 = segments[other]
                if (x0 <= mx < x1) or (x1 <= mx < x0):
                    if y0 + (mx - x0) * (y1 - y0) / (x1 - x0) > my:
                        sign = 1 if x1 < x0 else -1
                        winding_one += c1 * sign
                        winding_two += c2 * sign
            sign = 1 if dx < 0 else -1
            plus = inside(winding_one, winding_two)
            minus = inside(winding_one + count_one * sign, winding_two + count_two * sign)
            if plus == minus:
                continue
            forward = dx > 0 if plus else dx < 0
        start, end = keys[index]
        kept.append((start, end) if forward else (end, start))
    contours = _link_edges(kept, vertices)
    result = Path()
    for contour in contours:
        result._move_to(*contour[0])
        for point in contour[1:]:
            result._line_to(*point)
        result._close()
    result._fill = 3 if _op_result(operation, inverse_one, inverse_two) else 1
    return result


def _link_edges(edges, vertices):
    outgoing = {}
    for index, (start, _) in enumerate(edges):
        outgoing.setdefault(start, []).append(index)
    used = [False] * len(edges)
    order = sorted(range(len(edges)), key=lambda index: (vertices[edges[index][0]][1], vertices[edges[index][0]][0]))
    contours = []
    for first in order:
        if used[first]:
            continue
        used[first] = True
        chain = [edges[first][0]]
        current = first
        while True:
            start, end = edges[current]
            if end == chain[0]:
                break
            candidates = [candidate for candidate in outgoing.get(end, ()) if not used[candidate]]
            if not candidates:
                break
            ix, iy = vertices[end][0] - vertices[start][0], vertices[end][1] - vertices[start][1]

            def turn(candidate):
                ox = vertices[edges[candidate][1]][0] - vertices[end][0]
                oy = vertices[edges[candidate][1]][1] - vertices[end][1]
                return math.atan2(ix * oy - iy * ox, ix * ox + iy * oy)

            best = max(candidates, key=turn)
            used[best] = True
            chain.append(end)
            current = best
        points = _simplify([vertices[index] for index in chain])
        if len(points) >= 3:
            contours.append(points)
    return contours


def _simplify(points):
    changed = True
    while changed and len(points) >= 3:
        changed = False
        for index in range(len(points)):
            previous = points[index - 1]
            current = points[index]
            following = points[(index + 1) % len(points)]
            ax, ay = current[0] - previous[0], current[1] - previous[1]
            bx, by = following[0] - current[0], following[1] - current[1]
            cross = ax * by - ay * bx
            scale = math.hypot(ax, ay) * math.hypot(bx, by)
            if abs(cross) <= 1e-12 * scale and ax * bx + ay * by > 0:
                del points[index]
                changed = True
                break
    return points


def _clip_polygon(points, a, b, c):
    output = []
    count = len(points)
    for index in range(count):
        current = points[index]
        following = points[(index + 1) % count]
        current_value = a * current[0] + b * current[1] + c
        following_value = a * following[0] + b * following[1] + c
        if current_value >= 0:
            output.append(current)
        if (current_value >= 0) != (following_value >= 0):
            t = current_value / (current_value - following_value)
            output.append(_lerp(current, following, t))
    return output


def _perspective_clip(path, matrix):
    m = matrix._m
    a, b, c = m[_PERSP_0], m[_PERSP_1], _f32(m[_PERSP_2] - 0.05)
    magnitude = math.sqrt(a * a + b * b)
    if magnitude == 0:
        return None
    scale = 1.0 / magnitude
    a, b, c = a * scale, b * scale, c * scale
    if not _finite(_f32(a), _f32(b), _f32(c)):
        return Path()
    left, top, right, bottom = path._bounds()
    minimum = (left if a >= 0 else right, top if b >= 0 else bottom)
    maximum = (right if a >= 0 else left, bottom if b >= 0 else top)
    test = a * minimum[0] + b * minimum[1] + c
    sign = test * (a * maximum[0] + b * maximum[1] + c)
    if sign > 0:
        return None if test >= 0 else Path()
    clipped = Path()
    for contour in _flatten_contours(path, _CONIC_TOLERANCE):
        polygon = _clip_polygon(contour, a, b, c)
        if polygon:
            clipped._move_to(*polygon[0])
            for point in polygon[1:]:
                clipped._line_to(*point)
            clipped._line_to(*polygon[0])
    return clipped


@java_class('android.graphics.Path')
class Path(JavaObject):
    class Direction(Enum):
        __javaname__ = 'android.graphics.Path$Direction'

    class FillType(Enum):
        __javaname__ = 'android.graphics.Path$FillType'

    class Op(Enum):
        __javaname__ = 'android.graphics.Path$Op'

    def __init__(self, source=None):
        self._rewind()
        if source is not None:
            self._assign(source)

    def _rewind(self):
        self._verbs = []
        self._pts = array('f')
        self._weights = array('f')
        self._last_move = -1
        self._fill = 0

    def _assign(self, source):
        self._verbs = list(source._verbs)
        self._pts = array('f', source._pts)
        self._weights = array('f', source._weights)
        self._last_move = source._last_move
        self._fill = source._fill

    def _count_points(self):
        return len(self._pts) >> 1

    def _point(self, index):
        return self._pts[2 * index], self._pts[2 * index + 1]

    def _points(self):
        pts = self._pts
        return [(pts[i], pts[i + 1]) for i in range(0, len(pts), 2)]

    def _last_point(self):
        count = self._count_points()
        return self._point(count - 1) if count else None

    def _is_finite(self):
        return _finite(*self._pts)

    def _bounds(self):
        return _bounds_of(self._points())

    def _segments(self):
        pts = self._pts
        point = 0
        weight = 0
        for verb in self._verbs:
            if verb == _MOVE:
                yield verb, [(pts[2 * point], pts[2 * point + 1])], None
                point += 1
            elif verb == _CLOSE:
                yield verb, [], None
            else:
                count = _VERB_POINTS[verb]
                points = [(pts[2 * index], pts[2 * index + 1]) for index in range(point - 1, point + count)]
                conic_weight = None
                if verb == _CONIC:
                    conic_weight = self._weights[weight]
                    weight += 1
                yield verb, points, conic_weight
                point += count

    def _move_to(self, x, y):
        self._last_move = self._count_points()
        self._verbs.append(_MOVE)
        self._pts.append(x)
        self._pts.append(y)

    def _inject_move(self):
        if self._last_move < 0:
            if not self._verbs:
                x = y = 0.0
            else:
                x, y = self._point(~self._last_move)
            self._move_to(x, y)

    def _line_to(self, x, y):
        self._inject_move()
        self._verbs.append(_LINE)
        self._pts.append(x)
        self._pts.append(y)

    def _quad_to(self, x1, y1, x2, y2):
        self._inject_move()
        self._verbs.append(_QUAD)
        self._pts.extend((x1, y1, x2, y2))

    def _conic_to(self, x1, y1, x2, y2, weight):
        if not weight > 0:
            self._line_to(x2, y2)
        elif not _finite(weight):
            self._line_to(x1, y1)
            self._line_to(x2, y2)
        elif weight == 1:
            self._quad_to(x1, y1, x2, y2)
        else:
            self._inject_move()
            self._verbs.append(_CONIC)
            self._pts.extend((x1, y1, x2, y2))
            self._weights.append(weight)

    def _cubic_to(self, x1, y1, x2, y2, x3, y3):
        self._inject_move()
        self._verbs.append(_CUBIC)
        self._pts.extend((x1, y1, x2, y2, x3, y3))

    def _close(self):
        if self._verbs and self._verbs[-1] != _CLOSE:
            self._verbs.append(_CLOSE)
        if self._last_move >= 0:
            self._last_move = ~self._last_move

    def _relative_base(self):
        self._inject_move()
        return self._last_point()

    def _has_only_moves(self):
        return all(verb == _MOVE for verb in self._verbs)

    def _add_rect(self, left, top, right, bottom, direction, start):
        iterator = _PointIterator(_rect_points(left, top, right, bottom), direction == 0, start)
        self._move_to(*iterator.current())
        self._line_to(*iterator.next())
        self._line_to(*iterator.next())
        self._line_to(*iterator.next())
        self._close()

    def _add_oval(self, left, top, right, bottom, direction, start):
        clockwise = direction == 0
        oval = _PointIterator(_oval_points(left, top, right, bottom), clockwise, start)
        corners = _PointIterator(_rect_points(left, top, right, bottom), clockwise, start + (0 if clockwise else 1))
        self._move_to(*oval.current())
        for _ in range(4):
            corner = corners.next()
            point = oval.next()
            self._conic_to(corner[0], corner[1], point[0], point[1], _ROOT2_OVER2)
        self._close()

    def _add_rrect(self, rrect, direction, start=None):
        clockwise = direction == 0
        if start is None:
            start = 6 if clockwise else 7
        left, top, right, bottom = rrect.rect
        if rrect.type in (_RRect.RECT, _RRect.EMPTY):
            self._add_rect(left, top, right, bottom, direction, (start + 1) // 2)
            return
        if rrect.type == _RRect.OVAL:
            self._add_oval(left, top, right, bottom, direction, start // 2)
            return
        r = rrect.radii
        points = [(_f32(left + r[0][0]), top), (_f32(right - r[1][0]), top), (right, _f32(top + r[1][1])), (right, _f32(bottom - r[2][1])),
                  (_f32(right - r[2][0]), bottom), (_f32(left + r[3][0]), bottom), (left, _f32(bottom - r[3][1])), (left, _f32(top + r[0][1]))]
        starts_with_conic = (start & 1) == (1 if clockwise else 0)
        rounded = _PointIterator(points, clockwise, start)
        corners = _PointIterator(_rect_points(left, top, right, bottom), clockwise, start // 2 + (0 if clockwise else 1))
        self._move_to(*rounded.current())
        if starts_with_conic:
            for _ in range(3):
                corner = corners.next()
                point = rounded.next()
                self._conic_to(corner[0], corner[1], point[0], point[1], _ROOT2_OVER2)
                self._line_to(*rounded.next())
            corner = corners.next()
            point = rounded.next()
            self._conic_to(corner[0], corner[1], point[0], point[1], _ROOT2_OVER2)
        else:
            for _ in range(4):
                self._line_to(*rounded.next())
                corner = corners.next()
                point = rounded.next()
                self._conic_to(corner[0], corner[1], point[0], point[1], _ROOT2_OVER2)
        self._close()

    def _arc_to(self, left, top, right, bottom, start_angle, sweep_angle, force_move_to):
        width = _f32(right - left)
        height = _f32(bottom - top)
        if width < 0 or height < 0:
            return
        if not self._verbs:
            force_move_to = True
        if sweep_angle == 0 and (start_angle == 0 or start_angle == 360):
            lone = (right, _f32((top + bottom) * 0.5))
        elif width == 0 and height == 0:
            lone = (right, top)
        else:
            lone = None
        if lone is not None:
            if force_move_to:
                self._move_to(*lone)
            else:
                self._line_to(*lone)
            return
        start, stop, clockwise = _angles_to_unit_vectors(start_angle, sweep_angle)

        def add_point(point):
            last = self._last_point()
            if force_move_to:
                self._move_to(*point)
            elif last is None or abs(_f32(point[0]) - last[0]) > _NEARLY_ZERO or abs(_f32(point[1]) - last[1]) > _NEARLY_ZERO:
                self._line_to(*point)

        center_x = _f32((left + right) * 0.5)
        center_y = _f32((top + bottom) * 0.5)
        if start == stop:
            end_angle = _radians(_f32(start_angle + sweep_angle))
            add_point((center_x + width / 2 * _f32(math.cos(end_angle)), center_y + height / 2 * _f32(math.sin(end_angle))))
            return
        matrix = Matrix()
        matrix._set_scale(_f32(width * 0.5), _f32(height * 0.5))
        matrix._post_translate(center_x, center_y)
        conics = _build_unit_arc(start, stop, clockwise, matrix)
        if conics:
            add_point(conics[0][0][0])
            for points, weight in conics:
                self._conic_to(points[1][0], points[1][1], points[2][0], points[2][1], weight)
        else:
            add_point(matrix._map_xy(*stop))

    def _add_arc(self, left, top, right, bottom, start_angle, sweep_angle):
        if _rect_is_empty(left, top, right, bottom) or sweep_angle == 0:
            return
        if sweep_angle >= 360 or sweep_angle <= -360:
            over = _f32(start_angle / 90.0)
            rounded = float(math.floor(over + 0.5))
            if abs(_f32(over - rounded)) <= _NEARLY_ZERO:
                index = math.fmod(rounded + 1.0, 4.0)
                if index < 0:
                    index += 4.0
                self._add_oval(left, top, right, bottom, 0 if sweep_angle > 0 else 1, int(index))
                return
        self._arc_to(left, top, right, bottom, start_angle, sweep_angle, True)

    def _add_path(self, source, matrix):
        if not source._verbs:
            return
        if not matrix._has_perspective():
            offset = self._count_points()
            mapped = [matrix._map_xy(x, y) for x, y in source._points()]
            if source._last_move >= 0:
                last_move = offset + source._last_move
            else:
                last_move = offset + ~source._last_move
            self._verbs.extend(source._verbs)
            for x, y in mapped:
                self._pts.append(x)
                self._pts.append(y)
            self._weights.extend(source._weights)
            self._last_move = ~last_move if self._verbs[-1] == _CLOSE else last_move
            return
        for verb, points, weight in list(source._segments()):
            if verb == _MOVE:
                self._move_to(*matrix._map_xy(*points[0]))
            elif verb == _LINE:
                self._line_to(*matrix._map_xy(*points[1]))
            elif verb == _QUAD:
                self._quad_to(*(matrix._map_xy(*points[1]) + matrix._map_xy(*points[2])))
            elif verb == _CONIC:
                self._conic_to(*(matrix._map_xy(*points[1]) + matrix._map_xy(*points[2]) + (weight,)))
            elif verb == _CUBIC:
                self._cubic_to(*(matrix._map_xy(*points[1]) + matrix._map_xy(*points[2]) + matrix._map_xy(*points[3])))
            else:
                self._close()

    def _transform(self, matrix, destination):
        if matrix._type() == 0:
            if destination is not self:
                destination._assign(self)
            return
        if matrix._has_perspective():
            source = self
            clipped = _perspective_clip(self, matrix)
            if clipped is not None:
                source = clipped
            result = Path()
            result._fill = self._fill
            iterator = _PathIter(source)
            while True:
                verb, points = iterator.next()
                if verb == _DONE:
                    break
                if verb == _MOVE:
                    result._move_to(*points[0])
                elif verb == _LINE:
                    result._line_to(*points[1])
                elif verb == _QUAD:
                    result._conic_to(points[1][0], points[1][1], points[2][0], points[2][1], _transform_weight(points, 1.0, matrix))
                elif verb == _CONIC:
                    result._conic_to(points[1][0], points[1][1], points[2][0], points[2][1], _transform_weight(points, iterator.weight, matrix))
                elif verb == _CUBIC:
                    for piece in _subdivide_cubic(points, 2):
                        result._cubic_to(*(piece[1] + piece[2] + piece[3]))
                else:
                    result._close()
            mapped = array('f')
            for x, y in result._points():
                mapped.extend(matrix._map_xy(x, y))
            result._pts = mapped
            destination._assign(result)
            return
        mapped = array('f')
        for x, y in self._points():
            mapped.extend(matrix._map_xy(x, y))
        if destination is not self:
            destination._verbs = list(self._verbs)
            destination._weights = array('f', self._weights)
            destination._last_move = self._last_move
            destination._fill = self._fill
        destination._pts = mapped

    def _is_convex(self):
        if not self._is_finite():
            return False
        points = self._points()
        point_count = len(points)
        leading = 0
        for verb in self._verbs:
            if verb != _MOVE:
                break
            leading += 1
        skip = leading - 1
        if self._last_move >= 0:
            if self._last_move == point_count - 1:
                index = len(self._verbs) - 1
                while index > 0 and self._verbs[index - 1] == _MOVE:
                    index -= 1
                    point_count -= 1
            elif self._last_move != skip:
                return False
        start = max(skip, 0)
        if not _Convexicator.by_sign(points[start:point_count]):
            return False
        contours = 0
        needs_close = False
        state = _Convexicator()
        for verb, segment, _ in self._segments():
            if contours == 0:
                if verb == _MOVE:
                    state.set_move(segment[0])
                else:
                    contours = 1
                    needs_close = True
            if contours == 1:
                if verb in (_CLOSE, _MOVE):
                    if not state.close():
                        return False
                    needs_close = False
                    contours = 2
                else:
                    for point in segment[1:]:
                        if not state.add_point(point):
                            return False
            elif verb != _MOVE:
                return False
        if needs_close and not state.close():
            return False
        if state.direction is None and not _rect_is_empty(*self._bounds()):
            return state.reversals < 3
        return True

    def _rect_contour(self):
        corners = 0
        line_start = (0.0, 0.0)
        first_point = None
        last_point = None
        first_corner = third_corner = None
        directions = [-1] * 5
        closed_or_moved = False
        auto_close = False
        point_index = 0
        for verb in self._verbs:
            if verb in (_CLOSE, _LINE):
                if verb == _CLOSE:
                    auto_close = True
                    line_end = first_point
                else:
                    last_point = self._point(point_index)
                    line_end = last_point
                    point_index += 1
                delta = (line_end[0] - line_start[0], line_end[1] - line_start[1])
                if delta[0] and delta[1]:
                    return None
                if not _finite(*delta):
                    return None
                if line_start == line_end:
                    continue
                direction = (1 if delta[0] != 0 else 0) | ((1 if delta[0] > 0 or delta[1] > 0 else 0) << 1)
                if corners == 0:
                    directions[0] = direction
                    corners = 1
                    closed_or_moved = False
                    line_start = line_end
                    continue
                if closed_or_moved:
                    return None
                if auto_close and direction == directions[0]:
                    continue
                closed_or_moved = auto_close
                if directions[corners - 1] == direction:
                    if corners == 3 and verb == _LINE:
                        third_corner = line_end
                    line_start = line_end
                    continue
                directions[corners] = direction
                corners += 1
                if corners == 2:
                    first_corner = line_start
                elif corners == 3:
                    if directions[0] ^ directions[2] != 2:
                        return None
                    third_corner = line_end
                elif corners == 4:
                    if directions[1] ^ directions[3] != 2:
                        return None
                else:
                    return None
                line_start = line_end
            elif verb == _MOVE:
                point = self._point(point_index)
                point_index += 1
                if not corners:
                    first_point = point
                else:
                    close = (first_point[0] - last_point[0], first_point[1] - last_point[1])
                    if close[0] and close[1]:
                        return None
                line_start = point
                closed_or_moved = True
            else:
                return None
        if corners < 3 or corners > 4:
            return None
        close = (first_point[0] - last_point[0], first_point[1] - last_point[1])
        if close[0] and close[1]:
            return None
        return (min(first_corner[0], third_corner[0]), min(first_corner[1], third_corner[1]),
                max(first_corner[0], third_corner[0]), max(first_corner[1], third_corner[1]))

    def _approximate(self, acceptable_error):
        error_squared = _f32(acceptable_error * acceptable_error)
        error_conic = _f32(acceptable_error / 2)
        points = []
        lengths = []

        def add_move(point):
            lengths.append(lengths[-1] if lengths else 0.0)
            points.append(point)

        def add_line(point):
            if not points:
                points.append((0.0, 0.0))
                lengths.append(0.0)
            elif points[-1] == point:
                return
            lengths.append(_f32(lengths[-1] + _distance(points[-1], point)))
            points.append(point)

        def add_bezier(curve, function, error, double_check):
            ts = [0.0, 1.0]
            values = [function(curve, 0.0), function(curve, 1.0)]
            index = 0
            while index + 1 < len(ts):
                while True:
                    middle_t = _f32((ts[index + 1] + ts[index]) / 2)
                    middle = function(curve, middle_t)
                    need = _subdivision_error(values[index], values[index + 1], middle) > error
                    if not need and double_check:
                        quarter_t = _f32((middle_t + ts[index]) / 2)
                        if _subdivision_error(values[index], middle, function(curve, quarter_t)) > error:
                            double_check = False
                            need = True
                    if not need or middle_t in (ts[index], ts[index + 1]):
                        break
                    ts.insert(index + 1, middle_t)
                    values.insert(index + 1, middle)
                index += 1
            for value in values:
                add_line(value)

        iterator = _PathIter(self)
        while True:
            verb, segment = iterator.next()
            if verb == _DONE:
                break
            if verb == _MOVE:
                add_move(segment[0])
            elif verb == _CLOSE:
                add_line(segment[0])
            elif verb == _LINE:
                add_line(segment[1])
            elif verb == _QUAD:
                add_bezier(segment, _quad_point, error_squared, False)
            elif verb == _CUBIC:
                add_bezier(segment, _cubic_point, error_squared, True)
            else:
                quads = _conic_to_quads(segment, iterator.weight, error_conic)
                for index in range(0, len(quads) - 1, 2):
                    add_bezier(quads[index:index + 3], _quad_point, error_conic, False)
        if not points:
            add_move(self._point(0) if len(self._verbs) == 1 else (0.0, 0.0))
        total = lengths[-1]
        if total == 0:
            points.append(points[-1])
            lengths.append(1.0)
            total = 1.0
        result = []
        for point, length in zip(points, lengths):
            result.extend((_f32(length / total), _f32(point[0]), _f32(point[1])))
        return result

    def reset(self):
        fill = self._fill
        self._rewind()
        self._fill = fill

    def rewind(self):
        self._rewind()

    def set(self, source):
        if source is self:
            return
        if source is None:
            raise _npe()
        self._assign(source)

    def op(self, *arguments):
        if len(arguments) == 2:
            first, second, operation = self, arguments[0], arguments[1]
        else:
            first, second, operation = arguments
        if first is None or second is None:
            raise _npe()
        operation = _ordinal(operation)
        if not first._is_finite() or not second._is_finite():
            return False
        self._assign(_boolean(first, second, operation))
        return True

    def isConvex(self):
        return self._is_convex()

    def getFillType(self):
        return Path.FillType._constants[self._fill]

    def setFillType(self, fill_type):
        self._fill = _ordinal(fill_type)

    def isInverseFillType(self):
        return bool(self._fill & 2)

    def toggleInverseFillType(self):
        self._fill ^= 2

    def isEmpty(self):
        return not self._verbs

    def isRect(self, rect):
        found = self._rect_contour()
        if found is None:
            return False
        if rect is not None:
            _store_rect(rect, *found)
        return True

    def computeBounds(self, bounds, exact=True):
        if bounds is None:
            raise _npe()
        _store_rect(bounds, *self._bounds())

    def incReserve(self, extra_point_count):
        return None

    def moveTo(self, x, y):
        self._move_to(x, y)

    def rMoveTo(self, dx, dy):
        last = self._last_point() or (0.0, 0.0)
        self._move_to(_f32(last[0] + _f32(dx)), _f32(last[1] + _f32(dy)))

    def lineTo(self, x, y):
        self._line_to(x, y)

    def rLineTo(self, dx, dy):
        x, y = self._relative_base()
        self._line_to(_f32(x + _f32(dx)), _f32(y + _f32(dy)))

    def quadTo(self, x1, y1, x2, y2):
        self._quad_to(x1, y1, x2, y2)

    def rQuadTo(self, dx1, dy1, dx2, dy2):
        x, y = self._relative_base()
        self._quad_to(_f32(x + _f32(dx1)), _f32(y + _f32(dy1)), _f32(x + _f32(dx2)), _f32(y + _f32(dy2)))

    def conicTo(self, x1, y1, x2, y2, weight):
        self._conic_to(x1, y1, x2, y2, _f32(weight))

    def rConicTo(self, dx1, dy1, dx2, dy2, weight):
        x, y = self._relative_base()
        self._conic_to(_f32(x + _f32(dx1)), _f32(y + _f32(dy1)), _f32(x + _f32(dx2)), _f32(y + _f32(dy2)), _f32(weight))

    def cubicTo(self, x1, y1, x2, y2, x3, y3):
        self._cubic_to(x1, y1, x2, y2, x3, y3)

    def rCubicTo(self, dx1, dy1, dx2, dy2, dx3, dy3):
        x, y = self._relative_base()
        self._cubic_to(_f32(x + _f32(dx1)), _f32(y + _f32(dy1)), _f32(x + _f32(dx2)), _f32(y + _f32(dy2)), _f32(x + _f32(dx3)), _f32(y + _f32(dy3)))

    def arcTo(self, *arguments):
        if len(arguments) == 7:
            left, top, right, bottom, start, sweep, force = arguments
            left, top, right, bottom = (_f32(value) for value in (left, top, right, bottom))
        else:
            left, top, right, bottom = _rect_of(arguments[0])
            start, sweep = arguments[1], arguments[2]
            force = arguments[3] if len(arguments) == 4 else False
        self._arc_to(left, top, right, bottom, _f32(start), _f32(sweep), bool(force))

    def close(self):
        self._close()

    def addRect(self, *arguments):
        if len(arguments) == 2:
            left, top, right, bottom = _rect_of(arguments[0])
        else:
            left, top, right, bottom = (_f32(value) for value in arguments[:4])
        self._add_rect(left, top, right, bottom, _ordinal(arguments[-1]), 0)

    def addOval(self, *arguments):
        if len(arguments) == 2:
            left, top, right, bottom = _rect_of(arguments[0])
        else:
            left, top, right, bottom = (_f32(value) for value in arguments[:4])
        self._add_oval(left, top, right, bottom, _ordinal(arguments[-1]), 1)

    def addCircle(self, x, y, radius, direction):
        x, y, radius = _f32(x), _f32(y), _f32(radius)
        direction = _ordinal(direction)
        if radius > 0:
            self._add_oval(_f32(x - radius), _f32(y - radius), _f32(x + radius), _f32(y + radius), direction, 1)

    def addArc(self, *arguments):
        if len(arguments) == 3:
            left, top, right, bottom = _rect_of(arguments[0])
            start, sweep = arguments[1], arguments[2]
        else:
            left, top, right, bottom = (_f32(value) for value in arguments[:4])
            start, sweep = arguments[4], arguments[5]
        self._add_arc(left, top, right, bottom, _f32(start), _f32(sweep))

    def addRoundRect(self, *arguments):
        if len(arguments) in (3, 4):
            if arguments[0] is None:
                raise _npe('need rect parameter' if len(arguments) == 3 else None)
            rect = _rect_of(arguments[0])
            rest = arguments[1:]
        else:
            rect = tuple(_f32(value) for value in arguments[:4])
            rest = arguments[4:]
        direction = _ordinal(rest[-1])
        rrect = _RRect()
        if len(rest) == 2:
            radii = rest[0]
            if radii is None:
                raise _npe()
            if len(radii) < 8:
                raise _aioobe('radii[] needs 8 values')
            rrect.set_rect_radii(*(rect + ([_f32(radii[index]) for index in range(8)],)))
        else:
            radius_x, radius_y = _f32(rest[0]), _f32(rest[1])
            if radius_x < 0 or radius_y < 0:
                return
            rrect.set_rect_xy(*(rect + (radius_x, radius_y)))
        self._add_rrect(rrect, direction)

    def addPath(self, source, *arguments):
        if source is None:
            raise _npe()
        snapshot = Path(source)
        matrix = Matrix()
        if len(arguments) == 1:
            if arguments[0] is None:
                raise _npe()
            matrix = arguments[0]
        elif len(arguments) == 2:
            matrix._set_translate(_f32(arguments[0]), _f32(arguments[1]))
        self._add_path(snapshot, matrix)

    def offset(self, dx, dy, destination=None):
        target = self
        if destination is not None:
            destination.set(self)
            target = destination
        matrix = Matrix()
        matrix._set_translate(_f32(dx), _f32(dy))
        target._transform(matrix, target)

    def setLastPoint(self, dx, dy):
        count = self._count_points()
        if count == 0:
            self._move_to(dx, dy)
        else:
            self._pts[2 * count - 2] = dx
            self._pts[2 * count - 1] = dy

    def transform(self, matrix, destination=None):
        if matrix is None:
            raise _npe()
        self._transform(matrix, self if destination is None else destination)

    def approximate(self, acceptable_error):
        if acceptable_error < 0:
            raise _exc('java.lang.IllegalArgumentException', 'AcceptableError must be greater than or equal to 0')
        return jvm.array_type('float')(self._approximate(_f32(acceptable_error)))

    def isInterpolatable(self, other):
        if other is None:
            raise _npe()
        return len(self._pts) == len(other._pts) and self._verbs == other._verbs and self._weights == other._weights

    def interpolate(self, other, t, result):
        if not self.isInterpolatable(other):
            return False
        if result is None:
            raise _npe()
        weight = _f32(1 - _f32(t))
        verbs = list(self._verbs)
        weights = array('f', self._weights)
        last_move = self._last_move
        points = array('f', (end + (start - end) * weight for start, end in zip(self._pts, other._pts)))
        result._rewind()
        result._verbs = verbs
        result._weights = weights
        result._last_move = last_move
        result._pts = points
        return True

    def set_segments(self, segments, fill_type_ordinal):
        fill = int(fill_type_ordinal)
        if not 0 <= fill <= 3:
            raise _exc('java.lang.IllegalArgumentException', 'fill type ordinal %d' % fill)
        self._rewind()
        self._fill = fill
        for segment in segments:
            kind = segment[0]
            if kind == 'move':
                self._move_to(segment[1], segment[2])
            elif kind == 'line':
                self._line_to(segment[1], segment[2])
            elif kind == 'quad':
                self._quad_to(*segment[1:5])
            elif kind == 'conic':
                self._conic_to(segment[1], segment[2], segment[3], segment[4], _f32(segment[5]))
            elif kind == 'cubic':
                self._cubic_to(*segment[1:7])
            elif kind == 'close':
                self._close()
            else:
                raise _exc('java.lang.IllegalArgumentException', 'unknown segment %r' % (kind,))

    def iter_segments(self, keep_conics=False):
        for verb, points, weight in self._segments():
            if verb == _MOVE:
                yield ('move',) + points[0]
            elif verb == _LINE:
                yield ('line',) + points[1]
            elif verb == _QUAD:
                yield ('quad',) + points[1] + points[2]
            elif verb == _CUBIC:
                yield ('cubic',) + points[1] + points[2] + points[3]
            elif verb == _CONIC and keep_conics:
                yield ('conic',) + points[1] + points[2] + (weight,)
            elif verb == _CONIC:
                quads = _conic_to_quads(points, weight, _CONIC_TOLERANCE)
                for index in range(1, len(quads) - 1, 2):
                    yield ('quad',) + quads[index] + quads[index + 1]
            else:
                yield ('close',)

    def bounds(self):
        return self._bounds()


def _subdivide_cubic(points, level):
    if level <= 0:
        return [points]
    chopped = _chop_cubic(points, 0.5)
    return _subdivide_cubic(chopped[:4], level - 1) + _subdivide_cubic(chopped[3:], level - 1)


def _subdivision_error(start, end, middle):
    x_error = _f32(middle[0] - _f32((end[0] + start[0]) / 2))
    y_error = _f32(middle[1] - _f32((end[1] + start[1]) / 2))
    return _f32(x_error * x_error + y_error * y_error)


def _quad_point(points, t):
    one_minus = 1 - t
    (x0, y0), (x1, y1), (x2, y2) = points
    return (_f32(one_minus * (one_minus * x0 + t * x1) + t * (one_minus * x1 + t * x2)),
            _f32(one_minus * (one_minus * y0 + t * y1) + t * (one_minus * y1 + t * y2)))


def _cubic_point(points, t):
    one_minus = 1 - t
    a, b, c, d = one_minus ** 3, 3 * one_minus * one_minus * t, 3 * one_minus * t * t, t ** 3
    return (_f32(a * points[0][0] + b * points[1][0] + c * points[2][0] + d * points[3][0]),
            _f32(a * points[0][1] + b * points[1][1] + c * points[2][1] + d * points[3][1]))


_enumerate(Path.Direction, ('CW', 'CCW'))
_enumerate(Path.FillType, ('WINDING', 'EVEN_ODD', 'INVERSE_WINDING', 'INVERSE_EVEN_ODD'))
_enumerate(Path.Op, ('DIFFERENCE', 'INTERSECT', 'UNION', 'XOR', 'REVERSE_DIFFERENCE'))


_SEG_LINE, _SEG_QUAD, _SEG_CUBIC, _SEG_CONIC = range(4)


def _t_value(t):
    return _f32(t * _T_SCALE)


def _quad_too_curvy(points, tolerance):
    dx = _f32(points[1][0] * 0.5) - _f32(_f32(points[0][0] + points[2][0]) * 0.25)
    dy = _f32(points[1][1] * 0.5) - _f32(_f32(points[0][1] + points[2][1]) * 0.25)
    return max(abs(dx), abs(dy)) > tolerance


def _conic_too_curvy(first, middle, last, tolerance):
    dx = middle[0] - (first[0] + last[0]) * 0.5
    dy = middle[1] - (first[1] + last[1]) * 0.5
    return max(abs(dx), abs(dy)) > tolerance


def _cubic_too_curvy(points, tolerance):
    p0, p1, p2, p3 = points
    for point, fraction in ((p1, 1.0 / 3), (p2, 2.0 / 3)):
        x = p0[0] + (p3[0] - p0[0]) * fraction
        y = p0[1] + (p3[1] - p0[1]) * fraction
        if max(abs(x - point[0]), abs(y - point[1])) > tolerance:
            return True
    return False


class _ContourMeasure(object):
    def __init__(self, segments, points, length, closed):
        self.segments = segments
        self.points = points
        self.length = length
        self.closed = closed
        self.distances = [segment[0] for segment in segments]

    def _segment_points(self, segment):
        index, kind = segment[1], segment[2]
        return self.points[index:index + (2, 3, 4, 4)[kind]]

    def _distance_to_segment(self, distance):
        index = bisect.bisect_left(self.distances, distance)
        if index >= len(self.segments):
            index = len(self.segments) - 1
        segment = self.segments[index]
        start_t = 0.0
        start_d = 0.0
        if index > 0:
            previous = self.segments[index - 1]
            start_d = previous[0]
            if previous[1] == segment[1]:
                start_t = _t_value(previous[3])
        t = _f32(start_t + _f32(_t_value(segment[3]) - start_t) * _div(_f32(distance - start_d), _f32(segment[0] - start_d)))
        return index, t

    @staticmethod
    def _pos_tan(points, kind, t):
        if kind == _SEG_LINE:
            position = _lerp(points[0], points[1], t)
            tangent = (points[1][0] - points[0][0], points[1][1] - points[0][1])
        elif kind == _SEG_QUAD:
            position = _quad_eval(points, t)
            tangent = _quad_tangent(points, t)
        elif kind == _SEG_CONIC:
            conic = (points[0], points[2], points[3])
            position = _conic_eval(conic, points[1][0], t)
            tangent = _conic_tangent(conic, points[1][0], t)
        else:
            position = _cubic_eval(points, t)
            tangent = _cubic_tangent(points, t)
        return (_f32(position[0]), _f32(position[1])), _normalize(*tangent)

    def pos_tan(self, distance):
        if distance != distance:
            return None
        if distance < 0:
            distance = 0.0
        elif distance > self.length:
            distance = self.length
        index, t = self._distance_to_segment(distance)
        if t != t:
            return None
        segment = self.segments[index]
        return self._pos_tan(self._segment_points(segment), segment[2], t)

    def matrix(self, distance, flags):
        result = self.pos_tan(distance)
        if result is None:
            return None
        position, tangent = result
        matrix = Matrix()
        if flags & 2:
            matrix._set_sin_cos(tangent[1], tangent[0], 0.0, 0.0)
        if flags & 1:
            matrix._post_translate(position[0], position[1])
        return matrix

    @staticmethod
    def _segment_to(points, kind, start_t, stop_t, destination):
        if start_t == stop_t:
            if destination._verbs:
                destination._line_to(*destination._last_point())
            return
        if kind == _SEG_LINE:
            if stop_t == 1:
                destination._line_to(*points[1])
            else:
                destination._line_to(*_lerp(points[0], points[1], stop_t))
        elif kind == _SEG_QUAD:
            if start_t == 0:
                if stop_t == 1:
                    destination._quad_to(*(points[1] + points[2]))
                else:
                    chopped = _chop_quad(points, stop_t)
                    destination._quad_to(*(chopped[1] + chopped[2]))
            else:
                chopped = _chop_quad(points, start_t)
                if stop_t == 1:
                    destination._quad_to(*(chopped[3] + chopped[4]))
                else:
                    again = _chop_quad(chopped[2:], (stop_t - start_t) / (1 - start_t))
                    destination._quad_to(*(again[1] + again[2]))
        elif kind == _SEG_CONIC:
            conic = [points[0], points[2], points[3]]
            weight = points[1][0]
            if start_t == 0:
                if stop_t == 1:
                    destination._conic_to(*(conic[1] + conic[2] + (weight,)))
                else:
                    pair = _conic_chop_at(conic, weight, stop_t)
                    if pair is not None:
                        destination._conic_to(*(pair[0][0][1] + pair[0][0][2] + (pair[0][1],)))
            elif stop_t == 1:
                pair = _conic_chop_at(conic, weight, start_t)
                if pair is not None:
                    destination._conic_to(*(pair[1][0][1] + pair[1][0][2] + (pair[1][1],)))
            else:
                piece, piece_weight = _conic_chop_range(conic, weight, start_t, stop_t)
                destination._conic_to(*(piece[1] + piece[2] + (piece_weight,)))
        else:
            if start_t == 0:
                if stop_t == 1:
                    destination._cubic_to(*(points[1] + points[2] + points[3]))
                else:
                    chopped = _chop_cubic(points, stop_t)
                    destination._cubic_to(*(chopped[1] + chopped[2] + chopped[3]))
            else:
                chopped = _chop_cubic(points, start_t)
                if stop_t == 1:
                    destination._cubic_to(*(chopped[4] + chopped[5] + chopped[6]))
                else:
                    again = _chop_cubic(chopped[3:], (stop_t - start_t) / (1 - start_t))
                    destination._cubic_to(*(again[1] + again[2] + again[3]))

    def segment(self, start_d, stop_d, destination, start_with_move_to):
        if start_d < 0:
            start_d = 0.0
        if stop_d > self.length:
            stop_d = self.length
        if not start_d <= stop_d:
            return False
        if not self.segments:
            return False
        index, start_t = self._distance_to_segment(start_d)
        if not _finite(start_t):
            return False
        stop_index, stop_t = self._distance_to_segment(stop_d)
        if not _finite(stop_t):
            return False
        segment = self.segments[index]
        stop_segment = self.segments[stop_index]
        if start_with_move_to:
            position = self._pos_tan(self._segment_points(segment), segment[2], start_t)[0]
            destination._move_to(*position)
        if segment[1] == stop_segment[1]:
            self._segment_to(self._segment_points(segment), segment[2], start_t, stop_t, destination)
        else:
            while True:
                self._segment_to(self._segment_points(segment), segment[2], start_t, 1.0, destination)
                point_index = segment[1]
                while self.segments[index][1] == point_index:
                    index += 1
                segment = self.segments[index]
                start_t = 0.0
                if segment[1] >= stop_segment[1]:
                    break
            self._segment_to(self._segment_points(segment), segment[2], 0.0, stop_t, destination)
        return True


class _ContourMeasureIter(object):
    def __init__(self, path, force_closed, res_scale=1.0):
        self._items = list(path._segments()) if path is not None else []
        self._position = 0
        self._force_closed = force_closed
        self._tolerance = 0.5 * (1.0 / res_scale)

    def _line(self, segments, p0, p1, distance, point_index):
        d = _distance(p0, p1)
        previous = distance
        distance = _f32(distance + d)
        if distance > previous:
            segments.append((distance, point_index, _SEG_LINE, _MAX_T))
        return distance

    def _quad(self, segments, points, distance, minimum, maximum, point_index):
        if (maximum - minimum) >> 10 and _quad_too_curvy(points, self._tolerance):
            half = (minimum + maximum) >> 1
            chopped = _chop_quad(points, 0.5)
            distance = self._quad(segments, chopped[:3], distance, minimum, half, point_index)
            return self._quad(segments, chopped[2:], distance, half, maximum, point_index)
        d = _distance(points[0], points[2])
        previous = distance
        distance = _f32(distance + d)
        if distance > previous:
            segments.append((distance, point_index, _SEG_QUAD, maximum))
        return distance

    def _conic(self, segments, conic, weight, distance, minimum, minimum_point, maximum, maximum_point, point_index):
        half = (minimum + maximum) >> 1
        half_point = _conic_eval(conic, weight, _t_value(half))
        if not _finite(*half_point):
            return distance
        if (maximum - minimum) >> 10 and _conic_too_curvy(minimum_point, half_point, maximum_point, self._tolerance):
            distance = self._conic(segments, conic, weight, distance, minimum, minimum_point, half, half_point, point_index)
            return self._conic(segments, conic, weight, distance, half, half_point, maximum, maximum_point, point_index)
        d = _distance(minimum_point, maximum_point)
        previous = distance
        distance = _f32(distance + d)
        if distance > previous:
            segments.append((distance, point_index, _SEG_CONIC, maximum))
        return distance

    def _cubic(self, segments, points, distance, minimum, maximum, point_index):
        if (maximum - minimum) >> 10 and _cubic_too_curvy(points, self._tolerance):
            half = (minimum + maximum) >> 1
            chopped = _chop_cubic(points, 0.5)
            distance = self._cubic(segments, chopped[:4], distance, minimum, half, point_index)
            return self._cubic(segments, chopped[3:], distance, half, maximum, point_index)
        d = _distance(points[0], points[3])
        previous = distance
        distance = _f32(distance + d)
        if distance > previous:
            segments.append((distance, point_index, _SEG_CUBIC, maximum))
        return distance

    def _build(self):
        point_index = -1
        distance = 0.0
        seen_close = self._force_closed
        seen_move = False
        segments = []
        points = []
        while self._position < len(self._items):
            verb, segment, weight = self._items[self._position]
            if seen_move and verb == _MOVE:
                break
            self._position += 1
            if verb == _MOVE:
                point_index += 1
                points.append(segment[0])
                seen_move = True
            elif verb == _LINE:
                previous = distance
                distance = self._line(segments, segment[0], segment[1], distance, point_index)
                if distance > previous:
                    points.append(segment[1])
                    point_index += 1
            elif verb == _QUAD:
                previous = distance
                distance = self._quad(segments, segment, distance, 0, _MAX_T, point_index)
                if distance > previous:
                    points.extend(segment[1:])
                    point_index += 2
            elif verb == _CONIC:
                previous = distance
                distance = self._conic(segments, segment, weight, distance, 0, segment[0], _MAX_T, segment[2], point_index)
                if distance > previous:
                    points.append((weight, 0.0))
                    points.extend(segment[1:])
                    point_index += 3
            elif verb == _CUBIC:
                previous = distance
                distance = self._cubic(segments, segment, distance, 0, _MAX_T, point_index)
                if distance > previous:
                    points.extend(segment[1:])
                    point_index += 3
            else:
                seen_close = True
        if not _finite(distance) or not segments:
            return None
        if seen_close:
            previous = distance
            first = points[0]
            distance = self._line(segments, points[point_index], first, distance, point_index)
            if distance > previous:
                points.append(first)
        return _ContourMeasure(segments, points, distance, seen_close)

    def next(self):
        while self._position < len(self._items):
            contour = self._build()
            if contour is not None:
                return contour
        return None


@java_class('android.graphics.PathMeasure')
class PathMeasure(JavaObject):
    POSITION_MATRIX_FLAG = 0x01
    TANGENT_MATRIX_FLAG = 0x02

    def __init__(self, path=None, force_closed=False):
        self.setPath(path, force_closed)

    def setPath(self, path, force_closed):
        self._iterator = _ContourMeasureIter(path, bool(force_closed))
        self._contour = self._iterator.next()

    def getLength(self):
        return Float32(self._contour.length if self._contour is not None else 0.0)

    def getPosTan(self, distance, position, tangent):
        if (position is not None and len(position) < 2) or (tangent is not None and len(tangent) < 2):
            raise _aioobe()
        if self._contour is None:
            return False
        result = self._contour.pos_tan(_f32(distance))
        if result is None:
            return False
        if position is not None:
            position[0], position[1] = result[0]
        if tangent is not None:
            tangent[0], tangent[1] = result[1]
        return True

    def getMatrix(self, distance, matrix, flags):
        if matrix is None:
            raise _npe()
        if self._contour is None:
            return False
        result = self._contour.matrix(_f32(distance), int(flags))
        if result is None:
            return False
        matrix._copy(result)
        return True

    def getSegment(self, start_d, stop_d, destination, start_with_move_to):
        if destination is None:
            raise _npe()
        length = self._contour.length if self._contour is not None else 0.0
        start_d, stop_d = _f32(start_d), _f32(stop_d)
        if start_d < 0:
            start_d = 0.0
        if stop_d > length:
            stop_d = length
        if start_d >= stop_d:
            return False
        return self._contour is not None and self._contour.segment(start_d, stop_d, destination, bool(start_with_move_to))

    def isClosed(self):
        return self._contour is not None and self._contour.closed

    def nextContour(self):
        self._contour = self._iterator.next()
        return self._contour is not None


class StrokeRec(object):
    FILL = 'FILL'
    HAIRLINE = 'HAIRLINE'
    STROKE = 'STROKE'
    STROKE_AND_FILL = 'STROKE_AND_FILL'

    def __init__(self, width, style=None, cap=None):
        self.width = _f32(width)
        name = style if isinstance(style, str) or style is None else style.name()
        if name == 'FILL':
            self.style = StrokeRec.FILL
        elif name == 'FILL_AND_STROKE':
            self.style = StrokeRec.FILL if self.width == 0 else StrokeRec.STROKE_AND_FILL
        else:
            self.style = StrokeRec.HAIRLINE if self.width == 0 else StrokeRec.STROKE
        self.cap = cap if isinstance(cap, str) or cap is None else cap.name()

    def is_fill(self):
        return self.style == StrokeRec.FILL

    def is_hairline(self):
        return self.style == StrokeRec.HAIRLINE

    def set_fill(self):
        self.style = StrokeRec.FILL
        self.width = -1.0


@java_class('android.graphics.PathEffect')
class PathEffect(JavaObject):
    def _valid(self):
        return False

    def _effect(self, destination, source, rec, special_lines):
        return False

    def _apply(self, destination, source, rec, special_lines):
        if not self._valid():
            return False
        if destination is source:
            temporary = Path()
            if self._effect(temporary, source, rec, special_lines):
                destination._assign(temporary)
                return True
            return False
        return self._effect(destination, source, rec, special_lines)

    def filter(self, path, stroke_width, style=None):
        if path is None:
            raise _npe()
        destination = Path()
        if self._apply(destination, path, StrokeRec(stroke_width, style), False):
            return destination
        return None

    def filter_path(self, destination, source, rec):
        return self._apply(destination, source, rec, True)


def _corner_step(a, b, radius):
    distance = _distance(a, b)
    step = (b[0] - a[0], b[1] - a[1])
    if distance <= radius * 2:
        return (step[0] * 0.5, step[1] * 0.5), False
    scale = radius / distance
    return (step[0] * scale, step[1] * scale), True


@java_class('android.graphics.CornerPathEffect')
class CornerPathEffect(PathEffect):
    def __init__(self, radius):
        self._radius = _f32(radius)

    def _valid(self):
        return _finite(self._radius) and self._radius > 0

    def _effect(self, destination, source, rec, special_lines):
        iterator = _PathIter(source)
        previous_verb = _DONE
        move_to = (0.0, 0.0)
        last_corner = (0.0, 0.0)
        first_step = (0.0, 0.0)
        step = (0.0, 0.0)
        previous_valid = True
        while True:
            verb, points = iterator.next()
            if verb == _MOVE:
                if previous_verb == _LINE:
                    destination._line_to(*last_corner)
                if iterator.is_closed_contour():
                    move_to = points[0]
                    previous_valid = False
                else:
                    destination._move_to(*points[0])
                    previous_valid = True
            elif verb == _LINE:
                step, draw = _corner_step(points[0], points[1], self._radius)
                if not previous_valid:
                    destination._move_to(move_to[0] + step[0], move_to[1] + step[1])
                    previous_valid = True
                else:
                    destination._quad_to(points[0][0], points[0][1], points[0][0] + step[0], points[0][1] + step[1])
                if draw:
                    destination._line_to(points[1][0] - step[0], points[1][1] - step[1])
                last_corner = points[1]
                previous_valid = True
            elif verb in (_QUAD, _CONIC, _CUBIC):
                if not previous_valid:
                    destination._move_to(*points[0])
                    previous_valid = True
                if verb == _QUAD:
                    destination._quad_to(*(points[1] + points[2]))
                elif verb == _CONIC:
                    destination._conic_to(*(points[1] + points[2] + (iterator.weight,)))
                else:
                    destination._cubic_to(*(points[1] + points[2] + points[3]))
                last_corner = points[-1]
                first_step = (0.0, 0.0)
            elif verb == _CLOSE:
                if first_step[0] or first_step[1]:
                    destination._quad_to(last_corner[0], last_corner[1], last_corner[0] + first_step[0], last_corner[1] + first_step[1])
                destination._close()
                previous_valid = False
            else:
                if previous_valid:
                    destination._line_to(*last_corner)
                return True
            if previous_verb == _MOVE:
                first_step = step
            previous_verb = verb


_MAX_DASH_COUNT = 1000000


@java_class('android.graphics.DashPathEffect')
class DashPathEffect(PathEffect):
    def __init__(self, intervals, phase):
        if intervals is None:
            raise _npe()
        if len(intervals) < 2:
            raise _aioobe()
        count = len(intervals) & ~1
        self._intervals = [_f32(intervals[index]) for index in range(count)]
        phase = _f32(phase)
        total = 0.0
        valid = True
        for interval in self._intervals:
            if interval < 0:
                valid = False
            total = _f32(total + interval)
        self._is_valid = valid and total > 0 and _finite(phase, total)
        if not self._is_valid:
            return
        self._interval_length = total
        if phase < 0:
            phase = -phase
            if phase > total:
                phase = _f32(math.fmod(phase, total))
            phase = _f32(total - phase)
            if phase == total:
                phase = 0.0
        elif phase >= total:
            phase = _f32(math.fmod(phase, total))
        self._phase = phase
        self._initial_length, self._initial_index = self._first_interval(phase)

    def _first_interval(self, phase):
        for index, gap in enumerate(self._intervals):
            if phase > gap or (phase == gap and gap):
                phase = _f32(phase - gap)
            else:
                return _f32(gap - phase), index
        return self._intervals[0], 0

    def _valid(self):
        return self._is_valid

    def _special_line(self, source, rec, interval_count):
        if not source._verbs or rec.is_hairline() or rec.cap != 'BUTT':
            return None
        if len(source._verbs) != 2 or source._verbs[0] != _MOVE or source._verbs[1] != _LINE:
            return None
        p0, p1 = source._point(0), source._point(1)
        length = _distance(p0, p1)
        tangent = (p1[0] - p0[0], p1[1] - p0[1])
        if tangent == (0.0, 0.0):
            return None
        inverse = 1.0 / length
        tangent = (tangent[0] * inverse, tangent[1] * inverse)
        normal = (tangent[1] * rec.width * 0.5, -tangent[0] * rec.width * 0.5)
        if math.isnan(length * interval_count / self._interval_length):
            return None
        rec.set_fill()
        return p0, length, tangent, normal

    @staticmethod
    def _line_segment(line, d0, d1, destination):
        origin, length, tangent, normal = line
        if d1 > length:
            d1 = length
        x0, y0 = origin[0] + tangent[0] * d0, origin[1] + tangent[1] * d0
        x1, y1 = origin[0] + tangent[0] * d1, origin[1] + tangent[1] * d1
        destination._move_to(x0 + normal[0], y0 + normal[1])
        destination._line_to(x1 + normal[0], y1 + normal[1])
        destination._line_to(x1 - normal[0], y1 - normal[1])
        destination._line_to(x0 - normal[0], y0 - normal[1])

    def _effect(self, destination, source, rec, special_lines):
        if rec.style in (StrokeRec.FILL, StrokeRec.STROKE_AND_FILL):
            return False
        intervals = self._intervals
        count = len(intervals)
        line = self._special_line(source, rec, count >> 1) if special_lines else None
        iterator = _ContourMeasureIter(source, False)
        contour = iterator.next()
        dash_count = 0.0
        while contour is not None:
            skip_first = contour.closed
            added = False
            length = contour.length
            index = self._initial_index
            dash_count += length * (count >> 1) / self._interval_length
            if dash_count > _MAX_DASH_COUNT:
                destination._rewind()
                return False
            distance = 0.0
            dash_length = float(self._initial_length)
            while distance < length:
                added = False
                if index % 2 == 0 and not skip_first:
                    added = True
                    if line is not None:
                        self._line_segment(line, _f32(distance), _f32(distance + dash_length), destination)
                    else:
                        contour.segment(_f32(distance), _f32(distance + dash_length), destination, True)
                distance += dash_length
                skip_first = False
                index += 1
                if index == count:
                    index = 0
                dash_length = intervals[index]
            if contour.closed and self._initial_index % 2 == 0 and self._initial_length >= 0:
                contour.segment(0.0, self._initial_length, destination, not added)
            contour = iterator.next()
        return True


@java_class('android.graphics.PathDashPathEffect')
class PathDashPathEffect(PathEffect):
    class Style(Enum):
        __javaname__ = 'android.graphics.PathDashPathEffect$Style'

    def __init__(self, shape, advance, phase, style):
        if shape is None:
            raise _npe()
        advance, phase = _f32(advance), _f32(phase)
        self._style = _ordinal(style)
        self._path = Path(shape)
        self._is_valid = advance > 0 and _finite(advance, phase) and not shape.isEmpty()
        if not self._is_valid:
            return
        if phase < 0:
            phase = -phase
            if phase > advance:
                phase = _f32(math.fmod(phase, advance))
        else:
            if phase > advance:
                phase = _f32(math.fmod(phase, advance))
            phase = _f32(advance - phase)
        if phase >= advance:
            phase = 0.0
        self._advance = advance
        self._initial_offset = phase

    def _valid(self):
        return self._is_valid

    def _morph_points(self, points, contour, distance):
        result = []
        for sx, sy in points:
            found = contour.pos_tan(_f32(distance + sx))
            if found is None:
                return None
            position, tangent = found
            matrix = Matrix()
            matrix._set_sin_cos(tangent[1], tangent[0], 0.0, 0.0)
            matrix._pre_translate(-sx, 0.0)
            matrix._post_translate(position[0], position[1])
            result.append(matrix._map_xy(sx, sy))
        return result

    def _morph(self, destination, contour, distance):
        iterator = _PathIter(self._path)
        while True:
            verb, points = iterator.next()
            if verb == _DONE:
                return
            if verb == _MOVE:
                mapped = self._morph_points(points, contour, distance)
                if mapped is not None:
                    destination._move_to(*mapped[0])
            elif verb in (_LINE, _QUAD):
                if verb == _LINE:
                    points = [points[0], ((points[0][0] + points[1][0]) * 0.5, (points[0][1] + points[1][1]) * 0.5), points[1]]
                mapped = self._morph_points(points[1:], contour, distance)
                if mapped is not None:
                    destination._quad_to(*(mapped[0] + mapped[1]))
            elif verb == _CONIC:
                mapped = self._morph_points(points[1:], contour, distance)
                if mapped is not None:
                    destination._conic_to(*(mapped[0] + mapped[1] + (iterator.weight,)))
            elif verb == _CUBIC:
                mapped = self._morph_points(points[1:], contour, distance)
                if mapped is not None:
                    destination._cubic_to(*(mapped[0] + mapped[1] + mapped[2]))
            else:
                destination._close()

    def _next(self, destination, distance, contour):
        if self._style == 0:
            found = contour.pos_tan(distance)
            if found is not None:
                matrix = Matrix()
                matrix._set_translate(*found[0])
                destination._add_path(self._path, matrix)
        elif self._style == 1:
            matrix = contour.matrix(distance, 3)
            if matrix is not None:
                destination._add_path(self._path, matrix)
        else:
            self._morph(destination, contour, distance)
        return self._advance

    def _effect(self, destination, source, rec, special_lines):
        iterator = _ContourMeasureIter(source, False)
        contour = iterator.next()
        while contour is not None:
            governor = 100000
            length = contour.length
            distance = self._initial_offset
            while distance < length:
                governor -= 1
                if governor < 0:
                    break
                delta = self._next(destination, distance, contour)
                if delta <= 0:
                    break
                distance = _f32(distance + delta)
            if governor < 0:
                return False
            contour = iterator.next()
        return True


@java_class('android.graphics.DiscretePathEffect')
class DiscretePathEffect(PathEffect):
    def __init__(self, segment_length, deviation):
        self._segment_length = _f32(segment_length)
        self._deviation = _f32(deviation)
        self._is_valid = _finite(self._segment_length, self._deviation) and self._segment_length > _NEARLY_ZERO

    def _valid(self):
        return self._is_valid

    def _effect(self, destination, source, rec, special_lines):
        fill = rec.is_fill()
        iterator = _ContourMeasureIter(source, fill)
        contour = iterator.next()
        length = contour.length if contour is not None else 0.0
        seed = _round_int(length) & 0xffffffff
        state = [(seed ^ (((seed << 16) | (seed >> 16)) & 0xffffffff)) & 0xffffffff]

        def random():
            state[0] = (state[0] * 1664525 + 1013904223) & 0xffffffff
            signed = state[0] - (1 << 32) if state[0] & 0x80000000 else state[0]
            return (signed >> 15) / 65536.0

        def perturb(point, tangent, scale):
            x, y, _ = _set_length(tangent[1], -tangent[0], scale)
            return point[0] + x, point[1] + y

        while contour is not None:
            length = contour.length
            if self._segment_length * (2 + fill) > length:
                contour.segment(0.0, length, destination, True)
            else:
                count = min(_round_int(length / self._segment_length), 100000)
                delta = _f32(length / count)
                distance = 0.0
                if contour.closed:
                    count -= 1
                    distance = _f32(distance + delta / 2)
                found = contour.pos_tan(distance)
                if found is not None:
                    destination._move_to(*perturb(found[0], found[1], _f32(random() * self._deviation)))
                count -= 1
                while count >= 0:
                    distance = _f32(distance + delta)
                    found = contour.pos_tan(distance)
                    if found is not None:
                        destination._line_to(*perturb(found[0], found[1], _f32(random() * self._deviation)))
                    count -= 1
                if contour.closed:
                    destination._close()
            contour = iterator.next()
        return True


def _resolve_pair(first, second):
    if first is None or second is None:
        raise _npe()
    return first, second


@java_class('android.graphics.ComposePathEffect')
class ComposePathEffect(PathEffect):
    def __init__(self, outer, inner):
        self._outer, self._inner = _resolve_pair(outer, inner)

    def _valid(self):
        return self._outer._valid() or self._inner._valid()

    def _effect(self, destination, source, rec, special_lines):
        if not self._outer._valid():
            return self._inner._effect(destination, source, rec, special_lines)
        if not self._inner._valid():
            return self._outer._effect(destination, source, rec, special_lines)
        temporary = Path()
        pointer = source
        if self._inner._effect(temporary, source, rec, special_lines):
            pointer = temporary
        return self._outer._effect(destination, pointer, rec, special_lines)


@java_class('android.graphics.SumPathEffect')
class SumPathEffect(PathEffect):
    def __init__(self, first, second):
        self._first, self._second = _resolve_pair(first, second)

    def _valid(self):
        return self._first._valid() or self._second._valid()

    def _effect(self, destination, source, rec, special_lines):
        if not self._first._valid():
            return self._second._effect(destination, source, rec, special_lines)
        if not self._second._valid():
            return self._first._effect(destination, source, rec, special_lines)
        first = self._first._effect(destination, source, rec, special_lines)
        second = self._second._effect(destination, source, rec, special_lines)
        return first or second


_enumerate(PathDashPathEffect.Style, ('TRANSLATE', 'ROTATE', 'MORPH'))

_SENTINEL = 0x7FFFFFFF


def _span_op(first, second, operation):
    xs = sorted(set(first) | set(second))
    result = []
    for left, right in zip(xs, xs[1:]):
        inside_first = _span_contains(first, left)
        inside_second = _span_contains(second, left)
        if _region_result(operation, inside_first, inside_second):
            if result and result[-1] == left:
                result[-1] = right
            else:
                result.extend((left, right))
    return tuple(result)


def _span_contains(spans, x):
    index = bisect.bisect_right(spans, x)
    return index % 2 == 1


def _region_result(operation, a, b):
    if operation == 5:
        return b
    return _op_result(operation, a, b)


def _band_spans(bands, y):
    for top, bottom, spans in bands:
        if top <= y < bottom:
            return spans
        if top > y:
            break
    return ()


def _normalize_bands(rows):
    bands = []
    for top, bottom, spans in rows:
        if not spans or top >= bottom:
            continue
        if bands and bands[-1][1] == top and bands[-1][2] == spans:
            bands[-1] = (bands[-1][0], bottom, spans)
        else:
            bands.append((top, bottom, spans))
    return tuple(bands)


def _band_op(first, second, operation):
    ys = sorted(set(value for band in first for value in band[:2]) | set(value for band in second for value in band[:2]))
    rows = []
    for top, bottom in zip(ys, ys[1:]):
        spans = _span_op(_band_spans(first, top), _band_spans(second, top), operation)
        rows.append((top, bottom, spans))
    return _normalize_bands(rows)


def _rect_bands(left, top, right, bottom):
    if left >= right or top >= bottom or right == _SENTINEL or bottom == _SENTINEL:
        return ()
    return ((top, bottom, (left, right)),)


def _scan_path(path, clip):
    clip_left, clip_top, clip_right, clip_bottom = clip
    inverse = bool(path._fill & 2)
    even_odd = bool(path._fill & 1)
    edges = []
    for contour in _flatten_contours(path, _SCAN_TOLERANCE):
        for index in range(len(contour)):
            (x0, y0), (x1, y1) = contour[index], contour[(index + 1) % len(contour)]
            if y0 == y1:
                continue
            winding = 1
            if y0 > y1:
                x0, y0, x1, y1 = x1, y1, x0, y0
                winding = -1
            first_row = int(math.floor(y0 - 0.5)) + 1
            last_row = int(math.floor(y1 - 0.5))
            if first_row > last_row:
                continue
            edges.append((first_row, last_row, x0, y0, (x1 - x0) / (y1 - y0), winding))
    if inverse:
        top, bottom = clip_top, clip_bottom
    elif edges:
        top = max(clip_top, min(edge[0] for edge in edges))
        bottom = min(clip_bottom, max(edge[1] for edge in edges) + 1)
    else:
        return ()
    edges.sort(key=lambda edge: edge[0])
    active = []
    position = 0
    rows = []
    for row in range(top, bottom):
        while position < len(edges) and edges[position][0] <= row:
            active.append(edges[position])
            position += 1
        active = [edge for edge in active if edge[1] >= row]
        center = row + 0.5
        crossings = sorted((edge[2] + (center - edge[3]) * edge[4], edge[5]) for edge in active if edge[0] <= row)
        spans = []
        winding = 0
        left = 0
        for x, direction in crossings:
            before = winding
            winding += direction
            inside_before = (before & 1) if even_odd else before != 0
            inside_after = (winding & 1) if even_odd else winding != 0
            if not inside_before and inside_after:
                left = _round_int(x)
            elif inside_before and not inside_after:
                right = _round_int(x)
                if right > left:
                    if spans and spans[-1] >= left:
                        spans[-1] = max(spans[-1], right)
                    else:
                        spans.extend((left, right))
        spans = tuple(spans)
        if inverse:
            spans = _span_op((clip_left, clip_right), spans, 0)
        else:
            spans = _span_op(spans, (clip_left, clip_right), 1)
        rows.append((row, row + 1, spans))
    return _normalize_bands(rows)


class _BoundaryEdge(object):
    def __init__(self, x, y0, y1):
        self.x = x
        self.y0 = y0
        self.y1 = y1
        self.flags = 0
        self.next = None

    def top(self):
        return min(self.y0, self.y1)


def _find_link(edges, base_index):
    base = edges[base_index]
    if base.flags == 3:
        return
    if not base.flags & 1:
        index = base_index
        while True:
            index += 1
            edge = edges[index]
            if not edge.flags & 2 and base.y0 == edge.y1:
                edge.next = base
                edge.flags |= 2
                break
    if not base.flags & 2:
        index = base_index
        while True:
            index += 1
            edge = edges[index]
            if not edge.flags & 1 and base.y1 == edge.y0:
                base.next = edge
                edge.flags |= 1
                break
    base.flags = 3


def _extract_boundary(edges, path):
    index = 0
    while edges[index].flags == 0:
        index += 1
    base = edges[index]
    previous = base
    edge = base.next
    count = 1
    path._move_to(float(previous.x), float(previous.y0))
    previous.flags = 0
    while True:
        if previous.x != edge.x or previous.y1 != edge.y0:
            path._line_to(float(previous.x), float(previous.y1))
            path._line_to(float(edge.x), float(edge.y0))
        previous = edge
        edge = edge.next
        count += 1
        previous.flags = 0
        if edge is base:
            break
    path._line_to(float(previous.x), float(previous.y1))
    path._close()
    return count


@java_class('android.graphics.Region')
class Region(JavaObject):
    class Op(Enum):
        __javaname__ = 'android.graphics.Region$Op'

    def __init__(self, *arguments):
        self._bands = ()
        if len(arguments) == 1:
            source = arguments[0]
            if source is None:
                raise _npe()
            if isinstance(source, Region):
                self._bands = source._bands
            else:
                self._bands = _rect_bands(*self._int_rect(source))
        elif len(arguments) == 4:
            self._bands = _rect_bands(*(int(value) for value in arguments))

    @staticmethod
    def _int_rect(rect):
        if rect is None:
            raise _npe()
        return int(rect.left), int(rect.top), int(rect.right), int(rect.bottom)

    def _bounds(self):
        if not self._bands:
            return 0, 0, 0, 0
        left = min(band[2][0] for band in self._bands)
        right = max(band[2][-1] for band in self._bands)
        return left, self._bands[0][0], right, self._bands[-1][1]

    def _is_rect(self):
        return len(self._bands) == 1 and len(self._bands[0][2]) == 2

    def _rects(self):
        return [(spans[index], top, spans[index + 1], bottom) for top, bottom, spans in self._bands for index in range(0, len(spans), 2)]

    def _operand(self, value):
        if isinstance(value, Region):
            return value._bands
        return _rect_bands(*self._int_rect(value))

    def setEmpty(self):
        self._bands = ()

    def set(self, *arguments):
        if len(arguments) == 1:
            source = arguments[0]
            if source is None:
                raise _npe()
            self._bands = source._bands if isinstance(source, Region) else _rect_bands(*self._int_rect(source))
        else:
            self._bands = _rect_bands(*(int(value) for value in arguments))
        return bool(self._bands)

    def setPath(self, path, clip):
        if path is None or clip is None:
            raise _npe()
        if not clip._bands or not path._is_finite() or not path._verbs:
            self._bands = clip._bands if path._fill & 2 else ()
            return bool(self._bands)
        bands = _scan_path(path, clip._bounds())
        if not clip._is_rect():
            bands = _band_op(bands, clip._bands, 1)
        self._bands = bands
        return bool(self._bands)

    def isEmpty(self):
        return not self._bands

    def isRect(self):
        return self._is_rect()

    def isComplex(self):
        return bool(self._bands) and not self._is_rect()

    def getBounds(self, rect=None):
        if rect is None:
            from onegram.emulation.android_graphics_rect import Rect
            result = Rect()
            _store_rect(result, *self._bounds())
            return result
        _store_rect(rect, *self._bounds())
        return bool(self._bands)

    def getBoundaryPath(self, path=None):
        target = Path() if path is None else path
        if self._bands:
            if self._is_rect():
                left, top, right, bottom = self._bounds()
                target._add_rect(float(left), float(top), float(right), float(bottom), 0, 0)
            else:
                edges = []
                for left, top, right, bottom in self._rects():
                    edges.append(_BoundaryEdge(left, bottom, top))
                    edges.append(_BoundaryEdge(right, top, bottom))
                edges.sort(key=lambda edge: (edge.x, edge.top()))
                for index in range(len(edges)):
                    _find_link(edges, index)
                count = len(edges)
                while count > 0:
                    count -= _extract_boundary(edges, target)
        if path is None:
            return target
        return bool(self._bands)

    def contains(self, x, y):
        x, y = int(x), int(y)
        return _span_contains(_band_spans(self._bands, y), x)

    def quickContains(self, *arguments):
        left, top, right, bottom = self._int_rect(arguments[0]) if len(arguments) == 1 else (int(value) for value in arguments)
        bounds = self._bounds()
        return (left < right and top < bottom and self._is_rect() and bounds[0] <= left and bounds[1] <= top
                and bounds[2] >= right and bounds[3] >= bottom)

    def quickReject(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], Region):
            other = arguments[0]
            if not self._bands or not other._bands:
                return True
            left, top, right, bottom = other._bounds()
        else:
            left, top, right, bottom = self._int_rect(arguments[0]) if len(arguments) == 1 else (int(value) for value in arguments)
            if not self._bands or left >= right or top >= bottom:
                return True
        bounds = self._bounds()
        return not (left < bounds[2] and bounds[0] < right and top < bounds[3] and bounds[1] < bottom)

    def translate(self, dx, dy, destination=None):
        dx, dy = int(dx), int(dy)
        bands = tuple((top + dy, bottom + dy, tuple(x + dx for x in spans)) for top, bottom, spans in self._bands)
        (self if destination is None else destination)._bands = bands

    def union(self, rect):
        return self.op(rect, Region.Op.UNION)

    def op(self, *arguments):
        operation = _ordinal(arguments[-1])
        operands = arguments[:-1]
        if len(operands) == 4:
            first, second = self._bands, _rect_bands(*(int(value) for value in operands))
        elif len(operands) == 1:
            if operands[0] is None:
                raise _npe()
            first, second = self._bands, self._operand(operands[0])
        else:
            if operands[0] is None or operands[1] is None:
                raise _npe()
            first, second = self._operand(operands[0]), self._operand(operands[1])
        self._bands = _band_op(first, second, operation)
        return bool(self._bands)

    def equals(self, other):
        return isinstance(other, Region) and self._bands == other._bands

    def toString(self):
        return 'SkRegion(' + ''.join('(%d,%d,%d,%d)' % rect for rect in self._rects()) + ')'


_enumerate(Region.Op, ('DIFFERENCE', 'INTERSECT', 'UNION', 'XOR', 'REVERSE_DIFFERENCE', 'REPLACE'))


@java_class('android.graphics.RegionIterator')
class RegionIterator(JavaObject):
    def __init__(self, region):
        if region is None:
            raise _npe()
        self._rects = region._rects()
        self._index = 0

    def next(self, rect):
        if rect is None:
            raise _npe('The Rect must be provided')
        if self._index >= len(self._rects):
            return False
        _store_rect(rect, *self._rects[self._index])
        self._index += 1
        return True
