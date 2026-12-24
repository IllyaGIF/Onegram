import copy
import threading

from onegram import plugins

_lock = threading.RLock()
_settings_cache = {}
_revisions = {}
_synced = {}


def coerce_value(value, default):
    if value is None or default is None:
        return value
    if isinstance(default, bool):
        if isinstance(value, str):
            text = value.strip().lower()
            if text in ('true', '1', 'yes', 'on'):
                return True
            if text in ('false', '0', 'no', 'off', ''):
                return False
            return default
        return bool(value) if isinstance(value, (bool, int, float)) else default
    if isinstance(value, str) and isinstance(default, (int, float)):
        try:
            return type(default)(value.strip())
        except (ValueError, OverflowError):
            return default
    return value


def _store(plugin_id):
    record = plugins.manager().record(str(plugin_id))
    if record is None:
        raise KeyError('Unknown plugin %s' % plugin_id)
    return record.settings


def _cached(plugin_id):
    store = _store(plugin_id)
    if plugin_id not in _settings_cache or _revisions.get(plugin_id) != store.revision:
        revision, values = store.snapshot()
        _settings_cache[plugin_id] = values
        _synced[plugin_id] = copy.deepcopy(values)
        _revisions[plugin_id] = revision
    return _settings_cache[plugin_id]


def get_setting(plugin_id, key, default=None):
    plugin_id = str(plugin_id)
    with _lock:
        return coerce_value(_cached(plugin_id).get(str(key), default), default)


def get_settings(plugin_id):
    with _lock:
        return copy.deepcopy(_cached(str(plugin_id)))


def set_setting(plugin_id, key, value, reload_settings=False):
    plugin_id = str(plugin_id)
    with _lock:
        _store(plugin_id).set(key, value)
        invalidate(plugin_id)
    if reload_settings:
        plugins.manager().reload_settings(plugin_id)


def remove_setting(plugin_id, key):
    with _lock:
        _store(str(plugin_id)).remove(str(key))
        invalidate(str(plugin_id))


def invalidate(plugin_id=None):
    with _lock:
        for mapping in (_settings_cache, _revisions, _synced):
            if plugin_id is None:
                mapping.clear()
            else:
                mapping.pop(str(plugin_id), None)


def _save_settings_to_file():
    with _lock:
        for plugin_id, values in list(_settings_cache.items()):
            if values != _synced.get(plugin_id):
                _store(plugin_id).replace_values(values, expected_revision=_revisions[plugin_id])
                invalidate(plugin_id)
