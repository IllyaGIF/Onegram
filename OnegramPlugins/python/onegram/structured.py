import builtins
import hashlib
import importlib
import importlib.abc
import importlib.machinery
import importlib.util
import json
import os
import re
import shutil
import sys
import tempfile
import threading
import time
import types
import unicodedata
import weakref
import zipfile
import zlib

from onegram import paths
from onegram.settings_store import read_json, write_json_atomically

ARCHIVE_SUFFIXES = ('.elyx', '.eaf', '.elyx.zip', '.eaf.zip')
REFMAP_NAMES = ('refmap.yaml', 'refmap.yml', 'refmap.json')
METAINFO_NAMES = ('metainfo.yaml', 'metainfo.yml', 'metainfo.json')
NAMESPACE = 'ElyxPlugins'
RESERVED_ROOTS = {'android', 'androidx', 'base_plugin', 'client_utils', 'com', 'de', 'elyx', 'hook_utils', 'importlib',
                  'java', 'org', 'ui'}
DATA_SUFFIXES = ('.json', '.yaml', '.yml', '.txt')
MAX_ARCHIVE_MEMBERS = 4096
MAX_ARCHIVE_UNCOMPRESSED_BYTES = 128 * 1024 * 1024
MAX_ARCHIVE_MEMBER_BYTES = 64 * 1024 * 1024
MAX_METADATA_BYTES = 4 * 1024 * 1024
MAX_ARCHIVE_COMPRESSION_RATIO = 512
MAX_DATA_DEPTH = 96
MAX_DATA_NODES = 65536

_lock = threading.RLock()
_plugins_by_namespace = {}
_aliases_by_namespace = {}
_original_import = builtins.__import__


def memory_budget():
    try:
        physical = os.sysconf('SC_PHYS_PAGES') * os.sysconf('SC_PAGE_SIZE')
    except (ValueError, OSError, AttributeError):
        physical = 512 * 1024 * 1024
    return 12 * 1024 * 1024 if physical <= 768 * 1024 * 1024 else 48 * 1024 * 1024


def _resource_record(namespace):
    with _lock:
        return _plugins_by_namespace.get(namespace)


def _trim_data(record, preserve=None, force=False):
    modules = getattr(record, 'structured_data_modules', None)
    if modules is None:
        return
    for module in sorted(list(modules), key=lambda entry: entry.__dict__.get('_last_access', 0)):
        if module is preserve:
            continue
        if not force and record.structured_cached_bytes <= record.structured_memory_budget:
            break
        module._evict()


def trim_caches():
    with _lock:
        records = list(_plugins_by_namespace.values())
    for record in records:
        with record.lock:
            _trim_data(record, force=True)


def open_resource(record, relative):
    relative = _normalize_relative(relative)
    if not relative:
        raise StructuredPluginError('Resource path must not be empty')
    base = os.path.realpath(record.layout.root)
    target = os.path.realpath(os.path.join(base, *relative.split('/')))
    if not target.startswith(base + os.sep) or not os.path.isfile(target):
        raise StructuredPluginError('Resource is unavailable: ' + relative)
    return open(target, 'rb')


class StructuredPluginError(Exception):
    pass


def _yaml():
    try:
        import yaml
    except ImportError as error:
        raise StructuredPluginError('PyYAML is required to read YAML files in structured plugins') from error
    return yaml


def _validate_data_graph(value):
    active = set()
    stack = [(iter((value,)), None)]
    nodes = 0
    while stack:
        iterator, owner = stack[-1]
        try:
            item = next(iterator)
        except StopIteration:
            stack.pop()
            if owner is not None:
                active.remove(id(owner))
            continue
        nodes += 1
        if nodes > MAX_DATA_NODES:
            raise StructuredPluginError('Structured data exceeds its expansion limit')
        if isinstance(item, (dict, list, tuple)):
            if len(stack) > MAX_DATA_DEPTH:
                raise StructuredPluginError('Structured data exceeds its nesting limit')
            identifier = id(item)
            if identifier in active:
                raise StructuredPluginError('Recursive YAML data alias is not supported')
            active.add(identifier)
            children = iter(item.values()) if isinstance(item, dict) else iter(item)
            stack.append((children, item))
    return value


def load_yaml(data):
    yaml = _yaml()

    class PluginLoader(yaml.SafeLoader):
        yaml_implicit_resolvers = {
            key: [(tag, expression) for tag, expression in entries if tag != 'tag:yaml.org,2002:timestamp']
            for key, entries in yaml.SafeLoader.yaml_implicit_resolvers.items()
        }

    try:
        return _validate_data_graph(yaml.load(data, Loader=PluginLoader))
    except (yaml.YAMLError, RecursionError, MemoryError) as error:
        raise StructuredPluginError('Unable to parse YAML data: ' + str(error)) from error


def load_data(path, data):
    lowered = path.lower()
    if lowered.endswith('.json'):
        try:
            return _validate_data_graph(json.loads(data.decode('utf-8-sig')))
        except (json.JSONDecodeError, RecursionError, UnicodeError, MemoryError) as error:
            raise StructuredPluginError('Unable to parse JSON data: ' + str(error)) from error
    if lowered.endswith(('.yaml', '.yml')):
        try:
            return load_yaml(data.decode('utf-8-sig'))
        except UnicodeError as error:
            raise StructuredPluginError('Unable to decode YAML data: ' + str(error)) from error
    raise StructuredPluginError('Unsupported data file ' + path)


