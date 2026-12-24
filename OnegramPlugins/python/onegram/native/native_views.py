import contextvars
import contextlib
import threading
import time
import weakref

from onegram import lifecycle, objc

_draw_phase = contextvars.ContextVar('onegram_native_draw_phase', default=None)


def draw_phase():
    return _draw_phase.get()


_lock = threading.RLock()
_host_condition = threading.Condition(_lock)
_host_pump = threading.local()
_state = {'available': None, 'classes': None, 'keep_screen_on': 0, 'host_queue': []}
BOOL_ENCODING = 'B' if objc.encoding.POINTER_SIZE == 8 else 'c'


def available():
    value = _state['available']
    if value is None:
        value = objc.available()
        _state['available'] = value
    return value


def on_main():
    return available() and objc.is_main_thread()


def post(function, delay=0.0, *, system=False):
    from onegram import scope
    if system:
        with scope.plugin(None), scope.account(None):
            context = scope.capture()
    else:
        context = scope.capture()
    token = None if system else lifecycle.capture()

    def run():
        if lifecycle.active(token):
            return context.run(function)

    run._plugin_token = token
    record = lifecycle.owner(token)
    guard = record.thread_lock if record is not None else contextlib.nullcontext()
    with guard:
        if not lifecycle.active(token):
            return
        if available():
            objc.run_on_main(run, delay)
        else:
            run._host_due = time.monotonic() + max(0.0, float(delay))
            with _host_condition:
                _state['host_queue'].append(run)
                _host_condition.notify()


def drain():
    while True:
        with _lock:
            queue = _state['host_queue']
            if not queue:
                return
            function = queue.pop(0)
        function()


def realtime_pump_active():
    return getattr(_host_pump, 'active', False)


def pending_host_posts(due_only=False):
    with _lock:
        if due_only:
            now = time.monotonic()
            return sum(function._host_due <= now for function in _state['host_queue'])
        return len(_state['host_queue'])


def pump(seconds):
    if available():
        raise RuntimeError('Host queue pumping requires an unavailable native interface')
    deadline = time.monotonic() + max(0.0, float(seconds))
    processed = 0
    previous = realtime_pump_active()
    _host_pump.active = True
    try:
        while True:
            with _host_condition:
                now = time.monotonic()
                queue = _state['host_queue']
                if queue:
                    index = min(range(len(queue)), key=lambda item: queue[item]._host_due)
                    due = queue[index]._host_due
                    function = queue.pop(index) if due <= now else None
                else:
                    due = None
                    function = None
                if function is None:
                    remaining = deadline - now
                    if remaining <= 0:
                        break
                    wait = remaining if due is None else min(remaining, max(0.0, due - now))
                    _host_condition.wait(wait)
                    continue
            function()
            processed += 1
            if time.monotonic() >= deadline:
                break
    finally:
        _host_pump.active = previous
    return processed


def _release_plugin_posts(record):
    with _host_condition:
        _state['host_queue'] = [function for function in _state['host_queue']
                                if not lifecycle.belongs(function._plugin_token, record)]
        _host_condition.notify_all()


lifecycle.on_release(_release_plugin_posts)


def _main(function):
    if not available():
        return
    if objc.is_main_thread():
        function()
    else:
        objc.run_on_main(function)


def scale():
    from onegram.native import uikit
    return uikit.screen_scale()


def screen_size_px():
    from onegram.native import uikit
    width, height = uikit.screen_size_points()
    factor = uikit.screen_scale()
    return int(round(width * factor)), int(round(height * factor))


def _classes():
    classes = _state['classes']
    if classes is not None:
        return classes
    with _lock:
        if _state['classes'] is not None:
            return _state['classes']
        _state['classes'] = _define_classes()
        return _state['classes']


def _define_classes():
    from onegram.objc import ObjCPeer, define, method

    class _TouchForwarder(ObjCPeer):
        view_reference = None

        def android_view(self):
            reference = self.view_reference
            return reference() if reference is not None else None

        def _forward(self, touches, event, action):
            view = self.android_view()
            if view is None:
                return
            dispatch_touch(view, self.objc, touches, action)

        @method()
        def touchesBegan_withEvent_(self, touches, event):
            self._forward(touches, event, 0)

        @method()
        def touchesMoved_withEvent_(self, touches, event):
            self._forward(touches, event, 2)

        @method()
        def touchesEnded_withEvent_(self, touches, event):
            self._forward(touches, event, 1)

        @method()
        def touchesCancelled_withEvent_(self, touches, event):
            self._forward(touches, event, 3)

    @define('OGAndroidView', 'UIView')
    class AndroidNativeView(_TouchForwarder):
        @method()
        def drawRect_(self, rect):
            view = self.android_view()
            if view is not None:
                draw_view(view, 'draw')

    @define('OGAndroidOverlayView', 'UIView')
    class AndroidOverlayView(ObjCPeer):
        view_reference = None

        @method()
        def drawRect_(self, rect):
            reference = self.view_reference
            view = reference() if reference is not None else None
            if view is not None:
                draw_view(view, 'dispatch')

    @define('OGAndroidHostView', 'UIView')
    class AndroidHostView(_TouchForwarder):
        host_reference = None

        @method()
        def hitTest_withEvent_(self, point, event):
            result = self.send_super('hitTest:withEvent:', point, event)
            reference = self.host_reference
            host = reference() if reference is not None else None
            if host is None or result is None:
                return result
            return host.filter_hit(result)

        @method()
        def layoutSubviews(self):
            self.send_super('layoutSubviews')
            reference = self.host_reference
            host = reference() if reference is not None else None
            if host is not None:
                host.layout_from_native()

    @define('OGAndroidControlTarget', 'NSObject')
    class ControlTarget(ObjCPeer):
        handler = None

        @method('v@:@')
        def controlEvent_(self, sender):
            handler = self.handler
            if handler is not None:
                handler(sender)

    return {'view': AndroidNativeView, 'overlay': AndroidOverlayView, 'host': AndroidHostView, 'target': ControlTarget}


