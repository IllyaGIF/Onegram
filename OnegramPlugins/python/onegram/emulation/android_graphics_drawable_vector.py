import math
import re

from onegram import jcollections, jvm
from onegram.emulation.android_color_state import ColorStateList
from onegram.emulation.android_graphics_drawable import (DEFAULT_BLEND_MODE, DENSITY_DEFAULT, LAYOUT_DIRECTION_RTL, ConstantState, Drawable,
                                                         filter_arguments, porter_duff_for, resolve_density, scale_from_density)
from onegram.emulation.android_graphics_geometry import Matrix, Path, PathMeasure
from onegram.emulation.android_graphics_paint import Cap, Join, Paint, Style
from onegram.emulation.android_graphics_rect import Insets, PixelFormat, Rect, RectF
from onegram.emulation.java_lang_core import float32
from onegram.jvm import JavaObject, java_class
from onegram.emulation.xmlpull import XmlPullParserException

ANDROID_NAMESPACE = 'http://schemas.android.com/apk/res/android'
MAX_CACHED_BITMAP_SIZE = 2048
_VALID_COMMANDS = frozenset('MmLlHhVvCcSsQqTtAaZz')
_SK_PI = float32(3.14159265)
_NEARLY_ZERO = 1.0 / 4096
_FLOAT_PREFIX = re.compile(r'[ \t\n\v\f\r]*([+-]?(?:0[xX](?:[0-9a-fA-F]+\.?[0-9a-fA-F]*|\.[0-9a-fA-F]+)(?:[pP][+-]?[0-9]+)?'
                           r'|(?:[0-9]+\.?[0-9]*|\.[0-9]+)(?:[eE][+-]?[0-9]+)?|[iI][nN][fF](?:[iI][nN][iI][tT][yY])?|[nN][aA][nN]))')
_FLOAT_MAX = 3.4028234663852886e38


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _i32(value):
    return jcollections._int32(int(value))


class _ParseResult(object):
    def __init__(self):
        self.failure_occurred = False
        self.failure_message = ''

    def fail(self, message):
        self.failure_occurred = True
        self.failure_message = message


def _strtof(text):
    match = _FLOAT_PREFIX.match(text)
    if match is None:
        return 0.0, False, False
    token = match.group(1)
    body = token.lstrip('+-')
    if body[:2] in ('0x', '0X'):
        value = float.fromhex(token)
    else:
        value = float(token)
    if math.isinf(value) and body[:1] not in ('i', 'I'):
        return math.copysign(math.inf, value), True, True
    if abs(value) > _FLOAT_MAX and math.isfinite(value):
        return math.copysign(math.inf, value), True, True
    return float32(value), True, False


def _parse_float(result, text, start, length):
    value, converted, out_of_range = _strtof(text[start:])
    if out_of_range:
        result.fail('Float out of range:  ' + text[start:start + length])
    if value == 0 and not converted:
        result.fail('No float number found: ' + text[start:start + length])
    return value


def _next_start(text, length, index):
    while index < length:
        char = text[index]
        if ('A' <= char <= 'Z' or 'a' <= char <= 'z') and char not in 'eE':
            return index
        index += 1
    return length


def _extract(text, start, end):
    index = start
    found_separator = False
    end_with_neg_or_dot = False
    second_dot = False
    exponential = False
    while index < end:
        previous_exponential = exponential
        exponential = False
        char = text[index]
        if char in ' ,':
            found_separator = True
        elif char == '-':
            if index != start and not previous_exponential:
                found_separator = True
                end_with_neg_or_dot = True
        elif char == '.':
            if not second_dot:
                second_dot = True
            else:
                found_separator = True
                end_with_neg_or_dot = True
        elif char in 'eE':
            exponential = True
        if found_separator:
            break
        index += 1
    return index, end_with_neg_or_dot


def _get_floats(points, result, text, start, end):
    if text[start] in 'zZ':
        return
    start_position = start + 1
    while start_position < end:
        end_position, end_with_neg_or_dot = _extract(text, start_position, end)
        if start_position < end_position:
            value = _parse_float(result, text, start_position, end - start_position)
            if result.failure_occurred:
                return
            points.append(value)
        start_position = end_position if end_with_neg_or_dot else end_position + 1


def parse_path_data(data, result, text):
    if text is None:
        result.fail('Path string cannot be NULL.')
        return
    length = len(text)
    start = 0
    while start < length and text[start].isspace():
        start += 1
    if start == length:
        result.fail('Path string cannot be empty.')
        return
    end = start + 1
    while end < length:
        end = _next_start(text, length, end)
        points = []
        _get_floats(points, result, text, start, end)
        if text[start] not in _VALID_COMMANDS:
            result.fail('Invalid command found')
            return
        if result.failure_occurred:
            return
        data.verbs.append(text[start])
        data.verb_sizes.append(len(points))
        data.points.extend(points)
        start = end
        end += 1
    if end - start == 1 and start < length:
        if text[start] not in _VALID_COMMANDS:
            result.fail('Invalid command found')
            return
        data.verbs.append(text[start])
        data.verb_sizes.append(0)


def _sin_snap(radians):
    value = float32(math.sin(radians))
    return 0.0 if abs(value) <= _NEARLY_ZERO else value


def _cos_snap(radians):
    value = float32(math.cos(radians))
    return 0.0 if abs(value) <= _NEARLY_ZERO else value


def _map_points(matrix, points):
    values = jvm.array_type('float')(points)
    matrix.mapPoints(values)
    return list(values)


