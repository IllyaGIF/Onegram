import threading
import time
import weakref

_states_lock = threading.Lock()
_states = weakref.WeakKeyDictionary()
_monitors_lock = threading.Lock()


class ThreadState(object):
    def __init__(self):
        self.wake = threading.Condition(threading.Lock())
        self.interrupted = False
        self.priority = 5
        self.nice = 0
        self.blocker = None


def state(thread=None):
    thread = thread if thread is not None else threading.current_thread()
    with _states_lock:
        current = _states.get(thread)
        if current is None:
            current = ThreadState()
            _states[thread] = current
        return current


def _interrupted_error(text):
    from onegram.emulation.java_lang import InterruptedException
    return InterruptedException(text)


def _consume_interrupt(current, text):
    if current.interrupted:
        current.interrupted = False
        raise _interrupted_error(text)


def interrupt(thread):
    current = state(thread)
    with current.wake:
        current.interrupted = True
        blocker = current.blocker
        current.wake.notify_all()
    if blocker is not None:
        with blocker:
            blocker.notify_all()


def is_interrupted(thread, clear=False):
    current = state(thread)
    with current.wake:
        value = current.interrupted
        if clear:
            current.interrupted = False
        return value


def sleep(seconds):
    current = state()
    deadline = time.monotonic() + max(0.0, seconds)
    with current.wake:
        while True:
            _consume_interrupt(current, 'sleep interrupted')
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                return
            current.wake.wait(remaining)


def wait_on(condition, seconds=None, predicate=None):
    current = state()
    deadline = None if seconds is None else time.monotonic() + max(0.0, seconds)
    with condition:
        with current.wake:
            _consume_interrupt(current, 'wait interrupted')
            current.blocker = condition
        try:
            while True:
                if predicate is not None and predicate():
                    return True
                remaining = None if deadline is None else deadline - time.monotonic()
                if remaining is not None and remaining <= 0:
                    return predicate() if predicate is not None else False
                notified = condition.wait(remaining)
                with current.wake:
                    _consume_interrupt(current, 'wait interrupted')
                if predicate is None:
                    return notified
        finally:
            with current.wake:
                current.blocker = None


def monitor(instance):
    holder = instance.__dict__
    value = holder.get('_j_monitor')
    if value is None:
        with _monitors_lock:
            value = holder.get('_j_monitor')
            if value is None:
                value = threading.Condition(threading.RLock())
                holder['_j_monitor'] = value
    return value


def java_priority_to_native(priority):
    return max(0.0, min(1.0, (int(priority) - 1) / 9.0))


def apply_native_priority(value):
    from onegram import objc
    if not objc.available():
        return False
    return bool(objc.foundation('NSThread').send('setThreadPriority:', float(value)))
