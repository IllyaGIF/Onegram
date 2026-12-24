import itertools
import math
import threading

import _onegram_graphics as native

from onegram import jcollections
from onegram.emulation.android_graphics_canvas import _Recorder, _Surface, _intersect, _values
from onegram.emulation.android_graphics_color import BlendMode, native_mode
from onegram.emulation.android_graphics_geometry import Matrix
from onegram.emulation.android_graphics_paint import Paint
from onegram.emulation.android_graphics_shader import TileMode, invert, shader_program
from onegram.emulation.java_lang_core import float32
from onegram.jvm import JavaObject, java_class

_ids = itertools.count(1)
_ids_lock = threading.Lock()


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _next_id():
    with _ids_lock:
        return next(_ids)


def _is_zero(value):
    return abs(value) <= 0.001


@java_class('android.graphics.RecordingCanvas')
class RecordingCanvas(_Recorder):
    def __init__(self, width, height, node=None, bitmap=None):
        _Recorder.__init__(self, width, height)
        self._node = node
        if bitmap is not None:
            self._operations = None
            pixels, stride, bitmap_width, bitmap_height, pixel_format = bitmap.pipeline_source()
            self._attach(_Surface(pixels, stride, pixel_format, bitmap_width, bitmap_height, 0, 0, bitmap), bitmap_width, bitmap_height)
            self.mBitmap = bitmap

    def isHardwareAccelerated(self):
        return True

    def setBitmap(self, bitmap):
        raise _exc('java.lang.UnsupportedOperationException')

    def isOpaque(self):
        return False

    def getMaximumBitmapWidth(self):
        return 8192

    def getMaximumBitmapHeight(self):
        return 8192

    def drawRenderNode(self, render_node):
        if render_node is None:
            raise _exc('java.lang.NullPointerException')
        if self._operations is not None and not self._depth:
            self._operations.append(('drawRenderNode', (render_node,)))
            return
        draw_render_node(self, render_node)

    def finish_recording(self):
        operations = list(self._operations)
        self._operations = []
        return operations


def immediate_canvas(bitmap):
    return RecordingCanvas(bitmap.getWidth(), bitmap.getHeight(), None, bitmap)


