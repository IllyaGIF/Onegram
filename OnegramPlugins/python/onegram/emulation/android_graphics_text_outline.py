import math

ORIENTATION_TRUETYPE = 0
ORIENTATION_POSTSCRIPT = 1
ORIENTATION_NONE = 2
_SEGMENT_POINTS = {'move': 1, 'line': 1, 'quad': 2, 'cubic': 3}


def contours(segments):
    result = []
    points = None
    operations = None
    for segment in segments:
        kind = segment[0]
        if kind == 'move':
            if points:
                result.append((points, operations))
            points = [(segment[1], segment[2])]
            operations = [('move', 0)]
            continue
        if kind == 'close':
            if points:
                result.append((points, operations))
            points = None
            operations = None
            continue
        if points is None:
            points = [(0.0, 0.0)]
            operations = [('move', 0)]
        indices = []
        for offset in range(_SEGMENT_POINTS[kind]):
            points.append((segment[1 + 2 * offset], segment[2 + 2 * offset]))
            indices.append(len(points) - 1)
        operations.append((kind,) + tuple(indices))
    if points:
        result.append((points, operations))
    return result


def rebuild(parts):
    segments = []
    for points, operations in parts:
        for operation in operations:
            coordinates = []
            for index in operation[1:]:
                coordinates.extend(points[index])
            segments.append((operation[0],) + tuple(coordinates))
        segments.append(('close',))
    return segments


def map_segments(segments, a, b, c, d, tx, ty):
    result = []
    for segment in segments:
        if segment[0] == 'close':
            result.append(segment)
            continue
        values = segment[1:]
        mapped = []
        for index in range(0, len(values), 2):
            x, y = values[index], values[index + 1]
            mapped.append(a * x + c * y + tx)
            mapped.append(b * x + d * y + ty)
        result.append((segment[0],) + tuple(mapped))
    return result


def orientation(parts):
    area = 0.0
    for points, _operations in parts:
        count = len(points)
        if count < 2:
            continue
        previous = points[-1]
        for point in points:
            area += (point[1] - previous[1]) * (point[0] + previous[0])
            previous = point
    if area > 0:
        return ORIENTATION_POSTSCRIPT
    if area < 0:
        return ORIENTATION_TRUETYPE
    return ORIENTATION_NONE


def embolden(segments, x_strength, y_strength):
    parts = contours(segments)
    x_strength /= 2.0
    y_strength /= 2.0
    if (x_strength == 0 and y_strength == 0) or not parts:
        return segments
    direction = orientation(parts)
    if direction == ORIENTATION_NONE:
        return segments
    for points, _operations in parts:
        last = len(points) - 1
        if last < 1:
            continue
        moved = [list(point) for point in points]
        incoming = (0.0, 0.0)
        incoming_length = 0.0
        anchor = (0.0, 0.0)
        anchor_length = 0.0
        i, j, k = last, 0, -1
        while j != i and i != k:
            if j != k:
                dx = points[j][0] - points[i][0]
                dy = points[j][1] - points[i][1]
                outgoing_length = math.hypot(dx, dy)
                if outgoing_length == 0:
                    j = j + 1 if j < last else 0
                    continue
                outgoing = (dx / outgoing_length, dy / outgoing_length)
            else:
                outgoing = anchor
                outgoing_length = anchor_length
            if incoming_length != 0:
                if k < 0:
                    k = i
                    anchor = incoming
                    anchor_length = incoming_length
                dot = incoming[0] * outgoing[0] + incoming[1] * outgoing[1]
                if dot > -0.9375:
                    dot += 1.0
                    shift_x = incoming[1] + outgoing[1]
                    shift_y = incoming[0] + outgoing[0]
                    if direction == ORIENTATION_TRUETYPE:
                        shift_x = -shift_x
                    else:
                        shift_y = -shift_y
                    cross = outgoing[0] * incoming[1] - outgoing[1] * incoming[0]
                    if direction == ORIENTATION_TRUETYPE:
                        cross = -cross
                    limit = min(incoming_length, outgoing_length)
                    shift_x = shift_x * x_strength / dot if x_strength * cross <= limit * dot else shift_x * limit / cross
                    shift_y = shift_y * y_strength / dot if y_strength * cross <= limit * dot else shift_y * limit / cross
                else:
                    shift_x = shift_y = 0.0
                while i != j:
                    moved[i][0] += x_strength + shift_x
                    moved[i][1] += y_strength + shift_y
                    i = i + 1 if i < last else 0
            else:
                i = j
            incoming = outgoing
            incoming_length = outgoing_length
            j = j + 1 if j < last else 0
        points[:] = [tuple(point) for point in moved]
    return rebuild(parts)


def control_box(segments):
    x_min = y_min = math.inf
    x_max = y_max = -math.inf
    for segment in segments:
        values = segment[1:]
        for index in range(0, len(values), 2):
            x, y = values[index], values[index + 1]
            x_min = min(x_min, x)
            x_max = max(x_max, x)
            y_min = min(y_min, y)
            y_max = max(y_max, y)
    if x_min == math.inf:
        return None
    return x_min, y_min, x_max, y_max


def glyph_space(segments, size_x, size_y, skew, strength):
    scaled = map_segments(segments, size_x, 0.0, -skew * size_y, size_y, 0.0, 0.0)
    if strength:
        scaled = embolden(scaled, strength, strength)
    return scaled


def to_paint(segments):
    return map_segments(segments, 1.0, 0.0, 0.0, -1.0, 0.0, 0.0)
