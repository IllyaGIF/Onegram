import collections
import copy
import gc
import hashlib
import importlib.machinery
import importlib.util
import os
import re
import shutil
import sys
import tempfile
import threading
import time
import traceback
import weakref

from onegram import events, paths, scope, versions
from onegram.settings_store import read_json, shared_store, write_json_atomically

STATE_DISABLED = 'disabled'
STATE_LOADING = 'loading'
STATE_LOADED = 'loaded'
STATE_ERROR = 'error'
STATE_REVIEW = 'review'

KIND_FILE = 'file'
KIND_STRUCTURED = 'structured'

INTERRUPTED_LOAD_LIMIT = 2
DISCOVERY_WAIT = 15.0
INSPECTION_CACHE_SIZE = 4
LOAD_TIMEOUTS_KEY = 'load_timeouts'
INTERRUPTED_LOADS_KEY = 'interrupted_loads'

_manager = None
_manager_lock = threading.Lock()


def _compact_plugin_gc(stage):
    gc.set_threshold(1400, 12, 12)
    started = time.perf_counter()
    collected = gc.collect()
    collected_ms = (time.perf_counter() - started) * 1000
    frozen = 0.0
    if hasattr(gc, 'freeze'):
        freezing = time.perf_counter()
        gc.freeze()
        frozen = (time.perf_counter() - freezing) * 1000
    from onegram import sink
    sink.write(4, 'pysdk', 'PLUGINGC stage=%s collected=%d collect_ms=%.2f freeze_ms=%.2f threshold=1400,12,12' % (
        stage, collected, collected_ms, frozen))


def _peak_rss():
    try:
        import resource
        return resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
    except (ImportError, OSError, AttributeError):
        return 0


class PluginError(Exception):
    pass


def _sha256(kind, path):
    digest = hashlib.sha256()
    if kind == KIND_FILE:
        if os.path.islink(path):
            raise PluginError('Plugin file is a symbolic link')
        with open(path, 'rb') as source:
            for block in iter(lambda: source.read(65536), b''):
                digest.update(block)
        return digest.hexdigest()
    if os.path.islink(path):
        raise PluginError('Plugin directory is a symbolic link')
    if not os.path.isdir(path):
        raise PluginError('Plugin directory is missing: ' + path)

    def fail(error):
        raise error

    for directory, subdirectories, files in os.walk(path, onerror=fail):
        for name in subdirectories + files:
            if os.path.islink(os.path.join(directory, name)):
                raise PluginError('Plugin contains a symbolic link: ' + name)
        subdirectories[:] = sorted(name for name in subdirectories if name != '__pycache__')
        for name in sorted(files):
            relative = os.path.relpath(os.path.join(directory, name), path).replace(os.sep, '/').encode('utf-8')
            digest.update(len(relative).to_bytes(4, 'big'))
            digest.update(relative)
            with open(os.path.join(directory, name), 'rb') as source:
                size = os.fstat(source.fileno()).st_size
                digest.update(size.to_bytes(8, 'big'))
                consumed = 0
                for block in iter(lambda: source.read(65536), b''):
                    digest.update(block)
                    consumed += len(block)
                if consumed != size:
                    raise PluginError('Plugin file changed while computing its checksum: ' + name)
    return digest.hexdigest()


def _limitations(report):
    from onegram import packages
    from onegram.hook_bridges import is_bridged
    unbridged = sorted({hook['target'] for hook in report.hooks
                        if hook['kind'] == 'android_method' and not hook['target'].startswith('<dynamic>')
                        and not is_bridged(hook['target'])})
    dynamic = sum(1 for hook in report.hooks
                  if hook['kind'] == 'android_method' and hook['target'].startswith('<dynamic>'))
    result = []
    if unbridged:
        result.append({'code': 'unbridged_android_hooks', 'details': unbridged})
    if dynamic:
        result.append({'code': 'dynamic_android_hooks', 'details': [str(dynamic)]})
    if any(value.startswith(('dex_', 'DexClassLoader', 'InMemoryDexClassLoader')) for value in report.embedded_code):
        result.append({'code': 'interpreted_dex', 'details': list(report.embedded_code)})
    missing = packages.missing_bundled(report.metadata.get('requirements') or ())
    if missing:
        result.append({'code': 'external_requirements', 'details': missing})
    return result


class _MetadataCache:
    def __init__(self, path):
        from extera_utils.metadata_parser import parser_fingerprint
        self._path = path
        self._fingerprint = parser_fingerprint()
        stored = read_json(path, {})
        entries = stored.get('entries') if isinstance(stored, dict) and stored.get('fingerprint') == self._fingerprint else None
        self._entries = entries if isinstance(entries, dict) else {}
        self._current = {}
        self._dirty = False

    def metadata(self, path):
        from extera_utils.metadata_parser import parse_metadata
        name = os.path.basename(path)
        status = os.stat(path)
        signature = [status.st_size, status.st_mtime_ns, status.st_ino]
        entry = self._entries.get(name)
        if isinstance(entry, dict) and entry.get('signature') == signature and isinstance(entry.get('metadata'), dict):
            self._current[name] = entry
            return copy.deepcopy(entry['metadata'])
        with open(path, 'rb') as handle:
            metadata = parse_metadata(handle.read(), name)
        self._current[name] = {'signature': signature, 'metadata': copy.deepcopy(metadata)}
        self._dirty = True
        return metadata

    def flush(self):
        if not self._dirty and self._current.keys() == self._entries.keys():
            return
        try:
            write_json_atomically(self._path, {'fingerprint': self._fingerprint, 'entries': self._current})
        except (OSError, TypeError, ValueError):
            pass


