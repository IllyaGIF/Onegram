import threading
import time
import weakref

from onegram import objc
from onegram.emulation.android_view_compositor_ios import CoreAnimationCompositor

_AUTORESIZE_FLEXIBLE_SIZE = 2 | 16
_lock = threading.Lock()
_classes = {}


def _window_classes():
    with _lock:
        if _classes:
            return _classes
        from onegram.objc import ObjCPeer, define, method

        @define('OGAndroidWindowView', 'UIView', ('UIKeyInput',))
        class WindowView(ObjCPeer):
            host_reference = None

            def _host(self):
                reference = self.host_reference
                return reference() if reference is not None else None

            @method()
            def layoutSubviews(self):
                self.send_super('layoutSubviews')
                host = self._host()
                if host is not None:
                    host.layout_from_native()

            @method()
            def touchesBegan_withEvent_(self, touches, event):
                host = self._host()
                if host is not None:
                    host.touches_began(touches)

            @method()
            def touchesMoved_withEvent_(self, touches, event):
                host = self._host()
                if host is not None:
                    host.touches_moved(touches)

            @method()
            def touchesEnded_withEvent_(self, touches, event):
                host = self._host()
                if host is not None:
                    host.touches_ended(touches)

            @method()
            def touchesCancelled_withEvent_(self, touches, event):
                host = self._host()
                if host is not None:
                    host.touches_cancelled()

            @method()
            def canBecomeFirstResponder(self):
                host = self._host()
                return host is not None and host.keyboard_visible

            @method()
            def hasText(self):
                return True

            @method()
            def insertText_(self, text):
                host = self._host()
                if host is not None:
                    host.commit_text(str(objc.to_python(text)))

            @method()
            def deleteBackward(self):
                host = self._host()
                if host is not None:
                    host.delete_backward()

        @define('OGAndroidFrameTarget', 'NSObject')
        class FrameTarget(ObjCPeer):
            host_reference = None

            @method('v@:@')
            def tick_(self, link):
                reference = self.host_reference
                host = reference() if reference is not None else None
                if host is not None:
                    host.tick()

        _classes.update(window=WindowView, frame=FrameTarget)
        return _classes


