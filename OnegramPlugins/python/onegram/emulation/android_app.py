import ctypes
import os
import sys
import weakref

from onegram import jvm, lifecycle, scope, sink
from onegram.emulation import java_lang
from onegram.emulation.android_content import AndroidException, Context, ContextWrapper, Intent
from onegram.emulation.android_os import Parcelable
from onegram.jvm import JavaObject, java_class, java_interface

_activities = weakref.WeakSet()


def _call(listener, method, *arguments):
    if listener is None:
        return None
    handler = getattr(listener, method, None)
    if handler is not None and not isinstance(listener, type):
        return handler(*arguments)
    if callable(listener):
        return listener(*arguments)
    raise jvm.require_class('java.lang.ClassCastException')._python_class('%r does not implement %s' % (listener, method))


def _system_memory():
    if sys.platform.startswith('linux'):
        values = {}
        with open('/proc/meminfo', encoding='ascii') as stream:
            for line in stream:
                name, separator, value = line.partition(':')
                if separator:
                    values[name] = int(value.split()[0]) * 1024
        total = values['MemTotal']
        available = values['MemAvailable']
    elif sys.platform == 'darwin':
        library = ctypes.CDLL(None, use_errno=True)
        library.sysctlbyname.argtypes = (ctypes.c_char_p, ctypes.c_void_p, ctypes.POINTER(ctypes.c_size_t), ctypes.c_void_p, ctypes.c_size_t)
        library.sysctlbyname.restype = ctypes.c_int
        total_value = ctypes.c_uint64()
        total_size = ctypes.c_size_t(ctypes.sizeof(total_value))
        if library.sysctlbyname(b'hw.memsize', ctypes.byref(total_value), ctypes.byref(total_size), None, 0) != 0:
            error = ctypes.get_errno()
            raise OSError(error, os.strerror(error))
        library.mach_host_self.restype = ctypes.c_uint
        library.host_statistics.argtypes = (ctypes.c_uint, ctypes.c_int, ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_uint))
        library.host_statistics.restype = ctypes.c_int
        statistics = (ctypes.c_int * 15)()
        count = ctypes.c_uint(len(statistics))
        status = library.host_statistics(library.mach_host_self(), 2, statistics, ctypes.byref(count))
        if status != 0 or count.value < 3:
            raise OSError('Unable to read host VM statistics: kern_return_t %d' % status)
        total = total_value.value
        available = (statistics[0] + statistics[2]) * os.sysconf('SC_PAGE_SIZE')
    else:
        raise OSError('System memory statistics are unavailable on %s' % sys.platform)
    if total <= 0 or available < 0:
        raise OSError('Invalid system memory statistics')
    return int(total), int(min(total, available))


@java_class('android.app.ActivityManager')
class ActivityManager(JavaObject):
    @java_class('android.app.ActivityManager$MemoryInfo')
    class MemoryInfo(JavaObject):
        __java_instance_fields__ = {'totalMem': 'long', 'availMem': 'long'}

        def __init__(self):
            self.totalMem = 0
            self.availMem = 0

    def getMemoryInfo(self, info):
        if not isinstance(info, ActivityManager.MemoryInfo):
            raise jvm.require_class('java.lang.IllegalArgumentException')._python_class('Expected ActivityManager.MemoryInfo')
        info.totalMem, info.availMem = _system_memory()


