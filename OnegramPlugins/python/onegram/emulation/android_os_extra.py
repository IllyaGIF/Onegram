import ctypes
import ctypes.util
import os
import sys
import threading
import time

from onegram import host, jcollections, jvm
from onegram.emulation import java_io, java_lang, native_icu
from onegram.emulation.android_os import Parcelable
from onegram.emulation.android_system import ErrnoException, Os, OsConstants
from onegram.emulation.android_util_misc import AndroidException
from onegram.emulation.java_io import Closeable, FileDescriptor, FileInputStream, FileOutputStream
from onegram.emulation.java_lang_core import Runnable
from onegram.jvm import JavaObject, java_class, java_interface

MODE_WORLD_READABLE = 0x00000001
MODE_WORLD_WRITEABLE = 0x00000002
MODE_READ_ONLY = 0x10000000
MODE_WRITE_ONLY = 0x20000000
MODE_READ_WRITE = 0x30000000
MODE_CREATE = 0x08000000
MODE_TRUNCATE = 0x04000000
MODE_APPEND = 0x02000000


def _exc(name, message=None):
    return jcollections._exc(name, message)


def _open_flags(mode):
    access = mode & MODE_READ_WRITE
    if access == MODE_READ_WRITE:
        flags = OsConstants.O_RDWR
    elif access == MODE_WRITE_ONLY:
        flags = OsConstants.O_WRONLY
    else:
        flags = OsConstants.O_RDONLY
    if mode & MODE_CREATE:
        flags |= OsConstants.O_CREAT
    if mode & MODE_TRUNCATE:
        flags |= OsConstants.O_TRUNC
    if mode & MODE_APPEND:
        flags |= OsConstants.O_APPEND
    return flags


