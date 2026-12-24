import ast
import base64
import binascii
import dataclasses
import hashlib
import json
import os
import re
import threading
import zipfile
from types import MappingProxyType

from extera_utils.metadata_parser import parse_metadata
from onegram import source_parsing, structured


JAVA_PREFIXES = ('java.', 'android.', 'androidx.', 'org.telegram.', 'com.exteragram.', 'de.robv.', 'dalvik.')
CALLBACKS = ('on_update_hook', 'on_updates_hook', 'pre_request_hook', 'post_request_hook')
METHOD_HOOKS = ('hook_method', 'hook_all_methods', 'hook_all_constructors')
NETWORK_ROOTS = ('requests', 'urllib', 'urllib3', 'socket', 'socketserver', 'ssl', 'websocket', 'websockets', 'http', 'httpx',
                 'aiohttp', 'ftplib', 'smtplib', 'poplib', 'imaplib', 'telnetlib', 'xmlrpc', 'java.net', 'javax.net',
                 'java.nio.channels', 'okhttp3', 'org.apache.http', 'com.sun.net.httpserver', 'onegram_sdk.net')
NATIVE_ROOTS = ('ctypes', '_ctypes', 'cffi', '_cffi_backend', 'onegram.objc', '_onegram', '_onegram_graphics', '_onegram_dex', '_onegram_imaging')
CAP_NETWORK = 'network'
CAP_SUBPROCESS = 'subprocess'
CAP_REQUEST_HOOKS = 'request_hooks'
CAP_ANDROID_METHOD_HOOKS = 'android_method_hooks'
CAP_SEND_MESSAGES = 'send_messages'
CAP_READ_UPDATES = 'read_updates'
CAP_API_REQUESTS = 'api_requests'
CAP_NATIVE_CODE = 'native_code'
EXPLICIT_PERMISSIONS = frozenset((CAP_NATIVE_CODE, CAP_SUBPROCESS))
REVIEW_PERMISSIONS = EXPLICIT_PERMISSIONS | {CAP_NETWORK, CAP_READ_UPDATES}
CAPABILITIES = frozenset((CAP_NETWORK, CAP_SUBPROCESS, CAP_REQUEST_HOOKS, CAP_ANDROID_METHOD_HOOKS, CAP_SEND_MESSAGES,
                          CAP_READ_UPDATES, CAP_API_REQUESTS, CAP_NATIVE_CODE))


def _freeze(value):
    if isinstance(value, dict):
        return MappingProxyType({key: _freeze(item) for key, item in value.items()})
    if isinstance(value, (list, tuple)):
        return tuple(_freeze(item) for item in value)
    return value


def _thaw(value):
    if isinstance(value, (dict, MappingProxyType)):
        return {key: _thaw(item) for key, item in value.items()}
    if isinstance(value, tuple):
        return [_thaw(item) for item in value]
    return value


@dataclasses.dataclass(frozen=True)
class PluginReport:
    path: str
    status: str
    error: str | None
    metadata: object
    imports: tuple
    java_imports: tuple
    java_classes: tuple
    hooks: tuple
    menus: tuple
    embedded_code: tuple
    capabilities: tuple
    files: tuple

    def to_dict(self):
        result = dataclasses.asdict(dataclasses.replace(self, metadata=None, hooks=()))
        result['metadata'] = _thaw(self.metadata)
        result['hooks'] = _thaw(self.hooks)
        return result


def _name(node):
    parts = []
    while isinstance(node, ast.Attribute):
        parts.append(node.attr)
        node = node.value
    if isinstance(node, ast.Name):
        parts.append(node.id)
    if not parts:
        return None
    return '.'.join(reversed(parts))


def _literal(node):
    try:
        return ast.literal_eval(node)
    except (ValueError, TypeError, SyntaxError, RecursionError, MemoryError):
        return None


def _string(node):
    value = _literal(node)
    return value if isinstance(value, str) else None


def _arg(node, position, keyword=None):
    if len(node.args) > position:
        return node.args[position]
    return next((entry.value for entry in node.keywords if entry.arg == keyword), None)


_MISSING = object()
MAX_NESTING = 3000