@java_class('android.graphics.RenderEffect')
class RenderEffect(JavaObject):
    def __init__(self, kind, *parameters):
        self._kind = kind
        self._parameters = parameters

    @staticmethod
    def createOffsetEffect(offset_x, offset_y, input_effect=None):
        return RenderEffect('offset', float32(offset_x), float32(offset_y), input_effect)

    @staticmethod
    def createBlurEffect(radius_x, radius_y, *arguments):
        if len(arguments) == 2:
            input_effect, edge = arguments
        else:
            input_effect, edge = None, arguments[0]
        if edge is None:
            raise _exc('java.lang.NullPointerException')
        return RenderEffect('blur', float32(radius_x), float32(radius_y), input_effect, edge)

    @staticmethod
    def createBitmapEffect(bitmap, source=None, destination=None):
        if bitmap is None:
            raise _exc('java.lang.NullPointerException')
        if source is None:
            source_rect = (0.0, 0.0, float(bitmap.getWidth()), float(bitmap.getHeight()))
            destination_rect = source_rect
        else:
            source_rect = (float(source.left), float(source.top), float(source.right), float(source.bottom))
            destination_rect = (float(destination.left), float(destination.top), float(destination.right), float(destination.bottom))
        return RenderEffect('bitmap', bitmap, source_rect, destination_rect)

    @staticmethod
    def createColorFilterEffect(color_filter, input_effect=None):
        if color_filter is None:
            raise _exc('java.lang.NullPointerException')
        return RenderEffect('color_filter', color_filter, input_effect)

    @staticmethod
    def createBlendModeEffect(destination, source, mode):
        if destination is None or source is None or mode is None:
            raise _exc('java.lang.NullPointerException')
        return RenderEffect('blend', destination, source, mode)

    @staticmethod
    def createChainEffect(outer, inner):
        if outer is None or inner is None:
            raise _exc('java.lang.NullPointerException')
        return RenderEffect('chain', outer, inner)

    @staticmethod
    def createShaderEffect(shader):
        if shader is None:
            raise _exc('java.lang.NullPointerException')
        return RenderEffect('shader', shader)

    @staticmethod
    def createRuntimeShaderEffect(shader, uniform_shader_name):
        if shader is None or uniform_shader_name is None:
            raise _exc('java.lang.NullPointerException')
        return RenderEffect('runtime', shader, uniform_shader_name)

    def evaluate(self, image, matrix):
        kind = self._kind
        if kind == 'offset':
            offset_x, offset_y, input_effect = self._parameters
            source = input_effect.evaluate(image, matrix) if input_effect is not None else image
            dx, dy = _map_vector(matrix, offset_x, offset_y)
            return source.shifted(int(round(dx)), int(round(dy)))
        if kind == 'blur':
            radius_x, radius_y, input_effect, edge = self._parameters
            source = input_effect.evaluate(image, matrix) if input_effect is not None else image
            sigma_x = _sigma(radius_x) * math.hypot(matrix[0], matrix[3])
            sigma_y = _sigma(radius_y) * math.hypot(matrix[1], matrix[4])
            if sigma_x <= 0 and sigma_y <= 0:
                return source
            data, width, height, offset_x, offset_y = native.blur_rgba(source.pixels, source.width * 4, source.width, source.height, sigma_x, sigma_y,
                                                                        edge.ordinal())
            return _Image(bytearray(data), width, height, source.x + offset_x, source.y + offset_y)
        if kind == 'color_filter':
            color_filter, input_effect = self._parameters
            source = input_effect.evaluate(image, matrix) if input_effect is not None else image
            result = bytearray(len(source.pixels))
            shader = source.shader()
            native.draw(result, source.width * 4, native.FORMAT_RGBA8888, 0, 0, source.width, source.height, _local(shader, source), 255,
                        color_filter.pipeline(), native.MODE_SRC, None, 0, None, 0, False, None)
            return _Image(result, source.width, source.height, source.x, source.y)
        if kind == 'blend':
            destination, source_effect, mode = self._parameters
            below = destination.evaluate(image, matrix)
            above = source_effect.evaluate(image, matrix)
            left, top = min(below.x, above.x), min(below.y, above.y)
            right = max(below.x + below.width, above.x + above.width)
            bottom = max(below.y + below.height, above.y + above.height)
            result = _Image(bytearray((right - left) * (bottom - top) * 4), right - left, bottom - top, left, top)
            result.composite(below, BlendMode.SRC.ordinal())
            result.composite(above, native_mode(mode))
            return result
        if kind == 'chain':
            outer, inner = self._parameters
            return outer.evaluate(inner.evaluate(image, matrix), matrix)
        if kind == 'bitmap':
            bitmap, source_rect, destination_rect = self._parameters
            left, top, right, bottom = _map_rect(matrix, destination_rect)
            width, height = max(0, right - left), max(0, bottom - top)
            result = _Image(bytearray(width * height * 4), width, height, left, top)
            if width and height:
                sx = (destination_rect[2] - destination_rect[0]) / max(1e-9, source_rect[2] - source_rect[0])
                sy = (destination_rect[3] - destination_rect[1]) / max(1e-9, source_rect[3] - source_rect[1])
                local = (sx, 0.0, destination_rect[0] - source_rect[0] * sx, 0.0, sy, destination_rect[1] - source_rect[1] * sy, 0.0, 0.0, 1.0)
                from onegram.emulation.android_graphics_shader import concat
                inverse = invert(concat(matrix, local))
                if inverse is not None:
                    pixels, stride, bitmap_width, bitmap_height, pixel_format = bitmap.pipeline_source()
                    shader = ('bitmap', inverse, pixels, stride, bitmap_width, bitmap_height, pixel_format, TileMode.DECAL.ordinal(),
                              TileMode.DECAL.ordinal(), 1, -16777216)
                    native.draw(result.pixels, width * 4, native.FORMAT_RGBA8888, 0, 0, width, height, _translated(shader, left, top), 255, (),
                                native.MODE_SRC, None, 0, None, 0, False, None)
            return result
        if kind == 'shader':
            shader = self._parameters[0]
            result = _Image(bytearray(len(image.pixels)), image.width, image.height, image.x, image.y)
            program = shader_program(shader, matrix)
            if program is not None:
                native.draw(result.pixels, image.width * 4, native.FORMAT_RGBA8888, 0, 0, image.width, image.height, _translated(program, image.x, image.y),
                            255, (), native.MODE_SRC, None, 0, None, 0, False, None)
            return result
        raise _exc('java.lang.UnsupportedOperationException', 'RuntimeShader effects require AGSL, which this renderer cannot execute')