def is_archive(path):
    lowered = path.lower()
    if lowered.endswith(ARCHIVE_SUFFIXES):
        return True
    if not zipfile.is_zipfile(path):
        return False
    with zipfile.ZipFile(path) as archive:
        names = set(archive.namelist())
    return any(name in names for name in REFMAP_NAMES)


def _root_directory():
    return os.path.join(paths.get('plugins'), NAMESPACE)


def _libraries_directory():
    return os.path.join(paths.get('plugins'), 'elyx_local_libs')


def _archives_directory():
    return os.path.join(paths.get('plugins'), 'archives')


def installed_directories():
    from extera_utils.metadata_parser import STRUCTURED_ID
    root = _root_directory()
    if not os.path.isdir(root):
        return []
    return [os.path.join(root, name) for name in sorted(os.listdir(root)) if STRUCTURED_ID.fullmatch(name)
            and os.path.isdir(os.path.join(root, name)) and not os.path.islink(os.path.join(root, name))]


class _Source(object):
    def exists(self, relative):
        raise NotImplementedError

    def is_directory(self, relative):
        raise NotImplementedError

    def read(self, relative):
        raise NotImplementedError


class _ArchiveSource(_Source):
    def __init__(self, archive):
        _validate_archive(archive)
        self._archive = archive
        self._names = set(archive.namelist())
        self._directories = set()
        for name in self._names:
            parts = name.rstrip('/').split('/')
            for index in range(1, len(parts)):
                self._directories.add('/'.join(parts[:index]))
            if name.endswith('/'):
                self._directories.add(name.rstrip('/'))

    def exists(self, relative):
        relative = relative.strip('/')
        return relative in self._names or relative in self._directories

    def is_directory(self, relative):
        return relative.strip('/') in self._directories

    def read(self, relative):
        name = relative.strip('/')
        if self._archive.getinfo(name).file_size > MAX_METADATA_BYTES:
            raise StructuredPluginError('Plugin metadata exceeds its size limit: ' + name)
        return self._archive.read(name)


class _DirectorySource(_Source):
    def __init__(self, root):
        self._root = root

    def _path(self, relative):
        return os.path.join(self._root, *relative.strip('/').split('/'))

    def exists(self, relative):
        return os.path.exists(self._path(relative))

    def is_directory(self, relative):
        return os.path.isdir(self._path(relative))

    def read(self, relative):
        with open(self._path(relative), 'rb') as handle:
            return handle.read()


def _normalize_relative(value):
    text = str(value).replace('\\', '/').strip()
    while text.startswith('./'):
        text = text[2:]
    parts = [part for part in text.split('/') if part not in ('', '.')]
    if any(part == '..' for part in parts) or text.startswith('/'):
        raise StructuredPluginError('Path escapes the plugin root: %r' % value)
    return '/'.join(parts)


def read_refmap(source):
    for name in REFMAP_NAMES:
        if source.exists(name) and not source.is_directory(name):
            data = load_data(name, source.read(name))
            if data is None:
                data = {}
            if not isinstance(data, dict):
                raise StructuredPluginError('refmap must be a mapping')
            return dict(data), name
    raise StructuredPluginError('refmap.yml was not found at the archive root')


def _metainfo_path(source, refmap):
    explicit = refmap.get('metainfo')
    if explicit:
        path = _normalize_relative(explicit)
        if not source.exists(path):
            raise StructuredPluginError('Metainfo not found: ' + path)
        return path
    for name in METAINFO_NAMES:
        if source.exists(name):
            return name
    raise StructuredPluginError('Metainfo not found')


def _python_metadata(text, filename):
    import ast
    from onegram import source_parsing
    namespace = {}
    tree = source_parsing.parse(text, filename)
    for node in tree.body:
        if isinstance(node, ast.Assign):
            for target in node.targets:
                if isinstance(target, ast.Name):
                    try:
                        namespace[target.id] = ast.literal_eval(node.value)
                    except (ValueError, TypeError, SyntaxError):
                        continue
    return namespace


def read_metainfo(source, refmap):
    from extera_utils.metadata_parser import normalize_structured
    path = _metainfo_path(source, refmap)
    data = source.read(path)
    if path.lower().endswith('.py'):
        values = _python_metadata(data.decode('utf-8-sig'), path)
    else:
        values = load_data(path, data)
    if not isinstance(values, dict) or not values:
        raise StructuredPluginError('Metainfo must be a non-empty mapping')
    return normalize_structured(values), path


def _strings_path(source, refmap):
    explicit = refmap.get('strings')
    if explicit:
        path = _normalize_relative(explicit)
        if not source.exists(path):
            raise StructuredPluginError('Strings path not found: ' + path)
        return path
    return None


def _locale_of(filename):
    stem = filename.rsplit('/', 1)[-1]
    for suffix in ('.yaml', '.yml', '.json', '.py'):
        if stem.lower().endswith(suffix):
            stem = stem[:-len(suffix)]
            break
    if '_' in stem:
        return stem.rsplit('_', 1)[1] or 'en'
    return 'en'


