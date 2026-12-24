import math

from onegram.emulation.android_graphics_geometry import (
    _CLOSE, _CONIC, _CUBIC, _DONE, _LINE, _MOVE, _NEARLY_ZERO, _QUAD, _ROOT2_OVER2, _SCALE_MASK, _SCALE_X, _SCALE_Y, _SKEW_X,
    _SKEW_Y, _TRANS_X, _TRANS_Y, _TRANSLATE_MASK, _VERB_POINTS, Matrix, Path, _RRect, _div, _f32, _finite, _rect_is_empty,
    _set_length)

BUTT_CAP, ROUND_CAP, SQUARE_CAP = range(3)
MITER_JOIN, ROUND_JOIN, BEVEL_JOIN = range(3)
FILL_STYLE, STROKE_STYLE, STROKE_AND_FILL_STYLE = range(3)

_SQRT2 = _f32(1.41421356)
_ONE_OVER_SQRT2 = _f32(0.707106781)
_PI = _f32(3.14159265)
_CUBE_ROOT_POWER = _f32(0.3333333)
_CUBIC_LINE_SLOP = _f32(0.00001)
_QUAD_CURVATURE_SLOP = _f32(0.000005)
_CUSP_PRECISION = _f32(1e-8)

_TANGENT_LIMIT, _CUBIC_LIMIT, _CONIC_LIMIT, _QUAD_LIMIT = range(4)
_RECURSIVE_LIMITS = (5 * 3, 26 * 3, 11 * 3, 11 * 3)

_OUTER, _INNER = 1, -1
_SPLIT_RESULT, _DEGENERATE_RESULT, _QUAD_RESULT = range(3)
_POINT_REDUCTION, _LINE_REDUCTION, _QUAD_REDUCTION, _DEGENERATE_REDUCTION, _DEGENERATE2_REDUCTION, _DEGENERATE3_REDUCTION = range(6)
_NEARLY_180, _SHARP, _SHALLOW, _NEARLY_LINE = range(4)
_EMPTY_CONTOUR, _AFTER_MOVE, _AFTER_PRIMITIVE = range(3)

_QUADRANT_POINTS = ((1.0, 0.0), (1.0, 1.0), (0.0, 1.0), (-1.0, 1.0), (-1.0, 0.0), (-1.0, -1.0), (0.0, -1.0), (1.0, -1.0))


def _min(a, b):
    return a if a < b else b


def _max(a, b):
    return a if b < a else b


def _pin(value, low, high):
    clamped = _min(value, high)
    return clamped if low < clamped else low


def _equal(a, b):
    return a[0] == b[0] and a[1] == b[1]


def _sub(a, b):
    return _f32(a[0] - b[0]), _f32(a[1] - b[1])


def _add(a, b):
    return _f32(a[0] + b[0]), _f32(a[1] + b[1])


def _scaled(vector, scale):
    return _f32(vector[0] * scale), _f32(vector[1] * scale)


def _twice(vector):
    return _f32(vector[0] + vector[0]), _f32(vector[1] + vector[1])


def _dot(a, b):
    return _f32(_f32(a[0] * b[0]) + _f32(a[1] * b[1]))


def _cross(a, b):
    return _f32(_f32(a[0] * b[1]) - _f32(a[1] * b[0]))


def _distance_sqd(a, b):
    delta = _sub(a, b)
    return _dot(delta, delta)


def _can_normalize(vector):
    return _finite(vector[0], vector[1]) and (vector[0] != 0 or vector[1] != 0)


def _degenerate_vector(vector):
    return not _can_normalize(vector)


def _equals_within_tolerance(a, b):
    return not _can_normalize(_sub(a, b))


def _points_within_dist(near, far, limit):
    return _distance_sqd(near, far) <= _f32(limit * limit)


def _lerp_scalar(start, end, t):
    return _f32(_f32(start * _f32(1 - t)) + _f32(end * t))


def _interp(a, b, t):
    return _f32(a[0] + _f32(_f32(b[0] - a[0]) * t)), _f32(a[1] + _f32(_f32(b[1] - a[1]) * t))


def _horner2(a, b, c, t):
    return _f32(_f32(_f32(_f32(a * t) + b) * t) + c)


def _horner3(a, b, c, d, t):
    return _f32(_f32(_f32(_f32(_f32(_f32(a * t) + b) * t) + c) * t) + d)


def _quad_poly(a, b, c, t):
    return _horner2(a[0], b[0], c[0], t), _horner2(a[1], b[1], c[1], t)


def _eval_quad(quad, t):
    p0, p1, p2 = quad
    b = _twice(_sub(p1, p0))
    a = _add(_sub(p2, _twice(p1)), p0)
    return _quad_poly(a, b, p0, t)


def _eval_quad_tangent(quad, t):
    p0, p1, p2 = quad
    if (t == 0 and _equal(p0, p1)) or (t == 1 and _equal(p1, p2)):
        return _sub(p2, p0)
    b = _sub(p1, p0)
    a = _sub(_sub(p2, p1), b)
    return _twice((_f32(_f32(a[0] * t) + b[0]), _f32(_f32(a[1] * t) + b[1])))


def _cubic_a(cubic):
    p0, p1, p2, p3 = cubic
    return _sub(_add(p3, _scaled(_sub(p1, p2), 3)), p0)


def _cubic_b(cubic):
    p0, p1, p2 = cubic[0], cubic[1], cubic[2]
    return _add(_sub(p2, _twice(p1)), p0)


def _eval_cubic(cubic, t):
    a = _cubic_a(cubic)
    b = _scaled(_cubic_b(cubic), 3)
    c = _scaled(_sub(cubic[1], cubic[0]), 3)
    d = cubic[0]
    return _horner3(a[0], b[0], c[0], d[0], t), _horner3(a[1], b[1], c[1], d[1], t)


def _eval_cubic_derivative(cubic, t):
    return _quad_poly(_cubic_a(cubic), _twice(_cubic_b(cubic)), _sub(cubic[1], cubic[0]), t)


def _eval_cubic_tangent(cubic, t):
    p0, p1, p2, p3 = cubic
    if (t == 0 and _equal(p0, p1)) or (t == 1 and _equal(p2, p3)):
        tangent = _sub(p2, p0) if t == 0 else _sub(p3, p1)
        if not tangent[0] and not tangent[1]:
            tangent = _sub(p3, p0)
        return tangent
    return _eval_cubic_derivative(cubic, t)


def _chop_cubic(cubic, t):
    p0, p1, p2, p3 = cubic
    ab = _interp(p0, p1, t)
    bc = _interp(p1, p2, t)
    cd = _interp(p2, p3, t)
    abc = _interp(ab, bc, t)
    bcd = _interp(bc, cd, t)
    return [p0, ab, abc, _interp(abc, bcd, t), bcd, cd, p3]


def _eval_conic(conic, weight, t):
    p0, p1, p2 = conic
    p1w = _scaled(p1, weight)
    numerator_a = _add(_sub(p2, _twice(p1w)), p0)
    numerator_b = _twice(_sub(p1w, p0))
    weight_minus_one = _f32(weight - 1)
    denominator_b = _f32(weight_minus_one + weight_minus_one)
    denominator = _horner2(_f32(0.0 - denominator_b), denominator_b, 1.0, t)
    numerator = _quad_poly(numerator_a, numerator_b, p0, t)
    return _f32(_div(numerator[0], denominator)), _f32(_div(numerator[1], denominator))


