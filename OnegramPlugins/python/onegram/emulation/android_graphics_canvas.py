import array
import contextlib
import math

import _onegram_graphics as native

from onegram import jcollections, jvm
from onegram.emulation.android_graphics_bitmap import Bitmap, Config
from onegram.emulation.android_graphics_color import (BlendMode, BlurMaskFilter, EmbossMaskFilter, PaintFlagsDrawFilter, PorterDuffMode,
                                                      native_mode)
from onegram.emulation.android_graphics_geometry import Matrix, Path, flatten
from onegram.emulation.android_graphics_paint import Align, Cap, Paint, Style
from onegram.emulation.android_graphics_shader import TileMode, invert, shader_program
from onegram.emulation.java_lang_core import Enum, define_enum, float32, utf16
from onegram.jvm import JavaObject, java_class

MAXIMUM_BITMAP_SIZE = 32766
_FLATTEN_TOLERANCE = 0.2
_SRC_OVER = BlendMode.SRC_OVER.ordinal()
_MASK_INTERSECT = 1
_MASK_DIFFERENCE = 0


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _values(matrix):
    target = jvm.array_type('float')(9)
    matrix.getValues(target)
    return tuple(float(value) for value in target)


def _is_affine(m9):
    return m9[6] == 0.0 and m9[7] == 0.0 and m9[8] == 1.0


def _map_point(m9, x, y):
    if _is_affine(m9):
        return m9[0] * x + m9[1] * y + m9[2], m9[3] * x + m9[4] * y + m9[5]
    w = m9[6] * x + m9[7] * y + m9[8]
    if w <= 1e-12:
        return None
    return (m9[0] * x + m9[1] * y + m9[2]) / w, (m9[3] * x + m9[4] * y + m9[5]) / w


def _scale_of(m9):
    sx = math.hypot(m9[0], m9[3])
    sy = math.hypot(m9[1], m9[4])
    scale = max(sx, sy)
    return scale if math.isfinite(scale) and scale > 0 else 1.0


def _map_radius(m9, radius):
    return radius * math.sqrt(math.hypot(m9[0], m9[3]) * math.hypot(m9[1], m9[4]))


def _transform_segments(segments, m9):
    a, b, c, d, e, f = m9[0], m9[1], m9[2], m9[3], m9[4], m9[5]
    result = []
    for segment in segments:
        kind = segment[0]
        if kind == 'close':
            result.append(segment)
            continue
        if kind == 'conic':
            x1, y1, x2, y2, weight = segment[1:]
            result.append(('conic', a * x1 + b * y1 + c, d * x1 + e * y1 + f, a * x2 + b * y2 + c, d * x2 + e * y2 + f, weight))
            continue
        coordinates = segment[1:]
        mapped = []
        for index in range(0, len(coordinates), 2):
            x, y = coordinates[index], coordinates[index + 1]
            mapped.append(a * x + b * y + c)
            mapped.append(d * x + e * y + f)
        result.append((kind,) + tuple(mapped))
    return result


def device_polylines(segments, m9):
    if _is_affine(m9):
        return flatten(_transform_segments(segments, m9), _FLATTEN_TOLERANCE)
    polylines = flatten(segments, _FLATTEN_TOLERANCE / _scale_of(m9))
    result = []
    for polyline in polylines:
        mapped = []
        for index in range(0, len(polyline), 2):
            point = _map_point(m9, polyline[index], polyline[index + 1])
            if point is not None:
                mapped.extend(point)
        if len(mapped) >= 6:
            result.append(tuple(mapped))
    return result


def _polyline_bounds(polylines):
    left = top = math.inf
    right = bottom = -math.inf
    for polyline in polylines:
        xs = polyline[0::2]
        ys = polyline[1::2]
        left = min(left, min(xs))
        right = max(right, max(xs))
        top = min(top, min(ys))
        bottom = max(bottom, max(ys))
    if left > right:
        return None
    return left, top, right, bottom


def _round_out(bounds):
    left, top, right, bottom = bounds
    return int(math.floor(left)), int(math.floor(top)), int(math.ceil(right)), int(math.ceil(bottom))


def _intersect(first, second):
    left = max(first[0], second[0])
    top = max(first[1], second[1])
    right = min(first[2], second[2])
    bottom = min(first[3], second[3])
    if left >= right or top >= bottom:
        return None
    return left, top, right, bottom


def _empty(bounds):
    return bounds is None or bounds[0] >= bounds[2] or bounds[1] >= bounds[3]


def _edges(polylines, origin_x, origin_y):
    data = array.array('f')
    for polyline in polylines:
        count = len(polyline) // 2
        for index in range(count):
            x0, y0 = polyline[index * 2], polyline[index * 2 + 1]
            following = (index + 1) % count
            x1, y1 = polyline[following * 2], polyline[following * 2 + 1]
            if y0 != y1:
                data.extend((x0 - origin_x, y0 - origin_y, x1 - origin_x, y1 - origin_y))
    return data


def rasterize(polylines, fill_type, region, antialias):
    left, top, right, bottom = region
    width, height = right - left, bottom - top
    mask = bytearray(width * height)
    native.fill_edges(mask, width, width, height, _edges(polylines, left, top), int(fill_type), bool(antialias))
    return mask


def _slice(mask, bounds, region):
    width = bounds[2] - bounds[0]
    region_width = region[2] - region[0]
    if region == bounds:
        return mask
    result = bytearray(region_width * (region[3] - region[1]))
    offset_x = region[0] - bounds[0]
    for row in range(region[1], region[3]):
        source = (row - bounds[1]) * width + offset_x
        target = (row - region[1]) * region_width
        result[target:target + region_width] = mask[source:source + region_width]
    return result


def _rect_segments(left, top, right, bottom):
    return [('move', left, top), ('line', right, top), ('line', right, bottom), ('line', left, bottom), ('close',)]


class _Clip(object):
    __slots__ = ('bounds', 'mask')

    def __init__(self, bounds, mask=None):
        self.bounds = bounds
        self.mask = mask

    def is_empty(self):
        return _empty(self.bounds)

    def is_rect(self):
        return self.mask is None

    def slice(self, region):
        if self.mask is None:
            return None
        return _slice(self.mask, self.bounds, region)

    def combine(self, polylines, fill_type, antialias, difference):
        if self.is_empty():
            return self
        bounds = self.bounds
        if not difference and self.mask is None and fill_type in (0, 1) and len(polylines) == 1:
            rect = _axis_rect(polylines[0])
            if rect is not None and (not antialias or all(value == math.floor(value) for value in rect)):
                snapped = rect if antialias else tuple(float(math.floor(value + 0.5)) for value in rect)
                result = _intersect(bounds, (int(snapped[0]), int(snapped[1]), int(snapped[2]), int(snapped[3])))
                return _Clip(result if result is not None else (0, 0, 0, 0))
        coverage = rasterize(polylines, fill_type, bounds, antialias)
        current = self.mask if self.mask is not None else bytearray(b'\xff') * len(coverage)
        if self.mask is not None:
            current = bytearray(current)
        width = bounds[2] - bounds[0]
        native.mask_op(current, width, coverage, width, width, bounds[3] - bounds[1], _MASK_DIFFERENCE if difference else _MASK_INTERSECT)
        return _Clip(bounds, current).trimmed()

    def trimmed(self):
        mask = self.mask
        left, top, right, bottom = self.bounds
        width = right - left
        rows = [row for row in range(bottom - top) if any(mask[row * width:(row + 1) * width])]
        if not rows:
            return _Clip((0, 0, 0, 0))
        first, last = rows[0], rows[-1] + 1
        columns_min = width
        columns_max = 0
        for row in range(first, last):
            line = mask[row * width:(row + 1) * width]
            stripped_left = len(line) - len(line.lstrip(b'\x00'))
            stripped_right = len(line.rstrip(b'\x00'))
            if stripped_right:
                columns_min = min(columns_min, stripped_left)
                columns_max = max(columns_max, stripped_right)
        region = (left + columns_min, top + first, left + columns_max, top + last)
        sliced = _slice(mask, self.bounds, region)
        if all(value == 255 for value in sliced):
            return _Clip(region)
        return _Clip(region, sliced)


def _axis_rect(polyline):
    points = [(polyline[index], polyline[index + 1]) for index in range(0, len(polyline), 2)]
    if len(points) >= 2 and points[0] == points[-1]:
        points = points[:-1]
    if len(points) != 4:
        return None
    xs = sorted(set(point[0] for point in points))
    ys = sorted(set(point[1] for point in points))
    if len(xs) != 2 or len(ys) != 2:
        return None
    for index in range(4):
        x0, y0 = points[index]
        x1, y1 = points[(index + 1) % 4]
        if x0 != x1 and y0 != y1:
            return None
    return xs[0], ys[0], xs[1], ys[1]