def _python_strings(data, filename, execute_python):
    if not execute_python:
        import ast
        from onegram import source_parsing
        values = {}
        for statement in source_parsing.parse(data.decode('utf-8-sig'), filename).body:
            if isinstance(statement, ast.Assign):
                try:
                    value = ast.literal_eval(statement.value)
                except (ValueError, TypeError, SyntaxError, MemoryError, RecursionError):
                    continue
                for target in statement.targets:
                    if isinstance(target, ast.Name) and not target.id.startswith('_'):
                        values[target.id] = value
        return values
    namespace = {}
    exec(compile(data.decode('utf-8-sig'), filename, 'exec'), namespace)
    return {key: value for key, value in namespace.items() if not key.startswith('_') and not callable(value) and not isinstance(value, types.ModuleType)}


def _read_locale_file(source, path, execute_python=False):
    data = source.read(path)
    if path.lower().endswith('.py'):
        values = _python_strings(data, path, execute_python)
    else:
        values = load_data(path, data)
    return values if isinstance(values, dict) else {}


def read_strings_from_directory(directory, execute_python=False):
    catalog = {}
    if directory is None:
        return catalog
    if os.path.isfile(directory):
        catalog.setdefault(_locale_of(directory), {}).update(_read_locale_file(_DirectorySource(os.path.dirname(directory)), os.path.basename(directory), execute_python))
        return catalog
    for name in sorted(os.listdir(directory)):
        if name.lower().endswith(('.yaml', '.yml', '.json', '.py')):
            values = _read_locale_file(_DirectorySource(directory), name, execute_python)
            catalog.setdefault(_locale_of(name), {}).update(values)
    return catalog


def _current_language():
    from onegram import runtime
    language = runtime.config().get('language') or 'en'
    return language.replace('-', '_').split('_')[0].lower()


def resolve_description(metadata, catalog):
    description = metadata.get('description') or ''
    if '{' not in description or not catalog:
        return metadata
    from elyx import Strings
    strings = Strings(catalog)
    language = _current_language()

    def replace(match):
        key = match.group(1)
        return str(strings.get_with_locale(key, locale=language, default=key))
    import re
    resolved = re.sub(r'\{([A-Za-z0-9_.]+)\}', replace, description)
    result = dict(metadata)
    result['description'] = resolved
    return result


def inspect_archive(path):
    try:
        with zipfile.ZipFile(path) as archive:
            source = _ArchiveSource(archive)
            refmap, _ = read_refmap(source)
            metadata, _ = read_metainfo(source, refmap)
            catalog = {}
            strings_path = _strings_path(source, refmap)
            if strings_path is not None:
                if source.is_directory(strings_path):
                    names = sorted(name for name in source._names if name.startswith(strings_path + '/') and '/' not in name[len(strings_path) + 1:])
                else:
                    names = [strings_path]
                for name in names:
                    if name.lower().endswith(('.yaml', '.yml', '.json')):
                        catalog.setdefault(_locale_of(name), {}).update(_read_locale_file(source, name))
            _validate_declared(source, refmap)
    except (zipfile.BadZipFile, EOFError) as error:
        raise StructuredPluginError('Invalid plugin archive: ' + str(error)) from error
    return resolve_description(metadata, catalog)


def _validate_declared(source, refmap):
    for key in ('assets', 'strings', 'wheels'):
        value = refmap.get(key)
        if value:
            relative = _normalize_relative(value)
            if not source.exists(relative):
                raise StructuredPluginError('Declared %s path does not exist: %s' % (key, relative))
    main = _main_path(source, refmap)
    if main is None:
        raise StructuredPluginError('Main file not found')


def _main_path(source, refmap):
    explicit = refmap.get('main')
    if explicit:
        path = _normalize_relative(explicit)
        return path if source.exists(path) and not source.is_directory(path) else None
    for candidate in ('main.py', 'main.pyc'):
        if source.exists(candidate):
            return candidate
    return None


def _validate_archive(archive, allow_encrypted=False):
    members = archive.infolist()
    if len(members) > MAX_ARCHIVE_MEMBERS:
        raise StructuredPluginError('Plugin archive contains too many entries')
    total = 0
    names = set()
    for member in members:
        name = member.filename
        parts = name.rstrip('/').split('/')
        if not name or name.startswith('/') or '\\' in name or any(part in ('', '.', '..') or ':' in part or any(ord(char) < 32 for char in part) for part in parts):
            raise StructuredPluginError('Invalid plugin archive path: ' + name)
        normalized = '/'.join(parts)
        canonical = unicodedata.normalize('NFD', normalized).casefold()
        if canonical in names:
            raise StructuredPluginError('Duplicate plugin archive path: ' + name)
        names.add(canonical)
        if ((member.external_attr >> 16) & 0o170000) == 0o120000:
            raise StructuredPluginError('Symbolic links are not allowed in plugin archives: ' + name)
        if member.flag_bits & 1 and not allow_encrypted:
            raise StructuredPluginError('Plugin archive is password protected: ' + name)
        if member.file_size > MAX_ARCHIVE_MEMBER_BYTES:
            raise StructuredPluginError('Plugin archive entry exceeds its size limit: ' + name)
        if member.file_size > 256 * 1024 and member.file_size > MAX_ARCHIVE_COMPRESSION_RATIO * max(1, member.compress_size):
            raise StructuredPluginError('Plugin archive entry exceeds its compression ratio limit: ' + name)
        total += member.file_size
        if total > MAX_ARCHIVE_UNCOMPRESSED_BYTES:
            raise StructuredPluginError('Plugin archive exceeds its expanded size limit')