@java_class('android.os.ParcelFileDescriptor')
class ParcelFileDescriptor(Closeable, Parcelable):
    MODE_WORLD_READABLE = MODE_WORLD_READABLE
    MODE_WORLD_WRITEABLE = MODE_WORLD_WRITEABLE
    MODE_READ_ONLY = MODE_READ_ONLY
    MODE_WRITE_ONLY = MODE_WRITE_ONLY
    MODE_READ_WRITE = MODE_READ_WRITE
    MODE_CREATE = MODE_CREATE
    MODE_TRUNCATE = MODE_TRUNCATE
    MODE_APPEND = MODE_APPEND
    PARCELABLE_WRITE_RETURN_VALUE = 1

    CREATOR = None

    def __init__(self, descriptor, *comm_channel):
        if isinstance(descriptor, ParcelFileDescriptor):
            self._wrapped = descriptor
            self._descriptor = descriptor._descriptor
            self._comm = None
        else:
            if descriptor is None:
                raise _exc('java.lang.NullPointerException', 'FileDescriptor must not be null')
            self._wrapped = None
            self._descriptor = descriptor
            self._comm = comm_channel[0] if comm_channel else None
        self._closed = False

    @staticmethod
    def open(file, mode, *handler):
        mode = int(mode)
        if mode & MODE_READ_WRITE == 0:
            raise _exc('java.lang.IllegalArgumentException', 'Must specify MODE_READ_ONLY, MODE_WRITE_ONLY, or MODE_READ_WRITE')
        permissions = OsConstants.S_IRWXU | OsConstants.S_IRWXG
        if mode & MODE_WORLD_READABLE:
            permissions |= OsConstants.S_IROTH
        if mode & MODE_WORLD_WRITEABLE:
            permissions |= OsConstants.S_IWOTH
        try:
            descriptor = Os.open(file.getPath(), _open_flags(mode), permissions)
        except ErrnoException as error:
            raise java_io.FileNotFoundException(error.getMessage())
        return ParcelFileDescriptor(descriptor)

    @staticmethod
    def parseMode(mode):
        table = {'r': MODE_READ_ONLY, 'w': MODE_WRITE_ONLY | MODE_CREATE | MODE_TRUNCATE, 'wt': MODE_WRITE_ONLY | MODE_CREATE | MODE_TRUNCATE,
                 'wa': MODE_WRITE_ONLY | MODE_CREATE | MODE_APPEND, 'rw': MODE_READ_WRITE | MODE_CREATE,
                 'rwt': MODE_READ_WRITE | MODE_CREATE | MODE_TRUNCATE}
        if mode not in table:
            raise _exc('java.lang.IllegalArgumentException', "Bad mode '%s'" % mode)
        return table[mode]

    @staticmethod
    def wrap(descriptor, *handler):
        return ParcelFileDescriptor(descriptor.dup())

    @staticmethod
    def fromFd(fd):
        return ParcelFileDescriptor(Os.dup(FileDescriptor(int(fd))))

    @staticmethod
    def adoptFd(fd):
        return ParcelFileDescriptor(FileDescriptor(int(fd)))

    @staticmethod
    def fromSocket(socket):
        return ParcelFileDescriptor(Os.dup(FileDescriptor(socket.fileno())))

    @staticmethod
    def createPipe():
        reader, writer = Os.pipe2(OsConstants.O_CLOEXEC)
        return jvm.array_type(ParcelFileDescriptor)([ParcelFileDescriptor(reader), ParcelFileDescriptor(writer)])

    @staticmethod
    def createReliablePipe():
        return ParcelFileDescriptor.createPipe()

    @staticmethod
    def createSocketPair(*kind):
        import socket
        first, second = socket.socketpair()
        result = [ParcelFileDescriptor(FileDescriptor(first.detach())), ParcelFileDescriptor(FileDescriptor(second.detach()))]
        return jvm.array_type(ParcelFileDescriptor)(result)

    def dup(self, *source):
        if source:
            return ParcelFileDescriptor(Os.dup(source[0]))
        return ParcelFileDescriptor(Os.dup(self.getFileDescriptor()))

    def getFileDescriptor(self):
        if self._wrapped is not None:
            return self._wrapped.getFileDescriptor()
        return self._descriptor

    def getStatSize(self):
        if self._wrapped is not None:
            return self._wrapped.getStatSize()
        try:
            result = Os.fstat(self._descriptor)
        except ErrnoException:
            return -1
        if OsConstants.S_ISREG(result.st_mode) or OsConstants.S_ISLNK(result.st_mode):
            return result.st_size
        return -1

    def getFd(self):
        if self._wrapped is not None:
            return self._wrapped.getFd()
        if self._closed:
            raise _exc('java.lang.IllegalStateException', 'Already closed')
        return self._descriptor.fileno()

    def detachFd(self):
        if self._wrapped is not None:
            return self._wrapped.detachFd()
        if self._closed:
            raise _exc('java.lang.IllegalStateException', 'Already closed')
        value = self._descriptor.fileno()
        self._descriptor = FileDescriptor(-1)
        self._closed = True
        return value

    def close(self):
        if self._wrapped is not None:
            self._closed = True
            self._wrapped.close()
            return
        if self._closed:
            return
        self._closed = True
        if self._descriptor.valid():
            try:
                Os.close(self._descriptor)
            except ErrnoException:
                pass

    def closeWithError(self, message):
        self.close()

    def canDetectErrors(self):
        return False

    def checkError(self):
        pass

    def describeContents(self):
        if self._wrapped is not None:
            return self._wrapped.describeContents()
        return Parcelable.CONTENTS_FILE_DESCRIPTOR

    def writeToParcel(self, out, flags):
        if self._wrapped is not None:
            self._wrapped.writeToParcel(out, flags)
            return
        if self._comm is not None:
            out.writeInt(1)
            out.writeFileDescriptor(self._descriptor)
            out.writeFileDescriptor(self._comm)
        else:
            out.writeInt(0)
            out.writeFileDescriptor(self._descriptor)
        if int(flags) & Parcelable.PARCELABLE_WRITE_RETURN_VALUE and not self._closed:
            self.close()

    def toString(self):
        return '{ParcelFileDescriptor: %s}' % jcollections.jstr(self._descriptor)