class _Surface(object):
    __slots__ = ('pixels', 'stride', 'format', 'width', 'height', 'origin_x', 'origin_y', 'bitmap')

    def __init__(self, pixels, stride, pixel_format, width, height, origin_x=0, origin_y=0, bitmap=None):
        self.pixels = pixels
        self.stride = stride
        self.format = pixel_format
        self.width = width
        self.height = height
        self.origin_x = origin_x
        self.origin_y = origin_y
        self.bitmap = bitmap

    def device_bounds(self):
        return self.origin_x, self.origin_y, self.origin_x + self.width, self.origin_y + self.height

    def draw(self, region, shader, paint_alpha, filters, mode, coverage, clip, dither, emboss=None):
        x = region[0] - self.origin_x
        y = region[1] - self.origin_y
        width = region[2] - region[0]
        height = region[3] - region[1]
        if self.format in (native.FORMAT_RGBA8888, native.FORMAT_A8):
            if self.origin_x or self.origin_y:
                shader = _offset_shader(shader, self.origin_x, self.origin_y)
            native.draw(self.pixels, self.stride, self.format, x, y, width, height, shader, paint_alpha, filters, mode, coverage,
                        width if coverage is not None else 0, clip, width if clip is not None else 0, dither, emboss)
        else:
            scratch = bytearray(width * height * 4)
            native.convert(memoryview(self.pixels)[y * self.stride + x * _bytes_per_pixel(self.format):], self.stride, self.format, scratch, width * 4,
                           native.FORMAT_RGBA8888, width, height)
            native.draw(scratch, width * 4, native.FORMAT_RGBA8888, 0, 0, width, height, _offset_shader(shader, region[0], region[1]), paint_alpha, filters, mode,
                        coverage, width if coverage is not None else 0, clip, width if clip is not None else 0, dither, emboss)
            native.convert(scratch, width * 4, native.FORMAT_RGBA8888, memoryview(self.pixels)[y * self.stride + x * _bytes_per_pixel(self.format):],
                           self.stride, self.format, width, height)
        if self.bitmap is not None:
            self.bitmap.mark_modified()


def _bytes_per_pixel(pixel_format):
    return {native.FORMAT_A8: 1, native.FORMAT_RGB565: 2, native.FORMAT_ARGB4444: 2, native.FORMAT_RGBA8888: 4, native.FORMAT_RGBAF16: 8,
            native.FORMAT_RGBA1010102: 4}[pixel_format]


def _offset_shader(shader, x, y):
    translate = (1.0, 0.0, float(x), 0.0, 1.0, float(y), 0.0, 0.0, 1.0)
    return _retarget(shader, translate)


def _retarget(shader, translate):
    kind = shader[0]
    if kind == 'color':
        return shader
    if kind == 'compose':
        return ('compose', _retarget(shader[1], translate), _retarget(shader[2], translate), shader[3])
    from onegram.emulation.android_graphics_shader import concat
    return (kind, concat(shader[1], translate)) + tuple(shader[2:])


class _State(object):
    __slots__ = ('matrix', 'clip', 'flags', 'layer')

    def __init__(self, matrix, clip, flags=0x1f, layer=None):
        self.matrix = matrix
        self.clip = clip
        self.flags = flags
        self.layer = layer


class _Layer(object):
    __slots__ = ('surface', 'parent', 'paint', 'alpha', 'clip')

    def __init__(self, surface, parent, paint, alpha, clip):
        self.surface = surface
        self.parent = parent
        self.paint = paint
        self.alpha = alpha
        self.clip = clip


@java_class('android.graphics.Canvas$EdgeType')
class EdgeType(Enum):
    pass


define_enum(EdgeType, ('BW', 'AA'))


@java_class('android.graphics.Canvas$VertexMode')
class VertexMode(Enum):
    pass


define_enum(VertexMode, ('TRIANGLES', 'TRIANGLE_STRIP', 'TRIANGLE_FAN'))


def _rect_tuple(rect):
    return float(rect.left), float(rect.top), float(rect.right), float(rect.bottom)


def _check_text_range(length, start, end):
    if (start | end | (end - start) | (length - end)) < 0:
        raise _exc('java.lang.IndexOutOfBoundsException')


def _region_op_allowed(op):
    name = op.name()
    if name not in ('INTERSECT', 'DIFFERENCE'):
        raise _exc('java.lang.IllegalArgumentException', 'Invalid Region.Op - only INTERSECT and DIFFERENCE are allowed')
    return name == 'DIFFERENCE'


def _copy_paint(paint):
    return Paint(paint) if paint is not None else None