def is_encrypted(path):
    if not zipfile.is_zipfile(path):
        return False
    with zipfile.ZipFile(path) as archive:
        return any(member.flag_bits & 1 for member in archive.infolist())


def unlock_archive(path, password):
    descriptor, unlocked = tempfile.mkstemp(prefix='.unlocked-', dir=os.path.dirname(os.path.abspath(path)))
    try:
        with zipfile.ZipFile(path) as archive, os.fdopen(descriptor, 'wb') as output:
            _validate_archive(archive, allow_encrypted=True)
            archive.setpassword(str(password).encode('utf-8'))
            with zipfile.ZipFile(output, 'w', zipfile.ZIP_DEFLATED) as target:
                for member in archive.infolist():
                    entry = zipfile.ZipInfo(member.filename, member.date_time)
                    entry.compress_type = zipfile.ZIP_STORED if member.is_dir() else zipfile.ZIP_DEFLATED
                    entry.external_attr = member.external_attr
                    if member.is_dir():
                        target.writestr(entry, b'')
                        continue
                    try:
                        with archive.open(member) as source, target.open(entry, 'w') as extracted:
                            shutil.copyfileobj(source, extracted)
                    except (RuntimeError, zipfile.BadZipFile, zlib.error) as error:
                        if isinstance(error, NotImplementedError):
                            raise StructuredPluginError('Unsupported plugin archive encryption: ' + str(error)) from error
                        if member.flag_bits & 1:
                            return False
                        raise StructuredPluginError('Invalid plugin archive: ' + str(error)) from error
        os.replace(unlocked, path)
        return True
    finally:
        if os.path.exists(unlocked):
            os.remove(unlocked)


def _safe_extract(archive, destination):
    _validate_archive(archive)
    root = os.path.realpath(destination)
    for member in archive.infolist():
        name = member.filename.replace('\\', '/')
        if name.startswith('/') or any(part == '..' for part in name.split('/')):
            raise StructuredPluginError('Archive entry escapes the plugin root: ' + member.filename)
        target = os.path.realpath(os.path.join(destination, *[part for part in name.split('/') if part]))
        if target != root and not target.startswith(root + os.sep):
            raise StructuredPluginError('Archive entry escapes the plugin root: ' + member.filename)
        mode = (member.external_attr >> 16) & 0o170000
        if mode == 0o120000:
            raise StructuredPluginError('Symbolic links are not allowed in plugin archives: ' + member.filename)
        if name.endswith('/'):
            os.makedirs(target, exist_ok=True)
            continue
        os.makedirs(os.path.dirname(target), exist_ok=True)
        with archive.open(member) as source, open(target, 'wb') as output:
            shutil.copyfileobj(source, output)


def _installation_journal(identifier):
    directory = os.path.join(_root_directory(), '.transactions')
    os.makedirs(directory, exist_ok=True)
    return os.path.join(directory, identifier + '.json')


def recover_installation(identifier):
    journal = _installation_journal(identifier)
    transaction = read_json(journal, None)
    if not isinstance(transaction, dict) or transaction.get('id') != identifier:
        return
    previous_name = transaction.get('previous')
    archive_name = transaction.get('archive_previous')
    if previous_name is not None and (not isinstance(previous_name, str) or
                                      not previous_name.startswith('.' + identifier + '-') or
                                      os.path.basename(previous_name) != previous_name):
        return
    if archive_name is not None and (not isinstance(archive_name, str) or
                                     not archive_name.startswith('.' + identifier + '-') or
                                     os.path.basename(archive_name) != archive_name):
        return
    from onegram.plugins import KIND_STRUCTURED, _sha256
    destination = os.path.join(_root_directory(), identifier)
    previous = os.path.join(_root_directory(), previous_name) if previous_name else None
    archive_path = os.path.join(_archives_directory(), identifier + '.elyx')
    archive_previous = os.path.join(_archives_directory(), archive_name) if archive_name else None
    state = read_json(os.path.join(paths.get('data'), 'state.json'), {})
    entries = state.get('plugins', {}) if isinstance(state, dict) else {}
    entry = entries.get(identifier, {}) if isinstance(entries, dict) else {}
    approved = entry.get('approved_sha256') if isinstance(entry, dict) else None
    committed = bool(approved and approved == transaction.get('new_sha') and
                     os.path.isdir(destination) and _sha256(KIND_STRUCTURED, destination) == approved and
                     os.path.isfile(archive_path))
    if not committed:
        if previous is not None and os.path.isdir(previous):
            if os.path.exists(destination):
                shutil.rmtree(destination)
            os.replace(previous, destination)
        elif os.path.isdir(destination) and _sha256(KIND_STRUCTURED, destination) != transaction.get('old_sha'):
            shutil.rmtree(destination)
        if archive_previous is not None and os.path.isfile(archive_previous):
            os.replace(archive_previous, archive_path)
        elif archive_name is None and os.path.isfile(archive_path):
            os.remove(archive_path)
    if previous is not None and os.path.isdir(previous):
        shutil.rmtree(previous)
    if archive_previous is not None and os.path.isfile(archive_previous):
        os.remove(archive_previous)
    os.remove(journal)