def svg_arc_to(path, last_x, last_y, rx, ry, angle, large_arc, sweep_clockwise, x, y):
    rx, ry, angle, x, y = float32(rx), float32(ry), float32(angle), float32(x), float32(y)
    if rx == 0 or ry == 0:
        path.lineTo(x, y)
        return
    if last_x == x and last_y == y:
        path.lineTo(x, y)
        return
    rx, ry = abs(rx), abs(ry)
    mid_x = float32(float32(last_x - x) * 0.5)
    mid_y = float32(float32(last_y - y) * 0.5)
    transform = Matrix()
    transform.setRotate(-angle)
    transformed_x, transformed_y = _map_points(transform, [mid_x, mid_y])
    square_rx = float32(rx * rx)
    square_ry = float32(ry * ry)
    square_x = float32(transformed_x * transformed_x)
    square_y = float32(transformed_y * transformed_y)
    radii_scale = float32(float32(square_x / square_rx) + float32(square_y / square_ry))
    if radii_scale > 1:
        radii_scale = float32(math.sqrt(radii_scale))
        rx = float32(rx * radii_scale)
        ry = float32(ry * radii_scale)
    transform.setScale(float32(1 / rx), float32(1 / ry))
    transform.preRotate(-angle)
    unit = _map_points(transform, [last_x, last_y, x, y])
    delta_x = float32(unit[2] - unit[0])
    delta_y = float32(unit[3] - unit[1])
    distance = float32(float32(delta_x * delta_x) + float32(delta_y * delta_y))
    scale_factor_squared = max(float32(float32(1 / distance) - 0.25), 0.0)
    scale_factor = float32(math.sqrt(scale_factor_squared))
    if (not sweep_clockwise) != bool(large_arc):
        scale_factor = -scale_factor
    delta_x = float32(delta_x * scale_factor)
    delta_y = float32(delta_y * scale_factor)
    center_x = float32(float32(unit[0] + unit[2]) * 0.5)
    center_y = float32(float32(unit[1] + unit[3]) * 0.5)
    center_x = float32(center_x - delta_y)
    center_y = float32(center_y + delta_x)
    theta1 = float32(math.atan2(float32(unit[1] - center_y), float32(unit[0] - center_x)))
    theta2 = float32(math.atan2(float32(unit[3] - center_y), float32(unit[2] - center_x)))
    theta_arc = float32(theta2 - theta1)
    if theta_arc < 0 and sweep_clockwise:
        theta_arc = float32(theta_arc + float32(_SK_PI * 2))
    elif theta_arc > 0 and not sweep_clockwise:
        theta_arc = float32(theta_arc - float32(_SK_PI * 2))
    if abs(theta_arc) < float32(_SK_PI / (1000 * 1000)):
        path.lineTo(x, y)
        return
    transform.setRotate(angle)
    transform.preScale(rx, ry)
    segments = int(math.ceil(float32(abs(float32(theta_arc / float32(2 * _SK_PI / 3))))))
    theta_width = float32(theta_arc / segments)
    t = float32(math.tan(float32(0.5 * theta_width)))
    if not math.isfinite(t):
        return
    start_theta = theta1
    weight = float32(math.sqrt(float32(0.5 + float32(float32(math.cos(theta_width)) * 0.5))))
    expect_integers = (abs(float32(_SK_PI / 2 - abs(theta_width))) <= _NEARLY_ZERO and rx == math.floor(rx) and ry == math.floor(ry)
                       and x == math.floor(x) and y == math.floor(y))
    for _segment in range(segments):
        end_theta = float32(start_theta + theta_width)
        sin_end = _sin_snap(end_theta)
        cos_end = _cos_snap(end_theta)
        end_x = float32(cos_end + center_x)
        end_y = float32(sin_end + center_y)
        control_x = float32(end_x + float32(t * sin_end))
        control_y = float32(end_y - float32(t * cos_end))
        mapped = _map_points(transform, [control_x, control_y, end_x, end_y])
        if expect_integers:
            mapped = [float(math.floor(value + 0.5)) for value in mapped]
        path.conicTo(mapped[0], mapped[1], mapped[2], mapped[3], weight)
        start_theta = end_theta
    path.setLastPoint(x, y)


class _PathResolver(object):
    def __init__(self):
        self.current_x = 0.0
        self.current_y = 0.0
        self.ctrl_x = 0.0
        self.ctrl_y = 0.0
        self.segment_start_x = 0.0
        self.segment_start_y = 0.0

    def add_command(self, path, previous, command, points, start, end):
        increments = {'z': 2, 'Z': 2, 'm': 2, 'M': 2, 'l': 2, 'L': 2, 't': 2, 'T': 2, 'h': 1, 'H': 1, 'v': 1, 'V': 1, 'c': 6, 'C': 6,
                      's': 4, 'S': 4, 'q': 4, 'Q': 4, 'a': 7, 'A': 7}
        if command in 'zZ':
            path.close()
            self.current_x, self.current_y = self.segment_start_x, self.segment_start_y
            self.ctrl_x, self.ctrl_y = self.segment_start_x, self.segment_start_y
            path.moveTo(self.current_x, self.current_y)
        increment = increments[command]

        def at(index):
            if index >= len(points):
                raise _exc('java.lang.IllegalArgumentException', 'Malformed path data: command %s has too few arguments' % command)
            return points[index]
        k = start
        while k < end:
            f = float32
            if command == 'm':
                self.current_x = f(self.current_x + at(k))
                self.current_y = f(self.current_y + at(k + 1))
                if k > start:
                    path.rLineTo(at(k), at(k + 1))
                else:
                    path.rMoveTo(at(k), at(k + 1))
                    self.segment_start_x, self.segment_start_y = self.current_x, self.current_y
            elif command == 'M':
                self.current_x, self.current_y = at(k), at(k + 1)
                if k > start:
                    path.lineTo(at(k), at(k + 1))
                else:
                    path.moveTo(at(k), at(k + 1))
                    self.segment_start_x, self.segment_start_y = self.current_x, self.current_y
            elif command == 'l':
                path.rLineTo(at(k), at(k + 1))
                self.current_x = f(self.current_x + at(k))
                self.current_y = f(self.current_y + at(k + 1))
            elif command == 'L':
                path.lineTo(at(k), at(k + 1))
                self.current_x, self.current_y = at(k), at(k + 1)
            elif command == 'h':
                path.rLineTo(at(k), 0.0)
                self.current_x = f(self.current_x + at(k))
            elif command == 'H':
                path.lineTo(at(k), self.current_y)
                self.current_x = at(k)
            elif command == 'v':
                path.rLineTo(0.0, at(k))
                self.current_y = f(self.current_y + at(k))
            elif command == 'V':
                path.lineTo(self.current_x, at(k))
                self.current_y = at(k)
            elif command == 'c':
                path.rCubicTo(at(k), at(k + 1), at(k + 2), at(k + 3), at(k + 4), at(k + 5))
                self.ctrl_x = f(self.current_x + at(k + 2))
                self.ctrl_y = f(self.current_y + at(k + 3))
                self.current_x = f(self.current_x + at(k + 4))
                self.current_y = f(self.current_y + at(k + 5))
            elif command == 'C':
                path.cubicTo(at(k), at(k + 1), at(k + 2), at(k + 3), at(k + 4), at(k + 5))
                self.current_x, self.current_y = at(k + 4), at(k + 5)
                self.ctrl_x, self.ctrl_y = at(k + 2), at(k + 3)
            elif command == 's':
                reflective_x = reflective_y = 0.0
                if previous in 'csCS':
                    reflective_x = f(self.current_x - self.ctrl_x)
                    reflective_y = f(self.current_y - self.ctrl_y)
                path.rCubicTo(reflective_x, reflective_y, at(k), at(k + 1), at(k + 2), at(k + 3))
                self.ctrl_x = f(self.current_x + at(k))
                self.ctrl_y = f(self.current_y + at(k + 1))
                self.current_x = f(self.current_x + at(k + 2))
                self.current_y = f(self.current_y + at(k + 3))
            elif command == 'S':
                reflective_x, reflective_y = self.current_x, self.current_y
                if previous in 'csCS':
                    reflective_x = f(f(2 * self.current_x) - self.ctrl_x)
                    reflective_y = f(f(2 * self.current_y) - self.ctrl_y)
                path.cubicTo(reflective_x, reflective_y, at(k), at(k + 1), at(k + 2), at(k + 3))
                self.ctrl_x, self.ctrl_y = at(k), at(k + 1)
                self.current_x, self.current_y = at(k + 2), at(k + 3)
            elif command == 'q':
                path.rQuadTo(at(k), at(k + 1), at(k + 2), at(k + 3))
                self.ctrl_x = f(self.current_x + at(k))
                self.ctrl_y = f(self.current_y + at(k + 1))
                self.current_x = f(self.current_x + at(k + 2))
                self.current_y = f(self.current_y + at(k + 3))
            elif command == 'Q':
                path.quadTo(at(k), at(k + 1), at(k + 2), at(k + 3))
                self.ctrl_x, self.ctrl_y = at(k), at(k + 1)
                self.current_x, self.current_y = at(k + 2), at(k + 3)
            elif command == 't':
                reflective_x = reflective_y = 0.0
                if previous in 'qtQT':
                    reflective_x = f(self.current_x - self.ctrl_x)
                    reflective_y = f(self.current_y - self.ctrl_y)
                path.rQuadTo(reflective_x, reflective_y, at(k), at(k + 1))
                self.ctrl_x = f(self.current_x + reflective_x)
                self.ctrl_y = f(self.current_y + reflective_y)
                self.current_x = f(self.current_x + at(k))
                self.current_y = f(self.current_y + at(k + 1))
            elif command == 'T':
                reflective_x, reflective_y = self.current_x, self.current_y
                if previous in 'qtQT':
                    reflective_x = f(f(2 * self.current_x) - self.ctrl_x)
                    reflective_y = f(f(2 * self.current_y) - self.ctrl_y)
                path.quadTo(reflective_x, reflective_y, at(k), at(k + 1))
                self.ctrl_x, self.ctrl_y = reflective_x, reflective_y
                self.current_x, self.current_y = at(k), at(k + 1)
            elif command == 'a':
                svg_arc_to(path, self.current_x, self.current_y, at(k), at(k + 1), at(k + 2), at(k + 3) != 0, at(k + 4) != 0,
                           f(at(k + 5) + self.current_x), f(at(k + 6) + self.current_y))
                self.current_x = f(self.current_x + at(k + 5))
                self.current_y = f(self.current_y + at(k + 6))
                self.ctrl_x, self.ctrl_y = self.current_x, self.current_y
            elif command == 'A':
                svg_arc_to(path, self.current_x, self.current_y, at(k), at(k + 1), at(k + 2), at(k + 3) != 0, at(k + 4) != 0, at(k + 5),
                           at(k + 6))
                self.current_x, self.current_y = at(k + 5), at(k + 6)
                self.ctrl_x, self.ctrl_y = self.current_x, self.current_y
            previous = command
            k += increment