class IOSWindowHost(object):
    def __init__(self, container, wrap_height=False, on_frame=None):
        from onegram.native import uikit
        classes = _window_classes()
        self.root = None
        self.wrap_height = bool(wrap_height)
        self.on_frame = on_frame
        self.frame = None
        self.scale = float(uikit.screen_scale())
        bounds = container.send('bounds')
        self.view = classes['window'].create(initializer='initWithFrame:', initializer_arguments=(bounds,))
        objc.peer(self.view).host_reference = weakref.ref(self)
        self.view.send('setAutoresizingMask:', _AUTORESIZE_FLEXIBLE_SIZE)
        self.view.send('setMultipleTouchEnabled:', True)
        self.view.send('setOpaque:', False)
        container.send('addSubview:', self.view)
        self.compositor = CoreAnimationCompositor(self.view.send('layer'), self.scale)
        self.keyboard_visible = False
        self.keyboard_view = None
        self.destroyed = False
        self._insets = {}
        self._size = self._native_size()
        self._frame_lock = threading.Lock()
        self._frame_requested = False
        self._target = classes['frame'].create()
        objc.peer(self._target).host_reference = weakref.ref(self)
        self._link = None
        self._pointers = {}
        self._down_time = 0
        self._origin = (0, 0)

    def _native_size(self):
        bounds = self.view.send('bounds')
        return int(round(bounds.size.width * self.scale)), int(round(bounds.size.height * self.scale))

    def size(self):
        if self.wrap_height:
            from onegram.native import uikit
            return self._size[0], int(round(uikit.screen_size_points()[1] * self.scale))
        return self._size

    def density(self):
        return self.scale

    def window_insets(self):
        return dict(self._insets)

    def set_insets(self, insets):
        self._insets = dict(insets)
        if self.root is not None:
            self.root.insets_changed()

    def layout_from_native(self):
        size = self._native_size()
        if size != self._size:
            self._size = size
            if self.root is not None:
                self.root.size_changed()

    def create_renderer(self, view_root):
        from onegram.emulation.android_view_renderer import LayerRenderer
        return LayerRenderer(view_root, self.compositor)

    def present(self, bitmap, dirty):
        if bitmap is None:
            return
        from onegram.native import native_image
        pixels, stride, width, height, _format = bitmap.pipeline_source()
        image = native_image.cg_image(pixels, width, height, stride, False)
        if not image:
            return
        try:
            layer = self.view.send('layer')
            layer.send('setContentsScale:', self.scale)
            layer.send('setContents:', objc.ObjCInstance(image))
        finally:
            native_image.release_image(image)

    def layout_window(self, left, top, right, bottom):
        self._origin = (int(left), int(top))
        self.frame = (int(left), int(top), int(right), int(bottom))
        objc.run_on_main(lambda: self.compositor.set_origin(left, top))
        if self.on_frame is not None:
            self.on_frame(self.frame)

    def request_frame(self):
        with self._frame_lock:
            if self._frame_requested or self.destroyed:
                return
            self._frame_requested = True
        objc.run_on_main(self._resume)

    def _resume(self):
        if self.destroyed:
            return
        if self._link is None:
            self._link = objc.ObjCClass('CADisplayLink').send('displayLinkWithTarget:selector:', self._target, objc.selector('tick:'))
            self._link.send('addToRunLoop:forMode:', objc.ObjCClass('NSRunLoop').send('mainRunLoop'), objc.ns_string('kCFRunLoopCommonModes'))
        self._link.send('setPaused:', False)

    def tick(self):
        with self._frame_lock:
            self._frame_requested = False
        self._link.send('setPaused:', True)
        root = self.root
        if root is not None:
            root.do_frame(time.monotonic_ns())

    def _event(self, action, pointers):
        from onegram.emulation.android_os import SystemClock
        from onegram.emulation.android_view_input import InputDevice, MotionEvent, PointerCoords, PointerProperties
        properties, coordinates = [], []
        for pointer_id, (x, y) in pointers:
            item = PointerProperties()
            item.id = pointer_id
            item.toolType = MotionEvent.TOOL_TYPE_FINGER
            properties.append(item)
            coords = PointerCoords()
            coords.x = x
            coords.y = y
            coords.pressure = 1.0
            coords.size = 1.0
            coordinates.append(coords)
        return MotionEvent.obtain(self._down_time, SystemClock.uptimeMillis(), action, len(pointers), properties, coordinates, 0, 0, 1.0, 1.0, 0, 0,
                                  InputDevice.SOURCE_TOUCHSCREEN, 0)

    def _location(self, touch):
        point = touch.send('locationInView:', self.view)
        return point.x * self.scale - self._origin[0], point.y * self.scale - self._origin[1]

    def _ordered(self):
        return sorted(self._pointers.values())

    def _dispatch(self, event):
        root = self.root
        if root is not None:
            root.dispatch_input_event(event)

    def touches_began(self, touches):
        from onegram.emulation.android_os import SystemClock
        from onegram.emulation.android_view_input import MotionEvent
        for touch in objc.to_python(touches.send('allObjects')):
            if touch.pointer in self._pointers:
                continue
            used = set(pointer_id for pointer_id, _location in self._pointers.values())
            pointer_id = next(index for index in range(len(used) + 1) if index not in used)
            first = not self._pointers
            if first:
                self._down_time = SystemClock.uptimeMillis()
            self._pointers[touch.pointer] = (pointer_id, self._location(touch))
            ordered = self._ordered()
            index = [entry[0] for entry in ordered].index(pointer_id)
            action = MotionEvent.ACTION_DOWN if first else MotionEvent.ACTION_POINTER_DOWN | (index << MotionEvent.ACTION_POINTER_INDEX_SHIFT)
            self._dispatch(self._event(action, ordered))

    def touches_moved(self, touches):
        from onegram.emulation.android_view_input import MotionEvent
        moved = False
        for touch in objc.to_python(touches.send('allObjects')):
            entry = self._pointers.get(touch.pointer)
            if entry is not None:
                self._pointers[touch.pointer] = (entry[0], self._location(touch))
                moved = True
        if moved:
            self._dispatch(self._event(MotionEvent.ACTION_MOVE, self._ordered()))

    def touches_ended(self, touches):
        from onegram.emulation.android_view_input import MotionEvent
        for touch in objc.to_python(touches.send('allObjects')):
            entry = self._pointers.get(touch.pointer)
            if entry is None:
                continue
            self._pointers[touch.pointer] = (entry[0], self._location(touch))
            ordered = self._ordered()
            if len(ordered) == 1:
                action = MotionEvent.ACTION_UP
            else:
                index = [item[0] for item in ordered].index(entry[0])
                action = MotionEvent.ACTION_POINTER_UP | (index << MotionEvent.ACTION_POINTER_INDEX_SHIFT)
            self._dispatch(self._event(action, ordered))
            del self._pointers[touch.pointer]

    def touches_cancelled(self):
        from onegram.emulation.android_view_input import MotionEvent
        if self._pointers:
            ordered = self._ordered()
            self._pointers = {}
            self._dispatch(self._event(MotionEvent.ACTION_CANCEL, ordered))

    def _key(self, code, characters=None):
        from onegram.emulation.android_os import SystemClock
        from onegram.emulation.android_view_input import KeyEvent
        now = SystemClock.uptimeMillis()
        if characters is not None:
            self._dispatch(KeyEvent(now, characters, -1, 0))
            return
        self._dispatch(KeyEvent(now, now, KeyEvent.ACTION_DOWN, code, 0))
        self._dispatch(KeyEvent(now, now, KeyEvent.ACTION_UP, code, 0))

    def commit_text(self, text):
        from onegram.emulation.android_view_input import KeyEvent
        for line_index, line in enumerate(text.split('\n')):
            if line_index:
                self._key(KeyEvent.KEYCODE_ENTER)
            if line:
                self._key(KeyEvent.KEYCODE_UNKNOWN, line)

    def delete_backward(self):
        from onegram.emulation.android_view_input import KeyEvent
        self._key(KeyEvent.KEYCODE_DEL)

    def show_keyboard(self, view):
        self.keyboard_view = view
        self.keyboard_visible = True
        objc.run_on_main(lambda: self.view.send('becomeFirstResponder'))

    def hide_keyboard(self):
        self.keyboard_view = None
        self.keyboard_visible = False
        objc.run_on_main(lambda: self.view.send('resignFirstResponder'))

    def perform_haptic(self, feedback):
        from onegram.native import native_views
        return bool(native_views.haptic(feedback))

    def play_sound_effect(self, effect):
        from onegram.native import native_views
        native_views.play_sound_effect(effect)

    def set_keep_screen_on(self, keep_screen_on):
        from onegram.native import native_views
        native_views.keep_screen_on(bool(keep_screen_on))

    def destroy(self):
        self.destroyed = True
        self.root = None

        def teardown():
            if self._link is not None:
                self._link.send('invalidate')
                self._link = None
            self.compositor.close()
            self.view.send('removeFromSuperview')
        objc.run_on_main(teardown)


