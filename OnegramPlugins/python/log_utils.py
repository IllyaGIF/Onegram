import enum
import os
import sys
import threading
import time
import traceback

from onegram import sink

__all__ = ('Logger', 'LogLevel', 'LogRecord', 'get_logger', 'dump')


class LogLevel(enum.IntEnum):
    VERBOSE = 2
    DEBUG = 3
    INFO = 4
    WARNING = 5
    ERROR = 6
    OFF = 100

    @classmethod
    def coerce(cls, value):
        if value is None or isinstance(value, cls):
            return value
        if isinstance(value, str):
            key = value.strip().upper()
            if key == 'WARN':
                key = 'WARNING'
            try:
                return cls[key]
            except KeyError:
                raise ValueError('Unknown log level: %r' % value) from None
        if isinstance(value, int):
            for level in cls:
                if level.value == value:
                    return level
            raise ValueError('Unknown log level: %r' % value)
        raise TypeError('Log level must be LogLevel, str, int or None')


_LEVEL_LETTERS = {LogLevel.VERBOSE: 'V', LogLevel.DEBUG: 'D', LogLevel.INFO: 'I', LogLevel.WARNING: 'W', LogLevel.ERROR: 'E'}
_CHUNK = 4000
_SDK_FILE = os.path.normcase(os.path.abspath(__file__))
_dispatching = threading.local()


class LogRecord(object):
    __slots__ = ('level', 'tag', 'message', 'location', 'traceback', 'created', 'text')

    def __init__(self, level, tag, message, location, trace, created, text):
        self.level = level
        self.tag = tag
        self.message = message
        self.location = location
        self.traceback = trace
        self.created = created
        self.text = text

    def __repr__(self):
        return 'LogRecord(level=%s, tag=%r, message=%r)' % (self.level.name, self.tag, self.message)


def _default_level():
    return LogLevel.DEBUG if sink.developer_mode() else LogLevel.INFO


class Logger(object):
    def __init__(self, tag, parent=None):
        self._tag = str(tag)
        self._parent = parent
        self._level = None
        self._handlers = []
        self._children = {}
        self._lock = threading.RLock()

    @property
    def tag(self):
        return self._tag

    @property
    def level(self):
        return self._level

    @level.setter
    def level(self, value):
        self._level = LogLevel.coerce(value)

    @property
    def effective_level(self):
        logger = self
        while logger is not None:
            if logger._level is not None:
                return logger._level
            logger = logger._parent
        return _default_level()

    def is_enabled_for(self, level):
        level = LogLevel.coerce(level)
        return level is not None and level != LogLevel.OFF and level >= self.effective_level

    def child(self, name):
        name = str(name)
        with self._lock:
            child = self._children.get(name)
            if child is None:
                child = Logger(self._tag + '.' + name, self)
                self._children[name] = child
            return child

    def add_handler(self, handler):
        if not callable(handler):
            raise TypeError('handler must be callable')
        with self._lock:
            if handler not in self._handlers:
                self._handlers.append(handler)

    def remove_handler(self, handler):
        with self._lock:
            try:
                self._handlers.remove(handler)
                return True
            except ValueError:
                return False

    def _reset(self):
        with self._lock:
            self._handlers = []
            self._level = None
            children = list(self._children.values())
        for child in children:
            child._reset()

    def verbose(self, msg, *args, exc_info=None, stacklevel=1):
        self._emit(LogLevel.VERBOSE, msg, args, exc_info, stacklevel + 1)

    def debug(self, msg, *args, exc_info=None, stacklevel=1):
        self._emit(LogLevel.DEBUG, msg, args, exc_info, stacklevel + 1)

    def info(self, msg, *args, exc_info=None, stacklevel=1):
        self._emit(LogLevel.INFO, msg, args, exc_info, stacklevel + 1)

    def warning(self, msg, *args, exc_info=None, stacklevel=1):
        self._emit(LogLevel.WARNING, msg, args, exc_info, stacklevel + 1)

    warn = warning

    def error(self, msg, *args, exc_info=None, stacklevel=1):
        self._emit(LogLevel.ERROR, msg, args, exc_info, stacklevel + 1)

    def exception(self, msg, *args, stacklevel=1):
        self._emit(LogLevel.ERROR, msg, args, True, stacklevel + 1)

    def log(self, level, msg, *args, exc_info=None, stacklevel=1):
        self._emit(LogLevel.coerce(level), msg, args, exc_info, stacklevel + 1)

    def dump(self, obj, label=None, *, level=LogLevel.DEBUG, depth=2, max_items=20, stacklevel=1):
        level = LogLevel.coerce(level)
        if not self.is_enabled_for(level):
            return
        text = dump(obj, depth=depth, max_items=max_items)
        if label is not None:
            text = '%s: %s' % (label, text)
        self._emit(level, text, (), None, stacklevel + 1, formatted=True)

    def timed(self, label, level=LogLevel.DEBUG):
        return _Timer(self, label, LogLevel.coerce(level))

    def _emit(self, level, msg, args, exc_info, stacklevel, formatted=False):
        if not self.is_enabled_for(level):
            return
        if formatted or not args:
            message = msg if isinstance(msg, str) else _value_text(msg)
        else:
            try:
                message = str(msg) % args
            except Exception:
                message = ' '.join([str(msg)] + [_value_text(arg) for arg in args])
        trace = _traceback_text(exc_info)
        location = _location(stacklevel + 1)
        prefix = '[%s] ' % location if location else ''
        text = prefix + message
        if trace:
            text = text + '\n' + trace.rstrip('\n')
        for chunk in _chunks(text):
            sink.write(int(level), self._tag, chunk)
        record = LogRecord(level, self._tag, message, location, trace, time.time(), text)
        self._dispatch(record)

    def _dispatch(self, record):
        if getattr(_dispatching, 'active', False):
            return
        handlers = []
        logger = self
        while logger is not None:
            with logger._lock:
                handlers.extend(logger._handlers)
            logger = logger._parent
        if not handlers:
            return
        _dispatching.active = True
        try:
            for handler in handlers:
                try:
                    handler(record)
                except Exception:
                    sink.write(int(LogLevel.ERROR), 'pysdk', 'Log handler failed\n' + traceback.format_exc())
        finally:
            _dispatching.active = False

    def __repr__(self):
        return 'Logger(%r)' % self._tag