def verbs_to_path(path, data):
    resolver = _PathResolver()
    previous = 'm'
    start = 0
    path.reset()
    for verb, size in zip(data.verbs, data.verb_sizes):
        resolver.add_command(path, previous, verb, data.points, start, start + size)
        previous = verb
        start += size


@java_class('android.util.PathParser$PathData')
class PathData(JavaObject):
    def __init__(self, source=None):
        self.verbs = []
        self.verb_sizes = []
        self.points = []
        if isinstance(source, PathData):
            self.setPathData(source)
        elif source is not None:
            result = _ParseResult()
            parse_path_data(self, result, source)
            if result.failure_occurred:
                raise _exc('java.lang.IllegalArgumentException', 'Invalid pathData: ' + source)

    def getNativePtr(self):
        return id(self)

    def setPathData(self, source):
        self.verbs = list(source.verbs)
        self.verb_sizes = list(source.verb_sizes)
        self.points = list(source.points)


@java_class('android.util.PathParser')
class PathParser(JavaObject):
    PathData = PathData

    @staticmethod
    def createPathFromPathData(*arguments):
        if len(arguments) == 2:
            out_path, data = arguments
            verbs_to_path(out_path, data)
            return None
        text = arguments[0]
        if text is None:
            raise _exc('java.lang.IllegalArgumentException', 'Path string can not be null.')
        path = Path()
        data = PathData()
        result = _ParseResult()
        parse_path_data(data, result, text)
        if not result.failure_occurred and not data.verbs:
            result.fail('No verbs found in the string for pathData: ' + text)
        if result.failure_occurred:
            raise _exc('java.lang.IllegalArgumentException', result.failure_message)
        verbs_to_path(path, data)
        return path

    @staticmethod
    def canMorph(data_from, data_to):
        if len(data_from.verbs) != len(data_to.verbs):
            return False
        for index in range(len(data_from.verbs)):
            if data_from.verbs[index] != data_to.verbs[index] or data_from.verb_sizes[index] != data_to.verb_sizes[index]:
                return False
        return True

    @staticmethod
    def interpolatePathData(out_data, data_from, data_to, fraction):
        if not PathParser.canMorph(data_from, data_to):
            return False
        fraction = float32(fraction)
        inverse = float32(1 - fraction)
        out_data.verb_sizes = list(data_from.verb_sizes)
        out_data.verbs = list(data_from.verbs)
        out_data.points = [float32(float32(a * inverse) + float32(b * fraction)) for a, b in zip(data_from.points, data_to.points)]
        return True


class _TreeLink(object):
    def __init__(self):
        self.dirty = True


class VObject(JavaObject):
    _tree = None

    def setTree(self, tree):
        self._tree = tree

    def _changed(self):
        if self._tree is not None:
            self._tree.dirty = True

    def draw(self, canvas, anti_alias):
        raise _exc('java.lang.AbstractMethodError', 'draw')

    def canApplyTheme(self):
        return False

    def onStateChange(self, state_set):
        return False

    def isStateful(self):
        return False

    def hasFocusStateSpecified(self):
        return False


_GROUP_PROPERTIES = ('rotation', 'pivotX', 'pivotY', 'scaleX', 'scaleY', 'translateX', 'translateY')


