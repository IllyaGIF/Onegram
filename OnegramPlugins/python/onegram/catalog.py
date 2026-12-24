import hashlib
import json
import os
import re
import tempfile
import threading
import time
import urllib.error
import urllib.parse
import urllib.request

from onegram import events, paths, sink, versions
from onegram.settings_store import read_json, write_json_atomically

INDEX_FILE_NAME = 'extera-plugins.json'
INDEX_SCHEMA = 1
MAX_INDEX_BYTES = 1024 * 1024
MAX_PLUGIN_BYTES = 32 * 1024 * 1024
MAX_VERIFIED_BYTES = 4 * 1024 * 1024
MAX_CATEGORIES = 3
MAX_CANDIDATES = 8
REFRESH_INTERVAL = 12 * 60 * 60
PLUGIN_SUFFIXES = ('.elyx.zip', '.eaf.zip', '.plugin', '.elyx', '.eaf')

_USERNAME = re.compile(r'[A-Za-z][A-Za-z0-9_]{3,31}')
_CHECKSUM = re.compile(r'[0-9a-f]{64}')
_TRAILING_VERSION = re.compile(r'(?:[\s._-]*\(\d+\)|[\s._-]+v?\d+(?:\.\d+)*|v\d+(?:\.\d+)*)$', re.IGNORECASE)
_lock = threading.RLock()
_refreshing = set()


class CatalogError(Exception):
    pass


class _SecureRedirectHandler(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, request, response, code, message, headers, url):
        _require_https(url)
        return urllib.request.HTTPRedirectHandler.redirect_request(self, request, response, code, message, headers, url)


def _require_https(url):
    parts = urllib.parse.urlsplit(url)
    if parts.scheme != 'https' or not parts.hostname or parts.username is not None or parts.password is not None:
        raise CatalogError('Only https addresses are supported')
    return parts


def _path():
    return os.path.join(paths.get('data'), 'catalog.json')


def _read():
    state = read_json(_path(), {})
    repositories = state.get('repositories') if isinstance(state, dict) else None
    return repositories if isinstance(repositories, list) else []


def _write(repositories):
    write_json_atomically(_path(), {'repositories': repositories})


def _find(repositories, identifier):
    for repository in repositories:
        if repository['id'] == identifier:
            return repository
    raise CatalogError('Unknown plugin repository')


def _update(identifier, **values):
    with _lock:
        repositories = _read()
        repository = _find(repositories, identifier)
        repository.update(values)
        _write(repositories)


def parse_address(text):
    address = str(text or '').strip().rstrip('/')
    if address.startswith('@'):
        address = address[1:]
    if _USERNAME.fullmatch(address):
        return 'channel', address
    if '://' not in address:
        address = 'https://' + address
    elif address.lower().startswith('http://'):
        address = 'https://' + address[len('http://'):]
    parts = _require_https(address)
    host = parts.hostname.lower()
    segments = [segment for segment in parts.path.split('/') if segment]
    if host in ('t.me', 'telegram.me', 'telegram.dog'):
        if segments and segments[0] == 's':
            segments = segments[1:]
        if len(segments) != 1 or not _USERNAME.fullmatch(segments[0]):
            raise CatalogError('Unsupported repository address')
        return 'channel', segments[0]
    if host in ('github.com', 'www.github.com'):
        if len(segments) < 2:
            raise CatalogError('Unsupported repository address')
        owner, name = segments[0], segments[1]
        if name.endswith('.git'):
            name = name[:-4]
        rest = segments[2:]
        if rest and rest[0] not in ('tree', 'blob') or len(rest) == 1:
            raise CatalogError('Unsupported repository address')
        if rest and rest[-1] == INDEX_FILE_NAME:
            rest = rest[:-1]
        address = 'https://github.com/%s/%s' % (owner, name)
        if len(rest) > 1:
            address += '/tree/' + '/'.join(rest[1:])
        return 'index', address
    return 'index', address


