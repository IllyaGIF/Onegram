import itertools
import sys
import threading
import time as _time
import weakref

from onegram import host, jthreads, jvm
from onegram.emulation.java_lang_core import Enum, define_enum
from onegram.jvm import JavaObject, PRIMITIVES, java_class, java_interface


def _exception(name, *bases):
    return jvm.register(type(name.rsplit('.', 1)[-1], bases, {'java_name': name, '__module__': __name__}), name)


Throwable = _exception('java.lang.Throwable', jvm.JavaException)
Exception = _exception('java.lang.Exception', Throwable)
RuntimeException = _exception('java.lang.RuntimeException', Exception)
IllegalStateException = _exception('java.lang.IllegalStateException', RuntimeException)
IllegalArgumentException = _exception('java.lang.IllegalArgumentException', RuntimeException)
NullPointerException = _exception('java.lang.NullPointerException', RuntimeException)
IndexOutOfBoundsException = _exception('java.lang.IndexOutOfBoundsException', RuntimeException, IndexError)
UnsupportedOperationException = _exception('java.lang.UnsupportedOperationException', RuntimeException)
NumberFormatException = _exception('java.lang.NumberFormatException', IllegalArgumentException)
InterruptedException = _exception('java.lang.InterruptedException', Exception)
IllegalThreadStateException = _exception('java.lang.IllegalThreadStateException', IllegalArgumentException)
Error = _exception('java.lang.Error', Throwable)
jvm.register(jvm.NoSuchMethodException, 'java.lang.NoSuchMethodException')
jvm.register(jvm.NoSuchFieldException, 'java.lang.NoSuchFieldException')
jvm.register(jvm.ClassNotFoundException, 'java.lang.ClassNotFoundException')
jvm.register(jvm.ClassCastException, 'java.lang.ClassCastException')

_DESCRIPTOR_PRIMITIVES = {'I': 'int', 'J': 'long', 'Z': 'boolean', 'B': 'byte', 'S': 'short', 'C': 'char', 'F': 'float', 'D': 'double'}


def _for_name(name, initialize=True, loader=None):
    if name is None:
        raise NullPointerException('name == null')
    name = str(name)
    if loader is None:
        loader = application_class_loader()
    if name.startswith('['):
        depth = len(name) - len(name.lstrip('['))
        component = name[depth:]
        if component.startswith('L') and component.endswith(';') and len(component) > 2:
            element = _for_name(component[1:-1], initialize, loader)
        elif component in _DESCRIPTOR_PRIMITIVES:
            element = jvm.find_class(_DESCRIPTOR_PRIMITIVES[component])
        else:
            raise jvm.ClassNotFoundException(name)
        for _ in range(depth):
            element = jvm.array_type(element).__javaclass__
        return element
    if not name or '/' in name or name in _DESCRIPTOR_PRIMITIVES.values():
        raise jvm.ClassNotFoundException(name)
    found = loader.loadClass(name)
    from onegram import ui_bridge
    ui_bridge.note_class_reference(name)
    if initialize:
        dex = found.__dict__.get('_dex_class')
        if dex is not None:
            dex.ensure_initialized()
    return found


Class = jvm.register(type('Class', (JavaObject,), {
    '__module__': __name__,
    '__java_isinstance__': staticmethod(lambda value: isinstance(value, jvm.JavaClass)),
    'forName': staticmethod(_for_name),
}), 'java.lang.Class')

ArithmeticException = _exception('java.lang.ArithmeticException', RuntimeException, ArithmeticError)
ArrayIndexOutOfBoundsException = _exception('java.lang.ArrayIndexOutOfBoundsException', IndexOutOfBoundsException)
StringIndexOutOfBoundsException = _exception('java.lang.StringIndexOutOfBoundsException', IndexOutOfBoundsException)
NegativeArraySizeException = _exception('java.lang.NegativeArraySizeException', RuntimeException)
ArrayStoreException = _exception('java.lang.ArrayStoreException', RuntimeException)
SecurityException = _exception('java.lang.SecurityException', RuntimeException)
CloneNotSupportedException = _exception('java.lang.CloneNotSupportedException', Exception)
ReflectiveOperationException = _exception('java.lang.ReflectiveOperationException', Exception)
IllegalAccessException = _exception('java.lang.IllegalAccessException', ReflectiveOperationException)
InstantiationException = _exception('java.lang.InstantiationException', ReflectiveOperationException)
IllegalMonitorStateException = _exception('java.lang.IllegalMonitorStateException', RuntimeException)
LinkageError = _exception('java.lang.LinkageError', Error)
NoClassDefFoundError = _exception('java.lang.NoClassDefFoundError', LinkageError)
ExceptionInInitializerError = _exception('java.lang.ExceptionInInitializerError', LinkageError)
IncompatibleClassChangeError = _exception('java.lang.IncompatibleClassChangeError', LinkageError)
NoSuchFieldError = _exception('java.lang.NoSuchFieldError', IncompatibleClassChangeError)
NoSuchMethodError = _exception('java.lang.NoSuchMethodError', IncompatibleClassChangeError)
AbstractMethodError = _exception('java.lang.AbstractMethodError', IncompatibleClassChangeError)
VerifyError = _exception('java.lang.VerifyError', LinkageError)
UnsatisfiedLinkError = _exception('java.lang.UnsatisfiedLinkError', LinkageError)
ClassFormatError = _exception('java.lang.ClassFormatError', LinkageError)
ClassCircularityError = _exception('java.lang.ClassCircularityError', LinkageError)
InstantiationError = _exception('java.lang.InstantiationError', IncompatibleClassChangeError)
IllegalAccessError = _exception('java.lang.IllegalAccessError', IncompatibleClassChangeError)
EnumConstantNotPresentException = _exception('java.lang.EnumConstantNotPresentException', RuntimeException)
TypeNotPresentException = _exception('java.lang.TypeNotPresentException', RuntimeException)
VirtualMachineError = _exception('java.lang.VirtualMachineError', Error)
OutOfMemoryError = _exception('java.lang.OutOfMemoryError', VirtualMachineError)
StackOverflowError = _exception('java.lang.StackOverflowError', VirtualMachineError)
InternalError = _exception('java.lang.InternalError', VirtualMachineError)
AssertionError = _exception('java.lang.AssertionError', Error)
jvm.register(jvm.InvocationTargetException, 'java.lang.reflect.InvocationTargetException')
UndeclaredThrowableException = _exception('java.lang.reflect.UndeclaredThrowableException', RuntimeException)