@java_class('android.graphics.drawable.VectorDrawable$VGroup')
class VGroup(VObject):
    def __init__(self, copy_source=None, targets=None):
        self._children = []
        self._is_stateful = False
        self._changing_configurations = 0
        self._theme_attrs = None
        self._group_name = None
        self._transform = [0.0, 0.0, 0.0, 1.0, 1.0, 0.0, 0.0]
        if copy_source is None:
            return
        self._is_stateful = copy_source._is_stateful
        self._theme_attrs = copy_source._theme_attrs
        self._group_name = copy_source._group_name
        self._changing_configurations = copy_source._changing_configurations
        self._transform = list(copy_source._transform)
        if self._group_name is not None:
            targets[self._group_name] = self
        for child in copy_source._children:
            if isinstance(child, VGroup):
                self.addChild(VGroup(child, targets))
                continue
            if isinstance(child, VFullPath):
                path = VFullPath(child)
            elif isinstance(child, VClipPath):
                path = VClipPath(child)
            else:
                raise _exc('java.lang.IllegalStateException', 'Unknown object in the tree!')
            self.addChild(path)
            if path.mPathName is not None:
                targets[path.mPathName] = path

    def getGroupName(self):
        return self._group_name

    def addChild(self, child):
        self._children.append(child)
        self._is_stateful |= child.isStateful()

    def setTree(self, tree):
        VObject.setTree(self, tree)
        for child in self._children:
            child.setTree(tree)

    def onStateChange(self, state_set):
        changed = False
        for child in self._children:
            if child.isStateful():
                changed |= child.onStateChange(state_set)
        return changed

    def isStateful(self):
        return self._is_stateful

    def hasFocusStateSpecified(self):
        result = False
        for child in self._children:
            if child.isStateful():
                result |= child.hasFocusStateSpecified()
        return result

    def canApplyTheme(self):
        if self._theme_attrs is not None:
            return True
        return any(child.canApplyTheme() for child in self._children)

    def _get(self, index):
        return self._transform[index]

    def _set(self, index, value):
        value = float32(value)
        if self._transform[index] != value:
            self._transform[index] = value
            self._changed()

    def getRotation(self):
        return self._get(0)

    def setRotation(self, rotation):
        self._set(0, rotation)

    def getPivotX(self):
        return self._get(1)

    def setPivotX(self, pivot_x):
        self._set(1, pivot_x)

    def getPivotY(self):
        return self._get(2)

    def setPivotY(self, pivot_y):
        self._set(2, pivot_y)

    def getScaleX(self):
        return self._get(3)

    def setScaleX(self, scale_x):
        self._set(3, scale_x)

    def getScaleY(self):
        return self._get(4)

    def setScaleY(self, scale_y):
        self._set(4, scale_y)

    def getTranslateX(self):
        return self._get(5)

    def setTranslateX(self, translate_x):
        self._set(5, translate_x)

    def getTranslateY(self):
        return self._get(6)

    def setTranslateY(self, translate_y):
        self._set(6, translate_y)

    def local_matrix(self):
        rotation, pivot_x, pivot_y, scale_x, scale_y, translate_x, translate_y = self._transform
        matrix = Matrix()
        matrix.postTranslate(-pivot_x, -pivot_y)
        matrix.postScale(scale_x, scale_y)
        matrix.postRotate(rotation, 0.0, 0.0)
        matrix.postTranslate(float32(translate_x + pivot_x), float32(translate_y + pivot_y))
        return matrix

    def draw(self, canvas, anti_alias):
        count = canvas.save()
        canvas.concat(self.local_matrix())
        for child in self._children:
            child.draw(canvas, anti_alias)
        canvas.restoreToCount(count)


class VPath(VObject):
    def __init__(self, copy_source=None):
        self.mPathData = None
        self.mPathName = None
        self.mChangingConfigurations = 0
        self._sk_path = None
        if copy_source is not None:
            self.mPathName = copy_source.mPathName
            self.mChangingConfigurations = copy_source.mChangingConfigurations
            self.mPathData = None if copy_source.mPathData is None else PathData(copy_source.mPathData)

    def getPathName(self):
        return self.mPathName

    def getPathData(self):
        return self.mPathData

    def setPathData(self, path_data):
        self.mPathData.setPathData(path_data)
        self._sk_path = None
        self._changed()

    def _set_path_string(self, text):
        self.mPathData = PathData(text)
        self._sk_path = None
        self._changed()

    def updated_path(self):
        if self._sk_path is None:
            self._sk_path = Path()
            if self.mPathData is not None:
                verbs_to_path(self._sk_path, self.mPathData)
        return self._sk_path


@java_class('android.graphics.drawable.VectorDrawable$VClipPath')
class VClipPath(VPath):
    def draw(self, canvas, anti_alias):
        canvas.clipPath(self.updated_path())


_FULL_PATH_DEFAULTS = (0.0, 0, 1.0, 0, 1.0, 0.0, 1.0, 0.0, 0, 0, 4.0, 0)
(_STROKE_WIDTH, _STROKE_COLOR, _STROKE_ALPHA, _FILL_COLOR, _FILL_ALPHA, _TRIM_START, _TRIM_END, _TRIM_OFFSET, _LINE_CAP, _LINE_JOIN,
 _MITER_LIMIT, _FILL_TYPE) = range(12)


def _apply_alpha(color, alpha):
    alpha_byte = int(float32(((color >> 24) & 0xff) * alpha)) & 0xff
    return _i32((color & 0x00ffffff) | (alpha_byte << 24))


def _apply_trim(path, start, end, offset):
    if start == 0.0 and end == 1.0:
        return path
    trimmed = Path()
    if start == end:
        return trimmed
    measure = PathMeasure(path, False)
    length = measure.getLength()
    trim_start = float32(length * float32(math.fmod(float32(start + offset), 1.0)))
    trim_end = float32(length * float32(math.fmod(float32(end + offset), 1.0)))
    if trim_start > trim_end:
        measure.getSegment(trim_start, length, trimmed, True)
        if trim_end > 0:
            measure.getSegment(0.0, trim_end, trimmed, True)
    else:
        measure.getSegment(trim_start, trim_end, trimmed, True)
    return trimmed