def _eval_conic_tangent(conic, weight, t):
    p0, p1, p2 = conic
    if (t == 0 and _equal(p0, p1)) or (t == 1 and _equal(p1, p2)):
        return _sub(p2, p0)
    p20 = _sub(p2, p0)
    p10 = _sub(p1, p0)
    c = _scaled(p10, weight)
    a = _sub(_scaled(p20, weight), p20)
    b = _sub(_sub(p20, c), c)
    return _quad_poly(a, b, c, t)


def _valid_unit_divide(numerator, denominator):
    if numerator < 0:
        numerator = -numerator
        denominator = -denominator
    if denominator == 0 or numerator == 0 or numerator >= denominator:
        return None
    ratio = _f32(numerator / denominator)
    if ratio != ratio or ratio == 0:
        return None
    return ratio


def _find_unit_quad_roots(a, b, c):
    if a == 0:
        root = _valid_unit_divide(-c, b)
        return [] if root is None else [root]
    discriminant = b * b - 4 * a * c
    if discriminant < 0:
        return []
    r = _f32(math.sqrt(discriminant))
    if not math.isfinite(r):
        return []
    q = _f32(-_f32(b - r) / 2) if b < 0 else _f32(-_f32(b + r) / 2)
    roots = []
    for numerator, denominator in ((q, a), (c, q)):
        root = _valid_unit_divide(numerator, denominator)
        if root is not None:
            roots.append(root)
    if len(roots) == 2:
        if roots[0] > roots[1]:
            roots.reverse()
        elif roots[0] == roots[1]:
            roots.pop()
    return roots


def _collapse_duplicates(values):
    result = [values[0]]
    for value in values[1:]:
        if value != result[-1]:
            result.append(value)
    return result


def _solve_cubic_poly(coefficients):
    if abs(coefficients[0]) <= _NEARLY_ZERO:
        return _find_unit_quad_roots(coefficients[1], coefficients[2], coefficients[3])
    inverse = _f32(1.0 / coefficients[0])
    a = _f32(coefficients[1] * inverse)
    b = _f32(coefficients[2] * inverse)
    c = _f32(coefficients[3] * inverse)
    q = _f32(_f32(_f32(a * a) - _f32(b * 3)) / 9)
    r = _f32(_f32(_f32(_f32(_f32(_f32(2 * a) * a) * a) - _f32(_f32(9 * a) * b)) + _f32(27 * c)) / 54)
    q3 = _f32(_f32(q * q) * q)
    r2_minus_q3 = _f32(_f32(r * r) - q3)
    a_over_3 = _f32(a / 3)
    if r2_minus_q3 < 0:
        theta = _f32(math.acos(_pin(_f32(r / _f32(math.sqrt(q3))), -1.0, 1.0)))
        minus_2_root_q = _f32(-2 * _f32(math.sqrt(q)))
        two_pi = _f32(2 * _PI)
        values = sorted(_pin(_f32(_f32(minus_2_root_q * _f32(math.cos(_f32(angle / 3)))) - a_over_3), 0.0, 1.0)
                        for angle in (theta, _f32(theta + two_pi), _f32(theta - two_pi)))
        return _collapse_duplicates(values)
    root = _f32(_f32(abs(r) + _f32(math.sqrt(r2_minus_q3))) ** _CUBE_ROOT_POWER)
    if r > 0:
        root = -root
    if root != 0:
        root = _f32(root + _f32(q / root))
    return [_pin(_f32(root - a_over_3), 0.0, 1.0)]


def _f1_dot_f2(p0, p1, p2, p3):
    a = _f32(p1 - p0)
    b = _f32(_f32(p2 - _f32(2 * p1)) + p0)
    c = _f32(_f32(p3 + _f32(3 * _f32(p1 - p2))) - p0)
    return _f32(c * c), _f32(_f32(3 * b) * c), _f32(_f32(_f32(2 * b) * b) + _f32(c * a)), _f32(a * b)


def _find_cubic_max_curvature(cubic):
    x = _f1_dot_f2(*(point[0] for point in cubic))
    y = _f1_dot_f2(*(point[1] for point in cubic))
    return _solve_cubic_poly([_f32(x[index] + y[index]) for index in range(4)])


def _find_quad_max_curvature(quad):
    ax, ay = _sub(quad[1], quad[0])
    bx = _f32(_f32(_f32(quad[0][0] - quad[1][0]) - quad[1][0]) + quad[2][0])
    by = _f32(_f32(_f32(quad[0][1] - quad[1][1]) - quad[1][1]) + quad[2][1])
    numerator = -_dot((ax, ay), (bx, by))
    denominator = _dot((bx, by), (bx, by))
    if denominator < 0:
        numerator = -numerator
        denominator = -denominator
    if numerator <= 0:
        return 0.0
    if numerator >= denominator:
        return 1.0
    return _f32(numerator / denominator)


def _find_cubic_inflections(cubic):
    ax, ay = _sub(cubic[1], cubic[0])
    bx = _f32(_f32(cubic[2][0] - _f32(2 * cubic[1][0])) + cubic[0][0])
    by = _f32(_f32(cubic[2][1] - _f32(2 * cubic[1][1])) + cubic[0][1])
    cx = _f32(_f32(cubic[3][0] + _f32(3 * _f32(cubic[1][0] - cubic[2][0]))) - cubic[0][0])
    cy = _f32(_f32(cubic[3][1] + _f32(3 * _f32(cubic[1][1] - cubic[2][1]))) - cubic[0][1])
    return _find_unit_quad_roots(_cross((bx, by), (cx, cy)), _cross((ax, ay), (cx, cy)), _cross((ax, ay), (bx, by)))


def _on_same_side(cubic, test_index, line_index):
    origin = cubic[line_index]
    line = _sub(cubic[line_index + 1], origin)
    crosses = [_cross(line, _sub(cubic[test_index + index], origin)) for index in range(2)]
    return _f32(crosses[0] * crosses[1]) >= 0


def _cubic_precision(cubic):
    total = _f32(_distance_sqd(cubic[1], cubic[0]) + _distance_sqd(cubic[2], cubic[1]))
    return _f32(_f32(total + _distance_sqd(cubic[3], cubic[2])) * _CUSP_PRECISION)


def _find_cubic_cusp(cubic):
    if _equal(cubic[0], cubic[1]) or _equal(cubic[2], cubic[3]):
        return -1.0
    if _on_same_side(cubic, 0, 2) or _on_same_side(cubic, 2, 0):
        return -1.0
    for t in _find_cubic_max_curvature(cubic):
        if 0 >= t or t >= 1:
            continue
        derivative = _eval_cubic_derivative(cubic, t)
        if _dot(derivative, derivative) < _cubic_precision(cubic):
            return t
    return -1.0


def _build_unit_arc(start, stop, clockwise, user_matrix):
    x = _dot(start, stop)
    y = _cross(start, stop)
    if abs(y) <= _NEARLY_ZERO and x > 0 and ((y >= 0 and clockwise) or (y <= 0 and not clockwise)):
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
    conics = [(_QUADRANT_POINTS[index * 2:index * 2 + 3], _ROOT2_OVER2) for index in range(quadrant)]
    final = (x, y)
    last = _QUADRANT_POINTS[quadrant * 2]
    dot = _dot(last, final)
    if dot < 1:
        cos_half = _f32(math.sqrt(_f32(_f32(1 + dot) / 2)))
        off_curve = _set_length(_f32(last[0] + x), _f32(last[1] + y), _f32(_div(1.0, cos_half)))[:2]
        if not _equals_within_tolerance(last, off_curve):
            conics.append(((last, off_curve, final), cos_half))
    matrix = Matrix()
    matrix._set_sin_cos(start[1], start[0])
    if not clockwise:
        matrix._pre_scale(1.0, -1.0)
    matrix._post_concat(user_matrix)
    return [(_map_points(matrix, points), weight) for points, weight in conics]


