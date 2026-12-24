import math

from onegram import jvm
from onegram.emulation.android_animation_values import _exc, _f, _log, _to_int
from onegram.emulation.android_graphics_geometry import Path
from onegram.jvm import JavaObject, java_class


def _divide(numerator, denominator):
    if denominator == 0:
        if numerator == 0 or numerator != numerator:
            return math.nan
        return math.copysign(math.inf, numerator) * math.copysign(1.0, denominator)
    return numerator / denominator


def _float_array(values):
    return jvm.array_type('float')(values)


def _copy_of_range(original, start, end):
    if start > end:
        raise _exc('java.lang.IllegalArgumentException')
    length = len(original)
    if start < 0 or start > length:
        raise _exc('java.lang.ArrayIndexOutOfBoundsException')
    result_length = end - start
    copy_length = min(result_length, length - start)
    result = _float_array(result_length)
    result[0:copy_length] = original[start:start + copy_length]
    return result


def _next_start(text, end):
    while end < len(text):
        character = text[end]
        code = ord(character)
        if ((code - 65) * (code - 90) <= 0 or (code - 97) * (code - 122) <= 0) and character not in 'eE':
            return end
        end += 1
    return end


def _extract(text, start):
    index = start
    found_separator = False
    end_with_negative_or_dot = False
    second_dot = False
    is_exponential = False
    while index < len(text):
        previous_exponential = is_exponential
        is_exponential = False
        character = text[index]
        if character in ' ,':
            found_separator = True
        elif character == '-':
            if index != start and not previous_exponential:
                found_separator = True
                end_with_negative_or_dot = True
        elif character == '.':
            if not second_dot:
                second_dot = True
            else:
                found_separator = True
                end_with_negative_or_dot = True
        elif character in 'eE':
            is_exponential = True
        if found_separator:
            break
        index += 1
    return index, end_with_negative_or_dot


def _get_floats(text):
    if text[0] in 'zZ':
        return _float_array(0)
    number_format = jvm.python_class('java.lang.NumberFormatException')
    parse_float = jvm.python_class('java.lang.Float').parseFloat
    try:
        results = [0.0] * len(text)
        count = 0
        start = 1
        total = len(text)
        while start < total:
            end, end_with_negative_or_dot = _extract(text, start)
            if start < end:
                results[count] = _f(parse_float(text[start:end]))
                count += 1
            start = end if end_with_negative_or_dot else end + 1
        return _copy_of_range(_float_array(results), 0, count)
    except number_format as error:
        failure = _exc('java.lang.RuntimeException', 'error in parsing "%s"' % text)
        failure.__cause__ = error
        raise failure