@java_class('android.graphics.Canvas')
class Canvas(JavaObject):
    MATRIX_SAVE_FLAG = 0x01
    CLIP_SAVE_FLAG = 0x02
    HAS_ALPHA_LAYER_SAVE_FLAG = 0x04
    FULL_COLOR_LAYER_SAVE_FLAG = 0x08
    CLIP_TO_LAYER_SAVE_FLAG = 0x10
    ALL_SAVE_FLAG = 0x1f
    EdgeType = EdgeType
    VertexMode = VertexMode

    def __init__(self, bitmap=None):
        self.mDensity = Bitmap.DENSITY_NONE
        self.mScreenDensity = Bitmap.DENSITY_NONE
        self._draw_filter = None
        self.mBitmap = None
        self._attach(None, 0, 0)
        if bitmap is not None:
            if not bitmap.isMutable():
                raise _exc('java.lang.IllegalStateException', 'Immutable bitmap passed to Canvas constructor')
            self._throw_if_cannot_draw(bitmap)
            self._attach_bitmap(bitmap)

    def _attach(self, surface, width, height):
        self._surface = surface
        self._width = int(width)
        self._height = int(height)
        self._matrix = Matrix()
        self._clip = _Clip((0, 0, self._width, self._height) if self._width > 0 and self._height > 0 else (0, 0, 0, 0))
        self._stack = []
        self._hook_boundaries = []

    def _attach_bitmap(self, bitmap):
        pixels, stride, width, height, pixel_format = bitmap.pipeline_source()
        self._attach(_Surface(pixels, stride, pixel_format, width, height, 0, 0, bitmap), width, height)
        self.mDensity = bitmap.getDensity()
        self.mBitmap = bitmap

    def _throw_if_cannot_draw(self, bitmap):
        if bitmap.isRecycled():
            raise _exc('java.lang.RuntimeException', 'Canvas: trying to use a recycled bitmap ' + bitmap.toString())
        if not bitmap.isPremultiplied() and bitmap.getConfig() is Config.ARGB_8888 and bitmap.hasAlpha():
            raise _exc('java.lang.RuntimeException', 'Canvas: trying to use a non-premultiplied bitmap ' + bitmap.toString())
        if not self.isHardwareAccelerated() and bitmap.getConfig() is Config.HARDWARE:
            raise _exc('java.lang.IllegalArgumentException', "Software rendering doesn't support hardware bitmaps")

    def setBitmap(self, bitmap):
        if self._hook_boundaries:
            raise _exc('java.lang.IllegalStateException', 'Cannot replace the Canvas bitmap during drawing')
        if self.isHardwareAccelerated():
            raise _exc('java.lang.RuntimeException', "Can't set a bitmap device on a HW accelerated canvas")
        if bitmap is None:
            self._attach(None, 0, 0)
            self.mDensity = Bitmap.DENSITY_NONE
        else:
            if not bitmap.isMutable():
                raise _exc('java.lang.IllegalStateException')
            self._throw_if_cannot_draw(bitmap)
            self._attach_bitmap(bitmap)
        self.mBitmap = bitmap

    def isHardwareAccelerated(self):
        return False

    def isOpaque(self):
        return self.mBitmap is not None and not self.mBitmap.hasAlpha()

    def getWidth(self):
        return self._width

    def getHeight(self):
        return self._height

    def getDensity(self):
        return self.mDensity

    def setDensity(self, density):
        if self.mBitmap is not None:
            self.mBitmap.setDensity(density)
        self.mDensity = int(density)

    def setScreenDensity(self, density):
        self.mScreenDensity = int(density)

    def getMaximumBitmapWidth(self):
        return MAXIMUM_BITMAP_SIZE

    def getMaximumBitmapHeight(self):
        return MAXIMUM_BITMAP_SIZE

    def enableZ(self):
        pass

    def disableZ(self):
        pass

    def getDrawFilter(self):
        return self._draw_filter

    def setDrawFilter(self, draw_filter):
        self._draw_filter = draw_filter

    def save(self, flags=ALL_SAVE_FLAG):
        self._stack.append(_State(self._matrix, self._clip, int(flags)))
        self._matrix = Matrix(self._matrix)
        return len(self._stack)

    def saveLayer(self, *arguments):
        bounds, paint, flags = self._layer_arguments(arguments)
        return self._save_layer(bounds, paint, None, flags)

    def saveLayerAlpha(self, *arguments):
        if len(arguments) in (5, 6):
            bounds = arguments[:4]
            alpha = int(arguments[4])
            flags = int(arguments[5]) if len(arguments) == 6 else Canvas.ALL_SAVE_FLAG
        else:
            bounds = _rect_tuple(arguments[0]) if arguments[0] is not None else None
            alpha = int(arguments[1])
            flags = int(arguments[2]) if len(arguments) == 3 else Canvas.ALL_SAVE_FLAG
        return self._save_layer(bounds, None, min(255, max(0, alpha)), flags)

    def _layer_arguments(self, arguments):
        if len(arguments) in (5, 6):
            bounds = tuple(float(value) for value in arguments[:4])
            return bounds, arguments[4], int(arguments[5]) if len(arguments) == 6 else Canvas.ALL_SAVE_FLAG
        bounds = _rect_tuple(arguments[0]) if arguments[0] is not None else None
        paint = arguments[1] if len(arguments) > 1 else None
        return bounds, paint, int(arguments[2]) if len(arguments) > 2 else Canvas.ALL_SAVE_FLAG

    def _save_layer(self, bounds, paint, alpha, flags):
        count = self.save(flags)
        state = self._stack[-1]
        clip_bounds = self._clip.bounds
        region = clip_bounds
        if bounds is not None and not _empty(region):
            polylines = device_polylines(_rect_segments(*bounds), _values(self._matrix))
            box = _polyline_bounds(polylines)
            region = _intersect(region, _round_out(box)) if box is not None else None
        if self._surface is None or _empty(region):
            state.layer = _Layer(None, self._surface, _copy_paint(paint), alpha, self._clip)
            self._clip = _Clip((0, 0, 0, 0))
            return count
        width, height = region[2] - region[0], region[3] - region[1]
        surface = _Surface(bytearray(width * height * 4), width * 4, native.FORMAT_RGBA8888, width, height, region[0], region[1])
        state.layer = _Layer(surface, self._surface, _copy_paint(paint), alpha, self._clip)
        self._surface = surface
        self._clip = _Clip(region, self._clip.slice(region))
        return count

    def restore(self):
        if not self._stack or (self._hook_boundaries and len(self._stack) <= self._hook_boundaries[-1]):
            raise _exc('java.lang.IllegalStateException', 'Underflow in restore - more restores than saves')
        self._pop()

    def _pop(self, discard=False):
        state = self._stack.pop()
        layer = state.layer
        if layer is not None:
            self._surface = layer.parent
            if not discard and layer.surface is not None and layer.parent is not None:
                self._composite_layer(layer)
        if state.flags & Canvas.MATRIX_SAVE_FLAG or layer is not None:
            self._matrix = state.matrix
        if state.flags & Canvas.CLIP_SAVE_FLAG or layer is not None:
            self._clip = state.clip

    def _composite_layer(self, layer):
        surface = layer.surface
        region = _intersect(surface.device_bounds(), layer.clip.bounds)
        if region is None:
            return
        paint = layer.paint
        alpha = layer.alpha if layer.alpha is not None else (paint.getAlpha() if paint is not None else 255)
        filters = paint.getColorFilter().pipeline() if paint is not None and paint.getColorFilter() is not None else ()
        mode = paint.native_blend() if paint is not None else _SRC_OVER
        shader = ('bitmap', (1.0, 0.0, -float(surface.origin_x), 0.0, 1.0, -float(surface.origin_y), 0.0, 0.0, 1.0), surface.pixels, surface.stride,
                  surface.width, surface.height, native.FORMAT_RGBA8888, TileMode.DECAL.ordinal(), TileMode.DECAL.ordinal(), 0, -16777216)
        self._surface.draw(region, shader, alpha, filters, mode, None, layer.clip.slice(region), False)

    def restoreToCount(self, count):
        count = int(count)
        if count < 1 or (self._hook_boundaries and count <= self._hook_boundaries[-1]):
            raise _exc('java.lang.IllegalArgumentException', 'Underflow in restoreToCount - more restores than saves')
        while len(self._stack) >= count:
            self._pop()

    def getSaveCount(self):
        return len(self._stack) + 1

    @contextlib.contextmanager
    def _hook_transaction(self):
        depth = len(self._stack)
        matrix = Matrix(self._matrix)
        clip = self._clip
        surface = self._surface
        pixels = bytes(surface.pixels) if surface is not None else None
        draw_filter = self._draw_filter
        density = self.mDensity
        screen_density = self.mScreenDensity
        self._hook_boundaries.append(depth)
        try:
            yield
        except BaseException:
            while len(self._stack) > depth:
                self._pop(discard=True)
            self._matrix = matrix
            self._clip = clip
            self._surface = surface
            self._draw_filter = draw_filter
            self.mDensity = density
            self.mScreenDensity = screen_density
            if self.mBitmap is not None:
                self.mBitmap.setDensity(density)
            if pixels is not None:
                surface.pixels[:] = pixels
            raise
        finally:
            self._hook_boundaries.pop()
            while len(self._stack) > depth:
                self._pop(discard=not committed)

    def translate(self, dx, dy):
        if float32(dx) == 0.0 and float32(dy) == 0.0:
            return
        self._matrix.preTranslate(dx, dy)

    def scale(self, sx, sy, *pivot):
        if float32(sx) == 1.0 and float32(sy) == 1.0:
            return
        if pivot:
            self.translate(pivot[0], pivot[1])
            self._matrix.preScale(sx, sy)
            self.translate(-float(pivot[0]), -float(pivot[1]))
            return
        self._matrix.preScale(sx, sy)

    def rotate(self, degrees, *pivot):
        if float32(degrees) == 0.0:
            return
        if pivot:
            self.translate(pivot[0], pivot[1])
            self._matrix.preRotate(degrees)
            self.translate(-float(pivot[0]), -float(pivot[1]))
            return
        self._matrix.preRotate(degrees)

    def skew(self, sx, sy):
        self._matrix.preSkew(sx, sy)

    def concat(self, matrix):
        if matrix is not None:
            self._matrix.preConcat(matrix)

    def setMatrix(self, matrix):
        if matrix is None:
            self._matrix.reset()
        else:
            self._matrix.set(matrix)

    def getMatrix(self, *target):
        if target:
            target[0].set(self._matrix)
            return None
        return Matrix(self._matrix)

    def _clip_segments(self, segments, fill_type, difference):
        polylines = device_polylines(segments, _values(self._matrix))
        if not polylines:
            if not difference:
                self._clip = _Clip((0, 0, 0, 0))
            return not self._clip.is_empty()
        self._clip = self._clip.combine(polylines, fill_type, True, difference)
        return not self._clip.is_empty()

    def clipRect(self, *arguments):
        rect, op = self._rect_and_op(arguments)
        difference = _region_op_allowed(op) if op is not None else False
        return self._clip_segments(_rect_segments(*rect), 0, difference)

    def _rect_and_op(self, arguments):
        if len(arguments) in (4, 5):
            rect = tuple(float(value) for value in arguments[:4])
            return rect, arguments[4] if len(arguments) == 5 else None
        rect = _rect_tuple(arguments[0])
        return rect, arguments[1] if len(arguments) == 2 else None

    def clipOutRect(self, *arguments):
        rect, _op = self._rect_and_op(arguments)
        return self._clip_segments(_rect_segments(*rect), 0, True)

    def clipPath(self, path, op=None):
        difference = _region_op_allowed(op) if op is not None else False
        return self._clip_segments(list(path.iter_segments(True)), path.getFillType().ordinal(), difference)

    def clipOutPath(self, path):
        return self._clip_segments(list(path.iter_segments(True)), path.getFillType().ordinal(), True)

    def clipShader(self, shader):
        if shader is None:
            raise _exc('java.lang.NullPointerException')
        self._apply_shader_clip(shader, False)

    def clipOutShader(self, shader):
        if shader is None:
            raise _exc('java.lang.NullPointerException')
        self._apply_shader_clip(shader, True)

    def _apply_shader_clip(self, shader, difference):
        clip = self._clip
        if clip.is_empty() or self._surface is None:
            return
        bounds = clip.bounds
        width, height = bounds[2] - bounds[0], bounds[3] - bounds[1]
        mask = bytearray(width * height)
        program = shader_program(shader, _values(self._matrix))
        if program is not None:
            translate = (1.0, 0.0, float(bounds[0]), 0.0, 1.0, float(bounds[1]), 0.0, 0.0, 1.0)
            native.draw(mask, width, native.FORMAT_A8, 0, 0, width, height, _retarget(program, translate), 255, (), native.MODE_SRC, None, 0, None, 0,
                        False, None)
        current = clip.mask if clip.mask is not None else bytearray(b'\xff') * (width * height)
        current = bytearray(current)
        native.mask_op(current, width, mask, width, width, height, _MASK_DIFFERENCE if difference else _MASK_INTERSECT)
        self._clip = _Clip(bounds, current).trimmed()

    def getClipBounds(self, *target):
        from onegram.emulation.android_graphics_rect import Rect
        bounds = target[0] if target else Rect()
        clip = self._clip
        if clip.is_empty():
            bounds.set(0, 0, 0, 0)
            return False if target else bounds
        inverse = Matrix()
        if not self._matrix.invert(inverse):
            bounds.set(0, 0, 0, 0)
            return False if target else bounds
        from onegram.emulation.android_graphics_rect import RectF
        local = RectF()
        inverse.mapRect(local, RectF(*clip.bounds))
        bounds.set(_round_int(local.left), _round_int(local.top), _round_int(local.right), _round_int(local.bottom))
        return True if target else bounds

    def quickReject(self, *arguments):
        if arguments and isinstance(arguments[0], Path):
            box = arguments[0].bounds()
            if box is None:
                return True
            rect = box
        elif len(arguments) >= 4:
            rect = tuple(float(value) for value in arguments[:4])
        else:
            rect = _rect_tuple(arguments[0])
        if self._clip.is_empty():
            return True
        polylines = device_polylines(_rect_segments(*rect), _values(self._matrix))
        box = _polyline_bounds(polylines)
        if box is None or not all(math.isfinite(value) for value in box):
            return True
        clip = self._clip.bounds
        return not (box[0] < clip[2] + 1 and box[2] > clip[0] - 1 and box[1] < clip[3] + 1 and box[3] > clip[1] - 1)

    def _paint_for_draw(self, paint):
        if isinstance(self._draw_filter, PaintFlagsDrawFilter):
            paint = Paint(paint)
            paint.setFlags(self._draw_filter.apply(paint.getFlags()))
        return paint

    def _with_shadow(self, paint, render):
        if paint is None:
            raise _exc('java.lang.NullPointerException')
        paint = self._paint_for_draw(paint)
        m9 = _values(self._matrix)
        if paint.hasShadowLayer():
            shadow = Paint(paint)
            shadow.clearShadowLayer()
            shadow.setColor(paint.getShadowLayerColor())
            shadow.setMaskFilter(BlurMaskFilter(paint.getShadowLayerRadius(), BlurMaskFilter.Blur.NORMAL))
            shifted = Matrix(self._matrix)
            shifted.preTranslate(paint.getShadowLayerDx(), paint.getShadowLayerDy())
            render(shadow, _values(shifted))
        render(paint, m9)

    def _source(self, paint, m9):
        shader = paint.getShader()
        program = shader_program(shader, m9, paint.isFilterBitmap(), paint.getColor()) if shader is not None else None
        if program is None:
            return ('color', paint.getColor()), 255
        return program, paint.getAlpha()

    def _filters(self, paint):
        color_filter = paint.getColorFilter()
        return color_filter.pipeline() if color_filter is not None else ()

    def _fill_geometry(self, segments, fill_type, paint, m9):
        style = paint.getStyle()
        effect = paint.getPathEffect()
        if effect is not None:
            source = Path()
            source.set_segments(segments, fill_type)
            filtered = effect.filter(source, paint.getStrokeWidth(), style)
            if filtered is not None:
                segments = list(filtered.iter_segments(True))
                fill_type = filtered.getFillType().ordinal()
        width = paint.getStrokeWidth()
        if style is Style.FILL or (style is Style.FILL_AND_STROKE and width == 0):
            return device_polylines(segments, m9), fill_type
        from onegram.emulation import android_graphics_stroke
        if width == 0:
            device = _transform_segments(segments, m9) if _is_affine(m9) else self._project(segments, m9)
            outline = android_graphics_stroke.stroke(device, 1.0, paint.getStrokeCap().ordinal(), 2, 4.0, 1.0)
            return flatten(outline, _FLATTEN_TOLERANCE), 0
        result, result_fill, _is_fill = android_graphics_stroke.fill_path(segments, fill_type, style.ordinal(), width, paint.getStrokeCap().ordinal(),
                                                                          paint.getStrokeJoin().ordinal(), paint.getStrokeMiter(),
                                                                          min(_scale_of(m9), 1e5))
        return device_polylines(result, m9), result_fill

    def _project(self, segments, m9):
        result = []
        for polyline in device_polylines(segments, m9):
            result.append(('move', polyline[0], polyline[1]))
            for index in range(2, len(polyline), 2):
                result.append(('line', polyline[index], polyline[index + 1]))
        return result

    def _draw_segments(self, segments, fill_type, paint, m9):
        if self._surface is None or self._clip.is_empty():
            return
        polylines, fill_type = self._fill_geometry(segments, fill_type, paint, m9)
        self._draw_polylines(polylines, fill_type, paint, m9)

    def _draw_polylines(self, polylines, fill_type, paint, m9):
        clip = self._clip
        inverse = fill_type >= 2
        if not polylines and not inverse:
            return
        mask_filter = paint.getMaskFilter()
        sigma = _mask_sigma(mask_filter, m9)
        margin = int(math.ceil(3.0 * sigma)) if sigma else 0
        if inverse:
            shape = clip.bounds
        else:
            box = _polyline_bounds(polylines)
            if box is None or not all(math.isfinite(value) for value in box):
                return
            shape = _round_out(box)
        expanded = (clip.bounds[0] - margin, clip.bounds[1] - margin, clip.bounds[2] + margin, clip.bounds[3] + margin)
        shape = _intersect(shape, expanded)
        if shape is None:
            return
        coverage = rasterize(polylines, fill_type, shape, paint.isAntiAlias())
        emboss = None
        if margin:
            coverage, shape, emboss = self._apply_mask_filter(coverage, shape, mask_filter, sigma, m9)
        region = _intersect(shape, clip.bounds)
        if region is None:
            return
        coverage = _slice(coverage, shape, region)
        if emboss is not None:
            emboss = (_slice(emboss[0], shape, region), _slice(emboss[1], shape, region), region[2] - region[0])
        source, alpha = self._source(paint, m9)
        self._surface.draw(region, source, alpha, self._filters(paint), paint.native_blend(), coverage, clip.slice(region), paint.isDither(), emboss)

    def _apply_mask_filter(self, coverage, shape, mask_filter, sigma, m9):
        width, height = shape[2] - shape[0], shape[3] - shape[1]
        if isinstance(mask_filter, EmbossMaskFilter):
            alpha, mul, add, out_width, out_height, margin = native.emboss_mask(coverage, width, width, height, sigma, mask_filter.direction,
                                                                              mask_filter.ambient, mask_filter.specular, m9)
            grown = (shape[0] - margin, shape[1] - margin, shape[0] - margin + out_width, shape[1] - margin + out_height)
            return bytearray(alpha), grown, (bytearray(mul), bytearray(add))
        data, out_width, out_height, margin = native.blur_mask(coverage, width, width, height, sigma, mask_filter.style.ordinal())
        grown = (shape[0] - margin, shape[1] - margin, shape[0] - margin + out_width, shape[1] - margin + out_height)
        return bytearray(data), grown, None

    def drawPath(self, path, paint):
        segments = list(path.iter_segments(True))
        fill_type = path.getFillType().ordinal()
        self._with_shadow(paint, lambda current, m9: self._draw_segments(segments, fill_type, current, m9))

    def drawRect(self, *arguments):
        if len(arguments) == 5:
            left, top, right, bottom, paint = arguments
            rect = (float(left), float(top), float(right), float(bottom))
        else:
            rect, paint = _rect_tuple(arguments[0]), arguments[1]
        path = Path()
        path.addRect(rect[0], rect[1], rect[2], rect[3], Path.Direction.CW)
        self.drawPath(path, paint)

    def drawRoundRect(self, *arguments):
        if len(arguments) == 7:
            left, top, right, bottom, rx, ry, paint = arguments
            rect = (float(left), float(top), float(right), float(bottom))
        else:
            rect, rx, ry, paint = _rect_tuple(arguments[0]), arguments[1], arguments[2], arguments[3]
        path = Path()
        path.addRoundRect(rect[0], rect[1], rect[2], rect[3], float(rx), float(ry), Path.Direction.CW)
        self.drawPath(path, paint)

    def drawDoubleRoundRect(self, outer, *arguments):
        if len(arguments) == 6:
            outer_rx, outer_ry, inner, inner_rx, inner_ry, paint = arguments
            outer_radii = [float(outer_rx), float(outer_ry)] * 4
            inner_radii = [float(inner_rx), float(inner_ry)] * 4
        else:
            outer_radii_array, inner, inner_radii_array, paint = arguments
            if len(outer_radii_array) != 8 or len(inner_radii_array) != 8:
                raise _exc('java.lang.IllegalArgumentException', 'outerRadii and innerRadii must each contain 8 values')
            outer_radii = [float(value) for value in outer_radii_array]
            inner_radii = [float(value) for value in inner_radii_array]
        outer_rect, inner_rect = _rect_tuple(outer), _rect_tuple(inner)
        if not (inner_rect[0] >= outer_rect[0] and inner_rect[1] >= outer_rect[1] and inner_rect[2] <= outer_rect[2] and inner_rect[3] <= outer_rect[3]):
            return
        path = Path()
        path.addRoundRect(outer_rect[0], outer_rect[1], outer_rect[2], outer_rect[3], jvm.array_type('float')(outer_radii), Path.Direction.CW)
        path.addRoundRect(inner_rect[0], inner_rect[1], inner_rect[2], inner_rect[3], jvm.array_type('float')(inner_radii), Path.Direction.CCW)
        path.setFillType(Path.FillType.EVEN_ODD)
        self.drawPath(path, paint)

    def drawOval(self, *arguments):
        if len(arguments) == 5:
            left, top, right, bottom, paint = arguments
            rect = (float(left), float(top), float(right), float(bottom))
        else:
            rect, paint = _rect_tuple(arguments[0]), arguments[1]
        path = Path()
        path.addOval(rect[0], rect[1], rect[2], rect[3], Path.Direction.CW)
        self.drawPath(path, paint)

    def drawCircle(self, cx, cy, radius, paint):
        radius = float32(radius)
        if radius < 0:
            radius = 0.0
        path = Path()
        path.addCircle(float(cx), float(cy), radius, Path.Direction.CW)
        self.drawPath(path, paint)

    def drawArc(self, *arguments):
        if len(arguments) == 8:
            left, top, right, bottom, start, sweep, use_center, paint = arguments
            rect = (float(left), float(top), float(right), float(bottom))
        else:
            rect, start, sweep, use_center, paint = _rect_tuple(arguments[0]), arguments[1], arguments[2], arguments[3], arguments[4]
        from onegram.emulation.android_graphics_rect import RectF
        oval = RectF(*rect)
        path = Path()
        sweep = float32(sweep)
        if abs(sweep) >= 360.0 and not use_center and paint.getStyle() is Style.FILL and paint.getPathEffect() is None:
            path.addOval(oval, Path.Direction.CW if sweep > 0 else Path.Direction.CCW)
        else:
            if use_center:
                path.moveTo((rect[0] + rect[2]) * 0.5, (rect[1] + rect[3]) * 0.5)
            path.arcTo(oval, float(start), sweep, not use_center)
            if use_center:
                path.close()
        self.drawPath(path, paint)

    def _stroke_paint(self, paint):
        if paint.getStyle() is Style.STROKE:
            return paint
        stroked = Paint(paint)
        stroked.setStyle(Style.STROKE)
        return stroked

    def drawLine(self, start_x, start_y, stop_x, stop_y, paint):
        path = Path()
        path.moveTo(start_x, start_y)
        path.lineTo(stop_x, stop_y)
        self.drawPath(path, self._stroke_paint(paint))

    def drawLines(self, points, *arguments):
        if len(arguments) == 1:
            offset, count, paint = 0, len(points), arguments[0]
        else:
            offset, count, paint = int(arguments[0]), int(arguments[1]), arguments[2]
        if (offset | count) < 0 or offset + count > len(points):
            raise _exc('java.lang.ArrayIndexOutOfBoundsException')
        stroked = self._stroke_paint(paint)
        count -= count % 4
        for index in range(offset, offset + count, 4):
            path = Path()
            path.moveTo(points[index], points[index + 1])
            path.lineTo(points[index + 2], points[index + 3])
            self.drawPath(path, stroked)

    def drawPoint(self, x, y, paint):
        self._draw_point(float(x), float(y), paint)

    def drawPoints(self, points, *arguments):
        if len(arguments) == 1:
            offset, count, paint = 0, len(points), arguments[0]
        else:
            offset, count, paint = int(arguments[0]), int(arguments[1]), arguments[2]
        if (offset | count) < 0 or offset + count > len(points):
            raise _exc('java.lang.ArrayIndexOutOfBoundsException')
        count -= count % 2
        for index in range(offset, offset + count, 2):
            self._draw_point(float(points[index]), float(points[index + 1]), paint)

    def _draw_point(self, x, y, paint):
        width = paint.getStrokeWidth()
        fill = Paint(paint)
        fill.setStyle(Style.FILL)
        fill.setPathEffect(None)
        path = Path()
        if width == 0:
            def render(current, m9):
                point = _map_point(m9, x, y)
                if point is None or self._surface is None or self._clip.is_empty():
                    return
                polyline = (point[0] - 0.5, point[1] - 0.5, point[0] + 0.5, point[1] - 0.5, point[0] + 0.5, point[1] + 0.5, point[0] - 0.5,
                            point[1] + 0.5, point[0] - 0.5, point[1] - 0.5)
                self._draw_polylines([polyline], 0, current, m9)
            self._with_shadow(fill, render)
            return
        radius = width * 0.5
        if paint.getStrokeCap() is Cap.ROUND:
            path.addCircle(x, y, radius, Path.Direction.CW)
        else:
            path.addRect(x - radius, y - radius, x + radius, y + radius, Path.Direction.CW)
        self.drawPath(path, fill)

    def drawPaint(self, paint):
        if self._surface is None or self._clip.is_empty():
            return
        self._with_shadow(paint, self._paint_everywhere)

    def _paint_everywhere(self, paint, m9):
        clip = self._clip
        region = clip.bounds
        source, alpha = self._source(paint, m9)
        self._surface.draw(region, source, alpha, self._filters(paint), paint.native_blend(), None, clip.slice(region), paint.isDither())

    def drawColor(self, color, mode=None):
        paint = Paint()
        paint.setColor(color)
        if mode is not None:
            paint.setBlendMode(mode if isinstance(mode, BlendMode) else _porter_duff_blend(mode))
        self.drawPaint(paint)

    def drawARGB(self, alpha, red, green, blue):
        self.drawColor(jcollections._int32((int(alpha) & 0xff) << 24 | (int(red) & 0xff) << 16 | (int(green) & 0xff) << 8 | (int(blue) & 0xff)))

    def drawRGB(self, red, green, blue):
        self.drawARGB(0xff, red, green, blue)

    def _bitmap_matrix_draw(self, bitmap, local, rect, paint):
        self._throw_if_cannot_draw(bitmap)
        size = bitmap.getByteCount()
        if size > 100 * 1024 * 1024:
            raise _exc('java.lang.RuntimeException', 'Canvas: trying to draw too large(%dbytes) bitmap.' % size)
        if self._surface is None or self._clip.is_empty():
            return
        draw_paint = Paint(paint) if paint is not None else _null_paint()
        if paint is None:
            draw_paint.setFilterBitmap(False)
        draw_paint.setStyle(Style.FILL)
        draw_paint.setPathEffect(None)
        segments = _rect_segments(*rect)

        def render(current, m9):
            device = _multiply(m9, local)
            inverse = invert(device)
            if inverse is None:
                return
            pixels, stride, width, height, pixel_format = bitmap.pipeline_source()
            shader = ('bitmap', inverse, pixels, stride, width, height, pixel_format, TileMode.CLAMP.ordinal(), TileMode.CLAMP.ordinal(),
                      1 if current.isFilterBitmap() else 0, current.getColor())
            polylines = device_polylines(segments, m9)
            self._draw_shaded(polylines, current, m9, shader)
        self._with_shadow(draw_paint, render)

    def _draw_shaded(self, polylines, paint, m9, shader):
        clip = self._clip
        box = _polyline_bounds(polylines)
        if box is None or not all(math.isfinite(value) for value in box):
            return
        mask_filter = paint.getMaskFilter()
        sigma = _mask_sigma(mask_filter, m9)
        margin = int(math.ceil(3.0 * sigma)) if sigma else 0
        expanded = (clip.bounds[0] - margin, clip.bounds[1] - margin, clip.bounds[2] + margin, clip.bounds[3] + margin)
        shape = _intersect(_round_out(box), expanded)
        if shape is None:
            return
        coverage = rasterize(polylines, 0, shape, paint.isAntiAlias())
        emboss = None
        if margin:
            coverage, shape, emboss = self._apply_mask_filter(coverage, shape, mask_filter, sigma, m9)
        region = _intersect(shape, clip.bounds)
        if region is None:
            return
        coverage = _slice(coverage, shape, region)
        if emboss is not None:
            emboss = (_slice(emboss[0], shape, region), _slice(emboss[1], shape, region), region[2] - region[0])
        self._surface.draw(region, shader, paint.getAlpha(), self._filters(paint), paint.native_blend(), coverage, clip.slice(region), False, emboss)

    def drawBitmap(self, bitmap, *arguments):
        if isinstance(bitmap, (list, tuple, jvm.JavaArray)):
            return self._draw_colors(bitmap, *arguments)
        if len(arguments) == 3 and not isinstance(arguments[0], (int, float)):
            source, destination, paint = arguments
            if destination is None:
                raise _exc('java.lang.NullPointerException')
            dst = _rect_tuple(destination)
            if source is None:
                src = (0.0, 0.0, float(bitmap.getWidth()), float(bitmap.getHeight()))
            else:
                src = _rect_tuple(source)
            if src[2] - src[0] <= 0 or src[3] - src[1] <= 0:
                return
            sx = (dst[2] - dst[0]) / (src[2] - src[0])
            sy = (dst[3] - dst[1]) / (src[3] - src[1])
            local = (sx, 0.0, dst[0] - src[0] * sx, 0.0, sy, dst[1] - src[1] * sy, 0.0, 0.0, 1.0)
            return self._bitmap_matrix_draw(bitmap, local, dst, paint)
        if len(arguments) == 2 and isinstance(arguments[0], Matrix):
            matrix, paint = arguments
            local = _values(matrix)
            return self._bitmap_matrix_draw(bitmap, local, (0.0, 0.0, float(bitmap.getWidth()), float(bitmap.getHeight())), paint)
        left, top, paint = float(arguments[0]), float(arguments[1]), arguments[2]
        width, height = float(bitmap.getWidth()), float(bitmap.getHeight())
        canvas_density, bitmap_density = self.mDensity, bitmap.getDensity()
        if canvas_density != bitmap_density and canvas_density != 0 and bitmap_density != 0:
            scale = canvas_density / float(bitmap_density)
            local = (scale, 0.0, left, 0.0, scale, top, 0.0, 0.0, 1.0)
            filtered = Paint(paint) if paint is not None else Paint()
            filtered.setFilterBitmap(True)
            return self._bitmap_matrix_draw(bitmap, local, (left, top, left + width * scale, top + height * scale), filtered)
        local = (1.0, 0.0, left, 0.0, 1.0, top, 0.0, 0.0, 1.0)
        return self._bitmap_matrix_draw(bitmap, local, (left, top, left + width, top + height), paint)

    def _draw_colors(self, colors, offset, stride, x, y, width, height, has_alpha, paint):
        offset, stride, width, height = int(offset), int(stride), int(width), int(height)
        if width < 0:
            raise _exc('java.lang.IllegalArgumentException', 'width must be >= 0')
        if height < 0:
            raise _exc('java.lang.IllegalArgumentException', 'height must be >= 0')
        if abs(stride) < width:
            raise _exc('java.lang.IllegalArgumentException', 'abs(stride) must be >= width')
        last_scanline = offset + (height - 1) * stride
        length = len(colors)
        if offset < 0 or offset + width > length or last_scanline < 0 or last_scanline + width > length:
            raise _exc('java.lang.ArrayIndexOutOfBoundsException')
        if width == 0 or height == 0:
            return
        bitmap = Bitmap.createBitmap(colors, offset, stride, width, height, Config.ARGB_8888)
        bitmap.setHasAlpha(bool(has_alpha))
        self.drawBitmap(bitmap, float(x), float(y), paint)

    def drawBitmapMesh(self, bitmap, mesh_width, mesh_height, vertices, vertex_offset, colors, color_offset, paint):
        mesh_width, mesh_height, vertex_offset, color_offset = int(mesh_width), int(mesh_height), int(vertex_offset), int(color_offset)
        if (mesh_width | mesh_height | vertex_offset | color_offset) < 0:
            raise _exc('java.lang.ArrayIndexOutOfBoundsException')
        if mesh_width == 0 or mesh_height == 0:
            return
        count = (mesh_width + 1) * (mesh_height + 1)
        if vertex_offset + count * 2 > len(vertices):
            raise _exc('java.lang.ArrayIndexOutOfBoundsException')
        if colors is not None and color_offset + count > len(colors):
            raise _exc('java.lang.ArrayIndexOutOfBoundsException')
        self._throw_if_cannot_draw(bitmap)
        width, height = float(bitmap.getWidth()), float(bitmap.getHeight())
        textures = []
        for row in range(mesh_height + 1):
            for column in range(mesh_width + 1):
                textures.append((width * column / mesh_width, height * row / mesh_height))
        points = [(float(vertices[vertex_offset + index * 2]), float(vertices[vertex_offset + index * 2 + 1])) for index in range(count)]
        triangles = []
        for row in range(mesh_height):
            for column in range(mesh_width):
                top_left = row * (mesh_width + 1) + column
                top_right = top_left + 1
                bottom_left = top_left + mesh_width + 1
                bottom_right = bottom_left + 1
                triangles.append((top_left, top_right, bottom_left))
                triangles.append((top_right, bottom_right, bottom_left))
        mesh_colors = None if colors is None else [int(colors[color_offset + index]) for index in range(count)]
        self._draw_triangles(points, textures, mesh_colors, triangles, paint, bitmap)

    def drawVertices(self, mode, vertex_count, vertices, vertex_offset, textures, texture_offset, colors, color_offset, indices, index_offset,
                     index_count, paint):
        vertex_count, vertex_offset, texture_offset, color_offset, index_offset, index_count = (
            int(value) for value in (vertex_count, vertex_offset, texture_offset, color_offset, index_offset, index_count))
        if vertex_offset < 0 or vertex_offset + vertex_count > len(vertices):
            raise _exc('java.lang.ArrayIndexOutOfBoundsException')
        if textures is not None and (texture_offset < 0 or texture_offset + vertex_count > len(textures)):
            raise _exc('java.lang.ArrayIndexOutOfBoundsException')
        if colors is not None and (color_offset < 0 or color_offset + vertex_count // 2 > len(colors)):
            raise _exc('java.lang.ArrayIndexOutOfBoundsException')
        if indices is not None and (index_offset < 0 or index_offset + index_count > len(indices)):
            raise _exc('java.lang.ArrayIndexOutOfBoundsException')
        count = vertex_count // 2
        points = [(float(vertices[vertex_offset + index * 2]), float(vertices[vertex_offset + index * 2 + 1])) for index in range(count)]
        texture_points = None if textures is None else [(float(textures[texture_offset + index * 2]), float(textures[texture_offset + index * 2 + 1]))
                                                         for index in range(count)]
        vertex_colors = None if colors is None else [int(colors[color_offset + index]) for index in range(count)]
        order = list(range(count)) if indices is None else [int(indices[index_offset + index]) for index in range(index_count)]
        triangles = []
        if mode is VertexMode.TRIANGLES:
            for index in range(0, len(order) - 2, 3):
                triangles.append((order[index], order[index + 1], order[index + 2]))
        elif mode is VertexMode.TRIANGLE_STRIP:
            for index in range(len(order) - 2):
                triangles.append((order[index], order[index + 1], order[index + 2]))
        else:
            for index in range(1, len(order) - 1):
                triangles.append((order[0], order[index], order[index + 1]))
        self._draw_triangles(points, texture_points, vertex_colors, triangles, paint, None)

    def _draw_triangles(self, points, textures, colors, triangles, paint, bitmap):
        if self._surface is None or self._clip.is_empty():
            return
        current = self._paint_for_draw(paint) if paint is not None else _null_paint()
        m9 = _values(self._matrix)
        for first, second, third in triangles:
            triangle = (points[first], points[second], points[third])
            segments = [('move',) + triangle[0], ('line',) + triangle[1], ('line',) + triangle[2], ('close',)]
            polylines = device_polylines(segments, m9)
            if colors is not None:
                shader = ('triangle', invert(m9), triangle, (colors[first], colors[second], colors[third]))
            else:
                shader = None
            texture = None
            if textures is not None and (bitmap is not None or current.getShader() is not None):
                texture = _texture_matrix((textures[first], textures[second], textures[third]), triangle)
            if texture is not None and bitmap is not None:
                device = _multiply(m9, texture)
                inverse = invert(device)
                if inverse is None:
                    continue
                pixels, stride, width, height, pixel_format = bitmap.pipeline_source()
                image = ('bitmap', inverse, pixels, stride, width, height, pixel_format, TileMode.CLAMP.ordinal(), TileMode.CLAMP.ordinal(),
                         1 if current.isFilterBitmap() else 0, current.getColor())
                shader = image if shader is None else ('compose', shader, image, BlendMode.MODULATE.ordinal())
            elif texture is not None:
                program = shader_program(current.getShader(), _multiply(m9, texture), current.isFilterBitmap(), current.getColor())
                if program is not None:
                    shader = program if shader is None else ('compose', shader, program, BlendMode.MODULATE.ordinal())
            if shader is None:
                source, _alpha = self._source(current, m9)
                shader = source
            self._draw_shaded(polylines, current, m9, shader)

    def drawPicture(self, picture, destination=None):
        picture.end_if_recording()
        if destination is None:
            picture.replay(self)
            return
        rect = _rect_tuple(destination)
        save = self.save()
        self.translate(rect[0], rect[1])
        if picture.getWidth() > 0 and picture.getHeight() > 0:
            self.scale((rect[2] - rect[0]) / picture.getWidth(), (rect[3] - rect[1]) / picture.getHeight())
        picture.replay(self)
        self.restoreToCount(save)

    def drawRenderNode(self, render_node):
        raise _exc('java.lang.IllegalArgumentException', "Software rendering doesn't support drawRenderNode")

    def drawPatch(self, patch, destination, paint):
        patch.render(self, destination, paint)

    def drawText(self, text, *arguments):
        if isinstance(text, (list, jvm.JavaArray)) and len(arguments) == 5:
            index, count, x, y, paint = int(arguments[0]), int(arguments[1]), arguments[2], arguments[3], arguments[4]
            if (index | count | (index + count) | (len(text) - index - count)) < 0:
                raise _exc('java.lang.IndexOutOfBoundsException')
            units = utf16(''.join(text))
            return self._draw_text(units, index, index + count, index, index + count, float(x), float(y), None, paint)
        if len(arguments) == 3:
            x, y, paint = arguments
            units = utf16(jcollections.jstr(text))
            return self._draw_text(units, 0, len(units), 0, len(units), float(x), float(y), None, paint)
        start, end, x, y, paint = int(arguments[0]), int(arguments[1]), arguments[2], arguments[3], arguments[4]
        units = utf16(jcollections.jstr(text))
        _check_text_range(len(units), start, end)
        return self._draw_text(units, start, end, start, end, float(x), float(y), None, paint)

    def drawTextRun(self, text, *arguments):
        if not isinstance(text, (list, jvm.JavaArray)):
            start, end, context_start, context_end, x, y, is_rtl, paint = arguments
            if text is None:
                raise _exc('java.lang.IllegalArgumentException', 'text is null')
            if paint is None:
                raise _exc('java.lang.IllegalArgumentException', 'paint is null')
            units = utf16(jcollections.jstr(text))
            start, end, context_start, context_end = int(start), int(end), int(context_start), int(context_end)
            if (start | end | context_start | context_end | (start - context_start) | (end - start) | (context_end - end)
                    | (len(units) - context_end)) < 0:
                raise _exc('java.lang.IndexOutOfBoundsException')
            return self._draw_text(units, start, end, context_start, context_end, float(x), float(y), Paint.BIDI_FORCE_RTL if is_rtl else Paint.BIDI_FORCE_LTR, paint)
        index, count, context_index, context_count, x, y, is_rtl, paint = arguments
        if text is None:
            raise _exc('java.lang.IllegalArgumentException', 'text is null')
        if paint is None:
            raise _exc('java.lang.IllegalArgumentException', 'paint is null')
        index, count, context_index, context_count = int(index), int(count), int(context_index), int(context_count)
        if (index | count | context_index | context_count | (index - context_index) | (context_count - count)
                | ((context_index + context_count) - (index + count)) | (len(text) - (context_index + context_count))) < 0:
            raise _exc('java.lang.IndexOutOfBoundsException')
        units = utf16(''.join(text))
        return self._draw_text(units, index, index + count, context_index, context_index + context_count, float(x), float(y), Paint.BIDI_FORCE_RTL if is_rtl else Paint.BIDI_FORCE_LTR, paint)

    def drawPosText(self, text, *arguments):
        if isinstance(text, (list, jvm.JavaArray)) and len(arguments) == 4:
            index, count, positions, paint = int(arguments[0]), int(arguments[1]), arguments[2], arguments[3]
            if index < 0 or index + count > len(text) or count * 2 > len(positions):
                raise _exc('java.lang.IndexOutOfBoundsException')
            units = utf16(''.join(text))
        else:
            positions, paint = arguments
            units = utf16(jcollections.jstr(text))
            index, count = 0, len(units)
            if count * 2 > len(positions):
                raise _exc('java.lang.ArrayIndexOutOfBoundsException')
        for offset in range(count):
            position = index + offset
            self._draw_text(units, position, position + 1, position, position + 1, float(positions[offset * 2]), float(positions[offset * 2 + 1]), None,
                            paint)

    def drawTextOnPath(self, text, *arguments):
        if isinstance(text, (list, jvm.JavaArray)) and len(arguments) == 6:
            index, count, path, h_offset, v_offset, paint = arguments
            index, count = int(index), int(count)
            if index < 0 or index + count > len(text):
                raise _exc('java.lang.ArrayIndexOutOfBoundsException')
            units = utf16(''.join(text))
            start, end = index, index + count
        else:
            path, h_offset, v_offset, paint = arguments
            units = utf16(jcollections.jstr(text))
            start, end = 0, len(units)
        if start == end:
            return
        from onegram.emulation import android_graphics_text
        from onegram.emulation.android_graphics_geometry import PathMeasure
        measure = PathMeasure(path, False)
        length = measure.getLength()
        rtl = paint.getBidiFlags()
        total = android_graphics_text.advances(paint, units, start, end, start, end, rtl, None, 0)
        align = paint.getTextAlign()
        origin = float(h_offset)
        if align is Align.CENTER:
            origin += (length - total) / 2.0
        elif align is Align.RIGHT:
            origin += length - total
        runs = android_graphics_text.layout_runs(paint, units, start, end, start, end, 0.0, 0.0, rtl)
        position = jvm.array_type('float')(2)
        tangent = jvm.array_type('float')(2)
        for run in runs:
            for glyph_index in range(len(run.glyphs)):
                glyph_x, glyph_y = run.positions[glyph_index]
                advance = run.advance(glyph_index)
                center = origin + glyph_x + advance / 2.0
                if center < 0 or center > length:
                    continue
                if not measure.getPosTan(center, position, tangent):
                    continue
                angle = math.degrees(math.atan2(float(tangent[1]), float(tangent[0])))
                save = self.save()
                self.translate(float(position[0]), float(position[1]))
                self.rotate(angle)
                self.translate(-advance / 2.0, float(v_offset) + glyph_y)
                outline = run.glyph_outline(glyph_index)
                glyph_path = Path()
                glyph_path.set_segments(outline, 0)
                glyph_paint = Paint(paint)
                glyph_paint.setUnderlineText(False)
                glyph_paint.setStrikeThruText(False)
                self.drawPath(glyph_path, glyph_paint)
                self.restoreToCount(save)

    def drawGlyphs(self, glyph_ids, glyph_id_offset, positions, position_offset, glyph_count, font, paint):
        if glyph_ids is None or positions is None or font is None or paint is None:
            raise _exc('java.lang.NullPointerException')
        glyph_id_offset, position_offset, glyph_count = int(glyph_id_offset), int(position_offset), int(glyph_count)
        if glyph_count < 0 or glyph_id_offset < 0 or position_offset < 0 or glyph_id_offset + glyph_count > len(glyph_ids) \
                or position_offset + glyph_count * 2 > len(positions):
            raise _exc('java.lang.ArrayIndexOutOfBoundsException')
        from onegram.emulation import android_graphics_text
        run = android_graphics_text.glyph_run(font, paint, [int(glyph_ids[glyph_id_offset + index]) for index in range(glyph_count)],
                                              [(float(positions[position_offset + index * 2]), float(positions[position_offset + index * 2 + 1]))
                                               for index in range(glyph_count)])
        self._with_shadow(paint, lambda current, m9: self._render_runs([run], current, m9))

    def _draw_text(self, units, start, end, context_start, context_end, x, y, rtl, paint):
        if paint is None:
            raise _exc('java.lang.NullPointerException')
        if start == end or self._surface is None:
            return
        from onegram.emulation import android_graphics_text
        if rtl is None:
            rtl = paint.getBidiFlags()
        advance = None
        align = paint.getTextAlign()
        if align is not Align.LEFT or paint.isUnderlineText() or paint.isStrikeThruText():
            advance = android_graphics_text.advances(paint, units, start, end, context_start, context_end, rtl, None, 0)
            if align is Align.CENTER:
                x -= advance / 2.0
            elif align is Align.RIGHT:
                x -= advance
        runs = android_graphics_text.layout_runs(paint, units, start, end, context_start, context_end, x, y, rtl)

        def render(current, m9):
            self._render_runs(runs, current, m9)
            if advance is not None and (current.isUnderlineText() or current.isStrikeThruText()):
                self._draw_decorations(current, m9, x, y, advance)
        self._with_shadow(paint, render)

    def _render_runs(self, runs, paint, m9):
        if self._surface is None or self._clip.is_empty():
            return
        simple = paint.getStyle() is Style.FILL and paint.getPathEffect() is None and _is_affine(m9)
        for run in runs:
            if not simple and not run.is_color:
                self._draw_segments(run.outline_segments(), 0, paint, m9)
                continue
            raster = run.rasterize((m9[0], m9[3], m9[1], m9[4], m9[2], m9[5]), self._clip.bounds)
            if raster is None:
                continue
            data, left, top, width, height, is_color = raster
            shape = (left, top, left + width, top + height)
            if is_color:
                shader = ('bitmap', (1.0, 0.0, -float(left), 0.0, 1.0, -float(top), 0.0, 0.0, 1.0), data, width * 4, width, height,
                          native.FORMAT_RGBA8888, TileMode.DECAL.ordinal(), TileMode.DECAL.ordinal(), 0, paint.getColor())
                region = _intersect(shape, self._clip.bounds)
                if region is None:
                    continue
                self._surface.draw(region, shader, paint.getAlpha(), self._filters(paint), paint.native_blend(), None, self._clip.slice(region), False)
                continue
            self._draw_coverage(bytearray(data), shape, paint, m9)

    def _draw_coverage(self, coverage, shape, paint, m9):
        clip = self._clip
        mask_filter = paint.getMaskFilter()
        emboss = None
        sigma = _mask_sigma(mask_filter, m9)
        if sigma:
            coverage, shape, emboss = self._apply_mask_filter(coverage, shape, mask_filter, sigma, m9)
        region = _intersect(shape, clip.bounds)
        if region is None:
            return
        coverage = _slice(coverage, shape, region)
        if emboss is not None:
            emboss = (_slice(emboss[0], shape, region), _slice(emboss[1], shape, region), region[2] - region[0])
        source, alpha = self._source(paint, m9)
        self._surface.draw(region, source, alpha, self._filters(paint), paint.native_blend(), coverage, clip.slice(region), paint.isDither(), emboss)

    def _draw_decorations(self, paint, m9, x, y, advance):
        from onegram.emulation import android_graphics_text
        underline_position, underline_thickness, strike_position, strike_thickness = android_graphics_text.decoration_metrics(paint)
        fill = Paint(paint)
        fill.setStyle(Style.FILL)
        fill.setPathEffect(None)
        lines = []
        if paint.isUnderlineText():
            lines.append((y + underline_position, underline_thickness))
        if paint.isStrikeThruText():
            lines.append((y + strike_position, strike_thickness))
        for top, thickness in lines:
            self._draw_segments(_rect_segments(x, top, x + advance, top + thickness), 0, fill, m9)


def _round_int(value):
    return int(math.floor(value + 0.5))


def _mask_sigma(mask_filter, m9):
    if not isinstance(mask_filter, (BlurMaskFilter, EmbossMaskFilter)) or not mask_filter.sigma > 0:
        return 0.0
    sigma = min(532.0, _map_radius(m9, mask_filter.sigma))
    if isinstance(mask_filter, EmbossMaskFilter) and 3.0 * sigma <= 1.0:
        return 0.0
    return sigma


def _multiply(first, second):
    from onegram.emulation.android_graphics_shader import concat
    return concat(first, second)


def _texture_matrix(textures, points):
    (u0, v0), (u1, v1), (u2, v2) = textures
    (x0, y0), (x1, y1), (x2, y2) = points
    source = (u1 - u0, u2 - u0, u0, v1 - v0, v2 - v0, v0, 0.0, 0.0, 1.0)
    destination = (x1 - x0, x2 - x0, x0, y1 - y0, y2 - y0, y0, 0.0, 0.0, 1.0)
    inverse = invert(source)
    if inverse is None:
        return None
    return _multiply(destination, inverse)


def _porter_duff_blend(mode):
    from onegram.emulation.android_graphics_color import blend_mode_from_native
    if isinstance(mode, PorterDuffMode):
        return blend_mode_from_native(native_mode(mode))
    return mode


def _null_paint():
    paint = Paint(0)
    paint.setFilterBitmap(False)
    return paint


class _BoundsSurface(object):
    __slots__ = ('region', 'drawn')

    def __init__(self, region):
        self.region = region
        self.drawn = None

    def device_bounds(self):
        return self.region

    def draw(self, region, *arguments):
        drawn = self.drawn
        self.drawn = tuple(region) if drawn is None else (min(drawn[0], region[0]), min(drawn[1], region[1]), max(drawn[2], region[2]),
                                                          max(drawn[3], region[3]))


class BoundsCanvas(Canvas):
    def __init__(self, limit):
        Canvas.__init__(self)
        limit = int(limit)
        region = (-limit, -limit, limit, limit)
        self._root = _BoundsSurface(region)
        self._attach(self._root, 0, 0)
        self._clip = _Clip(region)

    def bounds(self):
        return self._root.drawn

    def isHardwareAccelerated(self):
        return True

    def drawRenderNode(self, render_node):
        from onegram.emulation.android_graphics_rendernode import draw_render_node
        draw_render_node(self, render_node)

    def _clip_segments(self, segments, fill_type, difference):
        if difference:
            return not self._clip.is_empty()
        polylines = device_polylines(segments, _values(self._matrix))
        box = _polyline_bounds(polylines) if polylines else None
        region = _intersect(self._clip.bounds, _round_out(box)) if box is not None else None
        self._clip = _Clip(region if region is not None else (0, 0, 0, 0))
        return not self._clip.is_empty()

    def _apply_shader_clip(self, shader, difference):
        pass

    def _save_layer(self, bounds, paint, alpha, flags):
        count = self.save(flags)
        state = self._stack[-1]
        region = self._clip.bounds
        if bounds is not None and not _empty(region):
            box = _polyline_bounds(device_polylines(_rect_segments(*bounds), _values(self._matrix)))
            region = _intersect(region, _round_out(box)) if box is not None else None
        if _empty(region):
            state.layer = _Layer(None, self._surface, _copy_paint(paint), alpha, self._clip)
            self._clip = _Clip((0, 0, 0, 0))
            return count
        surface = _BoundsSurface(region)
        state.layer = _Layer(surface, self._surface, _copy_paint(paint), alpha, self._clip)
        self._surface = surface
        self._clip = _Clip(region)
        return count

    def _composite_layer(self, layer):
        surface = layer.surface
        paint = layer.paint
        drawn = surface.region if paint is not None and paint.getColorFilter() is not None else surface.drawn
        region = _intersect(drawn, layer.clip.bounds) if drawn is not None else None
        if region is not None:
            self._surface.draw(region)


class _Recorder(Canvas):
    def __init__(self, width, height):
        Canvas.__init__(self)
        self._attach(None, width, height)
        self._operations = []
        self._depth = 0

    def operations(self):
        return self._operations


def _snapshot(value):
    from onegram.emulation.android_graphics_rect import Rect, RectF
    if isinstance(value, (Rect, RectF)):
        return type(value)(value)
    if isinstance(value, Paint):
        return Paint(value)
    if isinstance(value, Path):
        return Path(value)
    if isinstance(value, Matrix):
        return Matrix(value)
    if isinstance(value, Bitmap):
        return value.copy(value.getConfig(), False) if value.isMutable() else value
    if isinstance(value, jvm.JavaArray):
        return type(value)(list(value))
    if isinstance(value, list):
        return list(value)
    return value


_RECORDED = ('save', 'saveLayer', 'saveLayerAlpha', 'restore', 'restoreToCount', 'translate', 'scale', 'rotate', 'skew', 'concat', 'setMatrix',
             'clipRect', 'clipOutRect', 'clipPath', 'clipOutPath', 'clipShader', 'clipOutShader', 'setDrawFilter', 'drawPath', 'drawRect',
             'drawRoundRect', 'drawDoubleRoundRect', 'drawOval', 'drawCircle', 'drawArc', 'drawLine', 'drawLines', 'drawPoint', 'drawPoints',
             'drawPaint', 'drawColor', 'drawARGB', 'drawRGB', 'drawBitmap', 'drawBitmapMesh', 'drawVertices', 'drawPicture', 'drawRenderNode',
             'drawPatch', 'drawText', 'drawTextRun', 'drawPosText', 'drawTextOnPath', 'drawGlyphs', 'enableZ', 'disableZ')


def _recording_method(name):
    base = getattr(Canvas, name)

    def method(self, *arguments):
        if self._depth or self._operations is None:
            return base(self, *arguments)
        if name == 'restoreToCount':
            target = int(arguments[0])
            if target < 1:
                raise _exc('java.lang.IllegalArgumentException', 'Underflow in restoreToCount - more restores than saves')
            for _index in range(max(0, len(self._stack) - target + 1)):
                self._operations.append(('restore', ()))
            return base(self, *arguments)
        if name == 'drawPicture':
            arguments[0].end_if_recording()
            self._operations.append((name, tuple(_snapshot(argument) for argument in arguments)))
            return None
        snapshot = tuple(_snapshot(argument) for argument in arguments)
        self._depth += 1
        try:
            result = base(self, *arguments)
        finally:
            self._depth -= 1
        self._operations.append((name, snapshot))
        return result
    method.__name__ = name
    return method


for _name in _RECORDED:
    setattr(_Recorder, _name, _recording_method(_name))


@java_class('android.graphics.Picture')
class Picture(JavaObject):
    def __init__(self, source=None):
        self._width = 0
        self._height = 0
        self._operations = []
        self._recorder = None
        self._requires_hardware = False
        if source is not None:
            source.end_if_recording()
            self._width = source._width
            self._height = source._height
            self._operations = list(source._operations)
            self._requires_hardware = source._requires_hardware

    def beginRecording(self, width, height):
        if self._recorder is not None:
            raise _exc('java.lang.IllegalStateException', 'Picture already recording, must call #endRecording()')
        self._width = int(width)
        self._height = int(height)
        self._recorder = _PictureCanvas(self, self._width, self._height)
        return self._recorder

    def endRecording(self):
        if self._recorder is not None:
            self._operations = list(self._recorder.operations())
            self._requires_hardware = self._recorder._uses_hardware
            self._recorder._picture = None
            self._recorder = None

    def end_if_recording(self):
        if self._recorder is not None:
            self.endRecording()

    def getWidth(self):
        return self._width

    def getHeight(self):
        return self._height

    def requiresHardwareAcceleration(self):
        return self._requires_hardware

    def draw(self, canvas):
        self.end_if_recording()
        if self._requires_hardware and not canvas.isHardwareAccelerated():
            raise _exc('java.lang.IllegalArgumentException', 'Software rendering not supported for Pictures that require hardware acceleration')
        canvas.drawPicture(self)

    def replay(self, canvas):
        save = canvas.getSaveCount()
        canvas.save()
        for name, arguments in self._operations:
            getattr(canvas, name)(*arguments)
        canvas.restoreToCount(save)

    def close(self):
        self.end_if_recording()
        self._operations = []


class _PictureCanvas(_Recorder):
    def __init__(self, picture, width, height):
        _Recorder.__init__(self, width, height)
        self._picture = picture
        self._uses_hardware = False

    def setBitmap(self, bitmap):
        raise _exc('java.lang.RuntimeException', 'Cannot call setBitmap on a picture canvas')

    def drawPicture(self, picture, destination=None):
        if self._picture is picture:
            raise _exc('java.lang.RuntimeException', 'Cannot draw a picture into its recording canvas')
        if picture.requiresHardwareAcceleration():
            self._uses_hardware = True
        _Recorder.drawPicture(self, picture, destination)

    def drawBitmap(self, bitmap, *arguments):
        if isinstance(bitmap, Bitmap) and bitmap.getConfig() is Config.HARDWARE:
            self._uses_hardware = True
        _Recorder.drawBitmap(self, bitmap, *arguments)

    def _throw_if_cannot_draw(self, bitmap):
        if bitmap.isRecycled():
            raise _exc('java.lang.RuntimeException', 'Canvas: trying to use a recycled bitmap ' + bitmap.toString())
