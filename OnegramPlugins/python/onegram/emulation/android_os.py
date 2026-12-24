import bisect
import contextlib
import ctypes
import ctypes.util
import itertools
import os
import selectors
import struct
import sys
import threading
import time
import weakref

from onegram import host, jcollections, jthreads, jvm, lifecycle, scope, sink
from onegram.emulation import java_lang
from onegram.emulation.android_util_misc import AndroidRuntimeException
from onegram.emulation.java_lang_core import Cloneable
from onegram.jvm import JavaObject, java_class, java_interface, signature

_APPLICATION_UID = 501
_PER_USER_RANGE = 100000
_LINUX = host.LINUX
_INT_MAX = 0x7fffffff
_LONG_MAX = 0x7fffffffffffffff


def _exception(name, text=None):
    return jvm.require_class(name)._python_class(text)


def _dex():
    from onegram.dex import runtime
    return runtime


def _core():
    from onegram.emulation import java_lang_core
    return java_lang_core


def _log():
    return jvm.python_class('android.util.Log')


def _parcels():
    from onegram.emulation import android_os_parcel
    return android_os_parcel


def _identity_hash(value):
    return _core().System.identityHashCode(value)


def _device():
    from onegram.native import native_views
    info = {'model': 'iPhone', 'system': '0', 'machine': 'iPhone'}
    if native_views.available():
        from onegram import objc
        device = objc.ObjCClass('UIDevice').currentDevice()
        info['model'] = objc.to_python(device.model) or 'iPhone'
        info['system'] = objc.to_python(device.systemVersion) or '0'
    try:
        info['machine'] = os.uname().machine
    except Exception:
        pass
    return info


def _strings(values):
    return jvm.array_type('java.lang.String')(list(values))


@java_class('android.os.FileUtils')
class FileUtils(JavaObject):
    @staticmethod
    @signature('java.io.InputStream', 'java.io.OutputStream', returns='long')
    def copy(source, destination):
        if source is None or destination is None:
            raise java_lang.NullPointerException('source and destination must not be null')
        buffer = bytearray(32768)
        transferred = 0
        while True:
            length = source.read(buffer, 0, len(buffer))
            if length == -1:
                return transferred
            if length == 0:
                continue
            destination.write(buffer, 0, length)
            transferred += length


_held_wake_locks = []
_held_wake_locks_guard = threading.Lock()


def _release_wake_locks(record):
    with _held_wake_locks_guard:
        abandoned = [lock for lock in _held_wake_locks if lifecycle.belongs(lock._token, record)]
    for lock in abandoned:
        lock._abandon()


lifecycle.on_release(_release_wake_locks)


@java_class('android.os.PowerManager')
class PowerManager(JavaObject):
    PARTIAL_WAKE_LOCK = 1
    SCREEN_DIM_WAKE_LOCK = 6
    SCREEN_BRIGHT_WAKE_LOCK = 10
    FULL_WAKE_LOCK = 26
    ACQUIRE_CAUSES_WAKEUP = 0x10000000
    ON_AFTER_RELEASE = 0x20000000

    @java_class('android.os.PowerManager$WakeLock')
    class WakeLock(JavaObject):
        def __init__(self, level):
            self._keeps_screen = level != PowerManager.PARTIAL_WAKE_LOCK
            self._guard = threading.Lock()
            self._reference_counted = True
            self._count = 0
            self._held = False
            self._generation = 0
            self._token = lifecycle.capture()

        def _abandon(self):
            with self._guard:
                self._count = 0
                self._set_held(False)

        def _set_held(self, held):
            if held == self._held:
                return
            self._held = held
            with _held_wake_locks_guard:
                if held:
                    _held_wake_locks.append(self)
                else:
                    _held_wake_locks[:] = [lock for lock in _held_wake_locks if lock is not self]
            if not held:
                self._generation += 1
            if self._keeps_screen:
                from onegram.native import native_views
                if native_views.available():
                    native_views.keep_screen_on(held)

        def acquire(self, timeout=None):
            from onegram.native import native_views
            with self._guard:
                self._count = self._count + 1 if self._reference_counted else 1
                self._set_held(True)
                generation = self._generation
            if timeout is not None:
                native_views.post(lambda: self._expire(generation), max(0, int(timeout)) / 1000.0)

        def _expire(self, generation):
            with self._guard:
                if generation != self._generation or not self._held:
                    return
                self._count -= 1
                if self._count <= 0:
                    self._count = 0
                    self._set_held(False)

        def release(self, flags=0):
            with self._guard:
                if self._count <= 0:
                    if self._reference_counted:
                        raise java_lang.RuntimeException('WakeLock under-locked')
                    return
                self._count -= 1
                if self._count == 0:
                    self._set_held(False)

        def isHeld(self):
            with self._guard:
                return self._held

        def setReferenceCounted(self, value):
            with self._guard:
                self._reference_counted = bool(value)

    @signature('int', 'java.lang.String', returns='android.os.PowerManager$WakeLock')
    def newWakeLock(self, flags, tag):
        level = int(flags) & 0xffff
        if level not in (PowerManager.PARTIAL_WAKE_LOCK, PowerManager.SCREEN_DIM_WAKE_LOCK,
                         PowerManager.SCREEN_BRIGHT_WAKE_LOCK, PowerManager.FULL_WAKE_LOCK):
            raise java_lang.IllegalArgumentException('Must specify a valid wake lock level.')
        if tag is None:
            raise java_lang.IllegalArgumentException('The tag must not be null.')
        return PowerManager.WakeLock(level)

    @signature('int', returns='boolean')
    def isWakeLockLevelSupported(self, level):
        return int(level) in (PowerManager.PARTIAL_WAKE_LOCK, PowerManager.SCREEN_DIM_WAKE_LOCK,
                              PowerManager.SCREEN_BRIGHT_WAKE_LOCK, PowerManager.FULL_WAKE_LOCK)


@java_class('android.os.Trace')
class Trace(JavaObject):
    @staticmethod
    @signature('java.lang.String', returns='void')
    def beginSection(name):
        return None

    @staticmethod
    @signature(returns='void')
    def endSection():
        return None

    @staticmethod
    @signature(returns='boolean')
    def isEnabled():
        return False

    @staticmethod
    @signature('java.lang.String', 'int', returns='void')
    def beginAsyncSection(name, cookie):
        return None

    @staticmethod
    @signature('java.lang.String', 'int', returns='void')
    def endAsyncSection(name, cookie):
        return None

    @staticmethod
    @signature('java.lang.String', 'long', returns='void')
    def setCounter(name, value):
        return None


@java_class('android.os.BadParcelableException')
class BadParcelableException(AndroidRuntimeException):
    java_name = 'android.os.BadParcelableException'


@java_class('android.os.BadTypeParcelableException')
class BadTypeParcelableException(BadParcelableException):
    java_name = 'android.os.BadTypeParcelableException'


@java_class('android.os.ParcelFormatException')
class ParcelFormatException(java_lang.RuntimeException):
    java_name = 'android.os.ParcelFormatException'


@java_class('android.os.OperationCanceledException')
class OperationCanceledException(java_lang.RuntimeException):
    java_name = 'android.os.OperationCanceledException'

    def __init__(self, message=None):
        java_lang.RuntimeException.__init__(self, message if message is not None else 'The operation has been canceled.')


@java_class('android.os.ServiceSpecificException')
class ServiceSpecificException(java_lang.RuntimeException):
    java_name = 'android.os.ServiceSpecificException'

    def __init__(self, error_code, *message):
        java_lang.RuntimeException.__init__(self, *message)
        self.errorCode = int(error_code)

    def toString(self):
        return java_lang.RuntimeException.toString(self) + ' (code ' + str(self.errorCode) + ')'


@java_class('android.os.Build')
class Build(JavaObject):
    @java_class('android.os.Build$VERSION')
    class VERSION(JavaObject):
        BASE_OS = ''
        CODENAME = 'REL'
        INCREMENTAL = '1'
        MEDIA_PERFORMANCE_CLASS = 0
        PREVIEW_SDK_INT = 0
        RELEASE = '15'
        RELEASE_OR_CODENAME = RELEASE if CODENAME == 'REL' else CODENAME
        RELEASE_OR_PREVIEW_DISPLAY = RELEASE
        SDK_INT = 35
        SDK = str(SDK_INT)
        SECURITY_PATCH = ''

    @java_class('android.os.Build$VERSION_CODES')
    class VERSION_CODES(JavaObject):
        CUR_DEVELOPMENT = 10000
        BASE = 1
        BASE_1_1 = 2
        CUPCAKE = 3
        DONUT = 4
        ECLAIR = 5
        ECLAIR_0_1 = 6
        ECLAIR_MR1 = 7
        FROYO = 8
        GINGERBREAD = 9
        GINGERBREAD_MR1 = 10
        HONEYCOMB = 11
        HONEYCOMB_MR1 = 12
        HONEYCOMB_MR2 = 13
        ICE_CREAM_SANDWICH = 14
        ICE_CREAM_SANDWICH_MR1 = 15
        JELLY_BEAN = 16
        JELLY_BEAN_MR1 = 17
        JELLY_BEAN_MR2 = 18
        KITKAT = 19
        KITKAT_WATCH = 20
        L = 21
        LOLLIPOP = 21
        LOLLIPOP_MR1 = 22
        M = 23
        N = 24
        N_MR1 = 25
        O = 26
        O_MR1 = 27
        P = 28
        Q = 29
        R = 30
        S = 31
        S_V2 = 32
        TIRAMISU = 33
        UPSIDE_DOWN_CAKE = 34
        VANILLA_ICE_CREAM = 35

    @java_class('android.os.Build$Partition')
    class Partition(JavaObject):
        PARTITION_NAME_SYSTEM = 'system'

        def __init__(self, name, fingerprint, time_ms):
            self._name = name
            self._fingerprint = fingerprint
            self._time = int(time_ms)

        def getName(self):
            return self._name

        def getFingerprint(self):
            return self._fingerprint

        def getBuildTimeMillis(self):
            return self._time

        def equals(self, other):
            return isinstance(other, Build.Partition) and self._name == other._name and self._fingerprint == other._fingerprint and self._time == other._time

        def hashCode(self):
            result = 1
            for item in (self._name, self._fingerprint, self._time):
                result = jcollections._int32(31 * result + jcollections.jhash(item))
            return result

    UNKNOWN = 'unknown'
    MANUFACTURER = 'Apple'
    BRAND = 'Apple'
    MODEL = 'iPhone'
    DEVICE = 'iPhone'
    PRODUCT = 'iPhone'
    HARDWARE = 'apple'
    BOARD = 'apple'
    DISPLAY = 'iOS'
    FINGERPRINT = 'Apple/iPhone'
    TAGS = 'release-keys'
    TYPE = 'user'
    USER = 'mobile'
    HOST = 'localhost'
    ID = 'iOS'
    BOOTLOADER = UNKNOWN
    RADIO = UNKNOWN
    SKU = UNKNOWN
    ODM_SKU = UNKNOWN
    SOC_MANUFACTURER = 'Apple'
    SOC_MODEL = UNKNOWN
    SUPPORTED_ABIS = None
    SUPPORTED_32_BIT_ABIS = None
    SUPPORTED_64_BIT_ABIS = None
    CPU_ABI = 'arm64-v8a'
    CPU_ABI2 = ''
    TIME = 0
    SERIAL = UNKNOWN

    @staticmethod
    def getSerial():
        raise _exception('java.lang.SecurityException', 'getSerial: The uid %d does not meet the requirements to access device identifiers.' % Process.myUid())

    @staticmethod
    def getRadioVersion():
        return None

    @staticmethod
    def getFingerprintedPartitions():
        partition = Build.Partition(Build.Partition.PARTITION_NAME_SYSTEM, Build.FINGERPRINT, Build.TIME)
        return jcollections.UnmodifiableList(jcollections.ArrayList([partition]))


def _configure_build():
    info = _device()
    Build.MODEL = info['machine']
    Build.DEVICE = info['machine']
    Build.PRODUCT = info['model']
    Build.DISPLAY = 'iOS ' + info['system']
    Build.FINGERPRINT = 'Apple/%s/%s:%s/release-keys' % (info['model'], info['machine'], info['system'])
    wide = struct.calcsize('P') == 8
    abi = 'arm64-v8a' if wide else 'armeabi-v7a'
    Build.SUPPORTED_ABIS = _strings([abi])
    Build.SUPPORTED_64_BIT_ABIS = _strings([abi] if wide else [])
    Build.SUPPORTED_32_BIT_ABIS = _strings([] if wide else [abi])
    Build.CPU_ABI = abi


_configure_build()


class _Timeval(ctypes.Structure):
    _fields_ = [('tv_sec', ctypes.c_long), ('tv_usec', ctypes.c_int32)]


def _darwin_boot_nanos():
    libc = ctypes.CDLL(ctypes.util.find_library('c') or None, use_errno=True)
    mib = (ctypes.c_int * 2)(1, 21)
    value = _Timeval()
    size = ctypes.c_size_t(ctypes.sizeof(value))
    if libc.sysctl(mib, 2, ctypes.byref(value), ctypes.byref(size), None, ctypes.c_size_t(0)) != 0:
        raise OSError(ctypes.get_errno(), os.strerror(ctypes.get_errno()))
    return value.tv_sec * 1000000000 + value.tv_usec * 1000


def _elapsed_nanos():
    if _LINUX:
        return time.clock_gettime_ns(time.CLOCK_BOOTTIME)
    return time.time_ns() - _darwin_boot_nanos()


def _uptime():
    return int(time.monotonic() * 1000)


@java_class('android.os.SystemClock')
class SystemClock(JavaObject):
    @staticmethod
    def elapsedRealtime():
        return _elapsed_nanos() // 1000000

    @staticmethod
    def elapsedRealtimeNanos():
        return _elapsed_nanos()

    @staticmethod
    def uptimeMillis():
        return _uptime()

    @staticmethod
    def uptimeNanos():
        return time.monotonic_ns()

    @staticmethod
    def currentThreadTimeMillis():
        return time.thread_time_ns() // 1000000

    @staticmethod
    def currentThreadTimeMicro():
        return time.thread_time_ns() // 1000

    @staticmethod
    def currentTimeMicro():
        return time.time_ns() // 1000

    @staticmethod
    def sleep(milliseconds):
        milliseconds = int(milliseconds)
        start = _uptime()
        duration = milliseconds
        interrupted = False
        while True:
            try:
                java_lang.Thread.sleep(duration)
            except java_lang.InterruptedException:
                interrupted = True
            duration = start + milliseconds - _uptime()
            if duration <= 0:
                break
        if interrupted:
            java_lang.Thread.currentThread().interrupt()

    @staticmethod
    def setCurrentTimeMillis(milliseconds):
        error = _exception('java.lang.SecurityException', 'setTime: Neither user %d nor current process has android.permission.SET_TIME.' % Process.myUid())
        _log().e('SystemClock', 'Unable to set RTC', error)
        return False

    @staticmethod
    def currentNetworkTimeMillis():
        raise _exception('java.time.DateTimeException', 'Network based time is not available.')

    @staticmethod
    def currentNetworkTimeClock():
        from onegram.emulation import java_time
        return _network_clock_class()(java_time.ZoneOffset.UTC)

    @staticmethod
    def currentGnssTimeClock():
        raise _exception('java.time.DateTimeException', 'Gnss based time is not available.')


_network_clock = []


def _network_clock_class():
    if not _network_clock:
        class NetworkClock(jvm.python_class('java.time.Clock')):
            def __init__(self, zone):
                self._zone = zone

            def millis(self):
                return SystemClock.currentNetworkTimeMillis()

            def instant(self):
                return jvm.python_class('java.time.Instant').ofEpochMilli(self.millis())

            def getZone(self):
                return self._zone

            def withZone(self, zone):
                return NetworkClock(zone)
        _network_clock.append(NetworkClock)
    return _network_clock[0]


_START_ELAPSED = SystemClock.elapsedRealtime()
_START_UPTIME = SystemClock.uptimeMillis()


def _format_field(amount, suffix, always, zeropad):
    if not (always or amount > 0):
        return ''
    text = ''
    started = False
    if (always and zeropad >= 3) or amount > 99:
        digit = amount // 100
        text += chr(digit + 48)
        amount -= digit * 100
        started = True
    if (always and zeropad >= 2) or amount > 9 or started:
        digit = amount // 10
        text += chr(digit + 48)
        amount -= digit * 10
    return text + chr(amount + 48) + suffix


def _format_duration(duration):
    duration = int(duration)
    if duration == 0:
        return '0'
    prefix = '+' if duration > 0 else '-'
    duration = abs(duration)
    millis = duration % 1000
    seconds = duration // 1000
    days = hours = minutes = 0
    if seconds >= 86400:
        days = seconds // 86400
        seconds -= days * 86400
    if seconds >= 3600:
        hours = seconds // 3600
        seconds -= hours * 3600
    if seconds >= 60:
        minutes = seconds // 60
        seconds -= minutes * 60
    text = _format_field(days, 'd', False, 0)
    text += _format_field(hours, 'h', bool(text), 0)
    text += _format_field(minutes, 'm', bool(text), 0)
    text += _format_field(seconds, 's', bool(text), 0)
    text += _format_field(millis, 'm', True, 0)
    return prefix + text + 's'


def _println(printer, text):
    jcollections._call(printer, text, method='println')


_FLAG_IN_USE = 1 << 0
_FLAG_ASYNCHRONOUS = 1 << 1
_MESSAGE_POOL_SIZE = 50
_UID_NONE = -1
_message_pool_lock = threading.Lock()
_message_pool = []
_message_queues_lock = threading.Lock()
_message_queues = weakref.WeakSet()


