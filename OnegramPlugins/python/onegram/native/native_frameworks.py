import ctypes
import threading

_lock = threading.Lock()
_libraries = {}
_functions = {}


def framework(name):
    with _lock:
        library = _libraries.get(name)
        if library is None:
            library = ctypes.CDLL('/System/Library/Frameworks/%s.framework/%s' % (name, name))
            _libraries[name] = library
        return library


def function(framework_name, name, restype, *argtypes):
    key = (framework_name, name)
    with _lock:
        cached = _functions.get(key)
    if cached is not None:
        return cached
    result = getattr(framework(framework_name), name)
    result.restype = restype
    result.argtypes = list(argtypes)
    with _lock:
        _functions[key] = result
    return result


def constant(framework_name, name):
    return ctypes.c_void_p.in_dll(framework(framework_name), name).value
