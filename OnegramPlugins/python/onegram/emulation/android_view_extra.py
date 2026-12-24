from onegram import jvm
from onegram.emulation.android_view import LayoutParams as _ViewGroupLayoutParams
from onegram.jvm import JavaObject, java_class, java_interface


@java_class('android.view.LayoutInflater')
class LayoutInflater(JavaObject):
    def __init__(self, context=None):
        self._context = context

    @staticmethod
    def _from(context):
        return LayoutInflater(context)

    def getContext(self):
        return self._context

    def inflate(self, resource, root=None, attach=None):
        from onegram.emulation import android_resources
        name = android_resources.name_of(resource, 'layout') if isinstance(resource, int) else None
        raise jvm.require_class('android.view.InflateException')._python_class('Layout resource %s is not available on iOS' % (name or resource))

    def cloneInContext(self, context):
        return LayoutInflater(context)


setattr(LayoutInflater, 'from', staticmethod(LayoutInflater._from))


@java_class('android.view.InflateException')
class InflateException(jvm.require_class('java.lang.RuntimeException')._python_class):
    java_name = 'android.view.InflateException'


@java_class('android.view.inputmethod.InputMethodManager')
class InputMethodManager(JavaObject):
    SHOW_IMPLICIT = 1
    SHOW_FORCED = 2
    HIDE_IMPLICIT_ONLY = 1
    HIDE_NOT_ALWAYS = 2
    RESULT_SHOWN = 2
    RESULT_HIDDEN = 3

    def showSoftInput(self, view, flags=0, *arguments):
        from onegram.native import native_views
        if view is None:
            return False
        view.requestFocus()
        return native_views.show_keyboard(view)

    def hideSoftInputFromWindow(self, token, flags=0, *arguments):
        from onegram.native import native_views
        native_views.hide_keyboard(None)
        return True

    def toggleSoftInput(self, show_flags, hide_flags):
        from onegram.native import native_views
        if native_views.keyboard_visible():
            native_views.hide_keyboard(None)
        else:
            focused = native_views.focused_view()
            if focused is not None:
                native_views.show_keyboard(focused)

    def isActive(self, view=None):
        from onegram.native import native_views
        return native_views.keyboard_visible() if view is None else native_views.focused_view() is view

    def isAcceptingText(self):
        from onegram.native import native_views
        return native_views.keyboard_visible()

    def restartInput(self, view):
        from onegram.native import native_views
        native_views.reload_input(view)

    def getCurrentInputMethodSubtype(self):
        return None

    def getEnabledInputMethodList(self):
        from onegram.jcollections import ArrayList
        return ArrayList()


