import collections
import contextlib
import inspect
import itertools
import re
import threading
import urllib.parse

from onegram import lifecycle, scope, sink

try:
    import _onegram
except ImportError:
    _onegram = None

_lock = threading.RLock()
_handlers = {}
_sequence = itertools.count(1)
_opening = collections.Counter()
_STANDARD = ('intent', 'scheme', 'host', 'path', 'query_args', 'action', 'flags', 'type', 'categories')


class Handler(object):
    def __init__(self, identifier, phase, callback, filters, priority, record):
        self.identifier = identifier
        self.phase = phase
        self.callback = callback
        self.filters = filters
        self.priority = int(priority)
        self.record = record
        self.context = scope.capture()
        self.sequence = next(_sequence)
        path = filters.get('path')
        self.path_names = []
        self.path_regex = None
        if path is not None:
            path = path if path.startswith('/') else '/' + path
            filters['path'] = path
            pattern = ''
            position = 0
            for match in re.finditer(r'\{([A-Za-z_][A-Za-z0-9_]*)\}', path):
                pattern += re.escape(path[position:match.start()]) + '(?P<%s>[^/]+)' % match.group(1)
                self.path_names.append(match.group(1))
                position = match.end()
            pattern += re.escape(path[position:])
            self.path_regex = re.compile('^' + pattern + '/?$')

    def match(self, intent):
        filters = self.filters
        native_url = isinstance(intent, str)
        if native_url:
            data = urllib.parse.urlsplit(intent)
            scheme, host, path = data.scheme, data.hostname, data.path
            query_text = data.query
            action, flags, content_type = 'android.intent.action.VIEW', 0, None
            categories = {'android.intent.category.BROWSABLE'}
        else:
            data = intent.getData()
            scheme = (data.getScheme() if data is not None else None)
            host = (data.getHost() if data is not None else None)
            path = (data.getPath() if data is not None else None)
            query_text = data.getEncodedQuery() if data is not None else ''
            action, flags, content_type = intent.getAction(), intent.getFlags(), intent.getType()
            categories = set(intent.getCategories() or ())
        if filters.get('scheme') is not None and (scheme or '').lower() != filters['scheme'].lower():
            return None
        if filters.get('host') is not None and (host or '').lower() != filters['host'].lower():
            return None
        values = {}
        if self.path_regex is not None:
            match = self.path_regex.match(path or '/')
            if match is None:
                return None
            values.update({name: urllib.parse.unquote(value) for name, value in match.groupdict().items()})
        query = dict(urllib.parse.parse_qsl(query_text or '', keep_blank_values=True))
        for name in filters.get('required_path_args_names') or ():
            if name not in query:
                return None
        if filters.get('action') is not None and action != filters['action']:
            return None
        for flag in filters.get('whitelist_flags') or ():
            if flags & int(flag) != int(flag):
                return None
        for flag in filters.get('blacklist_flags') or ():
            if flags & int(flag):
                return None
        if filters.get('type') is not None and content_type != filters['type']:
            return None
        for category in filters.get('categories') or ():
            if category not in categories:
                return None
        context = dict(query)
        context.update(values)
        context.update({'intent': None if native_url else intent, 'url': intent if native_url else str(data) if data is not None else '',
                        'scheme': scheme, 'host': host, 'path': path, 'query_args': query,
                        'action': action, 'flags': flags, 'type': content_type, 'categories': sorted(categories)})
        return context

    def invoke(self, context):
        callback = self.callback
        try:
            signature = inspect.signature(callback)
        except (TypeError, ValueError):
            return self.context.copy().run(callback, **context)
        positional = []
        keywords = {}
        accepts_kwargs = False
        for parameter in signature.parameters.values():
            if parameter.kind == parameter.VAR_POSITIONAL:
                positional = [context[name] for name in _STANDARD]
            elif parameter.kind == parameter.VAR_KEYWORD:
                accepts_kwargs = True
            elif parameter.name in context:
                keywords[parameter.name] = context[parameter.name]
        if accepts_kwargs:
            for name, value in context.items():
                keywords.setdefault(name, value)
        if positional:
            names = set(_STANDARD)
            keywords = {name: value for name, value in keywords.items() if name not in names}
        return self.context.copy().run(callback, *positional, **keywords)


def add(phase, callback, filters, priority):
    identifier = 'intent-%d' % next(_sequence)
    handler = Handler(identifier, phase, callback, dict(filters), priority, scope.current_plugin())
    with _lock:
        _handlers[identifier] = handler
    _sync()
    return identifier


def remove(identifier):
    with _lock:
        handler = _handlers.pop(identifier, None)
    _sync()
    return handler is not None


@lifecycle.on_release
def remove_owner(record):
    with _lock:
        for identifier in [identifier for identifier, handler in _handlers.items() if handler.record is record]:
            del _handlers[identifier]
    _sync()


def _sync():
    with _lock:
        active = bool(_handlers)
    if _onegram is not None:
        _onegram.set_link_interception(active)


def _ordered(phase):
    with _lock:
        handlers = [handler for handler in _handlers.values() if handler.phase == phase]
    return sorted(handlers, key=lambda handler: (handler.priority, handler.sequence))


def dispatch_before(intent, platform=None):
    for handler in _ordered('before'):
        if platform is not None and (handler.record is None or handler.record.platform != platform):
            continue
        context = handler.match(intent)
        if context is None:
            continue
        try:
            if handler.invoke(context) is True:
                return False
        except Exception:
            sink.report_exception('Intent before-handler %s' % handler.identifier)
    return True


def dispatch_after(intent, platform=None):
    for handler in _ordered('after'):
        if platform is not None and (handler.record is None or handler.record.platform != platform):
            continue
        context = handler.match(intent)
        if context is None:
            continue
        try:
            handler.invoke(context)
        except Exception:
            sink.report_exception('Intent after-handler %s' % handler.identifier)


@contextlib.contextmanager
def opening(url):
    key = str(url)
    with _lock:
        _opening[key] += 1
    try:
        yield
    finally:
        with _lock:
            _opening[key] -= 1
            if _opening[key] <= 0:
                del _opening[key]


def dispatch_url(url, phase):
    with _lock:
        if _opening.get(str(url)):
            return False
    from onegram.platforms import PLATFORM_EXTERAGRAM, PLATFORM_ONEGRAM
    native = not dispatch_before(str(url), PLATFORM_ONEGRAM) if phase == 'before' else False
    if phase != 'before':
        dispatch_after(str(url), PLATFORM_ONEGRAM)
    if native:
        return True
    if not any(handler.record is not None and handler.record.platform == PLATFORM_EXTERAGRAM
               for handler in _ordered(phase)):
        return False
    from onegram.emulation.android_content import Intent
    from onegram.emulation.android_net import Uri
    intent = Intent(Intent.ACTION_VIEW, Uri.parse(str(url)))
    intent.addCategory(Intent.CATEGORY_BROWSABLE)
    if phase == 'before':
        return not dispatch_before(intent, PLATFORM_EXTERAGRAM)
    dispatch_after(intent, PLATFORM_EXTERAGRAM)
    return False
