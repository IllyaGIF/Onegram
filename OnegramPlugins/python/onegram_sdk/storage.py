import copy
import io
import json
import os
import shutil
import sqlite3
import threading
import weakref

from onegram import paths
from onegram.settings_store import read_json, write_json_atomically
from onegram_sdk import _core

__all__ = ('Storage', 'get_storage', 'kv', 'files', 'sqlite')


def _root(identifier):
    return os.path.join(paths.get('files'), 'onegram_sdk', identifier)


def _delete_record_data(identifier):
    from extera_utils.metadata_parser import SINGLE_FILE_ID, STRUCTURED_ID
    if not (SINGLE_FILE_ID.fullmatch(identifier) or STRUCTURED_ID.fullmatch(identifier)):
        raise ValueError('Invalid plugin identifier')
    directory = _root(identifier)
    if os.path.islink(directory):
        os.unlink(directory)
    elif os.path.isdir(directory):
        shutil.rmtree(directory)


def _resolve(root, name):
    name = os.fspath(name)
    if not isinstance(name, str) or not name or os.path.isabs(name):
        raise ValueError('Expected a relative file path')
    if any(part in ('', '.', '..') for part in name.replace('\\', '/').split('/')):
        raise ValueError('File path escapes the plugin sandbox')
    storage = os.path.abspath(paths.get('files'))
    relative = os.path.relpath(os.path.abspath(root), storage)
    if relative == os.pardir or relative.startswith(os.pardir + os.sep):
        raise ValueError('Plugin sandbox is outside plugin storage')
    directory = os.path.realpath(root)
    expected = os.path.normpath(os.path.join(os.path.realpath(storage), relative))
    if directory != expected:
        raise ValueError('Plugin sandbox directory contains a symbolic link: %s resolves to %s, expected %s' % (root, directory, expected))
    target = os.path.realpath(os.path.join(root, name))
    if not target.startswith(directory + os.sep):
        raise ValueError('File path escapes the plugin sandbox')
    return target


_kv_locks = weakref.WeakValueDictionary()
_kv_locks_guard = threading.Lock()


def _kv_lock(path):
    with _kv_locks_guard:
        lock = _kv_locks.get(os.path.abspath(path))
        if lock is None:
            lock = threading.RLock()
            _kv_locks[os.path.abspath(path)] = lock
        return lock


def _read_kv_json(path):
    flags = os.O_RDONLY | getattr(os, 'O_NOFOLLOW', 0)
    if not getattr(os, 'O_NOFOLLOW', 0) and os.path.islink(path):
        raise ValueError('Key-value storage is a symbolic link')
    try:
        descriptor = os.open(path, flags)
    except FileNotFoundError:
        return {}
    with os.fdopen(descriptor, 'r', encoding='utf-8') as handle:
        try:
            return json.load(handle)
        except (OSError, ValueError):
            return {}


class KeyValueStore:
    def __init__(self, record, root):
        self._record = record
        self.root = root
        self._path = os.path.join(root, 'kv.json')
        self._lock = _kv_lock(self._path)
        self._cached = None
        self._signature = None

    def _stat(self):
        try:
            status = os.stat(self._path)
        except FileNotFoundError:
            return None
        return status.st_mtime_ns, status.st_size, status.st_ino

    def _data(self):
        signature = self._stat()
        if self._cached is None or signature != self._signature:
            data = _read_kv_json(self._path)
            self._cached = data if isinstance(data, dict) else {}
            self._signature = signature
        return self._cached

    def _store(self, data):
        write_json_atomically(self._path, data)
        self._cached = data
        self._signature = self._stat()

    def get(self, key, default=None):
        with self._lock:
            data = self._data()
            key = str(key)
            return copy.deepcopy(data[key]) if key in data else default

    def set(self, key, value):
        serialized = json.loads(json.dumps(value, allow_nan=False, ensure_ascii=False))
        with self._lock:
            data = dict(self._data())
            data[str(key)] = serialized
            self._store(data)

    def delete(self, key):
        with self._lock:
            data = dict(self._data())
            if str(key) not in data:
                return False
            del data[str(key)]
            self._store(data)
            return True

    def keys(self):
        with self._lock:
            return list(self._data())

    def clear(self):
        with self._lock:
            self._store({})