@java_class('android.view.WindowManager')
class WindowManager(JavaObject):
    @java_class('android.view.WindowManager$LayoutParams')
    class LayoutParams(_ViewGroupLayoutParams):
        FLAG_DIM_BEHIND = 0x00000002
        FLAG_NOT_FOCUSABLE = 0x00000008
        FLAG_NOT_TOUCHABLE = 0x00000010
        FLAG_NOT_TOUCH_MODAL = 0x00000020
        FLAG_KEEP_SCREEN_ON = 0x00000080
        FLAG_LAYOUT_IN_SCREEN = 0x00000100
        FLAG_LAYOUT_NO_LIMITS = 0x00000200
        FLAG_FULLSCREEN = 0x00000400
        FLAG_SECURE = 0x00002000
        FLAG_HARDWARE_ACCELERATED = 0x01000000
        FLAG_TRANSLUCENT_STATUS = 0x04000000
        FLAG_TRANSLUCENT_NAVIGATION = 0x08000000
        FLAG_DRAWS_SYSTEM_BAR_BACKGROUNDS = 0x80000000
        SOFT_INPUT_ADJUST_RESIZE = 0x10
        SOFT_INPUT_ADJUST_PAN = 0x20
        SOFT_INPUT_ADJUST_NOTHING = 0x30
        SOFT_INPUT_STATE_HIDDEN = 2
        SOFT_INPUT_STATE_VISIBLE = 4
        TYPE_APPLICATION = 2
        TYPE_APPLICATION_PANEL = 1000
        TYPE_APPLICATION_OVERLAY = 2038
        LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES = 1

        def __init__(self, *arguments):
            _ViewGroupLayoutParams.__init__(self, -1, -1)
            self.flags = 0
            self.type = WindowManager.LayoutParams.TYPE_APPLICATION
            self.format = -1
            self.gravity = 0
            self.x = 0
            self.y = 0
            self.dimAmount = -1.0
            self.alpha = 1.0
            self.windowAnimations = 0
            self.softInputMode = 0
            self.screenBrightness = -1.0
            self.layoutInDisplayCutoutMode = 0
            if len(arguments) >= 2 and all(isinstance(value, int) for value in arguments[:2]):
                self.width, self.height = int(arguments[0]), int(arguments[1])
                if len(arguments) >= 5:
                    self.type, self.flags, self.format = int(arguments[2]), int(arguments[3]), int(arguments[4])

    _attached = {}

    def getDefaultDisplay(self):
        return Display()

    def getCurrentWindowMetrics(self):
        return WindowMetrics()

    def getMaximumWindowMetrics(self):
        return WindowMetrics()

    @staticmethod
    def _touch_mode(params):
        from onegram.native.native_views import AndroidHost
        flags = int(getattr(params, 'flags', 0) or 0)
        if flags & WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE:
            return AndroidHost.TOUCH_NONE
        if flags & (WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL | WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE):
            return AndroidHost.TOUCH_CONTENT
        return AndroidHost.TOUCH_ALL

    @staticmethod
    def _apply(frame, view, params):
        from onegram.emulation.android_view import Gravity
        from onegram.emulation.android_widget import FrameLayout
        gravity = int(getattr(params, 'gravity', 0) or 0) or Gravity.CENTER
        gravity = Gravity.getAbsoluteGravity(gravity, view.getLayoutDirection() if hasattr(view, 'getLayoutDirection') else 0)
        child = FrameLayout.LayoutParams(int(params.width), int(params.height), gravity)
        horizontal = gravity & Gravity.HORIZONTAL_GRAVITY_MASK
        vertical = gravity & Gravity.VERTICAL_GRAVITY_MASK
        x = int(getattr(params, 'x', 0) or 0)
        y = int(getattr(params, 'y', 0) or 0)
        view.setTranslationX(0.0)
        view.setTranslationY(0.0)
        if horizontal == Gravity.RIGHT:
            child.rightMargin = x
        elif horizontal == Gravity.LEFT:
            child.leftMargin = x
        else:
            view.setTranslationX(float(x))
        if vertical == Gravity.BOTTOM:
            child.bottomMargin = y
        elif vertical == Gravity.TOP:
            child.topMargin = y
        else:
            view.setTranslationY(float(y))
        view.setLayoutParams(child)
        view.setAlpha(float(getattr(params, 'alpha', 1.0)))
        flags = int(getattr(params, 'flags', 0) or 0)
        dim = float(getattr(params, 'dimAmount', -1.0))
        if flags & WindowManager.LayoutParams.FLAG_DIM_BEHIND:
            amount = 0.6 if dim < 0 else max(0.0, min(1.0, dim))
            frame.setBackgroundColor(int(round(amount * 255)) << 24)
        else:
            frame.setBackgroundColor(0)

    def addView(self, view, params):
        from onegram.emulation import android_window
        from onegram.emulation.android_widget import FrameLayout
        if id(view) in WindowManager._attached:
            raise jvm.require_class('java.lang.IllegalStateException')._python_class('View %r has already been added to the window manager.' % view)
        if params is None:
            params = WindowManager.LayoutParams()
        frame = FrameLayout(view.getContext())
        frame.addView(view)
        WindowManager._apply(frame, view, params)
        mode = WindowManager._touch_mode(params)
        overlay = android_window.Overlay(frame, None, 30, lambda: getattr(params, 'softInputMode', 0), mode)
        WindowManager._attached[id(view)] = (overlay, frame, params)
        overlay.show()

    def updateViewLayout(self, view, params):
        entry = WindowManager._attached.get(id(view))
        if entry is None:
            raise jvm.require_class('java.lang.IllegalArgumentException')._python_class('View %r not attached to window manager' % view)
        overlay, frame, _previous = entry
        WindowManager._attached[id(view)] = (overlay, frame, params)
        overlay.soft_input = lambda: getattr(params, 'softInputMode', 0)
        WindowManager._apply(frame, view, params)
        overlay.set_touch_mode(WindowManager._touch_mode(params))

    def removeView(self, view):
        entry = WindowManager._attached.pop(id(view), None)
        if entry is None:
            raise jvm.require_class('java.lang.IllegalArgumentException')._python_class('View %r not attached to window manager' % view)
        overlay, frame, _params = entry
        overlay.dismiss()
        frame.removeView(view)

    def removeViewImmediate(self, view):
        self.removeView(view)


@java_class('android.view.Display')
class Display(JavaObject):
    DEFAULT_DISPLAY = 0

    def getMetrics(self, metrics):
        from onegram.emulation.android_util import DisplayMetrics
        source = DisplayMetrics()
        for name in ('density', 'scaledDensity', 'densityDpi', 'xdpi', 'ydpi', 'widthPixels', 'heightPixels'):
            setattr(metrics, name, getattr(source, name))

    def getRealMetrics(self, metrics):
        self.getMetrics(metrics)

    def getSize(self, point):
        from onegram.emulation.android_util import DisplayMetrics
        metrics = DisplayMetrics()
        point.set(metrics.widthPixels, metrics.heightPixels)

    def getRealSize(self, point):
        self.getSize(point)

    def getWidth(self):
        from onegram.emulation.android_util import DisplayMetrics
        return DisplayMetrics().widthPixels

    def getHeight(self):
        from onegram.emulation.android_util import DisplayMetrics
        return DisplayMetrics().heightPixels

    def getRotation(self):
        from onegram.native import native_views
        return native_views.interface_rotation()

    def getRefreshRate(self):
        return 60.0

    def getDisplayId(self):
        return Display.DEFAULT_DISPLAY

    def getName(self):
        return 'Built-in Screen'