def native_class(name):
    return _classes()[name]


def create_generic_native(view):
    classes = _classes()
    native = classes['view'].create(initializer='initWithFrame:', initializer_arguments=(objc.CGRect.make(0, 0, 0, 0),))
    peer = objc.peer(native)
    peer.view_reference = weakref.ref(view)
    native.send('setOpaque:', False)
    native.send('setClipsToBounds:', False)
    return native


def control_target(handler):
    target = _classes()['target'].create()
    objc.peer(target).handler = handler
    return target


def native(view):
    return view.__dict__.get('_native')


def ensure_native(view):
    existing = view.__dict__.get('_native')
    if existing is not None:
        return existing
    if view._native_external:
        return None
    if not on_main():
        return None
    created = create_generic_native(view)
    view.__dict__['_native'] = created
    factory = getattr(view, '_create_control', None)
    if factory is not None:
        control = factory()
        view.__dict__['_control'] = control
        created.send('addSubview:', control)
    apply_properties(view)
    apply_frame(view)
    container = native_container(view)
    for child in getattr(view, '_children', ()):
        child_native = ensure_native(child)
        if child_native is not None and container is not None:
            container.send('addSubview:', child_native)
    _update_overlay(view)
    return created


def native_container(view):
    getter = getattr(view, '_native_content', None)
    if getter is not None:
        return getter()
    return view.__dict__.get('_native')


def child_added(parent, child):
    from onegram.emulation import render_cache
    render_cache.surfaces.invalidate(parent)
    def apply():
        if parent.__dict__.get('_native') is None:
            return
        child_native = ensure_native(child)
        container = native_container(parent)
        if child_native is None or container is None:
            return
        index = parent._children.index(child) if child in parent._children else len(parent._children) - 1
        container.send('insertSubview:atIndex:', child_native, index)
        overlay = parent.__dict__.get('_overlay')
        if overlay is not None:
            container.send('bringSubviewToFront:', overlay)
            overlay.send('setNeedsDisplay')
    _main(apply)


def child_removed(parent, child):
    from onegram.emulation import render_cache
    render_cache.surfaces.invalidate(parent)
    def apply():
        child_native = child.__dict__.get('_native')
        if child_native is not None:
            child_native.send('removeFromSuperview')
        overlay = parent.__dict__.get('_overlay')
        if overlay is not None:
            overlay.send('setNeedsDisplay')
    _main(apply)


def reorder(parent):
    from onegram.emulation import render_cache
    render_cache.surfaces.invalidate(parent)
    def apply():
        container = native_container(parent)
        if container is None:
            return
        for child in parent._children:
            child_native = child.__dict__.get('_native')
            if child_native is not None:
                container.send('bringSubviewToFront:', child_native)
        overlay = parent.__dict__.get('_overlay')
        if overlay is not None:
            container.send('bringSubviewToFront:', overlay)
            overlay.send('setNeedsDisplay')
    _main(apply)


def frame_changed(view):
    from onegram.emulation import render_cache
    render_cache.surfaces.invalidate(view)
    if view.__dict__.get('_native') is not None:
        _main(lambda: apply_frame(view))


def transform_changed(view):
    from onegram.emulation import render_cache
    render_cache.surfaces.invalidate(view)
    if view.__dict__.get('_native') is not None:
        _main(lambda: apply_frame(view))


def properties_changed(view):
    from onegram.emulation import render_cache
    render_cache.surfaces.invalidate(view)
    if view.__dict__.get('_native') is not None:
        _main(lambda: apply_properties(view))


def scroll_changed(view):
    from onegram.emulation import render_cache
    render_cache.surfaces.invalidate(view)
    if view.__dict__.get('_native') is not None:
        _main(lambda: apply_scroll(view))


def invalidate(view):
    from onegram.emulation import render_cache
    render_cache.surfaces.invalidate(view)
    native_view = view.__dict__.get('_native')
    if native_view is None and getattr(view, 'mParent', None) is None:
        return

    def apply():
        if native_view is not None and needs_custom_draw(view):
            native_view.send('setNeedsDisplay')
        overlay = view.__dict__.get('_overlay')
        if overlay is not None:
            overlay.send('setNeedsDisplay')
        current = getattr(view, 'mParent', None)
        seen = set()
        while current is not None and id(current) not in seen:
            seen.add(id(current))
            overlay = current.__dict__.get('_overlay')
            if overlay is not None:
                overlay.send('setNeedsDisplay')
            current = getattr(current, 'mParent', None)
        if native_view is not None:
            refresher = getattr(view, '_native_invalidate', None)
            if refresher is not None:
                refresher()
    _main(apply)