@java_interface('android.os.MessageQueue$IdleHandler')
class IdleHandler(JavaObject):
    def queueIdle(self):
        raise _exception('java.lang.AbstractMethodError', 'android.os.MessageQueue$IdleHandler.queueIdle()')


@java_interface('android.os.MessageQueue$OnFileDescriptorEventListener')
class OnFileDescriptorEventListener(JavaObject):
    EVENT_INPUT = 1 << 0
    EVENT_OUTPUT = 1 << 1
    EVENT_ERROR = 1 << 2

    def onFileDescriptorEvents(self, fd, events):
        raise _exception('java.lang.AbstractMethodError', 'android.os.MessageQueue$OnFileDescriptorEventListener.onFileDescriptorEvents()')


class _FileDescriptorRecord(object):
    def __init__(self, descriptor, events, listener):
        self.descriptor = descriptor
        self.events = events
        self.listener = listener
        self.seq = 0
        self.pending = False


class _FileDescriptorWatcher(object):
    def __init__(self, queue):
        self._queue = queue
        self._reader, self._writer = os.pipe()
        os.set_blocking(self._reader, False)
        self._thread = threading.Thread(target=self._run, name='MessageQueue-fd', daemon=True)
        self._thread.start()

    def wake(self):
        try:
            os.write(self._writer, b'\0')
        except BlockingIOError:
            pass

    def _registrations(self):
        queue = self._queue
        with queue._condition:
            if queue._disposed or not queue._fd_records:
                queue._watcher = None
                return None
            result = {}
            for number, record in queue._fd_records.items():
                if record.pending:
                    continue
                mask = 0
                if record.events & OnFileDescriptorEventListener.EVENT_INPUT:
                    mask |= selectors.EVENT_READ
                if record.events & OnFileDescriptorEventListener.EVENT_OUTPUT:
                    mask |= selectors.EVENT_WRITE
                result[number] = mask or selectors.EVENT_READ
            return result

    def _run(self):
        try:
            while True:
                registrations = self._registrations()
                if registrations is None:
                    return
                selector = selectors.DefaultSelector()
                try:
                    selector.register(self._reader, selectors.EVENT_READ)
                    invalid = []
                    for number, mask in registrations.items():
                        try:
                            selector.register(number, mask)
                        except (OSError, ValueError):
                            invalid.append(number)
                    ready = [] if invalid else selector.select()
                finally:
                    selector.close()
                fired = [(number, OnFileDescriptorEventListener.EVENT_ERROR) for number in invalid]
                for key, mask in ready:
                    if key.fd == self._reader:
                        try:
                            while os.read(self._reader, 64):
                                pass
                        except BlockingIOError:
                            pass
                        continue
                    events = 0
                    if mask & selectors.EVENT_READ:
                        events |= OnFileDescriptorEventListener.EVENT_INPUT
                    if mask & selectors.EVENT_WRITE:
                        events |= OnFileDescriptorEventListener.EVENT_OUTPUT
                    fired.append((key.fd, events))
                if fired:
                    self._queue._file_descriptors_ready(fired)
        finally:
            os.close(self._reader)
            os.close(self._writer)


@java_class('android.os.MessageQueue')
class MessageQueue(JavaObject):
    IdleHandler = IdleHandler
    OnFileDescriptorEventListener = OnFileDescriptorEventListener

    def __init__(self, quit_allowed, main=False):
        self._quit_allowed = bool(quit_allowed)
        self._main = main
        self._condition = threading.Condition(threading.RLock())
        self._messages = []
        self._keys = []
        self._sequence = itertools.count()
        self._front = itertools.count(-1, -1)
        self._quitting = False
        self._disposed = False
        self._blocked = False
        self._idle_handlers = []
        self._next_barrier_token = 0
        self._wake_at = None
        self._fd_records = {}
        self._fd_ready = []
        self._watcher = None
        with _message_queues_lock:
            _message_queues.add(self)

    def _insert(self, message):
        when = message.when
        if when == 0:
            key = (0, next(self._front))
        else:
            key = (when, next(self._sequence))
        index = bisect.bisect_right(self._keys, key)
        self._keys.insert(index, key)
        self._messages.insert(index, message)
        return index

    def _pop(self, index):
        del self._keys[index]
        return self._messages.pop(index)

    def _enqueue(self, message, when):
        if message.target is None:
            raise _exception('java.lang.IllegalArgumentException', 'Message must have a target.')
        token = lifecycle.capture()
        target_token = getattr(message.target, '_owner_token', None)
        associated_token = message._associated_token
        owners = {id(record): record for record in
                  (lifecycle.owner(token), lifecycle.owner(target_token), lifecycle.owner(associated_token))
                  if record is not None}
        with contextlib.ExitStack() as guards:
            for identifier in sorted(owners):
                guards.enter_context(owners[identifier].thread_lock)
            if not all(lifecycle.active(item) for item in (token, target_token, associated_token)):
                message.recycle()
                return False
            with self._condition:
                if message._flags & _FLAG_IN_USE:
                    raise _exception('java.lang.IllegalStateException', message.toString() + ' This message is already in use.')
                if self._quitting:
                    error = _exception('java.lang.IllegalStateException', jcollections.jstr(message.target) + ' sending message to a Handler on a dead thread')
                    _log().w('MessageQueue', error.getMessage(), error)
                    message.recycle()
                    return False
                message._flags |= _FLAG_IN_USE
                message.when = int(when)
                message._context = scope.capture()
                message._plugin_token = token
                message._handler_token = target_token
                self._insert(message)
                self._condition.notify_all()
        if self._main:
            self._schedule_wake()
        return True

    def _first_eligible(self):
        if not self._messages:
            return None
        if self._messages[0].target is not None:
            return 0
        for index in range(1, len(self._messages)):
            if self._messages[index]._flags & _FLAG_ASYNCHRONOUS:
                return index
        return None

    def _take_due(self, ignore_time=False):
        with self._condition:
            index = self._first_eligible()
            if index is None:
                return None, None
            message = self._messages[index]
            now = _uptime()
            if message.when <= now or ignore_time:
                self._blocked = False
                self._pop(index)
                return message, None
            return None, message.when - now

    def _idle_now(self):
        return not self._messages or _uptime() < self._messages[0].when

    def next(self):
        pending_idle = True
        while True:
            self._dispatch_file_descriptors()
            with self._condition:
                message, wait = self._take_due()
                if message is not None:
                    return message
                if self._quitting:
                    self._dispose()
                    return None
                handlers = []
                if pending_idle and self._idle_now():
                    handlers = list(self._idle_handlers)
                    pending_idle = False
                if not handlers:
                    self._blocked = True
                    if not self._fd_ready:
                        self._condition.wait(None if wait is None else wait / 1000.0)
                    continue
            self._run_idle(handlers)

    def _run_idle(self, handlers):
        for handler in handlers:
            try:
                keep = jcollections._call(handler, method='queueIdle')
            except Exception:
                _log().wtf('MessageQueue', 'IdleHandler threw exception', _current_throwable())
                keep = False
            if not keep:
                with self._condition:
                    self._idle_handlers = [item for item in self._idle_handlers if item is not handler]

    def _schedule_wake(self):
        from onegram.native import native_views
        with self._condition:
            index = self._first_eligible()
            if index is None and not self._fd_ready:
                return
            now = _uptime()
            delay = 0 if index is None else max(0, self._messages[index].when - now)
            target = now + delay
            if self._wake_at is not None and self._wake_at <= target:
                return
            self._wake_at = target
        native_views.post(self._drain_main, delay / 1000.0, system=True)

    def _drain_main(self):
        from onegram.native import native_views
        with self._condition:
            self._wake_at = None
        self._dispatch_file_descriptors()
        host = not native_views.available()
        ignore_time = host and not native_views.realtime_pump_active()
        looper = Looper._main
        while True:
            message, _wait = self._take_due(ignore_time)
            if message is None:
                break
            _deliver(looper, message)
            if host:
                break
        with self._condition:
            handlers = list(self._idle_handlers) if self._idle_now() else []
        if handlers:
            self._run_idle(handlers)
        self._schedule_wake()

    def _quit(self, safe):
        if not self._quit_allowed:
            raise _exception('java.lang.IllegalStateException', 'Main thread not allowed to quit.')
        with self._condition:
            if self._quitting:
                return
            self._quitting = True
            if safe:
                now = _uptime()
                while self._messages and self._messages[-1].when > now:
                    self._pop(len(self._messages) - 1).recycleUnchecked()
            else:
                while self._messages:
                    self._pop(len(self._messages) - 1).recycleUnchecked()
            self._condition.notify_all()
            watcher = self._watcher
        if watcher is not None:
            watcher.wake()

    def _dispose(self):
        self._disposed = True
        watcher = self._watcher
        if watcher is not None:
            watcher.wake()

    def _remove(self, predicate):
        with self._condition:
            for index in range(len(self._messages) - 1, -1, -1):
                message = self._messages[index]
                if message.target is not None and predicate(message):
                    self._pop(index).recycleUnchecked()

    def _contains(self, predicate):
        with self._condition:
            return any(message.target is not None and predicate(message) for message in self._messages)

    def isIdle(self):
        with self._condition:
            return self._idle_now()

    def isPolling(self):
        with self._condition:
            return not self._quitting and self._blocked

    def addIdleHandler(self, handler):
        if handler is None:
            raise _exception('java.lang.NullPointerException', "Can't add a null IdleHandler")
        with self._condition:
            self._idle_handlers.append(handler)

    def removeIdleHandler(self, handler):
        with self._condition:
            for index, item in enumerate(self._idle_handlers):
                if item is handler:
                    del self._idle_handlers[index]
                    return

    def postSyncBarrier(self, *when):
        when = int(when[0]) if when else _uptime()
        with self._condition:
            token = self._next_barrier_token
            self._next_barrier_token += 1
            barrier = Message.obtain()
            barrier._flags |= _FLAG_IN_USE
            barrier.when = when
            barrier.arg1 = token
            self._insert(barrier)
            return token

    def removeSyncBarrier(self, token):
        with self._condition:
            for index, message in enumerate(self._messages):
                if message.target is None and message.arg1 == int(token):
                    self._pop(index).recycleUnchecked()
                    self._condition.notify_all()
                    break
            else:
                raise _exception('java.lang.IllegalStateException', 'The specified message queue synchronization  barrier token has not been posted or has already been removed.')
        if self._main:
            self._schedule_wake()

    def addOnFileDescriptorEventListener(self, fd, events, listener):
        if fd is None:
            raise _exception('java.lang.IllegalArgumentException', 'fd must not be null')
        if listener is None:
            raise _exception('java.lang.IllegalArgumentException', 'listener must not be null')
        self._update_file_descriptor(fd, int(events), listener)

    def removeOnFileDescriptorEventListener(self, fd):
        if fd is None:
            raise _exception('java.lang.IllegalArgumentException', 'fd must not be null')
        self._update_file_descriptor(fd, 0, None)

    def _update_file_descriptor(self, fd, events, listener):
        number = fd.fileno()
        with self._condition:
            record = self._fd_records.get(number)
            if record is None:
                if events != 0:
                    self._fd_records[number] = _FileDescriptorRecord(fd, events | OnFileDescriptorEventListener.EVENT_ERROR, listener)
            elif events == 0:
                del self._fd_records[number]
            else:
                record.listener = listener
                record.events = events | OnFileDescriptorEventListener.EVENT_ERROR
                record.seq += 1
            if self._fd_records and self._watcher is None:
                self._watcher = _FileDescriptorWatcher(self)
            watcher = self._watcher
        if watcher is not None:
            watcher.wake()

    def _file_descriptors_ready(self, fired):
        with self._condition:
            for number, events in fired:
                record = self._fd_records.get(number)
                if record is not None:
                    record.pending = True
                    self._fd_ready.append((number, events))
            self._condition.notify_all()
        if self._main:
            self._schedule_wake()

    def _dispatch_file_descriptors(self):
        with self._condition:
            ready = self._fd_ready
            self._fd_ready = []
        for number, events in ready:
            self._dispatch_events(number, events)
        if ready:
            with self._condition:
                watcher = self._watcher
            if watcher is not None:
                watcher.wake()

    def _dispatch_events(self, number, events):
        with self._condition:
            record = self._fd_records.get(number)
            if record is None:
                return 0
            record.pending = False
            old_events = record.events
            events &= old_events
            if events == 0:
                return old_events
            listener = record.listener
            seq = record.seq
        new_events = int(jcollections._call(listener, record.descriptor, events, method='onFileDescriptorEvents'))
        if new_events != 0:
            new_events |= OnFileDescriptorEventListener.EVENT_ERROR
        if new_events != old_events:
            with self._condition:
                if self._fd_records.get(number) is record and record.seq == seq:
                    record.events = new_events
                    if new_events == 0:
                        del self._fd_records[number]
        return new_events

    def dump(self, printer, prefix, *handler):
        target = handler[0] if handler else None
        with self._condition:
            now = _uptime()
            count = 0
            for message in self._messages:
                if target is None or target is message.target:
                    _println(printer, prefix + 'Message ' + str(count) + ': ' + message.toString(now))
                count += 1
            _println(printer, prefix + '(Total messages: ' + str(count) + ', polling=' + ('true' if self.isPolling() else 'false') + ', quitting=' + ('true' if self._quitting else 'false') + ')')


def _current_throwable():
    return _dex().java_throwable(sys.exc_info()[1])


def _deliver(looper, message):
    if not all(lifecycle.active(item) for item in
               (message._plugin_token, message._handler_token, message._associated_token)):
        message.recycleUnchecked()
        return
    printer = looper._printer if looper is not None else None
    if printer is not None:
        _println(printer, '>>>>> Dispatching to ' + jcollections.jstr(message.target) + ' ' + jcollections.jstr(message.callback) + ': ' + str(message.what))
    context = message._context
    message._context = None
    try:
        if context is not None:
            context.run(message.target.dispatchMessage, message)
        else:
            message.target.dispatchMessage(message)
    except BaseException:
        sink.report_exception('Handler %s message %d' % (jcollections.jstr(message.target), message.what))
    if printer is not None:
        _println(printer, '<<<<< Finished to ' + jcollections.jstr(message.target) + ' ' + jcollections.jstr(message.callback))
    message.recycleUnchecked()


def _on_main_thread():
    from onegram.native import native_views
    if native_views.available():
        return native_views.on_main()
    return threading.current_thread() is threading.main_thread()


@java_class('android.os.Looper')
class Looper(JavaObject):
    _main = None
    _main_lock = threading.Lock()
    _local = threading.local()

    def __init__(self, quit_allowed, main=False):
        self._is_main = main
        self._thread = threading.main_thread() if main else threading.current_thread()
        self._queue = MessageQueue(quit_allowed, main)
        self._printer = None

    @staticmethod
    def getMainLooper():
        with Looper._main_lock:
            if Looper._main is None:
                Looper._main = Looper(False, True)
            return Looper._main

    @staticmethod
    def prepareMainLooper():
        Looper.getMainLooper()
        Looper._prepare(False)
        raise _exception('java.lang.IllegalStateException', 'The main Looper has already been prepared.')

    @staticmethod
    def myLooper():
        if _on_main_thread():
            return Looper.getMainLooper()
        return getattr(Looper._local, 'looper', None)

    @staticmethod
    def myQueue():
        looper = Looper.myLooper()
        if looper is None:
            raise _exception('java.lang.NullPointerException', "Attempt to read from field 'android.os.MessageQueue android.os.Looper.mQueue' on a null object reference")
        return looper._queue

    @staticmethod
    def _prepare(quit_allowed):
        if Looper.myLooper() is not None:
            raise _exception('java.lang.RuntimeException', 'Only one Looper may be created per thread')
        looper = Looper(quit_allowed)
        Looper._local.looper = looper
        return looper

    @staticmethod
    def prepare(*quit_allowed):
        return Looper._prepare(bool(quit_allowed[0]) if quit_allowed else True)

    @staticmethod
    def loop():
        looper = Looper.myLooper()
        if looper is None:
            raise _exception('java.lang.RuntimeException', "No Looper; Looper.prepare() wasn't called on this thread.")
        if looper._is_main:
            raise _exception('java.lang.IllegalStateException', 'The main Looper is driven by the application run loop.')
        while True:
            message = looper._queue.next()
            if message is None:
                return
            _deliver(looper, message)

    def getQueue(self):
        return self._queue

    def isCurrentThread(self):
        if self._is_main:
            return _on_main_thread()
        return threading.current_thread() is self._thread

    def getThread(self):
        return java_lang.Thread._for(self._thread)

    def setMessageLogging(self, printer):
        self._printer = printer

    def quit(self):
        self._queue._quit(False)

    def quitSafely(self):
        self._queue._quit(True)

    def dump(self, printer, prefix, *handler):
        _println(printer, prefix + self.toString())
        self._queue.dump(printer, prefix + '  ', *handler)

    def toString(self):
        thread = self.getThread()
        return 'Looper (' + thread.getName() + ', tid ' + str(thread.getId()) + ') {' + format(_identity_hash(self), 'x') + '}'


@java_interface('android.os.Parcelable')
class Parcelable(JavaObject):
    CONTENTS_FILE_DESCRIPTOR = 0x0001
    PARCELABLE_WRITE_RETURN_VALUE = 0x0001

    @java_interface('android.os.Parcelable$Creator')
    class Creator(JavaObject):
        def createFromParcel(self, source):
            raise _exception('java.lang.AbstractMethodError', 'createFromParcel')

        def newArray(self, size):
            raise _exception('java.lang.AbstractMethodError', 'newArray')

    @java_interface('android.os.Parcelable$ClassLoaderCreator')
    class ClassLoaderCreator(Creator):
        def createFromParcel(self, source, *loader):
            raise _exception('java.lang.AbstractMethodError', 'createFromParcel')

    def describeContents(self):
        raise _exception('java.lang.AbstractMethodError', 'describeContents')

    def writeToParcel(self, destination, flags):
        raise _exception('java.lang.AbstractMethodError', 'writeToParcel')


