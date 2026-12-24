import ctypes
import os
import threading

from onegram import objc, paths, settings_store
from onegram.native import native_views

SECURITY = '/System/Library/Frameworks/Security.framework/Security'
SERVICE = 'org.telegram.onegram.androidkeystore'
_ITEM_NOT_FOUND = -25300
_DUPLICATE_ITEM = -25299

_lock = threading.RLock()
_state = {}


def _native():
    if not native_views.available():
        return None
    library = _state.get('library')
    if library is None:
        library = ctypes.CDLL(SECURITY)
        for name in ('SecItemAdd', 'SecItemCopyMatching', 'SecItemDelete', 'SecItemUpdate'):
            function = getattr(library, name)
            function.restype = ctypes.c_int32
            function.argtypes = (ctypes.c_void_p, ctypes.c_void_p) if name != 'SecItemDelete' else (ctypes.c_void_p,)
        _state['library'] = library
    return library


def _constant(name):
    cached = _state.get(name)
    if cached is None:
        pointer = ctypes.c_void_p.in_dll(_native(), name).value
        cached = objc.ObjCInstance(pointer)
        _state[name] = cached
    return cached


def _query(alias=None, **extra):
    query = objc.foundation('NSMutableDictionary').send('dictionary')
    query.send('setObject:forKey:', _constant('kSecClassGenericPassword'), _constant('kSecClass'))
    query.send('setObject:forKey:', objc.ns_string(SERVICE), _constant('kSecAttrService'))
    if alias is not None:
        query.send('setObject:forKey:', objc.ns_string(alias), _constant('kSecAttrAccount'))
    for key, value in extra.items():
        query.send('setObject:forKey:', value, _constant(key))
    return query


def _file_path():
    return os.path.join(paths.get('data'), 'android_keystore.json')


def _file_entries():
    return settings_store.read_json(_file_path(), {})


def read(alias):
    with _lock:
        library = _native()
        if library is None:
            value = _file_entries().get(alias)
            return None if value is None else value.encode('latin-1')
        with objc.AutoreleasePool():
            query = _query(alias, kSecReturnData=objc.foundation('NSNumber').send('numberWithBool:', True),
                           kSecMatchLimit=_constant('kSecMatchLimitOne'))
            result = ctypes.c_void_p()
            status = library.SecItemCopyMatching(query.pointer, ctypes.byref(result))
            if status == _ITEM_NOT_FOUND:
                return None
            if status != 0:
                raise OSError('SecItemCopyMatching failed: %d' % status)
            data = objc.ObjCInstance(result.value, owned=True)
            return objc.to_python(data)


def write(alias, data):
    with _lock:
        library = _native()
        if library is None:
            entries = _file_entries()
            entries[alias] = bytes(data).decode('latin-1')
            settings_store.write_json_atomically(_file_path(), entries)
            return
        with objc.AutoreleasePool():
            payload = objc.to_foundation(bytes(data))
            query = _query(alias)
            update = objc.foundation('NSMutableDictionary').send('dictionary')
            update.send('setObject:forKey:', payload, _constant('kSecValueData'))
            status = library.SecItemUpdate(query.pointer, update.pointer)
            if status == _ITEM_NOT_FOUND:
                insert = _query(alias, kSecValueData=payload, kSecAttrAccessible=_constant('kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly'))
                status = library.SecItemAdd(insert.pointer, None)
            if status != 0:
                raise OSError('Keychain write failed: %d' % status)


def delete(alias):
    with _lock:
        library = _native()
        if library is None:
            entries = _file_entries()
            if entries.pop(alias, None) is not None:
                settings_store.write_json_atomically(_file_path(), entries)
            return
        with objc.AutoreleasePool():
            status = library.SecItemDelete(_query(alias).pointer)
            if status not in (0, _ITEM_NOT_FOUND):
                raise OSError('SecItemDelete failed: %d' % status)


def aliases():
    with _lock:
        library = _native()
        if library is None:
            return sorted(_file_entries())
        with objc.AutoreleasePool():
            query = _query(kSecReturnAttributes=objc.foundation('NSNumber').send('numberWithBool:', True),
                           kSecMatchLimit=_constant('kSecMatchLimitAll'))
            result = ctypes.c_void_p()
            status = library.SecItemCopyMatching(query.pointer, ctypes.byref(result))
            if status == _ITEM_NOT_FOUND:
                return []
            if status != 0:
                raise OSError('SecItemCopyMatching failed: %d' % status)
            items = objc.ObjCInstance(result.value, owned=True)
            account = objc.to_python(_constant('kSecAttrAccount'))
            names = []
            for index in range(items.send('count')):
                attributes = objc.to_python(items.send('objectAtIndex:', index))
                if account in attributes:
                    names.append(attributes[account])
            return sorted(names)