def apply_frame(view):
    native_view = view.__dict__.get('_native')
    if native_view is None:
        return
    factor = scale()
    width = (view.mRight - view.mLeft) / factor
    height = (view.mBottom - view.mTop) / factor
    parent = view.mParent
    origin_x = view.mLeft / factor
    origin_y = view.mTop / factor
    identity = objc.CGAffineTransform(1.0, 0.0, 0.0, 1.0, 0.0, 0.0)
    native_view.send('setTransform:', identity)
    native_view.send('setFrame:', objc.CGRect.make(origin_x, origin_y, width, height))
    if view._rotation_3d[0] or view._rotation_3d[1]:
        native_view.send('layer').send('setTransform:', _transform_3d(view, factor))
    else:
        transform = _transform(view, factor)
        if transform is not None:
            native_view.send('setTransform:', transform)
    _apply_shadow(view, native_view)
    if parent is not None and parent.__dict__.get('_native') is not None:
        relayout = getattr(parent, '_native_child_frame_changed', None)
        if relayout is not None:
            relayout(view)
    adjust = getattr(view, '_native_frame_changed', None)
    if adjust is not None:
        adjust()
    overlay = view.__dict__.get('_overlay')
    if overlay is not None:
        overlay.send('setFrame:', objc.CGRect.make(0, 0, width, height))
    apply_scroll(view)


def _transform(view, factor):
    tx, ty = view._translation
    sx, sy = view._scale
    rotation = view._rotation
    if not tx and not ty and sx == 1.0 and sy == 1.0 and not rotation and view._pivot is None:
        return None
    import math
    width = view.mRight - view.mLeft
    height = view.mBottom - view.mTop
    pivot_x, pivot_y = view._pivot if view._pivot is not None else (width / 2.0, height / 2.0)
    offset_x = (pivot_x - width / 2.0) / factor
    offset_y = (pivot_y - height / 2.0) / factor
    angle = math.radians(rotation)
    cosine, sine = math.cos(angle), math.sin(angle)
    a, b, c, d = cosine * sx, sine * sx, -sine * sy, cosine * sy
    translate_x = tx / factor + offset_x - (a * offset_x + c * offset_y)
    translate_y = ty / factor + offset_y - (b * offset_x + d * offset_y)
    return objc.CGAffineTransform(a, b, c, d, translate_x, translate_y)


def _matrix_multiply(left, right):
    return [[sum(left[row][k] * right[k][column] for k in range(4)) for column in range(4)] for row in range(4)]


def _matrix_translate(x, y, z=0.0):
    return [[1.0, 0.0, 0.0, 0.0], [0.0, 1.0, 0.0, 0.0], [0.0, 0.0, 1.0, 0.0], [x, y, z, 1.0]]


def _transform_3d(view, factor):
    import math
    width = view.mRight - view.mLeft
    height = view.mBottom - view.mTop
    pivot_x, pivot_y = view._pivot if view._pivot is not None else (width / 2.0, height / 2.0)
    offset_x = (pivot_x - width / 2.0) / factor
    offset_y = (pivot_y - height / 2.0) / factor
    sx, sy = view._scale
    tx, ty = view._translation
    scale_matrix = [[sx, 0.0, 0.0, 0.0], [0.0, sy, 0.0, 0.0], [0.0, 0.0, 1.0, 0.0], [0.0, 0.0, 0.0, 1.0]]
    angle = math.radians(view._rotation)
    rotate_z = [[math.cos(angle), math.sin(angle), 0.0, 0.0], [-math.sin(angle), math.cos(angle), 0.0, 0.0], [0.0, 0.0, 1.0, 0.0], [0.0, 0.0, 0.0, 1.0]]
    angle = math.radians(view._rotation_3d[0])
    rotate_x = [[1.0, 0.0, 0.0, 0.0], [0.0, math.cos(angle), math.sin(angle), 0.0], [0.0, -math.sin(angle), math.cos(angle), 0.0], [0.0, 0.0, 0.0, 1.0]]
    angle = math.radians(-view._rotation_3d[1])
    rotate_y = [[math.cos(angle), 0.0, -math.sin(angle), 0.0], [0.0, 1.0, 0.0, 0.0], [math.sin(angle), 0.0, math.cos(angle), 0.0], [0.0, 0.0, 0.0, 1.0]]
    distance = view.getCameraDistance() / factor
    perspective = [[1.0, 0.0, 0.0, 0.0], [0.0, 1.0, 0.0, 0.0], [0.0, 0.0, 1.0, -1.0 / distance if distance else 0.0], [0.0, 0.0, 0.0, 1.0]]
    matrix = _matrix_translate(-offset_x, -offset_y)
    for step in (scale_matrix, rotate_z, rotate_x, rotate_y, perspective, _matrix_translate(offset_x, offset_y), _matrix_translate(tx / factor, ty / factor)):
        matrix = _matrix_multiply(matrix, step)
    values = {}
    for row in range(4):
        for column in range(4):
            values['m%d%d' % (row + 1, column + 1)] = matrix[row][column]
    return objc.CATransform3D(**values)


def _apply_shadow(view, native_view):
    layer = native_view.send('layer')
    depth = (view._elevation + view._translation_z) / scale()
    outlined = view._background is not None or view._outline_provider is not None
    if depth <= 0.0 or not outlined or view._clip_to_outline:
        if view.__dict__.pop('_shadowed', False):
            layer.send('setShadowOpacity:', 0.0)
            layer.send('setShadowPath:', None)
        return
    view.__dict__['_shadowed'] = True
    bounds = native_view.send('bounds')
    radius = float(layer.send('cornerRadius'))
    path = objc.ObjCClass('UIBezierPath').send('bezierPathWithRoundedRect:cornerRadius:', bounds, radius)
    layer.send('setShadowColor:', objc.ObjCClass('UIColor').send('blackColor').send('CGColor'))
    layer.send('setShadowOpacity:', 0.24)
    layer.send('setShadowRadius:', depth * 0.75)
    layer.send('setShadowOffset:', objc.CGSize(0.0, depth * 0.5))
    layer.send('setShadowPath:', path.send('CGPath'))