@java_class('android.app.Application')
class Application(ContextWrapper):
    @java_interface('android.app.Application$ActivityLifecycleCallbacks')
    class ActivityLifecycleCallbacks(JavaObject):
        def onActivityCreated(self, activity, state):
            pass

        def onActivityStarted(self, activity):
            pass

        def onActivityResumed(self, activity):
            pass

        def onActivityPaused(self, activity):
            pass

        def onActivityStopped(self, activity):
            pass

        def onActivitySaveInstanceState(self, activity, state):
            pass

        def onActivityDestroyed(self, activity):
            pass

    def __init__(self):
        ContextWrapper.__init__(self, None)
        self._callbacks = []
        self._component_callbacks = []

    def registerComponentCallbacks(self, callback):
        self._component_callbacks.append((callback, scope.capture()))

    def unregisterComponentCallbacks(self, callback):
        self._component_callbacks = [entry for entry in self._component_callbacks if entry[0] is not callback]

    def release_component_callbacks(self, record):
        self._component_callbacks = [entry for entry in self._component_callbacks if not lifecycle.owned_by(entry[1], record)]

    def dispatch_trim_memory(self, level, low_memory):
        from onegram.emulation.android_content import ComponentCallbacks2
        for callback, owner in list(self._component_callbacks):
            try:
                if isinstance(callback, ComponentCallbacks2):
                    owner.copy().run(callback.onTrimMemory, level)
                if low_memory:
                    owner.copy().run(callback.onLowMemory)
            except Exception:
                sink.report_exception('ComponentCallbacks')
        if low_memory:
            self.onLowMemory()
        self.onTrimMemory(level)

    def getApplicationContext(self):
        return self

    def registerActivityLifecycleCallbacks(self, callbacks):
        self._callbacks.append(callbacks)

    def unregisterActivityLifecycleCallbacks(self, callbacks):
        if callbacks in self._callbacks:
            self._callbacks.remove(callbacks)

    def dispatch_lifecycle(self, method, activity, *arguments):
        for callbacks in list(self._callbacks):
            try:
                _call(callbacks, method, activity, *arguments)
            except Exception:
                sink.report_exception('Activity lifecycle callback')

    def onCreate(self):
        pass

    def onTerminate(self):
        pass

    def onLowMemory(self):
        pass

    def onTrimMemory(self, level):
        pass


@java_class('android.app.ActivityThread')
class ActivityThread(JavaObject):
    @staticmethod
    def currentApplication():
        from onegram.emulation import telegram_core
        return telegram_core.application_context()

    @staticmethod
    def currentActivityThread():
        return ActivityThread()

    @staticmethod
    def currentPackageName():
        return ActivityThread.currentApplication().getPackageName()

    @staticmethod
    def currentProcessName():
        return ActivityThread.currentPackageName()

    def getApplication(self):
        return ActivityThread.currentApplication()


