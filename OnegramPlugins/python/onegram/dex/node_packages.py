import copy
import hashlib
import json
import os
import re
import struct
import tempfile
import threading
import zipfile


class DexNodeError(ValueError):
    pass


def _atomic(path, content):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    descriptor, temporary = tempfile.mkstemp(prefix='.dex-write-', dir=os.path.dirname(path))
    try:
        with os.fdopen(descriptor, 'wb') as stream:
            stream.write(content)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary, path)
    finally:
        if os.path.isfile(temporary):
            os.unlink(temporary)


def node_type(identifier):
    if not isinstance(identifier, str) or not identifier:
        raise DexNodeError('DEX node identifier is missing')
    value = 0
    encoded = identifier.encode('utf-16-be', 'surrogatepass')
    for position in range(0, len(encoded), 2):
        value = (31 * value + (encoded[position] << 8) + encoded[position + 1]) & 0xffffffff
    return (value & 0x3fffffff) | 0x40000000


class DexNodePackages:
    MAX_BYTES = 4 * 1048576
    MAX_CLASSES = 256
    MAX_METHODS = 4096
    MAX_NODES = 64
    MAX_KNOBS = 32
    MAX_HEAP = 16 * 1048576
    MAX_SECONDS = 2.0
    PACKAGE = re.compile(r'^[A-Za-z][A-Za-z0-9_.]{0,95}$')
    MAIN = re.compile(r'^[A-Za-z_$][\w$]*(?:\.[A-Za-z_$][\w$]*)+$')
    SHA = re.compile(r'^[0-9a-f]{64}$')

    def __init__(self, directory):
        self.directory = os.path.realpath(directory)
        self._lock = threading.RLock()
        self._loaded = {}

    def _path(self, package):
        if not isinstance(package, str) or not self.PACKAGE.fullmatch(package) or '..' in package:
            raise DexNodeError('Invalid DEX package identifier')
        return os.path.join(self.directory, package + '.dex')

    def _index(self):
        filename = os.path.join(self.directory, 'index.json')
        if not os.path.isfile(filename):
            return {}
        if os.path.getsize(filename) > 65536:
            raise DexNodeError('DEX package index is too large')
        with open(filename, 'rb') as handle:
            data = json.loads(handle.read())
        if not isinstance(data, dict) or not isinstance(data.get('packages'), list):
            raise DexNodeError('Invalid DEX package index')
        entries = {}
        for entry in data['packages']:
            if not isinstance(entry, dict) or not self.PACKAGE.fullmatch(str(entry.get('pkg', ''))):
                raise DexNodeError('Invalid DEX package index entry')
            entries[entry['pkg']] = entry
        return entries

    def _write_index(self, entries):
        os.makedirs(self.directory, exist_ok=True)
        data = json.dumps({'packages': [entries[name] for name in sorted(entries)]},
                          separators=(',', ':'), ensure_ascii=False).encode('utf-8')
        if len(data) > 65536:
            raise DexNodeError('DEX package index is too large')
        _atomic(os.path.join(self.directory, 'index.json'), data)

    def _validate(self, main, encoded):
        if not isinstance(main, str) or not self.MAIN.fullmatch(main) or len(main) > 192:
            raise DexNodeError('Invalid DEX entry class')
        if not isinstance(encoded, bytes) or not 0 < len(encoded) <= self.MAX_BYTES:
            raise DexNodeError('DEX package exceeds file budget')
        if encoded[:4] == b'dex\n':
            self._header(encoded)
        elif encoded[:2] == b'PK':
            import io
            try:
                with zipfile.ZipFile(io.BytesIO(encoded)) as archive:
                    dex_files = [item for item in archive.infolist()
                                 if item.filename.startswith('classes') and item.filename.endswith('.dex')]
                    if not dex_files or len(dex_files) > 8 or sum(item.file_size for item in dex_files) > self.MAX_BYTES:
                        raise DexNodeError('DEX archive exceeds expanded file budget')
                    for item in dex_files:
                        with archive.open(item) as source:
                            self._header(source.read(128))
            except (zipfile.BadZipFile, OSError) as error:
                raise DexNodeError('Invalid DEX archive') from error
        from onegram.dex.format import DexFormatError, load_container
        try:
            files = load_container(encoded, main + '.dex')
        except (DexFormatError, ValueError, IndexError, OverflowError, UnicodeError, struct.error) as error:
            raise DexNodeError('Invalid DEX container: %s' % error) from error
        if sum(len(item.class_types()) for item in files) > self.MAX_CLASSES or sum(item.method_ids_size for item in files) > self.MAX_METHODS:
            raise DexNodeError('DEX code exceeds class or method budget')
        entry = 'L' + main.replace('.', '/') + ';'
        if not any(item.class_def(entry) is not None for item in files):
            raise DexNodeError('DEX entry class is not present')
        return files

    def _header(self, data):
        if len(data) < 112 or data[:4] != b'dex\n':
            raise DexNodeError('Invalid DEX header')
        count = struct.unpack_from('<11I', data, 56)
        if count[0] > 65536 or count[2] > 16384 or count[4] > 8192 or count[8] > self.MAX_METHODS:
            raise DexNodeError('DEX header exceeds parser memory budget')
        if count[10] > self.MAX_CLASSES:
            raise DexNodeError('DEX header exceeds class budget')

    def install(self, package, version, main, sha, name, encoded):
        path = self._path(package)
        if isinstance(version, bool) or not isinstance(version, int) or not 1 <= version <= 2147483647:
            raise DexNodeError('Invalid DEX package version')
        if not isinstance(name, str) or not 0 < len(name) <= 128:
            raise DexNodeError('Invalid DEX package name')
        computed = hashlib.sha256(encoded).hexdigest() if isinstance(encoded, bytes) else ''
        if not isinstance(sha, str) or not self.SHA.fullmatch(sha.lower()) or computed != sha.lower():
            raise DexNodeError('DEX SHA-256 does not match')
        self._validate(main, encoded)
        with self._lock:
            existing = self._index()
            if package in existing and existing[package]['version'] > version:
                raise DexNodeError('DEX package downgrade is not allowed')
            _atomic(path, encoded)
            existing[package] = {'pkg': package, 'version': version, 'main': main, 'sha': computed,
                                 'name': name, 'dex': os.path.basename(path)}
            self._write_index(existing)
            self._loaded.pop(package, None)
            return dict(existing[package])

    def installed(self):
        with self._lock:
            return [dict(entry) for entry in self._index().values()]

    def version_of(self, package):
        self._path(package)
        with self._lock:
            return int(self._index().get(package, {}).get('version', 0))

    def remove(self, package):
        path = self._path(package)
        with self._lock:
            entries = self._index()
            existed = entries.pop(package, None) is not None
            if not existed:
                return False
            self._write_index(entries)
            if os.path.isfile(path):
                os.unlink(path)
            self._loaded.pop(package, None)
            return True

    def _read(self, package):
        entry = self._index().get(package)
        if entry is None:
            raise DexNodeError('DEX package is not installed')
        with open(self._path(package), 'rb') as handle:
            data = handle.read(self.MAX_BYTES + 1)
        if hashlib.sha256(data).hexdigest() != entry.get('sha'):
            raise DexNodeError('Installed DEX SHA-256 mismatch')
        self._validate(entry['main'], data)
        return entry

    def load(self, package):
        self._path(package)
        with self._lock:
            if package in self._loaded:
                return tuple(copy.deepcopy(item) for item, _ in self._loaded[package].values())
            entry = self._read(package)
            from onegram.dex.node_runtime import load_nodes
            nodes = load_nodes(self._path(package), entry, self.MAX_NODES, self.MAX_KNOBS,
                               self.MAX_SECONDS, self.MAX_HEAP)
            self._loaded[package] = {item['id']: (item, node) for item, node in nodes}
            return tuple(copy.deepcopy(item) for item, node in nodes)

    def filter(self, package, identifier, bitmap, knobs):
        self._path(package)
        with self._lock:
            self.load(package)
            selected = self._loaded[package].get(identifier)
            if selected is None:
                raise DexNodeError('Unknown external DEX node')
            from onegram.dex.node_runtime import invoke_filter
            return invoke_filter(selected[1], bitmap, knobs, self.MAX_SECONDS, self.MAX_HEAP)
