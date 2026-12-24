from collections import deque
import threading

from onegram import execution

try:
    import _onegram
except ImportError:
    _onegram = None

_lock = threading.Lock()
_observers = []
_state = threading.local()
_MAX_PENDING = 4096
_MAX_DISPATCH = 4096


def observe(callback):
    with _lock:
        if callback not in _observers:
            _observers.append(callback)


def unobserve(callback):
    with _lock:
        while callback in _observers:
            _observers.remove(callback)


def post(name, payload=None):
    pending = getattr(_state, 'pending', None)
    if pending is None:
        pending = deque()
        _state.pending = pending
    if len(pending) >= _MAX_PENDING:
        _state.overflow = True
        return
    pending.append((name, payload))
    if getattr(_state, 'dispatching', False):
        return
    _state.dispatching = True
    _state.overflow = False
    delivered = 0
    try:
        while pending and delivered < _MAX_DISPATCH:
            event_name, event_payload = pending.popleft()
            delivered += 1
            with _lock:
                observers = tuple(_observers)
            for observer in observers:
                try:
                    observer(event_name, event_payload)
                except (Exception, execution.PluginTimeoutError):
                    from onegram import sink
                    import traceback
                    sink.write(6, 'pysdk', 'Event observer failed\n' + traceback.format_exc())
            if _onegram is not None and hasattr(_onegram, 'post_notification'):
                _onegram.post_notification(event_name, event_payload)
        if pending:
            _state.overflow = True
    finally:
        pending.clear()
        overflow = _state.overflow
        _state.dispatching = False
        _state.overflow = False
        if overflow:
            from onegram import sink
            sink.write(5, 'pysdk', 'Event delivery exceeded its bounded dispatch limit')