def index_urls(address):
    parts = urllib.parse.urlsplit(address)
    if parts.hostname != 'github.com':
        return [address]
    segments = [segment for segment in parts.path.split('/') if segment]
    owner, name = segments[0], segments[1]
    reference = segments[3] if len(segments) > 3 else None
    location = '/'.join(segments[4:] + [INDEX_FILE_NAME])
    urls = ['https://raw.githubusercontent.com/%s/%s/%s/%s' % (owner, name, reference or 'HEAD', location)]
    if reference is not None:
        urls.append('https://cdn.jsdelivr.net/gh/%s/%s@%s/%s' % (owner, name, reference, location))
    return urls


def _open(url, headers=None, timeout=30):
    _require_https(url)
    request = urllib.request.Request(url, headers=dict({'User-Agent': 'Onegram-Plugins'}, **(headers or {})))
    return urllib.request.build_opener(_SecureRedirectHandler()).open(request, timeout=timeout)


def _text(value, limit=4096):
    return value.strip()[:limit] if isinstance(value, str) else ''


def _texts(value, limit):
    if isinstance(value, str):
        value = value.split(',')
    if not isinstance(value, list):
        return []
    return [item.strip() for item in value if isinstance(item, str) and item.strip()][:limit]


def plugin_suffix(file_name):
    lowered = str(file_name or '').lower()
    return next((suffix for suffix in PLUGIN_SUFFIXES if lowered.endswith(suffix)), None)


def _parse_plugin(value, base_url):
    if not isinstance(value, dict):
        return None
    identifier, name, version = (_text(value.get(key), 128) for key in ('id', 'name', 'version'))
    checksum = _text(value.get('sha256'))
    size = value.get('size')
    location = _text(value.get('file'))
    if not identifier or not name or not version or not location or not _CHECKSUM.fullmatch(checksum):
        return None
    if isinstance(size, bool) or not isinstance(size, int) or not 0 < size <= MAX_PLUGIN_BYTES:
        return None
    url = urllib.parse.urljoin(base_url, location)
    try:
        file_name = urllib.parse.unquote(_require_https(url).path.rsplit('/', 1)[-1])
    except (CatalogError, ValueError):
        return None
    if plugin_suffix(file_name) is None or file_name.startswith('.') or os.path.basename(file_name) != file_name or '\\' in file_name:
        return None
    return {'key': identifier, 'id': identifier, 'name': name, 'version': version, 'url': url, 'file_name': file_name,
            'sha256': checksum, 'size': size, 'description': _text(value.get('description')), 'author': _text(value.get('author'), 256),
            'icon': _text(value.get('icon'), 128), 'app_version': _text(value.get('app_version'), 128),
            'sdk_version': _text(value.get('sdk_version'), 128), 'categories': _texts(value.get('category'), MAX_CATEGORIES)}


def _load_index(repository):
    failure = None
    for url in index_urls(repository['address']):
        headers = {'Accept': 'application/json'}
        if repository.get('etag') and repository.get('source') == url:
            headers['If-None-Match'] = repository['etag']
        try:
            with _open(url, headers) as response:
                data = response.read(MAX_INDEX_BYTES + 1)
                final_url, etag = response.geturl(), response.headers.get('ETag')
        except urllib.error.HTTPError as error:
            if error.code == 304:
                return {}
            failure = CatalogError('HTTP %d' % error.code)
            continue
        except OSError as error:
            failure = CatalogError(str(getattr(error, 'reason', None) or error))
            continue
        if len(data) > MAX_INDEX_BYTES:
            raise CatalogError('The repository index is too large')
        try:
            index = json.loads(data.decode('utf-8'))
        except ValueError as error:
            raise CatalogError('The repository index is not valid JSON') from error
        schema = index.get('schema') if isinstance(index, dict) else None
        title = _text(index.get('name'), 128) if isinstance(index, dict) else ''
        if not isinstance(schema, int) or schema < 1 or not title or not isinstance(index.get('plugins'), list):
            raise CatalogError('The repository index has an invalid format')
        if schema > INDEX_SCHEMA:
            raise CatalogError('The repository index requires a newer client')
        plugins = {}
        for value in index['plugins']:
            plugin = _parse_plugin(value, final_url)
            if plugin is not None:
                plugins.setdefault(plugin['id'], plugin)
        return {'title': title, 'plugins': list(plugins.values()), 'etag': etag, 'source': url}
    raise failure


