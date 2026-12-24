import json
import os
import pathlib
import re
import sys
import tempfile
import urllib.request

_NORMALIZE = re.compile(r'[^A-Za-z0-9]')


class AssetNotFoundException(KeyError):
    pass


class AssetsDirNotFoundException(FileNotFoundError):
    pass


class LazyDict(dict):
    def __getattr__(self, name):
        if name.startswith('__') and name.endswith('__'):
            raise AttributeError(name)
        try:
            return self[name]
        except KeyError:
            raise

    def __setattr__(self, name, value):
        self[name] = value

    @classmethod
    def wrap(cls, value):
        if isinstance(value, dict) and not isinstance(value, cls):
            return cls({key: cls.wrap(item) for key, item in value.items()})
        if isinstance(value, list):
            return [cls.wrap(item) for item in value]
        return value


def normalize_name(filename):
    stem = filename.split('.', 1)[0] if not filename.startswith('.') else filename
    return _NORMALIZE.sub('_', stem)


class Asset(object):
    def __init__(self, dir_path, filename, name=None):
        self._directory = pathlib.Path(dir_path)
        self.filename = filename
        self.name = name or normalize_name(filename)

    @property
    def ext(self):
        return self.filename.rsplit('.', 1)[1] if '.' in self.filename else ''

    @property
    def path(self):
        return (self._directory / self.filename).resolve()

    @property
    def path_str(self):
        return str(self.path)

    @property
    def java_file(self):
        from onegram import jvm
        return jvm.find_class('java.io.File')._python_class(self.path_str)

    @classmethod
    def from_path(cls, path):
        if hasattr(path, 'getAbsolutePath'):
            path = path.getAbsolutePath()
        resolved = pathlib.Path(str(path)).resolve()
        if not resolved.is_file():
            raise AssetNotFoundException(str(resolved))
        return cls(resolved.parent, resolved.name)

    @classmethod
    def temp_asset_from_url(cls, url, filename):
        directory = pathlib.Path(tempfile.mkdtemp(prefix='elyx-asset-'))
        target = directory / os.path.basename(filename)
        request = urllib.request.Request(url, headers={'User-Agent': 'Onegram-Elyx'})
        with urllib.request.urlopen(request, timeout=60) as response, open(target, 'wb') as output:
            while True:
                chunk = response.read(65536)
                if not chunk:
                    break
                output.write(chunk)
        return cls(directory, target.name)

    def content_bytes(self):
        try:
            with open(self.path, 'rb') as handle:
                return handle.read()
        except FileNotFoundError as error:
            raise AssetNotFoundException(self.path_str) from error

    def content_string(self):
        return self.content_bytes().decode('utf-8-sig')

    def content_json(self):
        return json.loads(self.content_string())

    def content_yaml(self):
        from onegram.structured import load_yaml
        return load_yaml(self.content_string())

    def content(self):
        extension = self.ext.lower()
        if extension == 'json':
            return self.content_json()
        if extension in ('yaml', 'yml'):
            return self.content_yaml()
        data = self.content_bytes()
        try:
            return data.decode('utf-8')
        except UnicodeDecodeError:
            return data

    def __fspath__(self):
        return self.path_str

    def __repr__(self):
        return 'Asset(%r)' % self.path_str


class Assets(object):
    def __init__(self, dir_path, root=None):
        self._directory = pathlib.Path(dir_path).resolve()
        self._root = pathlib.Path(root).resolve() if root is not None else self._directory
        if not self._directory.is_dir():
            raise AssetsDirNotFoundException(str(self._directory))

    @property
    def dir_path(self):
        return self._directory

    @property
    def parent(self):
        if self._directory == self._root:
            return self
        return Assets(self._directory.parent, self._root)

    def _children(self):
        if not self._directory.is_dir():
            raise AssetsDirNotFoundException(str(self._directory))
        return sorted(os.listdir(self._directory))

    def _resolve(self, name):
        name = str(name).replace('\\', '/').strip('/')
        if not name:
            return self
        if '/' in name:
            head, tail = name.split('/', 1)
            child = self._resolve(head)
            if not isinstance(child, Assets):
                raise AssetNotFoundException(name)
            return child._resolve(tail)
        if name in ('..', '.'):
            raise ValueError('Invalid asset path %r' % name)
        children = self._children()
        if name in children:
            return self._wrap(name)
        normalized = normalize_name(name)
        matches = [child for child in children if normalize_name(child) == normalized]
        if not matches:
            raise AssetNotFoundException(name)
        directories = [child for child in matches if (self._directory / child).is_dir()]
        return self._wrap((directories or matches)[0])

    def _wrap(self, child):
        path = self._directory / child
        if path.is_dir():
            return Assets(path, self._root)
        return Asset(self._directory, child)

    def get(self, name):
        return self._resolve(name)

    def __getitem__(self, name):
        return self._resolve(name)

    def __getattr__(self, name):
        if name.startswith('_'):
            raise AttributeError(name)
        try:
            return self._resolve(name)
        except AssetNotFoundException as error:
            raise AttributeError(name) from error

    def __contains__(self, name):
        try:
            self._resolve(name)
            return True
        except (AssetNotFoundException, ValueError):
            return False

    def __iter__(self):
        return iter(self._children())

    def __len__(self):
        return len(self._children())

    def __repr__(self):
        return 'Assets(%r)' % str(self._directory)


