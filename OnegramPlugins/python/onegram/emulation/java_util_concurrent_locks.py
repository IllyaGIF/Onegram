import threading
import time
import weakref

from onegram import jcollections, jthreads, jvm
from onegram.emulation import java_lang
from onegram.emulation.java_util_concurrent import await_condition
from onegram.jvm import JavaObject, java_class, java_interface


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _me():
    return threading.get_ident()


@java_interface('java.util.concurrent.locks.Lock')
class Lock(JavaObject):
    pass


@java_interface('java.util.concurrent.locks.ReadWriteLock')
class ReadWriteLock(JavaObject):
    pass


@java_interface('java.util.concurrent.locks.Condition')
class Condition(JavaObject):
    pass


class _ConditionObject(Condition):
    def __init__(self, owner):
        self._owner = owner
        self._waiters = []

    def _check(self):
        if not self._owner._held_by_current():
            raise _exc('java.lang.IllegalMonitorStateException')

    def _wait(self, nanos, interruptible, deadline_ms=None):
        self._check()
        owner = self._owner
        sync = owner._sync
        waiter = [False]
        with sync:
            self._waiters.append(waiter)
            holds = owner._release_all()
            interrupted = None
            signaled = False
            try:
                signaled = await_condition(sync, lambda: waiter[0], nanos, interruptible)
            except java_lang.InterruptedException as error:
                interrupted = error
            finally:
                if waiter in self._waiters:
                    self._waiters.remove(waiter)
                owner._reacquire(holds)
            if interrupted is not None:
                raise interrupted
            return signaled

    def _await(self, *arguments):
        if not arguments:
            self._wait(None, True)
            return None
        timeout, unit = arguments
        return self._wait(unit.toNanos(timeout), True)

    def awaitNanos(self, nanos):
        start = time.monotonic_ns()
        self._wait(int(nanos), True)
        return int(nanos) - (time.monotonic_ns() - start)

    def awaitUninterruptibly(self):
        self._wait(None, False)

    def awaitUntil(self, deadline):
        remaining = deadline.getTime() - int(time.time() * 1000)
        if remaining <= 0:
            self._check()
            return False
        return self._wait(remaining * 1000000, True)

    def signal(self):
        self._check()
        with self._owner._sync:
            if self._waiters:
                self._waiters.pop(0)[0] = True
                self._owner._sync.notify_all()

    def signalAll(self):
        self._check()
        with self._owner._sync:
            for waiter in self._waiters:
                waiter[0] = True
            self._waiters = []
            self._owner._sync.notify_all()


setattr(_ConditionObject, 'await', _ConditionObject._await)
jvm.bind(_ConditionObject, 'java.util.concurrent.locks.AbstractQueuedSynchronizer$ConditionObject')