@java_class('android.graphics.drawable.VectorDrawable$VFullPath')
class VFullPath(VPath):
    def __init__(self, copy_source=None):
        VPath.__init__(self, copy_source)
        self._theme_attrs = None
        self.mStrokeColors = None
        self.mFillColors = None
        self._properties = list(_FULL_PATH_DEFAULTS)
        self._fill_gradient = None
        self._stroke_gradient = None
        self._trimmed = None
        if copy_source is not None:
            self._theme_attrs = copy_source._theme_attrs
            self.mStrokeColors = copy_source.mStrokeColors
            self.mFillColors = copy_source.mFillColors
            self._properties = list(copy_source._properties)
            self._fill_gradient = copy_source._fill_gradient
            self._stroke_gradient = copy_source._stroke_gradient

    def _set(self, index, value):
        if self._properties[index] != value:
            self._properties[index] = value
            if index in (_TRIM_START, _TRIM_END, _TRIM_OFFSET):
                self._trimmed = None
            self._changed()

    def setPathData(self, path_data):
        VPath.setPathData(self, path_data)
        self._trimmed = None

    def _set_path_string(self, text):
        VPath._set_path_string(self, text)
        self._trimmed = None

    def onStateChange(self, state_set):
        changed = False
        if isinstance(self.mStrokeColors, ColorStateList):
            old_color = self.getStrokeColor()
            new_color = self.mStrokeColors.getColorForState(state_set, old_color)
            changed |= old_color != new_color
            if old_color != new_color:
                self._set(_STROKE_COLOR, new_color)
        if isinstance(self.mFillColors, ColorStateList):
            old_color = self.getFillColor()
            new_color = self.mFillColors.getColorForState(state_set, old_color)
            changed |= old_color != new_color
            if old_color != new_color:
                self._set(_FILL_COLOR, new_color)
        return changed

    def isStateful(self):
        return self.mStrokeColors is not None or self.mFillColors is not None

    def hasFocusStateSpecified(self):
        return (isinstance(self.mStrokeColors, ColorStateList) and self.mStrokeColors.hasFocusStateSpecified()
                and isinstance(self.mFillColors, ColorStateList) and self.mFillColors.hasFocusStateSpecified())

    def canApplyTheme(self):
        if self._theme_attrs is not None:
            return True
        return ((self.mFillColors is not None and self.mFillColors.canApplyTheme())
                or (self.mStrokeColors is not None and self.mStrokeColors.canApplyTheme()))

    def getStrokeColor(self):
        return self._properties[_STROKE_COLOR]

    def setStrokeColor(self, color):
        self.mStrokeColors = None
        self._set(_STROKE_COLOR, _i32(color))

    def getStrokeWidth(self):
        return self._properties[_STROKE_WIDTH]

    def setStrokeWidth(self, width):
        self._set(_STROKE_WIDTH, float32(width))

    def getStrokeAlpha(self):
        return self._properties[_STROKE_ALPHA]

    def setStrokeAlpha(self, alpha):
        self._set(_STROKE_ALPHA, float32(alpha))

    def getFillColor(self):
        return self._properties[_FILL_COLOR]

    def setFillColor(self, color):
        self.mFillColors = None
        self._set(_FILL_COLOR, _i32(color))

    def getFillAlpha(self):
        return self._properties[_FILL_ALPHA]

    def setFillAlpha(self, alpha):
        self._set(_FILL_ALPHA, float32(alpha))

    def getTrimPathStart(self):
        return self._properties[_TRIM_START]

    def setTrimPathStart(self, value):
        self._set(_TRIM_START, float32(value))

    def getTrimPathEnd(self):
        return self._properties[_TRIM_END]

    def setTrimPathEnd(self, value):
        self._set(_TRIM_END, float32(value))

    def getTrimPathOffset(self):
        return self._properties[_TRIM_OFFSET]

    def setTrimPathOffset(self, value):
        self._set(_TRIM_OFFSET, float32(value))

    def _render_path(self):
        path = self.updated_path()
        properties = self._properties
        if properties[_TRIM_START] != 0.0 or properties[_TRIM_END] != 1.0:
            if self._trimmed is None:
                self._trimmed = _apply_trim(path, properties[_TRIM_START], properties[_TRIM_END], properties[_TRIM_OFFSET])
            path = self._trimmed
        if self._fill_gradient is not None or properties[_FILL_COLOR] != 0:
            path.setFillType(Path.FillType.values()[properties[_FILL_TYPE]])
        return path

    def draw(self, canvas, anti_alias):
        properties = self._properties
        path = self._render_path()
        paint = Paint()
        needs_fill = False
        if self._fill_gradient is not None:
            paint.setColor(_apply_alpha(-16777216, properties[_FILL_ALPHA]))
            paint.setShader(self._fill_gradient)
            needs_fill = True
        elif properties[_FILL_COLOR] != 0:
            paint.setColor(_apply_alpha(properties[_FILL_COLOR], properties[_FILL_ALPHA]))
            needs_fill = True
        if needs_fill:
            paint.setStyle(Style.FILL)
            paint.setAntiAlias(anti_alias)
            canvas.drawPath(path, paint)
        needs_stroke = False
        if self._stroke_gradient is not None:
            paint.setColor(_apply_alpha(-16777216, properties[_STROKE_ALPHA]))
            paint.setShader(self._stroke_gradient)
            needs_stroke = True
        elif properties[_STROKE_COLOR] != 0:
            paint.setColor(_apply_alpha(properties[_STROKE_COLOR], properties[_STROKE_ALPHA]))
            needs_stroke = True
        if needs_stroke:
            paint.setStyle(Style.STROKE)
            paint.setAntiAlias(anti_alias)
            paint.setStrokeJoin(Join.values()[properties[_LINE_JOIN]])
            paint.setStrokeCap(Cap.values()[properties[_LINE_CAP]])
            paint.setStrokeMiter(properties[_MITER_LIMIT])
            paint.setStrokeWidth(properties[_STROKE_WIDTH])
            canvas.drawPath(path, paint)


@java_class('android.graphics.drawable.VectorDrawable$VectorDrawableState')
class VectorDrawableState(ConstantState):
    def __init__(self, copy_source=None):
        self.mThemeAttrs = None
        self.mChangingConfigurations = 0
        self.mTint = None
        self.mBlendMode = DEFAULT_BLEND_MODE
        self.mAutoMirrored = False
        self.mBaseWidth = 0
        self.mBaseHeight = 0
        self.mViewportWidth = 0.0
        self.mViewportHeight = 0.0
        self.mOpticalInsets = Insets.NONE
        self.mRootName = None
        self.mDensity = DENSITY_DEFAULT
        self.mVGTargetsMap = {}
        self.mCacheDirty = False
        self._cached_theme_attrs = None
        self._cached_tint = None
        self._cached_blend_mode = None
        self._cached_auto_mirrored = False
        self._tree = _TreeLink()
        self._root_alpha = 1.0
        self._anti_alias = True
        self._allow_caching = True
        self._cache_bitmap = None
        if copy_source is not None:
            self.mThemeAttrs = copy_source.mThemeAttrs
            self.mChangingConfigurations = copy_source.mChangingConfigurations
            self.mTint = copy_source.mTint
            self.mBlendMode = copy_source.mBlendMode
            self.mAutoMirrored = copy_source.mAutoMirrored
            self.mRootGroup = VGroup(copy_source.mRootGroup, self.mVGTargetsMap)
            self._root_alpha = copy_source._root_alpha
            self._anti_alias = copy_source._anti_alias
            self._allow_caching = copy_source._allow_caching
            self.mBaseWidth = copy_source.mBaseWidth
            self.mBaseHeight = copy_source.mBaseHeight
            self.setViewportSize(copy_source.mViewportWidth, copy_source.mViewportHeight)
            self.mOpticalInsets = copy_source.mOpticalInsets
            self.mRootName = copy_source.mRootName
            self.mDensity = copy_source.mDensity
            if copy_source.mRootName is not None:
                self.mVGTargetsMap[copy_source.mRootName] = self
        else:
            self.mRootGroup = VGroup()
        self.onTreeConstructionFinished()

    def onTreeConstructionFinished(self):
        self.mRootGroup.setTree(self._tree)
        self._tree.dirty = True

    def canReuseCache(self):
        if (not self.mCacheDirty and self._cached_theme_attrs is self.mThemeAttrs and self._cached_tint is self.mTint
                and self._cached_blend_mode is self.mBlendMode and self._cached_auto_mirrored == self.mAutoMirrored):
            return True
        self.updateCacheStates()
        return False

    def updateCacheStates(self):
        self._cached_theme_attrs = self.mThemeAttrs
        self._cached_tint = self.mTint
        self._cached_blend_mode = self.mBlendMode
        self._cached_auto_mirrored = self.mAutoMirrored
        self.mCacheDirty = False

    def canApplyTheme(self):
        return (self.mThemeAttrs is not None or (self.mRootGroup is not None and self.mRootGroup.canApplyTheme())
                or (self.mTint is not None and self.mTint.canApplyTheme()) or ConstantState.canApplyTheme(self))

    def newDrawable(self, *arguments):
        return VectorDrawable.from_state(self, arguments[0] if arguments else None)

    def getChangingConfigurations(self):
        return self.mChangingConfigurations | (self.mTint.getChangingConfigurations() if self.mTint is not None else 0)

    def isStateful(self):
        return (self.mTint is not None and self.mTint.isStateful()) or (self.mRootGroup is not None and self.mRootGroup.isStateful())

    def hasFocusStateSpecified(self):
        return ((self.mTint is not None and self.mTint.hasFocusStateSpecified())
                or (self.mRootGroup is not None and self.mRootGroup.hasFocusStateSpecified()))

    def setViewportSize(self, viewport_width, viewport_height):
        self.mViewportWidth = float32(viewport_width)
        self.mViewportHeight = float32(viewport_height)
        self._tree.dirty = True

    def setDensity(self, target_density):
        if self.mDensity != target_density:
            source_density = self.mDensity
            self.mDensity = target_density
            self._apply_density_scaling(source_density, target_density)
            return True
        return False

    def _apply_density_scaling(self, source, target):
        self.mBaseWidth = scale_from_density(self.mBaseWidth, source, target, True)
        self.mBaseHeight = scale_from_density(self.mBaseHeight, source, target, True)
        insets = self.mOpticalInsets
        self.mOpticalInsets = Insets.of(scale_from_density(insets.left, source, target, False), scale_from_density(insets.top, source, target, False),
                                        scale_from_density(insets.right, source, target, False),
                                        scale_from_density(insets.bottom, source, target, False))

    def onStateChange(self, state_set):
        return self.mRootGroup.onStateChange(state_set)

    def setAlpha(self, alpha):
        alpha = float32(alpha)
        if alpha != self._root_alpha:
            self._root_alpha = alpha
            return True
        return False

    def getAlpha(self):
        return self._root_alpha

    def render(self, canvas, color_filter, bounds, needs_mirroring):
        from onegram.emulation.android_graphics_bitmap import Bitmap, Config
        from onegram.emulation.android_graphics_canvas import Canvas
        values = jvm.array_type('float')(9)
        canvas.getMatrix().getValues(values)
        scale_x = scale_y = 1.0
        if values[Matrix.MSKEW_X] == 0 and values[Matrix.MSKEW_Y] == 0:
            scale_x = abs(values[Matrix.MSCALE_X])
            scale_y = abs(values[Matrix.MSCALE_Y])
        scaled_width = min(MAX_CACHED_BITMAP_SIZE, int(float32(bounds.width() * scale_x)))
        scaled_height = min(MAX_CACHED_BITMAP_SIZE, int(float32(bounds.height() * scale_y)))
        if scaled_width <= 0 or scaled_height <= 0:
            return 0
        save_count = canvas.save()
        canvas.translate(float(bounds.left), float(bounds.top))
        if needs_mirroring:
            canvas.translate(float(bounds.width()), 0.0)
            canvas.scale(-1.0, 1.0)
        cache = self._cache_bitmap
        if cache is None or cache.getWidth() != scaled_width or cache.getHeight() != scaled_height:
            cache = self._cache_bitmap = Bitmap.createBitmap(scaled_width, scaled_height, Config.ARGB_8888)
            self._tree.dirty = True
        if self._tree.dirty or not self._allow_caching:
            cache.eraseColor(0)
            cache_canvas = Canvas(cache)
            cache_canvas.scale(float32(scaled_width / self.mViewportWidth), float32(scaled_height / self.mViewportHeight))
            self.mRootGroup.draw(cache_canvas, self._anti_alias)
            self._tree.dirty = False
        paint = Paint()
        paint.setFilterBitmap(True)
        paint.setColorFilter(color_filter)
        paint.setAlpha(int(float32(self._root_alpha * 255)) & 0xff)
        canvas.drawBitmap(cache, Rect(0, 0, scaled_width, scaled_height), RectF(0.0, 0.0, float(bounds.width()), float(bounds.height())), paint)
        canvas.restoreToCount(save_count)
        return scaled_width * scaled_height