@java_class('android.view.WindowMetrics')
class WindowMetrics(JavaObject):
    def getBounds(self):
        from onegram.emulation.android_graphics_rect import Rect
        from onegram.emulation.android_util import DisplayMetrics
        metrics = DisplayMetrics()
        return Rect(0, 0, metrics.widthPixels, metrics.heightPixels)

    def getWindowInsets(self):
        return WindowInsets()


@java_class('android.view.WindowInsets')
class WindowInsets(JavaObject):
    def __init__(self, left=None, top=None, right=None, bottom=None):
        if left is None and top is None and right is None and bottom is None:
            self._window = None
        else:
            self._window = (int(left or 0), int(top or 0), int(right or 0), int(bottom or 0))

    @java_class('android.view.WindowInsets$Type')
    class Type(JavaObject):
        @staticmethod
        def statusBars():
            return 1

        @staticmethod
        def navigationBars():
            return 2

        @staticmethod
        def captionBar():
            return 4

        @staticmethod
        def ime():
            return 8

        @staticmethod
        def systemBars():
            return 7

        @staticmethod
        def displayCutout():
            return 128

        @staticmethod
        def systemGestures():
            return 16

        @staticmethod
        def tappableElement():
            return 64

    def getInsets(self, types):
        from onegram.native import native_views
        from onegram.emulation.android_graphics_rect import Insets
        if self._window is None:
            top, left, bottom, right = native_views.safe_area_px()
        else:
            left, top, right, bottom = self._window
        types = int(types)
        keyboard = native_views.keyboard_height_px() if types & 8 else 0
        return Insets.of(left if types & 7 else 0, top if types & 1 else 0, right if types & 7 else 0, max(bottom if types & 2 else 0, keyboard))

    def getSystemWindowInsetTop(self):
        return self.getInsets(1).top

    def getSystemWindowInsetBottom(self):
        return self.getInsets(2 | 8).bottom

    def getSystemWindowInsetLeft(self):
        return self.getInsets(7).left

    def getSystemWindowInsetRight(self):
        return self.getInsets(7).right

    def getStableInsetTop(self):
        return self.getSystemWindowInsetTop()

    def getStableInsetBottom(self):
        return self.getInsets(2).bottom

    def isVisible(self, types):
        from onegram.native import native_views
        if int(types) & 8:
            return native_views.keyboard_visible()
        return True

    def consumeSystemWindowInsets(self):
        return WindowInsets(0, 0, 0, 0)

    def replaceSystemWindowInsets(self, left, top, right, bottom):
        return WindowInsets(left, top, right, bottom)

    def hasSystemWindowInsets(self):
        return any((self.getSystemWindowInsetLeft(), self.getSystemWindowInsetTop(),
                    self.getSystemWindowInsetRight(), self.getSystemWindowInsetBottom()))

    def getDisplayCutout(self):
        return None


@java_class('android.view.WindowInsetsController')
class WindowInsetsController(JavaObject):
    APPEARANCE_LIGHT_STATUS_BARS = 8
    APPEARANCE_LIGHT_NAVIGATION_BARS = 16
    BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE = 2

    def hide(self, types):
        from onegram.native import native_views
        if int(types) & 1:
            native_views.set_status_bar_hidden(True)
        if int(types) & 8:
            native_views.hide_keyboard(None)

    def show(self, types):
        from onegram.native import native_views
        if int(types) & 1:
            native_views.set_status_bar_hidden(False)
        if int(types) & 8:
            focused = native_views.focused_view()
            if focused is not None:
                native_views.show_keyboard(focused)

    def setSystemBarsAppearance(self, appearance, mask):
        from onegram.native import native_views
        if int(mask) & WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS:
            native_views.set_light_status_bar(bool(int(appearance) & WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS))

    def setSystemBarsBehavior(self, behavior):
        self._behavior = int(behavior)

    def getSystemBarsBehavior(self):
        return getattr(self, '_behavior', 0)


@java_interface('android.view.View$OnApplyWindowInsetsListener')
class OnApplyWindowInsetsListener(JavaObject):
    def onApplyWindowInsets(self, view, insets):
        return insets


from onegram.emulation.android_view import View as _View
_View.OnApplyWindowInsetsListener = OnApplyWindowInsetsListener
