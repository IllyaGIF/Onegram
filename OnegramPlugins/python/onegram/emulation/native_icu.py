import ctypes
import ctypes.util
import os
import re
import threading

from onegram import host

_APPLE_LIBRARY = '/usr/lib/libicucore.A.dylib'
U_ZERO_ERROR = 0
U_BUFFER_OVERFLOW_ERROR = 15

_lock = threading.Lock()
_state = {}


class ICUError(Exception):
    def __init__(self, code, name):
        Exception.__init__(self, name)
        self.code = code
        self.name = name


class UParseError(ctypes.Structure):
    _fields_ = [('line', ctypes.c_int32), ('offset', ctypes.c_int32), ('preContext', ctypes.c_uint16 * 16), ('postContext', ctypes.c_uint16 * 16)]


def _libraries():
    if host.DARWIN or os.path.exists(_APPLE_LIBRARY):
        library = ctypes.CDLL(_APPLE_LIBRARY)
        return [library], ''
    loaded = []
    suffix = ''
    for name in ('icui18n', 'icuuc'):
        found = ctypes.util.find_library(name)
        if found is None:
            raise OSError('ICU library %s is unavailable' % name)
        loaded.append(ctypes.CDLL(found))
        match = re.search(r'\.so\.(\d+)', found)
        if match:
            suffix = '_' + match.group(1)
    return loaded, suffix


def function(name, restype, *argtypes):
    with _lock:
        cached = _state.get(name)
        if cached is not None:
            return cached
        if 'libraries' not in _state:
            _state['libraries'], _state['suffix'] = _libraries()
        for library in _state['libraries']:
            for symbol in (name, name + _state['suffix']):
                try:
                    found = getattr(library, symbol)
                except AttributeError:
                    continue
                found.restype = restype
                found.argtypes = argtypes
                _state[name] = found
                return found
    raise OSError('ICU function %s is unavailable' % name)


def check(status):
    value = status.value
    if value > U_ZERO_ERROR:
        name = function('u_errorName', ctypes.c_char_p, ctypes.c_int32)(value)
        raise ICUError(value, name.decode('ascii') if name else str(value))


def uchars(text):
    data = text.encode('utf-16-le', 'surrogatepass')
    return ctypes.create_string_buffer(data, len(data) + 2), len(data) // 2


def from_uchars(pointer, length):
    if not pointer or length <= 0:
        return ''
    return ctypes.string_at(pointer, length * 2).decode('utf-16-le', 'surrogatepass')


def status():
    return ctypes.c_int32(U_ZERO_ERROR)
