from onegram.jvm import JavaObject, java_class


@java_class('com.exteragram.messenger.plugins.PluginsConstants$Xposed')
class _XposedConstants(JavaObject):
    BEFORE_HOOKED_METHOD = 'before_hooked_method'
    AFTER_HOOKED_METHOD = 'after_hooked_method'
    REPLACE_HOOKED_METHOD = 'replace_hooked_method'
    HOOK_FILTERS = '__hook_filters__'


@java_class('com.exteragram.messenger.plugins.PluginsConstants')
class PluginsConstants(JavaObject):
    PYTHON = 'python'
    ON_APP_EVENT = 'on_app_event'
    APP_START = 'START'
    APP_STOP = 'STOP'
    APP_PAUSE = 'PAUSE'
    APP_RESUME = 'RESUME'
    Xposed = _XposedConstants


