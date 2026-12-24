import threading
import traceback

from onegram import sink

_cache = {}
_lock = threading.Lock()


def _interface_class(java_class):
    if isinstance(java_class, str):
        from onegram import jvm
        return jvm.python_class(java_class)
    python_class = getattr(java_class, '_python_class', None)
    return python_class if python_class is not None else java_class


def _report(name):
    sink.write(6, 'elyx', 'Callback %s failed\n%s' % (name, traceback.format_exc()))


def gen(java_class, method_name, return_value=False, default_value=None):
    if default_value is not None and not return_value:
        raise ValueError('default_value requires return_value=True')
    base = _interface_class(java_class)
    key = (base, method_name, bool(return_value), default_value)
    with _lock:
        cached = _cache.get(key)
        if cached is not None:
            return cached

    def __init__(self, callback, *extra):
        if not callable(callback):
            raise TypeError('callback must be callable')
        self._callback = callback
        self._extra = extra

    def method(self, *arguments):
        try:
            result = self._callback(*(arguments + self._extra))
        except Exception:
            _report(method_name)
            return default_value if return_value else None
        return result if return_value else None

    namespace = {'__init__': __init__, method_name: method, '__module__': __name__}
    proxy = type('%s_%s' % (getattr(base, '__name__', 'Proxy'), method_name), (base,), namespace)
    with _lock:
        _cache.setdefault(key, proxy)
        return _cache[key]


def gen2(java_class, return_value=False, **methods):
    base = _interface_class(java_class)

    def make(name, function):
        def method(self, *arguments):
            try:
                result = function(*arguments)
            except Exception:
                _report(name)
                return None
            return result if return_value else None
        method.__name__ = name
        return method

    namespace = {name: make(name, function) for name, function in methods.items()}
    namespace['__module__'] = __name__
    return type('%s_proxy' % getattr(base, '__name__', 'Proxy'), (base,), namespace)


class _LazyProxy(object):
    def __init__(self, interface, method, return_value=False):
        self._interface = interface
        self._method = method
        self._return_value = return_value
        self._class = None

    def _resolve(self):
        if self._class is None:
            self._class = gen(self._interface, self._method, self._return_value)
        return self._class

    def __call__(self, *arguments, **keywords):
        return self._resolve()(*arguments, **keywords)

    def __instancecheck__(self, instance):
        return isinstance(instance, self._resolve())

    def __repr__(self):
        return '<Elyx proxy %s.%s>' % (self._interface, self._method)


OnClickListener = _LazyProxy('android.view.View$OnClickListener', 'onClick')
Runnable = _LazyProxy('java.lang.Runnable', 'run')
Callback = _LazyProxy('org.telegram.messenger.Utilities$Callback', 'run')
Callback2 = _LazyProxy('org.telegram.messenger.Utilities$Callback2', 'run')
Callback3 = _LazyProxy('org.telegram.messenger.Utilities$Callback3', 'run')
CallbackReturn = _LazyProxy('org.telegram.messenger.Utilities$CallbackReturn', 'run', True)