class _ParcelFileDescriptorCreator(Parcelable.Creator):
    def createFromParcel(self, source):
        has_comm_channel = source.readInt()
        descriptor = source.readRawFileDescriptor()
        comm_channel = source.readRawFileDescriptor() if has_comm_channel != 0 else None
        return ParcelFileDescriptor(descriptor, comm_channel) if comm_channel is not None else ParcelFileDescriptor(descriptor)

    def newArray(self, size):
        return jvm.array_type(ParcelFileDescriptor)(int(size))


@java_class('android.os.ParcelFileDescriptor$AutoCloseInputStream')
class AutoCloseInputStream(FileInputStream):
    def __init__(self, descriptor):
        FileInputStream.__init__(self, descriptor.getFileDescriptor())
        self._parcel = descriptor

    def close(self):
        try:
            FileInputStream.close(self)
        finally:
            self._parcel.close()


@java_class('android.os.ParcelFileDescriptor$AutoCloseOutputStream')
class AutoCloseOutputStream(FileOutputStream):
    def __init__(self, descriptor):
        FileOutputStream.__init__(self, descriptor.getFileDescriptor())
        self._parcel = descriptor

    def close(self):
        try:
            FileOutputStream.close(self)
        finally:
            self._parcel.close()


ParcelFileDescriptor.AutoCloseInputStream = AutoCloseInputStream
ParcelFileDescriptor.CREATOR = jvm.register(_ParcelFileDescriptorCreator, 'android.os.ParcelFileDescriptor$2')()
ParcelFileDescriptor.AutoCloseOutputStream = AutoCloseOutputStream


class _MallocStatistics(ctypes.Structure):
    _fields_ = [('blocks_in_use', ctypes.c_uint), ('size_in_use', ctypes.c_size_t), ('max_size_in_use', ctypes.c_size_t),
                ('size_allocated', ctypes.c_size_t)]


class _Mallinfo2(ctypes.Structure):
    _fields_ = [(name, ctypes.c_size_t) for name in ('arena', 'ordblks', 'smblks', 'hblks', 'hblkhd', 'usmblks', 'fsmblks', 'uordblks', 'fordblks',
                                                     'keepcost')]


def _heap():
    library = ctypes.CDLL(ctypes.util.find_library('c') or None)
    if host.DARWIN:
        statistics = _MallocStatistics()
        function = library.malloc_zone_statistics
        function.argtypes = (ctypes.c_void_p, ctypes.POINTER(_MallocStatistics))
        function.restype = None
        function(None, ctypes.byref(statistics))
        return statistics.size_allocated, statistics.size_in_use, statistics.size_allocated - statistics.size_in_use
    function = getattr(library, 'mallinfo2', None)
    if function is None:
        return 0, 0, 0
    function.restype = _Mallinfo2
    info = function()
    return info.arena + info.hblkhd, info.uordblks + info.hblkhd, info.fordblks


def _resident_kilobytes():
    import resource
    usage = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
    return usage // 1024 if host.DARWIN else usage


@java_class('android.os.Debug$MemoryInfo')
class MemoryInfo(JavaObject):
    def __init__(self):
        self.dalvikPss = 0
        self.dalvikPrivateDirty = 0
        self.dalvikSharedDirty = 0
        self.nativePss = 0
        self.nativePrivateDirty = 0
        self.nativeSharedDirty = 0
        self.otherPss = 0
        self.otherPrivateDirty = 0
        self.otherSharedDirty = 0

    def getTotalPss(self):
        return self.dalvikPss + self.nativePss + self.otherPss

    def getTotalPrivateDirty(self):
        return self.dalvikPrivateDirty + self.nativePrivateDirty + self.otherPrivateDirty

    def getTotalSharedDirty(self):
        return self.dalvikSharedDirty + self.nativeSharedDirty + self.otherSharedDirty

    def getTotalPrivateClean(self):
        return 0

    def getTotalSharedClean(self):
        return 0

    def getTotalSwappablePss(self):
        return 0

    def getMemoryStat(self, name):
        stats = self.getMemoryStats()
        return stats.get(name)

    def getMemoryStats(self):
        result = jcollections.HashMap()
        result.put('summary.java-heap', str(self.dalvikPrivateDirty))
        result.put('summary.native-heap', str(self.nativePrivateDirty))
        result.put('summary.private-other', str(self.otherPrivateDirty))
        result.put('summary.total-pss', str(self.getTotalPss()))
        return result


