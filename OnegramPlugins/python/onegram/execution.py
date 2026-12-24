import contextlib
import queue
import sys
import threading
import time

from onegram import scope

try:
    from _onegram import interrupt_thread as _interrupt_thread
except ImportError:
    import ctypes

    def _interrupt_thread(thread_id, exception):
        setter = ctypes.pythonapi.PyThreadState_SetAsyncExc
        identifier = ctypes.c_ulong(thread_id)
        argument = ctypes.c_void_p() if exception is None else ctypes.py_object(exception)
        affected = setter(identifier, argument)
        if affected > 1:
            setter(identifier, ctypes.c_void_p())
            raise SystemError('PyThreadState_SetAsyncExc affected multiple threads')
        return affected


HOOK_TIMEOUT = 0.4
NETWORK_HOOK_TIMEOUT = 1.4
RENDER_HOOK_WINDOW = 9
RENDER_HOOK_THRESHOLD = 0.006
CALL_TIMEOUT = 5.0
LOAD_TIMEOUT = 20.0
FAILURE_LIMIT = 3
RETRY_INTERVAL = 0.1
_state = threading.local()
_lock = threading.Lock()
_start_lock = threading.Lock()
_wakeups = queue.SimpleQueue()
_active = {}
_watchdog = None
_sleep_until = None
_wakeup_pending = False


class PluginTimeoutError(BaseException):
    pass


class PluginExecutionError(RuntimeError):
    pass


class _BudgetFrame:
    def __init__(self, seconds):
        self.seconds = seconds
        self.deadline = time.monotonic() + seconds
        self.pauses = set()
        self.paused_at = None
        self.fired_at = None
        self.cleared = True
        self.timeout = None


class _ThreadBudget:
    def __init__(self):
        self.frames = []


def _earliest(frames):
    return min((frame for frame in frames if not frame.pauses),
               key=lambda frame: frame.deadline, default=None)


def _deadline(record):
    frame = _earliest(record.frames)
    return None if frame is None else frame.deadline


def _timeout_error(frame):
    return PluginTimeoutError('Plugin execution exceeded its %s-second time budget' % frame.seconds)


def _next_fire(frame):
    return max(frame.deadline, frame.fired_at + RETRY_INTERVAL) if frame.fired_at is not None else frame.deadline


def _wake_if_earlier(record):
    global _wakeup_pending
    due = min((_next_fire(frame) for frame in record.frames if not frame.pauses), default=None)
    if due is not None and (_sleep_until is None or due < _sleep_until) and not _wakeup_pending:
        _wakeup_pending = True
        _wakeups.put_nowait(None)


def _mark_timeout(frame, now):
    frame.fired_at = now
    frame.cleared = True


def _clear_pending(thread_id, record):
    if any(not frame.cleared for frame in record.frames):
        _interrupt_thread(thread_id, None)
        for frame in record.frames:
            frame.cleared = True


def _unsafe_async_frame(frame):
    while frame is not None:
        name = frame.f_code.co_name
        filename = frame.f_code.co_filename
        if name in ('__del__', '__finalize__') or ('weakref.py' in filename and name in ('remove', '__call__', 'detach')):
            return True
        frame = frame.f_back
    return False


def _watch():
    global _sleep_until, _wakeup_pending
    consumed = False
    while True:
        with _lock:
            if consumed:
                _wakeup_pending = False
                consumed = False
            candidates = ((_next_fire(frame), thread_id, frame)
                          for thread_id, record in _active.items()
                          for frame in record.frames if not frame.pauses)
            closest = min(candidates, key=lambda item: item[0], default=None)
            if closest is not None:
                deadline, thread_id, frame = closest
                now = time.monotonic()
                remaining = deadline - now
                _sleep_until = deadline
                if remaining <= 0:
                    frame.fired_at = now
                    if _unsafe_async_frame(sys._current_frames().get(thread_id)):
                        continue
                    frame.cleared = False
                    _interrupt_thread(thread_id, PluginTimeoutError)
                    continue
            else:
                remaining = None
                _sleep_until = None
        try:
            _wakeups.get(timeout=remaining)
        except queue.Empty:
            pass
        consumed = True


def _ensure_watchdog():
    global _watchdog
    if _watchdog is not None:
        return
    with _start_lock:
        if _watchdog is None:
            worker = threading.Thread(target=_watch, name='OnegramPluginWatchdog', daemon=True)
            worker.start()
            _watchdog = worker


def _enter_budget(thread_id, record, frame):
    with _lock:
        _clear_pending(thread_id, record)
        if frame not in record.frames:
            record.frames.append(frame)
        _active[thread_id] = record
        _state.deadline = _deadline(record)
        _wake_if_earlier(record)