class PluginRecord(object):
    def __init__(self, kind, metadata, path):
        from log_utils import Logger
        from onegram.platforms import platform_for_metadata
        self.kind = kind
        self.platform = platform_for_metadata(metadata)
        self.metadata = metadata
        self.path = path
        self.state = STATE_DISABLED
        self.error = None
        self.instance = None
        self.module = None
        self.environment = None
        self.logger = Logger('plugin.' + metadata['id'])
        self.settings = shared_store(os.path.join(paths.get('settings'), metadata['id'] + '.json'))
        self.files = set()
        self.cleanups = []
        self.lock = threading.RLock()
        self.thread_lock = threading.RLock()
        self.java_threads = weakref.WeakSet()
        self.thread_generation = object()
        self.thread_stopping = False
        self.stop_event = threading.Event()
        self.manager = None
        self.failures = {}
        self.quarantined = False
        self.quarantine_token = None
        self.unbridged_hooks = set()
        self.bridged_hooks = set()
        self.blocked_capabilities = set()
        self.suspended_hooks = {}
        self.render_hook_times = {}
        self._inspection_hash = None
        self._inspection = None
        self.structured_memory_budget = 0
        self.structured_cached_bytes = 0
        self.structured_peak_bytes = 0
        self.structured_data_modules = weakref.WeakSet()

    @property
    def id(self):
        return self.metadata['id']

    @property
    def enabled(self):
        return (self.manager or manager()).is_enabled(self.id)

    @property
    def loaded(self):
        return self.state == STATE_LOADED

    @property
    def is_structured(self):
        return self.kind == KIND_STRUCTURED

    @property
    def main_module_name(self):
        if self.module is None:
            return None
        spec = getattr(self.module, '__spec__', None)
        return spec.name if spec is not None else None

    def describe(self, analyze=True):
        metadata = self.metadata
        details = {
            'id': self.id,
            'name': metadata['name'],
            'description': metadata.get('description') or '',
            'author': metadata.get('author') or '',
            'version': metadata.get('version') or '',
            'icon': metadata.get('icon') or '',
            'kind': self.kind,
            'platform': self.platform,
            'enabled': self.enabled,
            'state': self.state,
            'error': self.error or '',
            'has_settings': self.has_settings(),
            'requirements': list(metadata.get('requirements') or []),
            'metadata': dict(metadata),
            'unbridged_hooks': {'count': len(self.unbridged_hooks), 'bridged': len(self.bridged_hooks),
                                'examples': sorted(self.unbridged_hooks)[:20]},
            'suspended_hooks': {'count': len(self.suspended_hooks), 'details': list(self.suspended_hooks.values())},
            'allow_slow_render': bool(self.settings.get('allow_slow_render', False)),
            'expensive_request_interceptors': {
                'count': (self.manager or _manager).hooks.expensive_request_count(self) if (self.manager or _manager) is not None else 0,
                'warning': 'Callable request predicates execute in Python for every network request'
            },
        }
        owner = self.manager or _manager
        if owner is not None:
            details.update(owner._describe_trust(self, analyze=analyze))
        return details

    def has_settings(self):
        if self.instance is None:
            return False
        if self.platform == 'onegram':
            from onegram_sdk.plugin import Plugin
            return type(self.instance).create_settings is not Plugin.create_settings
        from base_plugin import BasePlugin
        return type(self.instance).create_settings is not BasePlugin.create_settings

    def add_cleanup(self, cleanup):
        with self.lock:
            self.cleanups.append(cleanup)

    def remove_cleanup(self, cleanup):
        with self.lock:
            try:
                self.cleanups.remove(cleanup)
            except ValueError:
                pass


def manager():
    global _manager
    with _manager_lock:
        if _manager is None:
            _manager = PluginManager()
        return _manager


def record_for_instance(instance):
    record = instance.__dict__.get('_onegram_record')
    if record is None:
        raise PluginError('This plugin object is not managed by the plugin engine')
    return record


def plugin_for_file(filename):
    if _manager is None or not filename:
        return None
    return _manager.record_for_file(filename)


def current_plugin():
    frame = sys._getframe(1)
    while frame is not None:
        record = plugin_for_file(frame.f_code.co_filename)
        if record is not None:
            return record
        frame = frame.f_back
    return None


def open_resource(relative, record=None):
    target = record or current_plugin()
    if target is None or target.kind != KIND_STRUCTURED:
        raise PluginError('Resources are only available within a structured plugin')
    from onegram import structured
    return structured.open_resource(target, relative)