def _map_points(matrix, points):
    mask = matrix._type()
    m = matrix._m
    if mask == 0:
        return list(points)
    if mask <= _TRANSLATE_MASK:
        return [(_f32(x + m[_TRANS_X]), _f32(y + m[_TRANS_Y])) for x, y in points]
    if not mask & ~(_SCALE_MASK | _TRANSLATE_MASK):
        return [(_f32(_f32(x * m[_SCALE_X]) + m[_TRANS_X]), _f32(_f32(y * m[_SCALE_Y]) + m[_TRANS_Y])) for x, y in points]
    return [(_f32(_f32(_f32(x * m[_SCALE_X]) + _f32(y * m[_SKEW_X])) + m[_TRANS_X]),
             _f32(_f32(_f32(x * m[_SKEW_Y]) + _f32(y * m[_SCALE_Y])) + m[_TRANS_Y])) for x, y in points]


def _unit_normal(dx, dy, radius):
    ux, uy, valid = _set_length(dx, dy, 1.0)
    if not valid:
        return None
    unit = (uy, -ux)
    return _scaled(unit, radius), unit


def _last_point(path):
    point = path._last_point()
    return point if point is not None else (0.0, 0.0)


def _is_zero_length_since_point(path, start):
    points = path._points()[start:]
    if len(points) < 2:
        return True
    first = points[0]
    return all(_equal(point, first) for point in points[1:])


def _rect_contains(outer, inner):
    return (not _rect_is_empty(*inner) and not _rect_is_empty(*outer) and outer[0] <= inner[0] and outer[1] <= inner[1]
            and outer[2] >= inner[2] and outer[3] >= inner[3])


def _append_path(destination, source):
    for verb, points, weight in list(source._segments()):
        if verb == _MOVE:
            destination._move_to(*points[0])
        elif verb == _LINE:
            destination._line_to(*points[1])
        elif verb == _QUAD:
            destination._quad_to(*(points[1] + points[2]))
        elif verb == _CONIC:
            destination._conic_to(*(points[1] + points[2] + (weight,)))
        elif verb == _CUBIC:
            destination._cubic_to(*(points[1] + points[2] + points[3]))
        else:
            destination._close()


def _reverse_path_to(destination, source):
    for verb, points, weight in reversed(list(source._segments())):
        if verb == _MOVE:
            return
        if verb == _LINE:
            destination._line_to(*points[0])
        elif verb == _QUAD:
            destination._quad_to(*(points[1] + points[0]))
        elif verb == _CONIC:
            destination._conic_to(*(points[1] + points[0] + (weight,)))
        elif verb == _CUBIC:
            destination._cubic_to(*(points[2] + points[1] + points[0]))


def _reverse_add_path(destination, source):
    points = source._points()
    weights = list(source._weights)
    point_index = len(points)
    weight_index = len(weights)
    need_move = True
    need_close = False
    for verb in reversed(source._verbs):
        if need_move:
            point_index -= 1
            destination._move_to(*points[point_index])
            need_move = False
        point_index -= _VERB_POINTS[verb]
        if verb == _MOVE:
            if need_close:
                destination._close()
                need_close = False
            need_move = True
            point_index += 1
        elif verb == _LINE:
            destination._line_to(*points[point_index])
        elif verb == _QUAD:
            destination._quad_to(*(points[point_index + 1] + points[point_index]))
        elif verb == _CONIC:
            weight_index -= 1
            destination._conic_to(*(points[point_index + 1] + points[point_index] + (weights[weight_index],)))
        elif verb == _CUBIC:
            destination._cubic_to(*(points[point_index + 2] + points[point_index + 1] + points[point_index]))
        else:
            need_close = True


def _add_circle(path, center, radius):
    if radius > 0:
        path._add_oval(_f32(center[0] - radius), _f32(center[1] - radius), _f32(center[0] + radius), _f32(center[1] + radius), 0, 1)


def _add_poly(path, points):
    path._move_to(*points[0])
    for point in points[1:]:
        path._line_to(*point)
    path._close()


def _find_max_y(points):
    maximum = points[0][1]
    first_index = 0
    for index in range(1, len(points)):
        if points[index][1] > maximum:
            maximum = points[index][1]
            first_index = index
    return first_index


def _find_diff_pt(points, index, step):
    count = len(points)
    other = index
    while True:
        other = (other + step) % count
        if other == index or not _equal(points[index], points[other]):
            return other


def _find_min_max_x_at_y(points, index):
    y = points[index][1]
    minimum = maximum = points[index][0]
    min_index = max_index = index
    for other in range(index + 1, len(points)):
        if points[other][1] != y:
            break
        x = points[other][0]
        if x < minimum:
            minimum = x
            min_index = other
        elif x > maximum:
            maximum = x
            max_index = other
    return min_index, max_index


def _cross_prod(p0, p1, p2):
    cross = _cross(_sub(p1, p0), _sub(p2, p0))
    if cross == 0:
        cross = _f32((p1[0] - p0[0]) * (p2[1] - p0[1]) - (p1[1] - p0[1]) * (p2[0] - p0[0]))
    return cross


def _contours(path):
    points = path._points()
    contours = []
    point_index = 0
    for verb in path._verbs:
        count = _VERB_POINTS[verb]
        if verb == _MOVE:
            contours.append([])
        if count:
            contours[-1].extend(points[point_index:point_index + count])
            point_index += count
    return contours


def _first_direction_is_ccw(path):
    if not path._verbs:
        return False
    y_max = path._bounds()[1]
    y_max_cross = 0.0
    for points in _contours(path):
        count = len(points)
        if count < 3:
            continue
        index = _find_max_y(points)
        if points[index][1] < y_max:
            continue
        cross = None
        if points[(index + 1) % count][1] == points[index][1]:
            min_index, max_index = _find_min_max_x_at_y(points, index)
            if min_index != max_index:
                cross = float(min_index - max_index)
        if cross is None:
            previous = _find_diff_pt(points, index, count - 1)
            if previous == index:
                continue
            following = _find_diff_pt(points, index, 1)
            cross = _cross_prod(points[previous], points[index], points[following])
            if cross == 0 and points[previous][1] == points[index][1] and points[following][1] == points[index][1]:
                cross = _f32(points[index][0] - points[following][0])
        if cross:
            y_max = points[index][1]
            y_max_cross = cross
    return bool(y_max_cross) and not y_max_cross > 0


def _rect_direction(dx, dy):
    return (1 if dx != 0 else 0) | ((1 if dx > 0 or dy > 0 else 0) << 1)


def _rect_contour(path):
    points = path._points()
    point_index = 0
    corners = 0
    line_start = (0.0, 0.0)
    first_point = last_point = None
    first_corner = third_corner = None
    directions = [-1] * 5
    closed_or_moved = False
    auto_close = False
    for verb in path._verbs:
        if verb == _CLOSE or verb == _LINE:
            if verb == _CLOSE:
                auto_close = True
                line_end = first_point
            else:
                last_point = line_end = points[point_index]
                point_index += 1
            delta = _sub(line_end, line_start)
            if delta[0] and delta[1]:
                return None
            if not _finite(*delta):
                return None
            if _equal(line_start, line_end):
                continue
            direction = _rect_direction(*delta)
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
            if not corners:
                first_point = points[point_index]
            else:
                close = _sub(first_point, last_point)
                if close[0] and close[1]:
                    return None
            line_start = points[point_index]
            point_index += 1
            closed_or_moved = True
        else:
            return None
    if corners < 3 or corners > 4:
        return None
    close = _sub(first_point, last_point)
    if close[0] and close[1]:
        return None
    rect = (_min(first_corner[0], third_corner[0]), _min(first_corner[1], third_corner[1]),
            _max(first_corner[0], third_corner[0]), _max(first_corner[1], third_corner[1]))
    return rect, auto_close, directions[0] == ((directions[1] + 1) & 3)