def recover_installations(lock_for=None):
    from extera_utils.metadata_parser import STRUCTURED_ID
    directory = os.path.join(_root_directory(), '.transactions')
    if not os.path.isdir(directory):
        return
    for name in sorted(os.listdir(directory)):
        if name.endswith('.json') and STRUCTURED_ID.fullmatch(name[:-5]):
            if lock_for is None:
                recover_installation(name[:-5])
            else:
                with lock_for(name[:-5]):
                    recover_installation(name[:-5])


def cleanup_installation_staging(lock_for):
    for directory in (_root_directory(), _archives_directory()):
        if not os.path.isdir(directory):
            continue
        for name in os.listdir(directory):
            match = re.fullmatch(r'\.([A-Za-z0-9_]{2,32})-[a-z0-9_]{8}', name)
            if match is None:
                continue
            with lock_for(match.group(1)):
                if os.path.exists(_installation_journal(match.group(1))):
                    continue
                target = os.path.join(directory, name)
                if os.path.islink(target) or os.path.isfile(target):
                    os.remove(target)
                elif os.path.isdir(target):
                    shutil.rmtree(target)


def install_archive(path, expected_sha256=None, transactional=False):
    original_digest = hashlib.sha256()
    with open(path, 'rb') as source:
        for block in iter(lambda: source.read(65536), b''):
            original_digest.update(block)
    metadata = inspect_archive(path)
    identifier = metadata['id']
    destination = os.path.join(_root_directory(), identifier)
    os.makedirs(_root_directory(), exist_ok=True)
    os.makedirs(_archives_directory(), exist_ok=True)
    staging = tempfile.mkdtemp(prefix='.' + identifier + '-', dir=_root_directory())
    staged_archive = None
    previous = None
    archive_previous = None
    journal = None
    moved = False
    succeeded = False
    try:
        descriptor, staged_archive = tempfile.mkstemp(prefix='.' + identifier + '-', dir=_archives_directory())
        with os.fdopen(descriptor, 'wb') as output, open(path, 'rb') as source:
            shutil.copyfileobj(source, output)
        digest = hashlib.sha256()
        with open(staged_archive, 'rb') as source:
            for block in iter(lambda: source.read(65536), b''):
                digest.update(block)
        if digest.digest() != original_digest.digest() or expected_sha256 is not None and digest.hexdigest() != expected_sha256:
            raise StructuredPluginError('Plugin archive changed during installation; inspect it again')
        with zipfile.ZipFile(staged_archive) as archive:
            _safe_extract(archive, staging)
        checked = read_layout(staging)
        if checked.metadata['id'] != identifier:
            raise StructuredPluginError('Plugin identifier changed during installation')
        if transactional:
            from onegram.plugins import KIND_STRUCTURED, _sha256
            old_sha = _sha256(KIND_STRUCTURED, destination) if os.path.isdir(destination) else None
            if os.path.isdir(destination):
                previous = tempfile.mkdtemp(prefix='.' + identifier + '-', dir=_root_directory())
                os.rmdir(previous)
            archive_path = os.path.join(_archives_directory(), identifier + '.elyx')
            if os.path.isfile(archive_path):
                descriptor, archive_previous = tempfile.mkstemp(prefix='.' + identifier + '-', suffix='.previous',
                                                                 dir=_archives_directory())
                os.close(descriptor)
                os.remove(archive_previous)
            journal = _installation_journal(identifier)
            write_json_atomically(journal, {'id': identifier,
                                           'previous': os.path.basename(previous) if previous else None,
                                           'archive_previous': os.path.basename(archive_previous) if archive_previous else None,
                                           'old_sha': old_sha,
                                           'new_sha': None})
        if os.path.exists(destination):
            if previous is None:
                previous = tempfile.mkdtemp(prefix='.' + identifier + '-', dir=_root_directory())
                os.rmdir(previous)
            os.rename(destination, previous)
        try:
            if archive_previous is not None:
                os.replace(archive_path, archive_previous)
            os.replace(staging, destination)
            moved = True
            record = record_from_directory(destination)
            os.replace(staged_archive, os.path.join(_archives_directory(), identifier + '.elyx'))
            if transactional:
                transaction = read_json(journal, {})
                transaction['new_sha'] = _sha256(KIND_STRUCTURED, destination)
                write_json_atomically(journal, transaction)
        except BaseException:
            if moved:
                os.rename(destination, staging)
            if previous is not None:
                os.rename(previous, destination)
                previous = None
            raise
        succeeded = True
        return record
    finally:
        if os.path.isdir(staging):
            shutil.rmtree(staging, ignore_errors=True)
        if staged_archive is not None and os.path.exists(staged_archive):
            os.remove(staged_archive)
        if transactional and journal is not None and not succeeded:
            recover_installation(identifier)
        if succeeded and not transactional and previous is not None and os.path.isdir(previous):
            try:
                shutil.rmtree(previous)
            except OSError as error:
                from onegram import sink
                sink.write(5, 'pysdk', 'Unable to remove replaced plugin directory %s: %s' % (previous, error))


def remove_installation(record):
    shutil.rmtree(record.path, ignore_errors=True)
    shutil.rmtree(os.path.join(_libraries_directory(), record.id), ignore_errors=True)
    try:
        os.remove(os.path.join(_archives_directory(), record.id + '.elyx'))
    except FileNotFoundError:
        pass