class PluginManager(object):
    def __init__(self):
        from onegram.hooks import HookRegistry
        from onegram.menus import MenuRegistry
        self._lock = threading.RLock()
        self._records = {}
        self._files = {}
        self._file_records = {}
        self._state_path = os.path.join(paths.get('data'), 'state.json')
        self._loading_path = os.path.join(paths.get('data'), 'loading.json')
        self._state = self._read_state()
        self._loading_ids = set()
        self._operation_locks = weakref.WeakValueDictionary()
        self._scan_cache = None
        self._inspections = collections.OrderedDict()
        self._discovered = threading.Event()
        self._discovered.set()
        self.hooks = HookRegistry(self)
        self.menus = MenuRegistry(self)

    def record_success(self, record, key):
        with self._lock:
            if not record.quarantined:
                record.failures.pop(key, None)

    def record_failure(self, record, operation, error, key):
        from onegram import execution, runtime
        with self._lock:
            if record.quarantined or record.state not in (STATE_LOADING, STATE_LOADED):
                return
            record.failures[key] = record.failures.get(key, 0) + 1
            if record.failures[key] < execution.FAILURE_LIMIT:
                return
            record.quarantined = True
            token = object()
            record.quarantine_token = token
            record.state = STATE_ERROR
            record.error = '%s failed: %s: %s' % (operation, type(error).__name__, error)
            persistent = not isinstance(error, execution.PluginTimeoutError)
            if persistent:
                self._state['plugins'].setdefault(record.id, {})['enabled'] = False
                self._write_state()
        if persistent:
            record.logger.error('Plugin disabled: %s', record.error)
        else:
            record.logger.error('Plugin suspended until the next launch: %s', record.error)
        self.hooks.refresh()
        self.menus.refresh()
        self._post_failure(record, operation, record.error)
        events.post('changed')
        self._post_activation(record)
        runtime.run_on_plugins_queue(lambda: self._cleanup_failed_record(record, token))

    def _post_failure(self, record, operation, error):
        events.post('plugin_failed', {'id': record.id, 'name': record.metadata['name'],
                                      'operation': operation, 'error': error})

    def _post_activation(self, record):
        busy = any(candidate.state == STATE_LOADING for candidate in self.records())
        events.post('activation', {'id': record.id, 'state': record.state, 'busy': busy})

    def _scanner(self):
        with self._lock:
            if self._scan_cache is None:
                from onegram.analysis import ScanCache
                self._scan_cache = ScanCache(os.path.join(paths.get('cache'), 'plugin-analysis.json'))
            return self._scan_cache

    def _analyze(self, path):
        from onegram.analysis import analyze
        return analyze(path, cache=self._scanner())

    def _inspect_record(self, record, sha256=None):
        from onegram.platforms import check_report
        sha256 = sha256 or _sha256(record.kind, record.path)
        if record._inspection_hash != sha256:
            report = self._analyze(record.path)
            if report.status != 'ok':
                raise PluginError('Unable to analyze plugin: ' + str(report.error))
            problems = check_report(report)
            if problems:
                raise PluginError('\n'.join(problems))
            record._inspection = (list(report.capabilities), _limitations(report))
            record._inspection_hash = sha256
        return sha256, record._inspection[0], record._inspection[1]

    def _describe_trust(self, record, analyze=True):
        entry = self._state['plugins'].get(record.id) or {}
        from onegram.analysis import CAPABILITIES, REVIEW_PERMISSIONS
        approved = [capability for capability in entry.get('approved_capabilities') or [] if capability in CAPABILITIES]
        try:
            if analyze:
                current_hash, capabilities, limitations = self._inspect_record(record)
            else:
                current_hash = _sha256(record.kind, record.path)
                cached = record._inspection if record._inspection_hash == current_hash else None
                capabilities = cached[0] if cached is not None else (approved if current_hash == entry.get('approved_sha256') else [])
                limitations = cached[1] if cached is not None else []
        except (OSError, PluginError, ValueError) as error:
            current_hash, capabilities, limitations = '', [], []
            inspection_error = str(error)
        else:
            inspection_error = ''
        review = record.state == STATE_REVIEW or bool(entry.get('approved_sha256') and current_hash != entry['approved_sha256'])
        return {'sha256': current_hash, 'approved_sha256': entry.get('approved_sha256') or '',
                'capabilities': capabilities, 'approved_capabilities': approved, 'limitations': limitations,
                'granted_capabilities': sorted(self._granted_capabilities(entry)),
                'blocked_capabilities': sorted(record.blocked_capabilities),
                'permission_options': sorted(REVIEW_PERMISSIONS & (set(capabilities) | set(approved) |
                                             self._granted_capabilities(entry) | self._denied_capabilities(entry) |
                                             record.blocked_capabilities)),
                'allowed_permissions': sorted(REVIEW_PERMISSIONS & self._effective_capabilities(
                    entry, capabilities if current_hash == entry.get('approved_sha256') else approved)),
                'capability_changes': {'added': sorted(set(capabilities) - set(approved)),
                                       'removed': sorted(set(approved) - set(capabilities))} if review else {'added': [], 'removed': []},
                'review_required': review, 'inspection_error': inspection_error}

    @staticmethod
    def _granted_capabilities(entry):
        from onegram.analysis import CAPABILITIES
        return {capability for capability in entry.get('granted_capabilities') or [] if capability in CAPABILITIES}

    @staticmethod
    def _denied_capabilities(entry):
        from onegram.analysis import CAPABILITIES
        return set(entry.get('denied_capabilities') or ()).intersection(CAPABILITIES)

    def _effective_capabilities(self, entry, detected):
        from onegram.analysis import EXPLICIT_PERMISSIONS, REVIEW_PERMISSIONS
        explicit = REVIEW_PERMISSIONS if entry.get('permissions_reviewed') else EXPLICIT_PERMISSIONS
        automatic = set(detected) - explicit
        return (automatic | self._granted_capabilities(entry)) - self._denied_capabilities(entry)

    def allowed_capabilities(self, record):
        entry = self._state['plugins'].get(record.id) or {}
        approved = entry.get('approved_sha256')
        capabilities = entry.get('approved_capabilities') or []
        if approved is not None:
            try:
                capabilities = self._inspect_record(record, approved)[1]
            except (OSError, PluginError, ValueError):
                pass
        return self._effective_capabilities(entry, capabilities)

    def record_blocked_capability(self, record, capability):
        with record.lock:
            if capability in record.blocked_capabilities:
                return
            record.blocked_capabilities.add(capability)
        record.logger.error('Blocked an operation that requires the %s capability', capability)
        events.post('changed')

    def set_capability_granted(self, identifier, capability, value):
        from onegram.analysis import CAPABILITIES, CAP_READ_UPDATES
        if scope.current_plugin() is not None:
            raise PermissionError('Only the host can change plugin permissions')
        if capability not in CAPABILITIES:
            raise PluginError('Unknown capability ' + str(capability))
        with self._operation_lock(identifier):
            record = self.record(identifier)
            if record is None:
                raise PluginError('Unknown plugin ' + identifier)
            with self._lock:
                entries = self._state['plugins']
                entry = entries.get(identifier) or {}
                granted = self._granted_capabilities(entry)
                denied = self._denied_capabilities(entry)
                if value:
                    granted.add(capability)
                    denied.discard(capability)
                else:
                    granted.discard(capability)
                    denied.add(capability)
                updated = dict(entry, granted_capabilities=sorted(granted), denied_capabilities=sorted(denied))
                write_json_atomically(self._state_path, dict(self._state, plugins={**entries, identifier: updated}))
                entries[identifier] = updated
            with record.lock:
                record.blocked_capabilities.discard(capability)
        if capability == CAP_READ_UPDATES:
            self.hooks.refresh()
        events.post('changed')
        return record

    def _verify_approval(self, record):
        entry = self._state['plugins'].get(record.id) or {}
        approved = entry.get('approved_sha256')
        try:
            current = _sha256(record.kind, record.path)
        except (OSError, PluginError) as error:
            current = None
            reason = 'Plugin files cannot be verified: %s' % error
        else:
            reason = 'Plugin files changed since approval; review the new capabilities before loading'
        if approved is not None and current == approved:
            return True
        if record.state != STATE_REVIEW or record.error != reason:
            record.state = STATE_REVIEW
            record.error = reason
            events.post('changed')
        return False

    def _verify_platform(self, record):
        entry = self._state['plugins'].get(record.id) or {}
        approved = entry.get('approved_sha256')
        if approved is None or entry.get('platform_sha256') == approved:
            return
        self._inspect_record(record, approved)
        with self._lock:
            entry['platform_sha256'] = approved
            self._write_state()

    def approve(self, identifier, wait=True):
        with self._operation_lock(identifier):
            return self._approve(identifier, wait)

    def _approve(self, identifier, wait):
        record = self.record(identifier)
        if record is None:
            raise PluginError('Unknown plugin ' + identifier)
        sha256, capabilities, _ = self._inspect_record(record)
        self.unload(record)
        with self._lock:
            entry = self._state['plugins'].setdefault(identifier, {})
            entry['approved_sha256'] = sha256
            entry['platform_sha256'] = sha256
            entry['approved_capabilities'] = list(capabilities)
            self._write_state()
        record.blocked_capabilities.clear()
        record.state = STATE_DISABLED
        record.error = None
        events.post('changed')
        if self.engine_enabled and self.is_enabled(identifier):
            self._load(record, wait)
        return record

    def _cleanup_failed_record(self, record, token):
        with self._operation_lock(record.id):
            with record.lock:
                if record.quarantine_token is not token:
                    return
                self._teardown(record, call_unload=False)
                record.quarantine_token = None
                events.post('changed')

    def _read_state(self):
        state = read_json(self._state_path, {})
        if not isinstance(state, dict):
            state = {}
        state.setdefault('engine_enabled', True)
        state.setdefault('developer_mode', False)
        plugins = state.get('plugins')
        state['plugins'] = {key: value for key, value in plugins.items()
                            if isinstance(key, str) and isinstance(value, dict)} if isinstance(plugins, dict) else {}
        order = state.get('order')
        state['order'] = list(dict.fromkeys(key for key in order if isinstance(key, str))) if isinstance(order, list) else []
        return state

    def _operation_lock(self, identifier):
        with self._lock:
            lock = self._operation_locks.get(identifier)
            if lock is None:
                lock = threading.RLock()
                self._operation_locks[identifier] = lock
            return lock

    def _file_install_journal(self, identifier):
        directory = os.path.join(paths.get('plugins'), '.transactions')
        os.makedirs(directory, exist_ok=True)
        return os.path.join(directory, identifier + '.json')

    def _recover_file_install(self, identifier):
        journal = self._file_install_journal(identifier)
        transaction = read_json(journal, None)
        if not isinstance(transaction, dict) or transaction.get('kind') != KIND_FILE:
            return
        previous_name = transaction.get('previous')
        if previous_name is not None and (not isinstance(previous_name, str) or
                                          not previous_name.startswith('.' + identifier + '-') or
                                          not previous_name.endswith('.previous') or
                                          os.path.basename(previous_name) != previous_name):
            return
        destination = os.path.join(paths.get('plugins'), identifier + '.py')
        previous = os.path.join(paths.get('plugins'), previous_name) if previous_name else None
        persisted = read_json(self._state_path, {})
        approved = (persisted.get('plugins', {}).get(identifier, {}).get('approved_sha256')
                    if isinstance(persisted, dict) and isinstance(persisted.get('plugins'), dict) and
                    isinstance(persisted['plugins'].get(identifier), dict) else None)
        new_sha = transaction.get('new_sha')
        committed = bool(approved and approved == new_sha and os.path.isfile(destination) and
                         _sha256(KIND_FILE, destination) == new_sha)
        if not committed:
            if previous is not None and os.path.isfile(previous):
                os.replace(previous, destination)
            elif os.path.isfile(destination) and _sha256(KIND_FILE, destination) != transaction.get('old_sha'):
                os.remove(destination)
        if previous is not None and os.path.isfile(previous):
            os.remove(previous)
        os.remove(journal)

    def _recover_file_installs(self):
        from extera_utils.metadata_parser import STRUCTURED_ID
        directory = os.path.join(paths.get('plugins'), '.transactions')
        if not os.path.isdir(directory):
            return
        for name in sorted(os.listdir(directory)):
            if name.endswith('.json') and STRUCTURED_ID.fullmatch(name[:-5]):
                with self._operation_lock(name[:-5]):
                    self._recover_file_install(name[:-5])

    def _cleanup_file_staging(self):
        directory = paths.get('plugins')
        for name in os.listdir(directory):
            match = re.fullmatch(r'\.([A-Za-z0-9_]{2,32})-[a-z0-9_]{8}\.installing', name)
            if match is None:
                continue
            with self._operation_lock(match.group(1)):
                target = os.path.join(directory, name)
                if os.path.isfile(target) or os.path.islink(target):
                    os.remove(target)

    def _write_state(self):
        write_json_atomically(self._state_path, self._state)

    @property
    def engine_enabled(self):
        return bool(self._state.get('engine_enabled'))

    @property
    def developer_mode(self):
        return bool(self._state.get('developer_mode'))

    def set_developer_mode(self, value):
        from onegram import sink
        with self._lock:
            self._state['developer_mode'] = bool(value)
            self._write_state()
        sink.set_developer_mode(value)
        events.post('changed')

    def set_engine_enabled(self, value, wait=True):
        value = bool(value)
        with self._lock:
            if self.engine_enabled == value:
                return
            self._state['engine_enabled'] = value
            self._write_state()
        if value:
            for record in self.records():
                if self.is_enabled(record.id):
                    self._load(record, wait)
        else:
            for record in reversed(self.records()):
                self.unload(record)
        events.post('changed')

    def is_enabled(self, identifier):
        entry = self._state['plugins'].get(identifier)
        return bool(entry and entry.get('enabled'))

    def records(self):
        with self._lock:
            order = self._state['order']
            ordered = [self._records[identifier] for identifier in order if identifier in self._records]
            remaining = sorted((record for identifier, record in self._records.items() if identifier not in order), key=lambda item: item.metadata['name'].lower())
            return ordered + remaining

    def record(self, identifier):
        with self._lock:
            return self._records.get(identifier)

    def loaded_records(self):
        return [record for record in self.records() if record.state == STATE_LOADED]

    def record_for_file(self, filename):
        with self._lock:
            cached = self._file_records.get(filename, ...)
            if cached is not ...:
                return cached
            key = os.path.normcase(os.path.abspath(filename))
            record = self._files.get(key)
            if record is None:
                for root, candidate in self._files.items():
                    if root.endswith(os.sep) and key.startswith(root):
                        record = candidate
                        break
            if len(self._file_records) >= 8192:
                self._file_records.clear()
            self._file_records[filename] = record
            return record

    def _register_files(self, record):
        with self._lock:
            self._file_records.clear()
            if record.kind == KIND_FILE:
                keys = {os.path.normcase(os.path.abspath(record.path))}
            else:
                keys = {os.path.normcase(os.path.abspath(record.path)) + os.sep}
            record.files = keys
            for key in keys:
                self._files[key] = record
        if record.kind == KIND_STRUCTURED:
            from onegram import structured
            structured.register(record)

    def _unregister_files(self, record):
        with self._lock:
            self._file_records.clear()
            for key in record.files:
                if self._files.get(key) is record:
                    del self._files[key]
            record.files = set()
        if record.kind == KIND_STRUCTURED:
            from onegram import structured
            structured.unregister(record)

    def begin_restore(self):
        self._discovered.clear()

    def wait_discovered(self, timeout=DISCOVERY_WAIT):
        if not self._discovered.wait(timeout):
            raise PluginError('Installed plugins are still being read; try again in a moment')

    def restore(self):
        started = time.monotonic()
        self._discovered.clear()
        try:
            self._discover()
        finally:
            self._discovered.set()
        discovered = time.monotonic()
        events.post('changed')
        loads = []
        if self.engine_enabled:
            for record in self.records():
                if self.is_enabled(record.id):
                    began = time.monotonic()
                    loaded = self.load(record)
                    loads.append('%s:%s:%d' % (record.id, 'ok' if loaded else record.state, (time.monotonic() - began) * 1000))
        _compact_plugin_gc('restore')
        from onegram import sink
        sink.write(4, 'pysdk', 'PLUGINRESTORE discover_ms=%d loads=%s total_ms=%d' % (
            (discovered - started) * 1000, ','.join(loads) or '-', (time.monotonic() - started) * 1000))

    def _discover(self):
        from onegram import structured
        self._recover_file_installs()
        structured.recover_installations(self._operation_lock)
        self._cleanup_file_staging()
        structured.cleanup_installation_staging(self._operation_lock)
        directory = paths.get('plugins')
        discovered = []
        metadata_cache = _MetadataCache(os.path.join(paths.get('cache'), 'plugin-metadata.json'))
        for name in sorted(os.listdir(directory)):
            path = os.path.join(directory, name)
            if name.endswith(('.py', '.plugin')) and os.path.isfile(path) and not os.path.islink(path):
                try:
                    discovered.append(PluginRecord(KIND_FILE, metadata_cache.metadata(path), path))
                except Exception as error:
                    from onegram import sink
                    sink.write(6, 'pysdk', 'Skipping plugin file %s: %s' % (name, error))
        metadata_cache.flush()
        for path in structured.installed_directories():
            try:
                discovered.append(structured.record_from_directory(path))
            except Exception as error:
                from onegram import sink
                sink.write(6, 'pysdk', 'Skipping structured plugin %s: %s' % (os.path.basename(path), error))
        with self._lock:
            migrated = False
            for record in discovered:
                if record.id in self._records:
                    from onegram import sink
                    sink.write(6, 'pysdk', 'Duplicate plugin identifier %s at %s' % (record.id, record.path))
                    continue
                self._records[record.id] = record
                record.manager = self
                self._register_files(record)
                entry = self._state['plugins'].setdefault(record.id, {})
                if 'approved_sha256' not in entry:
                    try:
                        sha256, capabilities, _ = self._inspect_record(record)
                    except (OSError, PluginError, ValueError) as error:
                        record.logger.error('Unable to migrate plugin approval: %s', error)
                    else:
                        entry['approved_sha256'] = sha256
                        entry['platform_sha256'] = sha256
                        entry['approved_capabilities'] = list(capabilities)
                        migrated = True
            if migrated:
                self._write_state()
        self._recover_interrupted_load()

    def _recover_interrupted_load(self):
        marker = read_json(self._loading_path, None)
        identifiers = []
        if isinstance(marker, dict):
            if isinstance(marker.get('ids'), list):
                identifiers = [identifier for identifier in marker['ids'] if isinstance(identifier, str) and identifier]
            elif isinstance(marker.get('id'), str) and marker['id']:
                identifiers = [marker['id']]
        if not identifiers:
            self._clear_loading_file()
            return
        with self._lock:
            disabled = set()
            for identifier in set(identifiers):
                entry = self._state['plugins'].setdefault(identifier, {})
                count = entry.get(INTERRUPTED_LOADS_KEY, 0)
                entry[INTERRUPTED_LOADS_KEY] = (count if isinstance(count, int) and count >= 0 else 0) + 1
                if entry[INTERRUPTED_LOADS_KEY] >= INTERRUPTED_LOAD_LIMIT:
                    entry['enabled'] = False
                    disabled.add(identifier)
            self._write_state()
        for identifier in set(identifiers):
            record = self.record(identifier)
            if record is not None and identifier in disabled:
                record.state = STATE_ERROR
                record.error = 'Onegram terminated while this plugin was loading %d times in a row, so it was disabled to keep the app from crashing on start' % INTERRUPTED_LOAD_LIMIT
                record.logger.error(record.error)
                self._post_failure(record, 'interrupted_load', record.error)
            elif record is not None:
                record.logger.warning('The previous launch ended while this plugin was loading; loading it again')
        self._clear_loading_file()

    def _reset_load_failures(self, record):
        with self._lock:
            entry = self._state['plugins'].get(record.id) or {}
            stale = [key for key in (LOAD_TIMEOUTS_KEY, INTERRUPTED_LOADS_KEY) if key in entry]
            for key in stale:
                del entry[key]
            if stale:
                self._write_state()

    def _compile(self, record):
        import compileall
        started = time.monotonic()
        if record.kind == KIND_FILE:
            if record.path.endswith('.py'):
                compileall.compile_file(record.path, quiet=2)
        else:
            compileall.compile_dir(record.path, quiet=2, workers=1)
        elapsed = round((time.monotonic() - started) * 1000)
        if elapsed >= 100:
            from onegram import sink
            sink.write(4, 'pysdk', 'PLUGINCOMPILE id=%s ms=%d' % (record.id, elapsed))

    def _mark_loading(self, record):
        with self._lock:
            self._loading_ids.add(record.id)
            write_json_atomically(self._loading_path, {'ids': sorted(self._loading_ids)})

    def _clear_loading_file(self):
        try:
            os.remove(self._loading_path)
        except FileNotFoundError:
            pass

    def _clear_loading(self, record):
        with self._lock:
            self._loading_ids.discard(record.id)
            if self._loading_ids:
                write_json_atomically(self._loading_path, {'ids': sorted(self._loading_ids)})
            else:
                self._clear_loading_file()

    def _record_from_file(self, path):
        from extera_utils.metadata_parser import parse_metadata
        with open(path, 'rb') as handle:
            source = handle.read()
        metadata = parse_metadata(source, os.path.basename(path))
        return PluginRecord(KIND_FILE, metadata, path)

    def check_compatibility(self, metadata):
        problems = []
        minimum_sdk = metadata.get('min_sdk')
        if minimum_sdk:
            from onegram_sdk import __version__ as sdk_version
            try:
                expression = str(minimum_sdk)
                if not expression.startswith(('>=', '<=', '==', '!=', '>', '<', '=')):
                    expression = '>=' + expression
                if not versions.satisfies(sdk_version, expression):
                    problems.append('Requires Onegram SDK %s or newer, this client provides %s' % (minimum_sdk, sdk_version))
            except ValueError as error:
                problems.append('Invalid __min_sdk__: %s' % error)
        try:
            if not versions.satisfies(versions.APP_VERSION, metadata.get('app_version')):
                problems.append('Requires app version %s, this client provides %s' % (metadata['app_version'], versions.APP_VERSION))
        except ValueError as error:
            problems.append(str(error))
        try:
            if not versions.satisfies(versions.SDK_VERSION, metadata.get('sdk_version')):
                problems.append('Requires SDK %s, this client provides %s' % (metadata['sdk_version'], versions.SDK_VERSION))
        except ValueError as error:
            problems.append(str(error))
        for identifier, requirement in (metadata.get('requires') or {}).items():
            other = self.record(identifier)
            if other is None or not self.is_enabled(identifier):
                problems.append('Requires plugin %s' % identifier)
            elif requirement.get('version') and versions.compare(other.metadata.get('version'), requirement['version']) < 0:
                problems.append('Requires plugin %s %s or newer' % (identifier, requirement['version']))
        return problems

    def _load(self, record, wait):
        if wait:
            return self.load(record)
        self.load_later(record)
        return True

    def load_later(self, record):
        from onegram import runtime
        with record.lock:
            if record.state in (STATE_LOADED, STATE_LOADING):
                return
            record.state = STATE_LOADING
            record.error = None
        events.post('changed')
        runtime.run_on_plugins_queue(lambda: self._load_scheduled(record))

    def _load_scheduled(self, record):
        if self.engine_enabled and self.is_enabled(record.id) and self.record(record.id) is record:
            self.load(record)
            return
        with record.lock:
            if record.state != STATE_LOADING:
                return
            record.state = STATE_DISABLED
        events.post('changed')

    def load(self, record):
        with self._operation_lock(record.id):
            if self.record(record.id) is not record:
                return False
            return self._load_record(record)

    def _load_record(self, record):
        with record.lock:
            if record.state == STATE_LOADED:
                return True
            if not self._verify_approval(record):
                return False
            if record.instance is not None:
                self._teardown(record, call_unload=False)
            with record.thread_lock:
                record.thread_generation = object()
                record.thread_stopping = False
                record.stop_event = threading.Event()
            record.manager = self
            record.failures = {}
            record.suspended_hooks.clear()
            record.render_hook_times.clear()
            record.quarantined = False
            record.quarantine_token = None
            record.state = STATE_LOADING
            record.error = None
            load_started = time.monotonic()
            rss_before = _peak_rss()
            if record.kind == KIND_STRUCTURED:
                from onegram import structured
                record.structured_memory_budget = structured.memory_budget()
                record.structured_peak_bytes = 0
                record.structured_cached_bytes = 0
            events.post('changed')
            self._mark_loading(record)
            from onegram import sink
            sink.write(4, 'pysdk', 'PLUGINLOAD begin id=%s platform=%s kind=%s' % (record.id, record.platform, record.kind))
            try:
                problems = self.check_compatibility(record.metadata)
                if problems:
                    raise PluginError('\n'.join(problems))
                self._verify_platform(record)
                if record.platform == 'exteragram':
                    from onegram import runtime
                    runtime.ensure_emulation()
                requirements = record.metadata.get('requirements') or []
                if requirements:
                    from onegram import packages
                    packages.ensure(record.id, requirements)
                self._compile(record)
                if record.kind == KIND_FILE:
                    with scope.plugin(record):
                        from onegram import execution
                        module = execution.invoke(record, 'import', self._execute_file, record, timeout=execution.LOAD_TIMEOUT)
                else:
                    from onegram import structured
                    with scope.plugin(record):
                        from onegram import execution
                        module = execution.invoke(record, 'import', structured.execute, record, timeout=execution.LOAD_TIMEOUT)
                record.module = module
                from onegram import execution
                instance = execution.invoke(record, 'initialization', self._instantiate, record, module, timeout=execution.LOAD_TIMEOUT)
                record.instance = instance
                init_started = time.monotonic()
                with scope.plugin(record):
                    execution.invoke(record, 'on_plugin_load', instance.on_plugin_load,
                                     timeout=record.metadata.get('load_timeout') or execution.LOAD_TIMEOUT)
                init_ms = round((time.monotonic() - init_started) * 1000)
                record.state = STATE_LOADED
                self._reset_load_failures(record)
                _compact_plugin_gc('load')
                record.logger.debug('Plugin loaded')
                warmup_started = time.monotonic()
                if record.platform == 'exteragram':
                    from onegram import xposed
                    xposed.warmup_hooks(record)
                warmup_ms = round((time.monotonic() - warmup_started) * 1000)
                if init_ms >= 100 or warmup_ms >= 100:
                    from onegram import sink
                    sink.write(4, 'pysdk', 'PLUGINLOAD id=%s init_ms=%d warmup_ms=%d' % (
                        record.id, init_ms, warmup_ms))
            except BaseException as error:
                self._teardown(record, call_unload=False)
                record.state = STATE_ERROR
                record.error = ''.join(traceback.format_exception(type(error), error, error.__traceback__))
                record.logger.error('Failed to load plugin', exc_info=error)
                from onegram import execution
                transient = isinstance(error, execution.PluginTimeoutError)
                with self._lock:
                    entry = self._state['plugins'].setdefault(record.id, {})
                    if transient:
                        entry[LOAD_TIMEOUTS_KEY] = entry.get(LOAD_TIMEOUTS_KEY, 0) + 1
                    if not transient or entry[LOAD_TIMEOUTS_KEY] >= execution.FAILURE_LIMIT:
                        entry['enabled'] = False
                    self._write_state()
                if isinstance(error, (KeyboardInterrupt, SystemExit)):
                    record.error = 'Plugin requested interpreter exit'
                if not record.quarantined:
                    self._post_failure(record, 'load', record.error)
            finally:
                if record.kind == KIND_STRUCTURED:
                    from onegram import sink
                    rss_peak = _peak_rss()
                    divisor = 1 if sys.platform == 'darwin' else 1024
                    sink.write(4, 'pysdk', 'PLUGINMEM id=%s state=%s load_ms=%d peak_rss_kb=%d rss_growth_kb=%d resource_peak_kb=%d budget_kb=%d' % (
                        record.id, record.state, int((time.monotonic() - load_started) * 1000),
                        int(rss_peak / divisor), int(max(0, rss_peak - rss_before) / divisor),
                        record.structured_peak_bytes // 1024, record.structured_memory_budget // 1024))
                self._clear_loading(record)
                self.hooks.refresh()
                self.menus.refresh()
                events.post('changed')
                self._post_activation(record)
            return record.state == STATE_LOADED

    def _execute_file(self, record):
        name = '_onegram_plugin_' + record.id
        spec = importlib.util.spec_from_file_location(name, record.path, loader=importlib.machinery.SourceFileLoader(name, record.path))
        if spec is None or spec.loader is None:
            raise PluginError('Unable to create a loader for ' + record.path)
        module = importlib.util.module_from_spec(spec)
        module.__dict__['__plugin_id__'] = record.id
        sys.modules[name] = module
        plugin_directory = os.path.dirname(record.path)
        added_path = plugin_directory not in sys.path
        if added_path:
            sys.path.append(plugin_directory)
        existing = sys.modules.get(record.id)
        if existing is None:
            sys.modules[record.id] = module
            record.add_cleanup(lambda: sys.modules.pop(record.id, None) if sys.modules.get(record.id) is module else None)
        previous_modules = set(sys.modules)
        try:
            spec.loader.exec_module(module)
        except BaseException:
            if sys.modules.get(name) is module:
                del sys.modules[name]
            raise
        finally:
            for imported_name in set(sys.modules) - previous_modules:
                imported = sys.modules.get(imported_name)
                filename = getattr(imported, '__file__', None)
                if filename and os.path.realpath(filename).startswith(os.path.realpath(plugin_directory) + os.sep):
                    record.add_cleanup(lambda key=imported_name, value=imported: sys.modules.pop(key, None)
                                       if sys.modules.get(key) is value else None)
            if added_path:
                sys.path.remove(plugin_directory)
        return module

    def _instantiate(self, record, module):
        if record.platform == 'onegram':
            from onegram_sdk.plugin import Plugin as BasePlugin
        else:
            from base_plugin import BasePlugin
        namespace = module.__dict__
        candidates = [value for value in list(namespace.values()) if isinstance(value, type) and issubclass(value, BasePlugin) and value is not BasePlugin]
        if not candidates:
            raise PluginError('No BasePlugin subclass found in ' + os.path.basename(record.path))
        module_name = namespace.get('__name__')
        own = [value for value in candidates if value.__module__ == module_name]
        plugin_class = (own or candidates)[0]
        instance = plugin_class.__new__(plugin_class)
        metadata = record.metadata
        instance.__dict__['_onegram_record'] = record
        instance.__dict__['id'] = record.id
        instance.__dict__['name'] = metadata['name']
        instance.__dict__['description'] = metadata.get('description') or ''
        instance.__dict__['author'] = metadata.get('author') or ''
        instance.__dict__['version'] = metadata.get('version') or ''
        instance.__dict__['icon'] = metadata.get('icon') or ''
        instance.__dict__['enabled'] = True
        instance.__dict__['logger'] = record.logger
        from onegram import scope
        with scope.plugin(record):
            instance.__init__()
        return instance

    def unload(self, record):
        with self._operation_lock(record.id):
            return self._unload_record(record)

    def _unload_record(self, record):
        with record.lock:
            if record.state not in (STATE_LOADED, STATE_LOADING):
                if record.state == STATE_ERROR:
                    record.quarantine_token = None
                    if record.instance is not None or record.module is not None or record.cleanups:
                        self._teardown(record, call_unload=False)
                    record.state = STATE_DISABLED
                    record.error = None
                    events.post('changed')
                if record.kind == KIND_STRUCTURED:
                    from onegram import structured
                    structured.release(record)
                return
            self._teardown(record, call_unload=True)
            record.state = STATE_DISABLED
            self.hooks.refresh()
            self.menus.refresh()
            events.post('changed')
            self._post_activation(record)

    def _teardown(self, record, call_unload):
        with record.thread_lock:
            record.thread_stopping = True
            record.stop_event.set()
            record.thread_generation = object()
            threads = tuple(record.java_threads)
            record.java_threads.clear()
        for thread in threads:
            try:
                thread.interrupt()
            except BaseException:
                record.logger.exception('Interrupting plugin thread failed')
        instance = record.instance
        if call_unload and instance is not None:
            try:
                from onegram import execution
                with scope.plugin(record), execution.budget(execution.CALL_TIMEOUT):
                    instance.on_plugin_unload()
            except BaseException:
                record.logger.exception('on_plugin_unload failed')
        self.hooks.remove_all(record)
        self.menus.remove_all(record)
        from onegram import lifecycle
        lifecycle.release(record)
        with record.lock:
            cleanups = list(reversed(record.cleanups))
            record.cleanups = []
        for cleanup in cleanups:
            try:
                from onegram import execution
                with scope.plugin(record), execution.budget(execution.CALL_TIMEOUT):
                    cleanup()
            except BaseException:
                record.logger.exception('Plugin cleanup failed')
        record.logger._reset()
        if record.kind == KIND_STRUCTURED:
            from onegram import structured
            structured.release(record)
        else:
            name = record.main_module_name
            if name is not None and sys.modules.get(name) is record.module:
                del sys.modules[name]
        record.instance = None
        record.module = None
        record.environment = None
        record.unbridged_hooks.clear()
        record.bridged_hooks.clear()
        settings_module = sys.modules.get('plugin_settings')
        if settings_module is not None:
            settings_module.invalidate(record.id)
        if hasattr(gc, 'unfreeze'):
            gc.unfreeze()

    def set_enabled(self, identifier, enabled, wait=True):
        with self._operation_lock(identifier):
            return self._set_enabled(identifier, enabled, wait)

    def _set_enabled(self, identifier, enabled, wait):
        record = self.record(identifier)
        if record is None:
            raise PluginError('Unknown plugin ' + identifier)
        with self._lock:
            self._state['plugins'].setdefault(identifier, {})['enabled'] = bool(enabled)
            if identifier not in self._state['order']:
                self._state['order'].append(identifier)
            self._write_state()
        if enabled and self.engine_enabled:
            return self._load(record, wait)
        self.unload(record)
        return True

    def reload(self, identifier, wait=True):
        with self._operation_lock(identifier):
            return self._reload(identifier, wait)

    def _reload(self, identifier, wait):
        record = self.record(identifier)
        if record is None:
            raise PluginError('Unknown plugin ' + identifier)
        self.unload(record)
        if self.is_enabled(identifier) and self.engine_enabled:
            return self._load(record, wait)
        return True

    def preview(self, path):
        from onegram import structured
        from onegram.platforms import platform_for_metadata
        self.wait_discovered()
        sha256 = _sha256(KIND_FILE, path)
        if structured.is_archive(path):
            metadata = structured.inspect_archive(path)
            kind = KIND_STRUCTURED
        else:
            from extera_utils.metadata_parser import parse_metadata
            with open(path, 'rb') as handle:
                metadata = parse_metadata(handle.read(), os.path.basename(path))
            kind = KIND_FILE
        existing = self.record(metadata['id'])
        result = dict(metadata)
        result['kind'] = kind
        result['platform'] = platform_for_metadata(metadata)
        result['problems'] = self.check_compatibility(metadata)
        result['installed_version'] = existing.metadata.get('version') if existing is not None else None
        result['installed_enabled'] = existing is not None and self.is_enabled(existing.id)
        if _sha256(KIND_FILE, path) != sha256:
            raise PluginError('Plugin file changed during preview; open it again')
        result['sha256'] = sha256
        return result

    def _package_inspection(self, path, sha256):
        from onegram.analysis import security_findings
        from onegram.platforms import check_report
        with self._lock:
            cached = self._inspections.get(sha256)
            if cached is not None:
                self._inspections.move_to_end(sha256)
                return cached
        report = self._analyze(path)
        if _sha256(KIND_FILE, path) != sha256:
            raise PluginError('Plugin file changed during inspection; inspect it again')
        inspection = {'capabilities': list(report.capabilities), 'limitations': _limitations(report),
                      'security_findings': security_findings(report)}
        if report.status != 'ok':
            inspection['analysis_error'] = str(report.error)
        else:
            inspection['platform_errors'] = check_report(report)
        with self._lock:
            self._inspections[sha256] = inspection
            while len(self._inspections) > INSPECTION_CACHE_SIZE:
                self._inspections.popitem(last=False)
        return inspection

    def inspect(self, path):
        from onegram.analysis import EXPLICIT_PERMISSIONS, REVIEW_PERMISSIONS
        result = self.preview(path)
        inspection = self._package_inspection(path, result['sha256'])
        if 'analysis_error' in inspection:
            result['problems'].append('Static analysis incomplete: ' + inspection['analysis_error'])
            result['analysis_error'] = inspection['analysis_error']
        else:
            result['platform_errors'] = list(inspection['platform_errors'])
            result['problems'].extend(inspection['platform_errors'])
        result['capabilities'] = list(inspection['capabilities'])
        result['security_findings'] = list(inspection['security_findings'])
        options = REVIEW_PERMISSIONS.intersection(result['capabilities'])
        entry = self._state['plugins'].get(result['id']) or {}
        result['permission_options'] = sorted(options)
        result['allowed_permissions'] = sorted(options - EXPLICIT_PERMISSIONS - self._denied_capabilities(entry))
        result['limitations'] = [{key: list(value) if isinstance(value, list) else value for key, value in item.items()}
                                 for item in inspection['limitations']]
        return result

    def install(self, path, enable=True, wait=True, expected_sha256=None, permissions=None):
        if permissions is not None and scope.current_plugin() is not None:
            raise PermissionError('Only the host can set installation permissions')
        metadata = self.inspect(path)
        if 'analysis_error' in metadata:
            raise PluginError('Unable to analyze plugin: ' + metadata['analysis_error'])
        if metadata.get('platform_errors'):
            raise PluginError('\n'.join(metadata['platform_errors']))
        if expected_sha256 is not None and metadata['sha256'] != expected_sha256:
            raise PluginError('Plugin file changed after the installation prompt; inspect it again')
        if permissions is not None:
            if expected_sha256 is None:
                raise PluginError('Installation permissions require a verified file checksum')
            if not isinstance(permissions, (list, tuple)) or any(not isinstance(value, str) for value in permissions):
                raise PluginError('Invalid installation permissions')
            chosen = set(permissions)
            if not chosen.issubset(metadata['permission_options']):
                raise PluginError('Installation permissions changed; inspect the plugin again')
            metadata['selected_permissions'] = chosen
        identifier = metadata['id']
        with self._operation_lock(identifier):
            return self._install_checked(path, metadata, enable, wait)

    def _install_checked(self, path, metadata, enable, wait):
        identifier = metadata['id']
        previous = self.record(identifier)
        try:
            return self._perform_install(path, metadata, enable, wait)
        except BaseException:
            if metadata['kind'] == KIND_FILE:
                self._recover_file_install(identifier)
            else:
                from onegram import structured
                structured.recover_installation(identifier)
            with self._lock:
                current = self._records.get(identifier)
                if current is not previous:
                    if current is not None:
                        self._unregister_files(current)
                    if previous is not None:
                        self._records[identifier] = previous
                        self._register_files(previous)
                    else:
                        self._records.pop(identifier, None)
                self._state = self._read_state()
            raise

    def _perform_install(self, path, metadata, enable, wait):
        from onegram import structured
        identifier = metadata['id']
        journal = None
        existing = self.record(identifier)
        if metadata['kind'] == KIND_STRUCTURED:
            record = structured.install_archive(path, expected_sha256=metadata['sha256'], transactional=True)
        else:
            destination = os.path.join(paths.get('plugins'), identifier + '.py')
            descriptor, temporary = tempfile.mkstemp(prefix='.' + identifier + '-', suffix='.installing', dir=paths.get('plugins'))
            try:
                with os.fdopen(descriptor, 'wb') as target, open(path, 'rb') as source:
                    shutil.copyfileobj(source, target)
                if _sha256(KIND_FILE, temporary) != metadata['sha256']:
                    raise PluginError('Plugin file changed during installation; inspect it again')
                checked = self._record_from_file(temporary)
                if checked.id != identifier:
                    raise PluginError('Plugin identifier changed during installation')
                previous = None
                if os.path.isfile(destination):
                    descriptor, previous = tempfile.mkstemp(prefix='.' + identifier + '-', suffix='.previous',
                                                             dir=paths.get('plugins'))
                    os.close(descriptor)
                    os.remove(previous)
                journal = self._file_install_journal(identifier)
                write_json_atomically(journal, {'kind': KIND_FILE, 'previous': os.path.basename(previous) if previous else None,
                                                'old_sha': _sha256(KIND_FILE, destination) if previous else None,
                                                'new_sha': metadata['sha256']})
                if previous is not None:
                    os.replace(destination, previous)
                os.replace(temporary, destination)
                record = PluginRecord(KIND_FILE, checked.metadata, destination)
            finally:
                if os.path.exists(temporary):
                    os.remove(temporary)
        if existing is not None:
            self.unload(existing)
        record._inspection_hash = _sha256(record.kind, record.path)
        record._inspection = (list(metadata['capabilities']), list(metadata['limitations']))
        with self._lock:
            sha256, capabilities, _ = self._inspect_record(record)
            if existing is not None:
                self._unregister_files(existing)
            self._records[identifier] = record
            record.manager = self
            self._register_files(record)
            entry = self._state['plugins'].setdefault(identifier, {})
            entry['approved_sha256'] = sha256
            entry['platform_sha256'] = sha256
            entry['approved_capabilities'] = list(capabilities)
            selected = metadata.get('selected_permissions')
            if selected is not None:
                from onegram.analysis import REVIEW_PERMISSIONS
                options = set(metadata['permission_options'])
                granted = self._granted_capabilities(entry) - REVIEW_PERMISSIONS
                denied = self._denied_capabilities(entry) - selected
                entry['permissions_reviewed'] = True
                entry['granted_capabilities'] = sorted(granted | selected)
                entry['denied_capabilities'] = sorted(denied | (options - selected))
                entry['enabled'] = bool(enable)
            elif enable or existing is None:
                entry['enabled'] = bool(enable) or bool(entry.get('enabled'))
            if identifier not in self._state['order']:
                self._state['order'].append(identifier)
            self._write_state()
        if journal is not None:
            self._recover_file_install(identifier)
        if metadata['kind'] == KIND_STRUCTURED:
            structured.recover_installation(identifier)
        if existing is not None and existing.path != record.path:
            self._remove_files(existing)
        events.post('changed')
        if self.is_enabled(identifier) and self.engine_enabled:
            self._load(record, wait)
        return record

    def _remove_files(self, record):
        if record.kind == KIND_STRUCTURED:
            from onegram import structured
            structured.remove_installation(record)
        else:
            try:
                os.remove(record.path)
            except FileNotFoundError:
                pass

    def delete(self, identifier):
        with self._operation_lock(identifier):
            return self._delete(identifier)

    def _delete(self, identifier):
        record = self.record(identifier)
        if record is None:
            return False
        self.unload(record)
        self._remove_files(record)
        record.settings.clear()
        with self._lock:
            self._unregister_files(record)
            self._records.pop(identifier, None)
            self._state['plugins'].pop(identifier, None)
            if identifier in self._state['order']:
                self._state['order'].remove(identifier)
            self._write_state()
        from onegram import packages
        packages.release(identifier)
        from onegram_sdk.storage import _delete_record_data
        _delete_record_data(identifier)
        events.post('changed')
        return True

    def dispatch_account_changed(self, account):
        from onegram import execution
        from onegram_sdk import _core
        for record in self.loaded_records():
            instance = record.instance
            callback = getattr(instance, 'on_account_changed', None)
            if callback is None:
                continue

            def deliver(target=record, handler=callback):
                try:
                    execution.invoke(target, 'on_account_changed', handler, account)
                except Exception:
                    target.logger.exception('on_account_changed(%s) failed', account)

            with scope.plugin(record):
                _core.run_in_background(deliver)

    def reload_settings(self, identifier):
        events.post('settings', identifier)

    def dispatch_app_event(self, name):
        if name == 'LOW_MEMORY':
            from onegram import structured
            structured.trim_caches()
        from onegram.plugin_api import AppEvent
        try:
            event = AppEvent[name]
        except KeyError:
            return
        from onegram import scope
        for record in self.loaded_records():
            instance = record.instance
            if instance is None:
                continue
            try:
                with scope.plugin(record):
                    from onegram import execution
                    execution.invoke(record, 'on_app_event', instance.on_app_event, event)
            except Exception:
                record.logger.exception('on_app_event(%s) failed', name)