class _Timer(object):
    def __init__(self, logger, label, level):
        self._logger = logger
        self._label = label
        self._level = level
        self._start = 0.0

    def __enter__(self):
        self._start = time.perf_counter()
        return self

    def __exit__(self, kind, value, trace):
        elapsed = (time.perf_counter() - self._start) * 1000.0
        suffix = ' (failed)' if kind is not None else ''
        self._logger._emit(self._level, '%s took %.1f ms%s' % (self._label, elapsed, suffix), (), None, 2, formatted=True)
        return False


def _chunks(text):
    if len(text) <= _CHUNK:
        yield text
        return
    current = []
    size = 0
    for line in text.split('\n'):
        while len(line) > _CHUNK:
            if current:
                yield '\n'.join(current)
                current = []
                size = 0
            yield line[:_CHUNK]
            line = line[_CHUNK:]
        if size + len(line) + 1 > _CHUNK and current:
            yield '\n'.join(current)
            current = []
            size = 0
        current.append(line)
        size += len(line) + 1
    if current:
        yield '\n'.join(current)


def _traceback_text(exc_info):
    if not exc_info:
        return None
    if exc_info is True:
        kind, value, trace = sys.exc_info()
        if kind is None:
            return None
        return ''.join(traceback.format_exception(kind, value, trace))
    if isinstance(exc_info, BaseException):
        return ''.join(traceback.format_exception(type(exc_info), exc_info, exc_info.__traceback__))
    if isinstance(exc_info, tuple) and len(exc_info) == 3:
        return ''.join(traceback.format_exception(*exc_info))
    return None


def _location(stacklevel):
    frame = sys._getframe(1)
    while frame is not None and os.path.normcase(os.path.abspath(frame.f_code.co_filename)) == _SDK_FILE:
        frame = frame.f_back
    for _ in range(max(0, stacklevel - 3)):
        if frame is None or frame.f_back is None:
            break
        frame = frame.f_back
    if frame is None:
        return None
    return '%s:%s:%d' % (os.path.basename(frame.f_code.co_filename), frame.f_code.co_name, frame.f_lineno)


def _value_text(value):
    if value is None or isinstance(value, (str, int, float, bool)):
        return str(value)
    return dump(value)


_PLATFORM_PREFIXES = ('java.', 'javax.', 'android.', 'androidx.', 'kotlin.', 'dalvik.')