def apply_scroll(view):
    native_view = view.__dict__.get('_native')
    if native_view is None or getattr(view, '_native_content', None) is not None:
        return
    if view.mScrollX or view.mScrollY or getattr(view, '_scrolled_native', False):
        factor = scale()
        bounds = native_view.send('bounds')
        native_view.send('setBounds:', objc.CGRect.make(view.mScrollX / factor, view.mScrollY / factor, bounds.size.width, bounds.size.height))
        view.__dict__['_scrolled_native'] = bool(view.mScrollX or view.mScrollY)


def background_is_native(view):
    background = view._background
    if background is None:
        return True
    from onegram.emulation.uikit_graphics import background_description
    return background_description(background) is not None


def _overrides(view, name, bases):
    for klass in type(view).__mro__:
        if name in klass.__dict__:
            return klass not in bases
    return False


def _base_classes():
    from onegram.emulation.android_view import View, ViewGroup
    return View, ViewGroup


def needs_custom_draw(view):
    if not background_is_native(view) or view._foreground is not None:
        return True
    bases = _base_classes()
    if _overrides(view, 'onDraw', bases) or _overrides(view, 'draw', bases):
        return True
    return False


def needs_overlay(view):
    return _overrides(view, 'dispatchDraw', _base_classes())


def _update_overlay(view):
    native_view = view.__dict__.get('_native')
    if native_view is None:
        return
    overlay = view.__dict__.get('_overlay')
    if needs_overlay(view):
        if overlay is None:
            overlay = _classes()['overlay'].create(initializer='initWithFrame:', initializer_arguments=(objc.CGRect.make(0, 0, 0, 0),))
            objc.peer(overlay).view_reference = weakref.ref(view)
            overlay.send('setOpaque:', False)
            overlay.send('setUserInteractionEnabled:', False)
            overlay.send('setBackgroundColor:', objc.ObjCClass('UIColor').send('clearColor'))
            overlay.send('setContentMode:', 3)
            native_container(view).send('addSubview:', overlay)
            view.__dict__['_overlay'] = overlay
    elif overlay is not None:
        overlay.send('removeFromSuperview')
        view.__dict__['_overlay'] = None


def apply_properties(view):
    native_view = view.__dict__.get('_native')
    if native_view is None:
        return
    from onegram.native import uikit
    native_view.send('setAlpha:', view._alpha)
    native_view.send('setHidden:', view._visibility != 0)
    layer = native_view.send('layer')
    background = view._background
    from onegram.emulation.uikit_graphics import background_description
    description = background_description(background) if background is not None else None
    custom = needs_custom_draw(view)
    if description is not None:
        native_view.send('setBackgroundColor:', uikit.color(description.get('color', 0)))
        radius = description.get('radius', 0.0)
        if description.get('oval'):
            radius = min(view.getWidth(), view.getHeight()) / 2.0
        layer.send('setCornerRadius:', radius / scale())
        stroke = description.get('stroke_width', 0)
        layer.send('setBorderWidth:', stroke / scale())
        if stroke:
            layer.send('setBorderColor:', uikit.color(description.get('stroke_color', 0)).send('CGColor'))
    else:
        native_view.send('setBackgroundColor:', uikit.clear_color())
        layer.send('setCornerRadius:', 0.0)
        layer.send('setBorderWidth:', 0.0)
    if custom:
        native_view.send('setContentMode:', 3)
        native_view.send('setNeedsDisplay')
    clip = bool(view._clip_to_outline) or (hasattr(view, '_children') and getattr(view, '_clip_children_native', False))
    native_view.send('setClipsToBounds:', clip)
    if view._clip_to_outline and view._outline_provider is not None:
        from onegram.emulation.android_graphics_rect import Outline
        outline = Outline()
        view._outline_provider.getOutline(view, outline)
        if outline.mMode == Outline.MODE_ROUND_RECT and outline.getRadius() > 0:
            layer.send('setCornerRadius:', outline.getRadius() / scale())
    _apply_shadow(view, native_view)
    if view._content_description:
        native_view.send('setAccessibilityLabel:', objc.ns_string(view._content_description))
    applier = getattr(view, '_apply_native', None)
    if applier is not None:
        applier(native_view)
    _update_overlay(view)


def draw_view(view, mode):
    context = None
    if available():
        from onegram.native import uikit
        context = uikit.current_context()
    if not context and available():
        return
    started = time.monotonic()
    token = _draw_phase.set(mode)
    try:
        if context:
            from onegram.emulation import uikit_graphics
            uikit_graphics.draw_view(view, mode, context, scale())
        else:
            from onegram.emulation.android_graphics_bitmap import Bitmap, Config
            from onegram.emulation.android_graphics_canvas import Canvas
            width, height = view.getWidth(), view.getHeight()
            if width > 0 and height > 0:
                bitmap = Bitmap.createBitmap(width, height, Config.ARGB_8888)
                try:
                    canvas = Canvas(bitmap)
                    if mode == 'draw':
                        view.draw(canvas)
                    else:
                        view.dispatchDraw(canvas)
                finally:
                    bitmap.recycle()
    except Exception:
        from onegram import sink
        sink.report_exception('%s.%s' % (type(view).__name__, 'draw' if mode == 'draw' else 'dispatchDraw'))
    finally:
        _draw_phase.reset(token)
        finished = time.monotonic()
        elapsed_ms = round((finished - started) * 1000)
        if elapsed_ms >= 250 and finished - _state.get('last_draw_report', 0) >= 5.0:
            _state['last_draw_report'] = finished
            try:
                from onegram import sink
                sink.write(4, 'pysdk', 'SLOWDRAW view=%s mode=%s elapsed_ms=%d epoch=%d' % (
                    type(view).__name__, mode, elapsed_ms, view.__dict__.get('_onegram_render_epoch', 0)))
            except Exception:
                pass


