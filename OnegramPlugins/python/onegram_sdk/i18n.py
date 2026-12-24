import json
import os
import threading
import weakref

from onegram_sdk import _core

__all__ = ('strings', 'tr')

_lock = threading.RLock()
_catalogs = weakref.WeakKeyDictionary()


def strings(*, path=None, **languages):
    record = _core.current_plugin()
    if path is not None:
        from onegram_sdk.storage import _resolve
        directory = record.path if record.is_structured else os.path.dirname(record.path)
        with open(_resolve(directory, path), encoding='utf-8') as source:
            loaded = json.load(source)
        if not isinstance(loaded, dict):
            raise ValueError('Translation catalog must be a language-to-strings mapping')
        languages = {**loaded, **languages}
    additions = {}
    for language, values in languages.items():
        if not isinstance(values, dict) or any(not isinstance(key, str) or not isinstance(value, str)
                                                 for key, value in values.items()):
            raise TypeError('Translations for %s must map string keys to string values' % language)
        additions[str(language).replace('_', '-').lower()] = dict(values)
    with _lock:
        catalog = _catalogs.get(record)
        if catalog is None:
            catalog = {}
            _catalogs[record] = catalog
            _core.add_cleanup(lambda: _clear(record))
        for language, values in additions.items():
            catalog.setdefault(language, {}).update(values)


def _clear(record):
    with _lock:
        _catalogs.pop(record, None)


def tr(key):
    from onegram.native import language
    record = _core.current_plugin()
    language_code = language.code()
    with _lock:
        catalog = _catalogs.get(record, {})
        for code in dict.fromkeys((language_code, language_code.split('-', 1)[0], 'en')):
            translation = catalog.get(code, {}).get(key)
            if translation is not None:
                return translation
    return key