class FileStore:
    def __init__(self, root):
        self._root = os.path.join(root, 'files')

    def _path(self, name, create=False):
        target = _resolve(self._root, name)
        if create:
            os.makedirs(os.path.dirname(target), exist_ok=True)
            target = _resolve(self._root, name)
        return target

    def _parent_fd(self, name):
        if os.open not in os.supports_dir_fd:
            return None
        storage = os.path.abspath(paths.get('files'))
        relative = os.path.relpath(os.path.abspath(self._root), storage)
        if relative == os.pardir or relative.startswith(os.pardir + os.sep):
            raise ValueError('Plugin sandbox is outside plugin storage')
        parts = relative.split(os.sep) + name.replace('\\', '/').split('/')[:-1]
        flags = os.O_RDONLY | getattr(os, 'O_DIRECTORY', 0) | getattr(os, 'O_NOFOLLOW', 0)
        descriptor = os.open(storage, flags)
        try:
            for part in parts:
                next_descriptor = os.open(part, flags, dir_fd=descriptor)
                os.close(descriptor)
                descriptor = next_descriptor
            return descriptor
        except BaseException:
            os.close(descriptor)
            raise

    def path(self, name):
        return self._path(name, create=True)

    def open(self, name, mode='rb', encoding='utf-8'):
        if not isinstance(mode, str) or not set(mode) <= set('rwaxbt+') or not any(letter in mode for letter in 'rwax'):
            raise ValueError('Invalid file mode')
        writing = any(letter in mode for letter in 'wax+')
        path = self._path(name, create=writing)
        if len([letter for letter in mode if letter in 'rwax']) != 1 or mode.count('+') > 1 or mode.count('b') + mode.count('t') > 1 or len(set(mode)) != len(mode):
            raise ValueError('Invalid file mode')
        parent = self._parent_fd(os.fspath(name))
        if parent is None:
            if os.path.realpath(path) != path:
                raise ValueError('File path contains a symbolic link')
            return open(path, mode) if 'b' in mode else open(path, mode, encoding=encoding)
        flags = os.O_RDWR if '+' in mode else (os.O_RDONLY if 'r' in mode else os.O_WRONLY)
        if 'w' in mode:
            flags |= os.O_CREAT | os.O_TRUNC
        elif 'a' in mode:
            flags |= os.O_CREAT | os.O_APPEND
        elif 'x' in mode:
            flags |= os.O_CREAT | os.O_EXCL
        flags |= getattr(os, 'O_NOFOLLOW', 0)
        try:
            descriptor = os.open(os.fspath(name).replace('\\', '/').split('/')[-1], flags, 0o666, dir_fd=parent)
        finally:
            os.close(parent)
        try:
            return io.open(descriptor, mode) if 'b' in mode else io.open(descriptor, mode, encoding=encoding)
        except BaseException:
            os.close(descriptor)
            raise

    def read(self, name, binary=False, encoding='utf-8'):
        with self.open(name, 'rb' if binary else 'r', encoding=encoding) as stream:
            return stream.read()

    def write(self, name, data, encoding='utf-8'):
        binary = isinstance(data, (bytes, bytearray, memoryview))
        with self.open(name, 'wb' if binary else 'w', encoding=encoding) as stream:
            return stream.write(data)

    def delete(self, name):
        path = self._path(name)
        parent = self._parent_fd(os.fspath(name))
        try:
            if parent is None:
                os.unlink(path)
            else:
                os.unlink(os.fspath(name).replace('\\', '/').split('/')[-1], dir_fd=parent)
        except FileNotFoundError:
            return False
        finally:
            if parent is not None:
                os.close(parent)
        return True

    def list(self, directory=''):
        _resolve(self._root, '.list-root')
        target = self._root if not directory else self._path(directory)
        if not os.path.isdir(target):
            return []
        names = []
        for parent, subdirectories, files in os.walk(target, followlinks=False):
            subdirectories[:] = [name for name in subdirectories if not os.path.islink(os.path.join(parent, name))]
            for name in files:
                candidate = os.path.join(parent, name)
                if not os.path.islink(candidate):
                    names.append(os.path.relpath(candidate, self._root).replace(os.sep, '/'))
        return sorted(names)


class SQLiteStore:
    def __init__(self, root):
        self._root = os.path.join(root, 'sqlite')

    def open(self, name='data.db'):
        target = _resolve(self._root, name)
        os.makedirs(os.path.dirname(target), exist_ok=True)
        target = _resolve(self._root, name)
        connection = sqlite3.connect(target, check_same_thread=False)
        try:
            _core.add_cleanup(connection.close)
        except BaseException:
            connection.close()
            raise
        return connection


class Storage:
    def __init__(self, record=None):
        record = record or _core.current_plugin()
        root = _root(record.id)
        store = getattr(record, 'sdk_key_value_store', None)
        if store is None or store.root != root:
            store = KeyValueStore(record, root)
            record.sdk_key_value_store = store
        self.kv = store
        self.files = FileStore(root)
        self.sqlite = SQLiteStore(root)


def get_storage():
    return Storage()


class _Accessor:
    def __init__(self, name):
        self._name = name

    def __getattr__(self, name):
        return getattr(getattr(get_storage(), self._name), name)


kv = _Accessor('kv')
files = _Accessor('files')
sqlite = _Accessor('sqlite')