@java_class('java.util.concurrent.locks.ReentrantLock')
class ReentrantLock(Lock):
    def __init__(self, fair=False):
        self._fair = bool(fair)
        self._sync = threading.Condition(threading.Lock())
        self._owner_ident = None
        self._holds = 0
        self._queued = 0
        self._conditions = weakref.WeakSet()

    def _held_by_current(self):
        return self._owner_ident == _me()

    def _release_all(self):
        holds = self._holds
        self._holds = 0
        self._owner_ident = None
        self._sync.notify_all()
        return holds

    def _reacquire(self, holds):
        while self._owner_ident is not None:
            self._sync.wait(1.0)
        self._owner_ident = _me()
        self._holds = holds

    def _acquire(self, nanos, interruptible, blocking=True):
        me = _me()
        with self._sync:
            if self._owner_ident == me:
                if self._holds == 0x7fffffff:
                    raise _exc('java.lang.Error', 'Maximum lock count exceeded')
                self._holds += 1
                return True
            if self._owner_ident is None:
                self._owner_ident = me
                self._holds = 1
                return True
            if not blocking:
                return False
            self._queued += 1
            try:
                acquired = await_condition(self._sync, lambda: self._owner_ident is None, nanos, interruptible)
            finally:
                self._queued -= 1
            if not acquired:
                return False
            self._owner_ident = me
            self._holds = 1
            return True

    def lock(self):
        self._acquire(None, False)

    def lockInterruptibly(self):
        self._acquire(None, True)

    def tryLock(self, *arguments):
        if not arguments:
            return self._acquire(None, False, False)
        timeout, unit = arguments
        return self._acquire(unit.toNanos(timeout), True)

    def unlock(self):
        with self._sync:
            if self._owner_ident != _me():
                raise _exc('java.lang.IllegalMonitorStateException')
            self._holds -= 1
            if self._holds == 0:
                self._owner_ident = None
                self._sync.notify_all()

    def newCondition(self):
        condition = _ConditionObject(self)
        self._conditions.add(condition)
        return condition

    def getHoldCount(self):
        return self._holds if self._held_by_current() else 0

    def isHeldByCurrentThread(self):
        return self._held_by_current()

    def isLocked(self):
        return self._owner_ident is not None

    def isFair(self):
        return self._fair

    def getOwner(self):
        ident = self._owner_ident
        if ident is None:
            return None
        for native in threading.enumerate():
            if native.ident == ident:
                return java_lang.Thread._for(native)
        return None

    def hasQueuedThreads(self):
        return self._queued > 0

    def hasQueuedThread(self, thread):
        return self._queued > 0 and thread.isAlive()

    def getQueueLength(self):
        return self._queued

    def hasWaiters(self, condition):
        self._check_condition(condition)
        return bool(condition._waiters)

    def getWaitQueueLength(self, condition):
        self._check_condition(condition)
        return len(condition._waiters)

    def _check_condition(self, condition):
        if condition is None:
            raise _exc('java.lang.NullPointerException')
        if not isinstance(condition, _ConditionObject) or condition._owner is not self:
            raise _exc('java.lang.IllegalArgumentException', 'not owner')
        if not self._held_by_current():
            raise _exc('java.lang.IllegalMonitorStateException')

    def toString(self):
        owner = self.getOwner()
        state = '[Unlocked]' if owner is None else '[Locked by thread %s]' % owner.getName()
        return '%s@%x%s' % (type(self).__javaclass__.getName(), self.hashCode(), state)


class _ReadWriteSync(object):
    def __init__(self, fair):
        self.fair = fair
        self.sync = threading.Condition(threading.Lock())
        self.writer = None
        self.write_holds = 0
        self.readers = {}
        self.queued_writers = 0
        self.queued_readers = 0

    def read_count(self):
        return sum(self.readers.values())


@java_class('java.util.concurrent.locks.ReentrantReadWriteLock$ReadLock')
class ReadLock(Lock):
    def __init__(self, state):
        self._state = state

    def _acquire(self, nanos, interruptible, blocking=True):
        state = self._state
        me = _me()
        with state.sync:
            def available():
                return state.writer is None or state.writer == me
            if not available():
                if not blocking:
                    return False
                state.queued_readers += 1
                try:
                    if not await_condition(state.sync, available, nanos, interruptible):
                        return False
                finally:
                    state.queued_readers -= 1
            state.readers[me] = state.readers.get(me, 0) + 1
            return True

    def lock(self):
        self._acquire(None, False)

    def lockInterruptibly(self):
        self._acquire(None, True)

    def tryLock(self, *arguments):
        if not arguments:
            return self._acquire(None, False, False)
        return self._acquire(arguments[1].toNanos(arguments[0]), True)

    def unlock(self):
        state = self._state
        me = _me()
        with state.sync:
            count = state.readers.get(me, 0)
            if count <= 0:
                raise _exc('java.lang.IllegalMonitorStateException', 'attempt to unlock read lock, not locked by current thread')
            if count == 1:
                del state.readers[me]
            else:
                state.readers[me] = count - 1
            state.sync.notify_all()

    def newCondition(self):
        raise _exc('java.lang.UnsupportedOperationException')

    def toString(self):
        return '%s@%x[Read locks = %d]' % (type(self).__javaclass__.getName(), self.hashCode(), self._state.read_count())


