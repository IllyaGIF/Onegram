import threading

from onegram import objc, runtime
from onegram.native import native_views, uikit

_lock = threading.RLock()
_override = None


def set_code(value):
    global _override
    with _lock:
        _override = str(value).strip().lower().replace('_', '-')


def code():
    if native_views.available() and uikit.has_class('TGPluginHost'):
        host = uikit.cls('TGPluginHost')
        if host.responds('languageCode'):
            value = objc.to_python(host.send('languageCode'))
            if value:
                return str(value).strip().lower().replace('_', '-')
    with _lock:
        if _override is not None:
            return _override
    return str(runtime.config().get('language') or 'en').strip().lower().replace('_', '-')
