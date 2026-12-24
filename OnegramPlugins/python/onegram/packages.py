import email.parser
import hashlib
import importlib
import importlib.metadata
import json
import os
import shutil
import sys
import tempfile
import threading
import urllib.error
import urllib.request
import zipfile

from onegram import capability_gate, paths, sink
from onegram.settings_store import read_json, write_json_atomically

INDEX = 'https://pypi.org/pypi/%s/json'
_lock = threading.RLock()
PYTHON_VERSION = '%d.%d.%d' % sys.version_info[:3]
BUILT_IN_VERSIONS = {'pillow': '11.3.0'}


class PackageError(Exception):
    pass


def _packaging():
    try:
        from packaging.markers import default_environment
        from packaging.requirements import Requirement
        from packaging.specifiers import SpecifierSet
        from packaging.utils import canonicalize_name, parse_wheel_filename
        from packaging.version import InvalidVersion, Version
    except ImportError as error:
        raise PackageError('The packaging library is unavailable') from error
    return Requirement, SpecifierSet, canonicalize_name, parse_wheel_filename, Version, InvalidVersion, default_environment


def _state_path():
    return os.path.join(paths.get('data'), 'packages.json')


def _state():
    state = read_json(_state_path(), {})
    if not isinstance(state, dict):
        state = {}
    state.setdefault('packages', {})
    state.setdefault('plugins', {})
    return state


def _save(state):
    write_json_atomically(_state_path(), state)


def _environment():
    *_, default_environment = _packaging()
    environment = default_environment()
    environment.update({'sys_platform': sys.platform, 'platform_system': 'Linux', 'os_name': 'posix',
                        'python_version': '%d.%d' % sys.version_info[:2], 'python_full_version': PYTHON_VERSION,
                        'implementation_name': 'cpython', 'platform_python_implementation': 'CPython'})
    return environment


def _installed_version(name):
    built_in = BUILT_IN_VERSIONS.get(name.lower())
    if built_in is not None:
        return built_in
    try:
        return importlib.metadata.version(name)
    except importlib.metadata.PackageNotFoundError:
        return None


def _satisfied(requirement):
    version = _installed_version(requirement.name)
    if version is None:
        return False
    return not requirement.specifier or requirement.specifier.contains(version, prereleases=True)


def missing_bundled(requirements):
    Requirement, *_ = _packaging()
    environment = _environment()
    missing = []
    for text in requirements:
        requirement = Requirement(text)
        if requirement.marker is not None and not requirement.marker.evaluate(environment):
            continue
        if not _satisfied(requirement):
            missing.append(text)
    return missing


def _fetch_json(name):
    request = urllib.request.Request(INDEX % name, headers={'User-Agent': 'Onegram-Plugins', 'Accept': 'application/json'})
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            return json.loads(response.read().decode('utf-8'))
    except urllib.error.HTTPError as error:
        if error.code == 404:
            raise PackageError('Package not found: %s' % name) from error
        raise PackageError('PyPI request for %s failed: HTTP %d' % (name, error.code)) from error
    except urllib.error.URLError as error:
        raise PackageError('Unable to reach PyPI for %s: %s' % (name, error.reason)) from error


def _wheel_compatible(filename):
    *_, parse_wheel_filename, _, _, _ = _packaging()
    try:
        _, _, _, tags = parse_wheel_filename(filename)
    except Exception:
        return False
    for tag in tags:
        if tag.abi != 'none' or tag.platform != 'any':
            continue
        interpreter = tag.interpreter
        if interpreter == 'py3' or interpreter == 'cp311' or (interpreter.startswith('py3') and interpreter[3:].isdigit() and int(interpreter[3:] or 0) <= 11):
            return True
    return False


def _python_ok(requires_python):
    if not requires_python:
        return True
    _, SpecifierSet, *_ = _packaging()
    try:
        return SpecifierSet(requires_python).contains(PYTHON_VERSION, prereleases=True)
    except Exception:
        return True