@java_class('androidx.core.graphics.PathParser')
class PathParser(JavaObject):
    @staticmethod
    def createPathFromPathData(pathData):
        path = Path()
        nodes = PathParser.createNodesFromPathData(pathData)
        runtime_exception = jvm.python_class('java.lang.RuntimeException')
        try:
            PathParser.PathDataNode.nodesToPath(nodes, path)
        except runtime_exception as error:
            failure = _exc('java.lang.RuntimeException', 'Error in parsing ' + pathData)
            failure.__cause__ = error
            raise failure
        return path

    @staticmethod
    def createNodesFromPathData(pathData):
        start = 0
        end = 1
        nodes = []
        while end < len(pathData):
            end = _next_start(pathData, end)
            segment = pathData[start:end].strip()
            if segment:
                nodes.append(PathParser.PathDataNode(segment[0], _get_floats(segment)))
            start = end
            end += 1
        if end - start == 1 and start < len(pathData):
            nodes.append(PathParser.PathDataNode(pathData[start], _float_array(0)))
        return jvm.array_type('androidx.core.graphics.PathParser$PathDataNode')(nodes)

    @staticmethod
    def deepCopyNodes(source):
        return jvm.array_type('androidx.core.graphics.PathParser$PathDataNode')([PathParser.PathDataNode(node) for node in source])

    @staticmethod
    def canMorph(nodesFrom, nodesTo):
        if nodesFrom is None or nodesTo is None:
            return False
        if len(nodesFrom) != len(nodesTo):
            return False
        for first, second in zip(nodesFrom, nodesTo):
            if first._type != second._type or len(first._params) != len(second._params):
                return False
        return True

    @staticmethod
    def updateNodes(target, source):
        for index in range(len(source)):
            target[index]._type = source[index]._type
            for parameter in range(len(source[index]._params)):
                target[index]._params[parameter] = source[index]._params[parameter]

    @staticmethod
    def interpolatePathDataNodes(target, *arguments):
        if isinstance(arguments[0], (int, float)):
            fraction, nodes_from, nodes_to = arguments
            if not PathParser._interpolate(target, nodes_from, nodes_to, fraction):
                raise _exc('java.lang.IllegalArgumentException', "Can't interpolate between two incompatible pathData")
            return None
        nodes_from, nodes_to, fraction = arguments
        return PathParser._interpolate(target, nodes_from, nodes_to, fraction)

    @staticmethod
    def _interpolate(target, nodes_from, nodes_to, fraction):
        if len(target) != len(nodes_from) or len(nodes_from) != len(nodes_to):
            raise _exc('java.lang.IllegalArgumentException', 'The nodes to be interpolated and resulting nodes must have the same length')
        if not PathParser.canMorph(nodes_from, nodes_to):
            return False
        for index in range(len(target)):
            target[index].interpolatePathDataNode(nodes_from[index], nodes_to[index], fraction)
        return True

    @staticmethod
    def nodesToPath(node, path):
        current = [0.0] * 6
        previous_command = 'm'
        for path_data_node in node:
            _add_command(path, current, previous_command, path_data_node._type, path_data_node._params)
            previous_command = path_data_node._type

    @java_class('androidx.core.graphics.PathParser$PathDataNode')
    class PathDataNode(JavaObject):
        def __init__(self, *arguments):
            if len(arguments) == 1:
                source = arguments[0]
                self._type = source._type
                self._params = _copy_of_range(source._params, 0, len(source._params))
            else:
                self._type = arguments[0]
                self._params = arguments[1]

        def getType(self):
            return self._type

        def getParams(self):
            return self._params

        @staticmethod
        def nodesToPath(node, path):
            PathParser.nodesToPath(node, path)

        def interpolatePathDataNode(self, nodeFrom, nodeTo, fraction):
            fraction = _f(fraction)
            self._type = nodeFrom._type
            for index in range(len(nodeFrom._params)):
                self._params[index] = _f(_f(_f(nodeFrom._params[index]) * _f(1 - fraction)) + _f(_f(nodeTo._params[index]) * fraction))


_INCREMENTS = {'z': 2, 'Z': 2, 'm': 2, 'M': 2, 'l': 2, 'L': 2, 't': 2, 'T': 2, 'h': 1, 'H': 1, 'v': 1, 'V': 1,
               'c': 6, 'C': 6, 's': 4, 'S': 4, 'q': 4, 'Q': 4, 'a': 7, 'A': 7}