def _pt_to_line(point, line_start, line_end):
    delta = _sub(line_end, line_start)
    offset = _sub(point, line_start)
    t = _f32(_div(_dot(delta, offset), _dot(delta, delta)))
    if 0 <= t <= 1:
        hit = (_lerp_scalar(line_start[0], line_end[0], t), _lerp_scalar(line_start[1], line_end[1], t))
        return _distance_sqd(hit, point)
    return _distance_sqd(point, line_start)


def _outermost_pair(points):
    maximum = -1.0
    outer1 = outer2 = 0
    for index in range(len(points) - 1):
        for inner in range(index + 1, len(points)):
            delta = _sub(points[inner], points[index])
            extent = _max(abs(delta[0]), abs(delta[1]))
            if maximum < extent:
                outer1, outer2, maximum = index, inner, extent
    return outer1, outer2, maximum


def _cubic_in_line(cubic):
    outer1, outer2, maximum = _outermost_pair(cubic)
    mid1 = (1 + (2 >> outer2)) >> outer1
    mid2 = outer1 ^ outer2 ^ mid1
    slop = _f32(_f32(maximum * maximum) * _CUBIC_LINE_SLOP)
    return (_pt_to_line(cubic[mid1], cubic[outer1], cubic[outer2]) <= slop
            and _pt_to_line(cubic[mid2], cubic[outer1], cubic[outer2]) <= slop)


def _quad_in_line(quad):
    outer1, outer2, maximum = _outermost_pair(quad)
    mid = outer1 ^ outer2 ^ 3
    slop = _f32(_f32(maximum * maximum) * _QUAD_CURVATURE_SLOP)
    return _pt_to_line(quad[mid], quad[outer1], quad[outer2]) <= slop


def _check_cubic_linear(cubic):
    degenerate_ab = _degenerate_vector(_sub(cubic[1], cubic[0]))
    degenerate_bc = _degenerate_vector(_sub(cubic[2], cubic[1]))
    degenerate_cd = _degenerate_vector(_sub(cubic[3], cubic[2]))
    if degenerate_ab and degenerate_bc and degenerate_cd:
        return _POINT_REDUCTION, None, None
    if degenerate_ab + degenerate_bc + degenerate_cd == 2:
        return _LINE_REDUCTION, None, None
    if not _cubic_in_line(cubic):
        return _QUAD_REDUCTION, None, cubic[2] if degenerate_ab else cubic[1]
    reduction = []
    for t in _find_cubic_max_curvature(cubic):
        if 0 >= t or t >= 1:
            continue
        point = _eval_cubic(cubic, t)
        if not _equal(point, cubic[0]) and not _equal(point, cubic[3]):
            reduction.append(point)
    if not reduction:
        return _LINE_REDUCTION, None, None
    return _QUAD_REDUCTION + len(reduction), reduction, None


def _check_quad_linear(quad):
    degenerate_ab = _degenerate_vector(_sub(quad[1], quad[0]))
    degenerate_bc = _degenerate_vector(_sub(quad[2], quad[1]))
    if degenerate_ab and degenerate_bc:
        return _POINT_REDUCTION, None
    if degenerate_ab or degenerate_bc:
        return _LINE_REDUCTION, None
    if not _quad_in_line(quad):
        return _QUAD_REDUCTION, None
    t = _find_quad_max_curvature(quad)
    if t == 0 or t == 1:
        return _LINE_REDUCTION, None
    return _DEGENERATE_REDUCTION, _eval_quad(quad, t)


def _check_conic_linear(conic, weight):
    degenerate_ab = _degenerate_vector(_sub(conic[1], conic[0]))
    degenerate_bc = _degenerate_vector(_sub(conic[2], conic[1]))
    if degenerate_ab and degenerate_bc:
        return _POINT_REDUCTION, None
    if degenerate_ab or degenerate_bc:
        return _LINE_REDUCTION, None
    if not _quad_in_line(conic):
        return _QUAD_REDUCTION, None
    t = _find_quad_max_curvature(conic)
    if t == 0:
        return _LINE_REDUCTION, None
    return _DEGENERATE_REDUCTION, _eval_conic(conic, weight, t)


def _intersect_quad_ray(line, quad):
    vector = _sub(line[1], line[0])
    r = [_f32(_f32(_f32(point[1] - line[0][1]) * vector[0]) - _f32(_f32(point[0] - line[0][0]) * vector[1])) for point in quad]
    a = _f32(r[2] + _f32(r[0] - _f32(2 * r[1])))
    b = _f32(r[1] - r[0])
    return _find_unit_quad_roots(a, _f32(2 * b), r[0])


def _sharp_angle(quad):
    smaller = _sub(quad[1], quad[0])
    larger = _sub(quad[1], quad[2])
    smaller_length = _dot(smaller, smaller)
    larger_length = _dot(larger, larger)
    if smaller_length > larger_length:
        smaller, larger = larger, smaller
        larger_length = smaller_length
    x, y, valid = _set_length(smaller[0], smaller[1], larger_length)
    if not valid:
        return False
    return _dot((x, y), larger) > 0


class _PathIterator(object):
    __slots__ = ('_verbs', '_pts', '_weights', '_verb', '_point', '_weight', '_move', '_last', '_state', 'weight')

    def __init__(self, path):
        self._verbs = path._verbs
        self._pts = path._pts
        self._weights = path._weights
        self._verb = 0
        self._point = 0
        self._weight = 0
        self._move = (0.0, 0.0)
        self._last = (0.0, 0.0)
        self._state = _EMPTY_CONTOUR
        self.weight = 1.0

    def copy(self):
        other = _PathIterator.__new__(_PathIterator)
        for name in _PathIterator.__slots__:
            setattr(other, name, getattr(self, name))
        return other

    def _raw(self, index):
        return self._pts[2 * index], self._pts[2 * index + 1]

    def _start_point(self):
        if self._state == _AFTER_MOVE:
            self._state = _AFTER_PRIMITIVE
            return self._move
        return self._raw(self._point - 1)

    def _auto_close(self):
        last, move = self._last, self._move
        if not _equal(last, move):
            if any(value != value for value in last + move):
                return _CLOSE, [move]
            self._last = move
            return _LINE, [last, move]
        return _CLOSE, [move]

    def consume_degenerate_segments(self):
        verbs = self._verbs
        last_move = None
        last_point = self._last
        while self._verb < len(verbs):
            verb = verbs[self._verb]
            if verb == _MOVE:
                last_move = (self._verb, self._point, self._weight)
                last_point = self._raw(self._point)
                self._verb += 1
                self._point += 1
            elif verb == _CLOSE:
                if self._state == _AFTER_PRIMITIVE and last_move is None:
                    return
                self._verb += 1
            else:
                count = _VERB_POINTS[verb]
                chain = [last_point] + [self._raw(self._point + index) for index in range(count)]
                if not all(_equals_within_tolerance(chain[index], chain[index + 1]) for index in range(count)):
                    if last_move is not None:
                        self._verb, self._point, self._weight = last_move
                    return
                self._verb += 1
                self._point += count
                if verb == _CONIC:
                    self._weight += 1

    def next(self):
        verbs = self._verbs
        if self._verb == len(verbs):
            return _DONE, None
        verb = verbs[self._verb]
        self._verb += 1
        if verb == _MOVE:
            if self._verb == len(verbs):
                return _DONE, None
            self._move = self._raw(self._point)
            self._point += 1
            self._state = _AFTER_MOVE
            self._last = self._move
            return _MOVE, [self._move]
        if verb == _CLOSE:
            verb, points = self._auto_close()
            if verb == _LINE:
                self._verb -= 1
            else:
                self._state = _EMPTY_CONTOUR
            self._last = self._move
            return verb, points
        if verb == _CONIC:
            self.weight = self._weights[self._weight]
            self._weight += 1
        points = [self._start_point()]
        for _ in range(_VERB_POINTS[verb]):
            points.append(self._raw(self._point))
            self._point += 1
        self._last = points[-1]
        return verb, points