class _Scan:
    def __init__(self):
        self.imports = set()
        self.classes = set()
        self.hooks = set()
        self.menus = set()
        self.embedded = set()
        self.capabilities = set()
        self.aliases = {}
        self.known_classes = {}
        self.menu_values = {}
        self.minimum = None
        self.depth = 0
        self._owner = None

    def scan(self, tree):
        handlers = {}
        nodes = [tree]
        owners = [None]
        depths = [0]
        while nodes:
            node = nodes.pop()
            self._owner = owners.pop()
            depth = depths.pop()
            if depth > self.depth:
                self.depth = depth
            kind = type(node)
            handler = handlers.get(kind, _MISSING)
            if handler is _MISSING:
                handler = handlers[kind] = getattr(self, 'visit_' + kind.__name__, None)
            if handler is not None:
                handler(node)
            children = list(ast.iter_child_nodes(node))
            children.reverse()
            nodes.extend(children)
            depths.extend([depth + 1] * len(children))
            if kind is ast.ClassDef:
                methods = {id(statement) for statement in node.body if isinstance(statement, (ast.FunctionDef, ast.AsyncFunctionDef))}
                owners.extend(node if id(child) in methods else None for child in children)
            else:
                owners.extend([None] * len(children))
        self._owner = None

    def _resolve(self, node):
        name = _name(node)
        if not name:
            return None
        root, _, rest = name.partition('.')
        return self.aliases.get(root, root) + ('.' + rest if rest else '')

    def _class_of(self, node):
        if isinstance(node, ast.Name):
            if node.id in self.known_classes:
                return self.known_classes[node.id]
            resolved = self._resolve(node)
            return resolved if resolved and resolved.startswith(JAVA_PREFIXES) else None
        if isinstance(node, ast.Attribute):
            resolved = self._resolve(node)
            return resolved if resolved and resolved.startswith(JAVA_PREFIXES) else None
        if isinstance(node, ast.Call):
            call = self._resolve(node.func) or ''
            if isinstance(node.func, ast.Attribute) and node.func.attr in ('getDeclaredMethod', 'getMethod', 'getDeclaredConstructor', 'getConstructor'):
                return self._class_of(node.func.value)
            if call.split('.')[-1] in ('jclass', 'find_class', 'forName', 'require_class'):
                return _string(_arg(node, 0))
        return None

    def visit_Import(self, node):
        for item in node.names:
            self.imports.add(item.name)
            self.aliases[item.asname or item.name.partition('.')[0]] = item.name if item.asname else item.name.partition('.')[0]

    def visit_ImportFrom(self, node):
        module = '.' * node.level + (node.module or '')
        self.imports.add(module)
        for item in node.names:
            if item.name == '*':
                continue
            full = module + '.' + item.name
            if module == 'onegram':
                self.imports.add(full)
            self.aliases[item.asname or item.name] = full
            if full == 'http.client':
                self.imports.add(full)
            if module.startswith(JAVA_PREFIXES):
                self.classes.add(full)

    def visit_Assign(self, node):
        java = self._class_of(node.value)
        for target in node.targets:
            if isinstance(target, ast.Name) and target.id == '__min_version__':
                self.minimum = _literal(node.value)
            if isinstance(target, ast.Name) and java:
                self.known_classes[target.id] = java
            if isinstance(target, ast.Name) and isinstance(node.value, ast.Call):
                call = self._resolve(node.value.func) or ''
                if call.endswith('MenuItemData'):
                    self.menu_values[target.id] = self._menu_type(_arg(node.value, 0, 'menu_type'))

    def visit_AnnAssign(self, node):
        if isinstance(node.target, ast.Name) and node.value is not None:
            if node.target.id == '__min_version__':
                self.minimum = _literal(node.value)
            java = self._class_of(node.value)
            if java:
                self.known_classes[node.target.id] = java

    def visit_FunctionDef(self, node):
        owner, self._owner = self._owner, None
        if node.name in CALLBACKS and owner is not None and any(
            (self._resolve(base) or '').rsplit('.', 1)[-1] == 'BasePlugin' for base in owner.bases
        ):
            self.hooks.add(('override', node.name, '', False))
            if node.name in ('on_update_hook', 'on_updates_hook'):
                self.capabilities.add(CAP_READ_UPDATES)
            else:
                self.capabilities.add(CAP_REQUEST_HOOKS)

    visit_AsyncFunctionDef = visit_FunctionDef

    def _menu_type(self, node):
        if isinstance(node, ast.Call) and (self._resolve(node.func) or '').endswith('MenuItemData'):
            return self._menu_type(_arg(node, 0, 'menu_type'))
        if isinstance(node, ast.Name) and node.id in self.menu_values:
            return self.menu_values[node.id]
        literal = _string(node)
        if literal:
            return literal
        name = self._resolve(node)
        return name.rsplit('.', 1)[-1] if name else '<dynamic>'

    def visit_Call(self, node):
        name = self._resolve(node.func) or ''
        short = name.rsplit('.', 1)[-1]
        if name in ('eval', 'exec', 'builtins.eval', 'builtins.exec'):
            self.embedded.add('dynamic_execution')
        if name in ('importlib.import_module', '__import__', 'builtins.__import__'):
            imported = _string(_arg(node, 0))
            if imported:
                self.imports.add(imported)
        if short in ('jclass', 'find_class', 'require_class', 'forName'):
            if short != 'forName' or name.endswith('Class.forName'):
                java = _string(_arg(node, 0))
                if java:
                    self.classes.add(java)
        if short in ('add_on_send_message_hook', 'add_hook'):
            value = _string(_arg(node, 0, 'name')) if short == 'add_hook' else ''
            match = _literal(_arg(node, 1, 'match_substring')) if short == 'add_hook' else False
            self.hooks.add(('send' if short == 'add_on_send_message_hook' else 'request', short, value or '<dynamic>' if short == 'add_hook' else '', bool(match)))
            if short == 'add_on_send_message_hook':
                self.capabilities.add(CAP_SEND_MESSAGES)
            elif value and value.startswith(('TL_update', 'TL_updates')):
                self.capabilities.add(CAP_READ_UPDATES)
            else:
                self.capabilities.add(CAP_REQUEST_HOOKS)
        if short in ('on_update', 'on_new_message'):
            self.capabilities.add(CAP_READ_UPDATES)
        if short in ('sendMessage', 'send_message'):
            self.capabilities.add(CAP_SEND_MESSAGES)
        if short == 'send_request':
            self.capabilities.add(CAP_API_REQUESTS)
        if short in METHOD_HOOKS:
            target = self._class_of(_arg(node, 0))
            method = _string(_arg(node, 1, 'method_name')) if short == 'hook_all_methods' else None
            first = _arg(node, 0)
            if isinstance(first, ast.Call) and isinstance(first.func, ast.Attribute):
                declared = first.func.attr
                if declared in ('getDeclaredMethod', 'getMethod'):
                    method = _string(_arg(first, 0))
                elif declared in ('getDeclaredConstructor', 'getConstructor'):
                    method = '<init>'
            if short == 'hook_all_constructors':
                method = '<init>'
            self.hooks.add(('android_method', short, (target or '<dynamic>') + ('.' + method if method else ''), False))
            self.capabilities.add(CAP_ANDROID_METHOD_HOOKS)
        if short == 'add_menu_item':
            self.menus.add(self._menu_type(_arg(node, 0, 'menu_item_data')))
        if short in ('Popen', 'run', 'check_call', 'check_output', 'call', 'system', 'execv', 'spawnv') and name.startswith(('subprocess.', 'os.')):
            self.capabilities.add(CAP_SUBPROCESS)
        if short in ('CDLL', 'PyDLL', 'WinDLL', 'LoadLibrary') and name.startswith(('ctypes.', 'ctypes')):
            self.embedded.add('native_library')
            self.capabilities.add(CAP_NATIVE_CODE)
        if short in ('DexClassLoader', 'InMemoryDexClassLoader'):
            self.embedded.add(short)

    def visit_Constant(self, node):
        value = node.value
        if not isinstance(value, (str, bytes)):
            return
        if isinstance(value, str) and re.search(r'(?i)(?:^|[/\\])[^/\\\s]+\.so(?:$|\b)', value):
            self.embedded.add('native_library')
        if isinstance(value, bytes) and value.startswith(b'dex\n0'):
            self.embedded.add('dex_literal')
        data = value.encode('ascii', 'ignore') if isinstance(value, str) else value
        if len(data) >= 8 and re.match(rb'^[A-Za-z0-9+/=_\-\s]+$', data[:128]):
            try:
                prefix = re.sub(rb'\s', b'', data[:128]).replace(b'-', b'+').replace(b'_', b'/')
                decoded = base64.b64decode(prefix[:len(prefix) // 4 * 4], validate=True)
                if decoded.startswith(b'dex\n0'):
                    self.embedded.add('dex_base64')
            except (ValueError, binascii.Error):
                pass


def _scanner_fingerprint():
    from onegram.fingerprint import code_fingerprint
    functions = [value for value in vars(_Scan).values() if hasattr(value, '__code__')]
    functions += [_name, _literal, _string, _arg]
    return code_fingerprint(functions, (JAVA_PREFIXES, CALLBACKS, METHOD_HOOKS))


_FINGERPRINT = _scanner_fingerprint()


@dataclasses.dataclass(frozen=True)
class _FileScan:
    imports: tuple = ()
    classes: tuple = ()
    hooks: tuple = ()
    menus: tuple = ()
    embedded: tuple = ()
    capabilities: tuple = ()
    minimum: object = None
    failure: str | None = None

    def to_json(self):
        return {'imports': list(self.imports), 'classes': list(self.classes), 'hooks': [list(item) for item in self.hooks],
                'menus': list(self.menus), 'embedded': list(self.embedded), 'capabilities': list(self.capabilities),
                'minimum': self.minimum, 'failure': self.failure}

    @classmethod
    def from_json(cls, value):
        return cls(tuple(value['imports']), tuple(value['classes']), tuple(tuple(item) for item in value['hooks']),
                   tuple(value['menus']), tuple(value['embedded']), tuple(value['capabilities']), value['minimum'],
                   value['failure'])


def _scan_file(name, data):
    scan = _Scan()
    try:
        scan.scan(source_parsing.parse(data.decode('utf-8-sig'), name))
    except RecursionError:
        return _FileScan(failure='%s: statement is nested deeper than the parser allows' % name)
    except (SyntaxError, UnicodeError, MemoryError) as error:
        return _FileScan(failure='%s: %s: %s' % (name, type(error).__name__, error))
    if scan.depth > MAX_NESTING:
        return _FileScan(failure='%s: statement is nested deeper than %d levels' % (name, MAX_NESTING))
    minimum = scan.minimum
    if minimum is not None and not isinstance(minimum, (str, int, float)):
        minimum = str(minimum)
    return _FileScan(tuple(sorted(scan.imports)), tuple(sorted(scan.classes)), tuple(sorted(scan.hooks)),
                     tuple(sorted(scan.menus)), tuple(sorted(scan.embedded)), tuple(sorted(scan.capabilities)), minimum)


class ScanCache:
    LIMIT = 8192
    MAX_CACHE_BYTES = 8 * 1024 * 1024

    def __init__(self, path):
        self._path = path
        self._lock = threading.Lock()
        self._entries = None
        self._dirty = False

    def _load(self):
        if self._entries is None:
            try:
                if os.path.getsize(self._path) > self.MAX_CACHE_BYTES:
                    self._entries = {}
                    return
            except OSError:
                pass
            from onegram.settings_store import read_json
            stored = read_json(self._path, {})
            entries = stored.get('entries') if isinstance(stored, dict) and stored.get('fingerprint') == _FINGERPRINT else None
            self._entries = entries if isinstance(entries, dict) else {}

    def scan(self, name, data):
        key = hashlib.sha256(name.encode('utf-8') + b'\0' + data).hexdigest()
        with self._lock:
            self._load()
            stored = self._entries.pop(key, None)
            if stored is not None:
                try:
                    result = _FileScan.from_json(stored)
                except (KeyError, TypeError, ValueError):
                    result = None
                if result is not None:
                    self._entries[key] = stored
                    return result
        result = _scan_file(name, data)
        with self._lock:
            self._entries[key] = result.to_json()
            while len(self._entries) > self.LIMIT:
                del self._entries[next(iter(self._entries))]
            self._dirty = True
        return result

    def flush(self):
        with self._lock:
            if not self._dirty:
                return
            from onegram.settings_store import write_json_atomically
            try:
                write_json_atomically(self._path, {'fingerprint': _FINGERPRINT, 'entries': self._entries})
            except (OSError, TypeError, ValueError):
                return
            self._dirty = False


def _inspect_binary(name, embedded):
    name = name.lower()
    if name.endswith('.dex'):
        embedded.add('dex_file')
    elif name.endswith(('.so', '.dylib', '.pyd', '.dll')):
        embedded.add('native_library')
    elif name.endswith(('.pyc', '.pyo')):
        embedded.add('python_bytecode')


def security_findings(report):
    embedded = set(report.embedded_code)
    capabilities = set(report.capabilities)
    findings = []
    if CAP_NATIVE_CODE in capabilities or 'native_library' in embedded:
        findings.append('native_code')
    if CAP_SUBPROCESS in capabilities:
        findings.append('subprocess')
    if 'dynamic_execution' in embedded:
        findings.append('dynamic_execution')
    if embedded.intersection(('dex_file', 'dex_literal', 'dex_base64', 'DexClassLoader', 'InMemoryDexClassLoader')):
        findings.append('dex')
    if 'python_bytecode' in embedded:
        findings.append('python_bytecode')
    if report.metadata.get('requirements'):
        findings.append('dependencies')
    if CAP_NETWORK in capabilities and capabilities.intersection((CAP_READ_UPDATES, CAP_REQUEST_HOOKS)):
        findings.append('network_and_messages')
    return findings


def analyze(path, cache=None):
    path = os.fspath(path)
    scans = _Scan()
    files = []
    metadata = {}
    failures = []
    try:
        if os.path.isdir(path):
            entry = None
            if any(os.path.isfile(os.path.join(path, name)) for name in structured.REFMAP_NAMES):
                layout = structured.read_layout(path)
                metadata = dict(layout.metadata)
            else:
                candidates = sorted(name for name in os.listdir(path) if name.endswith('.plugin') and os.path.isfile(os.path.join(path, name)))
                if len(candidates) > 1:
                    raise ValueError('Directory contains multiple .plugin files')
                if not candidates:
                    candidates = [name for name in ('__init__.py', 'main.py') if os.path.isfile(os.path.join(path, name))]
                if not candidates:
                    raise ValueError('Plugin directory needs a .plugin, __init__.py or main.py entry point')
                entry = os.path.join(path, candidates[0])
                with open(entry, 'rb') as source:
                    metadata = parse_metadata(source.read(), entry)
            for directory, subdirectories, names in os.walk(path):
                subdirectories[:] = sorted(name for name in subdirectories if name != '__pycache__')
                for name in sorted(names):
                    source_path = os.path.join(directory, name)
                    relative = os.path.relpath(source_path, path).replace(os.sep, '/')
                    if name.lower().endswith('.py') or source_path == entry:
                        with open(source_path, 'rb') as source:
                            files.append((relative, source.read()))
                    else:
                        _inspect_binary(name, scans.embedded)
        elif structured.is_archive(path):
            with zipfile.ZipFile(path) as archive:
                structured._validate_archive(archive)
                metadata = structured.inspect_archive(path)
                for member in archive.infolist():
                    if not member.is_dir():
                        if member.filename.lower().endswith('.py'):
                            files.append((member.filename, archive.read(member)))
                        else:
                            _inspect_binary(member.filename, scans.embedded)
        elif path.lower().endswith(('.py', '.plugin')):
            with open(path, 'rb') as source:
                data = source.read()
            files.append((os.path.basename(path), data))
            try:
                metadata = parse_metadata(data, path)
            except Exception as error:
                failures.append('%s: %s' % (type(error).__name__, error))
        else:
            raise ValueError('Unsupported plugin extension')
        for name, data in files:
            scanned = cache.scan(name, data) if cache is not None else _scan_file(name, data)
            if scanned.failure is not None:
                failures.append(scanned.failure)
                continue
            scans.imports.update(scanned.imports)
            scans.classes.update(scanned.classes)
            scans.hooks.update(scanned.hooks)
            scans.menus.update(scanned.menus)
            scans.embedded.update(scanned.embedded)
            scans.capabilities.update(scanned.capabilities)
            if scanned.minimum is not None:
                scans.minimum = scanned.minimum
    except (OSError, ValueError, zipfile.BadZipFile, structured.StructuredPluginError) as error:
        failures.append('%s: %s' % (type(error).__name__, error))
    if cache is not None:
        cache.flush()
    java_imports = tuple(sorted(module for module in scans.imports if module.startswith(JAVA_PREFIXES)))
    for module in scans.imports | scans.classes:
        if any(module == root or module.startswith(root + '.') for root in NETWORK_ROOTS):
            scans.capabilities.add(CAP_NETWORK)
        if any(module == root or module.startswith(root + '.') for root in NATIVE_ROOTS):
            scans.capabilities.add(CAP_NATIVE_CODE)
        if module == 'ctypes' or module.startswith('ctypes.'):
            scans.embedded.add('ctypes')
    if scans.minimum is not None and (not os.path.isdir(path) or not any(os.path.isfile(os.path.join(path, name)) for name in structured.REFMAP_NAMES)) and not structured.is_archive(path):
        metadata['min_version'] = str(scans.minimum)
    return PluginReport(path, 'error' if failures else 'ok', '; '.join(failures) or None,
                        _freeze(metadata), tuple(sorted(scans.imports)), java_imports,
                        tuple(sorted(scans.classes)), tuple(_freeze({'kind': kind, 'api': api, 'target': target, 'match_substring': match})
                              for kind, api, target, match in sorted(scans.hooks)), tuple(sorted(scans.menus)),
                        tuple(sorted(scans.embedded)), tuple(sorted(scans.capabilities & CAPABILITIES)),
                        tuple(name for name, _ in files))
