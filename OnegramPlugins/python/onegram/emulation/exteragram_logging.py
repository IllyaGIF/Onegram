import datetime
import threading
import traceback

from onegram import sink
from onegram.jvm import JavaObject, java_class, signature, variants


@java_class('com.exteragram.messenger.utils.AppUtils')
class AppUtils(JavaObject):
    _logging = threading.local()

    @signature('java.lang.String', returns='void')
    def _log_message(message):
        AppUtils.logInternal(message, None, 5)

    @signature('java.lang.String', 'java.lang.Throwable', returns='void')
    def _log_message_error(message, throwable):
        AppUtils.logInternal(message, throwable, 5)

    @signature('java.lang.Throwable', returns='void')
    def _log_error(throwable):
        message = throwable.getMessage() if throwable is not None and hasattr(throwable, 'getMessage') else str(throwable)
        AppUtils.logInternal(message, throwable, 5)

    log = staticmethod(variants(_log_message, _log_message_error, _log_error))

    @staticmethod
    @signature('java.lang.String', returns='void')
    def logPlugin(message):
        if getattr(AppUtils._logging, 'active', False):
            return
        AppUtils._logging.active = True
        try:
            AppUtils.logInternal(message, None, 0)
        finally:
            AppUtils._logging.active = False

    @staticmethod
    @signature('java.lang.String', 'java.lang.Throwable', 'int', returns='void')
    def logInternal(message, throwable, depth):
        if int(depth) <= 0:
            return
        priority = 6 if throwable is not None else 3
        sink.write(priority, 'exteragram', '' if message is None else str(message))
        if throwable is not None:
            sink.write(priority, 'exteragram', AppUtils.stackTraceToString(throwable))

    @staticmethod
    @signature('java.lang.String', 'java.lang.String', returns='int')
    def compareVersionValues(left, right):
        first = [int(item) for item in str(left).split('.')]
        second = [int(item) for item in str(right).split('.')]
        for index in range(max(len(first), len(second))):
            a = first[index] if index < len(first) else 0
            b = second[index] if index < len(second) else 0
            if a != b:
                return 1 if a > b else -1
        return 0

    @signature('java.lang.String', 'int', 'int', returns='boolean')
    def _compare_int(operator, left, right):
        difference = (int(left) > int(right)) - (int(left) < int(right))
        return AppUtils._apply_operator(operator, difference)

    @signature('java.lang.String', 'java.lang.String', 'java.lang.String', returns='boolean')
    def _compare_string(operator, left, right):
        return AppUtils._apply_operator(operator, AppUtils.compareVersionValues(left, right))

    compareVersions = staticmethod(variants(_compare_int, _compare_string))

    @staticmethod
    def _apply_operator(operator, comparison):
        return {'<': comparison < 0, '>': comparison > 0, '<=': comparison <= 0,
                '==': comparison == 0, '>=': comparison >= 0}.get(str(operator), False)

    @staticmethod
    @signature('java.lang.Runnable', returns='void')
    def ensureRunningOnUi(runnable):
        from onegram.native import native_views
        from onegram.emulation.android_app import _call

        def invoke():
            _call(runnable, 'run')

        if native_views.on_main():
            invoke()
        else:
            native_views.post(invoke)

    @staticmethod
    @signature(returns='int')
    def getNotificationColor():
        from onegram.emulation.telegram_messenger import AndroidUtilities
        from onegram.emulation.telegram_theme import Theme
        color = int(Theme.getColor(Theme.key_actionBarDefault)) | 0xff000000
        brightness = AndroidUtilities.computePerceivedBrightness(color)
        if brightness >= 0.721 or brightness <= 0.279:
            return int(Theme.getColor(Theme.key_windowBackgroundWhiteBlueHeader)) | 0xff000000
        return color

    @staticmethod
    @signature(returns='int')
    def getSwipeVelocity():
        from onegram.emulation.telegram_messenger import AndroidUtilities
        size = AndroidUtilities.displaySize
        return 1250 if size.x > size.y else 850

    @staticmethod
    @signature(returns='boolean')
    def isWinter():
        return datetime.datetime.now().month in (12, 1, 2)

    @staticmethod
    @signature(returns='java.lang.String')
    def getVersionText():
        from onegram.native import native_views
        if not native_views.available():
            from onegram.emulation.java_lang import UnsupportedOperationException
            raise UnsupportedOperationException('The application bundle version is unavailable outside an iOS host')
        from onegram import objc
        bundle = objc.ObjCClass('NSBundle').send('mainBundle')
        info = bundle.send('infoDictionary')
        version = objc.to_python(info.send('objectForKey:', objc.ns_string('CFBundleShortVersionString')))
        build = objc.to_python(info.send('objectForKey:', objc.ns_string('CFBundleVersion')))
        return 'Onegram %s (%s)' % (version or '', build or '')

    @staticmethod
    @signature(returns='boolean')
    def isAppModified():
        from onegram.emulation.java_lang import UnsupportedOperationException
        raise UnsupportedOperationException('Android APK signature verification is not available on iOS')

    @staticmethod
    @signature('java.lang.Object', returns='void')
    def printObjectDetails(value):
        if value is not None:
            AppUtils.logInternal('%s: %s' % (value.getClass().getName() if hasattr(value, 'getClass') else type(value).__name__,
                                              AppUtils.getGson().toJson(value)), None, 6)

    @staticmethod
    @signature(returns='com.google.gson.Gson')
    def getGson():
        from onegram.emulation.java_gson import Gson
        return Gson.instance()

    @staticmethod
    def _field(clazz, name):
        while clazz is not None:
            try:
                field = clazz.getDeclaredField(name)
                field.setAccessible(True)
                return field
            except Exception:
                clazz = clazz.getSuperclass() if hasattr(clazz, 'getSuperclass') else None
        return None

    @staticmethod
    @signature('java.lang.Object', 'java.lang.String', returns='java.lang.Object')
    def getPrivateField(value, name):
        if value is None:
            return None
        clazz = value.getClass() if hasattr(value, 'getClass') else None
        field = AppUtils._field(clazz, name)
        return field.get(value) if field is not None else None

    @staticmethod
    @signature('java.lang.Class', 'java.lang.String', returns='java.lang.Object')
    def getPrivateStaticField(clazz, name):
        if clazz is None:
            return None
        field = AppUtils._field(clazz, name)
        return field.get(None) if field is not None else None

    @staticmethod
    @signature('java.lang.Object', 'java.lang.String', 'java.lang.Object', returns='void')
    def setPrivateField(value, name, replacement):
        if value is None:
            return
        clazz = value.getClass() if hasattr(value, 'getClass') else None
        field = AppUtils._field(clazz, name)
        if field is not None:
            field.set(value, replacement)

    @staticmethod
    @signature('java.lang.Class', 'java.lang.String', 'java.lang.Object', returns='void')
    def setPrivateStaticField(clazz, name, replacement):
        if clazz is None:
            return
        field = AppUtils._field(clazz, name)
        if field is not None:
            field.set(None, replacement)

    @staticmethod
    @signature('java.lang.Throwable', returns='java.lang.String')
    def stackTraceToString(throwable):
        if throwable is None:
            return ''
        if isinstance(throwable, BaseException):
            return ''.join(traceback.format_exception(type(throwable), throwable, throwable.__traceback__))
        if hasattr(throwable, 'getStackTrace'):
            return '%s\n%s' % (throwable, '\n'.join('  at %s' % line for line in throwable.getStackTrace()))
        return str(throwable)