class _Creator(Parcelable.Creator):
    def __init__(self, element, reader):
        self._element = element
        self._reader = reader

    def createFromParcel(self, source):
        return self._reader(source)

    def newArray(self, size):
        return jvm.array_type(self._element())(int(size))


class _MessageCreator(Parcelable.Creator):
    def createFromParcel(self, source):
        message = Message.obtain()
        message._read_from_parcel(source)
        return message

    def newArray(self, size):
        return jvm.array_type(Message)(int(size))


@java_class('android.os.Message')
class Message(Parcelable):
    CREATOR = _MessageCreator()

    def __init__(self):
        self._clear()
        self._flags = 0

    def _clear(self):
        self.what = 0
        self.arg1 = 0
        self.arg2 = 0
        self.obj = None
        self.replyTo = None
        self.sendingUid = _UID_NONE
        self.workSourceUid = _UID_NONE
        self.when = 0
        self.target = None
        self.callback = None
        self._data = None
        self._context = None
        self._plugin_token = None
        self._handler_token = None
        self._associated_token = None

    @staticmethod
    def obtain(*arguments):
        with _message_pool_lock:
            message = _message_pool.pop() if _message_pool else None
        if message is None:
            message = Message()
        else:
            message._flags = 0
        if not arguments:
            return message
        first = arguments[0]
        if isinstance(first, Message):
            message.what, message.arg1, message.arg2, message.obj = first.what, first.arg1, first.arg2, first.obj
            message.replyTo, message.sendingUid, message.workSourceUid = first.replyTo, first.sendingUid, first.workSourceUid
            message._data = Bundle(first._data) if first._data is not None else None
            message.target, message.callback = first.target, first.callback
            message._associated_token = first._associated_token
            return message
        message.target = first
        rest = arguments[1:]
        if len(rest) == 1 and not isinstance(rest[0], int):
            message.callback = rest[0]
            return message
        if rest:
            message.what = int(rest[0])
        if len(rest) == 2:
            message.obj = rest[1]
        elif len(rest) >= 3:
            message.arg1, message.arg2 = int(rest[1]), int(rest[2])
            if len(rest) == 4:
                message.obj = rest[3]
        return message

    def recycle(self):
        if self._flags & _FLAG_IN_USE:
            raise _exception('java.lang.IllegalStateException', 'This message cannot be recycled because it is still in use.')
        self.recycleUnchecked()

    def recycleUnchecked(self):
        self._flags = _FLAG_IN_USE
        self._clear()
        with _message_pool_lock:
            if len(_message_pool) < _MESSAGE_POOL_SIZE:
                _message_pool.append(self)

    def copyFrom(self, other):
        self._flags = other._flags & ~_FLAG_IN_USE
        self.what, self.arg1, self.arg2, self.obj = other.what, other.arg1, other.arg2, other.obj
        self.replyTo, self.sendingUid, self.workSourceUid = other.replyTo, other.sendingUid, other.workSourceUid
        self._data = other._data.clone() if other._data is not None else None
        self._associated_token = other._associated_token

    def getWhen(self):
        return self.when

    def setTarget(self, target):
        self.target = target

    def getTarget(self):
        return self.target

    def getCallback(self):
        return self.callback

    def setCallback(self, runnable):
        self.callback = runnable
        return self

    def getData(self):
        if self._data is None:
            self._data = Bundle()
        return self._data

    def peekData(self):
        return self._data

    def setData(self, data):
        self._data = data

    def setWhat(self, what):
        self.what = int(what)
        return self

    def isInUse(self):
        return bool(self._flags & _FLAG_IN_USE)

    def markInUse(self):
        self._flags |= _FLAG_IN_USE

    def isAsynchronous(self):
        return bool(self._flags & _FLAG_ASYNCHRONOUS)

    def setAsynchronous(self, value):
        if value:
            self._flags |= _FLAG_ASYNCHRONOUS
        else:
            self._flags &= ~_FLAG_ASYNCHRONOUS

    def sendToTarget(self):
        self.target.sendMessage(self)

    def describeContents(self):
        return 0

    def writeToParcel(self, destination, flags):
        if self.callback is not None:
            raise _exception('java.lang.RuntimeException', "Can't marshal callbacks across processes.")
        destination.writeInt(self.what)
        destination.writeInt(self.arg1)
        destination.writeInt(self.arg2)
        if self.obj is not None:
            if not _dex().is_instance(self.obj, Parcelable.__javaclass__):
                raise _exception('java.lang.RuntimeException', "Can't marshal non-Parcelable objects across processes.")
            destination.writeInt(1)
            destination.writeParcelable(self.obj, flags)
        else:
            destination.writeInt(0)
        destination.writeLong(self.when)
        destination.writeBundle(self._data)
        from onegram.emulation.android_os_extra import Messenger
        Messenger.writeMessengerOrNullToParcel(self.replyTo, destination)
        destination.writeInt(self.sendingUid)
        destination.writeInt(self.workSourceUid)

    def _read_from_parcel(self, source):
        self.what = source.readInt()
        self.arg1 = source.readInt()
        self.arg2 = source.readInt()
        if source.readInt() != 0:
            self.obj = source.readParcelable(Message.__javaclass__.getClassLoader(), jvm.find_class('java.lang.Object'))
        self.when = source.readLong()
        self._data = source.readBundle()
        from onegram.emulation.android_os_extra import Messenger
        self.replyTo = Messenger.readMessengerOrNullFromParcel(source)
        self.sendingUid = source.readInt()
        self.workSourceUid = source.readInt()

    def toString(self, *now):
        now = int(now[0]) if now else _uptime()
        text = '{ when=' + _format_duration(self.when - now)
        if self.target is not None:
            if self.callback is not None:
                text += ' callback=' + _dex().class_of(self.callback).getName()
            else:
                text += ' what=' + str(self.what)
            if self.arg1 != 0:
                text += ' arg1=' + str(self.arg1)
            if self.arg2 != 0:
                text += ' arg2=' + str(self.arg2)
            if self.obj is not None:
                text += ' obj=' + jcollections.jstr(self.obj)
            text += ' target=' + self.target.getClass().getName()
        else:
            text += ' barrier=' + str(self.arg1)
        return text + ' }'


@java_interface('android.os.Handler$Callback')
class HandlerCallback(JavaObject):
    def handleMessage(self, message):
        raise _exception('java.lang.AbstractMethodError', 'android.os.Handler$Callback.handleMessage()')


@java_class('android.os.Handler')
class Handler(JavaObject):
    Callback = HandlerCallback

    def __init__(self, *arguments):
        looper = None
        callback = None
        asynchronous = False
        for argument in arguments:
            if isinstance(argument, Looper):
                looper = argument
            elif isinstance(argument, bool):
                asynchronous = argument
            elif argument is not None:
                callback = argument
        if looper is None:
            looper = Looper.myLooper()
            if looper is None:
                raise _exception('java.lang.RuntimeException', "Can't create handler inside thread " + java_lang.Thread.currentThread().toString() + ' that has not called Looper.prepare()')
        self._looper = looper
        self._queue = looper._queue
        self._callback = callback
        self._asynchronous = asynchronous
        self._messenger = None
        self._owner_token = lifecycle.capture()

    @staticmethod
    def createAsync(looper, *callback):
        if looper is None:
            raise _exception('java.lang.NullPointerException', 'looper must not be null')
        if callback and callback[0] is None:
            raise _exception('java.lang.NullPointerException', 'callback must not be null')
        return Handler(looper, callback[0] if callback else None, True)

    @staticmethod
    def getMain():
        return _main_thread_handler()

    @staticmethod
    def mainIfNull(handler):
        return _main_thread_handler() if handler is None else handler

    def getLooper(self):
        return self._looper

    def _enqueue(self, message, when):
        message.target = self
        message.workSourceUid = _UID_NONE
        if self._asynchronous:
            message.setAsynchronous(True)
        return self._queue._enqueue(message, when)

    def _post_message(self, runnable, token=None):
        message = Message.obtain()
        message.callback = runnable
        message.obj = token
        return message

    def post(self, runnable):
        return self.sendMessageDelayed(self._post_message(runnable), 0)

    def postDelayed(self, runnable, *arguments):
        token = arguments[0] if len(arguments) == 2 else None
        return self.sendMessageDelayed(self._post_message(runnable, token), arguments[-1])

    def postAtTime(self, runnable, *arguments):
        token = arguments[0] if len(arguments) == 2 else None
        return self.sendMessageAtTime(self._post_message(runnable, token), arguments[-1])

    def postAtFrontOfQueue(self, runnable):
        return self.sendMessageAtFrontOfQueue(self._post_message(runnable))

    def runWithScissors(self, runnable, timeout):
        if runnable is None:
            raise _exception('java.lang.IllegalArgumentException', 'runnable must not be null')
        timeout = int(timeout)
        if timeout < 0:
            raise _exception('java.lang.IllegalArgumentException', 'timeout must be non-negative')
        if Looper.myLooper() is self._looper:
            jcollections._call(runnable, method='run')
            return True
        return _BlockingRunnable(runnable).post_and_wait(self, timeout)

    def removeCallbacks(self, runnable, token=None):
        self._queue._remove(lambda message: message.target is self and message.callback is runnable and (token is None or message.obj is token))

    def hasCallbacks(self, runnable):
        return self._queue._contains(lambda message: message.target is self and message.callback is runnable)

    def removeCallbacksAndMessages(self, token):
        self._queue._remove(lambda message: message.target is self and (token is None or message.obj is token))

    def removeCallbacksAndEqualMessages(self, token):
        self._queue._remove(lambda message: message.target is self and (token is None or jcollections.jequals(token, message.obj)))

    def sendMessage(self, message):
        return self.sendMessageDelayed(message, 0)

    def sendMessageDelayed(self, message, delay):
        delay = int(delay)
        return self.sendMessageAtTime(message, _uptime() + (delay if delay > 0 else 0))

    def sendMessageAtTime(self, message, uptime):
        return self._enqueue(message, int(uptime))

    def sendMessageAtFrontOfQueue(self, message):
        return self._enqueue(message, 0)

    def executeOrSendMessage(self, message):
        if self._looper is Looper.myLooper():
            self.dispatchMessage(message)
            return True
        return self.sendMessage(message)

    def sendEmptyMessage(self, what):
        return self.sendEmptyMessageDelayed(what, 0)

    def sendEmptyMessageDelayed(self, what, delay):
        message = Message.obtain()
        message.what = int(what)
        return self.sendMessageDelayed(message, delay)

    def sendEmptyMessageAtTime(self, what, uptime):
        message = Message.obtain()
        message.what = int(what)
        return self.sendMessageAtTime(message, uptime)

    def removeMessages(self, what, obj=None):
        what = int(what)
        self._queue._remove(lambda message: message.target is self and message.what == what and (obj is None or message.obj is obj))

    def removeEqualMessages(self, what, obj):
        what = int(what)
        self._queue._remove(lambda message: message.target is self and message.what == what and (obj is None or jcollections.jequals(obj, message.obj)))

    def hasMessages(self, what, obj=None):
        what = int(what)
        return self._queue._contains(lambda message: message.target is self and message.what == what and (obj is None or message.obj is obj))

    def hasEqualMessages(self, what, obj):
        what = int(what)
        return self._queue._contains(lambda message: message.target is self and message.what == what and (obj is None or jcollections.jequals(obj, message.obj)))

    def hasMessagesOrCallbacks(self):
        return self._queue._contains(lambda message: message.target is self)

    def obtainMessage(self, *arguments):
        return Message.obtain(self, *arguments)

    def dispatchMessage(self, message):
        if message.callback is not None:
            jcollections._call(message.callback, method='run')
            return
        if self._callback is not None:
            if jcollections._call(self._callback, message, method='handleMessage'):
                return
        self.handleMessage(message)

    def handleMessage(self, message):
        pass

    def getMessageName(self, message):
        if message.callback is not None:
            return _dex().class_of(message.callback).getName()
        return '0x' + format(message.what & 0xffffffff, 'x')

    def getIMessenger(self):
        with self._queue._condition:
            if self._messenger is None:
                from onegram.emulation.android_os_extra import _MessengerImpl
                self._messenger = _MessengerImpl(self)
            return self._messenger

    def dump(self, printer, prefix):
        _println(printer, prefix + self.toString() + ' @ ' + str(_uptime()))
        self._looper.dump(printer, prefix + '  ', self)

    def toString(self):
        return 'Handler (' + self.getClass().getName() + ') {' + format(_identity_hash(self), 'x') + '}'


class _BlockingRunnable(object):
    def __init__(self, task):
        self._task = task
        self._done = False
        self._condition = threading.Condition(threading.Lock())

    def run(self):
        try:
            jcollections._call(self._task, method='run')
        finally:
            with self._condition:
                self._done = True
                self._condition.notify_all()

    def post_and_wait(self, handler, timeout):
        if not handler.post(self.run):
            return False
        if timeout > 0:
            deadline = _uptime() + timeout
            with self._condition:
                while not self._done:
                    delay = deadline - _uptime()
                    if delay <= 0:
                        return False
                    self._condition.wait(delay / 1000.0)
            return True
        with self._condition:
            while not self._done:
                self._condition.wait()
        return True


_main_handler = []
_main_handler_lock = threading.Lock()


def _main_thread_handler():
    looper = Looper.getMainLooper()
    with _main_handler_lock:
        if not _main_handler:
            with scope.plugin(None), scope.account(None):
                _main_handler.append(Handler(looper))
        return _main_handler[0]


@java_class('android.os.HandlerThread')
class HandlerThread(java_lang.Thread):
    def __init__(self, name, priority=0):
        java_lang.Thread.__init__(self, str(name))
        self._process_priority = int(priority)
        self._tid = -1
        self._looper = None
        self._handler = None

    def onLooperPrepared(self):
        pass

    def run(self):
        monitor = jthreads.monitor(self)
        try:
            self._tid = Process.myTid()
            Looper.prepare()
            with monitor:
                self._looper = Looper.myLooper()
                monitor.notify_all()
            Process.setThreadPriority(self._process_priority)
            self.onLooperPrepared()
            Looper.loop()
            self._tid = -1
        finally:
            with monitor:
                monitor.notify_all()

    def getLooper(self):
        if not self.isAlive():
            return None
        interrupted = False
        monitor = jthreads.monitor(self)
        with monitor:
            while self.isAlive() and self._looper is None:
                try:
                    jthreads.wait_on(monitor)
                except java_lang.InterruptedException:
                    interrupted = True
        if interrupted:
            java_lang.Thread.currentThread().interrupt()
        return self._looper

    def getThreadHandler(self):
        if self._handler is None:
            self._handler = Handler(self.getLooper())
        return self._handler

    def quit(self):
        looper = self.getLooper()
        if looper is not None:
            looper.quit()
            return True
        return False

    def quitSafely(self):
        looper = self.getLooper()
        if looper is not None:
            looper.quitSafely()
            return True
        return False

    def getThreadId(self):
        return self._tid


_FLAG_DEFUSABLE = 1 << 0
_FLAG_HAS_FDS = 1 << 8
_FLAG_HAS_FDS_KNOWN = 1 << 9
_FLAG_ALLOW_FDS = 1 << 10
_TAG = 'Bundle'
_NO_DEFAULT = '<null>'
_BUNDLE_MAGIC = 0x4C444E42
_BUNDLE_MAGIC_NATIVE = 0x4C444E44
_DESCRIPTOR_PRIMITIVES = {'Z': 'boolean', 'B': 'byte', 'S': 'short', 'C': 'char', 'I': 'int', 'J': 'long', 'F': 'float', 'D': 'double'}
_PERSISTABLE_SCALARS = ('java.lang.Integer', 'java.lang.Long', 'java.lang.Double', 'java.lang.String', 'java.lang.Boolean')
_PERSISTABLE_ARRAYS = ('[I', '[J', '[D', '[Ljava.lang.String;', '[Z')
_CLONED_PRIMITIVE_ARRAYS = ('int', 'long', 'float', 'double', 'byte', 'short', 'char')


class _ArrayMap(jcollections.HashMap):
    def __init__(self, source=None, immutable=False):
        jcollections.HashMap.__init__(self, source)
        self._immutable = immutable

    def _iter_keys(self):
        return sorted(dict.keys(self), key=jcollections.jhash)

    def __iter__(self):
        return iter(self._iter_keys())

    def _store(self, key, value):
        if self._immutable and not dict.__contains__(self, key):
            raise _exception('java.lang.UnsupportedOperationException', 'ArrayMap is immutable')
        jcollections.HashMap._store(self, key, value)

    def _items(self):
        return [(key, dict.__getitem__(self, key)) for key in self._iter_keys()]


class _ArraySet(jcollections.LinkedHashSet):
    _map_type = _ArrayMap


def _java(name):
    if name.startswith('['):
        element = name[1:]
        return jvm.array_type(_DESCRIPTOR_PRIMITIVES[element] if len(element) == 1 else element[1:-1]).__javaclass__
    return jvm.find_class(name)


def _pretty(java):
    if java.isArray():
        return _pretty(java.getComponentType()) + '[]'
    return java.getName()


def _class_name(value):
    return _dex().class_of(value).getName()