def _add_command(path, current, previous_command, command, values):
    current_x, current_y, control_x, control_y, segment_x, segment_y = current
    if command in 'zZ':
        path.close()
        current_x = segment_x
        current_y = segment_y
        control_x = segment_x
        control_y = segment_y
        path.moveTo(current_x, current_y)
    increment = _INCREMENTS.get(command, 2)
    values = [_f(value) for value in values]
    for k in range(0, len(values), increment):
        v = values
        if command == 'm':
            current_x = _f(current_x + v[k])
            current_y = _f(current_y + v[k + 1])
            if k > 0:
                path.rLineTo(v[k], v[k + 1])
            else:
                path.rMoveTo(v[k], v[k + 1])
                segment_x = current_x
                segment_y = current_y
        elif command == 'M':
            current_x = v[k]
            current_y = v[k + 1]
            if k > 0:
                path.lineTo(v[k], v[k + 1])
            else:
                path.moveTo(v[k], v[k + 1])
                segment_x = current_x
                segment_y = current_y
        elif command == 'l':
            path.rLineTo(v[k], v[k + 1])
            current_x = _f(current_x + v[k])
            current_y = _f(current_y + v[k + 1])
        elif command == 'L':
            path.lineTo(v[k], v[k + 1])
            current_x = v[k]
            current_y = v[k + 1]
        elif command == 'h':
            path.rLineTo(v[k], 0.0)
            current_x = _f(current_x + v[k])
        elif command == 'H':
            path.lineTo(v[k], current_y)
            current_x = v[k]
        elif command == 'v':
            path.rLineTo(0.0, v[k])
            current_y = _f(current_y + v[k])
        elif command == 'V':
            path.lineTo(current_x, v[k])
            current_y = v[k]
        elif command == 'c':
            path.rCubicTo(v[k], v[k + 1], v[k + 2], v[k + 3], v[k + 4], v[k + 5])
            control_x = _f(current_x + v[k + 2])
            control_y = _f(current_y + v[k + 3])
            current_x = _f(current_x + v[k + 4])
            current_y = _f(current_y + v[k + 5])
        elif command == 'C':
            path.cubicTo(v[k], v[k + 1], v[k + 2], v[k + 3], v[k + 4], v[k + 5])
            current_x = v[k + 4]
            current_y = v[k + 5]
            control_x = v[k + 2]
            control_y = v[k + 3]
        elif command == 's':
            reflective_x = 0.0
            reflective_y = 0.0
            if previous_command in 'csCS':
                reflective_x = _f(current_x - control_x)
                reflective_y = _f(current_y - control_y)
            path.rCubicTo(reflective_x, reflective_y, v[k], v[k + 1], v[k + 2], v[k + 3])
            control_x = _f(current_x + v[k])
            control_y = _f(current_y + v[k + 1])
            current_x = _f(current_x + v[k + 2])
            current_y = _f(current_y + v[k + 3])
        elif command == 'S':
            reflective_x = current_x
            reflective_y = current_y
            if previous_command in 'csCS':
                reflective_x = _f(_f(2 * current_x) - control_x)
                reflective_y = _f(_f(2 * current_y) - control_y)
            path.cubicTo(reflective_x, reflective_y, v[k], v[k + 1], v[k + 2], v[k + 3])
            control_x = v[k]
            control_y = v[k + 1]
            current_x = v[k + 2]
            current_y = v[k + 3]
        elif command == 'q':
            path.rQuadTo(v[k], v[k + 1], v[k + 2], v[k + 3])
            control_x = _f(current_x + v[k])
            control_y = _f(current_y + v[k + 1])
            current_x = _f(current_x + v[k + 2])
            current_y = _f(current_y + v[k + 3])
        elif command == 'Q':
            path.quadTo(v[k], v[k + 1], v[k + 2], v[k + 3])
            control_x = v[k]
            control_y = v[k + 1]
            current_x = v[k + 2]
            current_y = v[k + 3]
        elif command == 't':
            reflective_x = 0.0
            reflective_y = 0.0
            if previous_command in 'qtQT':
                reflective_x = _f(current_x - control_x)
                reflective_y = _f(current_y - control_y)
            path.rQuadTo(reflective_x, reflective_y, v[k], v[k + 1])
            control_x = _f(current_x + reflective_x)
            control_y = _f(current_y + reflective_y)
            current_x = _f(current_x + v[k])
            current_y = _f(current_y + v[k + 1])
        elif command == 'T':
            reflective_x = current_x
            reflective_y = current_y
            if previous_command in 'qtQT':
                reflective_x = _f(_f(2 * current_x) - control_x)
                reflective_y = _f(_f(2 * current_y) - control_y)
            path.quadTo(reflective_x, reflective_y, v[k], v[k + 1])
            control_x = reflective_x
            control_y = reflective_y
            current_x = v[k]
            current_y = v[k + 1]
        elif command == 'a':
            _draw_arc(path, current_x, current_y, _f(v[k + 5] + current_x), _f(v[k + 6] + current_y), v[k], v[k + 1], v[k + 2], v[k + 3] != 0, v[k + 4] != 0)
            current_x = _f(current_x + v[k + 5])
            current_y = _f(current_y + v[k + 6])
            control_x = current_x
            control_y = current_y
        elif command == 'A':
            _draw_arc(path, current_x, current_y, v[k + 5], v[k + 6], v[k], v[k + 1], v[k + 2], v[k + 3] != 0, v[k + 4] != 0)
            current_x = v[k + 5]
            current_y = v[k + 6]
            control_x = current_x
            control_y = current_y
        previous_command = command
    current[:] = [current_x, current_y, control_x, control_y, segment_x, segment_y]