def _sigma(radius):
    return float32(float32(0.57735 * radius) + 0.5) if radius > 0 else 0.0


def _map_vector(matrix, x, y):
    return matrix[0] * x + matrix[1] * y, matrix[3] * x + matrix[4] * y


def _map_rect(matrix, rect):
    xs = []
    ys = []
    for x, y in ((rect[0], rect[1]), (rect[2], rect[1]), (rect[2], rect[3]), (rect[0], rect[3])):
        xs.append(matrix[0] * x + matrix[1] * y + matrix[2])
        ys.append(matrix[3] * x + matrix[4] * y + matrix[5])
    return int(math.floor(min(xs))), int(math.floor(min(ys))), int(math.ceil(max(xs))), int(math.ceil(max(ys)))


def _translated(shader, x, y):
    from onegram.emulation.android_graphics_canvas import _retarget
    return _retarget(shader, (1.0, 0.0, float(x), 0.0, 1.0, float(y), 0.0, 0.0, 1.0))


def _local(shader, image):
    return _translated(shader, image.x, image.y)


class _Image(object):
    __slots__ = ('pixels', 'width', 'height', 'x', 'y')

    def __init__(self, pixels, width, height, x, y):
        self.pixels = pixels
        self.width = width
        self.height = height
        self.x = x
        self.y = y

    def shifted(self, dx, dy):
        return _Image(self.pixels, self.width, self.height, self.x + dx, self.y + dy)

    def shader(self):
        return ('bitmap', (1.0, 0.0, -float(self.x), 0.0, 1.0, -float(self.y), 0.0, 0.0, 1.0), self.pixels, self.width * 4, self.width, self.height,
                native.FORMAT_RGBA8888, TileMode.DECAL.ordinal(), TileMode.DECAL.ordinal(), 0, -16777216)

    def composite(self, other, mode):
        if not other.width or not other.height or not self.width or not self.height:
            return
        native.draw(self.pixels, self.width * 4, native.FORMAT_RGBA8888, 0, 0, self.width, self.height, _translated(other.shader(), self.x, self.y), 255,
                    (), mode, None, 0, None, 0, False, None)


def apply_render_effect(canvas, effect, draw_content, bounds):
    surface = canvas._surface
    clip = canvas._clip
    if surface is None or clip.is_empty():
        return
    m9 = _values(canvas._matrix)
    width = max(0, int(bounds[2] - bounds[0]))
    height = max(0, int(bounds[3] - bounds[1]))
    left, top, right, bottom = _map_rect(m9, bounds)
    content_width, content_height = right - left, bottom - top
    if content_width <= 0 or content_height <= 0 or width <= 0 or height <= 0:
        return
    from onegram.emulation.android_graphics_bitmap import Bitmap, Config
    layer = Bitmap.createBitmap(content_width, content_height, Config.ARGB_8888)
    inner = immediate_canvas(layer)
    inner.translate(-left, -top)
    inner.concat(canvas._matrix)
    draw_content(inner)
    image = _Image(layer.pixel_buffer(), content_width, content_height, left, top)
    result = effect.evaluate(image, m9)
    region = _intersect((result.x, result.y, result.x + result.width, result.y + result.height), clip.bounds)
    if region is None:
        return
    surface.draw(region, result.shader(), 255, (), BlendMode.SRC_OVER.ordinal(), None, clip.slice(region), False)