@java_class('java.util.concurrent.locks.ReentrantReadWriteLock$WriteLock')
class WriteLock(Lock):
    def __init__(self, state):
        self._state = state

    def _held_by_current(self):
        return self._state.writer == _me()

    def _release_all(self):
        state = self._state
        holds = state.write_holds
        state.write_holds = 0
        state.writer = None
        state.sync.notify_all()
        return holds

    def _reacquire(self, holds):
        state = self._state
        me = _me()
        while state.writer is not None or any(ident != me for ident in state.readers):
            state.sync.wait(1.0)
        state.writer = me
        state.write_holds = holds

    @property
    def _sync(self):
        return self._state.sync

    def _acquire(self, nanos, interruptible, blocking=True):
        state = self._state
        me = _me()
        with state.sync:
            if state.writer == me:
                state.write_holds += 1
                return True

            def available():
                return state.writer is None and not state.readers
            if not available():
                if not blocking:
                    return False
                state.queued_writers += 1
                try:
                    if not await_condition(state.sync, available, nanos, interruptible):
                        return False
                finally:
                    state.queued_writers -= 1
            state.writer = me
            state.write_holds = 1
            return True

    def lock(self):
        self._acquire(None, False)

    def lockInterruptibly(self):
        self._acquire(None, True)

    def tryLock(self, *arguments):
        if not arguments:
            return self._acquire(None, False, False)
        return self._acquire(arguments[1].toNanos(arguments[0]), True)

    def unlock(self):
        state = self._state
        with state.sync:
            if state.writer != _me():
                raise _exc('java.lang.IllegalMonitorStateException')
            state.write_holds -= 1
            if state.write_holds == 0:
                state.writer = None
            state.sync.notify_all()

    def newCondition(self):
        return _ConditionObject(self)

    def isHeldByCurrentThread(self):
        return self._held_by_current()

    def getHoldCount(self):
        return self._state.write_holds if self._held_by_current() else 0

    def toString(self):
        state = '[Unlocked]' if self._state.writer is None else '[Locked by thread %s]' % _thread_name(self._state.writer)
        return '%s@%x%s' % (type(self).__javaclass__.getName(), self.hashCode(), state)


def _thread_name(ident):
    for native in threading.enumerate():
        if native.ident == ident:
            return java_lang.Thread._for(native).getName()
    return str(ident)


@java_class('java.util.concurrent.locks.ReentrantReadWriteLock')
class ReentrantReadWriteLock(ReadWriteLock):
    ReadLock = ReadLock
    WriteLock = WriteLock

    def __init__(self, fair=False):
        self._state = _ReadWriteSync(bool(fair))
        self._read = ReadLock(self._state)
        self._write = WriteLock(self._state)

    def readLock(self):
        return self._read

    def writeLock(self):
        return self._write

    def isFair(self):
        return self._state.fair

    def getReadLockCount(self):
        return self._state.read_count()

    def isWriteLocked(self):
        return self._state.writer is not None

    def isWriteLockedByCurrentThread(self):
        return self._state.writer == _me()

    def getWriteHoldCount(self):
        return self._state.write_holds if self._state.writer == _me() else 0

    def getReadHoldCount(self):
        return self._state.readers.get(_me(), 0)

    def hasQueuedThreads(self):
        return self._state.queued_readers + self._state.queued_writers > 0

    def getQueueLength(self):
        return self._state.queued_readers + self._state.queued_writers

    def toString(self):
        state = self._state
        return '%s@%x[Write locks = %d, Read locks = %d]' % (type(self).__javaclass__.getName(), self.hashCode(), state.write_holds,
                                                             state.read_count())