@java_class('android.os.Debug')
class Debug(JavaObject):
    MemoryInfo = MemoryInfo
    SHOW_FULL_DETAIL = 1
    SHOW_CLASSLOADER = 2
    SHOW_INITIALIZED = 4

    @staticmethod
    def isDebuggerConnected():
        return sys.gettrace() is not None

    @staticmethod
    def waitingForDebugger():
        return False

    @staticmethod
    def getNativeHeapSize():
        return _heap()[0]

    @staticmethod
    def getNativeHeapAllocatedSize():
        return _heap()[1]

    @staticmethod
    def getNativeHeapFreeSize():
        return _heap()[2]

    @staticmethod
    def getPss():
        return _resident_kilobytes()

    @staticmethod
    def getMemoryInfo(*arguments):
        info = arguments[-1]
        allocated = _heap()[1] // 1024
        resident = _resident_kilobytes()
        info.nativePss = allocated
        info.nativePrivateDirty = allocated
        info.otherPss = max(0, resident - allocated)
        info.otherPrivateDirty = info.otherPss
        return info

    @staticmethod
    def threadCpuTimeNanos():
        return time.thread_time_ns()

    @staticmethod
    def getLoadedClassCount():
        return len(set(jvm._classes.values()))

    @staticmethod
    def getGlobalAllocCount():
        return 0


@java_class('android.os.RemoteException')
class RemoteException(AndroidException):
    java_name = 'android.os.RemoteException'

    def __init__(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], BaseException):
            cause = arguments[0]
            AndroidException.__init__(self, cause.getMessage(), cause, True, False)
            return
        AndroidException.__init__(self, *arguments)

    def rethrowAsRuntimeException(self):
        raise java_lang.RuntimeException(self)

    def rethrowFromSystemServer(self):
        if isinstance(self, DeadObjectException):
            raise DeadSystemRuntimeException()
        raise java_lang.RuntimeException(self)


@java_class('android.os.DeadObjectException')
class DeadObjectException(RemoteException):
    java_name = 'android.os.DeadObjectException'


@java_class('android.os.DeadSystemException')
class DeadSystemException(DeadObjectException):
    java_name = 'android.os.DeadSystemException'


@java_class('android.os.TransactionTooLargeException')
class TransactionTooLargeException(RemoteException):
    java_name = 'android.os.TransactionTooLargeException'


@java_class('android.os.DeadSystemRuntimeException')
class DeadSystemRuntimeException(java_lang.RuntimeException):
    java_name = 'android.os.DeadSystemRuntimeException'

    def __init__(self):
        java_lang.RuntimeException.__init__(self, DeadSystemException())


@java_interface('android.os.IInterface')
class IInterface(JavaObject):
    def asBinder(self):
        raise _exc('java.lang.AbstractMethodError', 'android.os.IInterface.asBinder')


@java_interface('android.os.IBinder$DeathRecipient')
class DeathRecipient(JavaObject):
    pass


@java_interface('android.os.IBinder')
class IBinder(JavaObject):
    FIRST_CALL_TRANSACTION = 0x00000001
    LAST_CALL_TRANSACTION = 0x00ffffff
    PING_TRANSACTION = 0x5f504e47
    DUMP_TRANSACTION = 0x5f444d50
    SHELL_COMMAND_TRANSACTION = 0x5f434d44
    INTERFACE_TRANSACTION = 0x5f4e5446
    TWEET_TRANSACTION = 0x5f545754
    LIKE_TRANSACTION = 0x5f4c494b
    FLAG_ONEWAY = 0x00000001
    DeathRecipient = DeathRecipient

    @staticmethod
    def getSuggestedMaxIpcSizeBytes():
        return 64 * 1024


_identity = threading.local()