def _selected_locale():
    from onegram import runtime
    language = (runtime.config().get('elyx_language') or runtime.config().get('language') or 'en')
    return language.replace('-', '_').split('_')[0].lower()


class Strings(object):
    def __init__(self, all_strings):
        catalog = {}
        for locale, values in (all_strings or {}).items():
            if isinstance(values, dict):
                catalog[str(locale).lower()] = dict(values)
        self._catalog = catalog

    def _lookup(self, key, locale):
        for candidate in (locale, 'en'):
            values = self._catalog.get(candidate)
            if values is not None and key in values:
                return True, values[key]
        return False, None

    def get(self, key, default=None):
        found, value = self._lookup(key, _selected_locale())
        if found:
            return value
        return default if default is not None else key

    def get_with_locale(self, key, locale=None, default=None):
        found, value = self._lookup(key, (locale or _selected_locale()).lower())
        if found:
            return value
        return default if default is not None else key

    def __call__(self, key, *args, default=None, locale=None, **kwargs):
        value = self.get_with_locale(key, locale=locale, default=default)
        if isinstance(value, str) and (args or kwargs):
            try:
                return value.format(*args, **kwargs)
            except (IndexError, KeyError, ValueError):
                return value
        return value

    def __getitem__(self, key):
        return self.get(key)

    def __getattr__(self, name):
        if name.startswith('_'):
            raise AttributeError(name)
        return self.get(name)

    def __contains__(self, key):
        return self._lookup(key, _selected_locale())[0]

    def pluralize(self, count, key, locale=None):
        forms = self.get_with_locale(key, locale=locale)
        if not isinstance(forms, (list, tuple)) or not forms:
            return '%s %s' % (count, forms)
        number = abs(int(count))
        if number % 10 == 1 and number % 100 != 11:
            index = 0
        elif 2 <= number % 10 <= 4 and not 12 <= number % 100 <= 14:
            index = 1
        else:
            index = 2
        index = min(index, len(forms) - 1)
        return '%s %s' % (count, forms[index])

    def locales(self):
        return sorted(self._catalog)


class SettingsController(object):
    def __init__(self, plugin_id):
        self._plugin_id = str(plugin_id)

    def _store(self):
        from onegram import plugins
        record = plugins.manager().record(self._plugin_id)
        if record is not None:
            return record.settings
        from onegram import paths
        from onegram.settings_store import shared_store
        return shared_store(os.path.join(paths.get('settings'), self._plugin_id + '.json'))

    def get_settings(self):
        return self._store().export()

    def get_setting(self, key, default=None):
        return self._store().get(key, default)

    get = get_setting

    def set_setting(self, key, value, reload_settings=False):
        self._store().set(key, value)
        if reload_settings:
            from onegram import plugins
            plugins.manager().reload_settings(self._plugin_id)

    set = set_setting

    def clear_settings(self):
        self._store().clear()

    def __getitem__(self, key):
        return self._store().get(key)

    def __setitem__(self, key, value):
        self.set_setting(key, value)

    def __call__(self, key, default=None):
        return self.get_setting(key, default)

    def __repr__(self):
        return 'SettingsController(%r)' % self._plugin_id


def build(record):
    from onegram import structured
    layout = record.layout
    environment = {'settings': SettingsController(record.id), 'metainfo': dict(record.metadata), 'refmap': LazyDict.wrap(dict(layout.refmap))}
    if layout.assets is not None and os.path.isdir(layout.assets) and os.listdir(layout.assets):
        environment['assets'] = Assets(layout.assets)
    if layout.strings is not None:
        catalog = structured.read_strings_from_directory(layout.strings, execute_python=True)
        if any(catalog.values()):
            environment['strings'] = Strings(catalog)
    return environment


def caller_record(depth=2):
    from onegram import plugins, structured
    frame = sys._getframe(depth)
    while frame is not None:
        namespace = frame.f_globals.get('__elyx_namespace__')
        if namespace is not None:
            record = structured.record_for_namespace(namespace)
            if record is not None:
                return record
        record = plugins.plugin_for_file(frame.f_code.co_filename)
        if record is not None:
            return record
        frame = frame.f_back
    return None
