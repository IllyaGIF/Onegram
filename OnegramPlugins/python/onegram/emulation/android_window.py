import threading
import weakref

from onegram import objc
from onegram.emulation.android_widget import FrameLayout

_lock = threading.RLock()
_overlays = []


def _require_main():
    from onegram.native import native_views
    if native_views.available() and not native_views.on_main():
        raise RuntimeError('Windows can only be shown from the UI thread')


SOFT_INPUT_MASK_ADJUST = 0xf0
SOFT_INPUT_ADJUST_PAN = 0x20
SOFT_INPUT_ADJUST_NOTHING = 0x30


class Overlay(object):
    def __init__(self, root, on_back=None, level=0, soft_input=None, touch_mode=None):
        self.root = root
        self.on_back = on_back
        self.level = int(level)
        self.soft_input = soft_input
        self.touch_mode = touch_mode
        self.host = None
        self.shown = False
        self._pan = 0.0

    def show(self):
        from onegram.native import native_views
        _require_main()
        if self.shown:
            return
        self.shown = True
        with _lock:
            _overlays.append(self)
            _overlays.sort(key=lambda item: item.level)
        if not native_views.available():
            from onegram.emulation.android_view import attach_tree
            attach_tree(self.root)
            return
        from onegram.native import uikit
        window = uikit.key_window()
        if window is None:
            raise RuntimeError('There is no key window to present on')
        host = native_views.AndroidHost(self.root, native_views.AndroidHost.EXACT)
        if self.touch_mode is not None:
            host.touch_mode = self.touch_mode
        self.host = host
        bounds = window.send('bounds')
        host.native.send('setFrame:', bounds)
        host.native.send('setAutoresizingMask:', 18)
        window.send('addSubview:', host.native)
        native_views.observe_keyboard(self)
        native_views.focus_overlay(self)

    def keyboard_changed(self, height_points):
        if self.host is None:
            return
        from onegram.native import uikit
        window = uikit.key_window()
        if window is None:
            return
        bounds = window.send('bounds')
        mode = int(self.soft_input() or 0) if self.soft_input is not None else 0
        adjust = mode & SOFT_INPUT_MASK_ADJUST
        if adjust == SOFT_INPUT_ADJUST_NOTHING:
            frame = bounds
            self._pan = 0.0
        elif adjust == SOFT_INPUT_ADJUST_PAN:
            self._pan = self._pan_offset(bounds.size.height, height_points)
            frame = objc.CGRect.make(bounds.origin.x, bounds.origin.y - self._pan, bounds.size.width, bounds.size.height)
        else:
            self._pan = 0.0
            frame = objc.CGRect.make(bounds.origin.x, bounds.origin.y, bounds.size.width, max(0.0, bounds.size.height - height_points))
        self.host.native.send('setFrame:', frame)

    def _pan_offset(self, window_height, keyboard_points):
        from onegram.native import native_views
        if keyboard_points <= 0.0:
            return 0.0
        focused = native_views.focused_view()
        if focused is None:
            return 0.0
        scale = native_views.scale() or 1.0
        x, y = native_views.location_on_screen(focused)
        bottom = (y + focused.getHeight()) / scale + self._pan
        return max(0.0, min(keyboard_points, bottom - (window_height - keyboard_points)))

    def dismiss(self):
        from onegram.native import native_views
        if not self.shown:
            return
        self.shown = False
        with _lock:
            if self in _overlays:
                _overlays.remove(self)
        if self.host is not None:
            native_views.stop_keyboard(self)
            native_view = self.host.native
            self.host.detach()
            native_view.send('removeFromSuperview')
            self.host = None
        else:
            from onegram.emulation.android_view import detach_tree
            detach_tree(self.root)

    def set_touch_mode(self, mode):
        self.touch_mode = mode
        if self.host is not None:
            self.host.touch_mode = mode

    def back_pressed(self):
        if self.on_back is not None:
            self.on_back()
            return True
        return False


def top_overlay():
    with _lock:
        return _overlays[-1] if _overlays else None


def overlays():
    with _lock:
        return list(_overlays)


def back_pressed():
    overlay = top_overlay()
    return overlay.back_pressed() if overlay is not None else False


class DialogFrame(object):
    def __init__(self, content, gravity, dim_amount, cancel_outside, on_cancel):
        from onegram.emulation.android_graphics_color import Color
        from onegram.emulation import telegram_core
        self._on_cancel = on_cancel
        self._cancel_outside = cancel_outside
        self.content = content
        context = telegram_core.application_context()
        frame = _DimLayout(context, self)
        frame.setBackgroundColor(Color.argb(int(255 * max(0.0, min(1.0, dim_amount))), 0, 0, 0))
        params = content.getLayoutParams()
        if not isinstance(params, FrameLayout.LayoutParams):
            width = params.width if params is not None else -2
            height = params.height if params is not None else -2
            params = FrameLayout.LayoutParams(width, height, gravity)
        else:
            params.gravity = gravity
        if content.getParent() is not None:
            content.getParent().removeView(content)
        frame.addView(content, params)
        self.root = frame

    def outside_touched(self):
        if self._cancel_outside() and self._on_cancel is not None:
            self._on_cancel()