def _string(value):
    core = _core()
    if isinstance(value, core.Float):
        return value.toString()
    return core.value_string(value)


def _element_string(value, component):
    if component == 'float':
        return _core().float_string(value)
    if component == 'double':
        return _core().double_string(value)
    return _string(value)


def _deep_string(value, seen=()):
    if not isinstance(value, jvm.JavaArray):
        return _string(value)
    component = type(value).__javaclass__.getComponentType()
    if component.isPrimitive():
        return '[' + ', '.join(_element_string(item, component.getName()) for item in value) + ']'
    parts = []
    trail = seen + (value,)
    for item in value:
        if isinstance(item, jvm.JavaArray) and not type(item).__javaclass__.getComponentType().isPrimitive() and any(item is earlier for earlier in trail):
            parts.append('[...]')
        else:
            parts.append(_deep_string(item, trail))
    return '[' + ', '.join(parts) + ']'


def _map_string(owner, values):
    if not len(values):
        return '{}'
    parts = []
    for key, value in values._items():
        parts.append('%s=%s' % ('(this Map)' if key is owner else _string(key), '(this Map)' if value is owner else _deep_string(value)))
    return '{' + ', '.join(parts) + '}'


def _serializable(value):
    if isinstance(value, (str, int, float, jvm.JavaArray, BaseException)):
        return True
    if isinstance(value, (jcollections.ArrayList, jcollections.HashMap, jcollections.IdentityHashMap, jcollections.TreeMap,
                          jcollections.HashSet, jcollections.LinkedHashSet, jcollections.TreeSet, jcollections.PriorityQueue)):
        return True
    runtime = _dex()
    return runtime.is_instance(value, jvm.require_class('java.io.Serializable')) or runtime.is_instance(value, jvm.require_class('java.lang.Enum'))


def _matches(value, java):
    if java is None:
        return False
    name = java.getName()
    if name == 'java.io.Serializable':
        return _serializable(value)
    runtime = _dex()
    if name == '[Ljava.lang.CharSequence;' and runtime.is_instance(value, _java('[Ljava.lang.String;')):
        return True
    return runtime.is_instance(value, java)


def _cast_failure(value, java, name):
    target = _pretty(java) if java is not None else name
    return _exception('java.lang.ClassCastException', '%s cannot be cast to %s' % (_pretty(_dex().class_of(value)), target))


def _class_cast(value, java):
    return _exception('java.lang.ClassCastException', 'Cannot cast %s to %s' % (_class_name(value), java.getName()))


def _type_warning(key, value, class_name, default, error):
    parts = ['Key ', _string(key), ' expected ', class_name]
    if value is not None:
        parts.extend((' but value was a ', _class_name(value)))
    else:
        parts.append(' but value was of a different type')
    parts.extend(('.  The default value ', _string(default), ' was returned.'))
    _log().w(_TAG, ''.join(parts))
    _log().w(_TAG, 'Attempt to cast generated internal exception:', error)


def _java_array(value, element):
    kind = type(value)
    if kind in (list, tuple, bytes, bytearray) or (element == 'char' and kind is str):
        return jvm.array_type(element)(list(value))
    return value


def _java_list(value):
    if type(value) in (list, tuple):
        return jcollections.ArrayList(value)
    return value


def _require_class(clazz):
    if clazz is None:
        raise _exception('java.lang.NullPointerException', None)
    return jvm.require_class(clazz)


def _deep_copy(value):
    if value is None:
        return None
    if isinstance(value, (Bundle, PersistableBundle)):
        return value.deepCopy()
    runtime = _dex()
    if runtime.is_instance(value, jvm.require_class('java.util.ArrayList')):
        return jcollections.ArrayList([_deep_copy(item) for item in value])
    if isinstance(value, jvm.JavaArray):
        component = type(value).__javaclass__.getComponentType()
        if not component.isPrimitive() or component.getName() in _CLONED_PRIMITIVE_ARRAYS:
            return type(value)(list(value))
    return value


def _persistable(value):
    if value is None or isinstance(value, PersistableBundle):
        return True
    runtime = _dex()
    return any(runtime.is_instance(value, jvm.require_class(name)) for name in _PERSISTABLE_SCALARS) or any(runtime.is_instance(value, _java(name)) for name in _PERSISTABLE_ARRAYS)


@java_class('android.os.BaseBundle')
class BaseBundle(JavaObject):
    def __init__(self):
        self._init_state(type(self).__javaclass__.getClassLoader(), 0)

    def _init_state(self, loader, flags):
        self._mmap = _ArrayMap()
        self._parcelled = None
        self._parcelled_by_native = False
        self._lazy_values = 0
        self._owns_lazy_values = True
        self._class_loader = loader
        self._flags = flags

    @property
    def _map(self):
        self._unparcel()
        return self._mmap

    @_map.setter
    def _map(self, value):
        self._mmap = value

    def _lock(self):
        return jthreads.monitor(self)

    def _read_from_parcel_inner(self, parcel, length):
        if length < 0:
            raise _exception('java.lang.RuntimeException', 'Bad length in parcel: %d' % length)
        if length == 0:
            self._parcelled_by_native = False
            self._parcelled = _parcels().empty_parcel()
            return
        if length % 4 != 0:
            raise _exception('java.lang.IllegalStateException', 'Bundle length is not aligned by 4: %d' % length)
        magic = parcel.readInt()
        native = magic == _BUNDLE_MAGIC_NATIVE
        if magic != _BUNDLE_MAGIC and not native:
            raise _exception('java.lang.IllegalStateException', 'Bad magic number for Bundle: 0x' + format(magic & 0xffffffff, 'x'))
        if parcel.hasReadWriteHelper():
            with self._lock():
                self._owns_lazy_values = False
                self._initialize_from_parcel(parcel, False, native)
            return
        offset = parcel.dataPosition()
        end = offset + length
        if end > _INT_MAX:
            raise _exception('java.lang.ArithmeticException', 'integer overflow')
        parcel.setDataPosition(end)
        data = _parcels().Parcel.obtain()
        data.setDataPosition(0)
        data.appendFrom(parcel, offset, length)
        data.adoptClassCookies(parcel)
        data.setDataPosition(0)
        self._owns_lazy_values = True
        self._parcelled_by_native = native
        self._parcelled = data

    def _write_to_parcel_inner(self, parcel, flags):
        with self._lock():
            data = self._parcelled
            if data is not None:
                if _parcels().is_empty_parcel(data):
                    parcel.writeInt(0)
                else:
                    length = data.dataSize()
                    parcel.writeInt(length)
                    parcel.writeInt(_BUNDLE_MAGIC_NATIVE if self._parcelled_by_native else _BUNDLE_MAGIC)
                    parcel.appendFrom(data, 0, length)
                return
            values = self._mmap
        if not len(values):
            parcel.writeInt(0)
            return
        length_position = parcel.dataPosition()
        parcel.writeInt(-1)
        parcel.writeInt(_BUNDLE_MAGIC)
        start = parcel.dataPosition()
        parcel._write_array_map(values)
        end = parcel.dataPosition()
        parcel.setDataPosition(length_position)
        parcel.writeInt(end - start)
        parcel.setDataPosition(end)

    def _unparcel(self, itemwise=False):
        with self._lock():
            source = self._parcelled
            if source is not None:
                if not self._owns_lazy_values:
                    raise _exception('java.lang.IllegalStateException')
                self._initialize_from_parcel(source, True, self._parcelled_by_native)
            if itemwise and self._lazy_values:
                for key in list(dict.keys(self._mmap)):
                    self._unwrap_lazy(key, None, ())

    def _initialize_from_parcel(self, parcel, owns, native):
        parcels = _parcels()
        if parcels.is_empty_parcel(parcel):
            self._mmap = _ArrayMap()
            self._parcelled_by_native = False
            self._parcelled = None
            return
        count = parcel.readInt()
        if count < 0:
            return
        values = self._mmap
        dict.clear(values)
        lazy = [0]
        try:
            parcel._read_array_map(values, count, not native, owns, self._class_loader, lazy)
        finally:
            if owns and lazy[0] == 0:
                parcels.recycle_parcel(parcel)
            self._lazy_values = lazy[0]
            self._parcelled_by_native = False
            self._mmap = values
            self._parcelled = None

    def _unwrap_lazy(self, key, java, item_types):
        values = self._mmap
        value = dict.get(values, key)
        if not isinstance(value, _parcels().LazyValue):
            return value
        value = value.apply(java, item_types)
        dict.__setitem__(values, key, value)
        self._lazy_values -= 1
        return value

    def _value(self, key, java=None, item_types=()):
        values = self._map
        if not dict.__contains__(values, key):
            return None
        value = dict.__getitem__(values, key)
        if isinstance(value, _parcels().LazyValue):
            with self._lock():
                value = self._unwrap_lazy(key, java, item_types)
        return value

    def _copy_internal(self, source, deep):
        with source._lock():
            parcelled = source._parcelled
            if parcelled is not None:
                parcels = _parcels()
                if parcels.is_empty_parcel(parcelled):
                    self._parcelled = parcelled
                    self._parcelled_by_native = False
                else:
                    copy = parcels.Parcel.obtain()
                    copy.appendFrom(parcelled, 0, parcelled.dataSize())
                    copy.setDataPosition(0)
                    self._parcelled = copy
                    self._parcelled_by_native = source._parcelled_by_native
                self._mmap = _ArrayMap()
            else:
                self._parcelled = None
                self._parcelled_by_native = False
                if deep:
                    self._mmap = _ArrayMap()
                    for key, value in source._mmap._items():
                        dict.__setitem__(self._mmap, key, _deep_copy(value))
                else:
                    self._mmap = _ArrayMap(source._mmap)
                self._owns_lazy_values = False
                source._owns_lazy_values = False
            self._lazy_values = source._lazy_values
            self._class_loader = source._class_loader

    def _put(self, key, value):
        self._map[key] = value

    def _put_all(self, source):
        source._unparcel()
        values = self._map
        for key, value in source._mmap._items():
            values[key] = value
        self._owns_lazy_values = False
        source._owns_lazy_values = False

    def _remove(self, key):
        values = self._map
        if dict.__contains__(values, key):
            del values[key]

    def _primitive(self, key, default, class_name, java_name):
        value = self._value(key)
        if value is None:
            return default
        java = jvm.find_class(java_name)
        if _matches(value, java):
            return value
        _type_warning(key, value, class_name, default, _cast_failure(value, java, java_name))
        return default

    def _reference(self, key, class_name, java_name):
        value = self._value(key)
        if value is None:
            return None
        java = _java(java_name)
        if _matches(value, java):
            return value
        _type_warning(key, value, class_name, _NO_DEFAULT, _cast_failure(value, java, java_name))
        return None

    def _typed(self, key, java, class_name, item_types=()):
        try:
            value = self._value(key, java, item_types)
        except BadTypeParcelableException as error:
            _type_warning(key, None, class_name, _NO_DEFAULT, error)
            return None
        if value is None or _matches(value, java):
            return value
        _type_warning(key, None, class_name, _NO_DEFAULT, _class_cast(value, java))
        return None

    def _get_as(self, key, clazz):
        java = _require_class(clazz)
        return self._typed(key, java, java.getCanonicalName())

    def _get_array_of(self, key, clazz):
        java = _require_class(clazz)
        return self._typed(key, _java('[Ljava.lang.Object;'), java.getCanonicalName() + '[]', (java,))

    def _get_container_of(self, key, clazz, container, label):
        java = _require_class(clazz)
        return self._typed(key, jvm.require_class(container), '%s<%s>' % (label, java.getCanonicalName()), (java,))

    def isParcelled(self):
        return self._parcelled is not None

    def isEmptyParcel(self):
        return self._parcelled is not None and _parcels().is_empty_parcel(self._parcelled)

    def setClassLoader(self, loader):
        self._class_loader = loader

    def getClassLoader(self):
        return self._class_loader

    def size(self):
        return len(self._map)

    def isEmpty(self):
        return not len(self._map)

    def clear(self):
        self._map.clear()

    def containsKey(self, key):
        return dict.__contains__(self._map, key)

    def get(self, key):
        return self._value(key)

    def remove(self, key):
        self._remove(key)

    def putAll(self, bundle):
        self._put_all(bundle)

    def keySet(self):
        return self._map.keySet()

    def putBoolean(self, key, value):
        self._put(key, bool(value))

    def putInt(self, key, value):
        self._put(key, _core().Integer(value))

    def putLong(self, key, value):
        self._put(key, _core().Long(value))

    def putDouble(self, key, value):
        self._put(key, _core().Double(value))

    def putString(self, key, value):
        self._put(key, value)

    def putBooleanArray(self, key, value):
        self._put(key, _java_array(value, 'boolean'))

    def putIntArray(self, key, value):
        self._put(key, _java_array(value, 'int'))

    def putLongArray(self, key, value):
        self._put(key, _java_array(value, 'long'))

    def putDoubleArray(self, key, value):
        self._put(key, _java_array(value, 'double'))

    def putStringArray(self, key, value):
        self._put(key, _java_array(value, 'java.lang.String'))

    def getBoolean(self, key, default=False):
        return self._primitive(key, default, 'Boolean', 'java.lang.Boolean')

    def getInt(self, key, default=0):
        return self._primitive(key, default, 'Integer', 'java.lang.Integer')

    def getLong(self, key, default=0):
        return self._primitive(key, default, 'Long', 'java.lang.Long')

    def getDouble(self, key, default=0.0):
        return self._primitive(key, default, 'Double', 'java.lang.Double')

    def getString(self, key, *default):
        value = self._reference(key, 'String', 'java.lang.String')
        return default[0] if value is None and default else value

    def getBooleanArray(self, key):
        return self._reference(key, 'boolean[]', '[Z')

    def getIntArray(self, key):
        return self._reference(key, 'int[]', '[I')

    def getLongArray(self, key):
        return self._reference(key, 'long[]', '[J')

    def getDoubleArray(self, key):
        return self._reference(key, 'double[]', '[D')

    def getStringArray(self, key):
        return self._reference(key, 'String[]', '[Ljava.lang.String;')


class _BundleCreator(Parcelable.Creator):
    def createFromParcel(self, source):
        return source.readBundle()

    def newArray(self, size):
        return jvm.array_type(Bundle)(int(size))


class _PersistableBundleCreator(Parcelable.Creator):
    def createFromParcel(self, source):
        return source.readPersistableBundle()

    def newArray(self, size):
        return jvm.array_type(PersistableBundle)(int(size))