@java_class('android.view.Window')
class Window(JavaObject):
    FEATURE_NO_TITLE = 1
    ID_ANDROID_CONTENT = 16908290

    @java_interface('android.view.Window$Callback')
    class Callback(JavaObject):
        pass

    def __init__(self, owner):
        self._owner = weakref.ref(owner)
        self._attributes = None
        self._flags = 0
        self._soft_input_mode = 0
        self._background = None
        self._status_bar_color = 0
        self._navigation_bar_color = 0
        self._navigation_bar_divider_color = 0
        self._status_bar_contrast_enforced = False
        self._navigation_bar_contrast_enforced = True

    def getDecorView(self):
        owner = self._owner()
        return owner.get_decor_view() if owner is not None else None

    def peekDecorView(self):
        return self.getDecorView()

    def getAttributes(self):
        if self._attributes is None:
            from onegram.emulation.android_view_extra import WindowManager
            self._attributes = WindowManager.LayoutParams()
        return self._attributes

    def setAttributes(self, attributes):
        self._attributes = attributes
        owner = self._owner()
        if owner is not None and hasattr(owner, 'window_attributes_changed'):
            owner.window_attributes_changed()

    def addFlags(self, flags):
        self.setFlags(self._flags | int(flags), int(flags))

    def clearFlags(self, flags):
        self.setFlags(self._flags & ~int(flags), int(flags))

    def setFlags(self, flags, mask):
        from onegram.native import native_views
        from onegram.emulation.android_view_extra import WindowManager
        previous = self._flags
        self._flags = (self._flags & ~int(mask)) | (int(flags) & int(mask))
        keep = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
        if (previous ^ self._flags) & keep:
            native_views.keep_screen_on(bool(self._flags & keep))

    def getFlags(self):
        return self._flags

    def setSoftInputMode(self, mode):
        self._soft_input_mode = int(mode)
        attributes = self.getAttributes()
        attributes.softInputMode = self._soft_input_mode
        owner = self._owner()
        if owner is not None and hasattr(owner, 'soft_input_mode_changed'):
            owner.soft_input_mode_changed()

    def getSoftInputMode(self):
        return self._soft_input_mode

    def setBackgroundDrawable(self, drawable):
        self._background = drawable
        owner = self._owner()
        if owner is not None and hasattr(owner, 'window_background_changed'):
            owner.window_background_changed(drawable)

    def setBackgroundDrawableResource(self, identifier):
        from onegram.emulation import android_resources
        self.setBackgroundDrawable(android_resources.drawable(identifier))

    def setStatusBarColor(self, color):
        self._status_bar_color = int(color)

    def getStatusBarColor(self):
        return self._status_bar_color

    def setNavigationBarColor(self, color):
        self._navigation_bar_color = int(color)

    def getNavigationBarColor(self):
        return self._navigation_bar_color

    def setNavigationBarDividerColor(self, color):
        self._navigation_bar_divider_color = int(color)

    def getNavigationBarDividerColor(self):
        return self._navigation_bar_divider_color

    def setStatusBarContrastEnforced(self, enforce):
        self._status_bar_contrast_enforced = bool(enforce)

    def isStatusBarContrastEnforced(self):
        return self._status_bar_contrast_enforced

    def setNavigationBarContrastEnforced(self, enforce):
        self._navigation_bar_contrast_enforced = bool(enforce)

    def isNavigationBarContrastEnforced(self):
        return self._navigation_bar_contrast_enforced

    def setLayout(self, width, height):
        attributes = self.getAttributes()
        attributes.width = int(width)
        attributes.height = int(height)
        self.setAttributes(attributes)

    def setGravity(self, gravity):
        attributes = self.getAttributes()
        attributes.gravity = int(gravity)
        self.setAttributes(attributes)

    def setDimAmount(self, amount):
        attributes = self.getAttributes()
        attributes.dimAmount = float(amount)
        self.setAttributes(attributes)

    def setWindowAnimations(self, resource):
        attributes = self.getAttributes()
        attributes.windowAnimations = int(resource)

    def requestFeature(self, feature):
        return True

    def getContext(self):
        owner = self._owner()
        return owner.getContext() if owner is not None and hasattr(owner, 'getContext') else owner

    def getWindowManager(self):
        from onegram.emulation.android_view_extra import WindowManager
        return WindowManager()

    def getInsetsController(self):
        from onegram.emulation.android_view_extra import WindowInsetsController
        return WindowInsetsController()

    def setDecorFitsSystemWindows(self, value):
        self._fits_system_windows = bool(value)

    def findViewById(self, identifier):
        decor = self.getDecorView()
        return decor.findViewById(identifier) if decor is not None else None