def _has_valid_tangent(iterator):
    copy = iterator.copy()
    while True:
        copy.consume_degenerate_segments()
        verb, points = copy.next()
        if verb == _MOVE or verb == _CLOSE or verb == _DONE:
            return False
        if not all(_equal(points[0], point) for point in points[1:]):
            return True


def _is_clockwise(before, after):
    return _f32(before[0] * after[1]) > _f32(before[1] * after[0])


def _angle_type(dot):
    if dot >= 0:
        return _NEARLY_LINE if abs(_f32(1 - dot)) <= _NEARLY_ZERO else _SHALLOW
    return _NEARLY_180 if abs(_f32(1 + dot)) <= _NEARLY_ZERO else _SHARP


def _handle_inner_join(inner, pivot, after):
    inner._line_to(pivot[0], pivot[1])
    inner._line_to(pivot[0] - after[0], pivot[1] - after[1])


def _bevel_joiner(outer, inner, before_unit, pivot, after_unit, radius, inv_miter_limit, prev_is_line, current_is_line):
    after = _scaled(after_unit, radius)
    if not _is_clockwise(before_unit, after_unit):
        outer, inner = inner, outer
        after = (-after[0], -after[1])
    outer._line_to(pivot[0] + after[0], pivot[1] + after[1])
    _handle_inner_join(inner, pivot, after)


def _round_joiner(outer, inner, before_unit, pivot, after_unit, radius, inv_miter_limit, prev_is_line, current_is_line):
    if _angle_type(_dot(before_unit, after_unit)) == _NEARLY_LINE:
        return
    before, after = before_unit, after_unit
    clockwise = True
    if not _is_clockwise(before, after):
        outer, inner = inner, outer
        before = (-before[0], -before[1])
        after = (-after[0], -after[1])
        clockwise = False
    matrix = Matrix()
    matrix._set_scale(radius, radius)
    matrix._post_translate(pivot[0], pivot[1])
    conics = _build_unit_arc(before, after, clockwise, matrix)
    if conics:
        for points, weight in conics:
            outer._conic_to(points[1][0], points[1][1], points[2][0], points[2][1], weight)
        _handle_inner_join(inner, pivot, _scaled(after, radius))


def _miter_joiner(outer, inner, before_unit, pivot, after_unit, radius, inv_miter_limit, prev_is_line, current_is_line):
    dot = _dot(before_unit, after_unit)
    angle_type = _angle_type(dot)
    before, after = before_unit, after_unit
    if angle_type == _NEARLY_LINE:
        return
    mid = None
    if angle_type == _NEARLY_180:
        current_is_line = False
    else:
        counter_clockwise = not _is_clockwise(before, after)
        if counter_clockwise:
            outer, inner = inner, outer
            before = (-before[0], -before[1])
            after = (-after[0], -after[1])
        if dot == 0 and inv_miter_limit <= _ONE_OVER_SQRT2:
            mid = _scaled(_add(before, after), radius)
        else:
            sin_half_angle = _f32(math.sqrt(_f32(_f32(1 + dot) * 0.5)))
            if sin_half_angle < inv_miter_limit:
                current_is_line = False
            else:
                if angle_type == _SHARP:
                    mid = (_f32(after[1] - before[1]), _f32(before[0] - after[0]))
                    if counter_clockwise:
                        mid = (-mid[0], -mid[1])
                else:
                    mid = _add(before, after)
                mid = _set_length(mid[0], mid[1], _f32(_div(radius, sin_half_angle)))[:2]
    if mid is not None:
        if prev_is_line:
            outer.setLastPoint(pivot[0] + mid[0], pivot[1] + mid[1])
        else:
            outer._line_to(pivot[0] + mid[0], pivot[1] + mid[1])
    after = _scaled(after, radius)
    if not current_is_line:
        outer._line_to(pivot[0] + after[0], pivot[1] + after[1])
    _handle_inner_join(inner, pivot, after)


def _butt_capper(path, pivot, normal, stop, other_path):
    path._line_to(stop[0], stop[1])


def _round_capper(path, pivot, normal, stop, other_path):
    center = _add(pivot, (-normal[1], normal[0]))
    path._conic_to(center[0] + normal[0], center[1] + normal[1], center[0], center[1], _ROOT2_OVER2)
    path._conic_to(center[0] - normal[0], center[1] - normal[1], stop[0], stop[1], _ROOT2_OVER2)


def _square_capper(path, pivot, normal, stop, other_path):
    parallel = (-normal[1], normal[0])
    outside = _add(_add(pivot, normal), parallel)
    inside = _add(_sub(pivot, normal), parallel)
    if other_path is not None:
        path.setLastPoint(*outside)
        path._line_to(*inside)
    else:
        path._line_to(*outside)
        path._line_to(*inside)
        path._line_to(stop[0], stop[1])


_CAPPERS = (_butt_capper, _round_capper, _square_capper)
_JOINERS = (_miter_joiner, _round_joiner, _bevel_joiner)


class _QuadConstruct(object):
    __slots__ = ('quad', 'tangent_start', 'tangent_end', 'start_t', 'mid_t', 'end_t', 'start_set', 'end_set', 'opposite_tangents')

    def __init__(self):
        self.quad = [(0.0, 0.0), (0.0, 0.0), (0.0, 0.0)]
        self.tangent_start = self.tangent_end = (0.0, 0.0)
        self.start_t = self.mid_t = self.end_t = 0.0
        self.start_set = self.end_set = self.opposite_tangents = False

    def init(self, start, end):
        self.start_t = start
        self.mid_t = _f32(_f32(start + end) * 0.5)
        self.end_t = end
        self.start_set = self.end_set = False
        return self.start_t < self.mid_t < self.end_t

    def init_with_start(self, parent):
        if not self.init(parent.start_t, parent.mid_t):
            return False
        self.quad[0] = parent.quad[0]
        self.tangent_start = parent.tangent_start
        self.start_set = True
        return True

    def init_with_end(self, parent):
        if not self.init(parent.mid_t, parent.end_t):
            return False
        self.quad[2] = parent.quad[2]
        self.tangent_end = parent.tangent_end
        self.end_set = True
        return True


