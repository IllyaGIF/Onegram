import hashlib
import importlib.util
import marshal
import os
import pkgutil
import sys
import tempfile
import threading
import time
import types

from onegram import paths


MAX_BYTES = 64 * 1024 * 1024
MAX_ENTRY_BYTES = 2 * 1024 * 1024
_lock = threading.RLock()
_fingerprint = None
_usage = None
_usage_root = None


def _compiler_fingerprint():
    global _fingerprint
    if _fingerprint is None:
        digest = hashlib.sha256()
        for name in ('compiler', 'flow', 'opcodes', 'format', 'runtime'):
            try:
                content = pkgutil.get_data('onegram.dex', name + '.pyc')
            except OSError:
                content = None
            if content is None:
                content = pkgutil.get_data('onegram.dex', name + '.py')
            digest.update(content)
        digest.update(importlib.util.MAGIC_NUMBER)
        digest.update(bytes((marshal.version,)))
        digest.update(sys.implementation.cache_tag.encode('ascii'))
        _fingerprint = digest.hexdigest()
    return _fingerprint


def _root():
    if not paths.has('cache'):
        return None
    return os.path.join(paths.get('cache'), 'dex_methods')


def _entry(method):
    root = _root()
    if root is None:
        return None
    digest = method.code.dex.digest
    key = '%d-%d' % (method.ref.index, method.code.offset)
    return os.path.join(root, _compiler_fingerprint(), digest, key + '.bin')


def read(method):
    try:
        filename = _entry(method)
        if filename is None:
            return None
        with open(filename, 'rb') as source:
            blob = source.read(MAX_ENTRY_BYTES + 1)
            last_used = os.fstat(source.fileno()).st_mtime
        if len(blob) < 40 or len(blob) > MAX_ENTRY_BYTES or blob[:4] != b'OGDC' or blob[4:8] != importlib.util.MAGIC_NUMBER:
            return None
        body = blob[40:]
        if hashlib.sha256(body).digest() != blob[8:40]:
            return None
        recipe, code = marshal.loads(body)
        if not isinstance(code, types.CodeType) or not isinstance(recipe, (tuple, list)):
            return None
        if last_used < time.time() - 3600:
            os.utime(filename, None)
        return code, recipe
    except (OSError, ValueError, TypeError, EOFError):
        return None


def _used_bytes(root):
    entries = []
    total = 0
    for directory, _subdirectories, filenames in os.walk(root):
        for filename in filenames:
            if not filename.endswith('.bin'):
                continue
            path = os.path.join(directory, filename)
            try:
                info = os.stat(path)
            except OSError:
                continue
            total += info.st_size
            entries.append((info.st_mtime, path, info.st_size))
    return total, entries


def write(method, code, recipe):
    global _usage, _usage_root
    try:
        filename = _entry(method)
        if filename is None:
            return
        body = marshal.dumps((recipe, code))
        blob = b'OGDC' + importlib.util.MAGIC_NUMBER + hashlib.sha256(body).digest() + body
        if len(blob) > MAX_ENTRY_BYTES:
            return
        directory = os.path.dirname(filename)
        root = _root()
        with _lock:
            os.makedirs(directory, exist_ok=True)
            try:
                previous_size = os.path.getsize(filename)
            except OSError:
                previous_size = 0
            with tempfile.NamedTemporaryFile(dir=directory, delete=False) as destination:
                temporary = destination.name
                try:
                    destination.write(blob)
                    destination.flush()
                except BaseException:
                    os.unlink(temporary)
                    raise
            try:
                os.replace(temporary, filename)
            except BaseException:
                os.unlink(temporary)
                raise
            if _usage_root != root or _usage is None:
                _usage, _ = _used_bytes(root)
                _usage_root = root
            else:
                _usage += len(blob) - previous_size
            if _usage > MAX_BYTES:
                _usage, entries = _used_bytes(root)
                for _when, path, size in sorted(entries):
                    if _usage <= MAX_BYTES:
                        break
                    try:
                        os.unlink(path)
                    except OSError:
                        continue
                    _usage -= size
    except (OSError, TypeError, ValueError):
        return