def _draw_arc(path, x0, y0, x1, y1, a, b, theta, more_than_half, positive_arc):
    theta_radians = math.radians(theta)
    cos_theta = math.cos(theta_radians)
    sin_theta = math.sin(theta_radians)
    x0p = _divide(x0 * cos_theta + y0 * sin_theta, a)
    y0p = _divide(-x0 * sin_theta + y0 * cos_theta, b)
    x1p = _divide(x1 * cos_theta + y1 * sin_theta, a)
    y1p = _divide(-x1 * sin_theta + y1 * cos_theta, b)
    dx = x0p - x1p
    dy = y0p - y1p
    xm = (x0p + x1p) / 2
    ym = (y0p + y1p) / 2
    dsq = dx * dx + dy * dy
    if dsq == 0.0:
        _log('w', 'PathParser', ' Points are coincident')
        return
    disc = _divide(1.0, dsq) - 1.0 / 4.0
    if disc < 0.0:
        _log('w', 'PathParser', 'Points are too far apart %s' % jvm.python_class('java.lang.Double').toString(dsq))
        adjust = _f(math.sqrt(dsq) / 1.99999)
        _draw_arc(path, x0, y0, x1, y1, _f(a * adjust), _f(b * adjust), theta, more_than_half, positive_arc)
        return
    s = math.sqrt(disc)
    sdx = s * dx
    sdy = s * dy
    if more_than_half == positive_arc:
        cx = xm - sdy
        cy = ym + sdx
    else:
        cx = xm + sdy
        cy = ym - sdx
    eta0 = math.atan2(y0p - cy, x0p - cx)
    eta1 = math.atan2(y1p - cy, x1p - cx)
    sweep = eta1 - eta0
    if positive_arc != (sweep >= 0):
        if sweep > 0:
            sweep -= 2 * math.pi
        else:
            sweep += 2 * math.pi
    cx *= a
    cy *= b
    tcx = cx
    cx = cx * cos_theta - cy * sin_theta
    cy = tcx * sin_theta + cy * cos_theta
    _arc_to_bezier(path, cx, cy, a, b, x0, y0, theta_radians, eta0, sweep)


def _arc_to_bezier(path, cx, cy, a, b, e1x, e1y, theta, start, sweep):
    segments = _to_int(math.ceil(abs(sweep * 4 / math.pi)))
    eta1 = start
    cos_theta = math.cos(theta)
    sin_theta = math.sin(theta)
    cos_eta1 = math.cos(eta1)
    sin_eta1 = math.sin(eta1)
    ep1x = (-a * cos_theta * sin_eta1) - (b * sin_theta * cos_eta1)
    ep1y = (-a * sin_theta * sin_eta1) + (b * cos_theta * cos_eta1)
    angle_per_segment = _divide(sweep, segments)
    for _segment in range(segments):
        eta2 = eta1 + angle_per_segment
        sin_eta2 = math.sin(eta2)
        cos_eta2 = math.cos(eta2)
        e2x = cx + (a * cos_theta * cos_eta2) - (b * sin_theta * sin_eta2)
        e2y = cy + (a * sin_theta * cos_eta2) + (b * cos_theta * sin_eta2)
        ep2x = -a * cos_theta * sin_eta2 - b * sin_theta * cos_eta2
        ep2y = -a * sin_theta * sin_eta2 + b * cos_theta * cos_eta2
        tan_difference = math.tan((eta2 - eta1) / 2)
        alpha = math.sin(eta2 - eta1) * (math.sqrt(4 + (3 * tan_difference * tan_difference)) - 1) / 3
        q1x = e1x + alpha * ep1x
        q1y = e1y + alpha * ep1y
        q2x = e2x - alpha * ep2x
        q2y = e2y - alpha * ep2y
        path.rLineTo(0.0, 0.0)
        path.cubicTo(_f(q1x), _f(q1y), _f(q2x), _f(q2y), _f(e2x), _f(e2y))
        eta1 = eta2
        e1x = e2x
        e1y = e2y
        ep1x = ep2x
        ep1y = ep2y