@java_class('android.graphics.drawable.VectorDrawable')
class VectorDrawable(Drawable):
    LOGTAG = 'VectorDrawable'
    SHAPE_CLIP_PATH = 'clip-path'
    SHAPE_GROUP = 'group'
    SHAPE_PATH = 'path'
    SHAPE_VECTOR = 'vector'

    def __init__(self):
        self._init_vector(None, None)

    def _init_vector(self, state, resources):
        Drawable.__init__(self)
        self._tint_filter = None
        self._blend_mode_color_filter = None
        self._color_filter = None
        self._mutated = False
        self._target_density = 0
        self._dpi_scaled_width = 0
        self._dpi_scaled_height = 0
        self._dpi_scaled_insets = Insets.NONE
        self._dpi_scaled_dirty = True
        self._tmp_bounds = Rect()
        self._vector_state = VectorDrawableState(state)
        self._update_local_state(resources)

    @staticmethod
    def from_state(state, resources):
        drawable = VectorDrawable.__new__(VectorDrawable)
        drawable._init_vector(state, resources)
        return drawable

    def _update_local_state(self, resources):
        density = resolve_density(resources, self._vector_state.mDensity)
        if self._target_density != density:
            self._target_density = density
            self._dpi_scaled_dirty = True
        self._update_color_filters(self._vector_state.mBlendMode, self._vector_state.mTint)

    def mutate(self):
        if not self._mutated and Drawable.mutate(self) is self:
            self._vector_state = VectorDrawableState(self._vector_state)
            self._mutated = True
        return self

    def clearMutated(self):
        Drawable.clearMutated(self)
        self._mutated = False

    def getTargetByName(self, name):
        return self._vector_state.mVGTargetsMap.get(name)

    def getConstantState(self):
        self._vector_state.mChangingConfigurations = self.getChangingConfigurations()
        return self._vector_state

    def draw(self, canvas):
        self.copyBounds(self._tmp_bounds)
        if self._tmp_bounds.width() <= 0 or self._tmp_bounds.height() <= 0:
            return
        color_filter = self._blend_mode_color_filter if self._color_filter is None else self._color_filter
        self._vector_state.canReuseCache()
        self._vector_state.render(canvas, color_filter, self._tmp_bounds, self._need_mirroring())

    def getAlpha(self):
        return int(float32(self._vector_state.getAlpha() * 255))

    def setAlpha(self, alpha):
        if self._vector_state.setAlpha(float32(int(alpha) / float32(255.0))):
            self.invalidateSelf()

    def setColorFilter(self, *arguments):
        if filter_arguments(self, Drawable, arguments) is not None:
            self._color_filter = arguments[0]
            self.invalidateSelf()

    def getColorFilter(self):
        return self._color_filter

    def setTintList(self, tint):
        state = self._vector_state
        if state.mTint is not tint:
            state.mTint = tint
            self._update_color_filters(state.mBlendMode, tint)
            self.invalidateSelf()

    def setTintBlendMode(self, blend_mode):
        state = self._vector_state
        if state.mBlendMode is not blend_mode:
            state.mBlendMode = blend_mode
            self._update_color_filters(state.mBlendMode, state.mTint)
            self.invalidateSelf()

    def isStateful(self):
        return Drawable.isStateful(self) or (self._vector_state is not None and self._vector_state.isStateful())

    def hasFocusStateSpecified(self):
        return self._vector_state is not None and self._vector_state.hasFocusStateSpecified()

    def onStateChange(self, state_set):
        changed = False
        if self.isStateful():
            self.mutate()
        state = self._vector_state
        if state.onStateChange(state_set):
            changed = True
            state.mCacheDirty = True
        if state.mTint is not None and state.mBlendMode is not None:
            self._update_color_filters(state.mBlendMode, state.mTint)
            changed = True
        return changed

    def _update_color_filters(self, blend_mode, tint):
        self._tint_filter = self.updateTintFilter(self._tint_filter, tint, porter_duff_for(blend_mode))
        self._blend_mode_color_filter = self.updateBlendModeFilter(self._blend_mode_color_filter, tint, blend_mode)

    def getOpacity(self):
        return PixelFormat.TRANSPARENT if self.getAlpha() == 0 else PixelFormat.TRANSLUCENT

    def getIntrinsicWidth(self):
        if self._dpi_scaled_dirty:
            self._compute_vector_size()
        return self._dpi_scaled_width

    def getIntrinsicHeight(self):
        if self._dpi_scaled_dirty:
            self._compute_vector_size()
        return self._dpi_scaled_height

    def getOpticalInsets(self):
        if self._dpi_scaled_dirty:
            self._compute_vector_size()
        return self._dpi_scaled_insets

    def _compute_vector_size(self):
        state = self._vector_state
        insets = state.mOpticalInsets
        source, target = state.mDensity, self._target_density
        if target != source:
            self._dpi_scaled_width = scale_from_density(state.mBaseWidth, source, target, True)
            self._dpi_scaled_height = scale_from_density(state.mBaseHeight, source, target, True)
            self._dpi_scaled_insets = Insets.of(scale_from_density(insets.left, source, target, False),
                                                scale_from_density(insets.top, source, target, False),
                                                scale_from_density(insets.right, source, target, False),
                                                scale_from_density(insets.bottom, source, target, False))
        else:
            self._dpi_scaled_width = state.mBaseWidth
            self._dpi_scaled_height = state.mBaseHeight
            self._dpi_scaled_insets = insets
        self._dpi_scaled_dirty = False

    def canApplyTheme(self):
        return (self._vector_state is not None and self._vector_state.canApplyTheme()) or Drawable.canApplyTheme(self)

    def getPixelSize(self):
        state = self._vector_state
        if state is None or state.mBaseWidth == 0 or state.mBaseHeight == 0 or state.mViewportHeight == 0 or state.mViewportWidth == 0:
            return 1.0
        scale_x = float32(state.mViewportWidth / float32(state.mBaseWidth))
        scale_y = float32(state.mViewportHeight / float32(state.mBaseHeight))
        return min(scale_x, scale_y)

    @staticmethod
    def create(resources, resource_id):
        from onegram.emulation.android_util import Log
        parser = resources.getXml(resource_id)
        try:
            event = parser.next()
            while event != _START_TAG and event != _END_DOCUMENT:
                event = parser.next()
            if event != _START_TAG:
                raise _xml_exception('No start tag found')
            drawable = VectorDrawable()
            drawable.inflate(resources, parser, parser)
            return drawable
        except Exception as error:
            if _is_xml_or_io_error(error):
                Log.e(VectorDrawable.LOGTAG, 'parser error', error)
                return None
            raise

    def getChangingConfigurations(self):
        return Drawable.getChangingConfigurations(self) | self._vector_state.getChangingConfigurations()

    def setAllowCaching(self, allow_caching):
        self._vector_state._allow_caching = bool(allow_caching)

    def _need_mirroring(self):
        return self.isAutoMirrored() and self.getLayoutDirection() == LAYOUT_DIRECTION_RTL

    def setAutoMirrored(self, mirrored):
        if self._vector_state.mAutoMirrored != mirrored:
            self._vector_state.mAutoMirrored = bool(mirrored)
            self.invalidateSelf()

    def isAutoMirrored(self):
        return self._vector_state.mAutoMirrored

    def setAntiAlias(self, antialias):
        self._vector_state._anti_alias = bool(antialias)
        self._vector_state._tree.dirty = True

    def inflate(self, resources, parser, attrs, theme=None):
        state = self._vector_state
        state.mRootGroup.setTree(None)
        state.mRootGroup = VGroup()
        state._tree = _TreeLink()
        state.setDensity(resolve_density(resources, 0))
        reader = _Attributes(resources, attrs)
        self._update_state_from_attributes(reader)
        self._dpi_scaled_dirty = True
        state.mCacheDirty = True
        self._inflate_child_elements(resources, parser, attrs)
        state.onTreeConstructionFinished()
        self._update_local_state(resources)

    def _update_state_from_attributes(self, reader):
        state = self._vector_state
        tint_mode = reader.integer('tintMode', -1, _TINT_MODES)
        if tint_mode != -1:
            state.mBlendMode = Drawable.parseBlendMode(tint_mode, DEFAULT_BLEND_MODE)
        tint = reader.color_state_list('tint')
        if tint is not None:
            state.mTint = tint
        state.mAutoMirrored = reader.boolean('autoMirrored', state.mAutoMirrored)
        state.setViewportSize(reader.number('viewportWidth', state.mViewportWidth), reader.number('viewportHeight', state.mViewportHeight))
        if state.mViewportWidth <= 0:
            raise _xml_exception(reader.position() + '<vector> tag requires viewportWidth > 0')
        if state.mViewportHeight <= 0:
            raise _xml_exception(reader.position() + '<vector> tag requires viewportHeight > 0')
        state.mBaseWidth = reader.dimension_pixel_size('width', state.mBaseWidth)
        state.mBaseHeight = reader.dimension_pixel_size('height', state.mBaseHeight)
        if state.mBaseWidth <= 0:
            raise _xml_exception(reader.position() + '<vector> tag requires width > 0')
        if state.mBaseHeight <= 0:
            raise _xml_exception(reader.position() + '<vector> tag requires height > 0')
        insets = state.mOpticalInsets
        state.mOpticalInsets = Insets.of(reader.dimension_pixel_offset('opticalInsetLeft', insets.left),
                                         reader.dimension_pixel_offset('opticalInsetTop', insets.top),
                                         reader.dimension_pixel_offset('opticalInsetRight', insets.right),
                                         reader.dimension_pixel_offset('opticalInsetBottom', insets.bottom))
        state.setAlpha(reader.number('alpha', state.getAlpha()))
        name = reader.string('name')
        if name is not None:
            state.mRootName = name
            state.mVGTargetsMap[name] = state

    def _inflate_child_elements(self, resources, parser, attrs):
        state = self._vector_state
        no_path_tag = True
        groups = [state.mRootGroup]
        event = parser.getEventType()
        inner_depth = parser.getDepth() + 1
        while event != _END_DOCUMENT and (parser.getDepth() >= inner_depth or event != _END_TAG):
            if event == _START_TAG:
                tag = parser.getName()
                current = groups[-1]
                reader = _Attributes(resources, attrs)
                if tag == VectorDrawable.SHAPE_PATH:
                    path = VFullPath()
                    _inflate_full_path(path, reader)
                    current.addChild(path)
                    if path.getPathName() is not None:
                        state.mVGTargetsMap[path.getPathName()] = path
                    no_path_tag = False
                    state.mChangingConfigurations |= path.mChangingConfigurations
                elif tag == VectorDrawable.SHAPE_CLIP_PATH:
                    path = VClipPath()
                    _inflate_clip_path(path, reader)
                    current.addChild(path)
                    if path.getPathName() is not None:
                        state.mVGTargetsMap[path.getPathName()] = path
                    state.mChangingConfigurations |= path.mChangingConfigurations
                elif tag == VectorDrawable.SHAPE_GROUP:
                    group = VGroup()
                    _inflate_group(group, reader)
                    current.addChild(group)
                    groups.append(group)
                    if group.getGroupName() is not None:
                        state.mVGTargetsMap[group.getGroupName()] = group
                    state.mChangingConfigurations |= group._changing_configurations
            elif event == _END_TAG:
                if parser.getName() == VectorDrawable.SHAPE_GROUP:
                    groups.pop()
            event = parser.next()
        if no_path_tag:
            raise _xml_exception('no path defined')