@java_class('android.graphics.RenderNode')
class RenderNode(JavaObject):
    def __init__(self, name=None):
        self._name = name
        self._id = _next_id()
        self._operations = None
        self._recording = None
        self._left = self._top = self._right = self._bottom = 0
        self._alpha = 1.0
        self._overlapping = True
        self._elevation = 0.0
        self._translation_x = self._translation_y = self._translation_z = 0.0
        self._rotation = self._rotation_x = self._rotation_y = 0.0
        self._scale_x = self._scale_y = 1.0
        self._pivot_x = self._pivot_y = 0.0
        self._pivot_explicit = False
        self._camera_distance = 8.0
        self._clip_to_bounds = True
        self._clip_rect = None
        self._clip_to_outline = False
        self._outline = None
        self._project_backwards = False
        self._projection_receiver = False
        self._force_dark = True
        self._compositing_layer = False
        self._layer_paint = None
        self._render_effect = None
        self._animation_matrix = None
        self._spot_shadow_color = -16777216
        self._ambient_shadow_color = -16777216

    def getUniqueId(self):
        return self._id

    def beginRecording(self, *size):
        if self._recording is not None:
            raise _exc('java.lang.IllegalStateException', 'Recording currently in progress - missing #endRecording() call?')
        width, height = (int(size[0]), int(size[1])) if size else (self.getWidth(), self.getHeight())
        self._recording = RecordingCanvas(width, height, self)
        return self._recording

    def endRecording(self):
        if self._recording is None:
            raise _exc('java.lang.IllegalStateException', 'No recording in progress, forgot to call #beginRecording()?')
        canvas = self._recording
        self._recording = None
        self._operations = canvas.finish_recording()

    def hasDisplayList(self):
        return self._operations is not None

    def discardDisplayList(self):
        self._operations = None

    def isRecording(self):
        return self._recording is not None

    def setPosition(self, *arguments):
        if len(arguments) == 1:
            rect = arguments[0]
            values = (int(rect.left), int(rect.top), int(rect.right), int(rect.bottom))
        else:
            values = tuple(int(value) for value in arguments)
        changed = values != (self._left, self._top, self._right, self._bottom)
        self._left, self._top, self._right, self._bottom = values
        return changed

    def offsetLeftAndRight(self, offset):
        offset = int(offset)
        if offset == 0:
            return False
        self._left += offset
        self._right += offset
        return True

    def offsetTopAndBottom(self, offset):
        offset = int(offset)
        if offset == 0:
            return False
        self._top += offset
        self._bottom += offset
        return True

    def getLeft(self):
        return self._left

    def getTop(self):
        return self._top

    def getRight(self):
        return self._right

    def getBottom(self):
        return self._bottom

    def getWidth(self):
        return self._right - self._left

    def getHeight(self):
        return self._bottom - self._top

    def _set(self, name, value):
        value = float32(value)
        if getattr(self, name) == value:
            return False
        setattr(self, name, value)
        return True

    def setAlpha(self, alpha):
        return self._set('_alpha', min(1.0, max(0.0, float32(alpha))))

    def getAlpha(self):
        return self._alpha

    def setHasOverlappingRendering(self, value):
        changed = self._overlapping != bool(value)
        self._overlapping = bool(value)
        return changed

    def hasOverlappingRendering(self):
        return self._overlapping

    def setElevation(self, value):
        return self._set('_elevation', value)

    def getElevation(self):
        return self._elevation

    def setTranslationX(self, value):
        return self._set('_translation_x', value)

    def getTranslationX(self):
        return self._translation_x

    def setTranslationY(self, value):
        return self._set('_translation_y', value)

    def getTranslationY(self):
        return self._translation_y

    def setTranslationZ(self, value):
        return self._set('_translation_z', value)

    def getTranslationZ(self):
        return self._translation_z

    def setRotationZ(self, value):
        return self._set('_rotation', value)

    def getRotationZ(self):
        return self._rotation

    def setRotationX(self, value):
        return self._set('_rotation_x', value)

    def getRotationX(self):
        return self._rotation_x

    def setRotationY(self, value):
        return self._set('_rotation_y', value)

    def getRotationY(self):
        return self._rotation_y

    def setScaleX(self, value):
        return self._set('_scale_x', value)

    def getScaleX(self):
        return self._scale_x

    def setScaleY(self, value):
        return self._set('_scale_y', value)

    def getScaleY(self):
        return self._scale_y

    def setPivotX(self, value):
        self._pivot_explicit = True
        return self._set('_pivot_x', value)

    def getPivotX(self):
        return self._pivot_x if self._pivot_explicit else float32(self.getWidth() / 2.0)

    def setPivotY(self, value):
        self._pivot_explicit = True
        return self._set('_pivot_y', value)

    def getPivotY(self):
        return self._pivot_y if self._pivot_explicit else float32(self.getHeight() / 2.0)

    def isPivotExplicitlySet(self):
        return self._pivot_explicit

    def resetPivot(self):
        changed = self._pivot_explicit
        self._pivot_explicit = False
        return changed

    def setCameraDistance(self, distance):
        distance = float32(distance)
        if not math.isfinite(distance) or distance < 0.0:
            raise _exc('java.lang.IllegalArgumentException', 'distance must be finite & positive, given=' + repr(distance))
        return self._set('_camera_distance', distance)

    def getCameraDistance(self):
        return self._camera_distance

    def setClipToBounds(self, value):
        changed = self._clip_to_bounds != bool(value)
        self._clip_to_bounds = bool(value)
        return changed

    def getClipToBounds(self):
        return self._clip_to_bounds

    def setClipRect(self, rect):
        self._clip_rect = None if rect is None else (int(rect.left), int(rect.top), int(rect.right), int(rect.bottom))
        return True

    def setClipToOutline(self, value):
        changed = self._clip_to_outline != bool(value)
        self._clip_to_outline = bool(value)
        return changed

    def getClipToOutline(self):
        return self._clip_to_outline

    def setOutline(self, outline):
        from onegram.emulation.android_graphics_rect import Outline
        if outline is None:
            self._outline = None
        else:
            copy = Outline()
            copy.set(outline)
            self._outline = copy
        return True

    def hasShadow(self):
        return self._outline is not None and not self._outline.isEmpty() and self._outline.getAlpha() > 0 and self.getElevation() + self._translation_z > 0

    def setSpotShadowColor(self, color):
        changed = self._spot_shadow_color != int(color)
        self._spot_shadow_color = int(color)
        return changed

    def getSpotShadowColor(self):
        return self._spot_shadow_color

    def setAmbientShadowColor(self, color):
        changed = self._ambient_shadow_color != int(color)
        self._ambient_shadow_color = int(color)
        return changed

    def getAmbientShadowColor(self):
        return self._ambient_shadow_color

    def setProjectBackwards(self, value):
        self._project_backwards = bool(value)
        return True

    def setProjectionReceiver(self, value):
        self._projection_receiver = bool(value)
        return True

    def setForceDarkAllowed(self, value):
        self._force_dark = bool(value)
        return True

    def isForceDarkAllowed(self):
        return self._force_dark

    def setUseCompositingLayer(self, force_to_layer, paint):
        self._compositing_layer = bool(force_to_layer)
        self._layer_paint = Paint(paint) if paint is not None else None
        return True

    def getUseCompositingLayer(self):
        return self._compositing_layer

    def setRenderEffect(self, effect):
        self._render_effect = effect
        return True

    def setAnimationMatrix(self, matrix):
        self._animation_matrix = None if matrix is None else Matrix(matrix)
        return True

    def getAnimationMatrix(self):
        return None if self._animation_matrix is None else Matrix(self._animation_matrix)

    def _transform(self):
        matrix = Matrix()
        pivot_x, pivot_y = self.getPivotX(), self.getPivotY()
        if _is_zero(self._rotation_x) and _is_zero(self._rotation_y):
            matrix.setTranslate(self._translation_x, self._translation_y)
            matrix.preRotate(self._rotation, pivot_x, pivot_y)
            matrix.preScale(self._scale_x, self._scale_y, pivot_x, pivot_y)
            return matrix
        from onegram.emulation.android_graphics_rect import Camera
        camera = Camera()
        camera.setLocation(0.0, 0.0, -self._camera_distance)
        matrix.setScale(self._scale_x, self._scale_y, pivot_x, pivot_y)
        camera.rotateX(self._rotation_x)
        camera.rotateY(self._rotation_y)
        camera.rotateZ(-self._rotation)
        transform = Matrix()
        camera.getMatrix(transform)
        transform.preTranslate(-pivot_x, -pivot_y)
        transform.postTranslate(pivot_x + self._translation_x, pivot_y + self._translation_y)
        matrix.postConcat(transform)
        return matrix

    def hasIdentityMatrix(self):
        return self._transform().isIdentity()

    def getMatrix(self, target):
        target.set(self._transform())

    def getInverseMatrix(self, target):
        self._transform().invert(target)

    def computeApproximateMemoryUsage(self):
        return 0 if self._operations is None else 64 * len(self._operations)

    def computeApproximateMemoryAllocated(self):
        return self.computeApproximateMemoryUsage()

    def toString(self):
        return 'RenderNode{name=%s, id=%d}' % (self._name, self._id)

    def replay(self, canvas):
        for name, arguments in self._operations or ():
            getattr(canvas, name)(*arguments)


