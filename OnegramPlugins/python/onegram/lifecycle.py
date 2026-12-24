import threading
import weakref

_lock = threading.Lock()
_releasers = []


def on_release(function):
    with _lock:
        if function not in _releasers:
            _releasers.append(function)
    return function


def owned_by(context, record):
    from onegram import scope
    return context is not None and context.get(scope._plugin) is record


def capture():
    from onegram import scope
    record = scope.current_plugin()
    if record is None:
        return None
    with record.thread_lock:
        generation = scope.current_generation()
        return weakref.ref(record), generation if generation is not None else record.thread_generation


def owner(token):
    return token[0]() if token is not None else None


def belongs(token, record):
    return token is not None and token[0]() is record


def active(token):
    if token is None:
        return True
    record = token[0]()
    if record is None:
        return False
    with record.thread_lock:
        return (not record.thread_stopping and record.thread_generation is token[1]
                and record.state in ('loading', 'loaded') and not record.quarantined)


def release(record):
    with _lock:
        functions = list(_releasers)
    for function in functions:
        try:
            function(record)
        except BaseException:
            record.logger.exception('Releasing plugin resources in %s failed' % getattr(function, '__qualname__', function))