_START_DOCUMENT, _END_DOCUMENT, _START_TAG, _END_TAG, _TEXT = range(5)
_TINT_MODES = {'src_over': 3, 'src_in': 5, 'src_atop': 9, 'multiply': 14, 'screen': 15, 'add': 16}
_LINE_CAPS = {'butt': 0, 'round': 1, 'square': 2}
_LINE_JOINS = {'miter': 0, 'round': 1, 'bevel': 2}
_FILL_TYPES = {'nonZero': 0, 'evenOdd': 1}
_DIMENSION = re.compile(r'^\s*([+-]?(?:[0-9]+\.?[0-9]*|\.[0-9]+)(?:[eE][+-]?[0-9]+)?)\s*(px|dp|dip|sp|pt|in|mm)?\s*$')


def _xml_exception(message):
    return XmlPullParserException(message)


def _is_xml_or_io_error(error):
    from onegram.emulation.java_io import IOException
    return isinstance(error, (IOException, XmlPullParserException))


class _Attributes(object):
    def __init__(self, resources, attrs):
        self._resources = resources
        self._attrs = attrs

    def position(self):
        return self._attrs.getPositionDescription() + ': '

    def _raw(self, name):
        return self._attrs.getAttributeValue(ANDROID_NAMESPACE, name)

    def _reference(self, name):
        return self._attrs.getAttributeResourceValue(ANDROID_NAMESPACE, name, 0)

    def string(self, name):
        reference = self._reference(name)
        if reference != 0:
            return self._resources.getString(reference)
        return self._raw(name)

    def boolean(self, name, default):
        value = self._raw(name)
        if value is None:
            return default
        return value.strip().lower() == 'true'

    def number(self, name, default):
        value = self._raw(name)
        if value is None:
            return float32(default)
        return float32(float(value.strip()))

    def integer(self, name, default, names):
        value = self._raw(name)
        if value is None:
            return default
        value = value.strip()
        if value in names:
            return names[value]
        return int(value, 0)

    def _dimension(self, name):
        reference = self._reference(name)
        if reference != 0:
            return float32(self._resources.getDimension(reference))
        value = self._raw(name)
        if value is None:
            return None
        match = _DIMENSION.match(value)
        if match is None:
            raise _exc('java.lang.UnsupportedOperationException', "Can't convert value at %s to dimension: %s" % (name, value))
        number = float(match.group(1))
        unit = match.group(2) or 'px'
        metrics = self._resources.getDisplayMetrics() if self._resources is not None else None
        density = metrics.density if metrics is not None else 1.0
        scaled = metrics.scaledDensity if metrics is not None else 1.0
        xdpi = metrics.xdpi if metrics is not None else 160.0
        factors = {'px': 1.0, 'dp': density, 'dip': density, 'sp': scaled, 'pt': xdpi / 72.0, 'in': xdpi, 'mm': xdpi / 25.4}
        return float32(number * factors[unit])

    def dimension_pixel_size(self, name, default):
        value = self._dimension(name)
        if value is None:
            return default
        result = int(value + 0.5) if value >= 0 else -int(-value + 0.5)
        if result != 0:
            return result
        if value == 0:
            return 0
        return 1 if value > 0 else -1

    def dimension_pixel_offset(self, name, default):
        value = self._dimension(name)
        if value is None:
            return default
        return int(value)

    def color_state_list(self, name):
        reference = self._reference(name)
        if reference != 0:
            return self._resources.getColorStateList(reference, None)
        value = self._raw(name)
        if value is None:
            return None
        from onegram.emulation.android_graphics_color import Color
        return ColorStateList.valueOf(Color.parseColor(value.strip()))