@java_class('java.util.concurrent.locks.StampedLock')
class StampedLock(JavaObject):
    _WRITE = 1 << 7

    def __init__(self):
        self._sync = threading.Condition(threading.Lock())
        self._version = 256
        self._readers = 0
        self._writing = False

    def _write_stamp(self):
        return self._version | StampedLock._WRITE

    def writeLock(self):
        with self._sync:
            await_condition(self._sync, lambda: not self._writing and self._readers == 0, None, False)
            self._writing = True
            self._version += 256
            return self._write_stamp()

    def tryWriteLock(self, *arguments):
        with self._sync:
            if arguments:
                if not await_condition(self._sync, lambda: not self._writing and self._readers == 0, arguments[1].toNanos(arguments[0])):
                    return 0
            elif self._writing or self._readers:
                return 0
            self._writing = True
            self._version += 256
            return self._write_stamp()

    def writeLockInterruptibly(self):
        with self._sync:
            await_condition(self._sync, lambda: not self._writing and self._readers == 0)
            self._writing = True
            self._version += 256
            return self._write_stamp()

    def readLock(self):
        with self._sync:
            await_condition(self._sync, lambda: not self._writing, None, False)
            self._readers += 1
            return self._version + self._readers

    def tryReadLock(self, *arguments):
        with self._sync:
            if arguments:
                if not await_condition(self._sync, lambda: not self._writing, arguments[1].toNanos(arguments[0])):
                    return 0
            elif self._writing:
                return 0
            self._readers += 1
            return self._version + self._readers

    def readLockInterruptibly(self):
        with self._sync:
            await_condition(self._sync, lambda: not self._writing)
            self._readers += 1
            return self._version + self._readers

    def tryOptimisticRead(self):
        with self._sync:
            return 0 if self._writing else self._version

    def validate(self, stamp):
        stamp = int(stamp)
        with self._sync:
            if stamp == 0:
                return False
            if stamp & StampedLock._WRITE:
                return self._writing and (stamp & ~0xff) == self._version
            return (stamp & ~0xff) == self._version

    def unlockWrite(self, stamp):
        with self._sync:
            if not self._writing or (int(stamp) & ~0xff) != self._version:
                raise _exc('java.lang.IllegalMonitorStateException')
            self._writing = False
            self._version += 256
            self._sync.notify_all()

    def unlockRead(self, stamp):
        with self._sync:
            if self._readers <= 0 or (int(stamp) & ~0xff) != self._version:
                raise _exc('java.lang.IllegalMonitorStateException')
            self._readers -= 1
            self._sync.notify_all()

    def unlock(self, stamp):
        if int(stamp) & StampedLock._WRITE:
            self.unlockWrite(stamp)
        else:
            self.unlockRead(stamp)

    def tryConvertToWriteLock(self, stamp):
        stamp = int(stamp)
        with self._sync:
            if stamp & StampedLock._WRITE:
                return stamp if self._writing and (stamp & ~0xff) == self._version else 0
            if (stamp & ~0xff) != self._version:
                return 0
            if stamp & 0xff:
                if self._readers == 1:
                    self._readers = 0
                    self._writing = True
                    self._version += 256
                    return self._write_stamp()
                return 0
            if not self._writing and self._readers == 0:
                self._writing = True
                self._version += 256
                return self._write_stamp()
            return 0

    def tryConvertToReadLock(self, stamp):
        stamp = int(stamp)
        with self._sync:
            if stamp & StampedLock._WRITE:
                if not self._writing or (stamp & ~0xff) != self._version:
                    return 0
                self._writing = False
                self._version += 256
                self._readers += 1
                self._sync.notify_all()
                return self._version + self._readers
            if (stamp & ~0xff) != self._version:
                return 0
            if stamp & 0xff:
                return stamp
            if self._writing:
                return 0
            self._readers += 1
            return self._version + self._readers

    def tryConvertToOptimisticRead(self, stamp):
        stamp = int(stamp)
        with self._sync:
            if (stamp & ~0xff) != self._version:
                return 0
            if stamp & StampedLock._WRITE:
                self._writing = False
                self._version += 256
                self._sync.notify_all()
                return self._version
            if stamp & 0xff:
                self._readers -= 1
                self._sync.notify_all()
            return self._version

    def tryUnlockWrite(self):
        with self._sync:
            if not self._writing:
                return False
            self._writing = False
            self._version += 256
            self._sync.notify_all()
            return True

    def tryUnlockRead(self):
        with self._sync:
            if self._readers <= 0:
                return False
            self._readers -= 1
            self._sync.notify_all()
            return True

    def isWriteLocked(self):
        return self._writing

    def isReadLocked(self):
        return self._readers > 0

    def getReadLockCount(self):
        return self._readers

    @staticmethod
    def isWriteLockStamp(stamp):
        return bool(int(stamp) & StampedLock._WRITE)

    @staticmethod
    def isReadLockStamp(stamp):
        return bool(int(stamp) & 0x7f)

    @staticmethod
    def isOptimisticReadStamp(stamp):
        return int(stamp) != 0 and not int(stamp) & 0xff

    @staticmethod
    def isLockStamp(stamp):
        return bool(int(stamp) & 0xff)

    def asReadLock(self):
        return _StampedView(self, False)

    def asWriteLock(self):
        return _StampedView(self, True)

    def asReadWriteLock(self):
        lock = self

        class _View(ReadWriteLock):
            def readLock(inner):
                return lock.asReadLock()

            def writeLock(inner):
                return lock.asWriteLock()
        return _View()

    def toString(self):
        state = 'Write-locked' if self._writing else ('Read-locks:%d' % self._readers if self._readers else 'Unlocked')
        return '%s@%x[%s]' % (type(self).__javaclass__.getName(), self.hashCode(), state)