_thread_ids = itertools.count(2)
_thread_numbers = itertools.count(0)
_java_threads = weakref.WeakKeyDictionary()
_threads_lock = threading.RLock()
_default_uncaught_handler = [None]


@java_class('java.lang.StackTraceElement')
class StackTraceElement(JavaObject):
    def __init__(self, declaring_class, method_name, file_name, line_number):
        if declaring_class is None or method_name is None:
            raise NullPointerException('Declaring class or method name is null')
        self._class = declaring_class
        self._method = method_name
        self._file = file_name
        self._line = int(line_number)

    def getClassName(self):
        return self._class

    def getMethodName(self):
        return self._method

    def getFileName(self):
        return self._file

    def getLineNumber(self):
        return self._line

    def isNativeMethod(self):
        return self._line == -2

    def toString(self):
        if self.isNativeMethod():
            location = 'Native Method'
        elif self._file is None:
            location = 'Unknown Source'
        elif self._line >= 0:
            location = '%s:%d' % (self._file, self._line)
        else:
            location = self._file
        return '%s.%s(%s)' % (self._class, self._method, location)

    def equals(self, other):
        return isinstance(other, StackTraceElement) and (other._class, other._method, other._file, other._line) == (
            self._class, self._method, self._file, self._line)

    def hashCode(self):
        from onegram.emulation.java_lang_core import String
        value = 31 * String.hashCode(self._class) + String.hashCode(self._method)
        value = 31 * value + (String.hashCode(self._file) if self._file is not None else 0)
        return _int32(31 * value + self._line)


def _int32(value):
    value &= 0xffffffff
    return value - (1 << 32) if value & 0x80000000 else value


@java_interface('java.lang.Thread$UncaughtExceptionHandler')
class UncaughtExceptionHandler(JavaObject):
    def uncaughtException(self, thread, error):
        raise AbstractMethodError('uncaughtException')


@java_class('java.lang.ThreadGroup')
class ThreadGroup(UncaughtExceptionHandler):
    def __init__(self, *arguments):
        parent = None
        name = None
        for argument in arguments:
            if isinstance(argument, ThreadGroup):
                parent = argument
            elif argument is not None:
                name = str(argument)
        if parent is None and _main_group:
            parent = Thread.currentThread().getThreadGroup()
        self._name = name
        self._parent = parent
        self._max_priority = parent._max_priority if parent is not None else Thread.MAX_PRIORITY
        self._daemon = parent._daemon if parent is not None else False
        self._destroyed = False
        self._threads = weakref.WeakSet()
        self._groups = weakref.WeakSet()
        if parent is not None:
            with _threads_lock:
                parent._groups.add(self)

    def _snapshot(self):
        with _threads_lock:
            return tuple(self._threads), tuple(self._groups)

    def getName(self):
        return self._name

    def getParent(self):
        return self._parent

    def getMaxPriority(self):
        return self._max_priority

    def setMaxPriority(self, priority):
        priority = int(priority)
        if Thread.MIN_PRIORITY <= priority <= Thread.MAX_PRIORITY:
            self._max_priority = min(priority, self._parent._max_priority) if self._parent is not None else priority
            for group in self._snapshot()[1]:
                group.setMaxPriority(priority)

    def isDaemon(self):
        return self._daemon

    def setDaemon(self, value):
        self._daemon = bool(value)

    def isDestroyed(self):
        return self._destroyed

    def parentOf(self, group):
        while group is not None:
            if group is self:
                return True
            group = group._parent
        return False

    def activeCount(self):
        threads, groups = self._snapshot()
        return sum(1 for thread in threads if thread.isAlive()) + sum(group.activeCount() for group in groups)

    def activeGroupCount(self):
        groups = self._snapshot()[1]
        return len(groups) + sum(group.activeGroupCount() for group in groups)

    def enumerate(self, target, recurse=True):
        items = []
        java = getattr(type(target), '__javaclass__', None)
        component = java.getComponentType() if java is not None else None
        if component is not None and component.getName() == 'java.lang.ThreadGroup':
            pending = list(self._snapshot()[1])
            while pending:
                group = pending.pop(0)
                items.append(group)
                if recurse:
                    pending.extend(group._snapshot()[1])
        else:
            groups = [self]
            while groups:
                group = groups.pop(0)
                threads, children = group._snapshot()
                items.extend(thread for thread in threads if thread.isAlive())
                if recurse:
                    groups.extend(children)
        count = min(len(target), len(items))
        for index in range(count):
            target[index] = items[index]
        return count

    def interrupt(self):
        threads, groups = self._snapshot()
        for thread in threads:
            thread.interrupt()
        for group in groups:
            group.interrupt()

    def uncaughtException(self, thread, error):
        if self._parent is not None:
            self._parent.uncaughtException(thread, error)
            return
        handler = Thread.getDefaultUncaughtExceptionHandler()
        if handler is not None:
            handler.uncaughtException(thread, error)
            return
        from onegram.emulation.java_lang_core import System
        System.err.print('Exception in thread "%s" ' % thread.getName())
        _print_throwable(error, System.err)

    def toString(self):
        return '%s[name=%s,maxpri=%d]' % (type(self).__javaclass__.getName(), self._name, self._max_priority)