@java_class('android.app.Activity')
class Activity(ContextWrapper):
    RESULT_OK = -1
    RESULT_CANCELED = 0
    RESULT_FIRST_USER = 1

    def __init__(self, base=None):
        ContextWrapper.__init__(self, base)
        self._window = Window(self)
        self._finishing = False
        self._destroyed = False
        self._changing = False
        self._orientation = -1
        self._intent = Intent(Intent.ACTION_MAIN)
        self._lifecycle = 'created'
        _activities.add(self)

    def onCreate(self, state):
        pass

    def onStart(self):
        pass

    def onResume(self):
        pass

    def onPause(self):
        pass

    def onStop(self):
        pass

    def onDestroy(self):
        pass

    _TRANSITIONS = {
        'start': (('onStart', 'onActivityStarted'), 'started'),
        'resume': (('onResume', 'onActivityResumed'), 'resumed'),
        'pause': (('onPause', 'onActivityPaused'), 'paused'),
        'stop': (('onStop', 'onActivityStopped'), 'stopped'),
        'destroy': (('onDestroy', 'onActivityDestroyed'), 'destroyed'),
    }

    def dispatch_lifecycle(self, step, state=None):
        application = self.getApplication()
        if step == 'create':
            self.onCreate(state)
            application.dispatch_lifecycle('onActivityCreated', self, state)
            self._lifecycle = 'created'
            self._destroyed = False
            return
        (own, callback), result = Activity._TRANSITIONS[step]
        getattr(self, own)()
        application.dispatch_lifecycle(callback, self)
        self._lifecycle = result
        if step == 'destroy':
            self._destroyed = True

    def lifecycle_state(self):
        return self._lifecycle

    def get_decor_view(self):
        from onegram.emulation import telegram_ui
        return telegram_ui.decor_view()

    def getWindow(self):
        return self._window

    def getWindowManager(self):
        return self._window.getWindowManager()

    def getApplication(self):
        from onegram.emulation import telegram_core
        return telegram_core.application_context()

    def getIntent(self):
        return self._intent

    def setIntent(self, intent):
        self._intent = intent

    def runOnUiThread(self, runnable):
        from onegram.native import native_views
        if native_views.on_main() or not native_views.available():
            _call(runnable, 'run')
        else:
            native_views.post(lambda: _call(runnable, 'run'))

    def findViewById(self, identifier):
        decor = self.get_decor_view()
        return decor.findViewById(identifier) if decor is not None else None

    def getLayoutInflater(self):
        from onegram.emulation.android_view_extra import LayoutInflater
        return LayoutInflater(self)

    def getCurrentFocus(self):
        from onegram.native import native_views
        return native_views.focused_view()

    def isFinishing(self):
        return self._finishing

    def isDestroyed(self):
        return self._destroyed

    def isChangingConfigurations(self):
        return self._changing

    def isInMultiWindowMode(self):
        return False

    def isInPictureInPictureMode(self):
        return False

    def finish(self):
        self._finishing = True

    def onBackPressed(self):
        from onegram.emulation import telegram_ui
        telegram_ui.navigate_back()

    def startActivityForResult(self, intent, request_code, options=None):
        from onegram.emulation import android_content
        android_content.start_activity(intent, self)

    def requestPermissions(self, permissions, request_code):
        from onegram.emulation import android_permissions
        android_permissions.request(permissions, lambda names, results: self.onRequestPermissionsResult(int(request_code), names, results))

    def onRequestPermissionsResult(self, request_code, permissions, results):
        pass

    def shouldShowRequestPermissionRationale(self, permission):
        from onegram.emulation import android_permissions
        return android_permissions.should_show_rationale(permission)

    def setRequestedOrientation(self, orientation):
        from onegram.native import native_views
        self._orientation = int(orientation)
        native_views.lock_orientation(self._orientation not in (-1, 2, 4, 10, 13))

    def getRequestedOrientation(self):
        return self._orientation

    def getSystemService(self, name):
        if name == Context.WINDOW_SERVICE:
            return self.getWindowManager()
        return ContextWrapper.getSystemService(self, name)

    def getResources(self):
        return ContextWrapper.getResources(self)

    def getComponentName(self):
        from onegram.emulation.android_content import ComponentName
        return ComponentName(self.getPackageName(), type(self).__javaname__)

    def getLocalClassName(self):
        return type(self).__name__

    def setTitle(self, title):
        self._title = title

    def getTitle(self):
        return getattr(self, '_title', None)

    def recreate(self):
        from onegram.native import native_views
        if native_views.available() and not native_views.on_main():
            native_views.post(self.recreate)
            return
        self._changing = True
        try:
            resumed = self._lifecycle == 'resumed'
            if resumed:
                self.dispatch_lifecycle('pause')
            if self._lifecycle in ('paused', 'started', 'created'):
                self.dispatch_lifecycle('stop')
            self.dispatch_lifecycle('destroy')
            self.dispatch_lifecycle('create')
            self._recreate_content()
            self.dispatch_lifecycle('start')
            if resumed:
                self.dispatch_lifecycle('resume')
        finally:
            self._changing = False

    def _recreate_content(self):
        from onegram.emulation import telegram_ui
        telegram_ui.rebuild_fragments()

    def moveTaskToBack(self, non_root):
        return False


def activities():
    return list(_activities)


def current_activity():
    from onegram.emulation import telegram_ui
    return telegram_ui.launch_activity()