@java_class('android.os.Bundle')
class Bundle(BaseBundle, Cloneable, Parcelable):
    EMPTY = None
    CREATOR = _BundleCreator()

    def __init__(self, *arguments):
        BaseBundle.__init__(self)
        self._flags = _FLAG_HAS_FDS_KNOWN | _FLAG_ALLOW_FDS
        if not arguments:
            return
        if len(arguments) != 1:
            raise TypeError('No overload of android.os.Bundle.<init> matches %d argument(s)' % len(arguments))
        source = arguments[0]
        if isinstance(source, Bundle):
            self._copy_internal(source, False)
            self._flags = source._flags
        elif isinstance(source, PersistableBundle):
            self._copy_internal(source, False)
        elif isinstance(source, int) and not isinstance(source, bool):
            return
        elif source is not None:
            self._class_loader = source

    @staticmethod
    def _blank():
        bundle = Bundle.__new__(Bundle)
        bundle._init_state(None, 0)
        return bundle

    @staticmethod
    def _from_parcel(parcel, length):
        bundle = Bundle._blank()
        bundle._read_from_parcel_inner(parcel, length)
        bundle._flags = _FLAG_ALLOW_FDS
        bundle._prefill_has_fds()
        return bundle

    @staticmethod
    def forPair(key, value):
        bundle = Bundle(1)
        bundle.putString(key, value)
        return bundle

    def _prefill_has_fds(self):
        if self._parcelled is not None:
            if self._parcelled.hasFileDescriptors():
                self._flags |= _FLAG_HAS_FDS | _FLAG_HAS_FDS_KNOWN
            else:
                self._flags |= _FLAG_HAS_FDS_KNOWN

    def _put_tracking(self, key, value):
        self._put(key, value)
        self._flags &= ~_FLAG_HAS_FDS_KNOWN

    def clone(self):
        return Bundle(self)

    def deepCopy(self):
        bundle = Bundle._blank()
        bundle._copy_internal(self, True)
        return bundle

    def clear(self):
        self._map.clear()
        self._flags = _FLAG_HAS_FDS_KNOWN | _FLAG_ALLOW_FDS

    def remove(self, key):
        self._remove(key)
        if self._flags & _FLAG_HAS_FDS:
            self._flags &= ~_FLAG_HAS_FDS_KNOWN

    def putAll(self, bundle):
        self._put_all(bundle)
        if not isinstance(bundle, Bundle):
            return
        if bundle._flags & _FLAG_HAS_FDS:
            self._flags |= _FLAG_HAS_FDS
        if not bundle._flags & _FLAG_HAS_FDS_KNOWN:
            self._flags &= ~_FLAG_HAS_FDS_KNOWN

    def setAllowFds(self, allow):
        previous = bool(self._flags & _FLAG_ALLOW_FDS)
        if allow:
            self._flags |= _FLAG_ALLOW_FDS
        else:
            self._flags &= ~_FLAG_ALLOW_FDS
        return previous

    def hasFileDescriptors(self):
        if not self._flags & _FLAG_HAS_FDS_KNOWN:
            data = self._parcelled
            found = _parcels().Parcel.hasFileDescriptors(data if data is not None else self._mmap)
            if found:
                self._flags |= _FLAG_HAS_FDS
            else:
                self._flags &= ~_FLAG_HAS_FDS
            self._flags |= _FLAG_HAS_FDS_KNOWN
        return bool(self._flags & _FLAG_HAS_FDS)

    def describeContents(self):
        return Parcelable.CONTENTS_FILE_DESCRIPTOR if self.hasFileDescriptors() else 0

    def writeToParcel(self, parcel, flags):
        previous = parcel.pushAllowFds(bool(self._flags & _FLAG_ALLOW_FDS))
        try:
            self._write_to_parcel_inner(parcel, flags)
        finally:
            parcel.restoreAllowFds(previous)

    def readFromParcel(self, parcel):
        self._read_from_parcel_inner(parcel, parcel.readInt())
        self._flags = _FLAG_ALLOW_FDS
        self._prefill_has_fds()

    def putByte(self, key, value):
        self._put(key, _core().Byte(value))

    def putChar(self, key, value):
        self._put(key, value if isinstance(value, str) else chr(int(value) & 0xffff))

    def putShort(self, key, value):
        self._put(key, _core().Short(value))

    def putFloat(self, key, value):
        self._put(key, _core().Float(value))

    def putCharSequence(self, key, value):
        self._put(key, value)

    def putParcelable(self, key, value):
        self._put_tracking(key, value)

    def putSize(self, key, value):
        self._put(key, value)

    def putSizeF(self, key, value):
        self._put(key, value)

    def putParcelableArray(self, key, value):
        self._put_tracking(key, _java_array(value, 'android.os.Parcelable'))

    def putParcelableArrayList(self, key, value):
        self._put_tracking(key, _java_list(value))

    def putParcelableList(self, key, value):
        self._put_tracking(key, value)

    def putSparseParcelableArray(self, key, value):
        self._put_tracking(key, value)

    def putIntegerArrayList(self, key, value):
        self._put(key, _java_list(value))

    def putStringArrayList(self, key, value):
        self._put(key, _java_list(value))

    def putCharSequenceArrayList(self, key, value):
        self._put(key, _java_list(value))

    def putSerializable(self, key, value):
        self._put(key, value)

    def putByteArray(self, key, value):
        self._put(key, _java_array(value, 'byte'))

    def putShortArray(self, key, value):
        self._put(key, _java_array(value, 'short'))

    def putCharArray(self, key, value):
        self._put(key, _java_array(value, 'char'))

    def putFloatArray(self, key, value):
        self._put(key, _java_array(value, 'float'))

    def putCharSequenceArray(self, key, value):
        self._put(key, _java_array(value, 'java.lang.CharSequence'))

    def putBundle(self, key, value):
        self._put(key, value)

    def putBinder(self, key, value):
        self._put(key, value)

    def getByte(self, key, default=0):
        return self._primitive(key, default, 'Byte', 'java.lang.Byte')

    def getChar(self, key, default='\x00'):
        return self._primitive(key, default, 'Character', 'java.lang.Character')

    def getShort(self, key, default=0):
        return self._primitive(key, default, 'Short', 'java.lang.Short')

    def getFloat(self, key, *default):
        return self._primitive(key, default[0] if default else _core().Float32(0.0), 'Float', 'java.lang.Float')

    def getCharSequence(self, key, *default):
        value = self._reference(key, 'CharSequence', 'java.lang.CharSequence')
        return default[0] if value is None and default else value

    def getSize(self, key):
        return self._reference(key, 'Size', 'android.util.Size')

    def getSizeF(self, key):
        return self._reference(key, 'SizeF', 'android.util.SizeF')

    def getBundle(self, key):
        return self._reference(key, 'Bundle', 'android.os.Bundle')

    def getBinder(self, key):
        return self._reference(key, 'IBinder', 'android.os.IBinder')

    def getParcelable(self, key, *clazz):
        if clazz:
            return self._get_as(key, clazz[0])
        return self._reference(key, 'Parcelable', 'android.os.Parcelable')

    def getParcelableArray(self, key, *clazz):
        if clazz:
            return self._get_array_of(key, clazz[0])
        return self._reference(key, 'Parcelable[]', '[Landroid.os.Parcelable;')

    def getParcelableArrayList(self, key, *clazz):
        if clazz:
            return self._get_container_of(key, clazz[0], 'java.util.ArrayList', 'ArrayList')
        return self._reference(key, 'ArrayList', 'java.util.ArrayList')

    def getSparseParcelableArray(self, key, *clazz):
        if clazz:
            return self._get_container_of(key, clazz[0], 'android.util.SparseArray', 'SparseArray')
        return self._reference(key, 'SparseArray', 'android.util.SparseArray')

    def getSerializable(self, key, *clazz):
        if clazz:
            return self._get_as(key, clazz[0])
        return self._reference(key, 'Serializable', 'java.io.Serializable')

    def getIntegerArrayList(self, key):
        return self._reference(key, 'ArrayList<Integer>', 'java.util.ArrayList')

    def getStringArrayList(self, key):
        return self._reference(key, 'ArrayList<String>', 'java.util.ArrayList')

    def getCharSequenceArrayList(self, key):
        return self._reference(key, 'ArrayList<CharSequence>', 'java.util.ArrayList')

    def getByteArray(self, key):
        return self._reference(key, 'byte[]', '[B')

    def getShortArray(self, key):
        return self._reference(key, 'short[]', '[S')

    def getCharArray(self, key):
        return self._reference(key, 'char[]', '[C')

    def getFloatArray(self, key):
        return self._reference(key, 'float[]', '[F')

    def getCharSequenceArray(self, key):
        return self._reference(key, 'CharSequence[]', '[Ljava.lang.CharSequence;')

    def toString(self):
        with self._lock():
            if self._parcelled is not None:
                if _parcels().is_empty_parcel(self._parcelled):
                    return 'Bundle[EMPTY_PARCEL]'
                return 'Bundle[mParcelledData.dataSize=%d]' % self._parcelled.dataSize()
            return 'Bundle[' + _map_string(self, self._mmap) + ']'


@java_class('android.os.PersistableBundle')
class PersistableBundle(BaseBundle, Cloneable, Parcelable):
    EMPTY = None
    CREATOR = _PersistableBundleCreator()

    def __init__(self, *arguments):
        BaseBundle.__init__(self)
        self._flags = _FLAG_DEFUSABLE
        if not arguments:
            return
        if len(arguments) != 1:
            raise TypeError('No overload of android.os.PersistableBundle.<init> matches %d argument(s)' % len(arguments))
        source = arguments[0]
        if isinstance(source, PersistableBundle):
            self._copy_internal(source, False)
            self._flags = source._flags
        elif isinstance(source, Bundle):
            self._adopt(source)
        elif source is None:
            raise _exception('java.lang.NullPointerException', None)
        elif not isinstance(source, int) or isinstance(source, bool):
            raise TypeError('No overload of android.os.PersistableBundle.<init> accepts %s' % _class_name(source))

    @staticmethod
    def _from_parcel(parcel, length):
        bundle = PersistableBundle.__new__(PersistableBundle)
        bundle._init_state(None, _FLAG_DEFUSABLE)
        bundle._read_from_parcel_inner(parcel, length)
        return bundle

    def _adopt(self, bundle):
        bundle._unparcel(True)
        self._put_all(bundle)
        for key, value in self._map._items():
            if isinstance(value, Bundle):
                dict.__setitem__(self._map, key, PersistableBundle(value))
            elif not _persistable(value):
                raise _exception('java.lang.IllegalArgumentException', 'Bad value in PersistableBundle key=%s value=%s' % (_string(key), _string(value)))

    def clone(self):
        return PersistableBundle(self)

    def deepCopy(self):
        bundle = PersistableBundle.__new__(PersistableBundle)
        bundle._init_state(None, 0)
        bundle._copy_internal(self, True)
        return bundle

    def describeContents(self):
        return 0

    def writeToParcel(self, parcel, flags):
        previous = parcel.pushAllowFds(False)
        try:
            self._write_to_parcel_inner(parcel, flags)
        finally:
            parcel.restoreAllowFds(previous)

    def putPersistableBundle(self, key, value):
        self._put(key, value)

    def getPersistableBundle(self, key):
        return self._reference(key, 'Bundle', 'android.os.PersistableBundle')

    def toString(self):
        with self._lock():
            if self._parcelled is not None:
                if _parcels().is_empty_parcel(self._parcelled):
                    return 'PersistableBundle[EMPTY_PARCEL]'
                return 'PersistableBundle[mParcelledData.dataSize=%d]' % self._parcelled.dataSize()
            return 'PersistableBundle[' + _map_string(self, self._mmap) + ']'


Bundle.EMPTY = Bundle()
Bundle.EMPTY._map = _ArrayMap(None, True)
PersistableBundle.EMPTY = PersistableBundle()
PersistableBundle.EMPTY._map = _ArrayMap(None, True)


def _java_divide(value, divisor):
    quotient = abs(value) // abs(divisor)
    return quotient if (value >= 0) == (divisor > 0) else -quotient


def _java_remainder(value, divisor):
    return value - _java_divide(value, divisor) * divisor


def _file(path):
    from onegram.emulation.java_io import File
    return File(path)


def _path_of(file):
    return os.path.realpath(file.getAbsolutePath())


@java_class('android.os.Environment')
class Environment(JavaObject):
    DIRECTORY_MUSIC = 'Music'
    DIRECTORY_PODCASTS = 'Podcasts'
    DIRECTORY_RINGTONES = 'Ringtones'
    DIRECTORY_ALARMS = 'Alarms'
    DIRECTORY_NOTIFICATIONS = 'Notifications'
    DIRECTORY_PICTURES = 'Pictures'
    DIRECTORY_MOVIES = 'Movies'
    DIRECTORY_DOWNLOADS = 'Download'
    DIRECTORY_DCIM = 'DCIM'
    DIRECTORY_DOCUMENTS = 'Documents'
    DIRECTORY_SCREENSHOTS = 'Screenshots'
    DIRECTORY_AUDIOBOOKS = 'Audiobooks'
    DIRECTORY_RECORDINGS = 'Recordings'
    MEDIA_UNKNOWN = 'unknown'
    MEDIA_REMOVED = 'removed'
    MEDIA_UNMOUNTED = 'unmounted'
    MEDIA_CHECKING = 'checking'
    MEDIA_NOFS = 'nofs'
    MEDIA_MOUNTED = 'mounted'
    MEDIA_MOUNTED_READ_ONLY = 'mounted_ro'
    MEDIA_SHARED = 'shared'
    MEDIA_BAD_REMOVAL = 'bad_removal'
    MEDIA_UNMOUNTABLE = 'unmountable'
    MEDIA_EJECTING = 'ejecting'
    _STANDARD_DIRECTORIES = ('Music', 'Podcasts', 'Ringtones', 'Alarms', 'Notifications', 'Pictures', 'Movies', 'Download', 'DCIM', 'Documents',
                             'Audiobooks', 'Recordings')

    @staticmethod
    def _external_root():
        from onegram import paths
        return paths.get('files')

    @staticmethod
    def _directory(variable, default):
        value = os.environ.get(variable)
        return _file(value if value else default)

    @staticmethod
    def _volume_state():
        root = Environment._external_root()
        if not os.path.isdir(root):
            return Environment.MEDIA_REMOVED
        if not os.access(root, os.W_OK):
            return Environment.MEDIA_MOUNTED_READ_ONLY
        return Environment.MEDIA_MOUNTED

    @staticmethod
    def _on_volume(file):
        root = os.path.realpath(Environment._external_root())
        path = _path_of(file)
        return path == root or path.startswith(root.rstrip(os.sep) + os.sep)

    @staticmethod
    def _require_volume(file):
        if not Environment._on_volume(file):
            raise _exception('java.lang.IllegalArgumentException', 'Failed to find storage device at ' + file.toString())

    @staticmethod
    def getRootDirectory():
        return Environment._directory('ANDROID_ROOT', '/system')

    @staticmethod
    def getStorageDirectory():
        return _file(os.path.dirname(os.path.realpath(Environment._external_root())))

    @staticmethod
    def getDataDirectory():
        from onegram import paths
        return _file(paths.get('data'))

    @staticmethod
    def getDownloadCacheDirectory():
        from onegram import paths
        return _file(paths.get('cache'))

    @staticmethod
    def getExternalStorageDirectory():
        return _file(Environment._external_root())

    @staticmethod
    def getExternalStoragePublicDirectory(kind):
        from onegram.emulation.java_io import File
        return File(Environment._external_root(), kind)

    @staticmethod
    def isStandardDirectory(directory):
        return directory in Environment._STANDARD_DIRECTORIES

    @staticmethod
    def getExternalStorageState(*path):
        if path:
            return Environment._volume_state() if Environment._on_volume(path[0]) else Environment.MEDIA_UNKNOWN
        return Environment._volume_state()

    @staticmethod
    def getStorageState(path):
        return Environment.getExternalStorageState(path)

    @staticmethod
    def isExternalStorageRemovable(*path):
        if path:
            Environment._require_volume(path[0])
        return False

    @staticmethod
    def isExternalStorageEmulated(*path):
        if path:
            Environment._require_volume(path[0])
        return True

    @staticmethod
    def isExternalStorageLegacy(*path):
        if path:
            Environment._require_volume(path[0])
        return False

    @staticmethod
    def isExternalStorageManager(*path):
        if path:
            Environment._require_volume(path[0])
        return False


@java_class('android.os.UserHandle')
class UserHandle(Parcelable):
    PER_USER_RANGE = _PER_USER_RANGE
    USER_ALL = -1
    USER_CURRENT = -2
    USER_CURRENT_OR_SELF = -3
    USER_NULL = -10000
    USER_SYSTEM = 0
    MIN_SECONDARY_USER_ID = 10
    ALL = None
    CURRENT = None
    CURRENT_OR_SELF = None
    SYSTEM = None
    CREATOR = None

    def __init__(self, handle):
        self._handle = int(handle)

    @staticmethod
    def of(user_id):
        user_id = int(user_id)
        if user_id == UserHandle.USER_SYSTEM:
            return UserHandle.SYSTEM
        if user_id == UserHandle.USER_ALL:
            return UserHandle.ALL
        if user_id == UserHandle.USER_CURRENT:
            return UserHandle.CURRENT
        if user_id == UserHandle.USER_CURRENT_OR_SELF:
            return UserHandle.CURRENT_OR_SELF
        return UserHandle(user_id)

    @staticmethod
    def getUserId(uid):
        return _java_divide(int(uid), _PER_USER_RANGE)

    @staticmethod
    def getAppId(uid):
        return _java_remainder(int(uid), _PER_USER_RANGE)

    @staticmethod
    def _uid_of(user_id, app_id):
        return int(user_id) * _PER_USER_RANGE + _java_remainder(int(app_id), _PER_USER_RANGE)

    @staticmethod
    def getUserHandleForUid(uid):
        return UserHandle.of(UserHandle.getUserId(uid))

    @staticmethod
    def myUserId():
        return UserHandle.getUserId(Process.myUid())

    @staticmethod
    def getCallingUserId():
        from onegram.emulation.android_os_extra import Binder
        return UserHandle.getUserId(Binder.getCallingUid())

    @staticmethod
    def isApp(uid):
        if int(uid) <= 0:
            return False
        app_id = UserHandle.getAppId(uid)
        return Process.FIRST_APPLICATION_UID <= app_id <= Process.LAST_APPLICATION_UID

    @staticmethod
    def isIsolated(uid):
        if int(uid) <= 0:
            return False
        app_id = UserHandle.getAppId(uid)
        return Process.FIRST_ISOLATED_UID <= app_id <= Process.LAST_ISOLATED_UID or Process.FIRST_APP_ZYGOTE_ISOLATED_UID <= app_id <= Process.LAST_APP_ZYGOTE_ISOLATED_UID

    @staticmethod
    def isSameUser(first, second):
        return UserHandle.getUserId(first) == UserHandle.getUserId(second)

    @staticmethod
    def isSameApp(first, second):
        return UserHandle.getAppId(first) == UserHandle.getAppId(second)

    def writeToParcel(self, parcel, *flags):
        parcel.writeInt(UserHandle.USER_NULL if self is None else self._handle)

    @staticmethod
    def readFromParcel(parcel):
        handle = parcel.readInt()
        return UserHandle(handle) if handle != UserHandle.USER_NULL else None

    def getIdentifier(self):
        return self._handle

    def isSystem(self):
        return self._handle == UserHandle.USER_SYSTEM

    def isOwner(self):
        return self._handle == UserHandle.USER_SYSTEM

    def _uid_for(self, app_id):
        return UserHandle._uid_of(self._handle, app_id)

    def describeContents(self):
        return 0

    def toString(self):
        return 'UserHandle{' + str(self._handle) + '}'

    def equals(self, other):
        return isinstance(other, UserHandle) and other._handle == self._handle

    def hashCode(self):
        return self._handle


UserHandle.getUid = jvm.StaticOrInstance(UserHandle._uid_of, UserHandle._uid_for, (1,))
UserHandle.ALL = UserHandle(UserHandle.USER_ALL)
UserHandle.CURRENT = UserHandle(UserHandle.USER_CURRENT)
UserHandle.CURRENT_OR_SELF = UserHandle(UserHandle.USER_CURRENT_OR_SELF)
UserHandle.SYSTEM = UserHandle(UserHandle.USER_SYSTEM)
UserHandle.CREATOR = _Creator(lambda: UserHandle, lambda source: UserHandle(source.readInt()))


class _SchedParam(ctypes.Structure):
    _fields_ = [('sched_priority', ctypes.c_int), ('opaque', ctypes.c_char * 4)]