class _PathStroker(object):
    def __init__(self, radius, miter_limit, cap, join, res_scale, can_ignore_center):
        self._radius = radius
        self._res_scale = res_scale
        self._can_ignore_center = can_ignore_center
        self._inv_miter_limit = 0.0
        if join == MITER_JOIN:
            if miter_limit <= 1:
                join = BEVEL_JOIN
            else:
                self._inv_miter_limit = _f32(1.0 / miter_limit)
        self._cap = cap
        self._capper = _CAPPERS[cap]
        self._joiner = _JOINERS[join]
        self._segment_count = -1
        self._first_outer_index = 0
        self._prev_is_line = False
        self._inv_res_scale = _f32(_div(1.0, _f32(res_scale * 4)))
        self._inv_res_scale_squared = _f32(self._inv_res_scale * self._inv_res_scale)
        self._recursion_depth = 0
        self._found_tangents = False
        self._join_completed = False
        self._stroke_type = _OUTER
        self._first_normal = self._prev_normal = self._first_unit_normal = self._prev_unit_normal = (0.0, 0.0)
        self._first_pt = self._prev_pt = self._first_outer_pt = (0.0, 0.0)
        self._outer = Path()
        self._inner = Path()
        self._cusper = Path()

    def has_only_move_to(self):
        return self._segment_count == 0

    def move_to_pt(self):
        return self._first_pt

    def is_current_contour_empty(self):
        return _is_zero_length_since_point(self._inner, 0) and _is_zero_length_since_point(self._outer, self._first_outer_index)

    def close(self, is_line):
        self._finish_contour(True, is_line)

    def done(self, is_line):
        self._finish_contour(False, is_line)
        return self._outer

    def _working_path(self):
        return self._outer if self._stroke_type == _OUTER else self._inner

    def _normal_between(self, before, after):
        return _unit_normal(_f32(_f32(after[0] - before[0]) * self._res_scale), _f32(_f32(after[1] - before[1]) * self._res_scale),
                            self._radius)

    def _pre_join_to(self, current, current_is_line):
        previous = self._prev_pt
        normals = self._normal_between(previous, current)
        if normals is None:
            if self._cap == BUTT_CAP:
                return None
            normals = (self._radius, 0.0), (1.0, 0.0)
        normal, unit_normal = normals
        if self._segment_count == 0:
            self._first_normal = normal
            self._first_unit_normal = unit_normal
            self._first_outer_pt = _add(previous, normal)
            self._outer._move_to(*self._first_outer_pt)
            self._inner._move_to(previous[0] - normal[0], previous[1] - normal[1])
        else:
            self._joiner(self._outer, self._inner, self._prev_unit_normal, previous, unit_normal, self._radius, self._inv_miter_limit,
                         self._prev_is_line, current_is_line)
        self._prev_is_line = current_is_line
        return normals

    def _post_join_to(self, current, normal, unit_normal):
        self._join_completed = True
        self._prev_pt = current
        self._prev_unit_normal = unit_normal
        self._prev_normal = normal
        self._segment_count += 1

    def _finish_contour(self, close, current_is_line):
        if self._segment_count > 0:
            if close:
                self._joiner(self._outer, self._inner, self._prev_unit_normal, self._prev_pt, self._first_unit_normal, self._radius,
                             self._inv_miter_limit, self._prev_is_line, current_is_line)
                self._outer._close()
                if self._can_ignore_center:
                    if _rect_contains(self._inner._bounds(), self._outer._bounds()):
                        self._inner, self._outer = self._outer, self._inner
                else:
                    self._outer._move_to(*_last_point(self._inner))
                    _reverse_path_to(self._outer, self._inner)
                    self._outer._close()
            else:
                self._capper(self._outer, self._prev_pt, self._prev_normal, _last_point(self._inner),
                             self._inner if current_is_line else None)
                _reverse_path_to(self._outer, self._inner)
                self._capper(self._outer, self._first_pt, (-self._first_normal[0], -self._first_normal[1]), self._first_outer_pt,
                             self._inner if self._prev_is_line else None)
                self._outer._close()
            if self._cusper._verbs:
                _append_path(self._outer, self._cusper)
                self._cusper._rewind()
        self._inner._rewind()
        self._segment_count = -1
        self._first_outer_index = self._outer._count_points()

    def move_to(self, point):
        if self._segment_count > 0:
            self._finish_contour(False, False)
        self._segment_count = 0
        self._first_pt = self._prev_pt = point
        self._join_completed = False

    def line_to(self, current, iterator=None):
        tolerance = _f32(_NEARLY_ZERO * self._inv_res_scale)
        delta = _sub(self._prev_pt, current)
        teeny_line = abs(delta[0]) <= tolerance and abs(delta[1]) <= tolerance
        if self._cap == BUTT_CAP and teeny_line:
            return
        if teeny_line and (self._join_completed or (iterator is not None and _has_valid_tangent(iterator))):
            return
        normals = self._pre_join_to(current, True)
        if normals is None:
            return
        normal, unit_normal = normals
        self._outer._line_to(current[0] + normal[0], current[1] + normal[1])
        self._inner._line_to(current[0] - normal[0], current[1] - normal[1])
        self._post_join_to(current, normal, unit_normal)

    def _degenerate_lines(self, reduction, end):
        self.line_to(reduction[0])
        saved_joiner = self._joiner
        self._joiner = _round_joiner
        for point in reduction[1:]:
            self.line_to(point)
        self.line_to(end)
        self._joiner = saved_joiner

    def _quad_end_normal(self, quad, normal_ab, unit_ab):
        normals = self._normal_between(quad[1], quad[2])
        return (normal_ab, unit_ab) if normals is None else normals

    def _cubic_end_normal(self, cubic, normal_ab, unit_ab):
        ab = _sub(cubic[1], cubic[0])
        cd = _sub(cubic[3], cubic[2])
        degenerate_ab = _degenerate_vector(ab)
        degenerate_cd = _degenerate_vector(cd)
        if degenerate_ab and degenerate_cd:
            return normal_ab, unit_ab
        if degenerate_ab:
            ab = _sub(cubic[2], cubic[0])
            degenerate_ab = _degenerate_vector(ab)
        if degenerate_cd:
            cd = _sub(cubic[3], cubic[1])
            degenerate_cd = _degenerate_vector(cd)
        if degenerate_ab or degenerate_cd:
            return normal_ab, unit_ab
        return _unit_normal(cd[0], cd[1], self._radius)

    def _init(self, stroke_type, quad_pts, start, end):
        self._stroke_type = stroke_type
        self._found_tangents = False
        quad_pts.init(start, end)

    def quad_to(self, pt1, pt2):
        quad = (self._prev_pt, pt1, pt2)
        reduction_type, reduction = _check_quad_linear(quad)
        if reduction_type == _POINT_REDUCTION or reduction_type == _LINE_REDUCTION:
            self.line_to(pt2)
            return
        if reduction_type == _DEGENERATE_REDUCTION:
            self._degenerate_lines((reduction,), pt2)
            return
        normals = self._pre_join_to(pt1, False)
        if normals is None:
            self.line_to(pt2)
            return
        quad_pts = _QuadConstruct()
        self._init(_OUTER, quad_pts, 0.0, 1.0)
        self._quad_stroke(quad, quad_pts)
        self._init(_INNER, quad_pts, 0.0, 1.0)
        self._quad_stroke(quad, quad_pts)
        normal_bc, unit_bc = self._quad_end_normal(quad, *normals)
        self._post_join_to(pt2, normal_bc, unit_bc)

    def conic_to(self, pt1, pt2, weight):
        conic = (self._prev_pt, pt1, pt2)
        reduction_type, reduction = _check_conic_linear(conic, weight)
        if reduction_type == _POINT_REDUCTION or reduction_type == _LINE_REDUCTION:
            self.line_to(pt2)
            return
        if reduction_type == _DEGENERATE_REDUCTION:
            self._degenerate_lines((reduction,), pt2)
            return
        normals = self._pre_join_to(pt1, False)
        if normals is None:
            self.line_to(pt2)
            return
        quad_pts = _QuadConstruct()
        self._init(_OUTER, quad_pts, 0.0, 1.0)
        self._conic_stroke(conic, weight, quad_pts)
        self._init(_INNER, quad_pts, 0.0, 1.0)
        self._conic_stroke(conic, weight, quad_pts)
        normal_bc, unit_bc = self._quad_end_normal(conic, *normals)
        self._post_join_to(pt2, normal_bc, unit_bc)

    def cubic_to(self, pt1, pt2, pt3):
        cubic = (self._prev_pt, pt1, pt2, pt3)
        reduction_type, reduction, tangent_pt = _check_cubic_linear(cubic)
        if reduction_type == _POINT_REDUCTION or reduction_type == _LINE_REDUCTION:
            self.line_to(pt3)
            return
        if _DEGENERATE_REDUCTION <= reduction_type <= _DEGENERATE3_REDUCTION:
            self._degenerate_lines(reduction, pt3)
            return
        normals = self._pre_join_to(tangent_pt, False)
        if normals is None:
            self.line_to(pt3)
            return
        last_t = 0.0
        for next_t in _find_cubic_inflections(cubic) + [1.0]:
            quad_pts = _QuadConstruct()
            self._init(_OUTER, quad_pts, last_t, next_t)
            self._cubic_stroke(cubic, quad_pts)
            self._init(_INNER, quad_pts, last_t, next_t)
            self._cubic_stroke(cubic, quad_pts)
            last_t = next_t
        cusp = _find_cubic_cusp(cubic)
        if cusp > 0:
            _add_circle(self._cusper, _eval_cubic(cubic, cusp), self._radius)
        normal_cd, unit_cd = self._cubic_end_normal(cubic, *normals)
        self._post_join_to(pt3, normal_cd, unit_cd)

    def _set_ray_pts(self, t_pt, dxy):
        x, y, valid = _set_length(dxy[0], dxy[1], self._radius)
        if not valid:
            x, y = self._radius, 0.0
        flip = self._stroke_type
        on_pt = (_f32(t_pt[0] + flip * y), _f32(t_pt[1] - flip * x))
        return on_pt, _add(on_pt, (x, y))

    def _quad_perp_ray(self, quad, t):
        t_pt = _eval_quad(quad, t)
        dxy = _eval_quad_tangent(quad, t)
        if dxy[0] == 0 and dxy[1] == 0:
            dxy = _sub(quad[2], quad[0])
        return (t_pt,) + self._set_ray_pts(t_pt, dxy)

    def _conic_perp_ray(self, conic, weight, t):
        t_pt = _eval_conic(conic, weight, t)
        dxy = _eval_conic_tangent(conic, weight, t)
        if dxy[0] == 0 and dxy[1] == 0:
            dxy = _sub(conic[2], conic[0])
        return (t_pt,) + self._set_ray_pts(t_pt, dxy)

    def _cubic_perp_ray(self, cubic, t):
        t_pt = _eval_cubic(cubic, t)
        dxy = _eval_cubic_tangent(cubic, t)
        if dxy[0] == 0 and dxy[1] == 0:
            control = cubic
            if abs(t) <= _NEARLY_ZERO:
                dxy = _sub(cubic[2], cubic[0])
            elif abs(_f32(1 - t)) <= _NEARLY_ZERO:
                dxy = _sub(cubic[3], cubic[1])
            else:
                chopped = _chop_cubic(cubic, t)
                dxy = _sub(chopped[3], chopped[2])
                if dxy[0] == 0 and dxy[1] == 0:
                    dxy = _sub(chopped[3], chopped[1])
                    control = chopped
            if dxy[0] == 0 and dxy[1] == 0:
                dxy = _sub(control[3], control[0])
        return (t_pt,) + self._set_ray_pts(t_pt, dxy)

    def _quad_ends(self, perp_ray, quad_pts):
        if not quad_pts.start_set:
            _, quad_pts.quad[0], quad_pts.tangent_start = perp_ray(quad_pts.start_t)
            quad_pts.start_set = True
        if not quad_pts.end_set:
            _, quad_pts.quad[2], quad_pts.tangent_end = perp_ray(quad_pts.end_t)
            quad_pts.end_set = True

    def _intersect_ray(self, quad_pts, compute_control):
        start = quad_pts.quad[0]
        end = quad_pts.quad[2]
        a_length = _sub(quad_pts.tangent_start, start)
        b_length = _sub(quad_pts.tangent_end, end)
        denominator = _cross(a_length, b_length)
        if denominator == 0 or not math.isfinite(denominator):
            quad_pts.opposite_tangents = _dot(a_length, b_length) < 0
            return _DEGENERATE_RESULT
        quad_pts.opposite_tangents = False
        ab0 = _sub(start, end)
        numerator_a = _cross(b_length, ab0)
        numerator_b = _cross(a_length, ab0)
        if (numerator_a >= 0) == (numerator_b >= 0):
            distance1 = _pt_to_line(start, end, quad_pts.tangent_end)
            distance2 = _pt_to_line(end, start, quad_pts.tangent_start)
            if _max(distance1, distance2) <= self._inv_res_scale_squared:
                return _DEGENERATE_RESULT
            return _SPLIT_RESULT
        numerator_a = _f32(numerator_a / denominator)
        if numerator_a > _f32(numerator_a - 1):
            if compute_control:
                tangent = quad_pts.tangent_start
                quad_pts.quad[1] = (_lerp_scalar(start[0], tangent[0], numerator_a), _lerp_scalar(start[1], tangent[1], numerator_a))
            return _QUAD_RESULT
        quad_pts.opposite_tangents = _dot(a_length, b_length) < 0
        return _DEGENERATE_RESULT

    def _pt_in_quad_bounds(self, quad, point):
        tolerance = self._inv_res_scale
        if _f32(point[0] + tolerance) < _min(_min(quad[0][0], quad[1][0]), quad[2][0]):
            return False
        if _f32(point[0] - tolerance) > _max(_max(quad[0][0], quad[1][0]), quad[2][0]):
            return False
        if _f32(point[1] + tolerance) < _min(_min(quad[0][1], quad[1][1]), quad[2][1]):
            return False
        return not _f32(point[1] - tolerance) > _max(_max(quad[0][1], quad[1][1]), quad[2][1])

    def _stroke_close_enough(self, stroke, ray, quad_pts):
        stroke_mid = _eval_quad(stroke, 0.5)
        if _points_within_dist(ray[0], stroke_mid, self._inv_res_scale):
            return _SPLIT_RESULT if _sharp_angle(quad_pts.quad) else _QUAD_RESULT
        if not self._pt_in_quad_bounds(stroke, ray[0]):
            return _SPLIT_RESULT
        roots = _intersect_quad_ray(ray, stroke)
        if len(roots) != 1:
            return _SPLIT_RESULT
        quad_pt = _eval_quad(stroke, roots[0])
        error = _f32(self._inv_res_scale * _f32(1 - _f32(abs(_f32(roots[0] - 0.5)) * 2)))
        if _points_within_dist(ray[0], quad_pt, error):
            return _SPLIT_RESULT if _sharp_angle(quad_pts.quad) else _QUAD_RESULT
        return _SPLIT_RESULT

    def _compare_quad(self, perp_ray, quad_pts):
        self._quad_ends(perp_ray, quad_pts)
        result = self._intersect_ray(quad_pts, True)
        if result != _QUAD_RESULT:
            return result
        curve_pt, on_pt, _ = perp_ray(quad_pts.mid_t)
        return self._stroke_close_enough(quad_pts.quad, (on_pt, curve_pt), quad_pts)

    def _add_degenerate_line(self, quad_pts):
        self._working_path()._line_to(*quad_pts.quad[2])

    def _add_stroke_quad(self, quad_pts):
        stroke = quad_pts.quad
        self._working_path()._quad_to(stroke[1][0], stroke[1][1], stroke[2][0], stroke[2][1])

    def _cubic_mid_on_line(self, cubic, quad_pts):
        _, stroke_mid, _ = self._cubic_perp_ray(cubic, quad_pts.mid_t)
        return _pt_to_line(stroke_mid, quad_pts.quad[0], quad_pts.quad[2]) < self._inv_res_scale_squared

    def _cubic_stroke(self, cubic, quad_pts):
        def perp_ray(t):
            return self._cubic_perp_ray(cubic, t)
        if not self._found_tangents:
            self._quad_ends(perp_ray, quad_pts)
            result = self._intersect_ray(quad_pts, False)
            if result != _QUAD_RESULT:
                if ((result == _DEGENERATE_RESULT or _points_within_dist(quad_pts.quad[0], quad_pts.quad[2], self._inv_res_scale))
                        and self._cubic_mid_on_line(cubic, quad_pts)):
                    self._add_degenerate_line(quad_pts)
                    return True
            else:
                self._found_tangents = True
        if self._found_tangents:
            result = self._compare_quad(perp_ray, quad_pts)
            if result == _QUAD_RESULT:
                self._add_stroke_quad(quad_pts)
                return True
            if result == _DEGENERATE_RESULT and not quad_pts.opposite_tangents:
                self._add_degenerate_line(quad_pts)
                return True
        if not _finite(*quad_pts.quad[2]):
            return False
        self._recursion_depth += 1
        if self._recursion_depth > _RECURSIVE_LIMITS[_CUBIC_LIMIT if self._found_tangents else _TANGENT_LIMIT]:
            return False
        half = _QuadConstruct()
        if not half.init_with_start(quad_pts):
            self._add_degenerate_line(quad_pts)
            self._recursion_depth -= 1
            return True
        if not self._cubic_stroke(cubic, half):
            return False
        if not half.init_with_end(quad_pts):
            self._add_degenerate_line(quad_pts)
            self._recursion_depth -= 1
            return True
        if not self._cubic_stroke(cubic, half):
            return False
        self._recursion_depth -= 1
        return True

    def _subdivided_stroke(self, perp_ray, quad_pts, limit):
        result = self._compare_quad(perp_ray, quad_pts)
        if result == _QUAD_RESULT:
            self._add_stroke_quad(quad_pts)
            return True
        if result == _DEGENERATE_RESULT:
            self._add_degenerate_line(quad_pts)
            return True
        self._recursion_depth += 1
        if self._recursion_depth > _RECURSIVE_LIMITS[limit]:
            return False
        half = _QuadConstruct()
        half.init_with_start(quad_pts)
        if not self._subdivided_stroke(perp_ray, half, limit):
            return False
        half.init_with_end(quad_pts)
        if not self._subdivided_stroke(perp_ray, half, limit):
            return False
        self._recursion_depth -= 1
        return True

    def _quad_stroke(self, quad, quad_pts):
        def perp_ray(t):
            return self._quad_perp_ray(quad, t)
        return self._subdivided_stroke(perp_ray, quad_pts, _QUAD_LIMIT)

    def _conic_stroke(self, conic, weight, quad_pts):
        def perp_ray(t):
            return self._conic_perp_ray(conic, weight, t)
        return self._subdivided_stroke(perp_ray, quad_pts, _CONIC_LIMIT)