def find_activity(context):
    current = context
    while current is not None:
        if isinstance(current, Activity):
            return current
        current = getattr(current, '_base', None)
    return current_activity()


@java_interface('android.content.DialogInterface')
class DialogInterface(JavaObject):
    BUTTON_POSITIVE = -1
    BUTTON_NEGATIVE = -2
    BUTTON_NEUTRAL = -3

    @java_interface('android.content.DialogInterface$OnClickListener')
    class OnClickListener(JavaObject):
        def onClick(self, dialog, which):
            pass

    @java_interface('android.content.DialogInterface$OnDismissListener')
    class OnDismissListener(JavaObject):
        def onDismiss(self, dialog):
            pass

    @java_interface('android.content.DialogInterface$OnCancelListener')
    class OnCancelListener(JavaObject):
        def onCancel(self, dialog):
            pass

    @java_interface('android.content.DialogInterface$OnShowListener')
    class OnShowListener(JavaObject):
        def onShow(self, dialog):
            pass

    @java_interface('android.content.DialogInterface$OnKeyListener')
    class OnKeyListener(JavaObject):
        def onKey(self, dialog, code, event):
            return False

    @java_interface('android.content.DialogInterface$OnMultiChoiceClickListener')
    class OnMultiChoiceClickListener(JavaObject):
        def onClick(self, dialog, which, checked):
            pass

    def dismiss(self):
        pass

    def cancel(self):
        pass