def _inflate_group(group, reader):
    transform = group._transform
    group._transform = [reader.number('rotation', transform[0]), reader.number('pivotX', transform[1]), reader.number('pivotY', transform[2]),
                        reader.number('scaleX', transform[3]), reader.number('scaleY', transform[4]),
                        reader.number('translateX', transform[5]), reader.number('translateY', transform[6])]
    name = reader.string('name')
    if name is not None:
        group._group_name = name


def _inflate_clip_path(path, reader):
    name = reader.string('name')
    if name is not None:
        path.mPathName = name
    text = reader.string('pathData')
    if text is not None:
        path._set_path_string(text)


def _inflate_full_path(path, reader):
    properties = path._properties
    name = reader.string('name')
    if name is not None:
        path.mPathName = name
    text = reader.string('pathData')
    if text is not None:
        path._set_path_string(text)
    fill_colors = reader.color_state_list('fillColor')
    if fill_colors is not None:
        path.mFillColors = fill_colors if fill_colors.isStateful() or fill_colors.canApplyTheme() else None
        properties[_FILL_COLOR] = fill_colors.getDefaultColor()
    stroke_colors = reader.color_state_list('strokeColor')
    if stroke_colors is not None:
        path.mStrokeColors = stroke_colors if stroke_colors.isStateful() or stroke_colors.canApplyTheme() else None
        properties[_STROKE_COLOR] = stroke_colors.getDefaultColor()
    properties[_FILL_ALPHA] = reader.number('fillAlpha', properties[_FILL_ALPHA])
    properties[_LINE_CAP] = reader.integer('strokeLineCap', properties[_LINE_CAP], _LINE_CAPS)
    properties[_LINE_JOIN] = reader.integer('strokeLineJoin', properties[_LINE_JOIN], _LINE_JOINS)
    properties[_MITER_LIMIT] = reader.number('strokeMiterLimit', properties[_MITER_LIMIT])
    properties[_STROKE_ALPHA] = reader.number('strokeAlpha', properties[_STROKE_ALPHA])
    properties[_STROKE_WIDTH] = reader.number('strokeWidth', properties[_STROKE_WIDTH])
    properties[_TRIM_END] = reader.number('trimPathEnd', properties[_TRIM_END])
    properties[_TRIM_OFFSET] = reader.number('trimPathOffset', properties[_TRIM_OFFSET])
    properties[_TRIM_START] = reader.number('trimPathStart', properties[_TRIM_START])
    properties[_FILL_TYPE] = reader.integer('fillType', properties[_FILL_TYPE], _FILL_TYPES)
    path._trimmed = None
