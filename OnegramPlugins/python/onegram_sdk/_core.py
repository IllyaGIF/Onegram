import concurrent.futures
import threading

from onegram import execution, lifecycle, scope


class SDKError(Exception):
    pass


class PluginContextError(SDKError):
    pass


class PluginUnloadedError(SDKError):
    pass


_pool_lock = threading.Lock()
_pool = None
_io_pool = None
WORKERS = 2
IO_WORKERS = 8


def current_plugin():
    record = scope.current_plugin()
    if record is None:
        raise PluginContextError('Onegram SDK call made outside of a plugin context')
    return record


def add_cleanup(function):
    current_plugin().add_cleanup(function)
    return function


def is_main_thread():
    from onegram.native import native_views
    return native_views.on_main()


def _executor():
    global _pool
    with _pool_lock:
        if _pool is None:
            _pool = concurrent.futures.ThreadPoolExecutor(max_workers=WORKERS, thread_name_prefix='onegram-sdk')
        return _pool


def _io_executor():
    global _io_pool
    with _pool_lock:
        if _io_pool is None:
            _io_pool = concurrent.futures.ThreadPoolExecutor(max_workers=IO_WORKERS, thread_name_prefix='onegram-sdk-io')
        return _io_pool


class Task(object):
    def __init__(self, record, token, context):
        self._record = record
        self._token = token
        self._context = context
        self._future = concurrent.futures.Future()

    def done(self):
        return self._future.done()

    def cancelled(self):
        return self._future.cancelled()

    def cancel(self):
        return self._future.cancel()

    def result(self, timeout=None):
        self._forbid_main_wait()
        return self._future.result(timeout)

    def exception(self, timeout=None):
        self._forbid_main_wait()
        return self._future.exception(timeout)

    def add_done_callback(self, callback):
        def deliver(_future):
            if lifecycle.active(self._token):
                _executor().submit(self._context.copy().run, self._run_callback, callback)
        self._future.add_done_callback(deliver)
        return self

    def _run_callback(self, callback):
        if not lifecycle.active(self._token):
            return
        try:
            with scope.plugin(self._record):
                callback(self)
        except Exception:
            self._record.logger.exception('Task callback failed')

    def _forbid_main_wait(self):
        if not self._future.done() and is_main_thread():
            raise SDKError('Waiting for a task on the main thread would block the interface; use add_done_callback')

    def _start(self):
        if not lifecycle.active(self._token):
            self._future.cancel()
            return False
        return self._future.set_running_or_notify_cancel()

    def _finish(self, function, arguments, keywords, runner):
        if not self._start():
            return
        try:
            value = runner(function, arguments, keywords)
        except BaseException as error:
            self._future.set_exception(error)
        else:
            self._future.set_result(value)


def _task():
    record = current_plugin()
    return Task(record, lifecycle.capture(), scope.capture())


def _background_runner(task):
    def run(function, arguments, keywords):
        with scope.plugin(task._record):
            return function(*arguments, **keywords)
    return run


def _main_runner(task):
    def run(function, arguments, keywords):
        return execution.invoke(task._record, 'main_thread', function, *arguments,
                                timeout=execution.HOOK_TIMEOUT, **keywords)
    return run


def run_in_background(function, *arguments, **keywords):
    task = _task()
    _executor().submit(task._context.copy().run, task._finish, function, arguments, keywords, _background_runner(task))
    return task


def run_on_main(function, *arguments, delay=0.0, **keywords):
    from onegram.native import native_views
    task = _task()
    native_views.post(lambda: task._finish(function, arguments, keywords, _main_runner(task)), delay)
    return task