@java_class('android.app.Dialog')
class Dialog(DialogInterface):
    def __init__(self, context=None, theme=0, *arguments):
        self._context = context
        self._content = None
        self._window = Window(self)
        self._cancelable = True
        self._cancel_outside = True
        self._showing = False
        self._overlay = None
        self._frame = None
        self._dismiss_listener = None
        self._cancel_listener = None
        self._show_listener = None
        self._key_listener = None
        self._owner_activity = None

    def getContext(self):
        return self._context

    def getWindow(self):
        return self._window

    def get_decor_view(self):
        return self._frame.root if self._frame is not None else self._content

    def setContentView(self, view, params=None):
        if isinstance(view, int):
            from onegram.emulation.android_view_extra import LayoutInflater
            view = LayoutInflater(self._context).inflate(view, None)
        if params is not None:
            view.setLayoutParams(params)
        self._content = view

    def addContentView(self, view, params):
        from onegram.emulation.android_widget import FrameLayout
        if self._content is None:
            self._content = FrameLayout(self._context)
        self._content.addView(view, params)

    def findViewById(self, identifier):
        return self._content.findViewById(identifier) if self._content is not None else None

    def requireViewById(self, identifier):
        view = self.findViewById(identifier)
        if view is None:
            raise jvm.require_class('java.lang.IllegalArgumentException')._python_class('ID does not reference a View inside this Dialog')
        return view

    def setTitle(self, title):
        self._title = title

    def setCancelable(self, value):
        self._cancelable = bool(value)

    def isCancelable(self):
        return self._cancelable

    def setCanceledOnTouchOutside(self, value):
        self._cancel_outside = bool(value)
        if value:
            self._cancelable = True

    def setOnDismissListener(self, listener):
        self._dismiss_listener = listener

    def setOnCancelListener(self, listener):
        self._cancel_listener = listener

    def setOnShowListener(self, listener):
        self._show_listener = listener

    def setOnKeyListener(self, listener):
        self._key_listener = listener

    def setOwnerActivity(self, activity):
        self._owner_activity = activity

    def getOwnerActivity(self):
        return self._owner_activity

    def isShowing(self):
        return self._showing

    def onCreate(self, state):
        pass

    def onStart(self):
        pass

    def onStop(self):
        pass

    def _gravity(self):
        from onegram.emulation.android_view import Gravity
        attributes = self._window._attributes
        gravity = getattr(attributes, 'gravity', 0) if attributes is not None else 0
        return gravity or Gravity.CENTER

    def _dim(self):
        attributes = self._window._attributes
        value = getattr(attributes, 'dimAmount', None) if attributes is not None else None
        return 0.5 if value is None or value < 0 else float(value)

    def window_attributes_changed(self):
        if self._frame is None:
            return
        attributes = self._window._attributes
        params = self._content.getLayoutParams()
        if attributes is not None and params is not None:
            if attributes.width:
                params.width = attributes.width
            if attributes.height:
                params.height = attributes.height
            params.gravity = self._gravity()
            self._content.setLayoutParams(params)

    def window_background_changed(self, drawable):
        if self._content is not None and drawable is not None:
            self._content.setBackground(drawable)

    def show(self):
        from onegram.emulation import android_window
        from onegram.native import native_views
        if self._showing:
            return
        if native_views.available() and not native_views.on_main():
            native_views.post(self.show)
            return
        if not getattr(self, '_created', False):
            self._created = True
            self.onCreate(None)
        if self._content is None:
            raise jvm.require_class('java.lang.IllegalStateException')._python_class('Dialog has no content view')
        attributes = self._window._attributes
        if attributes is not None and self._content.getLayoutParams() is None:
            from onegram.emulation.android_widget import FrameLayout
            self._content.setLayoutParams(FrameLayout.LayoutParams(attributes.width or -2, attributes.height or -2))
        self._frame = android_window.DialogFrame(self._content, self._gravity(), self._dim(), lambda: self._cancelable and self._cancel_outside, self.cancel)
        self._overlay = android_window.Overlay(self._frame.root, self._back_pressed, 10, self._window.getSoftInputMode)
        self._showing = True
        self._overlay.show()
        self.onStart()
        self.animate_in(self._frame.root, self._content)
        if self._show_listener is not None:
            _call(self._show_listener, 'onShow', self)

    def animate_in(self, frame, content):
        frame.setAlpha(0.0)
        frame.animate().alpha(1.0).setDuration(180).start()

    def animate_out(self, frame, content, finish):
        frame.animate().alpha(0.0).setDuration(150).withEndAction(finish).start()

    def _back_pressed(self):
        if self._key_listener is not None:
            from onegram.emulation.android_view import KeyEvent
            if _call(self._key_listener, 'onKey', self, KeyEvent.KEYCODE_BACK, KeyEvent(KeyEvent.ACTION_UP, KeyEvent.KEYCODE_BACK)):
                return
        self.onBackPressed()

    def onBackPressed(self):
        if self._cancelable:
            self.cancel()

    def cancel(self):
        if not self._showing:
            return
        if self._cancel_listener is not None:
            _call(self._cancel_listener, 'onCancel', self)
        self.dismiss()

    def dismiss(self):
        from onegram.native import native_views
        if not self._showing:
            return
        if native_views.available() and not native_views.on_main():
            native_views.post(self.dismiss)
            return
        self._showing = False
        overlay = self._overlay
        frame = self._frame
        self._overlay = None

        def finish():
            if overlay is not None:
                overlay.dismiss()
            if frame is not None and self._content is not None and self._content.getParent() is frame.root:
                frame.root.removeView(self._content)
            self._frame = None
            self.onStop()
            if self._dismiss_listener is not None:
                _call(self._dismiss_listener, 'onDismiss', self)
        if frame is not None and native_views.available():
            self.animate_out(frame.root, self._content, finish)
        else:
            finish()

    def hide(self):
        if self._frame is not None:
            from onegram.emulation.android_view import View
            self._frame.root.setVisibility(View.GONE)

    def create(self):
        if not getattr(self, '_created', False):
            self._created = True
            self.onCreate(None)

    def getLayoutInflater(self):
        from onegram.emulation.android_view_extra import LayoutInflater
        return LayoutInflater(self._context)