def _print_throwable(error, stream):
    if isinstance(error, jvm.JavaException):
        error.printStackTrace(stream)
    else:
        import traceback
        for line in ''.join(traceback.format_exception(type(error), error, error.__traceback__)).rstrip('\n').split('\n'):
            stream.println(line)


_main_group = []


def _java_error(error):
    if isinstance(error, jvm.JavaException):
        return error
    try:
        from onegram.dex import runtime
        return runtime.java_throwable(error)
    except Exception:
        return error


@java_class('java.lang.Thread')
class Thread(jvm.require_class('java.lang.Runnable')._python_class):
    MIN_PRIORITY = 1
    NORM_PRIORITY = 5
    MAX_PRIORITY = 10

    def __init__(self, *arguments):
        group = None
        target = None
        name = None
        stack_size = 0
        inherit = True
        for argument in arguments:
            if isinstance(argument, ThreadGroup):
                group = argument
            elif isinstance(argument, str):
                name = argument
            elif isinstance(argument, bool):
                inherit = argument
            elif isinstance(argument, int):
                stack_size = argument
            elif argument is not None:
                target = argument
        parent = Thread.currentThread()
        if group is None:
            group = parent.getThreadGroup()
        self._setup(group, name if name is not None else 'Thread-%d' % next(_thread_numbers), next(_thread_ids))
        from onegram import scope
        owner = scope.current_plugin()
        if owner is not None:
            self._plugin_owner = weakref.ref(owner)
            self._plugin_generation = scope.current_generation() or owner.thread_generation
            self._plugin_context = scope.capture()
        self._target = target
        self._stack_size = stack_size
        self._daemon = parent.isDaemon()
        self._priority = min(parent.getPriority(), group.getMaxPriority())
        self._context_loader = parent.getContextClassLoader()
        if inherit and parent._inheritable:
            self._inheritable = {local: local.childValue(value) for local, value in list(parent._inheritable.items())}

    def _setup(self, group, name, identifier):
        self._group = group
        self._name = name
        self._id = identifier
        self._target = None
        self._stack_size = 0
        self._daemon = False
        self._priority = Thread.NORM_PRIORITY
        self._context_loader = None
        self._uncaught_handler = None
        self._native = None
        self._started = False
        self._done = False
        self._finished = threading.Condition(threading.Lock())
        self._locals = {}
        self._inheritable = {}
        self._plugin_owner = None
        self._plugin_generation = None
        self._plugin_context = None

    @classmethod
    def _attach(cls, native):
        thread = cls.__new__(cls)
        is_main = native is threading.main_thread()
        group = _main_group[0] if _main_group else None
        thread._setup(group, 'main' if is_main else native.name, 1 if is_main else next(_thread_ids))
        thread._native = native
        thread._started = True
        thread._daemon = bool(native.daemon) and not is_main
        thread._priority = jthreads.state(native).priority
        if group is not None:
            with _threads_lock:
                group._threads.add(thread)
        return thread

    def run(self):
        target = self._target
        if target is None:
            return
        method = getattr(target, 'run', None)
        if method is not None:
            method()
        else:
            target()

    def _bootstrap(self):
        native = threading.current_thread()
        with _threads_lock:
            _java_threads[native] = self
        state = jthreads.state(native)
        state.priority = self._priority
        try:
            if self._priority != Thread.NORM_PRIORITY:
                jthreads.apply_native_priority(jthreads.java_priority_to_native(self._priority))
            if self._plugin_owner is None:
                self.run()
            else:
                self._plugin_context.run(self._run_plugin_target)
        except BaseException as error:
            self._dispatch_uncaught(_java_error(error))
        finally:
            owner = self._plugin_owner() if self._plugin_owner is not None else None
            if owner is not None:
                with owner.thread_lock:
                    owner.java_threads.discard(self)
            self._plugin_context = None
            with self._finished:
                self._done = True
                self._finished.notify_all()
            with _threads_lock:
                if self._group is not None:
                    self._group._threads.discard(self)
                _java_threads.pop(native, None)

    def _run_plugin_target(self):
        from onegram import scope
        owner = self._plugin_owner()
        if owner is None:
            return
        with owner.thread_lock:
            if owner.thread_stopping or owner.thread_generation is not self._plugin_generation:
                return
            if owner.state not in ('loading', 'loaded') or owner.quarantined:
                return
        with scope.plugin(owner, self._plugin_generation):
            self.run()

    def _dispatch_uncaught(self, error):
        handler = self.getUncaughtExceptionHandler()
        try:
            handler.uncaughtException(self, error)
        except BaseException:
            pass

    def start(self):
        from onegram import scope
        with _threads_lock:
            if self._started:
                raise IllegalThreadStateException()
            if self._plugin_owner is not None:
                owner = self._plugin_owner()
                if owner is None:
                    raise IllegalThreadStateException('Plugin is no longer available')
            else:
                owner = scope.current_plugin()
            if owner is not None:
                with owner.thread_lock:
                    if self._plugin_owner is None:
                        self._plugin_owner = weakref.ref(owner)
                        self._plugin_generation = scope.current_generation() or owner.thread_generation
                    if owner.thread_stopping or owner.thread_generation is not self._plugin_generation:
                        raise IllegalThreadStateException('Plugin is no longer active')
                    if owner.state not in ('loading', 'loaded') or owner.quarantined:
                        raise IllegalThreadStateException('Plugin is no longer active')
                    owner.java_threads.add(self)
                    if self._plugin_context is None:
                        self._plugin_context = scope.capture()
            self._started = True
            native = threading.Thread(target=self._bootstrap, name=self._name, daemon=True)
            self._native = native
            jthreads.state(native).priority = self._priority
            _java_threads[native] = self
            if self._group is not None:
                self._group._threads.add(self)
        try:
            native.start()
        except BaseException:
            if owner is not None:
                with owner.thread_lock:
                    owner.java_threads.discard(self)
            self._plugin_context = None
            with _threads_lock:
                if self._group is not None:
                    self._group._threads.discard(self)
                self._started = False
                self._native = None
                _java_threads.pop(native, None)
            raise

    def join(self, milliseconds=0, nanoseconds=0):
        if milliseconds < 0:
            raise IllegalArgumentException('timeout value is negative')
        if self._native is None:
            return
        if self._native is threading.current_thread():
            seconds = milliseconds / 1000.0 + nanoseconds / 1e9 if milliseconds or nanoseconds else None
            if seconds is None:
                jthreads.wait_on(self._finished, None, lambda: False)
            else:
                jthreads.sleep(seconds)
            return
        seconds = milliseconds / 1000.0 + nanoseconds / 1e9 if milliseconds or nanoseconds else None
        jthreads.wait_on(self._finished, seconds, lambda: self._done or not self._native.is_alive())

    def isAlive(self):
        return self._native is not None and self._native.is_alive() and not self._done

    def interrupt(self):
        if self._native is not None:
            jthreads.interrupt(self._native)

    def isInterrupted(self):
        return self._native is not None and jthreads.is_interrupted(self._native)

    @staticmethod
    def interrupted():
        return jthreads.is_interrupted(threading.current_thread(), clear=True)

    def setName(self, name):
        if name is None:
            raise NullPointerException('name cannot be null')
        self._name = str(name)
        if self._native is not None:
            self._native.name = self._name

    def getName(self):
        return self._name

    def setDaemon(self, value):
        if self._started and self.isAlive():
            raise IllegalThreadStateException()
        self._daemon = bool(value)

    def isDaemon(self):
        return self._daemon

    def setPriority(self, value):
        value = int(value)
        if not Thread.MIN_PRIORITY <= value <= Thread.MAX_PRIORITY:
            raise IllegalArgumentException('Priority out of range: %d' % value)
        if self._group is not None:
            value = min(value, self._group.getMaxPriority())
        self._priority = value
        if self._native is not None:
            jthreads.state(self._native).priority = value
            if self._native is threading.current_thread():
                jthreads.apply_native_priority(jthreads.java_priority_to_native(value))

    def getPriority(self):
        return self._priority

    def getId(self):
        return self._id

    def threadId(self):
        return self._id

    def getThreadGroup(self):
        return None if self._done else self._group

    def getContextClassLoader(self):
        if self._context_loader is None:
            return application_class_loader()
        return self._context_loader

    def setContextClassLoader(self, loader):
        self._context_loader = loader

    def getState(self):
        if not self._started:
            return Thread.State.NEW
        if self._done or (self._native is not None and not self._native.is_alive() and self._native.ident is not None):
            return Thread.State.TERMINATED
        state = jthreads.state(self._native)
        if state.blocker is not None:
            return Thread.State.WAITING
        return Thread.State.RUNNABLE

    def getStackTrace(self):
        frames = sys._current_frames().get(self._native.ident) if self._native is not None and self._native.ident is not None else None
        if frames is None:
            return jvm.array_type(StackTraceElement)([])
        probe = jvm.JavaException.__new__(jvm.JavaException)
        probe._frame = frames
        probe._stack_trace = None
        return probe.getStackTrace()

    def getUncaughtExceptionHandler(self):
        if self._uncaught_handler is not None:
            return self._uncaught_handler
        return self._group if self._group is not None else _main_group[0]

    def setUncaughtExceptionHandler(self, handler):
        self._uncaught_handler = handler

    @staticmethod
    def getDefaultUncaughtExceptionHandler():
        return _default_uncaught_handler[0]

    @staticmethod
    def setDefaultUncaughtExceptionHandler(handler):
        _default_uncaught_handler[0] = handler

    @staticmethod
    def holdsLock(value):
        if value is None:
            raise NullPointerException()
        from onegram.dex import runtime
        lock = runtime.monitor(value)
        owned = getattr(lock, '_is_owned', None)
        return bool(owned()) if owned is not None else False

    @staticmethod
    def activeCount():
        return Thread.currentThread().getThreadGroup().activeCount()

    @staticmethod
    def enumerate(target):
        return Thread.currentThread().getThreadGroup().enumerate(target)

    @staticmethod
    def getAllStackTraces():
        from onegram.jcollections import HashMap
        result = HashMap()
        for native in threading.enumerate():
            thread = Thread._for(native)
            result.put(thread, thread.getStackTrace())
        return result

    @staticmethod
    def dumpStack():
        from onegram.emulation.java_lang_core import System
        Exception('Stack trace').printStackTrace(System.err)

    def checkAccess(self):
        pass

    def countStackFrames(self):
        return len(self.getStackTrace())

    def stop(self, *arguments):
        raise UnsupportedOperationException()

    def suspend(self):
        raise UnsupportedOperationException()

    def resume(self):
        raise UnsupportedOperationException()

    def destroy(self):
        raise UnsupportedOperationException()

    @staticmethod
    def sleep(milliseconds, nanoseconds=0):
        if milliseconds < 0:
            raise IllegalArgumentException('timeout value is negative')
        if not 0 <= nanoseconds <= 999999:
            raise IllegalArgumentException('nanosecond timeout value out of range')
        jthreads.sleep(milliseconds / 1000.0 + nanoseconds / 1e9)

    @staticmethod
    def onSpinWait():
        pass

    @staticmethod
    def _for(native):
        with _threads_lock:
            thread = _java_threads.get(native)
            if thread is None:
                thread = Thread._attach(native)
                _java_threads[native] = thread
            return thread

    @staticmethod
    def currentThread():
        return Thread._for(threading.current_thread())

    def toString(self):
        group = self.getThreadGroup()
        return 'Thread[%s,%d,%s]' % (self._name, self._priority, group.getName() if group is not None else '')

    def equals(self, other):
        return self is other

    def hashCode(self):
        return id(self) & 0x7fffffff