def _choose(name, specifiers):
    _, _, canonicalize_name, _, Version, InvalidVersion, _ = _packaging()
    data = _fetch_json(name)
    candidates = []
    for text, files in data.get('releases', {}).items():
        try:
            version = Version(text)
        except InvalidVersion:
            continue
        if any(not specifier.contains(version, prereleases=bool(specifier.prereleases)) for specifier in specifiers):
            continue
        wheels = [item for item in files if item.get('packagetype') == 'bdist_wheel' and not item.get('yanked') and _wheel_compatible(item.get('filename', '')) and _python_ok(item.get('requires_python'))]
        if wheels:
            candidates.append((version, wheels[0]))
    if not candidates:
        raise PackageError('No pure-Python wheel found for %s%s' % (name, ''.join(' ' + str(item) for item in specifiers)))
    stable = [item for item in candidates if not item[0].is_prerelease]
    version, wheel = max(stable or candidates, key=lambda item: item[0])
    return canonicalize_name(data.get('info', {}).get('name') or name), str(version), wheel


def _download(wheel, directory):
    expected = (wheel.get('digests') or {}).get('sha256')
    if not expected:
        raise PackageError('PyPI did not provide a checksum for %s' % wheel['filename'])
    if not wheel['url'].startswith('https://'):
        raise PackageError('Insecure download address for %s' % wheel['filename'])
    target = os.path.join(directory, os.path.basename(wheel['filename']))
    request = urllib.request.Request(wheel['url'], headers={'User-Agent': 'Onegram-Plugins'})
    digest = hashlib.sha256()
    with urllib.request.urlopen(request, timeout=120) as response, open(target, 'wb') as output:
        while True:
            chunk = response.read(65536)
            if not chunk:
                break
            digest.update(chunk)
            output.write(chunk)
    if digest.hexdigest() != expected:
        raise PackageError('Checksum mismatch for %s' % wheel['filename'])
    return target


def _metadata(archive):
    for name in archive.namelist():
        if name.endswith('.dist-info/METADATA') and name.count('/') == 1:
            return email.parser.BytesParser().parsebytes(archive.read(name))
    raise PackageError('Wheel metadata is missing')


def _dependencies(message):
    Requirement, *_ = _packaging()
    environment = _environment()
    environment['extra'] = ''
    result = []
    for text in message.get_all('Requires-Dist') or ():
        requirement = Requirement(text)
        if requirement.marker is not None and not requirement.marker.evaluate(environment):
            continue
        result.append(requirement)
    return result


def _install_wheel(path, site_packages, owned_files):
    staged = []
    root = os.path.realpath(site_packages)
    with zipfile.ZipFile(path) as archive:
        entries = []
        seen = set()
        for member in archive.infolist():
            name = member.filename
            if name.endswith('/'):
                continue
            parts = [part for part in name.split('/') if part]
            if not parts or any(part == '..' for part in parts):
                raise PackageError('Unsafe wheel entry %s' % name)
            if parts[0].endswith('.data') and len(parts) > 2 and parts[1] in ('purelib', 'platlib'):
                parts = parts[2:]
            elif parts[0].endswith('.data'):
                continue
            target = os.path.realpath(os.path.join(site_packages, *parts))
            if not target.startswith(root + os.sep):
                raise PackageError('Unsafe wheel entry %s' % name)
            relative = os.path.relpath(target, site_packages)
            if os.path.exists(target) and relative not in owned_files:
                raise PackageError('File conflict while installing %s: %s' % (os.path.basename(path), relative))
            if relative in seen:
                raise PackageError('Duplicate wheel entry: %s' % relative)
            seen.add(relative)
            entries.append((member, target, relative))
        try:
            for member, target, relative in entries:
                os.makedirs(os.path.dirname(target), exist_ok=True)
                partial = target + '.installing'
                with archive.open(member) as source, open(partial, 'wb') as output:
                    staged.append(partial)
                    shutil.copyfileobj(source, output)
        except BaseException:
            _remove_files(site_packages, [os.path.relpath(partial, site_packages) for partial in staged])
            raise
    for partial, (member, target, relative) in zip(staged, entries):
        os.replace(partial, target)
    return [relative for member, target, relative in entries]