@java_class('android.app.AlertDialog')
class AndroidAlertDialog(Dialog):
    THEME_DEVICE_DEFAULT_DARK = 4
    THEME_DEVICE_DEFAULT_LIGHT = 5

    @java_class('android.app.AlertDialog$Builder')
    class Builder(JavaObject):
        def __init__(self, context, theme=0):
            from onegram.emulation import telegram_alert
            self._builder = telegram_alert.AlertDialog.Builder(context)
            self._context = context

        def __getattr__(self, name):
            target = getattr(self._builder, name)
            if not callable(target):
                return target

            def call(*arguments):
                result = target(*arguments)
                return self if result is self._builder else result
            return call

        def setItems(self, items, listener):
            if isinstance(items, int):
                from onegram.emulation import android_resources
                items = android_resources.string_array(items)
            self._builder.setItems(list(items), listener)
            return self

        def setSingleChoiceItems(self, items, checked, listener):
            self._builder.setSingleChoiceItems(list(items), int(checked), listener)
            return self

        def setMultiChoiceItems(self, items, checked, listener):
            self._builder.setMultiChoiceItems(list(items), checked, listener)
            return self

        def setIcon(self, icon):
            return self

        def getContext(self):
            return self._context


@java_class('android.app.ProgressDialog')
class ProgressDialog(Dialog):
    STYLE_SPINNER = 0
    STYLE_HORIZONTAL = 1

    def __init__(self, context, theme=0):
        Dialog.__init__(self, context)
        self._style = ProgressDialog.STYLE_SPINNER
        self._message = None
        self._progress = 0
        self._alert = None

    def setProgressStyle(self, style):
        self._style = int(style)

    def setMessage(self, message):
        self._message = message
        if self._alert is not None:
            self._alert.setMessage(message)

    def setProgress(self, value):
        self._progress = int(value)
        if self._alert is not None:
            self._alert.setProgress(value)

    def getProgress(self):
        return self._progress

    def setIndeterminate(self, value):
        self._style = ProgressDialog.STYLE_SPINNER if value else ProgressDialog.STYLE_HORIZONTAL

    def setMax(self, value):
        self._max = int(value)

    def _show(self):
        from onegram.emulation import telegram_alert
        kind = telegram_alert.AlertDialog.ALERT_TYPE_LOADING if self._style == ProgressDialog.STYLE_HORIZONTAL else telegram_alert.AlertDialog.ALERT_TYPE_SPINNER
        self._alert = telegram_alert.AlertDialog(self._context, kind)
        if self._message is not None:
            self._alert.setMessage(self._message)
        self._alert.setCancelable(self._cancelable)
        if self._dismiss_listener is not None:
            self._alert.setOnDismissListener(lambda dialog: _call(self._dismiss_listener, 'onDismiss', self))
        self._alert.show()
        self._showing = True

    def dismiss(self):
        if self._alert is not None:
            self._alert.dismiss()
        self._showing = False

    @staticmethod
    def _show_static(context, title, message, indeterminate=True, cancelable=False, listener=None):
        dialog = ProgressDialog(context)
        dialog.setTitle(title)
        dialog.setMessage(message)
        dialog.setIndeterminate(indeterminate)
        dialog.setCancelable(cancelable)
        if listener is not None:
            dialog.setOnCancelListener(listener)
        dialog._show()
        return dialog


class _InstanceOrStatic(object):
    def __init__(self, instance_method, static_method):
        self._instance = instance_method
        self._static = static_method

    def __get__(self, instance, owner):
        if instance is None:
            return self._static
        return self._instance.__get__(instance, owner)


ProgressDialog.show = _InstanceOrStatic(ProgressDialog._show, ProgressDialog._show_static)