def _finish_budget(thread_id, record, frame):
    with _lock:
        _clear_pending(thread_id, record)
        if frame not in record.frames:
            return frame.timeout
        earliest = _earliest(record.frames)
        now = time.monotonic()
        expired = earliest if earliest is not None and now >= earliest.deadline else None
        if expired is not None:
            _mark_timeout(expired, now)
        frame.timeout = expired or (frame if frame.fired_at is not None else None)
        record.frames.remove(frame)
        if not record.frames:
            _active.pop(thread_id, None)
        _state.deadline = _deadline(record)
        _wake_if_earlier(record)
        return frame.timeout


def check_budget():
    deadline = getattr(_state, 'deadline', None)
    if deadline is not None and time.monotonic() >= deadline:
        record = _state.record
        with _lock:
            _clear_pending(threading.get_ident(), record)
            frame = _earliest(record.frames)
            if frame is not None:
                _mark_timeout(frame, time.monotonic())
        raise _timeout_error(frame)


@contextlib.contextmanager
def engine_initialization():
    record = getattr(_state, 'record', None)
    if record is None or not record.frames:
        yield
        return
    check_budget()
    thread_id = threading.get_ident()
    token = object()
    frames = None
    while True:
        try:
            with _lock:
                _clear_pending(thread_id, record)
                expired = _earliest(record.frames)
                if expired is not None and time.monotonic() >= expired.deadline:
                    _mark_timeout(expired, time.monotonic())
                else:
                    expired = None
                    if frames is None:
                        frames = tuple(record.frames)
                    started = time.monotonic()
                    for frame in frames:
                        if token not in frame.pauses:
                            if not frame.pauses:
                                frame.paused_at = started
                            frame.pauses.add(token)
                    _state.deadline = _deadline(record)
            break
        except PluginTimeoutError:
            continue
    if expired is not None:
        raise _timeout_error(expired)
    try:
        yield
    finally:
        while True:
            try:
                with _lock:
                    _clear_pending(thread_id, record)
                    ended = time.monotonic()
                    for frame in frames:
                        if token in frame.pauses:
                            frame.pauses.remove(token)
                            if not frame.pauses:
                                frame.deadline += ended - frame.paused_at
                                frame.paused_at = None
                    _state.deadline = _deadline(record)
                    _wake_if_earlier(record)
                break
            except PluginTimeoutError:
                continue


@contextlib.contextmanager
def budget(seconds):
    _ensure_watchdog()
    thread_id = threading.get_ident()
    record = getattr(_state, 'record', None)
    if record is None:
        record = _ThreadBudget()
        _state.record = record
    frame = _BudgetFrame(seconds)
    closing = False
    try:
        while True:
            try:
                _enter_budget(thread_id, record, frame)
                break
            except PluginTimeoutError:
                continue
        check_budget()
        yield
    except GeneratorExit:
        closing = True
        raise
    finally:
        while True:
            try:
                expired = _finish_budget(thread_id, record, frame)
                break
            except PluginTimeoutError:
                continue
        if expired is not None and not closing:
            raise _timeout_error(expired)


def hook_timeout(record, network=False):
    if record.platform != 'exteragram':
        return HOOK_TIMEOUT
    return NETWORK_HOOK_TIMEOUT if network else CALL_TIMEOUT


def _counts_as_failure(record, error, quarantine_on_timeout):
    if isinstance(error, PluginTimeoutError):
        return quarantine_on_timeout
    return record.platform != 'exteragram' or not isinstance(error, Exception)


def invoke(record, operation, callback, *arguments, timeout=CALL_TIMEOUT, failure_key=None, quarantine_on_timeout=True, **keywords):
    if record.state not in ('loaded', 'loading') or getattr(record, 'quarantined', False):
        raise PluginExecutionError('Plugin %s is disabled after an execution failure' % record.id)
    manager = getattr(record, 'manager', None)
    key = operation if failure_key is None else failure_key
    try:
        with scope.plugin(record), budget(timeout):
            result = callback(*arguments, **keywords)
    except (Exception, PluginTimeoutError, SystemExit, KeyboardInterrupt) as error:
        if manager is not None and _counts_as_failure(record, error, quarantine_on_timeout):
            manager.record_failure(record, operation, error, key)
        if isinstance(error, (SystemExit, KeyboardInterrupt)):
            raise PluginExecutionError('Plugin attempted to interrupt the interpreter') from error
        raise
    if record.quarantined or record.state not in ('loaded', 'loading'):
        raise PluginExecutionError('Plugin %s was disabled during execution' % record.id)
    if manager is not None:
        manager.record_success(record, key)
    return result