def _remove_files(site_packages, files):
    directories = set()
    for relative in files:
        target = os.path.join(site_packages, relative)
        try:
            os.remove(target)
        except FileNotFoundError:
            pass
        directories.add(os.path.dirname(target))
    for directory in sorted(directories, key=len, reverse=True):
        current = directory
        while current.startswith(site_packages) and current != site_packages:
            try:
                os.rmdir(current)
            except OSError:
                break
            current = os.path.dirname(current)


def _constraints(state, name, extra):
    Requirement, SpecifierSet, canonicalize_name, *_ = _packaging()
    specifiers = []
    for owner, requirements in state['plugins'].items():
        for text in requirements:
            requirement = Requirement(text)
            if canonicalize_name(requirement.name) == name and requirement.specifier:
                specifiers.append(requirement.specifier)
    for package in state['packages'].values():
        for text in package.get('requires', ()):
            requirement = Requirement(text)
            if canonicalize_name(requirement.name) == name and requirement.specifier:
                specifiers.append(requirement.specifier)
    specifiers.extend(extra)
    return specifiers


def ensure(plugin_id, requirements):
    Requirement, SpecifierSet, canonicalize_name, *_ = _packaging()
    parsed = []
    environment = _environment()
    for text in requirements:
        requirement = Requirement(text)
        if requirement.marker is not None and not requirement.marker.evaluate(environment):
            continue
        parsed.append(requirement)
    with _lock:
        state = _state()
        state['plugins'][plugin_id] = [str(item) for item in parsed]
        pending = [item for item in parsed if not _satisfied(item)]
        if not pending:
            _save(state)
            return
        site_packages = paths.get('site_packages')
        workspace = tempfile.mkdtemp(prefix='onegram-pip-', dir=paths.get('cache'))
        try:
            queue = list(pending)
            visited = set()
            while queue:
                requirement = queue.pop(0)
                name = canonicalize_name(requirement.name)
                if name in visited:
                    continue
                visited.add(name)
                if _satisfied(requirement):
                    continue
                specifiers = _constraints(state, name, [requirement.specifier] if requirement.specifier else [])
                with capability_gate.engine_operation():
                    resolved_name, version, wheel = _choose(requirement.name, specifiers)
                sink.write(4, 'pip', 'Installing %s %s for %s' % (resolved_name, version, plugin_id))
                previous = state['packages'].get(resolved_name)
                with capability_gate.engine_operation():
                    path = _download(wheel, workspace)
                with zipfile.ZipFile(path) as archive:
                    dependencies = _dependencies(_metadata(archive))
                owned = set(previous.get('files', ())) if previous else set()
                files = _install_wheel(path, site_packages, owned)
                _remove_files(site_packages, owned.difference(files))
                state['packages'][resolved_name] = {'version': version, 'files': files, 'requires': [str(item) for item in dependencies]}
                _save(state)
                importlib.invalidate_caches()
                queue.extend(dependencies)
        finally:
            shutil.rmtree(workspace, ignore_errors=True)
        _save(state)
    importlib.invalidate_caches()
    unsatisfied = [str(item) for item in parsed if not _satisfied(item)]
    if unsatisfied:
        raise PackageError('Dependency conflict: %s' % ', '.join(unsatisfied))


def release(plugin_id):
    Requirement, SpecifierSet, canonicalize_name, *_ = _packaging()
    with _lock:
        state = _state()
        if plugin_id not in state['plugins']:
            return
        del state['plugins'][plugin_id]
        needed = set()
        queue = [Requirement(text) for requirements in state['plugins'].values() for text in requirements]
        while queue:
            requirement = queue.pop()
            name = canonicalize_name(requirement.name)
            if name in needed:
                continue
            needed.add(name)
            package = state['packages'].get(name)
            if package is not None:
                queue.extend(Requirement(text) for text in package.get('requires', ()))
        site_packages = paths.get('site_packages')
        for name in [name for name in state['packages'] if name not in needed]:
            _remove_files(site_packages, state['packages'][name].get('files', ()))
            del state['packages'][name]
        _save(state)
    importlib.invalidate_caches()


def installed():
    with _lock:
        state = _state()
    return {name: package.get('version') for name, package in state['packages'].items()}