_touch_lock = threading.Lock()
_active_touches = {}


def _android_root(view):
    root = view
    while root.mParent is not None and hasattr(root.mParent, 'dispatchTouchEvent'):
        root = root.mParent
    return root


def dispatch_touch(view, receiver, touches, action):
    from onegram.emulation.android_view import MotionEvent
    root = _android_root(view)
    host = root.__dict__.get('_host')
    root_native = host.native if host is not None else root.__dict__.get('_native')
    if root_native is None:
        return
    touch = touches.send('anyObject')
    if touch is None:
        return
    key = id(root)
    with _touch_lock:
        active = _active_touches.get(key)
        if action == 0:
            if active is not None:
                return
            _active_touches[key] = (touch.pointer, MotionEvent(0, 0, 0).getDownTime())
            down_time = _active_touches[key][1]
        else:
            if active is None or active[0] != touch.pointer:
                return
            down_time = active[1]
            if action in (1, 3):
                del _active_touches[key]
    location = touch.send('locationInView:', root_native)
    window_location = touch.send('locationInView:', None)
    factor = scale()
    x = location.x * factor
    y = location.y * factor
    if host is not None:
        x -= root.mLeft
        y -= root.mTop
    event = MotionEvent(action, x, y, down_time)
    event._raw_x = window_location.x * factor
    event._raw_y = window_location.y * factor
    try:
        root.dispatchTouchEvent(event)
    except Exception:
        from onegram import sink
        sink.report_exception('touch dispatch')


def location_on_screen(view):
    native_view = view.__dict__.get('_native')
    if native_view is None or not on_main():
        x, y = view.mLeft, view.mTop
        parent = view.mParent
        while parent is not None and hasattr(parent, 'mLeft'):
            x += parent.mLeft - parent.mScrollX
            y += parent.mTop - parent.mScrollY
            parent = parent.mParent
        return int(x), int(y)
    point = native_view.send('convertPoint:toView:', objc.CGPoint(0.0, 0.0), None)
    factor = scale()
    return int(round(point.x * factor)), int(round(point.y * factor))


def haptic(constant):
    if not on_main():
        return False
    try:
        generator_class = objc.ObjCClass('UIImpactFeedbackGenerator')
    except objc.ObjCError:
        return False
    generator = generator_class.send('alloc').send('initWithStyle:', 1 if constant in (0, 16) else 0)
    generator.send('impactOccurred')
    return True


def has_haptics():
    if not available():
        return False
    try:
        objc.ObjCClass('UIImpactFeedbackGenerator')
    except objc.ObjCError:
        return False
    return True


def has_vibrator():
    if not available():
        return False
    model = objc.to_python(objc.ObjCClass('UIDevice').send('currentDevice').send('model')) or ''
    return model.startswith('iPhone')


def vibrate(duration_ms, amplitude):
    if not available():
        return False
    if duration_ms < 200 and has_haptics():
        strength = 255 if amplitude == -1 else int(amplitude)
        style = 0 if strength < 96 else (1 if strength < 192 else 2)
        generator = objc.ObjCClass('UIImpactFeedbackGenerator').send('alloc').send('initWithStyle:', style)
        generator.send('impactOccurred')
        return True
    _audio_toolbox().AudioServicesPlaySystemSound(4095)
    return True


def _audio_toolbox():
    import ctypes
    library = _state.get('audio_toolbox')
    if library is None:
        library = ctypes.CDLL('/System/Library/Frameworks/AudioToolbox.framework/AudioToolbox')
        library.AudioServicesPlaySystemSound.argtypes = [ctypes.c_uint32]
        library.AudioServicesPlaySystemSound.restype = None
        _state['audio_toolbox'] = library
    return library


_SOUND_EFFECTS = {0: 1104, 1: 1105, 2: 1105, 3: 1105, 4: 1105}


def play_sound_effect(effect):
    if not available():
        return False
    sound = _SOUND_EFFECTS.get(int(effect))
    if sound is None:
        return False
    _audio_toolbox().AudioServicesPlaySystemSound(sound)
    return True


def keep_screen_on(value):
    with _lock:
        _state['keep_screen_on'] += 1 if value else -1
        count = max(0, _state['keep_screen_on'])
        _state['keep_screen_on'] = count

    def apply():
        objc.ObjCClass('UIApplication').sharedApplication().send('setIdleTimerDisabled:', count > 0)
    _main(apply)


_animation_options = {
    'AccelerateDecelerateInterpolator': 0 << 16,
    'AccelerateInterpolator': 1 << 16,
    'DecelerateInterpolator': 2 << 16,
    'LinearInterpolator': 3 << 16,
}


def _curve(interpolator):
    if interpolator is None:
        return 0 << 16
    name = type(interpolator).__name__
    if name in _animation_options:
        return _animation_options[name]
    curve = getattr(interpolator, 'ios_curve', None)
    if curve is not None:
        return curve() << 16
    return 0 << 16


def schedule_animation(animator):
    if not animator._started:
        animator._started = True
        post(lambda: run_animation(animator), 0.0)