@java_class('android.os.Binder')
class Binder(IBinder):
    def __init__(self, *descriptor):
        self._owner = None
        self._descriptor = descriptor[0] if descriptor else None

    @staticmethod
    def getCallingPid():
        return getattr(_identity, 'pid', os.getpid())

    @staticmethod
    def getCallingUid():
        return getattr(_identity, 'uid', os.getuid())

    @staticmethod
    def getCallingUidOrThrow():
        return Binder.getCallingUid()

    @staticmethod
    def clearCallingIdentity():
        token = (Binder.getCallingUid() << 32) | (Binder.getCallingPid() & 0xffffffff)
        _identity.uid = os.getuid()
        _identity.pid = os.getpid()
        return token

    @staticmethod
    def restoreCallingIdentity(token):
        token = int(token)
        _identity.uid = token >> 32
        _identity.pid = token & 0xffffffff

    @staticmethod
    def flushPendingCommands():
        pass

    @staticmethod
    def joinThreadPool():
        raise _exc('java.lang.UnsupportedOperationException', 'joinThreadPool is not available in this process')

    def attachInterface(self, owner, descriptor):
        self._owner = owner
        self._descriptor = descriptor

    def getInterfaceDescriptor(self):
        return self._descriptor

    def queryLocalInterface(self, descriptor):
        if self._descriptor is not None and self._descriptor == descriptor:
            return self._owner
        return None

    def pingBinder(self):
        return True

    def isBinderAlive(self):
        return True

    def linkToDeath(self, recipient, flags):
        pass

    def unlinkToDeath(self, recipient, flags):
        return True

    @staticmethod
    def allowBlocking(binder):
        return binder

    def transact(self, code, data, reply, flags):
        if data is not None:
            data.setDataPosition(0)
        result = self.onTransact(code, data, reply, flags)
        if reply is not None:
            reply.setDataPosition(0)
        return result

    def onTransact(self, code, data, reply, flags):
        if int(code) == IBinder.INTERFACE_TRANSACTION and reply is not None:
            reply.writeString(self.getInterfaceDescriptor())
            return True
        return False


_MESSENGER_DESCRIPTOR = 'android.os.IMessenger'
_RESULT_RECEIVER_DESCRIPTOR = 'com.android.internal.os.IResultReceiver'


@java_interface('android.os.IMessenger')
class IMessenger(IInterface):
    def send(self, message):
        raise _exc('java.lang.AbstractMethodError', 'android.os.IMessenger.send')


class _MessengerStub(Binder, IMessenger):
    def __init__(self):
        Binder.__init__(self)
        self.attachInterface(self, _MESSENGER_DESCRIPTOR)

    def asBinder(self):
        return self

    def onTransact(self, code, data, reply, flags):
        if int(code) == IBinder.FIRST_CALL_TRANSACTION:
            data.enforceInterface(_MESSENGER_DESCRIPTOR)
            from onegram.emulation.android_os import Message
            self.send(data.readTypedObject(Message.CREATOR))
            return True
        return Binder.onTransact(self, code, data, reply, flags)


class _MessengerImpl(_MessengerStub):
    def __init__(self, handler):
        _MessengerStub.__init__(self)
        self._handler = handler

    def send(self, message):
        message.sendingUid = Binder.getCallingUid()
        self._handler.sendMessage(message)


class _MessengerProxy(IMessenger):
    def __init__(self, remote):
        self._remote = remote

    def asBinder(self):
        return self._remote

    def send(self, message):
        from onegram.emulation.android_os_parcel import Parcel
        data = Parcel.obtain()
        try:
            data.writeInterfaceToken(_MESSENGER_DESCRIPTOR)
            data.writeTypedObject(message, 0)
            self._remote.transact(IBinder.FIRST_CALL_TRANSACTION, data, None, IBinder.FLAG_ONEWAY)
        finally:
            data.recycle()


def _messenger_interface(binder):
    if binder is None:
        return None
    local = binder.queryLocalInterface(_MESSENGER_DESCRIPTOR)
    if local is not None and _is_instance(local, IMessenger):
        return local
    return _MessengerProxy(binder)


def _is_instance(value, cls):
    from onegram.dex import runtime
    return runtime.is_instance(value, cls.__javaclass__)


class _MessengerCreator(Parcelable.Creator):
    def createFromParcel(self, source):
        target = source.readStrongBinder()
        return Messenger(target) if target is not None else None

    def newArray(self, size):
        return jvm.array_type(Messenger)(int(size))