def _stroke_rect(rect, clockwise, width, join, miter_limit, do_fill):
    destination = Path()
    radius = _f32(width * 0.5)
    left, top, right, bottom = rect
    rect_width = _f32(right - left)
    rect_height = _f32(bottom - top)
    outer = (_f32(left - radius), _f32(top - radius), _f32(right + radius), _f32(bottom + radius))
    direction = 0 if clockwise else 1
    if join == MITER_JOIN and miter_limit < _SQRT2:
        join = BEVEL_JOIN
    if join == MITER_JOIN:
        destination._add_rect(*(outer + (direction, 0)))
    elif join == BEVEL_JOIN:
        corners = [(left, outer[1]), (right, outer[1]), (outer[2], top), (outer[2], bottom),
                   (right, outer[3]), (left, outer[3]), (outer[0], bottom), (outer[0], top)]
        _add_poly(destination, corners if clockwise else corners[::-1])
    else:
        rrect = _RRect()
        rrect.set_rect_xy(outer[0], outer[1], outer[2], outer[3], radius, radius)
        destination._add_rrect(rrect, direction)
    if width < _min(rect_width, rect_height) and not do_fill:
        inner = (_f32(left + radius), _f32(top + radius), _f32(right - radius), _f32(bottom - radius))
        destination._add_rect(*(inner + (1 - direction, 0)))
    return destination