def run_animation(animator):
    animator._started = False
    targets = animator._targets
    animator._targets = {}
    view = animator._view()
    if view is None or not targets:
        return
    start_actions = list(animator._start_actions)
    end_actions = list(animator._end_actions)
    animator._start_actions = []
    animator._end_actions = []
    listener = animator._listener
    from onegram.emulation.android_view import _call_listener

    def assign(values):
        for name, value in values.items():
            if name == 'alpha':
                view._alpha = max(0.0, min(1.0, value))
            elif name == 'translationX':
                view._translation[0] = value
            elif name == 'translationY':
                view._translation[1] = value
            elif name == 'translationZ':
                view._translation_z = value
            elif name == 'scaleX':
                view._scale[0] = value
            elif name == 'scaleY':
                view._scale[1] = value
            elif name == 'rotation':
                view._rotation = value
            elif name == 'rotationX':
                view._rotation_3d[0] = value
            elif name == 'rotationY':
                view._rotation_3d[1] = value
        native_view = view.__dict__.get('_native')
        if native_view is not None:
            native_view.send('setAlpha:', view._alpha)
            if view._rotation_3d[0] or view._rotation_3d[1]:
                native_view.send('layer').send('setTransform:', _transform_3d(view, scale()))
            else:
                transform = _transform(view, scale())
                native_view.send('setTransform:', transform if transform is not None else objc.CGAffineTransform(1.0, 0.0, 0.0, 1.0, 0.0, 0.0))
            if 'translationZ' in values:
                _apply_shadow(view, native_view)

    def commit():
        assign(targets)

    def finish(finished=True):
        if listener is not None:
            _call_listener(listener, 'onAnimationEnd', animator)
        for action in end_actions:
            _call_listener(action, 'run')

    for action in start_actions:
        _call_listener(action, 'run')
    if listener is not None:
        _call_listener(listener, 'onAnimationStart', animator)
    if animator._update_listener is not None:
        _run_driven_animation(animator, view, targets, assign, finish)
        return
    if view.__dict__.get('_native') is None or not on_main():
        commit()
        finish()
        return
    animations = objc.Block(commit, 'v')
    completion = objc.Block(lambda finished: finish(bool(finished)), 'v' + BOOL_ENCODING)
    options = _curve(animator._interpolator) | (1 << 2) | (1 << 1)
    objc.ObjCClass('UIView').send('animateWithDuration:delay:options:animations:completion:', animator._duration / 1000.0,
                                  animator._delay / 1000.0, options, animations, completion)


def _run_driven_animation(animator, view, targets, assign, finish):
    from onegram.emulation.android_animation import AnimatorListenerAdapter, ValueAnimator
    from onegram.emulation.android_view import _call_listener
    starts = {name: animator._current_value(view, name) for name in targets}
    driver = ValueAnimator.ofFloat(0.0, 1.0)
    driver.setDuration(animator._duration)
    driver.setStartDelay(animator._delay)
    if animator._interpolator is not None:
        driver.setInterpolator(animator._interpolator)
    update = animator._update_listener

    def step(animation):
        fraction = animation.getAnimatedValue()
        assign({name: starts[name] + (value - starts[name]) * fraction for name, value in targets.items()})
        _call_listener(update, 'onAnimationUpdate', animation)

    class _Done(AnimatorListenerAdapter):
        def onAnimationEnd(self, animation, *arguments):
            finish()
    driver.addUpdateListener(step)
    driver.addListener(_Done())
    animator._driver = driver
    driver.start()


def cancel_animations(view):
    native_view = view.__dict__.get('_native')
    if native_view is not None:
        _main(lambda: native_view.send('layer').send('removeAllAnimations'))


def root_layout_requested(root):
    host = root.__dict__.get('_host')
    if host is not None:
        host.request_layout()