setattr(Thread, 'yield', staticmethod(lambda: _time.sleep(0)))
Thread.UncaughtExceptionHandler = UncaughtExceptionHandler


@java_class('java.lang.Thread$State')
class _ThreadState(Enum):
    pass


define_enum(_ThreadState, ('NEW', 'RUNNABLE', 'BLOCKED', 'WAITING', 'TIMED_WAITING', 'TERMINATED'))
Thread.State = _ThreadState


def _create_main_group():
    system = ThreadGroup.__new__(ThreadGroup)
    system._name = 'system'
    system._parent = None
    system._max_priority = Thread.MAX_PRIORITY
    system._daemon = False
    system._destroyed = False
    system._threads = weakref.WeakSet()
    system._groups = weakref.WeakSet()
    main = ThreadGroup.__new__(ThreadGroup)
    main._name = 'main'
    main._parent = system
    main._max_priority = Thread.MAX_PRIORITY
    main._daemon = False
    main._destroyed = False
    main._threads = weakref.WeakSet()
    main._groups = weakref.WeakSet()
    system._groups.add(main)
    _main_group.append(main)
    _main_group.append(system)


_create_main_group()


@java_class('java.lang.ThreadLocal')
class ThreadLocal(JavaObject):
    def __init__(self):
        pass

    @staticmethod
    def withInitial(supplier):
        if supplier is None:
            raise NullPointerException()
        return _SuppliedThreadLocal(supplier)

    def initialValue(self):
        return None

    def _map(self, thread):
        return thread._locals

    def get(self):
        values = self._map(Thread.currentThread())
        if self in values:
            return values[self]
        value = self.initialValue()
        values[self] = value
        return value

    def set(self, value):
        self._map(Thread.currentThread())[self] = value

    def remove(self):
        self._map(Thread.currentThread()).pop(self, None)

    def __hash__(self):
        return id(self)

    def __eq__(self, other):
        return self is other


