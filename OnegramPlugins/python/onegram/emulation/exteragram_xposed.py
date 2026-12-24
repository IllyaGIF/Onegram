from onegram import xposed
from onegram.emulation.java_xposed import XC_MethodHook, XC_MethodReplacement
from onegram.jvm import java_class


@java_class('com.exteragram.messenger.plugins.xposed.PyMethodHook')
class PyMethodHook(XC_MethodHook):
    def __init__(self, plugin_id, callback, priority=50):
        XC_MethodHook.__init__(self, priority)
        self.pluginId = str(plugin_id)
        self.callback = callback
        self._before_filters = ()
        self._after_filters = ()

    def setBeforeHookedFilters(self, filters):
        self._before_filters = tuple(filters or ())

    def setAfterHookedFilters(self, filters):
        self._after_filters = tuple(filters or ())

    def beforeHookedMethod(self, param):
        if xposed._filters_pass(self._before_filters, param, 'before'):
            handler = getattr(self.callback, 'before_hooked_method', None)
            if handler is not None:
                handler(param)

    def afterHookedMethod(self, param):
        if xposed._filters_pass(self._after_filters, param, 'after'):
            handler = getattr(self.callback, 'after_hooked_method', None)
            if handler is not None:
                handler(param)


@java_class('com.exteragram.messenger.plugins.xposed.PyMethodReplacement')
class PyMethodReplacement(XC_MethodReplacement):
    def __init__(self, plugin_id, callback, priority=50):
        XC_MethodReplacement.__init__(self, priority)
        self.pluginId = str(plugin_id)
        self.callback = callback

    def replaceHookedMethod(self, param):
        handler = getattr(self.callback, 'replace_hooked_method', None)
        if handler is None:
            raise TypeError('PyMethodReplacement requires replace_hooked_method')
        return handler(param)