def draw_render_node(canvas, node):
    if node._operations is None:
        return
    save = canvas.save()
    canvas.translate(node.getLeft(), node.getTop())
    if node._animation_matrix is not None:
        canvas.concat(node._animation_matrix)
    transform = node._transform()
    if not transform.isIdentity():
        canvas.concat(transform)
    width, height = node.getWidth(), node.getHeight()
    if node._clip_to_bounds:
        canvas.clipRect(0.0, 0.0, float(width), float(height))
    if node._clip_rect is not None:
        canvas.clipRect(*(float(value) for value in node._clip_rect))
    if node._clip_to_outline and node._outline is not None and node._outline.canClip():
        from onegram.emulation.android_graphics_geometry import Path
        outline = node._outline
        if outline.mMode == 2:
            canvas.clipPath(outline.mPath)
        elif outline.mMode == 1:
            rect = outline.mRect
            path = Path()
            path.addRoundRect(float(rect.left), float(rect.top), float(rect.right), float(rect.bottom), outline.mRadius, outline.mRadius,
                              Path.Direction.CW)
            canvas.clipPath(path)
    alpha = node._alpha
    needs_layer = node._compositing_layer or (alpha < 1.0 and node._overlapping)
    if alpha <= 0.0:
        canvas.restoreToCount(save)
        return
    if needs_layer:
        paint = Paint(node._layer_paint) if node._layer_paint is not None else Paint()
        paint.setAlpha(int(round(alpha * paint.getAlpha())))
        canvas.saveLayer(0.0, 0.0, float(width), float(height), paint)
    if node._render_effect is not None:
        apply_render_effect(canvas, node._render_effect, node.replay, (0.0, 0.0, float(width), float(height)))
    elif not needs_layer and alpha < 1.0:
        canvas.saveLayerAlpha(0.0, 0.0, float(width), float(height), int(round(alpha * 255)))
        node.replay(canvas)
    else:
        node.replay(canvas)
    canvas.restoreToCount(save)