class AndroidHost(object):
    WRAP = 'wrap'
    EXACT = 'exact'
    TOUCH_ALL = 'all'
    TOUCH_CONTENT = 'content'
    TOUCH_NONE = 'none'

    def __init__(self, root, height_mode=WRAP, on_height_changed=None):
        if not on_main():
            raise RuntimeError('Android views can only be hosted on the main thread')
        self.root = root
        self.height_mode = height_mode
        self.on_height_changed = on_height_changed
        self.measured_height = 0
        self.touch_mode = AndroidHost.TOUCH_ALL
        self._laying_out = False
        self.native = _classes()['host'].create(initializer='initWithFrame:', initializer_arguments=(objc.CGRect.make(0, 0, 0, 0),))
        peer = objc.peer(self.native)
        peer.host_reference = weakref.ref(self)
        peer.view_reference = weakref.ref(root)
        self.native.send('setOpaque:', False)
        self.native.send('setBackgroundColor:', objc.ObjCClass('UIColor').send('clearColor'))
        root.__dict__['_host'] = self
        root_native = ensure_native(root)
        if root_native is not None:
            self.native.send('addSubview:', root_native)
        from onegram.emulation.android_view import attach_tree
        attach_tree(root)

    def measure(self, width_px, height_px=None):
        from onegram.emulation.android_view import MeasureSpec
        width_spec = MeasureSpec.makeMeasureSpec(max(0, int(width_px)), MeasureSpec.EXACTLY)
        if height_px is None or self.height_mode == AndroidHost.WRAP:
            height_spec = MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED)
        else:
            height_spec = MeasureSpec.makeMeasureSpec(max(0, int(height_px)), MeasureSpec.EXACTLY)
        params = self.root.getLayoutParams()
        if params is not None and params.height >= 0 and self.height_mode == AndroidHost.WRAP:
            height_spec = MeasureSpec.makeMeasureSpec(params.height, MeasureSpec.EXACTLY)
        self.root.measure(width_spec, height_spec)
        self.measured_height = self.root.getMeasuredHeight()
        return self.root.getMeasuredWidth(), self.measured_height

    def layout_from_native(self):
        if self._laying_out:
            return
        self._laying_out = True
        try:
            bounds = self.native.send('bounds')
            factor = scale()
            width = int(round(bounds.size.width * factor))
            height = int(round(bounds.size.height * factor))
            previous = self.measured_height
            _, measured = self.measure(width, height)
            final_height = measured if self.height_mode == AndroidHost.WRAP else height
            self.root.layout(0, 0, width, final_height)
            observer = self.root._view_tree_observer
            if observer is not None:
                observer.dispatchOnGlobalLayout()
                observer.dispatchOnPreDraw()
            if self.height_mode == AndroidHost.WRAP and measured != previous and self.on_height_changed is not None:
                self.on_height_changed(measured)
        except Exception:
            from onegram import sink
            sink.report_exception('Android layout')
        finally:
            self._laying_out = False

    def request_layout(self):
        _main(lambda: self.native.send('setNeedsLayout'))

    def filter_hit(self, hit):
        if self.touch_mode == AndroidHost.TOUCH_NONE:
            return None
        if self.touch_mode == AndroidHost.TOUCH_CONTENT:
            root_native = self.root.__dict__.get('_native')
            if hit.pointer == self.native.pointer or (root_native is not None and hit.pointer == root_native.pointer):
                return None
        return hit

    def height_points(self, width_points):
        factor = scale()
        _, height = self.measure(int(round(width_points * factor)))
        return height / factor

    def detach(self):
        from onegram.emulation.android_view import detach_tree
        detach_tree(self.root)
        root_native = self.root.__dict__.get('_native')
        if root_native is not None:
            root_native.send('removeFromSuperview')
        self.root.__dict__.pop('_host', None)
        self.native.send('removeFromSuperview')


_keyboard = {'height': 0.0, 'observers': [], 'installed': False, 'focused': None}


def _keyboard_frame(notification):
    info = notification.send('userInfo')
    if info is None:
        return 0.0
    value = info.send('objectForKey:', objc.ns_string('UIKeyboardFrameEndUserInfoKey'))
    if value is None:
        return 0.0
    rect = value.send('CGRectValue')
    from onegram.native import uikit
    window = uikit.key_window()
    if window is not None:
        rect = window.send('convertRect:fromView:', rect, None)
        bounds = window.send('bounds')
        return max(0.0, bounds.size.height - rect.origin.y)
    return float(rect.size.height)


def _install_keyboard_observer():
    if _keyboard['installed'] or not available():
        return
    _keyboard['installed'] = True
    from onegram.objc import ObjCPeer, define, method

    @define('OGAndroidKeyboardObserver', 'NSObject')
    class KeyboardObserver(ObjCPeer):
        @method('v@:@')
        def keyboardWillShow_(self, notification):
            _keyboard['height'] = _keyboard_frame(notification)
            _notify_keyboard()

        @method('v@:@')
        def keyboardWillHide_(self, notification):
            _keyboard['height'] = 0.0
            _notify_keyboard()

    observer = KeyboardObserver.create()
    _keyboard['observer'] = observer
    center = objc.ObjCClass('NSNotificationCenter').send('defaultCenter')
    center.send('addObserver:selector:name:object:', observer, objc.selector('keyboardWillShow:'), objc.ns_string('UIKeyboardWillShowNotification'), None)
    center.send('addObserver:selector:name:object:', observer, objc.selector('keyboardWillHide:'), objc.ns_string('UIKeyboardWillHideNotification'), None)


def _notify_keyboard():
    for reference in list(_keyboard['observers']):
        target = reference()
        if target is None:
            _keyboard['observers'].remove(reference)
            continue
        target.keyboard_changed(_keyboard['height'])


def observe_keyboard(target):
    _install_keyboard_observer()
    _keyboard['observers'].append(weakref.ref(target))
    if _keyboard['height']:
        target.keyboard_changed(_keyboard['height'])


def stop_keyboard(target):
    _keyboard['observers'] = [reference for reference in _keyboard['observers'] if reference() is not None and reference() is not target]


def keyboard_height():
    _install_keyboard_observer()
    return _keyboard['height']


def keyboard_height_px():
    return int(round(keyboard_height() * scale())) if available() else 0


def keyboard_visible():
    return keyboard_height() > 0.0


def _first_responder_control(view):
    control = view.__dict__.get('_control') if view is not None else None
    if control is not None and control.responds('becomeFirstResponder'):
        return control
    return None


def show_keyboard(view):
    control = _first_responder_control(view)
    if control is None:
        return False
    _keyboard['focused'] = weakref.ref(view)
    _main(lambda: control.send('becomeFirstResponder'))
    return True


def hide_keyboard(view):
    if not available():
        return
    control = _first_responder_control(view)

    def apply():
        if control is not None:
            control.send('resignFirstResponder')
            return
        from onegram.native import uikit
        window = uikit.key_window()
        if window is not None:
            window.send('endEditing:', True)
    _main(apply)


def focused_view():
    reference = _keyboard.get('focused')
    view = reference() if reference is not None else None
    if view is not None and view.isFocused():
        return view
    return None


def focus_overlay(overlay):
    _install_keyboard_observer()