class _DimLayout(FrameLayout):
    def __init__(self, context, owner):
        FrameLayout.__init__(self, context)
        self._owner = weakref.ref(owner)
        self.setClickable(True)

    def onTouchEvent(self, event):
        from onegram.emulation.android_view import MotionEvent
        owner = self._owner()
        if owner is not None and event.getAction() == MotionEvent.ACTION_UP:
            content = owner.content
            x, y = event.getX(), event.getY()
            inside = content.getLeft() <= x <= content.getRight() and content.getTop() <= y <= content.getBottom()
            if not inside:
                owner.outside_touched()
        return True


class _SwipeLayout(FrameLayout):
    def __init__(self, context, on_swipe):
        FrameLayout.__init__(self, context)
        self._on_swipe = on_swipe
        self._start = None

    def onInterceptTouchEvent(self, event):
        from onegram.emulation.android_view import MotionEvent
        if event.getAction() == MotionEvent.ACTION_DOWN:
            self._start = (event.getX(), event.getY())
            return False
        if event.getAction() == MotionEvent.ACTION_MOVE and self._start is not None:
            from onegram.emulation.android_view import ViewConfiguration
            slop = ViewConfiguration.get(self.getContext()).getScaledTouchSlop()
            return abs(event.getX() - self._start[0]) > slop
        return False

    def onTouchEvent(self, event):
        from onegram.emulation.android_view import MotionEvent
        if self._start is None:
            return False
        action = event.getAction()
        offset = event.getX() - self._start[0]
        child = self.getChildAt(0) if self.getChildCount() else None
        if action == MotionEvent.ACTION_MOVE and child is not None:
            child.setTranslationX(offset)
            child.setAlpha(max(0.0, 1.0 - abs(offset) / max(1.0, float(self.getWidth()))))
        elif action in (MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL):
            self._start = None
            if child is not None and abs(offset) > self.getWidth() / 3.0 and action == MotionEvent.ACTION_UP:
                target = self.getWidth() if offset > 0 else -self.getWidth()
                child.animate().translationX(target).alpha(0.0).setDuration(150).withEndAction(self._on_swipe).start()
            elif child is not None:
                child.animate().translationX(0).alpha(1.0).setDuration(150).start()
        return True


class BottomOverlay(object):
    def __init__(self, content, margin, on_swipe=None, level=20):
        from onegram.emulation import telegram_core
        self.content = content
        self.margin = int(margin)
        self.level = int(level)
        self.host = None
        self.shown = False
        root = _SwipeLayout(telegram_core.application_context(), on_swipe or (lambda: None))
        params = FrameLayout.LayoutParams(-1, -2)
        params.setMargins(self.margin, self.margin, self.margin, self.margin)
        if content.getParent() is not None:
            content.getParent().removeView(content)
        root.addView(content, params)
        self.root = root

    def _obstruction(self, window, window_height):
        from onegram.native import native_views, uikit
        bottom = native_views.keyboard_height()
        if window.responds('safeAreaInsets'):
            bottom = max(bottom, window.send('safeAreaInsets').bottom)
        controller = uikit.top_view_controller()
        if controller is None:
            return bottom
        if controller.responds('pluginUIInputFrame'):
            source, frame = controller.send('view'), controller.send('pluginUIInputFrame')
        else:
            tabs = controller.send('tabBarController')
            bar = tabs.send('customTabBar') if tabs is not None and tabs.responds('customTabBar') else None
            if bar is None or bar.send('isHidden') or bar.send('alpha') < 0.01:
                return bottom
            source, frame = bar, bar.send('bounds')
        if frame.size.height <= 0:
            return bottom
        top = source.send('convertRect:toView:', frame, None).origin.y
        return max(bottom, window_height - top) if top > window_height / 2.0 or bottom > 0 else bottom

    def _frame(self, height_px):
        from onegram.native import native_views, uikit
        window = uikit.key_window()
        bounds = window.send('bounds')
        factor = native_views.scale()
        height = height_px / factor
        return objc.CGRect.make(0.0, bounds.size.height - self._obstruction(window, bounds.size.height) - height, bounds.size.width, height)

    def _height_changed(self, height_px):
        if self.host is not None:
            self.host.native.send('setFrame:', self._frame(height_px))

    def show(self):
        from onegram.native import native_views, uikit
        _require_main()
        if self.shown:
            return
        self.shown = True
        if not native_views.available():
            from onegram.emulation.android_view import attach_tree
            attach_tree(self.root)
            return
        window = uikit.key_window()
        if window is None:
            raise RuntimeError('There is no key window to present on')
        host = native_views.AndroidHost(self.root, native_views.AndroidHost.WRAP, self._height_changed)
        self.host = host
        bounds = window.send('bounds')
        height = host.height_points(bounds.size.width)
        host.native.send('setFrame:', self._frame(height * native_views.scale()))
        host.native.send('setAutoresizingMask:', 2 | 8)
        window.send('addSubview:', host.native)

    def dismiss(self):
        if not self.shown:
            return
        self.shown = False
        if self.host is not None:
            native_view = self.host.native
            self.host.detach()
            native_view.send('removeFromSuperview')
            self.host = None
        else:
            from onegram.emulation.android_view import detach_tree
            detach_tree(self.root)
