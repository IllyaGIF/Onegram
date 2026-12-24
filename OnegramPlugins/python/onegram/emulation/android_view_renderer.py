import math

from onegram import jvm
from onegram.emulation.android_graphics_geometry import Matrix, Path
from onegram.emulation.android_graphics_rect import Outline
from onegram.emulation.android_view_root import ThreadedRenderer

STATE_OPERATIONS = frozenset(('save', 'saveLayer', 'saveLayerAlpha', 'restore', 'restoreToCount', 'translate', 'scale', 'rotate', 'skew',
                              'concat', 'setMatrix', 'clipRect', 'clipPath', 'clipOutRect', 'clipOutPath', 'clipShader', 'clipOutShader',
                              'setDrawFilter', 'enableZ', 'disableZ'))
SAVE_OPERATIONS = frozenset(('save', 'saveLayer', 'saveLayerAlpha'))
LAYER_OPERATIONS = frozenset(('saveLayer', 'saveLayerAlpha'))
COMPLEX_CLIP_OPERATIONS = frozenset(('clipPath', 'clipOutRect', 'clipOutPath', 'clipShader', 'clipOutShader'))
IDENTITY = (1.0, 0.0, 0.0, 1.0, 0.0, 0.0)
MAXIMUM_EXTENT = 8192

_VALUE_FIELDS = ('_left', '_top', '_right', '_bottom', '_alpha', '_overlapping', '_translation_x', '_translation_y', '_rotation', '_rotation_x',
                 '_rotation_y', '_scale_x', '_scale_y', '_pivot_x', '_pivot_y', '_pivot_explicit', '_camera_distance', '_clip_to_bounds',
                 '_clip_rect', '_clip_to_outline', '_compositing_layer')
_OBJECT_FIELDS = ('_operations', '_outline', '_animation_matrix', '_layer_paint', '_render_effect')


def matrix_values(matrix):
    values = jvm.array_type('float')([0.0] * 9)
    matrix.getValues(values)
    return [float(value) for value in values]


def affine(matrix):
    values = matrix_values(matrix)
    if values[6] != 0.0 or values[7] != 0.0 or values[8] != 1.0:
        return None
    return (values[Matrix.MSCALE_X], values[Matrix.MSKEW_Y], values[Matrix.MSKEW_X], values[Matrix.MSCALE_Y], values[Matrix.MTRANS_X],
            values[Matrix.MTRANS_Y])


def affine_matrix(transform):
    a, b, c, d, tx, ty = transform
    matrix = Matrix()
    matrix.setValues(jvm.array_type('float')([a, c, tx, b, d, ty, 0.0, 0.0, 1.0]))
    return matrix


def multiply(left, right):
    a1, b1, c1, d1, x1, y1 = left
    a2, b2, c2, d2, x2, y2 = right
    return (a1 * a2 + c1 * b2, b1 * a2 + d1 * b2, a1 * c2 + c1 * d2, b1 * c2 + d1 * d2, a1 * x2 + c1 * y2 + x1, b1 * x2 + d1 * y2 + y1)


def translation(dx, dy):
    return (1.0, 0.0, 0.0, 1.0, float(dx), float(dy))


def node_matrix(node):
    matrix = Matrix()
    matrix.setTranslate(float(node.getLeft()), float(node.getTop()))
    if node._animation_matrix is not None:
        matrix.preConcat(node._animation_matrix)
    transform = node._transform()
    if not transform.isIdentity():
        matrix.preConcat(transform)
    return matrix


def _intersect(first, second):
    if first is None:
        return second
    if second is None:
        return first
    return max(first[0], second[0]), max(first[1], second[1]), min(first[2], second[2]), min(first[3], second[3])


def _empty(bounds):
    return bounds[0] >= bounds[2] or bounds[1] >= bounds[3]


def _round_out(bounds):
    return int(math.floor(bounds[0])), int(math.floor(bounds[1])), int(math.ceil(bounds[2])), int(math.ceil(bounds[3]))


def _map_rect(transform, left, top, right, bottom):
    points = ((left, top), (right, top), (left, bottom), (right, bottom))
    xs = [transform[0] * x + transform[2] * y + transform[4] for x, y in points]
    ys = [transform[1] * x + transform[3] * y + transform[5] for x, y in points]
    return min(xs), min(ys), max(xs), max(ys)