@java_class('android.os.Messenger')
class Messenger(Parcelable):
    CREATOR = None

    def __init__(self, target):
        from onegram.emulation.android_os import Handler
        if isinstance(target, Handler):
            self._target = target.getIMessenger()
        else:
            self._target = _messenger_interface(target)

    def send(self, message):
        self._target.send(message)

    def getBinder(self):
        return self._target.asBinder()

    def equals(self, other):
        if not isinstance(other, Messenger):
            return False
        return jcollections.jequals(self._target.asBinder(), other._target.asBinder())

    def hashCode(self):
        return self._target.asBinder().hashCode()

    def describeContents(self):
        return 0

    def writeToParcel(self, out, flags):
        out.writeStrongBinder(self._target.asBinder())

    @staticmethod
    def writeMessengerOrNullToParcel(messenger, out):
        out.writeStrongBinder(messenger._target.asBinder() if messenger is not None else None)

    @staticmethod
    def readMessengerOrNullFromParcel(source):
        binder = source.readStrongBinder()
        return Messenger(binder) if binder is not None else None


Messenger.CREATOR = jvm.register(_MessengerCreator, 'android.os.Messenger$1')()


@java_interface('com.android.internal.os.IResultReceiver')
class IResultReceiver(IInterface):
    def send(self, result_code, result_data):
        raise _exc('java.lang.AbstractMethodError', 'com.android.internal.os.IResultReceiver.send')


class _ResultReceiverStub(Binder, IResultReceiver):
    def __init__(self, owner):
        Binder.__init__(self)
        self.attachInterface(self, _RESULT_RECEIVER_DESCRIPTOR)
        self._owner = owner

    def asBinder(self):
        return self

    def send(self, result_code, result_data):
        self._owner._deliver(result_code, result_data)

    def onTransact(self, code, data, reply, flags):
        if int(code) == IBinder.FIRST_CALL_TRANSACTION:
            data.enforceInterface(_RESULT_RECEIVER_DESCRIPTOR)
            from onegram.emulation.android_os import Bundle
            result_code = data.readInt()
            self.send(result_code, data.readTypedObject(Bundle.CREATOR))
            return True
        return Binder.onTransact(self, code, data, reply, flags)


class _ResultReceiverProxy(IResultReceiver):
    def __init__(self, remote):
        self._remote = remote

    def asBinder(self):
        return self._remote

    def send(self, result_code, result_data):
        from onegram.emulation.android_os_parcel import Parcel
        data = Parcel.obtain()
        try:
            data.writeInterfaceToken(_RESULT_RECEIVER_DESCRIPTOR)
            data.writeInt(result_code)
            data.writeTypedObject(result_data, 0)
            self._remote.transact(IBinder.FIRST_CALL_TRANSACTION, data, None, IBinder.FLAG_ONEWAY)
        finally:
            data.recycle()


def _result_receiver_interface(binder):
    if binder is None:
        return None
    local = binder.queryLocalInterface(_RESULT_RECEIVER_DESCRIPTOR)
    if local is not None and _is_instance(local, IResultReceiver):
        return local
    return _ResultReceiverProxy(binder)


class _ResultRunnable(Runnable):
    def __init__(self, owner, result_code, result_data):
        self._owner = owner
        self._result_code = result_code
        self._result_data = result_data

    def run(self):
        self._owner.onReceiveResult(self._result_code, self._result_data)


class _ResultReceiverCreator(Parcelable.Creator):
    def createFromParcel(self, source):
        return ResultReceiver._from_parcel(source)

    def newArray(self, size):
        return jvm.array_type(ResultReceiver)(int(size))