class _SuppliedThreadLocal(ThreadLocal):
    def __init__(self, supplier):
        self._supplier = supplier

    def initialValue(self):
        supplier = self._supplier
        method = getattr(supplier, 'get', None)
        return method() if method is not None else supplier()


jvm.bind(_SuppliedThreadLocal, 'java.lang.ThreadLocal$SuppliedThreadLocal')


@java_class('java.lang.InheritableThreadLocal')
class InheritableThreadLocal(ThreadLocal):
    def childValue(self, parent_value):
        return parent_value

    def _map(self, thread):
        return thread._inheritable


@java_class('java.lang.Runtime')
class Runtime(JavaObject):
    _instance = None
    _lock = threading.Lock()

    def __init__(self):
        self._hooks = []
        import atexit
        atexit.register(self._run_hooks)

    @staticmethod
    def getRuntime():
        with Runtime._lock:
            if Runtime._instance is None:
                Runtime._instance = Runtime()
            return Runtime._instance

    def availableProcessors(self):
        import os
        return os.cpu_count() or 1

    def _memory(self):
        import os
        try:
            return os.sysconf('SC_PAGE_SIZE') * os.sysconf('SC_PHYS_PAGES')
        except (ValueError, OSError, AttributeError):
            import ctypes
            value = ctypes.c_uint64(0)
            size = ctypes.c_size_t(ctypes.sizeof(value))
            if ctypes.CDLL(None).sysctlbyname(b'hw.memsize', ctypes.byref(value), ctypes.byref(size), None, ctypes.c_size_t(0)) == 0:
                return value.value
            return 0

    def maxMemory(self):
        return int(self._memory())

    def totalMemory(self):
        import resource
        usage = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
        return int(usage if host.DARWIN else usage * 1024)

    def freeMemory(self):
        return max(0, self.maxMemory() - self.totalMemory())

    def gc(self):
        import gc
        gc.collect()

    def runFinalization(self):
        import gc
        gc.collect()

    def addShutdownHook(self, hook):
        with Runtime._lock:
            if hook in self._hooks:
                raise IllegalArgumentException('Hook previously registered')
            self._hooks.append(hook)

    def removeShutdownHook(self, hook):
        with Runtime._lock:
            if hook in self._hooks:
                self._hooks.remove(hook)
                return True
            return False

    def _run_hooks(self):
        with Runtime._lock:
            hooks = list(self._hooks)
            self._hooks = []
        for hook in hooks:
            try:
                hook.run()
            except BaseException:
                pass

    def exec(self, command, *arguments):
        from onegram.emulation import java_process
        environment = arguments[0] if arguments else None
        directory = arguments[1] if len(arguments) > 1 else None
        return java_process.runtime_exec(command, environment, directory)

    def exit(self, status):
        raise SecurityException('Runtime.exit is not permitted for plugins')

    halt = exit