def _rect_clip(arguments):
    from onegram.emulation.android_graphics_rect import Rect, RectF
    if len(arguments) in (1, 2) and isinstance(arguments[0], (Rect, RectF)):
        operation = arguments[1] if len(arguments) == 2 else None
        rect = arguments[0]
        bounds = (float(rect.left), float(rect.top), float(rect.right), float(rect.bottom))
    elif len(arguments) in (4, 5):
        operation = arguments[4] if len(arguments) == 5 else None
        bounds = tuple(float(value) for value in arguments[:4])
    else:
        return None
    if operation is not None and operation.name() != 'INTERSECT':
        return None
    return bounds


def node_signature(node):
    return tuple(getattr(node, field) for field in _VALUE_FIELDS), tuple(getattr(node, field) for field in _OBJECT_FIELDS)


def same_signature(first, second):
    if first[0] != second[0]:
        return False
    return all(left is right for left, right in zip(first[1], second[1]))


def child_nodes(node):
    return [arguments[0] for name, arguments in node._operations or () if name == 'drawRenderNode']


def subtree_signature(node):
    result = []
    pending = [node]
    while pending:
        current = pending.pop()
        result.append((current, node_signature(current)))
        pending.extend(child_nodes(current))
    return result


def same_subtree(first, second):
    if first is None or len(first) != len(second):
        return False
    return all(left[0] is right[0] and same_signature(left[1], right[1]) for left, right in zip(first, second))


class _Frame(object):
    __slots__ = ('matrix', 'clip', 'complex', 'layer')

    def __init__(self, matrix, clip, complex_clip, layer):
        self.matrix = matrix
        self.clip = clip
        self.complex = complex_clip
        self.layer = layer

    def copy(self, layer):
        return _Frame(Matrix(self.matrix), self.clip, self.complex, self.layer or layer)


class Segmentation(object):
    def __init__(self, operations):
        self.items = []
        self.flatten = False
        self._stack = [_Frame(Matrix(), None, False, False)]
        self._run = None
        for index, (name, arguments) in enumerate(operations):
            if name == 'drawRenderNode':
                self._child(arguments[0])
            elif name in STATE_OPERATIONS:
                self._state(name, arguments)
            else:
                self._content(index)
            if self.flatten:
                self.items = []
                return

    def _content(self, index):
        if self._run is None:
            self._run = set()
            self.items.append(('content', self._run))
        self._run.add(index)

    def _child(self, node):
        frame = self._stack[-1]
        placement = affine(frame.matrix)
        if frame.layer or frame.complex or placement is None:
            self.flatten = True
            return
        self._run = None
        self.items.append(('child', node, placement, frame.clip))

    def _state(self, name, arguments):
        frame = self._stack[-1]
        if name in SAVE_OPERATIONS:
            self._stack.append(frame.copy(name in LAYER_OPERATIONS))
        elif name == 'restore':
            if len(self._stack) > 1:
                self._stack.pop()
        elif name == 'restoreToCount':
            while len(self._stack) > max(1, int(arguments[0])):
                self._stack.pop()
        elif name == 'translate':
            frame.matrix.preTranslate(float(arguments[0]), float(arguments[1]))
        elif name == 'scale':
            frame.matrix.preScale(*(float(value) for value in arguments))
        elif name == 'rotate':
            frame.matrix.preRotate(*(float(value) for value in arguments))
        elif name == 'skew':
            frame.matrix.preSkew(float(arguments[0]), float(arguments[1]))
        elif name == 'concat':
            if arguments[0] is not None:
                frame.matrix.preConcat(arguments[0])
        elif name == 'setMatrix':
            if arguments[0] is None:
                frame.matrix.reset()
            else:
                frame.matrix.set(arguments[0])
        elif name == 'clipRect':
            self._clip_rect(frame, arguments)
        elif name in COMPLEX_CLIP_OPERATIONS:
            frame.complex = True

    def _clip_rect(self, frame, arguments):
        transform = affine(frame.matrix)
        bounds = _rect_clip(arguments)
        if transform is None or bounds is None or transform[1] != 0.0 or transform[2] != 0.0:
            frame.complex = True
            return
        frame.clip = _intersect(frame.clip, _map_rect(transform, *bounds))