def _type_label(value):
    cls = type(value)
    module = getattr(cls, '__module__', '') or ''
    if module.startswith('org.telegram.tgnet.'):
        return module.rsplit('.', 1)[1] + '.' + cls.__name__
    return cls.__name__


def _fields(value):
    walker = getattr(value, '__dump_fields__', None)
    if walker is not None:
        return list(walker())
    names = []
    slots = []
    for cls in type(value).__mro__:
        slots.extend(name for name in getattr(cls, '__slots__', ()) if isinstance(name, str))
    try:
        names.extend(vars(value).keys())
    except TypeError:
        pass
    names.extend(slots)
    result = []
    seen = set()
    for name in sorted(names):
        if name.startswith('_') or name in seen:
            continue
        seen.add(name)
        try:
            result.append((name, object.__getattribute__(value, name)))
        except AttributeError:
            continue
    return result


def _is_platform(value):
    module = getattr(type(value), '__module__', '') or ''
    return module.startswith(_PLATFORM_PREFIXES)


def _scalar(value):
    if value is None or isinstance(value, (bool, int, float, complex)):
        return repr(value)
    if isinstance(value, str):
        return repr(value)
    if isinstance(value, (bytes, bytearray, memoryview)):
        return 'byte[%d]' % len(value)
    return None


def dump(obj, depth=2, max_items=20):
    lines = []
    _dump_value(obj, depth, max_items, 0, lines, set(), None)
    return '\n'.join(lines)


def _dump_value(value, depth, max_items, indent, lines, active, name):
    pad = '  ' * indent
    head = (name + ' = ') if name is not None else ''
    text = _scalar(value)
    if text is not None:
        lines.append(pad + head + text)
        return
    identity = id(value)
    if identity in active:
        lines.append(pad + head + '<cycle>')
        return
    if isinstance(value, dict):
        items = list(dict.items(value))
        lines.append(pad + head + '%s[%d]' % (_type_label(value), len(items)))
        if depth <= 0:
            if items:
                lines.append(pad + '  {…}')
            return
        active.add(identity)
        for key, item in items[:max_items]:
            _dump_value(item, depth - 1, max_items, indent + 1, lines, active, '[%s]' % _scalar_key(key))
        if len(items) > max_items:
            lines.append(pad + '  … %d more' % (len(items) - max_items))
        active.discard(identity)
        return
    if isinstance(value, (list, tuple, set, frozenset)) or hasattr(value, '__dump_items__'):
        items = list(value.__dump_items__()) if hasattr(value, '__dump_items__') else list(value)
        lines.append(pad + head + '%s[%d]' % (_type_label(value), len(items)))
        if depth <= 0:
            if items:
                lines.append(pad + '  {…}')
            return
        active.add(identity)
        for index, item in enumerate(items[:max_items]):
            _dump_value(item, depth - 1, max_items, indent + 1, lines, active, '[%d]' % index)
        if len(items) > max_items:
            lines.append(pad + '  … %d more' % (len(items) - max_items))
        active.discard(identity)
        return
    if _is_platform(value):
        lines.append(pad + head + str(value))
        return
    label = '%s @%x' % (_type_label(value), identity & 0xffffff)
    fields = _fields(value)
    if not fields:
        lines.append(pad + head + (label if callable(value) else '%s %s' % (label, _short(value))).rstrip())
        return
    lines.append(pad + head + label)
    if depth <= 0:
        lines.append(pad + '  {…}')
        return
    active.add(identity)
    for field, item in fields:
        _dump_value(item, depth - 1, max_items, indent + 1, lines, active, field)
    active.discard(identity)


def _scalar_key(key):
    text = _scalar(key)
    return text if text is not None else str(key)


def _short(value):
    try:
        text = repr(value)
    except Exception:
        return ''
    if text.startswith('<'):
        return ''
    return text if len(text) <= 120 else text[:117] + '...'


def get_logger(name=None):
    from onegram import plugins
    frame = sys._getframe(1)
    plugin = plugins.plugin_for_file(frame.f_code.co_filename)
    if plugin is not None:
        logger = plugin.logger
        module = frame.f_globals.get('__name__')
        if plugin.is_structured and module and module != plugin.main_module_name:
            return logger.child(module.rsplit('.', 1)[-1])
        if name is not None and plugin.is_structured and name != plugin.main_module_name:
            return logger.child(str(name).rsplit('.', 1)[-1])
        return logger
    return Logger(name or 'pysdk')