@java_class('android.os.ResultReceiver')
class ResultReceiver(Parcelable):
    CREATOR = None

    def __init__(self, handler):
        self._local = True
        self._handler = handler
        self._receiver = None

    @staticmethod
    def _from_parcel(source):
        receiver = ResultReceiver.__new__(ResultReceiver)
        receiver._local = False
        receiver._handler = None
        receiver._receiver = _result_receiver_interface(source.readStrongBinder())
        return receiver

    def _deliver(self, result_code, result_data):
        if self._handler is not None:
            self._handler.post(_ResultRunnable(self, result_code, result_data))
        else:
            self.onReceiveResult(result_code, result_data)

    def send(self, result_code, result_data):
        if self._local:
            self._deliver(result_code, result_data)
            return
        if self._receiver is not None:
            try:
                self._receiver.send(result_code, result_data)
            except RemoteException:
                pass

    def onReceiveResult(self, result_code, result_data):
        pass

    def describeContents(self):
        return 0

    def writeToParcel(self, out, flags):
        from onegram import jthreads
        with jthreads.monitor(self):
            if self._receiver is None:
                self._receiver = _ResultReceiverStub(self)
            out.writeStrongBinder(self._receiver.asBinder())


ResultReceiver.CREATOR = jvm.register(_ResultReceiverCreator, 'android.os.ResultReceiver$1')()


@java_interface('android.os.OutcomeReceiver')
class OutcomeReceiver(JavaObject):
    def onResult(self, result):
        raise _exc('java.lang.AbstractMethodError', 'android.os.OutcomeReceiver.onResult')

    def onError(self, error):
        pass


def _likely_script(locale):
    script = locale.getScript()
    if script:
        return script
    tag = locale.toLanguageTag().replace('-', '_').encode('ascii')
    error = native_icu.status()
    buffer = ctypes.create_string_buffer(157)
    native_icu.function('uloc_addLikelySubtags', ctypes.c_int32, ctypes.c_char_p, ctypes.c_char_p, ctypes.c_int32, ctypes.POINTER(ctypes.c_int32))(
        tag, buffer, 157, ctypes.byref(error))
    if error.value > native_icu.U_ZERO_ERROR:
        return ''
    script_buffer = ctypes.create_string_buffer(12)
    error = native_icu.status()
    native_icu.function('uloc_getScript', ctypes.c_int32, ctypes.c_char_p, ctypes.c_char_p, ctypes.c_int32, ctypes.POINTER(ctypes.c_int32))(
        buffer.value, script_buffer, 12, ctypes.byref(error))
    if error.value > native_icu.U_ZERO_ERROR:
        return ''
    return script_buffer.value.decode('ascii')


def _locale_class():
    from onegram.emulation.java_locale import Locale
    return Locale


_PSEUDO_TAGS = ('en-XA', 'ar-XB')
_locale_list_lock = threading.RLock()
_locale_list_state = {'last_default': None, 'explicit': None, 'default': None, 'adjusted': None}


def _is_pseudo(locale):
    return locale.toLanguageTag() in _PSEUDO_TAGS


def _match_score(supported, desired):
    if supported.equals(desired):
        return 1
    if supported.getLanguage() != desired.getLanguage():
        return 0
    if _is_pseudo(supported) or _is_pseudo(desired):
        return 0
    supported_script = _likely_script(supported)
    if not supported_script:
        region = supported.getCountry()
        return 1 if not region or region == desired.getCountry() else 0
    return 1 if supported_script == _likely_script(desired) else 0