_pending_lock = threading.Lock()
_pending_hosts = {}


def _host_factory(root, params):
    with _pending_lock:
        host = _pending_hosts.pop(id(params.token), None)
    if host is not None:
        host.root = root
    return host


def install():
    from onegram.emulation.android_view_root import WindowManagerGlobal
    WindowManagerGlobal.getInstance().set_host_factory(_host_factory)


class HostedWindow(object):
    WRAP = 'wrap'
    EXACT = 'exact'

    def __init__(self, root, container, height_mode=EXACT, on_height_changed=None):
        from onegram.emulation.android_os_extra import Binder
        from onegram.emulation.android_view_root import WindowManager, WindowManagerImpl
        from onegram.emulation.android_view_group import ViewGroup
        self.root = root
        self.height_mode = height_mode
        self.on_height_changed = on_height_changed
        self.height = 0
        wrap = height_mode == HostedWindow.WRAP
        self.host = IOSWindowHost(container, wrap_height=wrap, on_frame=self._frame_changed)
        self.native = self.host.view
        params = WindowManager.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT,
                                            ViewGroup.LayoutParams.WRAP_CONTENT if wrap else ViewGroup.LayoutParams.MATCH_PARENT,
                                            WindowManager.LayoutParams.TYPE_APPLICATION,
                                            WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS, -3)
        params.token = Binder()
        with _pending_lock:
            _pending_hosts[id(params.token)] = self.host
        install()
        self.window_manager = WindowManagerImpl(root.getContext())
        try:
            self.window_manager.addView(root, params)
        finally:
            with _pending_lock:
                _pending_hosts.pop(id(params.token), None)

    def _frame_changed(self, frame):
        height = frame[3] - frame[1]
        if height != self.height:
            self.height = height
            if self.height_mode == HostedWindow.WRAP and self.on_height_changed is not None:
                self.on_height_changed(height)

    def height_points(self, width_points):
        from onegram.emulation.android_view_config import MeasureSpec
        width = int(round(width_points * self.host.scale))
        self.root.measure(MeasureSpec.makeMeasureSpec(width, MeasureSpec.EXACTLY), MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED))
        return self.root.getMeasuredHeight() / self.host.scale

    def detach(self):
        self.window_manager.removeViewImmediate(self.root)