class _Content(object):
    __slots__ = ('handle', 'bounds')

    def __init__(self, handle, bounds):
        self.handle = handle
        self.bounds = bounds


EMPTY_CONTENT = _Content(None, None)


class _NodeLayer(object):
    __slots__ = ('node', 'handle', 'operations', 'size', 'flatten', 'items', 'contents', 'flat', 'flat_signature', 'sublayers', 'applied',
                 'projections')

    def __init__(self, node, handle):
        self.node = node
        self.handle = handle
        self.operations = None
        self.size = None
        self.flatten = False
        self.items = []
        self.contents = []
        self.flat = EMPTY_CONTENT
        self.flat_signature = None
        self.sublayers = []
        self.applied = {}
        self.projections = {}


class _Projection(object):
    __slots__ = ('node', 'content', 'signature', 'placement', 'clip')

    def __init__(self, node):
        self.node = node
        self.content = EMPTY_CONTENT
        self.signature = None
        self.placement = None
        self.clip = None


def node_properties(node, transform, clip):
    outline = None
    source = node._outline
    if node._clip_to_outline and source is not None and source.canClip():
        if source.mMode == Outline.MODE_ROUND_RECT:
            rect = source.mRect
            outline = ('round', float(rect.left), float(rect.top), float(rect.right), float(rect.bottom), float(source.mRadius))
        elif source.mMode == Outline.MODE_PATH:
            outline = ('path', source.mPath)
    clip_rect = None if node._clip_rect is None else tuple(float(value) for value in node._clip_rect)
    return {'transform': transform, 'size': (int(node.getWidth()), int(node.getHeight())), 'alpha': float(node._alpha),
            'clip_bounds': bool(node._clip_to_bounds), 'clip_rect': clip_rect, 'outline': outline, 'parent_clip': clip}


def content_properties(bounds, clip):
    return {'transform': translation(bounds[0], bounds[1]), 'size': (bounds[2] - bounds[0], bounds[3] - bounds[1]), 'alpha': 1.0,
            'clip_bounds': False, 'clip_rect': None, 'outline': None, 'parent_clip': clip}


def replay_content(canvas, operations, indexes):
    for index, (name, arguments) in enumerate(operations):
        if name == 'drawRenderNode':
            continue
        if index in indexes or name in STATE_OPERATIONS:
            getattr(canvas, name)(*arguments)