@java_class('java.lang.ClassLoader')
class ClassLoader(JavaObject):
    def __init__(self, parent=None):
        self._parent = parent
        self._loaded = {}

    def getParent(self):
        return self._parent

    def loadClass(self, name, resolve=False):
        name = str(name)
        loaded = self._loaded.get(name)
        if loaded is not None:
            return loaded
        if self._parent is not None:
            try:
                return self._parent.loadClass(name)
            except jvm.ClassNotFoundException:
                pass
        found = self.findClass(name)
        self._loaded[name] = found
        return found

    def _find_optional(self, name):
        loaded = self._loaded.get(name)
        if loaded is not None:
            return loaded
        if self._parent is not None:
            found = self._parent._find_optional(name)
            if found is not None:
                return found
        try:
            found = self.findClass(name)
        except jvm.ClassNotFoundException:
            return None
        self._loaded[name] = found
        return found

    def findClass(self, name):
        raise jvm.ClassNotFoundException(name)

    def findLoadedClass(self, name):
        return self._loaded.get(str(name))

    def getResource(self, name):
        found = self._parent.getResource(name) if self._parent is not None else None
        if found is None:
            found = self.findResource(name)
        return found

    def getResources(self, name):
        from onegram import jcollections
        found = []
        if self._parent is not None:
            found.extend(_enumeration_items(self._parent.getResources(name)))
        found.extend(_enumeration_items(self.findResources(name)))
        return jcollections.Enumeration(found)

    def findResource(self, name):
        return None

    def findResources(self, name):
        from onegram.emulation.java_util_collections import Collections
        return Collections.emptyEnumeration()

    def getResourceAsStream(self, name):
        url = self.getResource(name)
        if url is None:
            return None
        try:
            return url.openStream()
        except jvm.require_class('java.io.IOException')._python_class:
            return None

    @staticmethod
    def getSystemResource(name):
        return ClassLoader.getSystemClassLoader().getResource(name)

    @staticmethod
    def getSystemResources(name):
        return ClassLoader.getSystemClassLoader().getResources(name)

    @staticmethod
    def getSystemResourceAsStream(name):
        return ClassLoader.getSystemClassLoader().getResourceAsStream(name)

    def getPackage(self, name):
        return None

    @staticmethod
    def getSystemClassLoader():
        return application_class_loader()

    def toString(self):
        return '%s[%s]' % (type(self).__javaclass__.getName(), type(self).__name__)


def _enumeration_items(enumeration):
    items = []
    while enumeration.hasMoreElements():
        items.append(enumeration.nextElement())
    return items


@java_class('java.lang.BootClassLoader')
class BootClassLoader(ClassLoader):
    def __init__(self):
        ClassLoader.__init__(self, None)

    def findClass(self, name):
        found = jvm.find_class(name)
        if found is None or not _is_boot_class(found.getName()):
            raise jvm.ClassNotFoundException(name)
        return found

    def loadClass(self, name, resolve=False):
        return self.findClass(str(name))

    def _find_optional(self, name):
        found = jvm.find_class(name)
        return found if found is not None and _is_boot_class(found.getName()) else None

    @staticmethod
    def getInstance():
        return _boot_loader


_BOOT_PREFIXES = ('java.', 'javax.', 'android.', 'dalvik.', 'libcore.', 'org.json.', 'org.xml.', 'org.w3c.', 'sun.')


def _is_boot_class(name):
    base = name.lstrip('[').lstrip('L')
    return base in PRIMITIVES or base.startswith(_BOOT_PREFIXES)


_boot_loader = BootClassLoader()
APPLICATION_PATH = '/data/app/com.exteragram.messenger/base.apk'
_application_loader = None
_application_loader_lock = threading.Lock()


class ApplicationClassLoader(ClassLoader):
    def __init__(self, parent):
        ClassLoader.__init__(self, parent)

    def findClass(self, name):
        found = jvm.find_class(str(name))
        if found is None or class_loader_for(found.getName()) is not self:
            raise jvm.ClassNotFoundException(name)
        return found

    def _find_optional(self, name):
        found = self._parent._find_optional(name) if self._parent is not None else None
        if found is not None:
            return found
        found = jvm.find_class(name)
        return found if found is not None and class_loader_for(found.getName()) is self else None

    def _path_list(self):
        return 'DexPathList[[zip file "%s"],nativeLibraryDirectories=[/system/lib64, /system_ext/lib64]]' % APPLICATION_PATH


def application_class_loader():
    global _application_loader
    with _application_loader_lock:
        if _application_loader is None:
            _application_loader = ApplicationClassLoader(_boot_loader)
        return _application_loader


def class_loader_for(name):
    if _is_boot_class(name):
        return _boot_loader
    return application_class_loader()


@java_class('java.lang.ref.ReferenceQueue')
class ReferenceQueue(JavaObject):
    def __init__(self):
        self._items = []
        self._condition = threading.Condition()

    def _enqueue(self, reference):
        with self._condition:
            self._items.append(reference)
            self._condition.notify_all()

    def poll(self):
        with self._condition:
            return self._items.pop(0) if self._items else None

    def remove(self, timeout=0):
        seconds = timeout / 1000.0 if timeout else None
        if not jthreads.wait_on(self._condition, seconds, lambda: bool(self._items)):
            return None
        with self._condition:
            return self._items.pop(0) if self._items else None


@java_class('java.lang.ref.Reference')
class Reference(JavaObject):
    def __init__(self, referent, queue=None):
        self._queue = queue
        self._enqueued = False
        self._strong = None
        self._weak = None
        self._attach(referent)

    def _attach(self, referent):
        self._strong = referent

    def get(self):
        return self._strong

    def refersTo(self, value):
        return self.get() is value

    def clear(self):
        self._strong = None
        self._weak = None

    def enqueue(self):
        self.clear()
        return self._push()

    def _push(self):
        if self._queue is None or self._enqueued:
            return False
        self._enqueued = True
        self._queue._enqueue(self)
        return True

    def isEnqueued(self):
        return self._enqueued


@java_class('java.lang.ref.WeakReference')
class WeakReference(Reference):
    def _attach(self, referent):
        import weakref
        if referent is None:
            return
        try:
            self._weak = weakref.ref(referent, self._collected)
        except TypeError:
            self._strong = referent

    def _collected(self, _reference):
        self._weak = None
        self._push()

    def get(self):
        if self._weak is not None:
            return self._weak()
        return self._strong