def _stroke_path(source, width, cap, join, miter_limit, res_scale, do_fill):
    radius = _f32(width * 0.5)
    if radius <= 0:
        return Path()
    rect = _rect_contour(source)
    if rect is not None and rect[1]:
        destination = _stroke_rect(rect[0], rect[2], width, join, miter_limit, do_fill)
    else:
        verbs = source._verbs
        ignore_center = (do_fill and set(verb for verb in verbs if verb != _MOVE and verb != _CLOSE) == {_LINE} and verbs[-1] == _CLOSE
                         and source._is_convex())
        stroker = _PathStroker(radius, miter_limit, cap, join, res_scale, ignore_center)
        iterator = _PathIterator(source)
        last_segment = _MOVE
        while True:
            verb, points = iterator.next()
            if verb == _DONE:
                break
            if verb == _MOVE:
                stroker.move_to(points[0])
            elif verb == _LINE:
                stroker.line_to(points[1], iterator)
                last_segment = _LINE
            elif verb == _QUAD:
                stroker.quad_to(points[1], points[2])
                last_segment = _QUAD
            elif verb == _CONIC:
                stroker.conic_to(points[1], points[2], iterator.weight)
                last_segment = _CONIC
            elif verb == _CUBIC:
                stroker.cubic_to(points[1], points[2], points[3])
                last_segment = _CUBIC
            else:
                if cap != BUTT_CAP:
                    if stroker.has_only_move_to():
                        stroker.line_to(stroker.move_to_pt())
                        last_segment = _LINE
                        continue
                    if stroker.is_current_contour_empty():
                        last_segment = _LINE
                        continue
                stroker.close(last_segment == _LINE)
        destination = stroker.done(last_segment == _LINE)
        if do_fill and not ignore_center:
            if _first_direction_is_ccw(source):
                _reverse_add_path(destination, source)
            else:
                _append_path(destination, source)
    if source._fill & 2:
        destination._fill ^= 2
    return destination


def _source_path(segments, fill_type):
    source = Path()
    source.set_segments(segments, fill_type)
    return source


def stroke(segments, width, cap, join, miter_limit, res_scale=1.0):
    source = _source_path(segments, 0)
    result = _stroke_path(source, _f32(width), cap, join, _f32(miter_limit), _f32(res_scale), False)
    return list(result.iter_segments(True))


def fill_path(segments, fill_type, style, width, cap, join, miter_limit, res_scale=1.0):
    source = _source_path(segments, fill_type)
    if not source._is_finite():
        return [], 0, False
    width = _f32(width)
    if style == FILL_STYLE or (style == STROKE_AND_FILL_STYLE and width == 0):
        stroke_width = -1.0
        stroke_and_fill = False
    else:
        stroke_width = width
        stroke_and_fill = style == STROKE_AND_FILL_STYLE
    if stroke_width <= 0:
        result = source
    else:
        result = _stroke_path(source, stroke_width, cap, join, _f32(miter_limit), _f32(res_scale), stroke_and_fill)
    if not result._is_finite():
        return [], 0, False
    return list(result.iter_segments(True)), result._fill, not (stroke_width == 0 and not stroke_and_fill)