def reload_input(view):
    control = _first_responder_control(view)
    if control is not None and control.responds('reloadInputViews'):
        _main(lambda: control.send('reloadInputViews'))


def set_light_status_bar(light):
    def apply():
        application = objc.ObjCClass('UIApplication').sharedApplication()
        if application.responds('setStatusBarStyle:animated:'):
            application.send('setStatusBarStyle:animated:', 0 if light else 1, True)
    _main(apply)


def set_status_bar_hidden(hidden):
    def apply():
        application = objc.ObjCClass('UIApplication').sharedApplication()
        if application.responds('setStatusBarHidden:withAnimation:'):
            application.send('setStatusBarHidden:withAnimation:', bool(hidden), 1)
        else:
            application.send('setStatusBarHidden:animated:', bool(hidden), True)
    _main(apply)


def lock_orientation(locked):
    with _lock:
        _state['orientation_locked'] = bool(locked)


def orientation_locked():
    return bool(_state.get('orientation_locked'))


def interface_rotation():
    if not available():
        return 0
    orientation = int(objc.ObjCClass('UIApplication').sharedApplication().send('statusBarOrientation'))
    return {1: 0, 3: 1, 2: 2, 4: 3}.get(orientation, 0)


def safe_area_px():
    if not available():
        return 40, 0, 0, 0
    from onegram.native import uikit
    window = uikit.key_window()
    factor = scale()
    if window is not None and window.responds('safeAreaInsets'):
        insets = window.send('safeAreaInsets')
        return int(insets.top * factor), int(insets.left * factor), int(insets.bottom * factor), int(insets.right * factor)
    frame = objc.ObjCClass('UIApplication').sharedApplication().send('statusBarFrame')
    return int(min(frame.size.width, frame.size.height) * factor), 0, 0, 0


def accessibility_announcement(text):
    if not available():
        return
    from onegram.native import uikit
    function = uikit.uikit_library().UIAccessibilityPostNotification
    function.restype = None
    import ctypes
    function.argtypes = [ctypes.c_uint32, ctypes.c_void_p]
    announcement = ctypes.c_uint32.in_dll(uikit.uikit_library(), 'UIAccessibilityAnnouncementNotification').value
    _main(lambda: function(announcement, objc.ns_string(text).pointer))


def keyboard_languages():
    if not available():
        return ['en']
    try:
        mode = objc.ObjCClass('UITextInputMode').send('currentInputMode')
    except objc.ObjCError:
        return ['en']
    language = objc.to_python(mode.send('primaryLanguage')) if mode is not None and mode.responds('primaryLanguage') else None
    return [language.split('-')[0]] if language else ['en']


def wifi_connected():
    if not available():
        return False
    import ctypes
    configuration = ctypes.CDLL('/System/Library/Frameworks/SystemConfiguration.framework/SystemConfiguration')
    create = configuration.SCNetworkReachabilityCreateWithName
    create.restype = ctypes.c_void_p
    create.argtypes = [ctypes.c_void_p, ctypes.c_char_p]
    flags_function = configuration.SCNetworkReachabilityGetFlags
    flags_function.restype = ctypes.c_bool
    flags_function.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_uint32)]
    reachability = create(None, b'telegram.org')
    if not reachability:
        return False
    flags = ctypes.c_uint32(0)
    ok = flags_function(reachability, ctypes.byref(flags))
    release = ctypes.CDLL('/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation').CFRelease
    release.restype = None
    release.argtypes = [ctypes.c_void_p]
    release(reachability)
    reachable = bool(flags.value & (1 << 1))
    cellular = bool(flags.value & (1 << 18))
    return ok and reachable and not cellular


def apply_view_transformation(view, transformation):
    native_view = view.__dict__.get('_native')
    if native_view is None:
        return

    def apply():
        factor = scale()
        base = _transform(view, factor) or objc.CGAffineTransform(1.0, 0.0, 0.0, 1.0, 0.0, 0.0)
        alpha = view._alpha
        if transformation is not None:
            import math
            tx, ty = transformation._translation
            sx, sy, pivot_x, pivot_y = transformation._scale
            width = view.mRight - view.mLeft
            height = view.mBottom - view.mTop
            if pivot_x or pivot_y:
                tx += (pivot_x - width / 2.0) * (1.0 - sx)
                ty += (pivot_y - height / 2.0) * (1.0 - sy)
            angle = math.radians(transformation._rotation[0])
            rotate_x, rotate_y = transformation._rotation[1], transformation._rotation[2]
            if angle and (rotate_x or rotate_y):
                offset_x = rotate_x - width / 2.0
                offset_y = rotate_y - height / 2.0
                tx += offset_x - (math.cos(angle) * offset_x - math.sin(angle) * offset_y)
                ty += offset_y - (math.sin(angle) * offset_x + math.cos(angle) * offset_y)
            cosine, sine = math.cos(angle), math.sin(angle)
            a, b, c, d = cosine * sx, sine * sx, -sine * sy, cosine * sy
            extra = objc.CGAffineTransform(a, b, c, d, tx / factor, ty / factor)
            base = objc.CGAffineTransform(
                base.a * extra.a + base.b * extra.c, base.a * extra.b + base.b * extra.d,
                base.c * extra.a + base.d * extra.c, base.c * extra.b + base.d * extra.d,
                base.tx * extra.a + base.ty * extra.c + extra.tx, base.tx * extra.b + base.ty * extra.d + extra.ty)
            alpha *= transformation.getAlpha()
        native_view.send('setTransform:', base)
        native_view.send('setAlpha:', alpha)
    _main(apply)