class _StampedView(Lock):
    def __init__(self, lock, write):
        self._lock = lock
        self._write = write

    def lock(self):
        if self._write:
            self._lock.writeLock()
        else:
            self._lock.readLock()

    def lockInterruptibly(self):
        if self._write:
            self._lock.writeLockInterruptibly()
        else:
            self._lock.readLockInterruptibly()

    def tryLock(self, *arguments):
        stamp = self._lock.tryWriteLock(*arguments) if self._write else self._lock.tryReadLock(*arguments)
        return stamp != 0

    def unlock(self):
        if self._write:
            if not self._lock.tryUnlockWrite():
                raise _exc('java.lang.IllegalMonitorStateException')
        elif not self._lock.tryUnlockRead():
            raise _exc('java.lang.IllegalMonitorStateException')

    def newCondition(self):
        raise _exc('java.lang.UnsupportedOperationException')


jvm.bind(_StampedView, 'java.util.concurrent.locks.StampedLock$ReadLockView')


class _Permit(object):
    def __init__(self):
        self.available = False
        self.condition = threading.Condition(threading.Lock())


_permits = weakref.WeakKeyDictionary()
_permits_lock = threading.Lock()
_blockers = weakref.WeakKeyDictionary()


def _permit(native):
    with _permits_lock:
        permit = _permits.get(native)
        if permit is None:
            permit = _Permit()
            _permits[native] = permit
        return permit


@java_class('java.util.concurrent.locks.LockSupport')
class LockSupport(JavaObject):
    @staticmethod
    def unpark(thread):
        if thread is None or thread._native is None:
            return
        permit = _permit(thread._native)
        with permit.condition:
            permit.available = True
            permit.condition.notify_all()

    @staticmethod
    def _park(nanos, blocker=None):
        native = threading.current_thread()
        permit = _permit(native)
        state = jthreads.state(native)
        if blocker is not None:
            _blockers[native] = blocker
        try:
            with permit.condition:
                if permit.available:
                    permit.available = False
                    return
                with state.wake:
                    if state.interrupted:
                        return
                    state.blocker = permit.condition
                try:
                    deadline = None if nanos is None else time.monotonic() + max(0, nanos) / 1e9
                    while not permit.available and not state.interrupted:
                        remaining = None if deadline is None else deadline - time.monotonic()
                        if remaining is not None and remaining <= 0:
                            break
                        permit.condition.wait(remaining if remaining is not None else 1.0)
                    permit.available = False
                finally:
                    with state.wake:
                        state.blocker = None
        finally:
            _blockers.pop(native, None)

    @staticmethod
    def park(blocker=None):
        LockSupport._park(None, blocker)

    @staticmethod
    def parkNanos(*arguments):
        if len(arguments) == 2:
            blocker, nanos = arguments
        else:
            blocker, nanos = None, arguments[0]
        if int(nanos) > 0:
            LockSupport._park(int(nanos), blocker)

    @staticmethod
    def parkUntil(*arguments):
        if len(arguments) == 2:
            blocker, deadline = arguments
        else:
            blocker, deadline = None, arguments[0]
        remaining = int(deadline) - int(time.time() * 1000)
        if remaining > 0:
            LockSupport._park(remaining * 1000000, blocker)

    @staticmethod
    def getBlocker(thread):
        if thread is None or thread._native is None:
            return None
        return _blockers.get(thread._native)

    @staticmethod
    def setCurrentBlocker(blocker):
        native = threading.current_thread()
        if blocker is None:
            _blockers.pop(native, None)
        else:
            _blockers[native] = blocker