def _refresh_index(repository):
    identifier = repository['id']
    try:
        values = _load_index(repository)
        values.update(error=None, updated_at=int(time.time()))
    except Exception as error:
        if not isinstance(error, CatalogError):
            sink.report_exception('Plugin repository %s' % repository['address'])
        values = {'error': str(error)}
    with _lock:
        _refreshing.discard(identifier)
        if any(item['id'] == identifier for item in _read()):
            _update(identifier, **values)
    events.post('catalog', identifier)


def refresh(force=False):
    now = time.time()
    channels = []
    with _lock:
        for repository in _read():
            updated = repository.get('updated_at') or 0
            if repository['id'] in _refreshing or not force and 0 <= now - updated < REFRESH_INTERVAL:
                continue
            if repository['kind'] == 'channel':
                channels.append({'id': repository['id'], 'address': repository['address']})
                continue
            _refreshing.add(repository['id'])
            threading.Thread(target=_refresh_index, args=(repository,), name='onegram-plugin-catalog', daemon=True).start()
    return channels


def add(address):
    kind, normalized = parse_address(address)
    identifier = kind + ':' + normalized.lower()
    with _lock:
        repositories = _read()
        if not any(repository['id'] == identifier for repository in repositories):
            repositories.append({'id': identifier, 'kind': kind, 'address': normalized, 'title': normalized, 'plugins': [],
                                 'updated_at': 0, 'error': None})
            _write(repositories)
    return identifier


def remove(identifier):
    with _lock:
        repositories = _read()
        _write([repository for repository in repositories if repository['id'] != identifier])
    return True


def _stem(text):
    stem = str(text or '')
    suffix = plugin_suffix(stem)
    if suffix is not None:
        stem = stem[:-len(suffix)]
    shortened = _TRAILING_VERSION.sub('', stem)
    while shortened and shortened != stem:
        stem, shortened = shortened, _TRAILING_VERSION.sub('', shortened)
    return re.sub(r'[\W_]+', '', stem.casefold())


def store_channel(identifier, title, documents):
    with _lock:
        repositories = _read()
        repository = _find(repositories, identifier)
        known = {plugin['message_id']: plugin for plugin in repository.get('plugins') or ()}
        plugins = {}
        for document in sorted(documents, key=lambda item: -int(item['message_id'])):
            if plugin_suffix(document['file_name']) is None:
                continue
            message_id = int(document['message_id'])
            plugin = known.get(message_id)
            if plugin is None:
                file_name = str(document['file_name'])
                plugin = {'key': str(message_id), 'message_id': message_id, 'file_name': file_name,
                          'name': file_name[:-len(plugin_suffix(file_name))], 'size': int(document['size']),
                          'description': _text(document.get('caption'))}
            plugins.setdefault(plugin.get('id') or _stem(plugin['file_name']), plugin)
        repository.update(title=_text(title, 128) or repository['address'], plugins=list(plugins.values()), error=None,
                          updated_at=int(time.time()))
        _write(repositories)
    events.post('catalog', identifier)
    return candidates(identifier)


def channel_failed(identifier, message):
    _update(identifier, error=str(message))
    events.post('catalog', identifier)
    return True


