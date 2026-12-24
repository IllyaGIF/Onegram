import contextlib
import contextvars
import sys
import threading
import weakref

from onegram.analysis import CAP_NATIVE_CODE, CAP_NETWORK, CAP_SUBPROCESS

_EVENTS = {
    'socket.connect': CAP_NETWORK,
    'socket.bind': CAP_NETWORK,
    'socket.sendto': CAP_NETWORK,
    'socket.sendmsg': CAP_NETWORK,
    'socket.getaddrinfo': CAP_NETWORK,
    'socket.gethostbyname': CAP_NETWORK,
    'socket.gethostbyaddr': CAP_NETWORK,
    'socket.getnameinfo': CAP_NETWORK,
    'subprocess.Popen': CAP_SUBPROCESS,
    'os.system': CAP_SUBPROCESS,
    'os.exec': CAP_SUBPROCESS,
    'os.posix_spawn': CAP_SUBPROCESS,
    'os.spawn': CAP_SUBPROCESS,
    'os.fork': CAP_SUBPROCESS,
    'os.forkpty': CAP_SUBPROCESS,
    'pty.spawn': CAP_SUBPROCESS,
    'ctypes.dlopen': CAP_NATIVE_CODE,
    'ctypes.dlsym': CAP_NATIVE_CODE,
    'ctypes.dlsym/handle': CAP_NATIVE_CODE,
    'ctypes.PyObj_FromPtr': CAP_NATIVE_CODE,
    'ctypes.call_function': CAP_NATIVE_CODE,
    'ctypes.cdata': CAP_NATIVE_CODE,
    'ctypes.cdata/buffer': CAP_NATIVE_CODE,
    'onegram.objc.invoke': CAP_NATIVE_CODE,
    'sqlite3.enable_load_extension': CAP_NATIVE_CODE,
    'sqlite3.load_extension': CAP_NATIVE_CODE,
}
_THREAD_EVENT = '_thread.start_new_thread'
_MODULE_PATH = 'onegram/capability_gate.py'


def _engine_root():
    filename = sys._getframe().f_code.co_filename.replace('\\', '/')
    return filename[:-len(_MODULE_PATH)] if filename.endswith(_MODULE_PATH) else None


_ROOT = _engine_root()
_threads = weakref.WeakKeyDictionary()
_threads_lock = threading.Lock()
_engine_operation = contextvars.ContextVar('onegram_engine_operation', default=None)


class CapabilityError(PermissionError):
    def __init__(self, record, capability, operation):
        super().__init__('Plugin %s is not allowed to use %s (%s)' % (record.id, capability, operation))
        self.plugin_id = record.id
        self.capability = capability
        self.operation = operation


def _is_engine(filename):
    return _ROOT is not None and filename.startswith(_ROOT)


def _thread_owner():
    thread = threading._active.get(threading.get_ident())
    if thread is None:
        return None
    with _threads_lock:
        return _threads.get(thread)


def _owner(frame, delegated):
    from onegram import plugins, scope
    while frame is not None:
        filename = frame.f_code.co_filename
        if _is_engine(filename):
            if delegated:
                return None
        else:
            record = plugins.plugin_for_file(filename)
            if record is not None:
                return record
        frame = frame.f_back
    if delegated:
        return None
    return _thread_owner() or scope._plugin.get()


def _within_engine_operation(frame):
    initiator = _engine_operation.get()
    if initiator is None:
        return False
    from onegram import plugins
    while frame is not None:
        if frame is initiator:
            return True
        filename = frame.f_code.co_filename
        if not _is_engine(filename) and plugins.plugin_for_file(filename) is not None:
            return False
        frame = frame.f_back
    return False


def _require(record, capability, operation):
    owner = record.manager
    if owner is None or capability in owner.allowed_capabilities(record):
        return
    owner.record_blocked_capability(record, capability)
    raise CapabilityError(record, capability, operation)


def _adopt(function, frame):
    thread = getattr(function, '__self__', None)
    if not isinstance(thread, threading.Thread):
        return
    record = _owner(frame, False)
    if record is not None:
        with _threads_lock:
            _threads[thread] = record


def gate(event, arguments):
    frame = sys._getframe(1)
    if event == _THREAD_EVENT:
        _adopt(arguments[0], frame)
        return
    capability = _EVENTS.get(event)
    if capability is None or _within_engine_operation(frame):
        return
    record = _owner(frame, capability == CAP_NATIVE_CODE)
    if record is not None:
        _require(record, capability, event)


def require_caller(capability, operation):
    record = _owner(sys._getframe(2), True)
    if record is not None:
        _require(record, capability, operation)


@contextlib.contextmanager
def engine_operation():
    initiator = sys._getframe(2)
    if not _is_engine(initiator.f_code.co_filename):
        raise PermissionError('Engine operations are reserved for the plugin engine')
    token = _engine_operation.set(initiator)
    try:
        yield
    finally:
        _engine_operation.reset(token)


def install():
    try:
        import _onegram
    except ImportError:
        return False
    _onegram.set_capability_gate(gate)
    return True
