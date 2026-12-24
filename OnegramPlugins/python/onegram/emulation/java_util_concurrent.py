import contextlib
import itertools
import os
import threading
import time
import weakref

from onegram import jcollections, jthreads, jvm, lifecycle, scope
from onegram.emulation import java_lang
from onegram.emulation.java_lang_core import Enum, define_enum
from onegram.jvm import JavaObject, java_class, java_interface

_LONG_MAX = 9223372036854775807
_LONG_MIN = -9223372036854775808
_INT_MAX = 2147483647
_Runnable = jvm.require_class('java.lang.Runnable')._python_class


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _call(function, *arguments, method=None):
    return jcollections._call(function, *arguments, method=method)


def _consume(function, *arguments, method=None):
    jcollections._call(function, *arguments, method=method)
    return None


def _tdiv(left, right):
    quotient = abs(left) // abs(right)
    return quotient if (left < 0) == (right < 0) else -quotient


def _now_nanos():
    return time.monotonic_ns()


@java_class('java.util.concurrent.ExecutionException')
class ExecutionException(java_lang.Exception):
    java_name = 'java.util.concurrent.ExecutionException'


@java_class('java.util.concurrent.TimeoutException')
class TimeoutException(java_lang.Exception):
    java_name = 'java.util.concurrent.TimeoutException'


@java_class('java.util.concurrent.CancellationException')
class CancellationException(java_lang.IllegalStateException):
    java_name = 'java.util.concurrent.CancellationException'


@java_class('java.util.concurrent.RejectedExecutionException')
class RejectedExecutionException(java_lang.RuntimeException):
    java_name = 'java.util.concurrent.RejectedExecutionException'


@java_class('java.util.concurrent.CompletionException')
class CompletionException(java_lang.RuntimeException):
    java_name = 'java.util.concurrent.CompletionException'


@java_class('java.util.concurrent.BrokenBarrierException')
class BrokenBarrierException(java_lang.Exception):
    java_name = 'java.util.concurrent.BrokenBarrierException'


_SCALES = (1, 1000, 1000000, 1000000000, 60000000000, 3600000000000, 86400000000000)