@java_class('java.lang.ref.SoftReference')
class SoftReference(Reference):
    pass


@java_class('java.lang.ref.PhantomReference')
class PhantomReference(WeakReference):
    def get(self):
        return None


_ARRAY_PRIMITIVES = ('int', 'long', 'short', 'byte', 'char', 'boolean', 'float', 'double')


def _array_class(value):
    java = getattr(type(value), '__javaclass__', None)
    if java is None or not java.isArray():
        raise IllegalArgumentException('Argument is not an array')
    return java


@java_class('java.lang.reflect.Array')
class Array(JavaObject):
    @staticmethod
    def newInstance(component, *dimensions):
        if len(dimensions) == 1 and isinstance(dimensions[0], (list, tuple)):
            dimensions = tuple(dimensions[0])
        if not dimensions:
            raise IllegalArgumentException('Empty dimensions array')
        for size in dimensions:
            if int(size) < 0:
                raise NegativeArraySizeException(str(size))
        element = component
        for _ in range(len(dimensions) - 1):
            element = jvm.array_type(element).__javaclass__
        return Array._build(element, [int(size) for size in dimensions])

    @staticmethod
    def _build(element, dimensions):
        cls = jvm.array_type(element)
        if len(dimensions) == 1:
            return cls(dimensions[0])
        inner = element.getComponentType()
        return cls([Array._build(inner, dimensions[1:]) for _ in range(dimensions[0])])

    @staticmethod
    def getLength(array):
        _array_class(array)
        return len(array)

    @staticmethod
    def get(array, index):
        _array_class(array)
        index = int(index)
        if index < 0 or index >= len(array):
            raise ArrayIndexOutOfBoundsException('length=%d; index=%d' % (len(array), index))
        return list.__getitem__(array, index)

    @staticmethod
    def set(array, index, value):
        java = _array_class(array)
        index = int(index)
        if index < 0 or index >= len(array):
            raise ArrayIndexOutOfBoundsException('length=%d; index=%d' % (len(array), index))
        component = java.getComponentType()
        if value is None and component is not None and component.isPrimitive():
            raise IllegalArgumentException('Primitive array element cannot be null')
        if value is not None and component is not None and not component.isPrimitive() and component.getName() != 'java.lang.Object' and not component.isInstance(value):
            raise IllegalArgumentException('array element type mismatch')
        array[index] = value


def _typed_accessors():
    for name in _ARRAY_PRIMITIVES:
        suffix = name[0].upper() + name[1:]
        setattr(Array, 'get' + suffix, staticmethod(Array.get))
        setattr(Array, 'set' + suffix, staticmethod(Array.set))


_typed_accessors()
jvm.bind(jvm.Method, 'java.lang.reflect.Method')
jvm.bind(jvm.Constructor, 'java.lang.reflect.Constructor')
jvm.bind(jvm.Field, 'java.lang.reflect.Field')
jvm.bind(jvm.Modifier, 'java.lang.reflect.Modifier')


@java_interface('java.lang.reflect.Type')
class Type(JavaObject):
    __java_isinstance__ = staticmethod(lambda value: isinstance(value, jvm.JavaClass))

    def getTypeName(self):
        return self.toString()


@java_interface('java.lang.reflect.Member')
class Member(JavaObject):
    __java_isinstance__ = staticmethod(lambda value: isinstance(value, (jvm._Executable, jvm.Field)))
    PUBLIC = 0
    DECLARED = 1


@java_interface('java.lang.reflect.AnnotatedElement')
class AnnotatedElement(JavaObject):
    __java_isinstance__ = staticmethod(lambda value: isinstance(value, (jvm._Member, jvm.JavaClass)))


@java_interface('java.lang.reflect.GenericDeclaration')
class GenericDeclaration(AnnotatedElement):
    __java_isinstance__ = staticmethod(lambda value: isinstance(value, (jvm._Executable, jvm.JavaClass)))


jvm.bind(jvm._Member, 'java.lang.reflect.AccessibleObject')
jvm.bind(jvm._Executable, 'java.lang.reflect.Executable')


@java_class('java.lang.reflect.Parameter')
class Parameter(JavaObject):
    def __init__(self, name, kind, executable, index):
        self._name = name
        self._type = kind
        self._executable = executable
        self._index = index

    def getName(self):
        return self._name

    def isNamePresent(self):
        return False

    def getType(self):
        return self._type

    def getParameterizedType(self):
        return self._type

    def getModifiers(self):
        return 0

    def getDeclaringExecutable(self):
        return self._executable

    def isImplicit(self):
        return False

    def isSynthetic(self):
        return False

    def isVarArgs(self):
        return self._executable.isVarArgs() and self._index == self._executable.getParameterCount() - 1

    def getAnnotations(self):
        rows = self._executable.getParameterAnnotations()
        return rows[self._index] if self._index < len(rows) else jvm.array_type(jvm.require_class('java.lang.annotation.Annotation'))([])

    getDeclaredAnnotations = getAnnotations

    def getAnnotation(self, annotation_class):
        for annotation in self.getAnnotations():
            if annotation.annotationType() == annotation_class:
                return annotation
        return None

    def isAnnotationPresent(self, annotation_class):
        return self.getAnnotation(annotation_class) is not None

    def toString(self):
        return '%s %s' % (self._type.getTypeName() if self._type is not None else 'java.lang.Object', self._name)


@java_interface('java.lang.annotation.Annotation')
class Annotation(JavaObject):
    def annotationType(self):
        raise AbstractMethodError('annotationType')


@java_class('java.lang.annotation.RetentionPolicy')
class RetentionPolicy(Enum):
    pass