class StructuredLayout(object):
    def __init__(self, root, refmap, metadata, metainfo_path):
        self.root = root
        self.refmap = refmap
        self.metadata = metadata
        self.metainfo_path = metainfo_path
        source = _DirectorySource(root)
        main = _main_path(source, refmap)
        if main is None:
            raise StructuredPluginError('Main file not found')
        self.main = main
        assets = refmap.get('assets')
        if assets:
            self.assets = os.path.join(root, *_normalize_relative(assets).split('/'))
        elif os.path.isdir(os.path.join(root, 'assets')):
            self.assets = os.path.join(root, 'assets')
        else:
            self.assets = None
        strings = refmap.get('strings')
        self.strings = os.path.join(root, *_normalize_relative(strings).split('/')) if strings else None
        wheels = refmap.get('wheels')
        self.wheels = os.path.join(root, *_normalize_relative(wheels).split('/')) if wheels else None

    @property
    def main_path(self):
        return os.path.join(self.root, *self.main.split('/'))

    @property
    def search_paths(self):
        result = [self.root]
        main_directory = os.path.dirname(self.main_path)
        while True:
            if not os.path.exists(os.path.join(main_directory, '__init__.py')) and not os.path.exists(os.path.join(main_directory, '__init__.pyc')):
                break
            parent = os.path.dirname(main_directory)
            if parent == main_directory or not parent.startswith(self.root):
                break
            main_directory = parent
        if main_directory not in result:
            result.append(main_directory)
        code_directory = os.path.dirname(self.main_path)
        if code_directory not in result:
            result.append(code_directory)
        return result


def read_layout(directory):
    source = _DirectorySource(directory)
    refmap, _ = read_refmap(source)
    metadata, metainfo_path = read_metainfo(source, refmap)
    return StructuredLayout(directory, refmap, metadata, metainfo_path)


def record_from_directory(directory):
    from onegram.plugins import KIND_STRUCTURED, PluginRecord
    layout = read_layout(directory)
    catalog = read_strings_from_directory(layout.strings) if layout.strings else {}
    metadata = resolve_description(layout.metadata, catalog)
    record = PluginRecord(KIND_STRUCTURED, metadata, directory)
    record.layout = layout
    return record


def namespace_for(record):
    return NAMESPACE + '.' + record.id


def _module_name_for_main(layout, namespace):
    relative = os.path.relpath(layout.main_path, layout.root).replace(os.sep, '/')
    stem = relative.rsplit('.', 1)[0]
    return namespace + '.' + stem.replace('/', '.')