class LayerRenderer(ThreadedRenderer):
    def __init__(self, view_root, backend):
        ThreadedRenderer.__init__(self, view_root)
        self.backend = backend
        self._layers = {}
        self._root_handle = None
        self.raster_count = 0

    def setup(self, width, height):
        if int(width) != self.mWidth or int(height) != self.mHeight:
            self.mWidth = int(width)
            self.mHeight = int(height)
            self.mRootNodeNeedsUpdate = True
            self.backend.set_root_size(self.mWidth, self.mHeight)

    def note_recorded(self, node):
        pass

    def note_property_change(self, node):
        pass

    def destroy(self):
        self.mRootNode.discardDisplayList()
        for state in list(self._layers.values()):
            self._release_state(state)
        self._layers = {}
        self._root_handle = None
        self.backend.set_root(None)

    def draw(self, view, info, view_root):
        self._update_root_display_list(view)
        visited = set()
        self.backend.begin()
        try:
            handle = self._sync(self.mRootNode, IDENTITY, None, visited)
            if handle is not self._root_handle:
                self._root_handle = handle
                self.backend.set_root(handle)
            for key in [key for key in self._layers if key not in visited]:
                self._release_state(self._layers.pop(key))
        finally:
            self.backend.commit()
        view_root._present(None, (0, 0, self.mWidth, self.mHeight))

    def _release_state(self, state):
        self._release_contents(state)
        self.backend.release(state.handle)

    def _release_content(self, content):
        if content.handle is not None:
            self.backend.release(content.handle)

    def _release_contents(self, state):
        for content in state.contents:
            self._release_content(content)
        self._release_content(state.flat)
        for projection in state.projections.values():
            self._release_content(projection.content)
        state.contents = []
        state.flat = EMPTY_CONTENT
        state.flat_signature = None
        state.projections = {}

    def _state(self, node):
        key = id(node)
        state = self._layers.get(key)
        if state is None or state.node is not node:
            if state is not None:
                self._release_state(state)
            state = _NodeLayer(node, self.backend.create())
            self._layers[key] = state
        return state

    def _limit(self):
        return min(MAXIMUM_EXTENT, 4 * max(self.mWidth, self.mHeight, 1))

    def _sync(self, node, transform, clip, visited):
        state = self._state(node)
        visited.add(id(node))
        if node._operations is not state.operations or (node.getWidth(), node.getHeight()) != state.size:
            self._rebuild(state)
        self._apply(state.handle, state.applied, node_properties(node, transform, clip))
        sublayers = self._sync_flat(state) if state.flatten else self._sync_items(state, visited)
        if sublayers != state.sublayers:
            state.sublayers = sublayers
            self.backend.set_sublayers(state.handle, sublayers)
        return state.handle

    def _sync_items(self, state, visited):
        sublayers = []
        projections = {}
        contents = iter(state.contents)
        for item in state.items:
            if item[0] == 'content':
                content = next(contents)
                if content.handle is not None:
                    sublayers.append(content.handle)
                continue
            child, placement, clip = item[1], item[2], item[3]
            own = affine(node_matrix(child))
            if own is not None:
                sublayers.append(self._sync(child, multiply(placement, own), clip, visited))
                continue
            projection = state.projections.pop(id(child), None)
            if projection is None or projection.node is not child:
                if projection is not None:
                    self._release_content(projection.content)
                projection = _Projection(child)
            self._sync_projection(projection, placement, clip)
            projections[id(child)] = projection
            if projection.content.handle is not None:
                sublayers.append(projection.content.handle)
        for projection in state.projections.values():
            self._release_content(projection.content)
        state.projections = projections
        return sublayers

    def _sync_flat(self, state):
        node = state.node
        signature = subtree_signature(node)
        if not same_subtree(state.flat_signature, signature):
            self._release_content(state.flat)

            def draw(canvas):
                self._draw_flat(canvas, node)
            state.flat = self._content(self._local_bounds(node, draw), draw, None)
            state.flat_signature = signature
        return [state.flat.handle] if state.flat.handle is not None else []

    def _sync_projection(self, projection, placement, clip):
        node = projection.node
        signature = subtree_signature(node)
        if same_subtree(projection.signature, signature) and projection.placement == placement and projection.clip == clip:
            return
        self._release_content(projection.content)

        def draw(canvas):
            from onegram.emulation.android_graphics_rendernode import draw_render_node
            canvas.concat(affine_matrix(placement))
            draw_render_node(canvas, node)
        bounds = self._measure(draw)
        if clip is not None and bounds is not None:
            bounds = _intersect(bounds, _round_out(clip))
        projection.content = self._content(bounds, draw, clip)
        projection.signature = signature
        projection.placement = placement
        projection.clip = clip

    def _draw_flat(self, canvas, node):
        from onegram.emulation.android_graphics_paint import Paint
        from onegram.emulation.android_graphics_rendernode import apply_render_effect
        width, height = float(node.getWidth()), float(node.getHeight())
        layered = node._compositing_layer and node._layer_paint is not None
        if layered:
            canvas.saveLayer(0.0, 0.0, width, height, Paint(node._layer_paint))
        if node._render_effect is not None:
            apply_render_effect(canvas, node._render_effect, node.replay, (0.0, 0.0, width, height))
        else:
            node.replay(canvas)
        if layered:
            canvas.restore()

    def _apply(self, handle, applied, properties):
        changed = {key: value for key, value in properties.items() if key not in applied or applied[key] != value}
        if changed:
            applied.update(changed)
            self.backend.set_properties(handle, dict(applied), changed)

    def _rebuild(self, state):
        node = state.node
        operations = node._operations
        self._release_contents(state)
        state.operations = operations
        state.size = (node.getWidth(), node.getHeight())
        state.items = []
        state.flatten = False
        if operations is None:
            return
        if node._render_effect is not None or (node._compositing_layer and node._layer_paint is not None):
            state.flatten = True
            return
        segmentation = Segmentation(operations)
        if segmentation.flatten:
            state.flatten = True
            return
        for item in segmentation.items:
            if item[0] == 'content':
                def draw(canvas, indexes=item[1]):
                    replay_content(canvas, operations, indexes)
                state.contents.append(self._content(self._local_bounds(node, draw), draw, None))
            state.items.append(item)

    def _local_bounds(self, node, draw):
        bounds = (0, 0, node.getWidth(), node.getHeight()) if node._clip_to_bounds else self._measure(draw)
        if bounds is not None and node._clip_rect is not None:
            bounds = _intersect(bounds, node._clip_rect)
        return bounds

    def _measure(self, draw):
        from onegram.emulation.android_graphics_canvas import BoundsCanvas
        canvas = BoundsCanvas(self._limit())
        draw(canvas)
        return canvas.bounds()

    def _content(self, bounds, draw, clip):
        if bounds is None:
            return EMPTY_CONTENT
        limit = self._limit()
        bounds = (max(-limit, int(bounds[0])), max(-limit, int(bounds[1])), min(limit, int(bounds[2])), min(limit, int(bounds[3])))
        if _empty(bounds):
            return EMPTY_CONTENT
        from onegram.emulation.android_graphics_bitmap import Bitmap, Config
        from onegram.emulation.android_graphics_rendernode import immediate_canvas
        bitmap = Bitmap.createBitmap(bounds[2] - bounds[0], bounds[3] - bounds[1], Config.ARGB_8888)
        canvas = immediate_canvas(bitmap)
        canvas.translate(float(-bounds[0]), float(-bounds[1]))
        draw(canvas)
        self.raster_count += 1
        handle = self.backend.create_content(bitmap)
        properties = content_properties(bounds, clip)
        self.backend.set_properties(handle, properties, properties)
        return _Content(handle, bounds)