@java_class('android.os.LocaleList')
class LocaleList(JavaObject):
    def __init__(self, *locales):
        if len(locales) == 1 and isinstance(locales[0], (list, tuple, jvm.JavaArray)):
            locales = tuple(locales[0])
        seen = []
        for index, locale in enumerate(locales):
            if locale is None:
                raise jcollections._exc('java.lang.NullPointerException', 'list[%d] is null' % index)
            if any(locale.equals(previous) for previous in seen):
                raise jcollections._exc('java.lang.IllegalArgumentException', 'list[%d] is a repetition' % index)
            seen.append(locale.clone())
        self._list = tuple(seen)
        self._tags = ','.join(locale.toLanguageTag() for locale in self._list)

    @staticmethod
    def _with_top(top, others):
        if top is None:
            raise jcollections._exc('java.lang.NullPointerException', 'topLocale is null')
        rest = [] if others is None else [locale for locale in others._list if not locale.equals(top)]
        return LocaleList((top,) + tuple(rest))

    def get(self, index):
        index = int(index)
        return self._list[index] if 0 <= index < len(self._list) else None

    def isEmpty(self):
        return not self._list

    def size(self):
        return len(self._list)

    def indexOf(self, locale):
        for index, item in enumerate(self._list):
            if item.equals(locale):
                return index
        return -1

    def equals(self, other):
        if other is self:
            return True
        if not isinstance(other, LocaleList) or len(other._list) != len(self._list):
            return False
        return all(left.equals(right) for left, right in zip(self._list, other._list))

    def hashCode(self):
        result = 1
        for locale in self._list:
            result = jcollections._int32(31 * result + locale.hashCode())
        return result

    def toString(self):
        return '[' + ','.join(locale.toString() for locale in self._list) + ']'

    def describeContents(self):
        return 0

    def toLanguageTags(self):
        return self._tags

    def _first_match_index(self, supported, english):
        if len(self._list) == 1:
            return 0
        if not self._list:
            return -1
        best = None
        Locale = _locale_class()
        candidates = ([Locale.forLanguageTag('en-Latn')] if english else []) + [Locale.forLanguageTag(tag) for tag in supported]
        for candidate in candidates:
            for index, desired in enumerate(self._list):
                if _match_score(candidate, desired) > 0:
                    if index == 0:
                        return 0
                    best = index if best is None else min(best, index)
                    break
        return 0 if best is None else best

    def getFirstMatch(self, supported):
        index = self._first_match_index(list(supported), False)
        return None if index == -1 else self._list[index]

    def getFirstMatchIndex(self, supported):
        return self._first_match_index(list(supported), False)

    def getFirstMatchWithEnglishSupported(self, supported):
        index = self._first_match_index(list(supported), True)
        return None if index == -1 else self._list[index]

    def getFirstMatchIndexWithEnglishSupported(self, supported):
        return self._first_match_index(list(supported), True)

    @staticmethod
    def matchesLanguageAndScript(supported, desired):
        return _match_score(supported, desired) > 0

    @staticmethod
    def isPseudoLocale(locale):
        return locale is not None and _is_pseudo(locale)

    @staticmethod
    def getEmptyLocaleList():
        return _EMPTY_LOCALE_LIST

    @staticmethod
    def forLanguageTags(tags):
        if tags is None or tags == '':
            return _EMPTY_LOCALE_LIST
        Locale = _locale_class()
        return LocaleList(tuple(Locale.forLanguageTag(tag) for tag in tags.split(',')))

    @staticmethod
    def getDefault():
        default_locale = _locale_class().getDefault()
        with _locale_list_lock:
            state = _locale_list_state
            if state['explicit'] is None:
                state['explicit'] = _system_locale_list()
            if not default_locale.equals(state['last_default']):
                state['last_default'] = default_locale
                if state['default'] is not None and default_locale.equals(state['default'].get(0)):
                    return state['default']
                state['default'] = LocaleList._with_top(default_locale, state['explicit'])
                state['adjusted'] = state['default']
            return state['default']

    @staticmethod
    def getAdjustedDefault():
        LocaleList.getDefault()
        with _locale_list_lock:
            return _locale_list_state['adjusted']

    @staticmethod
    def setDefault(locales, index=0):
        if locales is None:
            raise jcollections._exc('java.lang.NullPointerException', 'locales is null')
        if locales.isEmpty():
            raise jcollections._exc('java.lang.IllegalArgumentException', 'locales is empty')
        with _locale_list_lock:
            state = _locale_list_state
            state['last_default'] = locales.get(int(index))
            _locale_class().setDefault(state['last_default'])
            state['explicit'] = locales
            state['default'] = locales
            state['adjusted'] = locales if int(index) == 0 else LocaleList._with_top(state['last_default'], locales)


def _system_locale_list():
    from onegram.emulation import native_locale
    Locale = _locale_class()
    tags = native_locale.preferred_languages() if native_locale.available() else []
    locales = []
    for tag in tags:
        locale = Locale.forLanguageTag(tag)
        if not any(locale.equals(existing) for existing in locales):
            locales.append(locale)
    return LocaleList(tuple(locales))


_EMPTY_LOCALE_LIST = LocaleList()