class _ThreadScheduler(object):
    _library = []

    @staticmethod
    def _libc():
        if not _ThreadScheduler._library:
            library = ctypes.CDLL(ctypes.util.find_library('c') or None, use_errno=True)
            library.pthread_getschedparam.argtypes = (ctypes.c_void_p, ctypes.POINTER(ctypes.c_int), ctypes.POINTER(_SchedParam))
            library.pthread_setschedparam.argtypes = (ctypes.c_void_p, ctypes.c_int, ctypes.POINTER(_SchedParam))
            _ThreadScheduler._library.append(library)
        return _ThreadScheduler._library[0]

    @staticmethod
    def thread_id(thread):
        if _LINUX:
            return thread.native_id if thread.native_id is not None else -1
        return (thread.ident or 0) & 0x7fffffff

    @staticmethod
    def find(tid):
        for thread in threading.enumerate():
            if _ThreadScheduler.thread_id(thread) == tid:
                return thread
        return None

    @staticmethod
    def _error(code, tid):
        if code == 22:
            return _exception('java.lang.IllegalArgumentException', 'Invalid argument: %d' % tid)
        if code == 3:
            return _exception('java.lang.IllegalArgumentException', 'Given thread %d does not exist' % tid)
        if code in (1, 13):
            return _exception('java.lang.SecurityException', 'No permission to modify given thread %d' % tid)
        return _exception('java.lang.RuntimeException', 'Unknown error')

    @staticmethod
    def _host_errno(error):
        import errno
        return {errno.EINVAL: 22, errno.ESRCH: 3, errno.EPERM: 1, errno.EACCES: 13}.get(error.errno, error.errno)

    @staticmethod
    def set_priority(tid, priority):
        priority = max(-20, min(19, int(priority)))
        if _LINUX:
            try:
                os.setpriority(os.PRIO_PROCESS, tid, priority)
            except OSError as error:
                raise _ThreadScheduler._error(_ThreadScheduler._host_errno(error), tid)
            thread = _ThreadScheduler.find(tid)
            if thread is not None:
                jthreads.state(thread).nice = priority
            return
        thread = _ThreadScheduler.find(tid)
        if thread is None:
            raise _ThreadScheduler._error(3, tid)
        library = _ThreadScheduler._libc()
        policy = ctypes.c_int()
        parameters = _SchedParam()
        handle = ctypes.c_void_p(thread.ident)
        code = library.pthread_getschedparam(handle, ctypes.byref(policy), ctypes.byref(parameters))
        if code == 0:
            low = library.sched_get_priority_min(policy.value)
            high = library.sched_get_priority_max(policy.value)
            middle = (low + high) // 2
            parameters.sched_priority = max(low, min(high, int(round(middle - priority * (high - middle) / 20.0))))
            code = library.pthread_setschedparam(handle, policy.value, ctypes.byref(parameters))
        if code != 0:
            import errno
            raise _ThreadScheduler._error({errno.EINVAL: 22, errno.ESRCH: 3, errno.EPERM: 1}.get(code, code), tid)
        jthreads.state(thread).nice = priority

    @staticmethod
    def get_priority(tid):
        if _LINUX:
            try:
                return os.getpriority(os.PRIO_PROCESS, tid)
            except OSError as error:
                raise _ThreadScheduler._error(_ThreadScheduler._host_errno(error), tid)
        thread = _ThreadScheduler.find(tid)
        if thread is None:
            raise _ThreadScheduler._error(3, tid)
        return jthreads.state(thread).nice


_LINUX_SIGNALS = {1: 'SIGHUP', 2: 'SIGINT', 3: 'SIGQUIT', 4: 'SIGILL', 5: 'SIGTRAP', 6: 'SIGABRT', 7: 'SIGBUS', 8: 'SIGFPE', 9: 'SIGKILL',
                  10: 'SIGUSR1', 11: 'SIGSEGV', 12: 'SIGUSR2', 13: 'SIGPIPE', 14: 'SIGALRM', 15: 'SIGTERM', 17: 'SIGCHLD', 18: 'SIGCONT',
                  19: 'SIGSTOP', 20: 'SIGTSTP', 21: 'SIGTTIN', 22: 'SIGTTOU', 23: 'SIGURG', 24: 'SIGXCPU', 25: 'SIGXFSZ', 26: 'SIGVTALRM',
                  27: 'SIGPROF', 28: 'SIGWINCH', 29: 'SIGIO', 31: 'SIGSYS'}


def _dump_thread_traces():
    import faulthandler
    import io
    import tempfile
    with tempfile.TemporaryFile() as target:
        faulthandler.dump_traceback(target, all_threads=True)
        target.seek(0)
        text = io.TextIOWrapper(target, encoding='utf-8', errors='replace').read()
    _log().i('Process', 'Wrote stack traces of pid %d\n%s' % (os.getpid(), text))


@java_class('android.os.Process')
class Process(JavaObject):
    ROOT_UID = 0
    SYSTEM_UID = 1000
    PHONE_UID = 1001
    BLUETOOTH_UID = 1002
    LOG_UID = 1007
    WIFI_UID = 1010
    MEDIA_UID = 1013
    DRM_UID = 1019
    SDCARD_RW_GID = 1015
    VPN_UID = 1016
    KEYSTORE_UID = 1017
    CREDSTORE_UID = 1076
    NFC_UID = 1027
    CLAT_UID = 1029
    MEDIA_RW_GID = 1023
    PACKAGE_INFO_GID = 1032
    SHARED_RELRO_UID = 1037
    AUDIOSERVER_UID = 1041
    CAMERASERVER_UID = 1047
    WEBVIEW_ZYGOTE_UID = 1053
    OTA_UPDATE_UID = 1061
    STATSD_UID = 1066
    INCIDENTD_UID = 1067
    SE_UID = 1068
    NETWORK_STACK_UID = 1073
    FSVERITY_CERT_UID = 1075
    EXT_DATA_RW_GID = 1078
    EXT_OBB_RW_GID = 1079
    UWB_UID = 1083
    SHELL_UID = 2000
    NOBODY_UID = 9999
    FIRST_APPLICATION_UID = 10000
    LAST_APPLICATION_UID = 19999
    FIRST_APPLICATION_CACHE_GID = 20000
    LAST_APPLICATION_CACHE_GID = 29999
    FIRST_SDK_SANDBOX_UID = 20000
    LAST_SDK_SANDBOX_UID = 29999
    FIRST_SHARED_APPLICATION_GID = 50000
    LAST_SHARED_APPLICATION_GID = 59999
    FIRST_APP_ZYGOTE_ISOLATED_UID = 90000
    LAST_APP_ZYGOTE_ISOLATED_UID = 98999
    FIRST_ISOLATED_UID = 99000
    LAST_ISOLATED_UID = 99999
    INVALID_UID = -1
    INVALID_PID = -1
    SIGNAL_QUIT = 3
    SIGNAL_KILL = 9
    SIGNAL_USR1 = 10
    THREAD_PRIORITY_DEFAULT = 0
    THREAD_PRIORITY_LOWEST = 19
    THREAD_PRIORITY_BACKGROUND = 10
    THREAD_PRIORITY_FOREGROUND = -2
    THREAD_PRIORITY_DISPLAY = -4
    THREAD_PRIORITY_URGENT_DISPLAY = -8
    THREAD_PRIORITY_VIDEO = -10
    THREAD_PRIORITY_AUDIO = -16
    THREAD_PRIORITY_URGENT_AUDIO = -19
    THREAD_PRIORITY_MORE_FAVORABLE = -1
    THREAD_PRIORITY_LESS_FAVORABLE = 1

    @staticmethod
    def myPid():
        return os.getpid()

    @staticmethod
    def myPpid():
        return os.getppid()

    @staticmethod
    def myTid():
        return _ThreadScheduler.thread_id(threading.current_thread())

    @staticmethod
    def myUid():
        return _APPLICATION_UID

    @staticmethod
    def myUserHandle():
        return UserHandle.of(UserHandle.getUserId(Process.myUid()))

    @staticmethod
    def myProcessName():
        from onegram.emulation import telegram_core
        return telegram_core.application_context().getPackageName()

    @staticmethod
    def is64Bit():
        return struct.calcsize('P') == 8

    @staticmethod
    def isApplicationUid(uid):
        return UserHandle.isApp(uid)

    @staticmethod
    def isIsolated(*uid):
        return UserHandle.isIsolated(uid[0] if uid else Process.myUid())

    @staticmethod
    def isIsolatedUid(uid):
        return UserHandle.isIsolated(uid)

    @staticmethod
    def isSdkSandbox():
        return Process.isSdkSandboxUid(Process.myUid())

    @staticmethod
    def isSdkSandboxUid(uid):
        app_id = UserHandle.getAppId(uid)
        return Process.FIRST_SDK_SANDBOX_UID <= app_id <= Process.LAST_SDK_SANDBOX_UID

    @staticmethod
    def getAppUidForSdkSandboxUid(uid):
        return int(uid) - (Process.FIRST_SDK_SANDBOX_UID - Process.FIRST_APPLICATION_UID)

    @staticmethod
    def toSdkSandboxUid(uid):
        return int(uid) + (Process.FIRST_SDK_SANDBOX_UID - Process.FIRST_APPLICATION_UID)

    @staticmethod
    def isCoreUid(uid):
        return 0 <= UserHandle.getAppId(uid) < Process.FIRST_APPLICATION_UID

    @staticmethod
    def supportsProcesses():
        return True

    @staticmethod
    def getElapsedCpuTime():
        return time.process_time_ns() // 1000000

    @staticmethod
    def getStartElapsedRealtime():
        return _START_ELAPSED

    @staticmethod
    def getStartUptimeMillis():
        return _START_UPTIME

    @staticmethod
    def getStartRequestedElapsedRealtime():
        return _START_ELAPSED

    @staticmethod
    def getStartRequestedUptimeMillis():
        return _START_UPTIME

    @staticmethod
    def _numeric_id(name):
        if name and '0' <= name[0] <= '9':
            digits = ''
            for character in name:
                if not '0' <= character <= '9':
                    break
                digits += character
            value = int(digits)
            if value > 0:
                return value
        return -1

    @staticmethod
    def getUidForName(name):
        import pwd
        try:
            return pwd.getpwnam(str(name)).pw_uid
        except KeyError:
            return Process._numeric_id(str(name))

    @staticmethod
    def getGidForName(name):
        import grp
        try:
            return grp.getgrnam(str(name)).gr_gid
        except KeyError:
            return Process._numeric_id(str(name))

    @staticmethod
    def setThreadPriority(*arguments):
        if len(arguments) == 1:
            tid, priority = Process.myTid(), int(arguments[0])
        else:
            tid, priority = int(arguments[0]), int(arguments[1])
        _ThreadScheduler.set_priority(tid, priority)

    @staticmethod
    def getThreadPriority(tid):
        return _ThreadScheduler.get_priority(int(tid))

    @staticmethod
    def killProcess(pid):
        Process.sendSignal(pid, Process.SIGNAL_KILL)

    @staticmethod
    def sendSignal(pid, signal):
        pid = int(pid)
        signal = int(signal)
        if pid <= 0:
            return
        _log().i('Process', 'Sending signal. PID: %d SIG: %d' % (pid, signal))
        if pid == os.getpid():
            if signal == Process.SIGNAL_QUIT:
                _dump_thread_traces()
                return
            if signal == Process.SIGNAL_USR1:
                import gc
                gc.collect()
                return
            raise _exception('java.lang.SecurityException', 'Plugins are not allowed to terminate the application')
        import signal as host_signals
        name = _LINUX_SIGNALS.get(signal)
        number = getattr(host_signals, name) if name is not None else signal
        try:
            os.kill(pid, number)
        except OSError:
            pass

    @staticmethod
    def killProcessQuiet(pid):
        Process.sendSignalQuiet(pid, Process.SIGNAL_KILL)

    @staticmethod
    def sendSignalQuiet(pid, signal):
        pid = int(pid)
        if pid <= 0:
            return
        if pid == os.getpid() and int(signal) not in (Process.SIGNAL_QUIT, Process.SIGNAL_USR1):
            raise _exception('java.lang.SecurityException', 'Plugins are not allowed to terminate the application')
        Process.sendSignal(pid, signal)


class _VibratorSegment(Parcelable):
    _TOKEN = 0

    def _check_duration(self, value, name):
        if value < 0:
            raise _exception('java.lang.IllegalArgumentException', name + ' must be >= 0, got ' + str(value))

    def _check_frequency(self, value, name):
        if value != value:
            raise _exception('java.lang.IllegalArgumentException', name + ' must not be NaN')
        if value in (float('inf'), float('-inf')):
            raise _exception('java.lang.IllegalArgumentException', name + ' must not be infinite')
        if value < 0:
            raise _exception('java.lang.IllegalArgumentException', name + ' must be >= 0, got ' + _core().float_string(value))

    def describeContents(self):
        return 0


def _check_range_int(value, lower, upper, name):
    if value < lower:
        raise _exception('java.lang.IllegalArgumentException', '%s is out of range of [%d, %d] (too low)' % (name, lower, upper))
    if value > upper:
        raise _exception('java.lang.IllegalArgumentException', '%s is out of range of [%d, %d] (too high)' % (name, lower, upper))


def _check_range_float(value, lower, upper, name):
    if value != value:
        raise _exception('java.lang.IllegalArgumentException', name + ' must not be NaN')
    if value < lower:
        raise _exception('java.lang.IllegalArgumentException', '%s is out of range of [%f, %f] (too low)' % (name, lower, upper))
    if value > upper:
        raise _exception('java.lang.IllegalArgumentException', '%s is out of range of [%f, %f] (too high)' % (name, lower, upper))


def _float32(value):
    return _core().Float32(jvm.float32(value))


@java_class('android.os.vibrator.StepSegment')
class StepSegment(_VibratorSegment):
    _TOKEN = 3
    CREATOR = None

    def __init__(self, amplitude, frequency, duration):
        self._amplitude = _float32(amplitude)
        self._frequency = _float32(frequency)
        self._duration = int(duration)

    def getAmplitude(self):
        return self._amplitude

    def getFrequencyHz(self):
        return self._frequency

    def getDuration(self):
        return self._duration

    def validate(self):
        self._check_frequency(self._frequency, 'frequencyHz')
        self._check_duration(self._duration, 'duration')
        if self._amplitude != VibrationEffect.DEFAULT_AMPLITUDE:
            _check_range_float(self._amplitude, 0.0, 1.0, 'amplitude')

    def writeToParcel(self, destination, flags):
        destination.writeInt(StepSegment._TOKEN)
        destination.writeFloat(self._amplitude)
        destination.writeFloat(self._frequency)
        destination.writeInt(self._duration)

    def equals(self, other):
        return isinstance(other, StepSegment) and other._amplitude == self._amplitude and other._frequency == self._frequency and other._duration == self._duration

    def hashCode(self):
        result = 1
        for item in (_core().Float(self._amplitude), _core().Float(self._frequency), self._duration):
            result = jcollections._int32(31 * result + jcollections.jhash(item))
        return result

    def toString(self):
        core = _core()
        return 'Step{amplitude=' + core.float_string(self._amplitude) + ', frequencyHz=' + core.float_string(self._frequency) + ', duration=' + str(self._duration) + '}'


@java_class('android.os.vibrator.PrebakedSegment')
class PrebakedSegment(_VibratorSegment):
    _TOKEN = 1
    CREATOR = None

    def __init__(self, effect, fallback, strength):
        self._effect = int(effect)
        self._fallback = bool(fallback)
        self._strength = int(strength)

    def getEffectId(self):
        return self._effect

    def getEffectStrength(self):
        return self._strength

    def shouldFallback(self):
        return self._fallback

    def getDuration(self):
        return -1

    def validate(self):
        if self._effect not in (VibrationEffect.EFFECT_CLICK, VibrationEffect.EFFECT_DOUBLE_CLICK, VibrationEffect.EFFECT_TICK, VibrationEffect.EFFECT_TEXTURE_TICK,
                                VibrationEffect.EFFECT_THUD, VibrationEffect.EFFECT_POP, VibrationEffect.EFFECT_HEAVY_CLICK):
            ringtones = VibrationEffect.RINGTONES
            if self._effect < ringtones[0] or self._effect > ringtones[-1]:
                raise _exception('java.lang.IllegalArgumentException', 'Unknown prebaked effect type (value=%d)' % self._effect)
        if self._strength not in (VibrationEffect.EFFECT_STRENGTH_LIGHT, VibrationEffect.EFFECT_STRENGTH_MEDIUM, VibrationEffect.EFFECT_STRENGTH_STRONG):
            raise _exception('java.lang.IllegalArgumentException', 'Unknown prebaked effect strength (value=%d)' % self._strength)

    def writeToParcel(self, destination, flags):
        destination.writeInt(PrebakedSegment._TOKEN)
        destination.writeInt(self._effect)
        destination.writeByte(1 if self._fallback else 0)
        destination.writeInt(self._strength)

    def equals(self, other):
        return isinstance(other, PrebakedSegment) and other._effect == self._effect and other._fallback == self._fallback and other._strength == self._strength

    def hashCode(self):
        result = 1
        for item in (self._effect, self._fallback, self._strength):
            result = jcollections._int32(31 * result + jcollections.jhash(item))
        return result

    def toString(self):
        return 'Prebaked{effect=' + VibrationEffect.effectIdToString(self._effect) + ', strength=' + VibrationEffect.effectStrengthToString(self._strength) + ', fallback=' + ('true' if self._fallback else 'false') + '}'