def _cvt(duration, source, target):
    if source == target:
        return duration
    if source < target:
        return _tdiv(duration, target // source)
    ratio = source // target
    limit = _LONG_MAX // ratio
    if duration > limit:
        return _LONG_MAX
    if duration < -limit:
        return _LONG_MIN
    return duration * ratio


@java_class('java.util.concurrent.TimeUnit')
class TimeUnit(Enum):
    def _scale(self):
        return _SCALES[self._enum_ordinal]

    def convert(self, *arguments):
        if len(arguments) == 1:
            duration = arguments[0]
            nanos = duration.toNanos() if hasattr(duration, 'toNanos') else int(duration)
            return _cvt(nanos, 1, self._scale())
        duration, unit = int(arguments[0]), arguments[1]
        return _cvt(duration, unit._scale(), self._scale())

    def toNanos(self, duration):
        return _cvt(int(duration), self._scale(), 1)

    def toMicros(self, duration):
        return _cvt(int(duration), self._scale(), 1000)

    def toMillis(self, duration):
        return _cvt(int(duration), self._scale(), 1000000)

    def toSeconds(self, duration):
        return _cvt(int(duration), self._scale(), 1000000000)

    def toMinutes(self, duration):
        return _cvt(int(duration), self._scale(), 60000000000)

    def toHours(self, duration):
        return _cvt(int(duration), self._scale(), 3600000000000)

    def toDays(self, duration):
        return _cvt(int(duration), self._scale(), 86400000000000)

    def seconds(self, duration):
        return self.toNanos(duration) / 1e9

    def sleep(self, timeout):
        if int(timeout) > 0:
            nanos = self.toNanos(timeout)
            java_lang.Thread.sleep(nanos // 1000000, nanos % 1000000)

    def timedJoin(self, thread, timeout):
        if int(timeout) > 0:
            nanos = self.toNanos(timeout)
            thread.join(nanos // 1000000, nanos % 1000000)

    def timedWait(self, target, timeout):
        if int(timeout) > 0:
            nanos = self.toNanos(timeout)
            target.wait(nanos // 1000000, nanos % 1000000)

    def toChronoUnit(self):
        from onegram.emulation import java_time
        return getattr(java_time.ChronoUnit, ('NANOS', 'MICROS', 'MILLIS', 'SECONDS', 'MINUTES', 'HOURS', 'DAYS')[self._enum_ordinal])

    @staticmethod
    def of(chrono_unit):
        mapping = {'NANOS': 'NANOSECONDS', 'MICROS': 'MICROSECONDS', 'MILLIS': 'MILLISECONDS', 'SECONDS': 'SECONDS', 'MINUTES': 'MINUTES',
                   'HOURS': 'HOURS', 'DAYS': 'DAYS'}
        name = mapping.get(chrono_unit.name())
        if name is None:
            raise _exc('java.lang.IllegalArgumentException', 'No TimeUnit equivalent for ' + chrono_unit.name())
        return getattr(TimeUnit, name)


define_enum(TimeUnit, ('NANOSECONDS', 'MICROSECONDS', 'MILLISECONDS', 'SECONDS', 'MINUTES', 'HOURS', 'DAYS'))


@java_interface('java.util.concurrent.Callable')
class Callable(JavaObject):
    __java_isinstance__ = staticmethod(lambda value: callable(value) or hasattr(type(value), 'call'))

    def call(self):
        raise _exc('java.lang.AbstractMethodError', 'java.util.concurrent.Callable.call')


def _invoke_callable(task):
    if hasattr(type(task), 'call'):
        return task.call()
    if hasattr(type(task), 'run'):
        task.run()
        return None
    return task()


def _invoke_runnable(task):
    if hasattr(type(task), 'run'):
        task.run()
    else:
        task()


def _java_error(error):
    if isinstance(error, jvm.JavaException):
        return error
    from onegram.dex import runtime
    return runtime.java_throwable(error)


@java_interface('java.util.concurrent.Executor')
class Executor(JavaObject):
    def execute(self, command):
        raise _exc('java.lang.AbstractMethodError', 'java.util.concurrent.Executor.execute')


@java_interface('java.util.concurrent.Future')
class Future(JavaObject):
    pass


@java_class('java.util.concurrent.Future$State')
class FutureState(Enum):
    pass


define_enum(FutureState, ('RUNNING', 'SUCCESS', 'FAILED', 'CANCELLED'))
Future.State = FutureState


@java_interface('java.util.concurrent.RunnableFuture')
class RunnableFuture(_Runnable, Future):
    pass


@java_interface('java.util.concurrent.Delayed')
class Delayed(jvm.require_class('java.lang.Comparable')._python_class):
    pass


@java_interface('java.util.concurrent.ScheduledFuture')
class ScheduledFuture(Delayed, Future):
    pass


@java_interface('java.util.concurrent.RunnableScheduledFuture')
class RunnableScheduledFuture(RunnableFuture, ScheduledFuture):
    pass


@java_interface('java.util.concurrent.ThreadFactory')
class ThreadFactory(JavaObject):
    def newThread(self, runnable):
        raise _exc('java.lang.AbstractMethodError', 'java.util.concurrent.ThreadFactory.newThread')


@java_interface('java.util.concurrent.RejectedExecutionHandler')
class RejectedExecutionHandler(JavaObject):
    def rejectedExecution(self, runnable, executor):
        raise _exc('java.lang.AbstractMethodError', 'java.util.concurrent.RejectedExecutionHandler.rejectedExecution')


class _Waiting(object):
    def __init__(self, condition):
        self._condition = condition
        self._state = jthreads.state()

    def enter(self):
        with self._state.wake:
            if self._state.interrupted:
                self._state.interrupted = False
                raise java_lang.InterruptedException()
            self._state.blocker = self._condition

    def check(self):
        with self._state.wake:
            if self._state.interrupted:
                self._state.interrupted = False
                raise java_lang.InterruptedException()

    def leave(self):
        with self._state.wake:
            self._state.blocker = None


def await_condition(condition, predicate, nanos=None, interruptible=True):
    deadline = None if nanos is None else _now_nanos() + max(0, nanos)
    waiting = _Waiting(condition) if interruptible else None
    if waiting is not None:
        waiting.enter()
    try:
        if predicate():
            return True
        while not predicate():
            if deadline is not None:
                remaining = deadline - _now_nanos()
                if remaining <= 0:
                    return False
                condition.wait(remaining / 1e9)
            else:
                condition.wait(1.0 if interruptible else None)
            if waiting is not None:
                waiting.check()
        return True
    finally:
        if waiting is not None:
            waiting.leave()


_NEW, _COMPLETING, _NORMAL, _EXCEPTIONAL, _CANCELLED, _INTERRUPTING, _INTERRUPTED = range(7)
_NO_RESULT = object()


class _RunnableAdapter(Callable):
    def __init__(self, task, result):
        self._task = task
        self._result = result

    def call(self):
        _invoke_runnable(self._task)
        return self._result

    def toString(self):
        return '%s[Wrapped task = %s]' % (type(self).__javaclass__.getName(), jcollections.jstr(self._task))


jvm.bind(_RunnableAdapter, 'java.util.concurrent.Executors$RunnableAdapter')


@java_class('java.util.concurrent.FutureTask')
class FutureTask(RunnableFuture):
    def __init__(self, task, result=_NO_RESULT):
        if task is None:
            raise _exc('java.lang.NullPointerException')
        self._callable = task if result is _NO_RESULT else _RunnableAdapter(task, result)
        self._task_state = _NEW
        self._outcome = None
        self._runner = None
        self._condition = threading.Condition(threading.RLock())

    def _report(self, state):
        if state == _NORMAL:
            return self._outcome
        if state >= _CANCELLED:
            raise CancellationException()
        raise ExecutionException(self._outcome)

    def isCancelled(self):
        return self._task_state >= _CANCELLED

    def isDone(self):
        return self._task_state != _NEW

    def cancel(self, may_interrupt=False):
        with self._condition:
            if self._task_state != _NEW:
                return False
            self._task_state = _INTERRUPTING if may_interrupt else _CANCELLED
            runner = self._runner
        try:
            if may_interrupt and runner is not None:
                runner.interrupt()
        finally:
            if may_interrupt:
                with self._condition:
                    self._task_state = _INTERRUPTED
        self._finish_completion()
        return True

    def get(self, *arguments):
        with self._condition:
            if arguments:
                timeout, unit = arguments
                if unit is None:
                    raise _exc('java.lang.NullPointerException')
                if not await_condition(self._condition, lambda: self._task_state > _COMPLETING, unit.toNanos(timeout)):
                    raise TimeoutException()
            else:
                await_condition(self._condition, lambda: self._task_state > _COMPLETING)
            state = self._task_state
        return self._report(state)

    def resultNow(self):
        state = self._task_state
        if state == _NORMAL:
            return self._outcome
        if state == _EXCEPTIONAL:
            raise _exc('java.lang.IllegalStateException', 'Task completed with exception')
        if state >= _CANCELLED:
            raise _exc('java.lang.IllegalStateException', 'Task was cancelled')
        raise _exc('java.lang.IllegalStateException', 'Task has not completed')

    def exceptionNow(self):
        state = self._task_state
        if state == _EXCEPTIONAL:
            return self._outcome
        if state == _NORMAL:
            raise _exc('java.lang.IllegalStateException', 'Task completed with a result')
        if state >= _CANCELLED:
            raise _exc('java.lang.IllegalStateException', 'Task was cancelled')
        raise _exc('java.lang.IllegalStateException', 'Task has not completed')

    def state(self):
        state = self._task_state
        if state in (_NEW, _COMPLETING):
            return FutureState.RUNNING
        if state == _NORMAL:
            return FutureState.SUCCESS
        if state == _EXCEPTIONAL:
            return FutureState.FAILED
        return FutureState.CANCELLED

    def done(self):
        pass

    def set(self, value):
        with self._condition:
            if self._task_state != _NEW:
                return
            self._outcome = value
            self._task_state = _NORMAL
        self._finish_completion()

    def setException(self, error):
        with self._condition:
            if self._task_state != _NEW:
                return
            self._outcome = error
            self._task_state = _EXCEPTIONAL
        self._finish_completion()

    def _finish_completion(self):
        with self._condition:
            self._condition.notify_all()
        self.done()
        self._callable = None

    def _claim(self):
        with self._condition:
            if self._task_state != _NEW or self._runner is not None:
                return False
            self._runner = java_lang.Thread.currentThread()
            return True

    def _release_runner(self):
        with self._condition:
            self._runner = None
            while self._task_state == _INTERRUPTING:
                self._condition.wait(0.01)

    def run(self):
        if not self._claim():
            return
        try:
            task = self._callable
            if task is not None and self._task_state == _NEW:
                try:
                    result = _invoke_callable(task)
                except BaseException as error:
                    self.setException(_java_error(error))
                else:
                    self.set(result)
        finally:
            self._release_runner()

    def runAndReset(self):
        if not self._claim():
            return False
        ran = False
        try:
            task = self._callable
            if task is not None and self._task_state == _NEW:
                try:
                    _invoke_callable(task)
                    ran = True
                except BaseException as error:
                    self.setException(_java_error(error))
        finally:
            self._release_runner()
        return ran and self._task_state == _NEW

    def toString(self):
        state = self._task_state
        if state == _NORMAL:
            status = '[Completed normally]'
        elif state == _EXCEPTIONAL:
            status = '[Completed exceptionally: %s]' % jcollections.jstr(self._outcome)
        elif state >= _CANCELLED:
            status = '[Cancelled]'
        else:
            status = '[Not completed]' if self._callable is None else '[Not completed, task = %s]' % jcollections.jstr(self._callable)
        return '%s@%x%s' % (type(self).__javaclass__.getName(), self.hashCode(), status)


@java_interface('java.util.concurrent.ExecutorService')
class ExecutorService(Executor, jvm.require_class('java.lang.AutoCloseable')._python_class):
    pass


@java_interface('java.util.concurrent.ScheduledExecutorService')
class ScheduledExecutorService(ExecutorService):
    pass


def _is_callable_task(task):
    return hasattr(type(task), 'call') or (callable(task) and not hasattr(type(task), 'run'))


@java_class('java.util.concurrent.AbstractExecutorService')
class AbstractExecutorService(ExecutorService):
    def __init__(self):
        pass

    def newTaskFor(self, task, *result):
        return FutureTask(task, result[0]) if result else FutureTask(task)

    def submit(self, task, *arguments):
        if task is None:
            raise _exc('java.lang.NullPointerException')
        if arguments:
            future = self.newTaskFor(task, arguments[0])
        elif _is_callable_task(task):
            future = self.newTaskFor(task)
        else:
            future = self.newTaskFor(task, None)
        self.execute(future)
        return future

    def invokeAll(self, tasks, *arguments):
        if tasks is None:
            raise _exc('java.lang.NullPointerException')
        futures = jcollections.ArrayList()
        deadline = None if not arguments else _now_nanos() + arguments[1].toNanos(arguments[0])
        try:
            for task in list(tasks):
                future = self.newTaskFor(task)
                futures.add(future)
                self.execute(future)
            for future in list(futures):
                if future.isDone():
                    continue
                try:
                    if deadline is None:
                        future.get()
                    else:
                        remaining = deadline - _now_nanos()
                        if remaining <= 0:
                            raise TimeoutException()
                        future.get(remaining, TimeUnit.NANOSECONDS)
                except (CancellationException, ExecutionException):
                    pass
            return futures
        except TimeoutException:
            for future in list(futures):
                future.cancel(True)
            return futures
        except BaseException:
            for future in list(futures):
                future.cancel(True)
            raise

    def invokeAny(self, tasks, *arguments):
        items = list(tasks)
        if not items:
            raise _exc('java.lang.IllegalArgumentException')
        service = ExecutorCompletionService(self)
        futures = [service.submit(task) for task in items]
        deadline = None if not arguments else _now_nanos() + arguments[1].toNanos(arguments[0])
        failure = None
        try:
            for _ in range(len(futures)):
                if deadline is None:
                    future = service.take()
                else:
                    future = service.poll(max(0, deadline - _now_nanos()), TimeUnit.NANOSECONDS)
                    if future is None:
                        raise TimeoutException()
                try:
                    return future.get()
                except ExecutionException as error:
                    failure = error
                except CancellationException as error:
                    failure = ExecutionException(error)
            raise failure if failure is not None else ExecutionException()
        finally:
            for future in futures:
                future.cancel(True)

    def close(self):
        if self.isTerminated():
            return
        self.shutdown()
        interrupted = False
        terminated = False
        while not terminated:
            try:
                terminated = self.awaitTermination(1, TimeUnit.DAYS)
            except java_lang.InterruptedException:
                if not interrupted:
                    self.shutdownNow()
                    interrupted = True
        if interrupted:
            java_lang.Thread.currentThread().interrupt()


@java_interface('java.util.concurrent.CompletionService')
class CompletionService(JavaObject):
    pass


class _QueueingFuture(FutureTask):
    def __init__(self, task, result, queue):
        if result is _NO_RESULT:
            FutureTask.__init__(self, task)
        else:
            FutureTask.__init__(self, task, result)
        self._completion_queue = queue

    def done(self):
        self._completion_queue.add(self)


jvm.bind(_QueueingFuture, 'java.util.concurrent.ExecutorCompletionService$QueueingFuture')


@java_class('java.util.concurrent.ExecutorCompletionService')
class ExecutorCompletionService(CompletionService):
    def __init__(self, executor, queue=None):
        from onegram.emulation.java_util_concurrent_collections import LinkedBlockingQueue
        if executor is None:
            raise _exc('java.lang.NullPointerException')
        self._executor = executor
        self._queue = queue if queue is not None else LinkedBlockingQueue()

    def submit(self, task, *arguments):
        if task is None:
            raise _exc('java.lang.NullPointerException')
        future = _QueueingFuture(task, arguments[0] if arguments else _NO_RESULT, self._queue)
        self._executor.execute(future)
        return future

    def take(self):
        return self._queue.take()

    def poll(self, *arguments):
        return self._queue.poll(*arguments)


_POOL_NUMBERS = itertools.count(1)
_executors_lock = threading.Lock()
_executors = weakref.WeakSet()


@java_class('java.util.concurrent.Executors$DefaultThreadFactory')
class _DefaultThreadFactory(ThreadFactory):
    def __init__(self):
        self._group = java_lang.Thread.currentThread().getThreadGroup()
        self._prefix = 'pool-%d-thread-' % next(_POOL_NUMBERS)
        self._numbers = itertools.count(1)

    def newThread(self, runnable):
        thread = java_lang.Thread(self._group, runnable, self._prefix + str(next(self._numbers)), 0)
        if thread.isDaemon():
            thread.setDaemon(False)
        if thread.getPriority() != java_lang.Thread.NORM_PRIORITY:
            thread.setPriority(java_lang.Thread.NORM_PRIORITY)
        return thread


@java_class('java.util.concurrent.ThreadPoolExecutor$AbortPolicy')
class AbortPolicy(RejectedExecutionHandler):
    def __init__(self):
        pass

    def rejectedExecution(self, runnable, executor):
        raise RejectedExecutionException('Task %s rejected from %s' % (jcollections.jstr(runnable), jcollections.jstr(executor)))


@java_class('java.util.concurrent.ThreadPoolExecutor$CallerRunsPolicy')
class CallerRunsPolicy(RejectedExecutionHandler):
    def __init__(self):
        pass

    def rejectedExecution(self, runnable, executor):
        if not executor.isShutdown():
            _invoke_runnable(runnable)


@java_class('java.util.concurrent.ThreadPoolExecutor$DiscardPolicy')
class DiscardPolicy(RejectedExecutionHandler):
    def __init__(self):
        pass

    def rejectedExecution(self, runnable, executor):
        pass


@java_class('java.util.concurrent.ThreadPoolExecutor$DiscardOldestPolicy')
class DiscardOldestPolicy(RejectedExecutionHandler):
    def __init__(self):
        pass

    def rejectedExecution(self, runnable, executor):
        if not executor.isShutdown():
            executor.getQueue().poll()
            executor.execute(runnable)


_RUNNING, _SHUTDOWN, _STOP, _TIDYING, _TERMINATED = range(5)
_STATE_NAMES = {_RUNNING: 'Running', _SHUTDOWN: 'Shutting down', _STOP: 'Shutting down', _TIDYING: 'Shutting down', _TERMINATED: 'Terminated'}


class _Worker(_Runnable):
    def __init__(self, executor, first):
        self._executor = executor
        self.first = first
        self.thread = None
        self.completed = 0
        self.active = False
        self.idle = True

    def run(self):
        self._executor._run_worker(self)


jvm.bind(_Worker, 'java.util.concurrent.ThreadPoolExecutor$Worker')


@java_class('java.util.concurrent.ThreadPoolExecutor')
class ThreadPoolExecutor(AbstractExecutorService):
    AbortPolicy = AbortPolicy
    CallerRunsPolicy = CallerRunsPolicy
    DiscardPolicy = DiscardPolicy
    DiscardOldestPolicy = DiscardOldestPolicy

    def __init__(self, core, maximum, keep_alive, unit, queue, *rest):
        factory = None
        handler = None
        for argument in rest:
            if argument is None:
                raise _exc('java.lang.NullPointerException')
            if isinstance(argument, ThreadFactory) or hasattr(type(argument), 'newThread'):
                factory = argument
            else:
                handler = argument
        core, maximum = int(core), int(maximum)
        if core < 0 or maximum <= 0 or maximum < core or int(keep_alive) < 0:
            raise _exc('java.lang.IllegalArgumentException')
        if queue is None:
            raise _exc('java.lang.NullPointerException')
        self._core = core
        self._maximum = maximum
        self._keep_alive = unit.toNanos(keep_alive)
        self._queue = queue
        self._factory = factory if factory is not None else Executors.defaultThreadFactory()
        self._handler = handler if handler is not None else AbortPolicy()
        self._allow_core_timeout = False
        self._run_state = _RUNNING
        self._workers = set()
        self._lock = threading.RLock()
        self._termination = threading.Condition(self._lock)
        self._largest = 0
        self._completed = 0
        self._contexts = {}
        self._owner_token = lifecycle.capture()
        self._owner_account = scope.current_account()
        with _executors_lock:
            _executors.add(self)

    def _remember(self, task):
        context = getattr(task, '_origin_context', None)
        if context is None:
            context = scope.capture()
        token = getattr(task, '_plugin_token', None)
        if not hasattr(task, '_plugin_token'):
            token = lifecycle.capture()
        with self._lock:
            self._contexts[id(task)] = (task, context, token)

    def _context_of(self, task):
        with self._lock:
            entry = self._contexts.pop(id(task), None)
        return (entry[1], entry[2]) if entry is not None and entry[0] is task else (None, None)

    def _forget(self, task):
        with self._lock:
            self._contexts.pop(id(task), None)

    @contextlib.contextmanager
    def _worker_scope(self):
        generation = self._owner_token[1] if self._owner_token is not None else None
        with scope.plugin(lifecycle.owner(self._owner_token), generation), scope.account(self._owner_account):
            yield

    def _add_worker(self, first, core):
        if not lifecycle.active(self._owner_token):
            return False
        with self._lock:
            if self._run_state >= _SHUTDOWN and not (self._run_state == _SHUTDOWN and first is None and not self._queue.isEmpty()):
                return False
            if len(self._workers) >= (self._core if core else self._maximum):
                return False
            worker = _Worker(self, first)
            with self._worker_scope():
                thread = self._factory.newThread(worker)
            if thread is None:
                return False
            worker.thread = thread
            if thread.isAlive():
                raise java_lang.IllegalThreadStateException()
            self._workers.add(worker)
            self._largest = max(self._largest, len(self._workers))
        try:
            with self._worker_scope():
                thread.start()
        except BaseException:
            with self._lock:
                self._workers.discard(worker)
            self._try_terminate()
            raise
        return True

    def execute(self, command):
        if command is None:
            raise _exc('java.lang.NullPointerException')
        token = lifecycle.capture()
        record = lifecycle.owner(token)
        guard = record.thread_lock if record is not None else contextlib.nullcontext()
        with guard:
            if not lifecycle.active(token) or not lifecycle.active(self._owner_token):
                raise RejectedExecutionException('Plugin is no longer active')
            self._remember(command)
            with self._lock:
                if len(self._workers) < self._core and self._add_worker(command, True):
                    return
                running = self._run_state == _RUNNING
            if running and self._queue.offer(command):
                with self._lock:
                    running = self._run_state == _RUNNING
                    count = len(self._workers)
                if not running and self.remove(command):
                    self._reject(command)
                elif count == 0:
                    self._add_worker(None, False)
                return
            if not self._add_worker(command, False):
                self._reject(command)

    def _reject(self, command):
        self._forget(command)
        self._handler.rejectedExecution(command, self)

    def _get_task(self, worker):
        timed_out = False
        while True:
            with self._lock:
                state = self._run_state
                if state >= _STOP or (state >= _SHUTDOWN and self._queue.isEmpty()):
                    return None
                count = len(self._workers)
                timed = self._allow_core_timeout or count > self._core
                if (count > self._maximum or (timed and timed_out)) and (count > 1 or self._queue.isEmpty()):
                    return None
            worker.idle = True
            try:
                task = self._queue.poll(self._keep_alive, TimeUnit.NANOSECONDS) if timed else self._queue.take()
                if task is not None:
                    return task
                timed_out = True
            except java_lang.InterruptedException:
                timed_out = False
            finally:
                worker.idle = False

    def _run_task(self, thread, task):
        context, token = self._context_of(task)
        if not lifecycle.active(token) or not lifecycle.active(self._owner_token):
            if isinstance(task, Future):
                task.cancel(False)
            return
        self.beforeExecute(thread, task)
        try:
            if context is not None:
                context.run(_invoke_runnable, task)
            else:
                _invoke_runnable(task)
        except BaseException as error:
            self.afterExecute(task, _java_error(error))
            raise
        self.afterExecute(task, None)

    def _run_worker(self, worker):
        thread = java_lang.Thread.currentThread()
        task = worker.first
        worker.first = None
        abrupt = True
        try:
            while True:
                if task is None:
                    task = self._get_task(worker)
                    if task is None:
                        break
                if self._run_state >= _STOP and not thread.isInterrupted():
                    thread.interrupt()
                worker.active = True
                try:
                    self._run_task(thread, task)
                finally:
                    task = None
                    worker.completed += 1
                    worker.active = False
            abrupt = False
        finally:
            self._worker_exit(worker, abrupt)

    def _worker_exit(self, worker, abrupt):
        with self._lock:
            self._completed += worker.completed
            self._workers.discard(worker)
        self._try_terminate()
        with self._lock:
            if self._run_state >= _STOP:
                return
            if not abrupt:
                minimum = 0 if self._allow_core_timeout else self._core
                if minimum == 0 and not self._queue.isEmpty():
                    minimum = 1
                if len(self._workers) >= minimum:
                    return
        self._add_worker(None, False)

    def _try_terminate(self):
        with self._lock:
            if self._run_state == _RUNNING or self._run_state >= _TIDYING or (self._run_state == _SHUTDOWN and not self._queue.isEmpty()):
                return
            if self._workers:
                for worker in list(self._workers):
                    if worker.idle and worker.thread is not None:
                        worker.thread.interrupt()
                        break
                return
            self._run_state = _TIDYING
        try:
            self.terminated()
        finally:
            with self._lock:
                self._run_state = _TERMINATED
                self._termination.notify_all()

    def shutdown(self):
        with self._lock:
            if self._run_state < _SHUTDOWN:
                self._run_state = _SHUTDOWN
            workers = list(self._workers)
        for worker in workers:
            if worker.idle and worker.thread is not None:
                worker.thread.interrupt()
        self.onShutdown()
        self._try_terminate()

    def onShutdown(self):
        pass

    def shutdownNow(self):
        with self._lock:
            if self._run_state < _STOP:
                self._run_state = _STOP
            workers = list(self._workers)
        for worker in workers:
            if worker.thread is not None:
                worker.thread.interrupt()
        drained = jcollections.ArrayList()
        self._queue.drainTo(drained)
        for item in list(self._queue.toArray()):
            if self._queue.remove(item):
                drained.add(item)
        for item in list(drained):
            self._forget(item)
        self._try_terminate()
        return drained

    def isShutdown(self):
        return self._run_state >= _SHUTDOWN

    def isTerminating(self):
        return _SHUTDOWN <= self._run_state < _TERMINATED

    def isTerminated(self):
        return self._run_state == _TERMINATED

    def awaitTermination(self, timeout, unit):
        with self._lock:
            return await_condition(self._termination, lambda: self._run_state == _TERMINATED, unit.toNanos(timeout))

    def terminated(self):
        pass

    def beforeExecute(self, thread, runnable):
        pass

    def afterExecute(self, runnable, error):
        pass

    def setThreadFactory(self, factory):
        if factory is None:
            raise _exc('java.lang.NullPointerException')
        self._factory = factory

    def getThreadFactory(self):
        return self._factory

    def setRejectedExecutionHandler(self, handler):
        if handler is None:
            raise _exc('java.lang.NullPointerException')
        self._handler = handler

    def getRejectedExecutionHandler(self):
        return self._handler

    def setCorePoolSize(self, size):
        size = int(size)
        if size < 0 or self._maximum < size:
            raise _exc('java.lang.IllegalArgumentException')
        with self._lock:
            delta = size - self._core
            self._core = size
        if delta > 0:
            for _ in range(min(delta, self._queue.size())):
                if not self._add_worker(None, True) or self._queue.isEmpty():
                    break

    def getCorePoolSize(self):
        return self._core

    def prestartCoreThread(self):
        return len(self._workers) < self._core and self._add_worker(None, True)

    def prestartAllCoreThreads(self):
        count = 0
        while self._add_worker(None, True):
            count += 1
        return count

    def allowsCoreThreadTimeOut(self):
        return self._allow_core_timeout

    def allowCoreThreadTimeOut(self, value):
        if value and self._keep_alive <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'Core threads must have nonzero keep alive times')
        self._allow_core_timeout = bool(value)

    def setMaximumPoolSize(self, size):
        size = int(size)
        if size <= 0 or size < self._core:
            raise _exc('java.lang.IllegalArgumentException')
        self._maximum = size

    def getMaximumPoolSize(self):
        return self._maximum

    def setKeepAliveTime(self, time_value, unit):
        nanos = unit.toNanos(time_value)
        if nanos < 0 or (nanos == 0 and self._allow_core_timeout):
            raise _exc('java.lang.IllegalArgumentException')
        self._keep_alive = nanos

    def getKeepAliveTime(self, unit):
        return unit.convert(self._keep_alive, TimeUnit.NANOSECONDS)

    def getQueue(self):
        return self._queue

    def remove(self, task):
        removed = self._queue.remove(task)
        if removed:
            self._forget(task)
        self._try_terminate()
        return removed

    def purge(self):
        for item in list(self._queue.toArray()):
            if isinstance(item, Future) and item.isCancelled() and self._queue.remove(item):
                self._forget(item)
        self._try_terminate()

    def getPoolSize(self):
        with self._lock:
            return 0 if self._run_state >= _TIDYING else len(self._workers)

    def getActiveCount(self):
        with self._lock:
            return sum(1 for worker in self._workers if worker.active)

    def getLargestPoolSize(self):
        return self._largest

    def getTaskCount(self):
        with self._lock:
            return self._completed + sum(worker.completed + (1 if worker.active else 0) for worker in self._workers) + self._queue.size()

    def getCompletedTaskCount(self):
        with self._lock:
            return self._completed + sum(worker.completed for worker in self._workers)

    def toString(self):
        with self._lock:
            completed = self._completed + sum(worker.completed for worker in self._workers)
            active = sum(1 for worker in self._workers if worker.active)
            size = len(self._workers)
            state = _STATE_NAMES[self._run_state]
        return '%s@%x[%s, pool size = %d, active threads = %d, queued tasks = %d, completed tasks = %d]' % (
            type(self).__javaclass__.getName(), self.hashCode(), state, size, active, self._queue.size(), completed)


_sequence = itertools.count()


@java_class('java.util.concurrent.ScheduledThreadPoolExecutor$ScheduledFutureTask')
class _ScheduledFutureTask(FutureTask, RunnableScheduledFuture):
    def __init__(self, executor, task, result, trigger, period):
        if result is _NO_RESULT:
            FutureTask.__init__(self, task)
        else:
            FutureTask.__init__(self, task, result)
        self._executor = executor
        self._time = trigger
        self._period = period
        self._sequence_number = next(_sequence)
        self._origin_context = scope.capture()
        self._plugin_token = lifecycle.capture()
        self.outer = self

    def getDelay(self, unit):
        return unit.convert(self._time - _now_nanos(), TimeUnit.NANOSECONDS)

    def compareTo(self, other):
        if other is self:
            return 0
        if isinstance(other, _ScheduledFutureTask):
            difference = self._time - other._time
            if difference < 0:
                return -1
            if difference > 0:
                return 1
            return -1 if self._sequence_number < other._sequence_number else 1
        difference = self.getDelay(TimeUnit.NANOSECONDS) - other.getDelay(TimeUnit.NANOSECONDS)
        return -1 if difference < 0 else (1 if difference > 0 else 0)

    def isPeriodic(self):
        return self._period != 0

    def done(self):
        self._origin_context = None

    def cancel(self, may_interrupt=False):
        cancelled = FutureTask.cancel(self, may_interrupt)
        if cancelled and self._executor._remove_on_cancel:
            self._executor.remove(self)
        return cancelled

    def run(self):
        executor = self._executor
        if not lifecycle.active(self._plugin_token) or not lifecycle.active(executor._owner_token):
            self.cancel(False)
        elif not executor._can_run_in_current_state(self):
            self.cancel(False)
        elif not self.isPeriodic():
            FutureTask.run(self)
        elif FutureTask.runAndReset(self):
            if not lifecycle.active(self._plugin_token) or not lifecycle.active(executor._owner_token):
                self.cancel(False)
            else:
                if self._period > 0:
                    self._time += self._period
                else:
                    self._time = _now_nanos() - self._period
                executor._re_execute_periodic(self.outer)


@java_class('java.util.concurrent.ScheduledThreadPoolExecutor')
class ScheduledThreadPoolExecutor(ThreadPoolExecutor, ScheduledExecutorService):
    def __init__(self, core, *rest):
        from onegram.emulation.java_util_concurrent_collections import DelayedWorkQueue
        ThreadPoolExecutor.__init__(self, core, _INT_MAX, 10, TimeUnit.MILLISECONDS, DelayedWorkQueue(), *rest)
        self._continue_periodic = False
        self._execute_delayed = True
        self._remove_on_cancel = False

    def _can_run_in_current_state(self, task):
        if not self.isShutdown():
            return True
        if self._run_state >= _STOP:
            return False
        return self._continue_periodic if task.isPeriodic() else (self._execute_delayed or task.getDelay(TimeUnit.NANOSECONDS) <= 0)

    def _delayed_execute(self, task):
        token = lifecycle.capture()
        record = lifecycle.owner(token)
        guard = record.thread_lock if record is not None else contextlib.nullcontext()
        with guard:
            if not lifecycle.active(token) or not lifecycle.active(self._owner_token):
                raise RejectedExecutionException('Plugin is no longer active')
            if self.isShutdown():
                self._reject(task)
                return
            self._remember(task)
            self._queue.add(task)
            if not self._can_run_in_current_state(task) and self.remove(task):
                task.cancel(False)
            else:
                self._ensure_prestart()

    def _ensure_prestart(self):
        count = len(self._workers)
        if count < self._core:
            self._add_worker(None, True)
        elif count == 0:
            self._add_worker(None, False)

    def _re_execute_periodic(self, task):
        token = getattr(task, '_plugin_token', None)
        record = lifecycle.owner(token)
        guard = record.thread_lock if record is not None else contextlib.nullcontext()
        with guard:
            if lifecycle.active(token) and lifecycle.active(self._owner_token) and self._can_run_in_current_state(task):
                self._remember(task)
                self._queue.add(task)
                if self._can_run_in_current_state(task) or not self.remove(task):
                    self._ensure_prestart()
                    return
            task.cancel(False)

    def decorateTask(self, task, scheduled):
        return scheduled

    def _trigger(self, delay):
        return _now_nanos() + max(0, delay)

    def schedule(self, command, delay, unit):
        if command is None or unit is None:
            raise _exc('java.lang.NullPointerException')
        result = _NO_RESULT if _is_callable_task(command) and not hasattr(type(command), 'run') else None
        task = _ScheduledFutureTask(self, command, result, self._trigger(unit.toNanos(delay)), 0)
        task = self.decorateTask(command, task)
        self._delayed_execute(task)
        return task

    def scheduleAtFixedRate(self, command, initial, period, unit):
        if command is None or unit is None:
            raise _exc('java.lang.NullPointerException')
        if int(period) <= 0:
            raise _exc('java.lang.IllegalArgumentException')
        task = _ScheduledFutureTask(self, command, None, self._trigger(unit.toNanos(initial)), unit.toNanos(period))
        decorated = self.decorateTask(command, task)
        task.outer = decorated
        self._delayed_execute(decorated)
        return decorated

    def scheduleWithFixedDelay(self, command, initial, delay, unit):
        if command is None or unit is None:
            raise _exc('java.lang.NullPointerException')
        if int(delay) <= 0:
            raise _exc('java.lang.IllegalArgumentException')
        task = _ScheduledFutureTask(self, command, None, self._trigger(unit.toNanos(initial)), -unit.toNanos(delay))
        decorated = self.decorateTask(command, task)
        task.outer = decorated
        self._delayed_execute(decorated)
        return decorated

    def execute(self, command):
        self.schedule(command, 0, TimeUnit.NANOSECONDS)

    def submit(self, task, *arguments):
        if arguments:
            return self.schedule(_RunnableAdapter(task, arguments[0]), 0, TimeUnit.NANOSECONDS)
        return self.schedule(task, 0, TimeUnit.NANOSECONDS)

    def setContinueExistingPeriodicTasksAfterShutdownPolicy(self, value):
        self._continue_periodic = bool(value)
        if not value and self.isShutdown():
            self.onShutdown()

    def getContinueExistingPeriodicTasksAfterShutdownPolicy(self):
        return self._continue_periodic

    def setExecuteExistingDelayedTasksAfterShutdownPolicy(self, value):
        self._execute_delayed = bool(value)
        if not value and self.isShutdown():
            self.onShutdown()

    def getExecuteExistingDelayedTasksAfterShutdownPolicy(self):
        return self._execute_delayed

    def setRemoveOnCancelPolicy(self, value):
        self._remove_on_cancel = bool(value)

    def getRemoveOnCancelPolicy(self):
        return self._remove_on_cancel

    def onShutdown(self):
        for task in list(self._queue.toArray()):
            if isinstance(task, _ScheduledFutureTask):
                keep = self._continue_periodic if task.isPeriodic() else self._execute_delayed
                if (not keep or task.isCancelled()) and self._queue.remove(task):
                    self._forget(task)
                    task.cancel(False)
        self._try_terminate()


class _DelegatedExecutorService(AbstractExecutorService):
    def __init__(self, executor):
        self._executor = executor

    def execute(self, command):
        self._executor.execute(command)

    def shutdown(self):
        self._executor.shutdown()

    def shutdownNow(self):
        return self._executor.shutdownNow()

    def isShutdown(self):
        return self._executor.isShutdown()

    def isTerminated(self):
        return self._executor.isTerminated()

    def awaitTermination(self, timeout, unit):
        return self._executor.awaitTermination(timeout, unit)

    def submit(self, task, *arguments):
        return self._executor.submit(task, *arguments)

    def invokeAll(self, tasks, *arguments):
        return self._executor.invokeAll(tasks, *arguments)

    def invokeAny(self, tasks, *arguments):
        return self._executor.invokeAny(tasks, *arguments)


jvm.bind(_DelegatedExecutorService, 'java.util.concurrent.Executors$DelegatedExecutorService')


class _FinalizableDelegatedExecutorService(_DelegatedExecutorService):
    pass


jvm.bind(_FinalizableDelegatedExecutorService, 'java.util.concurrent.Executors$FinalizableDelegatedExecutorService')


class _DelegatedScheduledExecutorService(_DelegatedExecutorService, ScheduledExecutorService):
    def schedule(self, command, delay, unit):
        return self._executor.schedule(command, delay, unit)

    def scheduleAtFixedRate(self, command, initial, period, unit):
        return self._executor.scheduleAtFixedRate(command, initial, period, unit)

    def scheduleWithFixedDelay(self, command, initial, delay, unit):
        return self._executor.scheduleWithFixedDelay(command, initial, delay, unit)


jvm.bind(_DelegatedScheduledExecutorService, 'java.util.concurrent.Executors$DelegatedScheduledExecutorService')


class _ForkJoinThreadFactory(ThreadFactory):
    def __init__(self, prefix):
        self._prefix = prefix
        self._numbers = itertools.count(1)

    def newThread(self, runnable):
        thread = java_lang.Thread(runnable, self._prefix + str(next(self._numbers)))
        thread.setDaemon(True)
        return thread


@java_class('java.util.concurrent.ForkJoinPool')
class ForkJoinPool(AbstractExecutorService):
    _common = []

    def __init__(self, parallelism=None, *extra):
        self._setup(int(parallelism) if parallelism is not None else max(1, os.cpu_count() or 2), 'ForkJoinPool-%d-worker-' % next(_POOL_NUMBERS))

    def _setup(self, parallelism, prefix):
        from onegram.emulation.java_util_concurrent_collections import LinkedBlockingQueue
        if parallelism <= 0:
            raise _exc('java.lang.IllegalArgumentException')
        self._parallelism = parallelism
        self._pool = ThreadPoolExecutor(parallelism, parallelism, 60, TimeUnit.SECONDS, LinkedBlockingQueue(), _ForkJoinThreadFactory(prefix))
        self._pool.allowCoreThreadTimeOut(True)

    @staticmethod
    def commonPool():
        if not ForkJoinPool._common:
            pool = ForkJoinPool.__new__(ForkJoinPool)
            pool._setup(max(1, (os.cpu_count() or 2) - 1), 'ForkJoinPool.commonPool-worker-')
            ForkJoinPool._common.append(pool)
        return ForkJoinPool._common[0]

    @staticmethod
    def getCommonPoolParallelism():
        return ForkJoinPool.commonPool()._parallelism

    def _is_common(self):
        return bool(ForkJoinPool._common) and self is ForkJoinPool._common[0]

    def getParallelism(self):
        return self._parallelism

    def execute(self, task):
        if isinstance(task, ForkJoinTask):
            task._pool = self
            self._pool.execute(_TaskRunner(task))
        else:
            self._pool.execute(task)

    def submit(self, task, *arguments):
        if isinstance(task, ForkJoinTask):
            self.execute(task)
            return task
        return AbstractExecutorService.submit(self, task, *arguments)

    def invoke(self, task):
        if task is None:
            raise _exc('java.lang.NullPointerException')
        self.execute(task)
        return task.join()

    def shutdown(self):
        if not self._is_common():
            self._pool.shutdown()

    def shutdownNow(self):
        if self._is_common():
            return jcollections.ArrayList()
        return self._pool.shutdownNow()

    def isShutdown(self):
        return self._pool.isShutdown()

    def isTerminated(self):
        return self._pool.isTerminated()

    def awaitTermination(self, timeout, unit):
        return self._pool.awaitTermination(timeout, unit)

    def getPoolSize(self):
        return self._pool.getPoolSize()

    def getActiveThreadCount(self):
        return self._pool.getActiveCount()

    def getQueuedSubmissionCount(self):
        return self._pool.getQueue().size()


class _TaskRunner(_Runnable):
    def __init__(self, task):
        self._task = task

    def run(self):
        self._task._execute_claimed()


_FJ_NEW, _FJ_RUNNING, _FJ_NORMAL, _FJ_EXCEPTIONAL, _FJ_CANCELLED = range(5)


@java_class('java.util.concurrent.ForkJoinTask')
class ForkJoinTask(Future):
    def __init__(self):
        self._fj_state = _FJ_NEW
        self._fj_error = None
        self._fj_lock = threading.Condition(threading.RLock())
        self._pool = None

    def _fj(self):
        if '_fj_lock' not in self.__dict__:
            ForkJoinTask.__init__(self)
        return self._fj_lock

    def _claim(self):
        with self._fj():
            if self._fj_state != _FJ_NEW:
                return False
            self._fj_state = _FJ_RUNNING
            return True

    def _execute_claimed(self):
        if not self._claim():
            return
        try:
            completed = self.exec()
        except BaseException as error:
            with self._fj_lock:
                self._fj_error = _java_error(error)
                self._fj_state = _FJ_EXCEPTIONAL
                self._fj_lock.notify_all()
            return
        with self._fj_lock:
            if completed and self._fj_state == _FJ_RUNNING:
                self._fj_state = _FJ_NORMAL
            self._fj_lock.notify_all()

    def exec(self):
        raise _exc('java.lang.AbstractMethodError', 'exec')

    def getRawResult(self):
        raise _exc('java.lang.AbstractMethodError', 'getRawResult')

    def setRawResult(self, value):
        raise _exc('java.lang.AbstractMethodError', 'setRawResult')

    def fork(self):
        self._fj()
        (self._pool or ForkJoinPool.commonPool()).execute(self)
        return self

    def _await(self):
        self._execute_claimed()
        with self._fj_lock:
            while self._fj_state == _FJ_RUNNING:
                self._fj_lock.wait(0.05)

    def join(self):
        self._await()
        if self._fj_state == _FJ_EXCEPTIONAL:
            error = self._fj_error
            if isinstance(error, (java_lang.RuntimeException, java_lang.Error)):
                raise error
            raise java_lang.RuntimeException(error)
        if self._fj_state == _FJ_CANCELLED:
            raise CancellationException()
        return self.getRawResult()

    def invoke(self):
        self._execute_claimed()
        return self.join()

    @staticmethod
    def invokeAll(*tasks):
        collection = len(tasks) == 1 and not isinstance(tasks[0], ForkJoinTask)
        items = list(tasks[0]) if collection else list(tasks)
        for task in items[1:]:
            task.fork()
        if items:
            items[0].invoke()
        for task in items[1:]:
            task.join()
        return tasks[0] if collection else None

    def get(self, *arguments):
        if arguments:
            nanos = arguments[1].toNanos(arguments[0])
            with self._fj():
                if not await_condition(self._fj_lock, lambda: self._fj_state >= _FJ_NORMAL, nanos):
                    raise TimeoutException()
        else:
            self._await()
        if self._fj_state == _FJ_EXCEPTIONAL:
            raise ExecutionException(self._fj_error)
        if self._fj_state == _FJ_CANCELLED:
            raise CancellationException()
        return self.getRawResult()

    def isDone(self):
        return self.__dict__.get('_fj_state', _FJ_NEW) >= _FJ_NORMAL

    def isCancelled(self):
        return self.__dict__.get('_fj_state') == _FJ_CANCELLED

    def isCompletedNormally(self):
        return self.__dict__.get('_fj_state') == _FJ_NORMAL

    def isCompletedAbnormally(self):
        return self.__dict__.get('_fj_state', _FJ_NEW) >= _FJ_EXCEPTIONAL

    def getException(self):
        state = self.__dict__.get('_fj_state', _FJ_NEW)
        if state == _FJ_EXCEPTIONAL:
            return self._fj_error
        return CancellationException() if state == _FJ_CANCELLED else None

    def cancel(self, may_interrupt=False):
        with self._fj():
            if self._fj_state != _FJ_NEW:
                return self._fj_state == _FJ_CANCELLED
            self._fj_state = _FJ_CANCELLED
            self._fj_lock.notify_all()
        return True

    def complete(self, value):
        self.setRawResult(value)
        with self._fj():
            self._fj_state = _FJ_NORMAL
            self._fj_lock.notify_all()

    def completeExceptionally(self, error):
        with self._fj():
            self._fj_error = error
            self._fj_state = _FJ_EXCEPTIONAL
            self._fj_lock.notify_all()

    def quietlyJoin(self):
        self._await()

    def quietlyInvoke(self):
        self._await()

    def reinitialize(self):
        with self._fj():
            self._fj_state = _FJ_NEW
            self._fj_error = None

    @staticmethod
    def getPool():
        return ForkJoinPool.commonPool()

    @staticmethod
    def inForkJoinPool():
        return java_lang.Thread.currentThread().getName().startswith('ForkJoinPool')


@java_class('java.util.concurrent.RecursiveTask')
class RecursiveTask(ForkJoinTask):
    def __init__(self):
        ForkJoinTask.__init__(self)
        self._raw = None

    def compute(self):
        raise _exc('java.lang.AbstractMethodError', 'compute')

    def getRawResult(self):
        return self.__dict__.get('_raw')

    def setRawResult(self, value):
        self._raw = value

    def exec(self):
        self._raw = self.compute()
        return True


@java_class('java.util.concurrent.RecursiveAction')
class RecursiveAction(ForkJoinTask):
    def compute(self):
        raise _exc('java.lang.AbstractMethodError', 'compute')

    def getRawResult(self):
        return None

    def setRawResult(self, value):
        pass

    def exec(self):
        self.compute()
        return True


class _ThreadPerTaskExecutor(AbstractExecutorService):
    def __init__(self, factory):
        self._factory = factory
        self._threads = set()
        self._lock = threading.Condition(threading.RLock())
        self._shutdown = False

    def _finished(self, thread):
        with self._lock:
            self._threads.discard(thread)
            self._lock.notify_all()

    def execute(self, command):
        if command is None:
            raise _exc('java.lang.NullPointerException')
        task = _PerTaskRunnable(self, command, scope.capture())
        with self._lock:
            if self._shutdown:
                raise RejectedExecutionException()
            thread = self._factory.newThread(task)
            if thread is None:
                raise RejectedExecutionException()
            self._threads.add(thread)
        try:
            thread.start()
        except BaseException:
            with self._lock:
                self._threads.discard(thread)
                self._lock.notify_all()
            raise

    def shutdown(self):
        with self._lock:
            self._shutdown = True
            self._lock.notify_all()

    def shutdownNow(self):
        self.shutdown()
        for thread in list(self._threads):
            thread.interrupt()
        return jcollections.ArrayList()

    def isShutdown(self):
        return self._shutdown

    def isTerminated(self):
        with self._lock:
            return self._shutdown and not self._threads

    def awaitTermination(self, timeout, unit):
        with self._lock:
            return await_condition(self._lock, lambda: self._shutdown and not self._threads, unit.toNanos(timeout))


jvm.bind(_ThreadPerTaskExecutor, 'java.util.concurrent.ThreadPerTaskExecutor')


class _PerTaskRunnable(_Runnable):
    def __init__(self, executor, command, context):
        self._executor = executor
        self._command = command
        self._context = context

    def run(self):
        try:
            self._context.run(_invoke_runnable, self._command)
        finally:
            self._executor._finished(java_lang.Thread.currentThread())


@java_class('java.util.concurrent.Executors')
class Executors(JavaObject):
    @staticmethod
    def newFixedThreadPool(count, factory=None):
        from onegram.emulation.java_util_concurrent_collections import LinkedBlockingQueue
        extra = (factory,) if factory is not None else ()
        return ThreadPoolExecutor(count, count, 0, TimeUnit.MILLISECONDS, LinkedBlockingQueue(), *extra)

    @staticmethod
    def newCachedThreadPool(factory=None):
        from onegram.emulation.java_util_concurrent_collections import SynchronousQueue
        extra = (factory,) if factory is not None else ()
        return ThreadPoolExecutor(0, _INT_MAX, 60, TimeUnit.SECONDS, SynchronousQueue(), *extra)

    @staticmethod
    def newSingleThreadExecutor(factory=None):
        from onegram.emulation.java_util_concurrent_collections import LinkedBlockingQueue
        extra = (factory,) if factory is not None else ()
        return _FinalizableDelegatedExecutorService(ThreadPoolExecutor(1, 1, 0, TimeUnit.MILLISECONDS, LinkedBlockingQueue(), *extra))

    @staticmethod
    def newScheduledThreadPool(count, factory=None):
        return ScheduledThreadPoolExecutor(count, factory) if factory is not None else ScheduledThreadPoolExecutor(count)

    @staticmethod
    def newSingleThreadScheduledExecutor(factory=None):
        return _DelegatedScheduledExecutorService(Executors.newScheduledThreadPool(1, factory))

    @staticmethod
    def newWorkStealingPool(parallelism=None):
        return ForkJoinPool(parallelism)

    @staticmethod
    def newThreadPerTaskExecutor(factory):
        return _ThreadPerTaskExecutor(factory)

    @staticmethod
    def newVirtualThreadPerTaskExecutor():
        return _ThreadPerTaskExecutor(Executors.defaultThreadFactory())

    @staticmethod
    def defaultThreadFactory():
        return _DefaultThreadFactory()

    @staticmethod
    def privilegedThreadFactory():
        return _DefaultThreadFactory()

    @staticmethod
    def callable(task, result=None):
        if task is None:
            raise _exc('java.lang.NullPointerException')
        return _RunnableAdapter(task, result)

    @staticmethod
    def unconfigurableExecutorService(executor):
        if executor is None:
            raise _exc('java.lang.NullPointerException')
        return _DelegatedExecutorService(executor)

    @staticmethod
    def unconfigurableScheduledExecutorService(executor):
        if executor is None:
            raise _exc('java.lang.NullPointerException')
        return _DelegatedScheduledExecutorService(executor)


class MainExecutor(Executor):
    def execute(self, runnable):
        from onegram.native import native_views
        context = scope.capture()
        native_views.post(lambda: context.run(_invoke_runnable, runnable))


@java_interface('java.util.concurrent.CompletionStage')
class CompletionStage(JavaObject):
    pass


class _AltResult(object):
    __slots__ = ('error',)

    def __init__(self, error):
        self.error = error


class _Value(object):
    __slots__ = ('value',)

    def __init__(self, value):
        self.value = value


_NIL = _AltResult(None)


def _failed(source):
    return isinstance(source, _AltResult) and source is not _NIL


def _encode_throwable(error, source=None):
    if not isinstance(error, CompletionException):
        return _AltResult(CompletionException(error))
    if source is not None and isinstance(source, _AltResult) and source.error is error:
        return source
    return _AltResult(error)


def _encode_relay(source):
    if _failed(source):
        return _encode_throwable(source.error, source)
    return source


def _unwrap(error):
    if isinstance(error, CompletionException) and error.getCause() is not None:
        return error.getCause()
    return error


def _wrap_value(value):
    if isinstance(value, (_Value, _AltResult)):
        return value
    return _NIL if value is None else _Value(value)


def _plain(source):
    return None if source is _NIL else source.value


class _Action(_Runnable):
    def __init__(self, function):
        self._function = function

    def run(self):
        self._function()


jvm.bind(_Action, 'java.util.concurrent.CompletableFuture$AsyncRun')


@java_class('java.util.concurrent.CompletableFuture')
class CompletableFuture(Future, CompletionStage):
    def __init__(self, *arguments):
        self._result = None
        self._lock = threading.Condition(threading.RLock())
        self._dependents = []

    @staticmethod
    def _async_pool():
        return ForkJoinPool.commonPool()

    def defaultExecutor(self):
        return CompletableFuture._async_pool()

    def newIncompleteFuture(self):
        return CompletableFuture()

    def _complete_raw(self, value):
        with self._lock:
            if self._result is not None:
                return False
            self._result = value
            dependents, self._dependents = self._dependents, []
            self._lock.notify_all()
        for dependent in dependents:
            dependent()
        return True

    def _replace_raw(self, value):
        with self._lock:
            self._result = value
            dependents, self._dependents = self._dependents, []
            self._lock.notify_all()
        for dependent in dependents:
            dependent()

    def _on_complete(self, action):
        with self._lock:
            if self._result is None:
                self._dependents.append(action)
                return
        action()

    def complete(self, value):
        return self._complete_raw(_wrap_value(value))

    def completeExceptionally(self, error):
        if error is None:
            raise _exc('java.lang.NullPointerException')
        return self._complete_raw(_AltResult(error))

    def cancel(self, may_interrupt=False):
        cancelled = self._result is None and self._complete_raw(_AltResult(CancellationException()))
        return cancelled or self.isCancelled()

    def isDone(self):
        return self._result is not None

    def isCancelled(self):
        result = self._result
        return isinstance(result, _AltResult) and isinstance(result.error, CancellationException)

    def isCompletedExceptionally(self):
        return _failed(self._result)

    def state(self):
        result = self._result
        if result is None:
            return FutureState.RUNNING
        if _failed(result):
            return FutureState.CANCELLED if isinstance(result.error, CancellationException) else FutureState.FAILED
        return FutureState.SUCCESS

    def obtrudeValue(self, value):
        self._replace_raw(_wrap_value(value))

    def obtrudeException(self, error):
        if error is None:
            raise _exc('java.lang.NullPointerException')
        self._replace_raw(_AltResult(error))

    def getNumberOfDependents(self):
        with self._lock:
            return len(self._dependents)

    def _wait(self, nanos=None, interruptible=True):
        with self._lock:
            return await_condition(self._lock, lambda: self._result is not None, nanos, interruptible)

    @staticmethod
    def _report_get(result):
        if isinstance(result, _Value):
            return result.value
        if result is _NIL:
            return None
        error = result.error
        if isinstance(error, CancellationException):
            raise error
        raise ExecutionException(_unwrap(error))

    @staticmethod
    def _report_join(result):
        if isinstance(result, _Value):
            return result.value
        if result is _NIL:
            return None
        error = result.error
        if isinstance(error, (CancellationException, CompletionException)):
            raise error
        raise CompletionException(error)

    def get(self, *arguments):
        if arguments:
            if not self._wait(arguments[1].toNanos(arguments[0])):
                raise TimeoutException()
        else:
            self._wait()
        return CompletableFuture._report_get(self._result)

    def join(self):
        self._wait(interruptible=False)
        return CompletableFuture._report_join(self._result)

    def getNow(self, value):
        result = self._result
        return value if result is None else CompletableFuture._report_join(result)

    def resultNow(self):
        result = self._result
        if result is None:
            raise _exc('java.lang.IllegalStateException', 'Task has not completed')
        if _failed(result):
            raise _exc('java.lang.IllegalStateException', 'Task was cancelled' if isinstance(result.error, CancellationException) else
                       'Task completed with exception')
        return _plain(result)

    def exceptionNow(self):
        result = self._result
        if result is None:
            raise _exc('java.lang.IllegalStateException', 'Task has not completed')
        if not _failed(result):
            raise _exc('java.lang.IllegalStateException', 'Task completed with a result')
        if isinstance(result.error, CancellationException):
            raise _exc('java.lang.IllegalStateException', 'Task was cancelled')
        return _unwrap(result.error)

    def toCompletableFuture(self):
        return self

    def minimalCompletionStage(self):
        stage = _MinimalStage()
        self._on_complete(lambda: stage._complete_raw(self._result))
        return stage

    def copy(self):
        result = self.newIncompleteFuture()
        self._on_complete(lambda: result._complete_raw(_encode_relay(self._result)))
        return result

    @staticmethod
    def _run_with(executor, action):
        if executor is None:
            action()
            return
        context = scope.capture()
        executor.execute(_Action(lambda: context.run(action)))

    def _stage(self, executor, transform):
        dependent = self.newIncompleteFuture()

        def fire():
            source = self._result

            def compute():
                try:
                    dependent._complete_raw(transform(source))
                except BaseException as error:
                    dependent._complete_raw(_encode_throwable(_java_error(error)))
            try:
                CompletableFuture._run_with(executor, compute)
            except BaseException as error:
                dependent._complete_raw(_encode_throwable(_java_error(error)))
        self._on_complete(fire)
        return dependent

    def _value_stage(self, executor, function):
        def transform(source):
            if _failed(source):
                return _encode_throwable(source.error, source)
            return _wrap_value(function(_plain(source)))
        return self._stage(executor, transform)

    def _pick(self, executor):
        if executor:
            if executor[0] is None:
                raise _exc('java.lang.NullPointerException')
            return executor[0]
        return self.defaultExecutor()

    def thenApply(self, function):
        return self._value_stage(None, lambda value: _call(function, value, method='apply'))

    def thenApplyAsync(self, function, *executor):
        return self._value_stage(self._pick(executor), lambda value: _call(function, value, method='apply'))

    def thenAccept(self, action):
        return self._value_stage(None, lambda value: _consume(action, value, method='accept'))

    def thenAcceptAsync(self, action, *executor):
        return self._value_stage(self._pick(executor), lambda value: _consume(action, value, method='accept'))

    def thenRun(self, action):
        return self._value_stage(None, lambda value: _consume(action, method='run'))

    def thenRunAsync(self, action, *executor):
        return self._value_stage(self._pick(executor), lambda value: _consume(action, method='run'))

    def _both(self, other, executor, function):
        other = other.toCompletableFuture()
        dependent = self.newIncompleteFuture()
        remaining = [2]
        lock = threading.Lock()

        def arrived():
            with lock:
                remaining[0] -= 1
                ready = remaining[0] == 0
            if not ready:
                return
            first, second = self._result, other._result

            def compute():
                try:
                    for source in (first, second):
                        if _failed(source):
                            dependent._complete_raw(_encode_throwable(source.error, source))
                            return
                    dependent._complete_raw(_wrap_value(function(_plain(first), _plain(second))))
                except BaseException as error:
                    dependent._complete_raw(_encode_throwable(_java_error(error)))
            try:
                CompletableFuture._run_with(executor, compute)
            except BaseException as error:
                dependent._complete_raw(_encode_throwable(_java_error(error)))
        self._on_complete(arrived)
        other._on_complete(arrived)
        return dependent

    def thenCombine(self, other, function):
        return self._both(other, None, lambda a, b: _call(function, a, b, method='apply'))

    def thenCombineAsync(self, other, function, *executor):
        return self._both(other, self._pick(executor), lambda a, b: _call(function, a, b, method='apply'))

    def thenAcceptBoth(self, other, action):
        return self._both(other, None, lambda a, b: _consume(action, a, b, method='accept'))

    def thenAcceptBothAsync(self, other, action, *executor):
        return self._both(other, self._pick(executor), lambda a, b: _consume(action, a, b, method='accept'))

    def runAfterBoth(self, other, action):
        return self._both(other, None, lambda a, b: _consume(action, method='run'))

    def runAfterBothAsync(self, other, action, *executor):
        return self._both(other, self._pick(executor), lambda a, b: _consume(action, method='run'))

    def _either(self, other, executor, function):
        other = other.toCompletableFuture()
        dependent = self.newIncompleteFuture()
        fired = [False]
        lock = threading.Lock()

        def arrived(source_future):
            with lock:
                if fired[0]:
                    return
                fired[0] = True
            source = source_future._result

            def compute():
                try:
                    if _failed(source):
                        dependent._complete_raw(_encode_throwable(source.error, source))
                        return
                    dependent._complete_raw(_wrap_value(function(_plain(source))))
                except BaseException as error:
                    dependent._complete_raw(_encode_throwable(_java_error(error)))
            try:
                CompletableFuture._run_with(executor, compute)
            except BaseException as error:
                dependent._complete_raw(_encode_throwable(_java_error(error)))
        self._on_complete(lambda: arrived(self))
        other._on_complete(lambda: arrived(other))
        return dependent

    def applyToEither(self, other, function):
        return self._either(other, None, lambda value: _call(function, value, method='apply'))

    def applyToEitherAsync(self, other, function, *executor):
        return self._either(other, self._pick(executor), lambda value: _call(function, value, method='apply'))

    def acceptEither(self, other, action):
        return self._either(other, None, lambda value: _consume(action, value, method='accept'))

    def acceptEitherAsync(self, other, action, *executor):
        return self._either(other, self._pick(executor), lambda value: _consume(action, value, method='accept'))

    def runAfterEither(self, other, action):
        return self._either(other, None, lambda value: _consume(action, method='run'))

    def runAfterEitherAsync(self, other, action, *executor):
        return self._either(other, self._pick(executor), lambda value: _consume(action, method='run'))

    def _compose(self, executor, function, on_error=False):
        dependent = self.newIncompleteFuture()

        def fire():
            source = self._result

            def compute():
                try:
                    failed = _failed(source)
                    if failed != on_error:
                        dependent._complete_raw(_encode_relay(source))
                        return
                    stage = _call(function, source.error if failed else _plain(source), method='apply')
                    if stage is None:
                        raise _exc('java.lang.NullPointerException')
                    inner = stage.toCompletableFuture()
                    inner._on_complete(lambda: dependent._complete_raw(_encode_relay(inner._result)))
                except BaseException as error:
                    dependent._complete_raw(_encode_throwable(_java_error(error)))
            try:
                CompletableFuture._run_with(executor, compute)
            except BaseException as error:
                dependent._complete_raw(_encode_throwable(_java_error(error)))
        self._on_complete(fire)
        return dependent

    def thenCompose(self, function):
        return self._compose(None, function)

    def thenComposeAsync(self, function, *executor):
        return self._compose(self._pick(executor), function)

    def exceptionallyCompose(self, function):
        return self._compose(None, function, True)

    def exceptionallyComposeAsync(self, function, *executor):
        return self._compose(self._pick(executor), function, True)

    def _handle_stage(self, executor, function):
        def transform(source):
            failed = _failed(source)
            return _wrap_value(function(None if failed else _plain(source), source.error if failed else None))
        return self._stage(executor, transform)

    def handle(self, function):
        return self._handle_stage(None, lambda value, error: _call(function, value, error, method='apply'))

    def handleAsync(self, function, *executor):
        return self._handle_stage(self._pick(executor), lambda value, error: _call(function, value, error, method='apply'))

    def _when_stage(self, executor, action):
        def transform(source):
            failed = _failed(source)
            error = source.error if failed else None
            try:
                _call(action, None if failed else _plain(source), error, method='accept')
            except BaseException as thrown:
                if not failed:
                    raise
                if thrown is not error and isinstance(error, jvm.JavaException):
                    error.addSuppressed(_java_error(thrown))
            return _encode_relay(source)
        return self._stage(executor, transform)

    def whenComplete(self, action):
        return self._when_stage(None, action)

    def whenCompleteAsync(self, action, *executor):
        return self._when_stage(self._pick(executor), action)

    def _exceptionally_stage(self, executor, function):
        def transform(source):
            if not _failed(source):
                return source
            return _wrap_value(_call(function, source.error, method='apply'))
        return self._stage(executor, transform)

    def exceptionally(self, function):
        return self._exceptionally_stage(None, function)

    def exceptionallyAsync(self, function, *executor):
        return self._exceptionally_stage(self._pick(executor), function)

    def completeAsync(self, supplier, *executor):
        target = self

        def compute():
            try:
                target.complete(_call(supplier, method='get'))
            except BaseException as error:
                target._complete_raw(_encode_throwable(_java_error(error)))
        CompletableFuture._run_with(self._pick(executor), compute)
        return self

    def _timer(self, nanos, action):
        if self._result is None:
            timer = threading.Timer(max(0.0, nanos / 1e9), action)
            timer.daemon = True
            timer.start()
            self._on_complete(timer.cancel)
        return self

    def orTimeout(self, timeout, unit):
        return self._timer(unit.toNanos(timeout), lambda: self._complete_raw(_AltResult(TimeoutException())))

    def completeOnTimeout(self, value, timeout, unit):
        return self._timer(unit.toNanos(timeout), lambda: self.complete(value))

    @staticmethod
    def _async_start(pool, compute):
        if pool is None:
            raise _exc('java.lang.NullPointerException')
        CompletableFuture._run_with(pool, compute)

    @staticmethod
    def supplyAsync(supplier, *executor):
        result = CompletableFuture()

        def compute():
            try:
                result.complete(_call(supplier, method='get'))
            except BaseException as error:
                result._complete_raw(_encode_throwable(_java_error(error)))
        CompletableFuture._async_start(executor[0] if executor else CompletableFuture._async_pool(), compute)
        return result

    @staticmethod
    def runAsync(runnable, *executor):
        result = CompletableFuture()

        def compute():
            try:
                _call(runnable, method='run')
                result.complete(None)
            except BaseException as error:
                result._complete_raw(_encode_throwable(_java_error(error)))
        CompletableFuture._async_start(executor[0] if executor else CompletableFuture._async_pool(), compute)
        return result

    @staticmethod
    def completedFuture(value):
        result = CompletableFuture()
        result.complete(value)
        return result

    @staticmethod
    def completedStage(value):
        stage = _MinimalStage()
        stage._complete_raw(_wrap_value(value))
        return stage

    @staticmethod
    def failedFuture(error):
        if error is None:
            raise _exc('java.lang.NullPointerException')
        result = CompletableFuture()
        result.completeExceptionally(error)
        return result

    @staticmethod
    def failedStage(error):
        if error is None:
            raise _exc('java.lang.NullPointerException')
        stage = _MinimalStage()
        stage._complete_raw(_AltResult(error))
        return stage

    @staticmethod
    def _flatten(futures):
        if len(futures) == 1 and isinstance(futures[0], (list, tuple)):
            return tuple(futures[0])
        return futures

    @staticmethod
    def allOf(*futures):
        futures = CompletableFuture._flatten(futures)
        result = CompletableFuture()
        if not futures:
            result.complete(None)
            return result
        remaining = [len(futures)]
        lock = threading.Lock()

        def arrived():
            with lock:
                remaining[0] -= 1
                ready = remaining[0] == 0
            if not ready:
                return
            for future in futures:
                if _failed(future._result):
                    result._complete_raw(_encode_throwable(future._result.error, future._result))
                    return
            result.complete(None)
        for future in futures:
            future._on_complete(arrived)
        return result

    @staticmethod
    def anyOf(*futures):
        futures = CompletableFuture._flatten(futures)
        result = CompletableFuture()
        for future in futures:
            future._on_complete(lambda source=future: result._complete_raw(_encode_relay(source._result)))
        return result

    @staticmethod
    def delayedExecutor(delay, unit, *executor):
        return _DelayedExecutor(unit.toNanos(delay), executor[0] if executor else CompletableFuture._async_pool())

    def toString(self):
        result = self._result
        count = len(self._dependents)
        if result is None:
            status = '[Incomplete]' if count == 0 else '[Incomplete with %d dependents]' % count
        elif _failed(result):
            status = '[Completed exceptionally: %s]' % jcollections.jstr(result.error)
        else:
            status = '[Completed normally]'
        return '%s@%x%s' % (type(self).__javaclass__.getName(), self.hashCode(), status)


def _unsupported(self, *arguments):
    raise _exc('java.lang.UnsupportedOperationException')


class _MinimalStage(CompletableFuture):
    get = join = getNow = complete = completeExceptionally = cancel = isDone = isCancelled = isCompletedExceptionally = _unsupported
    obtrudeValue = obtrudeException = getNumberOfDependents = completeAsync = orTimeout = completeOnTimeout = _unsupported
    resultNow = exceptionNow = state = _unsupported

    def newIncompleteFuture(self):
        return _MinimalStage()

    def toCompletableFuture(self):
        result = CompletableFuture()
        self._on_complete(lambda: result._complete_raw(self._result))
        return result


jvm.bind(_MinimalStage, 'java.util.concurrent.CompletableFuture$MinimalStage')


class _DelayedExecutor(Executor):
    def __init__(self, nanos, executor):
        self._nanos = nanos
        self._executor = executor

    def execute(self, command):
        if command is None:
            raise _exc('java.lang.NullPointerException')
        context = scope.capture()
        timer = threading.Timer(max(0.0, self._nanos / 1e9), lambda: context.run(self._executor.execute, command))
        timer.daemon = True
        timer.start()


jvm.bind(_DelayedExecutor, 'java.util.concurrent.CompletableFuture$DelayedExecutor')


@java_class('java.util.concurrent.CountDownLatch')
class CountDownLatch(JavaObject):
    def __init__(self, count):
        if int(count) < 0:
            raise _exc('java.lang.IllegalArgumentException', 'count < 0')
        self._count = int(count)
        self._condition = threading.Condition(threading.Lock())

    def countDown(self):
        with self._condition:
            if self._count > 0:
                self._count -= 1
                if self._count == 0:
                    self._condition.notify_all()

    def getCount(self):
        return self._count

    def _await(self, *arguments):
        with self._condition:
            if arguments:
                return await_condition(self._condition, lambda: self._count == 0, arguments[1].toNanos(arguments[0]))
            await_condition(self._condition, lambda: self._count == 0)
            return None

    def toString(self):
        return '%s@%x[Count = %d]' % (type(self).__javaclass__.getName(), self.hashCode(), self._count)


setattr(CountDownLatch, 'await', CountDownLatch._await)


@java_class('java.util.concurrent.CyclicBarrier')
class CyclicBarrier(JavaObject):
    def __init__(self, parties, action=None):
        if int(parties) <= 0:
            raise _exc('java.lang.IllegalArgumentException')
        self._parties = int(parties)
        self._action = action
        self._condition = threading.Condition(threading.RLock())
        self._count = self._parties
        self._generation = [False]

    def _break(self):
        self._generation[0] = True
        self._count = self._parties
        self._condition.notify_all()

    def _next_generation(self):
        self._condition.notify_all()
        self._count = self._parties
        self._generation = [False]

    def _dowait(self, nanos):
        with self._condition:
            generation = self._generation
            if generation[0]:
                raise BrokenBarrierException()
            if java_lang.Thread.interrupted():
                self._break()
                raise java_lang.InterruptedException()
            self._count -= 1
            index = self._count
            if index == 0:
                ran = False
                try:
                    if self._action is not None:
                        _invoke_runnable(self._action)
                    ran = True
                    self._next_generation()
                    return 0
                finally:
                    if not ran:
                        self._break()
            try:
                arrived = await_condition(self._condition, lambda: generation is not self._generation or generation[0], nanos)
            except java_lang.InterruptedException:
                if generation is self._generation and not generation[0]:
                    self._break()
                raise
            if generation[0]:
                raise BrokenBarrierException()
            if generation is not self._generation:
                return index
            self._break()
            if not arrived:
                raise TimeoutException()
            return index

    def _await(self, *arguments):
        return self._dowait(arguments[1].toNanos(arguments[0]) if arguments else None)

    def getParties(self):
        return self._parties

    def isBroken(self):
        return self._generation[0]

    def reset(self):
        with self._condition:
            self._break()
            self._next_generation()

    def getNumberWaiting(self):
        with self._condition:
            return self._parties - self._count


setattr(CyclicBarrier, 'await', CyclicBarrier._await)


@java_class('java.util.concurrent.Semaphore')
class Semaphore(JavaObject):
    def __init__(self, permits, fair=False):
        self._permits = int(permits)
        self._fair = bool(fair)
        self._condition = threading.Condition(threading.Lock())
        self._waiting = 0

    def _acquire(self, count, nanos, interruptible):
        if count < 0:
            raise _exc('java.lang.IllegalArgumentException')
        with self._condition:
            self._waiting += 1
            try:
                acquired = await_condition(self._condition, lambda: self._permits >= count, nanos, interruptible)
            finally:
                self._waiting -= 1
            if acquired:
                self._permits -= count
            return acquired

    def acquire(self, permits=1):
        self._acquire(int(permits), None, True)

    def acquireUninterruptibly(self, permits=1):
        self._acquire(int(permits), None, False)

    def tryAcquire(self, *arguments):
        if len(arguments) <= 1:
            count = int(arguments[0]) if arguments else 1
            if count < 0:
                raise _exc('java.lang.IllegalArgumentException')
            with self._condition:
                if self._permits >= count:
                    self._permits -= count
                    return True
                return False
        if len(arguments) == 2:
            return self._acquire(1, arguments[1].toNanos(arguments[0]), True)
        return self._acquire(int(arguments[0]), arguments[2].toNanos(arguments[1]), True)

    def release(self, permits=1):
        if int(permits) < 0:
            raise _exc('java.lang.IllegalArgumentException')
        with self._condition:
            self._permits += int(permits)
            self._condition.notify_all()

    def availablePermits(self):
        return self._permits

    def drainPermits(self):
        with self._condition:
            drained = self._permits
            self._permits = 0
            return drained

    def reducePermits(self, reduction):
        if int(reduction) < 0:
            raise _exc('java.lang.IllegalArgumentException')
        with self._condition:
            self._permits -= int(reduction)

    def isFair(self):
        return self._fair

    def hasQueuedThreads(self):
        return self._waiting > 0

    def getQueueLength(self):
        return self._waiting

    def toString(self):
        return '%s@%x[Permits = %d]' % (type(self).__javaclass__.getName(), self.hashCode(), self._permits)


@java_class('java.util.concurrent.Exchanger')
class Exchanger(JavaObject):
    def __init__(self):
        self._condition = threading.Condition(threading.Lock())
        self._slot = None

    def exchange(self, value, *arguments):
        nanos = arguments[1].toNanos(arguments[0]) if arguments else None
        with self._condition:
            if self._slot is not None and self._slot[1] is None:
                slot = self._slot
                self._slot = None
                slot[1] = (value,)
                self._condition.notify_all()
                return slot[0]
            slot = [value, None]
            self._slot = slot
            try:
                arrived = await_condition(self._condition, lambda: slot[1] is not None, nanos)
            except java_lang.InterruptedException:
                if self._slot is slot:
                    self._slot = None
                raise
            if not arrived:
                if self._slot is slot:
                    self._slot = None
                raise TimeoutException()
            return slot[1][0]


@java_class('java.util.concurrent.Phaser')
class Phaser(JavaObject):
    def __init__(self, *arguments):
        parent = None
        parties = 0
        for argument in arguments:
            if isinstance(argument, Phaser):
                parent = argument
            elif argument is not None:
                parties = int(argument)
        if parties < 0:
            raise _exc('java.lang.IllegalArgumentException')
        self._parent = parent
        self._parties = parties
        self._arrived = 0
        self._phase = 0
        self._terminated = False
        self._condition = threading.Condition(threading.RLock())

    def _terminated_phase(self):
        return self._phase - 0x80000000

    def _advance_if_ready(self):
        if self._arrived >= self._parties:
            self._arrived = 0
            if self.onAdvance(self._phase, self._parties):
                self._terminated = True
            self._phase = (self._phase + 1) & 0x7fffffff
            self._condition.notify_all()

    def register(self):
        return self.bulkRegister(1)

    def bulkRegister(self, parties):
        count = int(parties)
        if count < 0:
            raise _exc('java.lang.IllegalArgumentException')
        with self._condition:
            if self._terminated:
                return self._terminated_phase()
            self._parties += count
            return self._phase

    def arrive(self):
        with self._condition:
            phase = self._phase
            if self._terminated:
                return self._terminated_phase()
            self._arrived += 1
            self._advance_if_ready()
            return phase

    def arriveAndDeregister(self):
        with self._condition:
            phase = self._phase
            if self._parties <= 0:
                raise _exc('java.lang.IllegalStateException')
            self._parties -= 1
            self._advance_if_ready()
            return phase

    def arriveAndAwaitAdvance(self):
        with self._condition:
            phase = self.arrive()
            if phase < 0:
                return phase
            await_condition(self._condition, lambda: self._phase != phase or self._terminated, None, False)
            return self._terminated_phase() if self._terminated else self._phase

    def awaitAdvance(self, phase):
        with self._condition:
            if phase < 0 or self._phase != phase:
                return self._phase
            await_condition(self._condition, lambda: self._phase != phase or self._terminated, None, False)
            return self._phase

    def awaitAdvanceInterruptibly(self, phase, *arguments):
        with self._condition:
            if phase < 0 or self._phase != phase:
                return self._phase
            nanos = arguments[1].toNanos(arguments[0]) if arguments else None
            if not await_condition(self._condition, lambda: self._phase != phase or self._terminated, nanos):
                raise TimeoutException()
            return self._phase

    def forceTermination(self):
        with self._condition:
            self._terminated = True
            self._condition.notify_all()

    def getPhase(self):
        return self._terminated_phase() if self._terminated else self._phase

    def getRegisteredParties(self):
        return self._parties

    def getArrivedParties(self):
        return self._arrived

    def getUnarrivedParties(self):
        return self._parties - self._arrived

    def getParent(self):
        return self._parent

    def getRoot(self):
        root = self
        while root._parent is not None:
            root = root._parent
        return root

    def isTerminated(self):
        return self._terminated

    def onAdvance(self, phase, registered):
        return registered == 0


def _release_plugin_executors(record):
    with _executors_lock:
        executors = tuple(_executors)
    for executor in executors:
        try:
            if lifecycle.belongs(executor._owner_token, record):
                removed = executor.shutdownNow()
            else:
                with executor._lock:
                    pending = [entry[0] for entry in executor._contexts.values()
                               if lifecycle.belongs(entry[2], record)]
                removed = [task for task in pending if executor.remove(task)]
            for task in removed:
                if isinstance(task, Future):
                    task.cancel(False)
        except BaseException:
            record.logger.exception('Releasing plugin executor failed')


lifecycle.on_release(_release_plugin_executors)
