import heapq
import itertools
import threading
import time

from onegram import lifecycle, scope
from onegram_sdk import _core

Task = _core.Task
run_in_background = _core.run_in_background
run_on_main = _core.run_on_main

__all__ = ('Task', 'run_in_background', 'run_on_main', 'after', 'every')


class _Scheduler:
    def __init__(self):
        self._condition = threading.Condition()
        self._queue = []
        self._sequence = itertools.count()
        self._thread = None

    def schedule(self, delay, callback):
        entry = [time.monotonic() + delay, next(self._sequence), callback]
        with self._condition:
            heapq.heappush(self._queue, entry)
            if self._thread is None:
                self._thread = threading.Thread(target=self._run, name='onegram-sdk-timers', daemon=True)
                self._thread.start()
            self._condition.notify()
        return entry

    def cancel(self, entry):
        with self._condition:
            for index, item in enumerate(self._queue):
                if item is entry:
                    self._queue.pop(index)
                    heapq.heapify(self._queue)
                    self._condition.notify()
                    return

    def _run(self):
        while True:
            with self._condition:
                while not self._queue:
                    self._condition.wait()
                remaining = self._queue[0][0] - time.monotonic()
                if remaining > 0:
                    self._condition.wait(remaining)
                    continue
                callback = heapq.heappop(self._queue)[2]
            try:
                callback()
            except BaseException:
                from onegram import sink
                sink.report_exception('Onegram SDK timer scheduler')


_scheduler = _Scheduler()


class _AfterTask(Task):
    def __init__(self, record):
        super().__init__(record, lifecycle.capture(), scope.capture())
        self._timer = None

    def cancel(self):
        if self._timer is not None:
            _scheduler.cancel(self._timer)
        cancelled = super().cancel()
        if cancelled:
            self._record.remove_cleanup(self.cancel)
        return cancelled


def after(delay, function, *args, **kwargs):
    delay = float(delay)
    if not 0 <= delay < float('inf'):
        raise ValueError('delay must be a finite non-negative number')
    if not callable(function):
        raise TypeError('function must be callable')
    record = _core.current_plugin()
    task = _AfterTask(record)

    def execute():
        try:
            task._finish(function, args, kwargs, _core._background_runner(task))
        finally:
            record.remove_cleanup(task.cancel)

    def fire():
        if not task.cancelled():
            _core._executor().submit(task._context.copy().run, execute)

    _core.add_cleanup(task.cancel)
    task._timer = _scheduler.schedule(delay, fire)
    return task


class _Periodic:
    def __init__(self, interval, function, record):
        self._interval = interval
        self._function = function
        self._record = record
        self._token = lifecycle.capture()
        self._context = scope.capture()
        self._lock = threading.Lock()
        self._cancelled = False
        self._timer = None

    def cancel(self):
        with self._lock:
            if self._cancelled:
                return False
            self._cancelled = True
            timer = self._timer
        if timer is not None:
            _scheduler.cancel(timer)
        self._record.remove_cleanup(self.cancel)
        return True

    def cancelled(self):
        with self._lock:
            return self._cancelled

    def _schedule(self):
        with self._lock:
            if self._cancelled or not lifecycle.active(self._token):
                return
            self._timer = _scheduler.schedule(self._interval, self._fire)

    def _fire(self):
        if self.cancelled() or not lifecycle.active(self._token):
            return
        _core._executor().submit(self._context.copy().run, self._execute)

    def _execute(self):
        try:
            if not self.cancelled() and lifecycle.active(self._token):
                with scope.plugin(self._record):
                    self._function()
        except Exception:
            self._record.logger.exception('Periodic SDK task failed')
        finally:
            self._schedule()


def every(interval, function):
    interval = float(interval)
    if not 0 < interval < float('inf'):
        raise ValueError('interval must be a finite positive number')
    if not callable(function):
        raise TypeError('function must be callable')
    task = _Periodic(interval, function, _core.current_plugin())
    _core.add_cleanup(task.cancel)
    task._schedule()
    return task