@java_class('android.os.vibrator.PrimitiveSegment')
class PrimitiveSegment(_VibratorSegment):
    _TOKEN = 2
    CREATOR = None

    def __init__(self, primitive, scale, delay):
        self._primitive = int(primitive)
        self._scale = _float32(scale)
        self._delay = int(delay)

    def getPrimitiveId(self):
        return self._primitive

    def getScale(self):
        return self._scale

    def getDelay(self):
        return self._delay

    def getDuration(self):
        return -1

    def validate(self):
        _check_range_int(self._primitive, VibrationEffect.Composition.PRIMITIVE_NOOP, VibrationEffect.Composition.PRIMITIVE_LOW_TICK, 'primitiveId')
        _check_range_float(self._scale, 0.0, 1.0, 'scale')
        self._check_duration(self._delay, 'delay')

    def writeToParcel(self, destination, flags):
        destination.writeInt(PrimitiveSegment._TOKEN)
        destination.writeInt(self._primitive)
        destination.writeFloat(self._scale)
        destination.writeInt(self._delay)

    def equals(self, other):
        return isinstance(other, PrimitiveSegment) and other._primitive == self._primitive and other._scale == self._scale and other._delay == self._delay

    def hashCode(self):
        result = 1
        for item in (self._primitive, _core().Float(self._scale), self._delay):
            result = jcollections._int32(31 * result + jcollections.jhash(item))
        return result

    def toString(self):
        return 'Primitive{primitive=' + VibrationEffect.Composition.primitiveToString(self._primitive) + ', scale=' + _core().float_string(self._scale) + ', delay=' + str(self._delay) + '}'


def _read_step(source):
    source.readInt()
    return StepSegment(source.readFloat(), source.readFloat(), source.readInt())


def _read_prebaked(source):
    source.readInt()
    effect = source.readInt()
    fallback = source.readByte() != 0
    return PrebakedSegment(effect, fallback, source.readInt())


def _read_primitive(source):
    source.readInt()
    return PrimitiveSegment(source.readInt(), source.readFloat(), source.readInt())


StepSegment.CREATOR = _Creator(lambda: StepSegment, _read_step)
PrebakedSegment.CREATOR = _Creator(lambda: PrebakedSegment, _read_prebaked)
PrimitiveSegment.CREATOR = _Creator(lambda: PrimitiveSegment, _read_primitive)


class _VibrationEffectCreator(Parcelable.Creator):
    def createFromParcel(self, source):
        segments = source.readArrayList(_VibratorSegment.__javaclass__.getClassLoader(), Parcelable.__javaclass__)
        return VibrationEffect._composed(list(segments), source.readInt())

    def newArray(self, size):
        return jvm.array_type(VibrationEffect)(int(size))