class _DataModule(types.ModuleType):
    def _data(self):
        record = _resource_record(self.__dict__['_namespace'])
        if record is not None:
            with record.lock:
                return self._locked_data()
        return self._locked_data()

    def _locked_data(self):
        with self.__dict__['_data_lock']:
            values = self.__dict__.get('__data__')
            if values is None:
                path = self.__dict__['__file__']
                with open(path, 'rb') as handle:
                    data = handle.read()
                if path.lower().endswith('.txt'):
                    content = data.decode('utf-8-sig')
                    values = {'content': content}
                else:
                    from elyx import LazyDict
                    wrapped = LazyDict.wrap(load_data(path, data))
                    values = wrapped if isinstance(wrapped, dict) else {'value': wrapped}
                cost = max(len(data), len(data) * 3)
                record = _resource_record(self.__dict__['_namespace'])
                if record is not None:
                    with record.lock:
                        record.structured_data_modules.add(self)
                        record.structured_cached_bytes += cost
                        record.structured_peak_bytes = max(record.structured_peak_bytes, record.structured_cached_bytes)
                        if record.structured_cached_bytes > record.structured_memory_budget:
                            from onegram import sink
                            sink.write(5, 'pysdk', 'PLUGINMEM warning id=%s cached_kb=%d budget_kb=%d' % (
                                record.id, record.structured_cached_bytes // 1024, record.structured_memory_budget // 1024))
                            _trim_data(record, preserve=self)
                self.__dict__['__data__'] = values
                self.__dict__['_data_cost'] = cost
            self.__dict__['_last_access'] = time.monotonic()
            return values

    def _evict(self):
        with self.__dict__['_data_lock']:
            if '__data__' not in self.__dict__:
                return
            self.__dict__.pop('__data__')
            cost = self.__dict__.pop('_data_cost', 0)
            record = _resource_record(self.__dict__['_namespace'])
            if record is not None:
                record.structured_cached_bytes = max(0, record.structured_cached_bytes - cost)

    def __getattr__(self, key):
        if key == '__all__':
            return [name for name in self._data() if isinstance(name, str) and name.isidentifier() and not name.startswith('_')]
        if key.startswith('__'):
            raise AttributeError(key)
        values = self._data()
        if key in values and isinstance(key, str) and key.isidentifier():
            return values[key]
        raise AttributeError(key)

    def __getitem__(self, key):
        return self._data()[key]

    def get(self, key, default=None):
        return self._data().get(key, default)

    def __contains__(self, key):
        return key in self._data()

    def keys(self):
        return self._data().keys()

    def items(self):
        return self._data().items()


class _DataLoader(importlib.abc.Loader):
    def __init__(self, path, namespace):
        self._path = path
        self._namespace = namespace

    def create_module(self, spec):
        return _DataModule(spec.name)

    def exec_module(self, module):
        module.__file__ = self._path
        module.__dict__['_namespace'] = self._namespace
        module.__dict__['_data_lock'] = threading.RLock()


class _StructuredFinder(importlib.abc.MetaPathFinder):
    def find_spec(self, fullname, path=None, target=None):
        if '.' in fullname and not fullname.startswith(NAMESPACE + '.'):
            top = fullname.partition('.')[0]
            namespace = NAMESPACE + '.' + top
            if namespace in sys.modules and sys.modules.get(top) is sys.modules[namespace]:
                return _alias_finder.find_spec(fullname, path, target)
        spec = self._find_spec(fullname, path)
        if spec is not None and spec.loader is not None and len(fullname.split('.')) > 2:
            _stamping_exec(spec.loader, '.'.join(fullname.split('.')[:2]))
        return spec

    def _find_spec(self, fullname, path):
        if not fullname.startswith(NAMESPACE + '.') and fullname != NAMESPACE:
            return None
        if fullname == NAMESPACE:
            spec = importlib.machinery.ModuleSpec(fullname, None, is_package=True)
            spec.submodule_search_locations = []
            return spec
        parts = fullname.split('.')
        namespace = '.'.join(parts[:2])
        with _lock:
            record = _plugins_by_namespace.get(namespace)
        if record is None:
            return None
        layout = record.layout
        if len(parts) == 2:
            spec = importlib.machinery.ModuleSpec(fullname, None, is_package=True)
            spec.submodule_search_locations = list(layout.search_paths)
            return spec
        name = parts[-1]
        directories = path if path is not None else layout.search_paths
        for directory in directories:
            package_directory = os.path.join(directory, name)
            if os.path.isdir(package_directory):
                for initial in ('__init__.py', '__init__.pyc'):
                    candidate = os.path.join(package_directory, initial)
                    if os.path.isfile(candidate):
                        loader = importlib.machinery.SourceFileLoader(fullname, candidate) if initial.endswith('.py') else importlib.machinery.SourcelessFileLoader(fullname, candidate)
                        return importlib.util.spec_from_file_location(fullname, candidate, loader=loader, submodule_search_locations=[package_directory])
            source = os.path.join(directory, name + '.py')
            if os.path.isfile(source):
                return importlib.util.spec_from_file_location(fullname, source, loader=importlib.machinery.SourceFileLoader(fullname, source))
            compiled = os.path.join(directory, name + '.pyc')
            if os.path.isfile(compiled):
                return importlib.util.spec_from_file_location(fullname, compiled, loader=importlib.machinery.SourcelessFileLoader(fullname, compiled))
            for suffix in DATA_SUFFIXES:
                data = os.path.join(directory, name + suffix)
                if os.path.isfile(data):
                    return importlib.util.spec_from_file_location(fullname, data, loader=_DataLoader(data, namespace))
        for directory in directories:
            package_directory = os.path.join(directory, name)
            if os.path.isdir(package_directory):
                spec = importlib.machinery.ModuleSpec(fullname, None, is_package=True)
                spec.submodule_search_locations = [package_directory]
                return spec
        return None


_finder = _StructuredFinder()


class _AliasLoader(importlib.abc.Loader):
    def __init__(self, name, canonical, namespace):
        self._name = name
        self._canonical = canonical
        self._namespace = namespace

    def create_module(self, spec):
        module = importlib.import_module(self._canonical)
        self._attributes = {key: module.__dict__[key] for key in ('__name__', '__package__', '__spec__', '__loader__', '__path__') if key in module.__dict__}
        return module

    def exec_module(self, module):
        module.__dict__.update(self._attributes)
        with _lock:
            _aliases_by_namespace.setdefault(self._namespace, {})[self._name] = module


class _AliasFinder(importlib.abc.MetaPathFinder):
    def find_spec(self, fullname, path=None, target=None):
        top = fullname.partition('.')[0]
        if _reserved_root(top):
            return None
        namespace = NAMESPACE + '.' + top
        with _lock:
            if namespace not in _plugins_by_namespace:
                return None
        canonical = NAMESPACE + '.' + fullname
        original = _finder._find_spec(canonical, path)
        if original is None:
            return None
        package = original.submodule_search_locations is not None
        spec = importlib.machinery.ModuleSpec(fullname, _AliasLoader(fullname, canonical, namespace), is_package=package)
        if package:
            spec.submodule_search_locations = list(original.submodule_search_locations)
        return spec


_alias_finder = _AliasFinder()


def _reserved_root(name):
    return name in RESERVED_ROOTS or name == NAMESPACE or name in sys.builtin_module_names or name in getattr(sys, 'stdlib_module_names', ())


def _normal_root_exists(name):
    return name in sys.modules or _reserved_root(name) or importlib.machinery.PathFinder.find_spec(name) is not None


def _local_root_exists(record, top):
    cached = getattr(record, '_structured_root_cache', None)
    if cached is None:
        cached = record._structured_root_cache = {}
    if top in cached:
        return cached[top]
    for directory in record.layout.search_paths:
        if os.path.isdir(os.path.join(directory, top)):
            cached[top] = True
            return True
        for suffix in ('.py', '.pyc') + DATA_SUFFIXES:
            if os.path.isfile(os.path.join(directory, top + suffix)):
                cached[top] = True
                return True
    cached[top] = False
    return False


def _structured_import(name, globals=None, locals=None, fromlist=(), level=0):
    if level == 0 and globals is not None and name:
        namespace = globals.get('__elyx_namespace__')
        if namespace is not None:
            top = name.partition('.')[0]
            if not _reserved_root(top):
                with _lock:
                    record = _plugins_by_namespace.get(namespace)
                if record is not None and _local_root_exists(record, top) and not _normal_root_exists(top):
                    module = importlib.import_module(namespace + '.' + name)
                    if fromlist:
                        return importlib._bootstrap._handle_fromlist(module, fromlist, _structured_import)
                    return sys.modules[namespace + '.' + top]
    return _original_import(name, globals, locals, fromlist, level)


def _install_hooks():
    if _finder not in sys.meta_path:
        sys.meta_path.insert(0, _finder)
    if _alias_finder not in sys.meta_path:
        sys.meta_path.append(_alias_finder)
    if builtins.__import__ is not _structured_import:
        builtins.__import__ = _structured_import


def _stamp_module(module, namespace):
    module.__dict__.setdefault('__elyx_namespace__', namespace)


def _stamping_exec(loader, namespace):
    original = loader.exec_module

    def exec_module(module):
        _stamp_module(module, namespace)
        return original(module)
    loader.exec_module = exec_module
    return loader


def import_local(record, name, package=None):
    namespace = namespace_for(record)
    if package:
        resolved = importlib.util.resolve_name(name, package) if name.startswith('.') else name
    else:
        resolved = name
    top = resolved.partition('.')[0]
    if _local_root_exists(record, top) and not _normal_root_exists(top):
        return importlib.import_module(namespace + '.' + resolved)
    return importlib.import_module(name, package)


def _clear_modules(namespace):
    prefix = namespace + '.'
    modules = {name: module for name, module in list(sys.modules.items()) if name == namespace or name.startswith(prefix)}
    for name, module in _aliases_by_namespace.pop(namespace, {}).items():
        if sys.modules.get(name) is module:
            modules[name] = module
    for name in sorted(modules, key=lambda value: value.count('.'), reverse=True):
        module = modules[name]
        if sys.modules.get(name) is not module:
            continue
        parent_name, _, child = name.rpartition('.')
        parent = sys.modules.get(parent_name) if parent_name else None
        if parent is not None and parent.__dict__.get(child) is module:
            del parent.__dict__[child]
        del sys.modules[name]


def register(record):
    namespace = namespace_for(record)
    with _lock:
        record._structured_root_cache = {}
        if not record.structured_memory_budget:
            record.structured_memory_budget = memory_budget()
        previous = _plugins_by_namespace.get(namespace)
        if previous is not None and previous is not record:
            _clear_modules(namespace)
        _plugins_by_namespace[namespace] = record
        _install_hooks()
    importlib.invalidate_caches()


def unregister(record):
    namespace = namespace_for(record)
    with _lock:
        if _plugins_by_namespace.get(namespace) is record:
            _clear_modules(namespace)
            del _plugins_by_namespace[namespace]
            record._structured_root_cache = {}
    importlib.invalidate_caches()


def _prepare_wheels(record):
    layout = record.layout
    if not layout.wheels or not os.path.isdir(layout.wheels):
        return []
    target_root = os.path.join(_libraries_directory(), record.id)
    os.makedirs(target_root, exist_ok=True)
    wheels = sorted(name for name in os.listdir(layout.wheels) if name.endswith('.whl') and os.path.isfile(os.path.join(layout.wheels, name)))
    wanted = {name[:-4] for name in wheels}
    for existing in os.listdir(target_root):
        if existing not in wanted:
            shutil.rmtree(os.path.join(target_root, existing), ignore_errors=True)
    result = []
    for name in wheels:
        stem = name[:-4]
        destination = os.path.join(target_root, stem)
        if not os.path.isdir(destination):
            staging = destination + '.extracting'
            shutil.rmtree(staging, ignore_errors=True)
            os.makedirs(staging)
            try:
                with zipfile.ZipFile(os.path.join(layout.wheels, name)) as archive:
                    _safe_extract(archive, staging)
                os.replace(staging, destination)
            except BaseException:
                shutil.rmtree(staging, ignore_errors=True)
                raise
        result.append(destination)
    return result


def execute(record):
    from onegram import elyx_environment
    register(record)
    layout = record.layout
    namespace = namespace_for(record)
    wheel_paths = _prepare_wheels(record)
    for path in wheel_paths:
        if path not in sys.path:
            sys.path.append(path)
    record.wheel_paths = wheel_paths
    record.environment = elyx_environment.build(record)
    importlib.invalidate_caches()
    importlib.import_module(NAMESPACE)
    importlib.import_module(namespace)
    module_name = _module_name_for_main(layout, namespace)
    try:
        module = importlib.import_module(module_name)
    except BaseException:
        release(record)
        raise
    return module


def release(record):
    namespace = namespace_for(record)
    with record.lock:
        _trim_data(record, force=True)
    with _lock:
        if _plugins_by_namespace.get(namespace) is record:
            _clear_modules(namespace)
    for path in getattr(record, 'wheel_paths', ()):
        while path in sys.path:
            sys.path.remove(path)
    record.wheel_paths = []
    importlib.invalidate_caches()


def record_for_namespace(namespace):
    with _lock:
        return _plugins_by_namespace.get(namespace)
