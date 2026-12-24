import ctypes
import threading

from onegram import objc
from onegram.native import native_views

FOUNDATION = '/System/Library/Frameworks/Foundation.framework/Foundation'

_lock = threading.Lock()
_keys = {}
_locales = {}
_library = []


def available():
    return native_views.available()


def _foundation():
    with _lock:
        if not _library:
            _library.append(ctypes.CDLL(FOUNDATION))
        return _library[0]


def _key(name):
    with _lock:
        cached = _keys.get(name)
    if cached is None:
        pointer = ctypes.c_void_p.in_dll(_foundation(), name).value
        cached = objc.ObjCInstance(pointer)
        with _lock:
            _keys[name] = cached
    return cached


def _locale(identifier):
    with _lock:
        cached = _locales.get(identifier)
    if cached is None:
        cached = objc.foundation('NSLocale').send('alloc').send('initWithLocaleIdentifier:', objc.ns_string(identifier))
        with _lock:
            _locales[identifier] = cached
    return cached


def display_name(key, value, identifier):
    if not available():
        return None
    with objc.AutoreleasePool():
        result = _locale(identifier).send('displayNameForKey:value:', _key(key), objc.ns_string(value))
        text = objc.to_python(result)
    return text or None


def available_identifiers():
    if not available():
        return None
    with objc.AutoreleasePool():
        return list(objc.to_python(objc.foundation('NSLocale').send('availableLocaleIdentifiers')))


def preferred_languages():
    if not available():
        return None
    with objc.AutoreleasePool():
        return list(objc.to_python(objc.foundation('NSLocale').send('preferredLanguages')))


def current_identifier():
    if not available():
        return None
    with objc.AutoreleasePool():
        return objc.to_python(objc.foundation('NSLocale').send('currentLocale').send('localeIdentifier'))


def system_time_zone():
    if not available():
        return None
    with objc.AutoreleasePool():
        zone = objc.foundation('NSTimeZone').send('systemTimeZone')
        return objc.to_python(zone.send('name'))


def _uses_24_hour(locale):
    formatter = objc.foundation('NSDateFormatter')
    pattern = objc.to_python(formatter.send('dateFormatFromTemplate:options:locale:', objc.ns_string('j'), 0, locale)) or ''
    return 'H' in pattern or 'k' in pattern


def hour_cycle_override():
    if not available():
        return None
    with objc.AutoreleasePool():
        current = objc.foundation('NSLocale').send('currentLocale')
        plain = objc.foundation('NSLocale').send('alloc').send('initWithLocaleIdentifier:', current.send('localeIdentifier'))
        chosen = _uses_24_hour(current)
        return None if chosen == _uses_24_hour(plain) else chosen
