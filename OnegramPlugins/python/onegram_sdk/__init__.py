import importlib

from onegram_sdk._core import PluginContextError, SDKError, Task

__version__ = '1.0.0'

_MODULES = frozenset(('plugin', 'storage', 'tasks', 'log', 'i18n', 'telegram', 'ui', 'media', 'system', 'net', 'profile'))
_EXPORTS = {'Plugin': 'plugin', 'AppEvent': 'plugin'}

__all__ = sorted(_MODULES | set(_EXPORTS) | {'SDKError', 'PluginContextError', 'Task', '__version__'})


def __getattr__(name):
    if name in _MODULES:
        return importlib.import_module('onegram_sdk.' + name)
    module = _EXPORTS.get(name)
    if module is not None:
        return getattr(importlib.import_module('onegram_sdk.' + module), name)
    raise AttributeError("module 'onegram_sdk' has no attribute %r" % name)


def __dir__():
    return __all__
