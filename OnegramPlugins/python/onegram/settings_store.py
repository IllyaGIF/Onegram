import json
import os
import copy
import tempfile
import threading
import weakref


def _jsonable(value):
    if value is None or isinstance(value, (bool, int, float, str)):
        return value
    if isinstance(value, (list, tuple, set, frozenset)):
        return [_jsonable(item) for item in value]
    if isinstance(value, dict):
        return {str(key): _jsonable(item) for key, item in value.items()}
    if isinstance(value, (bytes, bytearray)):
        return bytes(value).decode('latin-1')
    if hasattr(value, 'value') and isinstance(getattr(value, 'value'), (bool, int, float, str)):
        return value.value
    return str(value)


def write_json_atomically(path, payload):
    directory = os.path.dirname(path) or '.'
    os.makedirs(directory, exist_ok=True)
    descriptor, temporary = tempfile.mkstemp(prefix='.' + os.path.basename(path) + '.', suffix='.tmp', dir=directory)
    try:
        with os.fdopen(descriptor, 'w', encoding='utf-8') as handle:
            json.dump(payload, handle, ensure_ascii=False, indent=1, sort_keys=True)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temporary, path)
    except BaseException:
        try:
            os.remove(temporary)
        except FileNotFoundError:
            pass
        raise


def read_json(path, default):
    try:
        with open(path, 'r', encoding='utf-8') as handle:
            return json.load(handle)
    except FileNotFoundError:
        return default
    except (OSError, ValueError):
        return default


class SettingsStore(object):
    def __init__(self, path):
        self._path = path
        self._lock = threading.RLock()
        self._values = None
        self._signature = None
        self._revision = 0
        self._listeners = []

    @property
    def path(self):
        return self._path

    def _stat(self):
        try:
            status = os.stat(self._path)
        except FileNotFoundError:
            return None
        return status.st_mtime_ns, status.st_size, status.st_ino

    def _load(self):
        signature = self._stat()
        if self._values is None or signature != self._signature:
            if self._values is not None:
                self._revision += 1
            data = read_json(self._path, {})
            self._values = data if isinstance(data, dict) else {}
            self._signature = signature
        return self._values

    def _save(self):
        write_json_atomically(self._path, self._values)
        self._signature = self._stat()
        self._revision += 1

    def _commit(self, values):
        previous = self._values
        self._values = values
        try:
            self._save()
        except BaseException:
            self._values = previous
            raise

    @property
    def revision(self):
        with self._lock:
            self._load()
            return self._revision

    def snapshot(self):
        with self._lock:
            values = self._load()
            return self._revision, json.loads(json.dumps(values))

    def replace_values(self, values, expected_revision=None):
        if not isinstance(values, dict):
            raise TypeError('settings must be a dict')
        replacement = _jsonable(values)
        with self._lock:
            self._load()
            if expected_revision is not None and expected_revision != self._revision:
                raise RuntimeError('Plugin settings changed while their cached snapshot was being edited')
            self._commit(replacement)
            listeners = list(self._listeners)
        for listener in listeners:
            listener(None, None)

    def get(self, key, default=None):
        with self._lock:
            values = self._load()
            return copy.deepcopy(values[key]) if key in values else default

    def contains(self, key):
        with self._lock:
            return key in self._load()

    def set(self, key, value):
        key = str(key)
        with self._lock:
            values = dict(self._load())
            if value is None:
                values.pop(key, None)
            else:
                values[key] = _jsonable(value)
            self._commit(values)
            listeners = list(self._listeners)
        for listener in listeners:
            listener(key, value)

    def remove(self, key):
        with self._lock:
            values = dict(self._load())
            if key in values:
                del values[key]
                self._commit(values)

    def export(self):
        with self._lock:
            return json.loads(json.dumps(self._load()))

    def import_values(self, values):
        if not isinstance(values, dict):
            raise TypeError('settings must be a dict')
        with self._lock:
            current = dict(self._load())
            for key, value in values.items():
                if value is None:
                    current.pop(str(key), None)
                else:
                    current[str(key)] = _jsonable(value)
            self._commit(current)

    def clear(self):
        with self._lock:
            try:
                os.remove(self._path)
            except FileNotFoundError:
                pass
            self._values = {}
            self._signature = None
            self._revision += 1

    def add_listener(self, listener):
        with self._lock:
            self._listeners.append(listener)

    def remove_listener(self, listener):
        with self._lock:
            try:
                self._listeners.remove(listener)
            except ValueError:
                pass


_shared_stores = weakref.WeakValueDictionary()
_shared_lock = threading.Lock()


def shared_store(path):
    key = os.path.abspath(path)
    with _shared_lock:
        store = _shared_stores.get(key)
        if store is None:
            store = SettingsStore(key)
            _shared_stores[key] = store
        return store