define_enum(RetentionPolicy, ('SOURCE', 'CLASS', 'RUNTIME'))


@java_class('java.lang.annotation.ElementType')
class ElementType(Enum):
    pass


define_enum(ElementType, ('TYPE', 'FIELD', 'METHOD', 'PARAMETER', 'CONSTRUCTOR', 'LOCAL_VARIABLE', 'ANNOTATION_TYPE', 'PACKAGE', 'TYPE_PARAMETER',
                          'TYPE_USE', 'MODULE', 'RECORD_COMPONENT'))


def _annotation_type(name):
    return jvm.register(type(name.rsplit('.', 1)[-1], (Annotation,), {'__module__': __name__}), name, True)


for _annotation_name in ('java.lang.annotation.Retention', 'java.lang.annotation.Target', 'java.lang.annotation.Documented',
                         'java.lang.annotation.Inherited', 'java.lang.annotation.Repeatable', 'java.lang.annotation.Native',
                         'java.lang.FunctionalInterface', 'java.lang.Deprecated', 'java.lang.Override', 'java.lang.SuppressWarnings',
                         'java.lang.SafeVarargs'):
    _annotation_type(_annotation_name)


@java_class('java.lang.annotation.AnnotationFormatError')
class AnnotationFormatError(Error):
    pass


@java_class('java.lang.annotation.AnnotationTypeMismatchException')
class AnnotationTypeMismatchException(RuntimeException):
    pass


@java_class('java.lang.annotation.IncompleteAnnotationException')
class IncompleteAnnotationException(RuntimeException):
    pass


@java_interface('java.lang.reflect.InvocationHandler')
class InvocationHandler(JavaObject):
    def invoke(self, proxy, method, arguments):
        raise AbstractMethodError('java.lang.reflect.InvocationHandler.invoke')


_proxy_numbers = itertools.count(0)
_proxy_classes = {}
_proxy_lock = threading.Lock()


def _object_method(name, *parameters):
    return jvm.find_class('java.lang.Object').getMethod(name, *parameters)


def _proxy_function(name, members):
    def proxy_method(self, *arguments):
        candidates = [member for member in members if member.getParameterCount() == len(arguments)]
        member = candidates[0] if len(candidates) == 1 else next((item for item in candidates if item.accepts(arguments)), candidates[0] if candidates else None)
        if member is None:
            raise jvm.require_class('java.lang.NoSuchMethodError')._python_class('%s.%s' % (type(self).__javaclass__.getName(), name))
        values = jvm.array_type('java.lang.Object')(list(arguments)) if arguments else None
        result = self.h.invoke(self, member, values)
        returns = member.getReturnType() if hasattr(member, 'getReturnType') else None
        if result is None and returns is not None and returns.isPrimitive() and returns.getName() != 'void':
            raise NullPointerException('Proxy handler returned null for primitive return type %s' % returns.getName())
        return result
    proxy_method.__name__ = name
    return proxy_method


def _proxy_members(interfaces):
    grouped = {}
    for interface in interfaces:
        for member in interface.getMethods():
            if getattr(member, 'static', False):
                continue
            grouped.setdefault(member.getName(), []).append(member)
    return grouped


def _proxy_bases(interfaces):
    from onegram.dex import runtime
    bases = [Proxy]
    for interface in interfaces:
        python = interface._python_class
        if python is None or any(issubclass(base, python) for base in bases):
            continue
        trial = bases + [python]
        if runtime._consistent(trial):
            bases = trial
    return tuple(bases)


@java_class('java.lang.reflect.Proxy')
class Proxy(JavaObject):
    def __init__(self, handler):
        if handler is None:
            raise NullPointerException()
        self.h = handler

    @staticmethod
    def getProxyClass(loader, *interfaces):
        if len(interfaces) == 1 and isinstance(interfaces[0], (list, tuple)):
            interfaces = tuple(interfaces[0])
        resolved = []
        for interface in interfaces:
            java = jvm.find_class(interface)
            if java is None or not java.isInterface():
                raise IllegalArgumentException('%s is not an interface' % (java.getName() if java is not None else interface))
            if java in resolved:
                raise IllegalArgumentException('repeated interface: ' + java.getName())
            resolved.append(java)
        key = tuple(id(java) for java in resolved)
        with _proxy_lock:
            cached = _proxy_classes.get(key)
            if cached is not None:
                return cached
            number = next(_proxy_numbers)
            namespace = {'__module__': __name__, '__proxy_interfaces__': tuple(resolved)}
            for name, members in _proxy_members(resolved).items():
                if name.isidentifier():
                    namespace[name] = _proxy_function(name, members)
            namespace['hashCode'] = _proxy_function('hashCode', [_object_method('hashCode')])
            namespace['equals'] = _proxy_function('equals', [_object_method('equals', jvm.find_class('java.lang.Object'))])
            namespace['toString'] = _proxy_function('toString', [_object_method('toString')])
            python = type('$Proxy%d' % number, _proxy_bases(resolved), namespace)
            java = jvm.JavaClass('$Proxy%d' % number, python, False)
            java._loader = loader
            python.__javaclass__ = java
            python.__javaname__ = java.getName()
            _proxy_classes[key] = java
            return java

    @staticmethod
    def newProxyInstance(loader, interfaces, handler):
        if handler is None:
            raise NullPointerException()
        java = Proxy.getProxyClass(loader, interfaces)
        return java._python_class(handler)

    @staticmethod
    def isProxyClass(clazz):
        python = getattr(clazz, '_python_class', None)
        return python is not None and '__proxy_interfaces__' in python.__dict__

    @staticmethod
    def getInvocationHandler(proxy):
        if not isinstance(proxy, Proxy):
            raise IllegalArgumentException('not a proxy instance')
        return proxy.h