@java_class('android.os.VibrationEffect')
class VibrationEffect(Parcelable):
    DEFAULT_AMPLITUDE = -1
    MAX_AMPLITUDE = 255
    EFFECT_CLICK = 0
    EFFECT_DOUBLE_CLICK = 1
    EFFECT_TICK = 2
    EFFECT_THUD = 3
    EFFECT_POP = 4
    EFFECT_HEAVY_CLICK = 5
    EFFECT_TEXTURE_TICK = 21
    EFFECT_STRENGTH_LIGHT = 0
    EFFECT_STRENGTH_MEDIUM = 1
    EFFECT_STRENGTH_STRONG = 2
    RINGTONES = tuple(range(6, 21))
    CREATOR = _VibrationEffectCreator()
    _EFFECT_NAMES = {0: 'CLICK', 1: 'DOUBLE_CLICK', 2: 'TICK', 3: 'THUD', 4: 'POP', 5: 'HEAVY_CLICK', 21: 'TEXTURE_TICK'}
    _STRENGTH_NAMES = {0: 'LIGHT', 1: 'MEDIUM', 2: 'STRONG'}

    def __init__(self, segments, repeat):
        self._segments = list(segments)
        self._repeat = int(repeat)

    @staticmethod
    def _composed(segments, repeat):
        effect = VibrationEffect(segments, repeat)
        effect.validate()
        return effect

    @staticmethod
    def createOneShot(milliseconds, amplitude):
        amplitude = int(amplitude)
        if amplitude == 0:
            raise _exception('java.lang.IllegalArgumentException', 'amplitude must either be DEFAULT_AMPLITUDE, or between 1 and 255 inclusive (amplitude=%d)' % amplitude)
        return VibrationEffect.createWaveform([int(milliseconds)], [amplitude], -1)

    @staticmethod
    def createWaveform(timings, *arguments):
        timings = [int(value) for value in timings]
        if len(arguments) == 2:
            amplitudes = [int(value) for value in arguments[0]]
            repeat = int(arguments[1])
        else:
            repeat = int(arguments[0])
            amplitudes = [0] * len(timings)
            for index in range(len(timings) // 2):
                amplitudes[index * 2 + 1] = VibrationEffect.DEFAULT_AMPLITUDE
        if len(timings) != len(amplitudes):
            raise _exception('java.lang.IllegalArgumentException', 'timing and amplitude arrays must be of equal length (timings.length=%d, amplitudes.length=%d)' % (len(timings), len(amplitudes)))
        segments = []
        for timing, amplitude in zip(timings, amplitudes):
            value = VibrationEffect.DEFAULT_AMPLITUDE if amplitude == VibrationEffect.DEFAULT_AMPLITUDE else jvm.float32(amplitude) / VibrationEffect.MAX_AMPLITUDE
            segments.append(StepSegment(value, 0, jcollections._int32(timing)))
        return VibrationEffect._composed(segments, repeat)

    @staticmethod
    def createPredefined(effect):
        return VibrationEffect.get(effect, True)

    @staticmethod
    def get(effect, *fallback):
        return VibrationEffect._composed([PrebakedSegment(effect, fallback[0] if fallback else True, VibrationEffect.EFFECT_STRENGTH_MEDIUM)], -1)

    @staticmethod
    def startComposition():
        return VibrationEffect.Composition()

    @staticmethod
    def effectIdToString(effect):
        return VibrationEffect._EFFECT_NAMES.get(int(effect), str(int(effect)))

    @staticmethod
    def effectStrengthToString(strength):
        return VibrationEffect._STRENGTH_NAMES.get(int(strength), str(int(strength)))

    @staticmethod
    def isValidEffectStrength(strength):
        return int(strength) in VibrationEffect._STRENGTH_NAMES

    def validate(self):
        non_zero = False
        for segment in self._segments:
            segment.validate()
            non_zero |= segment.getDuration() != 0
        if not non_zero:
            raise _exception('java.lang.IllegalArgumentException', 'at least one timing must be non-zero (segments=' + self._segments_string() + ')')
        if self._repeat != -1:
            _check_range_int(self._repeat, 0, len(self._segments) - 1, 'repeat index must be within the bounds of the segments (segments.length=%d, index=%d)' % (len(self._segments), self._repeat))

    def _segments_string(self):
        return '[' + ', '.join(segment.toString() for segment in self._segments) + ']'

    def getSegments(self):
        return jcollections.UnmodifiableList(jcollections.ArrayList(self._segments))

    def getRepeatIndex(self):
        return self._repeat

    def getDuration(self):
        if self._repeat >= 0:
            return _LONG_MAX
        total = 0
        for segment in self._segments:
            duration = segment.getDuration()
            if duration < 0:
                return duration
            total += duration
        return total

    def describeContents(self):
        return 0

    def writeToParcel(self, destination, flags):
        destination.writeList(jcollections.ArrayList(self._segments))
        destination.writeInt(self._repeat)

    def equals(self, other):
        return isinstance(other, VibrationEffect) and other._repeat == self._repeat and len(other._segments) == len(self._segments) and all(left.equals(right) for left, right in zip(self._segments, other._segments))

    def hashCode(self):
        result = 1
        for segment in self._segments:
            result = jcollections._int32(31 * result + segment.hashCode())
        return jcollections._int32(31 * result + self._repeat)

    def toString(self):
        return 'Composed{segments=' + self._segments_string() + ', repeat=' + str(self._repeat) + '}'

    @java_class('android.os.VibrationEffect$Composition')
    class Composition(JavaObject):
        PRIMITIVE_NOOP = 0
        PRIMITIVE_CLICK = 1
        PRIMITIVE_THUD = 2
        PRIMITIVE_SPIN = 3
        PRIMITIVE_QUICK_RISE = 4
        PRIMITIVE_SLOW_RISE = 5
        PRIMITIVE_QUICK_FALL = 6
        PRIMITIVE_TICK = 7
        PRIMITIVE_LOW_TICK = 8
        _NAMES = {0: 'NOOP', 1: 'CLICK', 2: 'THUD', 3: 'SPIN', 4: 'QUICK_RISE', 5: 'SLOW_RISE', 6: 'QUICK_FALL', 7: 'TICK', 8: 'LOW_TICK'}

        def __init__(self):
            self._segments = []
            self._repeat = -1

        def addPrimitive(self, primitive, scale=1.0, delay=0):
            segment = PrimitiveSegment(primitive, scale, delay)
            segment.validate()
            return self._add(segment)

        def addEffect(self, effect):
            for segment in effect._segments:
                self._add(segment)
            if effect._repeat >= 0:
                self._repeat = len(self._segments) - len(effect._segments) + effect._repeat
            return self

        def _add(self, segment):
            if self._repeat >= 0:
                raise _exception('java.lang.IllegalStateException', 'Composition already have a repeating effect so any new primitive would be unreachable.')
            self._segments.append(segment)
            return self

        def compose(self):
            if not self._segments:
                raise _exception('java.lang.IllegalStateException', 'Composition must have at least one element to compose.')
            return VibrationEffect._composed(self._segments, self._repeat)

        @staticmethod
        def primitiveToString(primitive):
            return VibrationEffect.Composition._NAMES.get(int(primitive), str(int(primitive)))


_AUDIO_USAGE_NAMES = {0: 'USAGE_UNKNOWN', 1: 'USAGE_MEDIA', 2: 'USAGE_VOICE_COMMUNICATION', 3: 'USAGE_VOICE_COMMUNICATION_SIGNALLING', 4: 'USAGE_ALARM',
                      5: 'USAGE_NOTIFICATION', 6: 'USAGE_NOTIFICATION_RINGTONE', 7: 'USAGE_NOTIFICATION_COMMUNICATION_REQUEST',
                      8: 'USAGE_NOTIFICATION_COMMUNICATION_INSTANT', 9: 'USAGE_NOTIFICATION_COMMUNICATION_DELAYED', 10: 'USAGE_NOTIFICATION_EVENT',
                      11: 'USAGE_ASSISTANCE_ACCESSIBILITY', 12: 'USAGE_ASSISTANCE_NAVIGATION_GUIDANCE', 13: 'USAGE_ASSISTANCE_SONIFICATION',
                      14: 'USAGE_GAME', 16: 'USAGE_ASSISTANT', 17: 'USAGE_CALL_ASSISTANT', 1000: 'USAGE_EMERGENCY', 1001: 'USAGE_SAFETY',
                      1002: 'USAGE_VEHICLE_STATUS', 1003: 'USAGE_ANNOUNCEMENT'}


class _VibrationAttributesCreator(Parcelable.Creator):
    def createFromParcel(self, source):
        return VibrationAttributes(source.readInt(), source.readInt(), source.readInt())

    def newArray(self, size):
        return jvm.array_type(VibrationAttributes)(int(size))


@java_class('android.os.VibrationAttributes')
class VibrationAttributes(Parcelable):
    USAGE_CLASS_MASK = 0xF
    USAGE_CLASS_UNKNOWN = 0x0
    USAGE_CLASS_ALARM = 0x1
    USAGE_CLASS_FEEDBACK = 0x2
    USAGE_CLASS_MEDIA = 0x3
    USAGE_UNKNOWN = 0x0
    USAGE_ALARM = 0x11
    USAGE_RINGTONE = 0x21
    USAGE_NOTIFICATION = 0x31
    USAGE_COMMUNICATION_REQUEST = 0x41
    USAGE_TOUCH = 0x12
    USAGE_PHYSICAL_EMULATION = 0x22
    USAGE_HARDWARE_FEEDBACK = 0x32
    USAGE_ACCESSIBILITY = 0x42
    USAGE_MEDIA = 0x13
    FLAG_BYPASS_INTERRUPTION_POLICY = 1 << 0
    FLAG_INVALIDATE_SETTINGS_CACHE = 1 << 1
    FLAG_PIPELINED_EFFECT = 1 << 2
    FLAG_BYPASS_USER_VIBRATION_INTENSITY_OFF = 1 << 3
    FLAG_ALL_SUPPORTED = FLAG_BYPASS_INTERRUPTION_POLICY | FLAG_INVALIDATE_SETTINGS_CACHE | FLAG_PIPELINED_EFFECT | FLAG_BYPASS_USER_VIBRATION_INTENSITY_OFF
    CREATOR = _VibrationAttributesCreator()
    _USAGE_NAMES = {0x0: 'UNKNOWN', 0x11: 'ALARM', 0x21: 'RINGTONE', 0x31: 'NOTIFICATION', 0x41: 'COMMUNICATION_REQUEST', 0x12: 'TOUCH',
                    0x22: 'PHYSICAL_EMULATION', 0x32: 'HARDWARE_FEEDBACK', 0x42: 'ACCESSIBILITY', 0x13: 'MEDIA'}
    _AUDIO_USAGES = {0x11: 4, 0x21: 6, 0x31: 5, 0x41: 7, 0x12: 13, 0x42: 11, 0x13: 1}

    def __init__(self, usage, audio_usage, flags):
        self._usage = int(usage)
        self._original_audio_usage = int(audio_usage)
        self._flags = int(flags) & VibrationAttributes.FLAG_ALL_SUPPORTED

    @staticmethod
    def createForUsage(usage):
        return VibrationAttributes.Builder().setUsage(usage).build()

    def getUsageClass(self):
        return self._usage & VibrationAttributes.USAGE_CLASS_MASK

    def getUsage(self):
        return self._usage

    def getFlags(self):
        return self._flags

    def isFlagSet(self, flag):
        return (self._flags & int(flag)) != 0

    def getAudioUsage(self):
        if self._original_audio_usage != 0:
            return self._original_audio_usage
        return VibrationAttributes._AUDIO_USAGES.get(self._usage, 0)

    def usageToString(self, *usage):
        value = int(usage[0]) if usage else self._usage
        return VibrationAttributes._USAGE_NAMES.get(value, 'unknown usage ' + str(value))

    def describeContents(self):
        return 0

    def writeToParcel(self, destination, flags):
        destination.writeInt(self._usage)
        destination.writeInt(self._original_audio_usage)
        destination.writeInt(self._flags)

    def equals(self, other):
        return isinstance(other, VibrationAttributes) and other._usage == self._usage and other._original_audio_usage == self._original_audio_usage and other._flags == self._flags

    def hashCode(self):
        result = 1
        for item in (self._usage, self._original_audio_usage, self._flags):
            result = jcollections._int32(31 * result + item)
        return result

    def toString(self):
        audio = self.getAudioUsage()
        return 'VibrationAttributes{mUsage=' + self.usageToString() + ', mAudioUsage= ' + _AUDIO_USAGE_NAMES.get(audio, 'unknown usage ' + str(audio)) + ', mFlags=' + str(self._flags) + '}'

    @java_class('android.os.VibrationAttributes$Builder')
    class Builder(JavaObject):
        def __init__(self, *source):
            if source and source[0] is not None:
                self._usage = source[0]._usage
                self._original_audio_usage = source[0]._original_audio_usage
                self._flags = source[0]._flags
            else:
                self._usage = VibrationAttributes.USAGE_UNKNOWN
                self._original_audio_usage = 0
                self._flags = 0

        def setUsage(self, usage):
            self._original_audio_usage = 0
            self._usage = int(usage)
            return self

        def setFlags(self, flags, *mask):
            mask = (int(mask[0]) if mask else VibrationAttributes.FLAG_ALL_SUPPORTED) & VibrationAttributes.FLAG_ALL_SUPPORTED
            self._flags = (self._flags & ~mask) | (int(flags) & mask)
            return self

        def build(self):
            return VibrationAttributes(self._usage, self._original_audio_usage, self._flags)


_PREBAKED_WAVEFORMS = {0: ((12, 160),), 1: ((12, 160), (100, 0), (12, 160)), 2: ((8, 70),), 3: ((30, 200),), 4: ((10, 110),), 5: ((16, 200),),
                       21: ((6, 50),)}
_PRIMITIVE_WAVEFORMS = {0: (0, 0), 1: (12, 160), 2: (30, 255), 3: (60, 120), 4: (40, 140), 5: (80, 100), 6: (40, 140), 7: (8, 70), 8: (10, 60)}
_STRENGTH_SCALES = {0: 0.6, 1: 1.0, 2: 1.25}


def _render_segments(segments):
    steps = []
    for segment in segments:
        if isinstance(segment, StepSegment):
            amplitude = segment._amplitude
            level = -1 if amplitude == VibrationEffect.DEFAULT_AMPLITUDE else int(round(amplitude * 255))
            steps.append((segment._duration, level))
        elif isinstance(segment, PrebakedSegment):
            scale = _STRENGTH_SCALES[segment._strength]
            for duration, level in _PREBAKED_WAVEFORMS.get(segment._effect, ((300, -1),)):
                steps.append((duration, level if level <= 0 else max(1, min(255, int(level * scale)))))
        elif isinstance(segment, PrimitiveSegment):
            if segment._delay:
                steps.append((segment._delay, 0))
            duration, level = _PRIMITIVE_WAVEFORMS[segment._primitive]
            if duration:
                steps.append((duration, max(1, int(round(level * segment._scale))) if segment._scale > 0 else 0))
    return steps


class _VibrationPlayer(object):
    _lock = threading.Lock()
    _generation = 0
    _active = [False]

    @staticmethod
    def play(effect):
        from onegram.native import native_views
        with _VibrationPlayer._lock:
            _VibrationPlayer._generation += 1
            generation = _VibrationPlayer._generation
            _VibrationPlayer._active[0] = True
        steps = _render_segments(effect._segments)
        repeat = len(_render_segments(effect._segments[:effect._repeat])) if effect._repeat >= 0 else -1

        def step(index):
            with _VibrationPlayer._lock:
                if generation != _VibrationPlayer._generation:
                    return
            if index >= len(steps):
                if repeat < 0 or all(item[0] <= 0 for item in steps[repeat:]):
                    with _VibrationPlayer._lock:
                        if generation == _VibrationPlayer._generation:
                            _VibrationPlayer._active[0] = False
                    return
                index = repeat
            duration, amplitude = steps[index]
            if amplitude != 0 and duration > 0:
                native_views.vibrate(duration, amplitude)
            following = index + 1
            native_views.post(lambda: step(following), duration / 1000.0)
        native_views.post(lambda: step(0))

    @staticmethod
    def cancel():
        with _VibrationPlayer._lock:
            _VibrationPlayer._generation += 1
            _VibrationPlayer._active[0] = False

    @staticmethod
    def is_active():
        with _VibrationPlayer._lock:
            return _VibrationPlayer._active[0]


@java_class('android.os.Vibrator')
class Vibrator(JavaObject):
    VIBRATION_EFFECT_SUPPORT_UNKNOWN = 0
    VIBRATION_EFFECT_SUPPORT_YES = 1
    VIBRATION_EFFECT_SUPPORT_NO = 2
    VIBRATION_INTENSITY_OFF = 0
    VIBRATION_INTENSITY_LOW = 1
    VIBRATION_INTENSITY_MEDIUM = 2
    VIBRATION_INTENSITY_HIGH = 3
    _TAG = 'Vibrator'

    def __init__(self, *identifier):
        self._id = int(identifier[0]) if identifier else 0

    def _present(self):
        from onegram.native import native_views
        return self._id == 0 and native_views.has_vibrator()

    def _haptics(self):
        from onegram.native import native_views
        return self._present() and native_views.has_haptics()

    def getId(self):
        return self._id if self._present() else -1

    def hasVibrator(self):
        return self._present()

    def hasAmplitudeControl(self):
        return self._haptics()

    def hasFrequencyControl(self):
        return False

    def getQFactor(self):
        return float('nan')

    def getResonantFrequency(self):
        return float('nan')

    def getDefaultVibrationIntensity(self, usage):
        return Vibrator.VIBRATION_INTENSITY_MEDIUM

    def _effect_support(self, effect):
        if not self._haptics():
            return Vibrator.VIBRATION_EFFECT_SUPPORT_UNKNOWN
        return Vibrator.VIBRATION_EFFECT_SUPPORT_YES if int(effect) in _PREBAKED_WAVEFORMS else Vibrator.VIBRATION_EFFECT_SUPPORT_NO

    def areEffectsSupported(self, *effects):
        effects = _varargs(effects)
        return jvm.array_type('int')([self._effect_support(effect) for effect in effects])

    def areAllEffectsSupported(self, *effects):
        support = Vibrator.VIBRATION_EFFECT_SUPPORT_YES
        for value in self.areEffectsSupported(*effects):
            if value == Vibrator.VIBRATION_EFFECT_SUPPORT_NO:
                return Vibrator.VIBRATION_EFFECT_SUPPORT_NO
            if value == Vibrator.VIBRATION_EFFECT_SUPPORT_UNKNOWN:
                support = Vibrator.VIBRATION_EFFECT_SUPPORT_UNKNOWN
        return support

    def _primitive_supported(self, primitive):
        return self._haptics() and int(primitive) in _PRIMITIVE_WAVEFORMS

    def arePrimitivesSupported(self, *primitives):
        primitives = _varargs(primitives)
        return jvm.array_type('boolean')([self._primitive_supported(primitive) for primitive in primitives])

    def areAllPrimitivesSupported(self, *primitives):
        return all(self.arePrimitivesSupported(*primitives))

    def getPrimitiveDurations(self, *primitives):
        primitives = _varargs(primitives)
        return jvm.array_type('int')([_PRIMITIVE_WAVEFORMS[int(primitive)][0] if self._primitive_supported(primitive) else 0 for primitive in primitives])

    def vibrate(self, *arguments):
        first = arguments[0]
        if isinstance(first, VibrationEffect):
            self._vibrate(first)
            return
        if isinstance(first, (list, tuple, jvm.JavaArray)):
            pattern = list(first)
            repeat = int(arguments[1])
            if repeat < -1 or repeat >= len(pattern):
                _log().e(Vibrator._TAG, 'vibrate called with repeat index out of bounds (pattern.length=%d, index=%d)' % (len(pattern), repeat))
                raise _exception('java.lang.ArrayIndexOutOfBoundsException')
            try:
                effect = VibrationEffect.createWaveform(pattern, repeat)
            except java_lang.IllegalArgumentException as error:
                _log().e(Vibrator._TAG, 'Failed to create VibrationEffect', error)
                return
            self._vibrate(effect)
            return
        try:
            effect = VibrationEffect.createOneShot(int(first), VibrationEffect.DEFAULT_AMPLITUDE)
        except java_lang.IllegalArgumentException as error:
            _log().e(Vibrator._TAG, 'Failed to create VibrationEffect', error)
            return
        self._vibrate(effect)

    def _vibrate(self, effect):
        if effect is None:
            _log().e(Vibrator._TAG, 'Tried to vibrate with a null effect.')
            return
        if not self._present():
            return
        _VibrationPlayer.play(effect)

    def cancel(self, *usage_filter):
        _VibrationPlayer.cancel()

    def isVibrating(self):
        return _VibrationPlayer.is_active()


def _varargs(values):
    if len(values) == 1 and isinstance(values[0], (list, tuple, jvm.JavaArray)):
        return list(values[0])
    return list(values)


@java_class('android.os.SystemVibrator')
class SystemVibrator(Vibrator):
    pass


class _CombinedVibrationCreator(Parcelable.Creator):
    def createFromParcel(self, source):
        token = source.readInt()
        if token == CombinedVibration._TOKEN_MONO:
            return CombinedVibration._Mono(VibrationEffect.CREATOR.createFromParcel(source))
        if token == CombinedVibration._TOKEN_STEREO:
            effects = []
            for _index in range(source.readInt()):
                effects.append((source.readInt(), VibrationEffect.CREATOR.createFromParcel(source)))
            return CombinedVibration._Stereo(effects)
        if token == CombinedVibration._TOKEN_SEQUENTIAL:
            count = source.readInt()
            items = [CombinedVibration.CREATOR.createFromParcel(source) for _index in range(count)]
            delays = [source.readInt() for _index in range(count)]
            return CombinedVibration._Sequential(items, delays)
        raise _exception('java.lang.IllegalStateException', 'Unexpected combined vibration event type token in parcel.')

    def newArray(self, size):
        return jvm.array_type(CombinedVibration)(int(size))


@java_class('android.os.CombinedVibration')
class CombinedVibration(Parcelable):
    _TOKEN_MONO = 1
    _TOKEN_STEREO = 2
    _TOKEN_SEQUENTIAL = 3
    CREATOR = _CombinedVibrationCreator()

    @staticmethod
    def createParallel(effect):
        combined = CombinedVibration._Mono(effect)
        combined.validate()
        return combined

    @staticmethod
    def startParallel():
        return CombinedVibration.ParallelCombination()

    @staticmethod
    def startSequential():
        return CombinedVibration.SequentialCombination()

    def describeContents(self):
        return 0

    @java_class('android.os.CombinedVibration$Mono')
    class _Mono(JavaObject):
        def __init__(self, effect):
            self._effect = effect

        def getEffect(self):
            return self._effect

        def getDuration(self):
            return self._effect.getDuration()

        def validate(self):
            self._effect.validate()

        def _effects(self, vibrator_ids):
            return [(identifier, self._effect) for identifier in vibrator_ids]

        def writeToParcel(self, destination, flags):
            destination.writeInt(CombinedVibration._TOKEN_MONO)
            self._effect.writeToParcel(destination, flags)

        def describeContents(self):
            return 0

        def equals(self, other):
            return isinstance(other, CombinedVibration._Mono) and other._effect.equals(self._effect)

        def hashCode(self):
            return jcollections._int32(31 + self._effect.hashCode())

        def toString(self):
            return 'Mono{mEffect=' + self._effect.toString() + '}'

    @java_class('android.os.CombinedVibration$Stereo')
    class _Stereo(JavaObject):
        def __init__(self, effects):
            self._items = sorted(effects, key=lambda item: item[0])

        def getEffects(self):
            sparse = jvm.python_class('android.util.SparseArray')(len(self._items))
            for identifier, effect in self._items:
                sparse.put(identifier, effect)
            return sparse

        def getDuration(self):
            longest = -_LONG_MAX - 1
            unknown = False
            for _identifier, effect in self._items:
                duration = effect.getDuration()
                if duration == _LONG_MAX:
                    return duration
                longest = max(longest, duration)
                unknown |= duration < 0
            return -1 if unknown else longest

        def validate(self):
            if not self._items:
                raise _exception('java.lang.IllegalArgumentException', 'There should be at least one effect set for a combined effect')
            for _identifier, effect in self._items:
                effect.validate()

        def _effects(self, vibrator_ids):
            return [(identifier, effect) for identifier, effect in self._items if identifier in vibrator_ids]

        def writeToParcel(self, destination, flags):
            destination.writeInt(CombinedVibration._TOKEN_STEREO)
            destination.writeInt(len(self._items))
            for identifier, effect in self._items:
                destination.writeInt(identifier)
                effect.writeToParcel(destination, flags)

        def describeContents(self):
            return 0

        def equals(self, other):
            return isinstance(other, CombinedVibration._Stereo) and len(other._items) == len(self._items) and all(a[0] == b[0] and a[1].equals(b[1]) for a, b in zip(self._items, other._items))

        def hashCode(self):
            return jcollections._int32(sum(identifier * 31 + effect.hashCode() for identifier, effect in self._items))

        def toString(self):
            return 'Stereo{mEffects={' + ', '.join('%d=%s' % (identifier, effect.toString()) for identifier, effect in self._items) + '}}'

    @java_class('android.os.CombinedVibration$Sequential')
    class _Sequential(JavaObject):
        def __init__(self, effects, delays):
            self._effects_list = list(effects)
            self._delays = [int(delay) for delay in delays]

        def getDuration(self):
            total = 0
            unknown = False
            for effect, delay in zip(self._effects_list, self._delays):
                duration = effect.getDuration()
                if duration == _LONG_MAX:
                    return duration
                total += duration
                unknown |= duration < 0
                total += delay
            return -1 if unknown else total

        def validate(self):
            if not self._effects_list:
                raise _exception('java.lang.IllegalArgumentException', 'There should be at least one effect set for a combined effect')
            if len(self._effects_list) != len(self._delays):
                raise _exception('java.lang.IllegalArgumentException', 'Effect and delays should have equal length')
            for delay in self._delays:
                if delay < 0:
                    raise _exception('java.lang.IllegalArgumentException', 'Delays must all be >= 0 (delays=' + str(self._delays) + ')')
            for effect in self._effects_list:
                if isinstance(effect, CombinedVibration._Sequential):
                    raise _exception('java.lang.IllegalArgumentException', 'There should be no nested sequential effects in a combined effect')
                effect.validate()

        def _effects(self, vibrator_ids):
            result = []
            for effect in self._effects_list:
                result.extend(effect._effects(vibrator_ids))
            return result

        def writeToParcel(self, destination, flags):
            destination.writeInt(CombinedVibration._TOKEN_SEQUENTIAL)
            destination.writeInt(len(self._effects_list))
            for effect in self._effects_list:
                effect.writeToParcel(destination, flags)
            for delay in self._delays:
                destination.writeInt(delay)

        def describeContents(self):
            return 0

        def toString(self):
            return 'Sequential{mEffects=[' + ', '.join(effect.toString() for effect in self._effects_list) + '], mDelays=' + str(self._delays) + '}'

    @java_class('android.os.CombinedVibration$ParallelCombination')
    class ParallelCombination(JavaObject):
        def __init__(self):
            self._effects = {}

        def addVibrator(self, vibrator_id, effect):
            self._effects[int(vibrator_id)] = effect
            return self

        def combine(self):
            if not self._effects:
                raise _exception('java.lang.IllegalStateException', 'Combination must have at least one element to combine.')
            combined = CombinedVibration._Stereo(list(self._effects.items()))
            combined.validate()
            return combined

    @java_class('android.os.CombinedVibration$SequentialCombination')
    class SequentialCombination(JavaObject):
        def __init__(self):
            self._effects = []
            self._delays = []

        def addNext(self, *arguments):
            target = arguments[0]
            if isinstance(target, int) and not isinstance(target, bool):
                effect = CombinedVibration.startParallel().addVibrator(target, arguments[1]).combine()
                delay = int(arguments[2]) if len(arguments) > 2 else 0
            else:
                effect = target
                delay = int(arguments[1]) if len(arguments) > 1 else 0
            if isinstance(effect, CombinedVibration._Sequential):
                raise _exception('java.lang.IllegalArgumentException', 'Sequential combined effects cannot be nested.')
            self._effects.append(effect)
            self._delays.append(delay)
            return self

        def combine(self):
            if not self._effects:
                raise _exception('java.lang.IllegalStateException', 'Combination must have at least one element to combine.')
            combined = CombinedVibration._Sequential(self._effects, self._delays)
            combined.validate()
            return combined


for _variant in (CombinedVibration._Mono, CombinedVibration._Stereo, CombinedVibration._Sequential):
    _variant.__bases__ = (CombinedVibration,) + tuple(base for base in _variant.__bases__ if base is not JavaObject)


@java_class('android.os.VibratorManager')
class VibratorManager(JavaObject):
    def getVibratorIds(self):
        from onegram.native import native_views
        return jvm.array_type('int')([0] if native_views.has_vibrator() else [])

    def getVibrator(self, vibrator_id):
        return Vibrator(int(vibrator_id))

    def getDefaultVibrator(self):
        return SystemVibrator()

    def vibrate(self, effect, *attributes):
        if effect is None:
            raise _exception('java.lang.NullPointerException', 'effect must not be null')
        ids = list(self.getVibratorIds())
        for _identifier, single in effect._effects(ids)[:1]:
            _VibrationPlayer.play(single)

    def cancel(self, *usage_filter):
        _VibrationPlayer.cancel()


@java_class('android.os.SystemVibratorManager')
class SystemVibratorManager(VibratorManager):
    pass


@java_interface('android.os.CancellationSignal$OnCancelListener')
class OnCancelListener(JavaObject):
    def onCancel(self):
        raise _exception('java.lang.AbstractMethodError', 'android.os.CancellationSignal$OnCancelListener.onCancel()')


@java_interface('android.os.ICancellationSignal')
class ICancellationSignal(JavaObject):
    def cancel(self):
        raise _exception('java.lang.AbstractMethodError', 'android.os.ICancellationSignal.cancel()')


@java_class('android.os.CancellationSignal')
class CancellationSignal(JavaObject):
    OnCancelListener = OnCancelListener

    def __init__(self):
        self._canceled = False
        self._listener = None
        self._remote = None
        self._in_progress = False

    def isCanceled(self):
        with jthreads.monitor(self):
            return self._canceled

    def throwIfCanceled(self):
        if self.isCanceled():
            raise OperationCanceledException()

    def cancel(self):
        monitor = jthreads.monitor(self)
        with monitor:
            if self._canceled:
                return
            self._canceled = True
            self._in_progress = True
            listener = self._listener
            remote = self._remote
        try:
            if listener is not None:
                jcollections._call(listener, method='onCancel')
            if remote is not None:
                try:
                    remote.cancel()
                except jvm.require_class('android.os.RemoteException')._python_class:
                    pass
        finally:
            with monitor:
                self._in_progress = False
                monitor.notify_all()

    def _wait_for_cancel(self, monitor):
        while self._in_progress:
            try:
                jthreads.wait_on(monitor)
            except java_lang.InterruptedException:
                pass

    def setOnCancelListener(self, listener):
        monitor = jthreads.monitor(self)
        with monitor:
            self._wait_for_cancel(monitor)
            if self._listener is listener:
                return
            self._listener = listener
            if not self._canceled or listener is None:
                return
        jcollections._call(listener, method='onCancel')

    def setRemote(self, remote):
        monitor = jthreads.monitor(self)
        with monitor:
            self._wait_for_cancel(monitor)
            if self._remote is remote:
                return
            self._remote = remote
            if not self._canceled or remote is None:
                return
        remote.cancel()

    @staticmethod
    def createTransport():
        return _CancellationTransport()

    @staticmethod
    def fromTransport(transport):
        if isinstance(transport, _CancellationTransport):
            return transport._signal
        return None


class _CancellationTransport(ICancellationSignal):
    def __init__(self):
        self._signal = CancellationSignal()

    def cancel(self):
        self._signal.cancel()

    def asBinder(self):
        return None


def _release_plugin_messages(record):
    with _message_queues_lock:
        queues = tuple(_message_queues)
    for queue in queues:
        queue._remove(lambda message: lifecycle.belongs(message._plugin_token, record)
                      or lifecycle.belongs(message._handler_token, record)
                      or lifecycle.belongs(message._associated_token, record))


lifecycle.on_release(_release_plugin_messages)
