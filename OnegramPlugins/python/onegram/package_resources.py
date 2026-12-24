import importlib.resources
import threading


_lock = threading.Lock()
_roots = {}


def root(package):
    value = _roots.get(package)
    if value is None:
        with _lock:
            value = _roots.get(package)
            if value is None:
                value = importlib.resources.files(package)
                _roots[package] = value
    return value