def candidates(identifier):
    from onegram import plugins
    installed = set()
    for record in plugins.manager().records():
        installed.update((_stem(record.id), _stem(record.metadata['name'])))
    with _lock:
        repository = _find(_read(), identifier)
    return [plugin['message_id'] for plugin in repository['plugins']
            if 'id' not in plugin and plugin['size'] <= MAX_VERIFIED_BYTES and _stem(plugin['file_name']) in installed][:MAX_CANDIDATES]


def verify(identifier, message_id, path):
    from onegram import plugins, structured
    if structured.is_encrypted(path):
        return False
    metadata = plugins.manager().preview(path)
    with _lock:
        repositories = _read()
        repository = _find(repositories, identifier)
        for plugin in repository['plugins']:
            if plugin.get('message_id') == int(message_id):
                plugin.update({key: _text(metadata.get(key)) for key in ('id', 'name', 'version', 'author', 'description', 'icon',
                                                                         'app_version', 'sdk_version')})
                break
        else:
            return False
        _write(repositories)
    events.post('catalog', identifier)
    return True


def _describe(plugin, repository, manager):
    result = {key: value for key, value in plugin.items() if key not in ('url', 'sha256')}
    result['repository'] = repository['id']
    record = manager.record(plugin['id']) if plugin.get('id') else None
    result['installed_version'] = _text(record.metadata.get('version')) if record is not None else ''
    result['update'] = bool(record is not None and plugin.get('version') and
                            versions.compare(plugin['version'], result['installed_version']) > 0)
    result['problems'] = manager.check_compatibility({key: plugin.get(key) or None for key in ('app_version', 'sdk_version')})
    return result


def describe():
    from onegram import plugins
    manager = plugins.manager()
    with _lock:
        repositories = _read()
        refreshing = set(_refreshing)
    return [{'id': repository['id'], 'kind': repository['kind'], 'address': repository['address'], 'title': repository['title'],
             'error': repository.get('error') or '', 'updated_at': repository.get('updated_at') or 0,
             'refreshing': repository['id'] in refreshing,
             'plugins': [_describe(plugin, repository, manager) for plugin in repository.get('plugins') or ()]}
            for repository in repositories]


def _download(plugin):
    directory = os.path.join(paths.get('cache'), 'plugin-catalog', plugin['sha256'])
    target = os.path.join(directory, plugin['file_name'])
    from onegram.plugins import KIND_FILE, _sha256
    if os.path.isfile(target) and _sha256(KIND_FILE, target) == plugin['sha256']:
        return target
    os.makedirs(directory, exist_ok=True)
    descriptor, temporary = tempfile.mkstemp(prefix='.download-', dir=directory)
    try:
        digest = hashlib.sha256()
        received = 0
        with os.fdopen(descriptor, 'wb') as output, _open(plugin['url'], timeout=60) as response:
            for block in iter(lambda: response.read(65536), b''):
                received += len(block)
                if received > plugin['size']:
                    break
                digest.update(block)
                output.write(block)
        if received != plugin['size'] or digest.hexdigest() != plugin['sha256']:
            raise CatalogError('The downloaded file does not match the size or SHA-256 published by the repository')
        os.replace(temporary, target)
    finally:
        if os.path.exists(temporary):
            os.remove(temporary)
    return target


def _perform_download(token, plugin):
    try:
        payload = {'token': token, 'path': _download(plugin), 'file_name': plugin['file_name']}
    except Exception as error:
        if not isinstance(error, (CatalogError, OSError)):
            sink.report_exception('Plugin download %s' % plugin['id'])
        payload = {'token': token, 'error': str(error)}
    events.post('catalog_file', payload)


def download(identifier, key, token):
    with _lock:
        repository = _find(_read(), identifier)
        plugin = next((plugin for plugin in repository['plugins'] if plugin['key'] == key and 'url' in plugin), None)
    if plugin is None:
        raise CatalogError('The plugin is no longer available in the repository')
    threading.Thread(target=_perform_download, args=(token, plugin), name='onegram-plugin-download', daemon=True).start()
    return True