@java_class('android.app.PendingIntent')
class PendingIntent(Parcelable):
    FLAG_ONE_SHOT = 1 << 30
    FLAG_NO_CREATE = 1 << 29
    FLAG_CANCEL_CURRENT = 1 << 28
    FLAG_UPDATE_CURRENT = 1 << 27
    FLAG_IMMUTABLE = 1 << 26
    FLAG_MUTABLE = 1 << 25
    FLAG_ALLOW_UNSAFE_IMPLICIT_INTENT = 1 << 24

    @java_class('android.app.PendingIntent$CanceledException')
    class CanceledException(AndroidException):
        java_name = 'android.app.PendingIntent$CanceledException'

    @java_interface('android.app.PendingIntent$OnFinished')
    class OnFinished(JavaObject):
        def onSendFinished(self, pending_intent, intent, result_code, result_data, result_extras):
            raise java_lang.AbstractMethodError('onSendFinished')

    def __init__(self, context, request_code, intent, flags, kind):
        self._context = context
        self._intent = intent
        self._kind = kind
        self._request = int(request_code)
        self._flags = int(flags)

    @staticmethod
    def getActivity(context, request_code, intent, flags, *arguments):
        return PendingIntent(context, request_code, intent, flags, 'activity')

    @staticmethod
    def getBroadcast(context, request_code, intent, flags):
        return PendingIntent(context, request_code, intent, flags, 'broadcast')

    @staticmethod
    def getService(context, request_code, intent, flags):
        return PendingIntent(context, request_code, intent, flags, 'service')

    def send(self, *arguments):
        count = len(arguments)
        intent = finished = handler = None
        if count == 3 and not isinstance(arguments[0], int):
            intent = arguments[2]
        elif count == 3:
            finished, handler = arguments[1], arguments[2]
        elif count >= 5:
            intent, finished, handler = arguments[2], arguments[3], arguments[4]
        kind = self._kind
        if kind is None:
            raise PendingIntent.CanceledException()
        final = Intent(self._intent)
        if intent is not None and not self._flags & PendingIntent.FLAG_IMMUTABLE:
            final.fillIn(intent, self._flags)
        if self._flags & PendingIntent.FLAG_ONE_SHOT:
            self._kind = None
        from onegram.emulation import android_content
        if kind == 'broadcast':
            android_content.send_broadcast(self._context, final)
        elif kind == 'activity':
            android_content.start_activity(final, self._context)
        if finished is not None:
            delivered = Intent(final)

            def deliver():
                finished.onSendFinished(self, delivered, 0, None, None)
            if handler is None:
                deliver()
            else:
                handler.post(deliver)

    def getIntentSender(self):
        from onegram.emulation.android_content import IntentSender
        return IntentSender(self)

    def getCreatorPackage(self):
        return self._context.getPackageName()

    def getCreatorUid(self):
        from onegram.emulation.android_os import Process
        return Process.myUid()

    def isImmutable(self):
        return bool(self._flags & PendingIntent.FLAG_IMMUTABLE)

    def isActivity(self):
        return self._kind == 'activity'

    def isBroadcast(self):
        return self._kind == 'broadcast'

    def isService(self):
        return self._kind == 'service'

    def getIntent(self):
        return self._intent

    def cancel(self):
        self._kind = None

    def describeContents(self):
        return 0


_APP_EVENT_STEPS = {'START': ('start', 'resume'), 'RESUME': ('start', 'resume'), 'PAUSE': ('pause', 'stop'), 'STOP': ('destroy',)}


@lifecycle.on_release
def _release_component_callbacks(record):
    from onegram.emulation import telegram_core
    telegram_core.application_context().release_component_callbacks(record)


def dispatch_app_event(name):
    from onegram.emulation import telegram_core
    from onegram.emulation.android_content import ComponentCallbacks2
    name = str(name)
    if name == 'LOW_MEMORY':
        telegram_core.application_context().dispatch_trim_memory(ComponentCallbacks2.TRIM_MEMORY_COMPLETE, True)
        return
    steps = _APP_EVENT_STEPS.get(name)
    if steps is None:
        return
    for activity in activities():
        for step in steps:
            if step == 'start' and activity.lifecycle_state() in ('started', 'resumed'):
                continue
            if step == 'resume' and activity.lifecycle_state() == 'resumed':
                continue
            if step == 'pause' and activity.lifecycle_state() in ('paused', 'stopped', 'destroyed'):
                continue
            if step == 'stop' and activity.lifecycle_state() in ('stopped', 'destroyed'):
                continue
            if step == 'destroy' and activity.lifecycle_state() == 'destroyed':
                continue
            try:
                activity.dispatch_lifecycle(step)
            except Exception:
                sink.report_exception('Activity lifecycle %s' % step)
    if name == 'PAUSE':
        telegram_core.application_context().dispatch_trim_memory(ComponentCallbacks2.TRIM_MEMORY_UI_HIDDEN, False)
