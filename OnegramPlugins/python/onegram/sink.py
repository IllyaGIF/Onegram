import os
import threading
import time

try:
    import _onegram
except ImportError:
    _onegram = None

_LETTERS = {2: 'V', 3: 'D', 4: 'I', 5: 'W', 6: 'E'}
_MAX_LOG_SIZE = 2 * 1024 * 1024
_MAX_LINE_LENGTH = 16 * 1024
_lock = threading.Lock()
_state = {'path': None, 'developer': False, 'stream': None}


def configure(log_directory, developer_mode=False):
    with _lock:
        _state['developer'] = bool(developer_mode)
        if _state['stream'] is not None:
            _state['stream'].close()
            _state['stream'] = None
        _state['path'] = os.path.join(log_directory, 'plugins.log') if log_directory else None


def set_developer_mode(value):
    _state['developer'] = bool(value)


def developer_mode():
    return _state['developer']


def log_path():
    return _state['path']


def _stream():
    stream = _state['stream']
    path = _state['path']
    if stream is None and path is not None:
        try:
            if os.path.exists(path) and os.path.getsize(path) > _MAX_LOG_SIZE:
                os.replace(path, path + '.1')
            stream = open(path, 'a', encoding='utf-8', errors='replace')
        except OSError:
            stream = None
        _state['stream'] = stream
    return stream


def _bounded(text):
    if len(text) <= _MAX_LINE_LENGTH:
        return text
    return '%s [%d more characters]' % (text[:_MAX_LINE_LENGTH], len(text) - _MAX_LINE_LENGTH)


def write(priority, tag, text):
    text = _bounded(text if isinstance(text, str) else str(text))
    if _onegram is not None:
        _onegram.log(priority, tag, text)
    line = '%s %s %s: %s\n' % (time.strftime('%m-%d %H:%M:%S'), _LETTERS.get(priority, 'I'), tag, text)
    with _lock:
        stream = _stream()
        if stream is None:
            return
        try:
            stream.write(line)
            stream.flush()
            if stream.tell() > _MAX_LOG_SIZE:
                stream.close()
                _state['stream'] = None
        except (OSError, ValueError):
            _state['stream'] = None


def report_exception(context, tag='pysdk'):
    import traceback
    write(6, tag, 'Exception in %s:\n%s' % (context, traceback.format_exc().rstrip()))


def read_tail(limit=256 * 1024):
    path = _state['path']
    if not path:
        return ''
    with _lock:
        try:
            with open(path, 'rb') as handle:
                handle.seek(0, os.SEEK_END)
                size = handle.tell()
                handle.seek(max(0, size - limit))
                return handle.read().decode('utf-8', 'replace')
        except OSError:
            return ''


def clear():
    path = _state['path']
    if not path:
        return
    with _lock:
        if _state['stream'] is not None:
            _state['stream'].close()
            _state['stream'] = None
        for candidate in (path, path + '.1'):
            try:
                os.remove(candidate)
            except FileNotFoundError:
                pass


class Stream(object):
    def __init__(self, priority, tag):
        self._priority = priority
        self._tag = tag
        self._buffer = ''
        self._lock = threading.Lock()
        self.encoding = 'utf-8'
        self.errors = 'replace'

    def write(self, text):
        if not isinstance(text, str):
            text = str(text)
        with self._lock:
            lines = (self._buffer + text).split('\n')
            self._buffer = lines.pop()
            if len(self._buffer) >= _MAX_LINE_LENGTH:
                lines.append(self._buffer)
                self._buffer = ''
            for line in lines:
                write(self._priority, self._tag, line)
        return len(text)

    def flush(self):
        with self._lock:
            if self._buffer:
                write(self._priority, self._tag, self._buffer)
                self._buffer = ''

    def writable(self):
        return True

    def isatty(self):
        return False

    def fileno(self):
        raise OSError('stream has no file descriptor')