class SoftwareCompositor(object):
    def __init__(self):
        self.root = None
        self.size = (0, 0)
        self.commits = 0
        self.live = set()

    def begin(self):
        pass

    def commit(self):
        self.commits += 1

    def set_root_size(self, width, height):
        self.size = (int(width), int(height))

    def create(self):
        layer = SoftwareLayer(None)
        self.live.add(layer)
        return layer

    def create_content(self, bitmap):
        layer = SoftwareLayer(bitmap)
        self.live.add(layer)
        return layer

    def release(self, handle):
        self.live.discard(handle)

    def set_root(self, handle):
        self.root = handle

    def set_properties(self, handle, properties, changed):
        handle.properties = properties

    def set_sublayers(self, handle, sublayers):
        handle.sublayers = list(sublayers)

    def composite(self):
        from onegram.emulation.android_graphics_bitmap import Bitmap, Config
        from onegram.emulation.android_graphics_rendernode import immediate_canvas
        bitmap = Bitmap.createBitmap(max(1, self.size[0]), max(1, self.size[1]), Config.ARGB_8888)
        if self.root is not None:
            self.root.draw(immediate_canvas(bitmap))
        return bitmap


class SoftwareLayer(object):
    def __init__(self, bitmap):
        self.bitmap = bitmap
        self.properties = None
        self.sublayers = []

    def draw(self, canvas):
        properties = self.properties
        if properties is None or properties['alpha'] <= 0.0:
            return
        save = canvas.save()
        if properties['parent_clip'] is not None:
            canvas.clipRect(*properties['parent_clip'])
        canvas.concat(affine_matrix(properties['transform']))
        width, height = properties['size']
        if properties['clip_bounds']:
            canvas.clipRect(0.0, 0.0, float(width), float(height))
        if properties['clip_rect'] is not None:
            canvas.clipRect(*properties['clip_rect'])
        outline = properties['outline']
        if outline is not None and outline[0] == 'round':
            path = Path()
            path.addRoundRect(outline[1], outline[2], outline[3], outline[4], outline[5], outline[5], Path.Direction.CW)
            canvas.clipPath(path)
        elif outline is not None:
            canvas.clipPath(outline[1])
        if properties['alpha'] < 1.0:
            canvas.saveLayerAlpha(0.0, 0.0, float(width), float(height), int(round(properties['alpha'] * 255)))
        if self.bitmap is not None:
            canvas.drawBitmap(self.bitmap, 0.0, 0.0, None)
        for sublayer in self.sublayers:
            sublayer.draw(canvas)
        canvas.restoreToCount(save)
