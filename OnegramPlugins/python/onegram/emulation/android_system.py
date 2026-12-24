import ctypes
import ctypes.util
import errno as _errno
import os
import threading

from onegram import jcollections, jvm
from onegram.emulation import java_io, java_lang
from onegram.emulation.java_io import FileDescriptor
from onegram.emulation.java_lang_core import Comparable
from onegram.jvm import JavaObject, java_class

_LINUX_ERRNO = {
    'EPERM': 1, 'ENOENT': 2, 'ESRCH': 3, 'EINTR': 4, 'EIO': 5, 'ENXIO': 6, 'E2BIG': 7, 'ENOEXEC': 8, 'EBADF': 9, 'ECHILD': 10, 'EAGAIN': 11,
    'ENOMEM': 12, 'EACCES': 13, 'EFAULT': 14, 'EBUSY': 16, 'EEXIST': 17, 'EXDEV': 18, 'ENODEV': 19, 'ENOTDIR': 20, 'EISDIR': 21, 'EINVAL': 22,
    'ENFILE': 23, 'EMFILE': 24, 'ENOTTY': 25, 'ETXTBSY': 26, 'EFBIG': 27, 'ENOSPC': 28, 'ESPIPE': 29, 'EROFS': 30, 'EMLINK': 31, 'EPIPE': 32,
    'EDOM': 33, 'ERANGE': 34, 'EDEADLK': 35, 'ENAMETOOLONG': 36, 'ENOLCK': 37, 'ENOSYS': 38, 'ENOTEMPTY': 39, 'ELOOP': 40, 'ENOMSG': 42,
    'EIDRM': 43, 'ENOSTR': 60, 'ENODATA': 61, 'ETIME': 62, 'ENOSR': 63, 'ENOLINK': 67, 'EPROTO': 71, 'EMULTIHOP': 72, 'EBADMSG': 74,
    'EOVERFLOW': 75, 'EILSEQ': 84, 'ENOTSOCK': 88, 'EDESTADDRREQ': 89, 'EMSGSIZE': 90, 'EPROTOTYPE': 91, 'ENOPROTOOPT': 92,
    'EPROTONOSUPPORT': 93, 'EOPNOTSUPP': 95, 'EAFNOSUPPORT': 97, 'EADDRINUSE': 98, 'EADDRNOTAVAIL': 99, 'ENETDOWN': 100, 'ENETUNREACH': 101,
    'ENETRESET': 102, 'ECONNABORTED': 103, 'ECONNRESET': 104, 'ENOBUFS': 105, 'EISCONN': 106, 'ENOTCONN': 107, 'ETIMEDOUT': 110,
    'ECONNREFUSED': 111, 'EHOSTUNREACH': 113, 'EALREADY': 114, 'EINPROGRESS': 115, 'ESTALE': 116, 'EDQUOT': 122, 'ECANCELED': 125,
    'EOWNERDEAD': 130, 'ENOTRECOVERABLE': 131,
}
_ERRNO_ALIASES = {'EWOULDBLOCK': 'EAGAIN', 'ENOTSUP': 'EOPNOTSUPP'}
_ERRNO_NAMES = {value: name for name, value in _LINUX_ERRNO.items()}
_STRERROR = {
    'EPERM': 'Operation not permitted', 'ENOENT': 'No such file or directory', 'ESRCH': 'No such process', 'EINTR': 'Interrupted system call',
    'EIO': 'I/O error', 'ENXIO': 'No such device or address', 'E2BIG': 'Argument list too long', 'ENOEXEC': 'Exec format error',
    'EBADF': 'Bad file descriptor', 'ECHILD': 'No child processes', 'EAGAIN': 'Try again', 'ENOMEM': 'Out of memory', 'EACCES': 'Permission denied',
    'EFAULT': 'Bad address', 'EBUSY': 'Device or resource busy', 'EEXIST': 'File exists', 'EXDEV': 'Cross-device link', 'ENODEV': 'No such device',
    'ENOTDIR': 'Not a directory', 'EISDIR': 'Is a directory', 'EINVAL': 'Invalid argument', 'ENFILE': 'File table overflow',
    'EMFILE': 'Too many open files', 'ENOTTY': 'Not a typewriter', 'ETXTBSY': 'Text file busy', 'EFBIG': 'File too large',
    'ENOSPC': 'No space left on device', 'ESPIPE': 'Illegal seek', 'EROFS': 'Read-only file system', 'EMLINK': 'Too many links',
    'EPIPE': 'Broken pipe', 'EDOM': 'Math argument out of domain of func', 'ERANGE': 'Math result not representable',
    'EDEADLK': 'Resource deadlock would occur', 'ENAMETOOLONG': 'File name too long', 'ENOLCK': 'No record locks available',
    'ENOSYS': 'Function not implemented', 'ENOTEMPTY': 'Directory not empty', 'ELOOP': 'Too many symbolic links encountered',
    'ENOMSG': 'No message of desired type', 'EIDRM': 'Identifier removed', 'ENOSTR': 'Device not a stream', 'ENODATA': 'No data available',
    'ETIME': 'Timer expired', 'ENOSR': 'Out of streams resources', 'ENOLINK': 'Link has been severed', 'EPROTO': 'Protocol error',
    'EMULTIHOP': 'Multihop attempted', 'EBADMSG': 'Not a data message', 'EOVERFLOW': 'Value too large for defined data type',
    'EILSEQ': 'Illegal byte sequence', 'ENOTSOCK': 'Socket operation on non-socket', 'EDESTADDRREQ': 'Destination address required',
    'EMSGSIZE': 'Message too long', 'EPROTOTYPE': 'Protocol wrong type for socket', 'ENOPROTOOPT': 'Protocol not available',
    'EPROTONOSUPPORT': 'Protocol not supported', 'EOPNOTSUPP': 'Operation not supported on transport endpoint',
    'EAFNOSUPPORT': 'Address family not supported by protocol', 'EADDRINUSE': 'Address already in use',
    'EADDRNOTAVAIL': 'Cannot assign requested address', 'ENETDOWN': 'Network is down', 'ENETUNREACH': 'Network is unreachable',
    'ENETRESET': 'Network dropped connection because of reset', 'ECONNABORTED': 'Software caused connection abort',
    'ECONNRESET': 'Connection reset by peer', 'ENOBUFS': 'No buffer space available', 'EISCONN': 'Transport endpoint is already connected',
    'ENOTCONN': 'Transport endpoint is not connected', 'ETIMEDOUT': 'Connection timed out', 'ECONNREFUSED': 'Connection refused',
    'EHOSTUNREACH': 'No route to host', 'EALREADY': 'Operation already in progress', 'EINPROGRESS': 'Operation now in progress',
    'ESTALE': 'Stale NFS file handle', 'EDQUOT': 'Quota exceeded', 'ECANCELED': 'Operation Canceled', 'EOWNERDEAD': 'Owner died',
    'ENOTRECOVERABLE': 'State not recoverable',
}
_OPEN_FLAGS = (('O_WRONLY', 0x1), ('O_RDWR', 0x2), ('O_CREAT', 0x40), ('O_EXCL', 0x80), ('O_NOCTTY', 0x100), ('O_TRUNC', 0x200),
               ('O_APPEND', 0x400), ('O_NONBLOCK', 0x800), ('O_DSYNC', 0x1000), ('O_DIRECTORY', 0x4000), ('O_NOFOLLOW', 0x8000),
               ('O_CLOEXEC', 0x80000))
_SYNC = 0x101000
_SYSCONF = {6: 'SC_CLK_TCK', 39: 'SC_PAGESIZE', 40: 'SC_PAGE_SIZE', 96: 'SC_NPROCESSORS_CONF', 97: 'SC_NPROCESSORS_ONLN', 98: 'SC_PHYS_PAGES',
            99: 'SC_AVPHYS_PAGES', 0: 'SC_ARG_MAX', 4: 'SC_OPEN_MAX', 3: 'SC_NGROUPS_MAX', 2: 'SC_CHILD_MAX'}


def _exc(name, message=None):
    return jcollections._exc(name, message)


def linux_errno(host):
    name = _errno.errorcode.get(int(host)) if host is not None else None
    if name is None:
        return int(host or 0)
    name = _ERRNO_ALIASES.get(name, name)
    return _LINUX_ERRNO.get(name, int(host))


def _host_flags(flags):
    result = 0
    flags = int(flags)
    if flags & _SYNC == _SYNC:
        result |= getattr(os, 'O_SYNC', 0)
        flags &= ~_SYNC
    for name, value in _OPEN_FLAGS:
        if flags & value:
            host = getattr(os, name, None)
            if host is None:
                raise ErrnoException('open', OsConstants.EINVAL)
            result |= host
    return result


def _descriptor(value):
    if value is None:
        raise _exc('java.lang.NullPointerException', 'fd == null')
    if isinstance(value, FileDescriptor):
        return value.fileno()
    return int(value)


def _call(function_name, function, *arguments):
    try:
        return function(*arguments)
    except OSError as error:
        raise ErrnoException(function_name, linux_errno(error.errno)) from error


def _path(value):
    if value is None:
        raise _exc('java.lang.NullPointerException', 'path == null')
    return jcollections.jstr(value)


@java_class('android.system.ErrnoException')
class ErrnoException(java_lang.Exception):
    java_name = 'android.system.ErrnoException'

    def __init__(self, function_name, errno, *cause):
        java_lang.Exception.__init__(self, None, cause[0] if cause else None)
        self._function = function_name
        self.errno = int(errno)

    def getMessage(self):
        name = OsConstants.errnoName(self.errno)
        return '%s failed: %s (%s)' % (jcollections.jstr(self._function), jcollections.jstr(name), Os.strerror(self.errno))

    def rethrowAsIOException(self):
        error = java_io.IOException(self.getMessage())
        error.initCause(self)
        raise error

    def rethrowAsSocketException(self):
        from onegram.emulation.java_net import SocketException
        error = SocketException(self.getMessage())
        error.initCause(self)
        raise error


@java_class('android.system.GaiException')
class GaiException(java_lang.RuntimeException):
    java_name = 'android.system.GaiException'

    def __init__(self, function_name, error):
        java_lang.RuntimeException.__init__(self)
        self._function = function_name
        self.error = int(error)

    def getMessage(self):
        return '%s failed: %s' % (self._function, OsConstants.gaiName(self.error))


@java_class('android.system.StructTimespec')
class StructTimespec(Comparable):
    def __init__(self, seconds, nanoseconds):
        nanoseconds = int(nanoseconds)
        if nanoseconds < 0 or nanoseconds > 999999999:
            raise _exc('java.lang.IllegalArgumentException', 'tv_nsec value ' + str(nanoseconds) + ' is not in [0, 999999999]')
        self.tv_sec = int(seconds)
        self.tv_nsec = nanoseconds

    def compareTo(self, other):
        if self.tv_sec != other.tv_sec:
            return -1 if self.tv_sec < other.tv_sec else 1
        return (self.tv_nsec > other.tv_nsec) - (self.tv_nsec < other.tv_nsec)

    def equals(self, other):
        return isinstance(other, StructTimespec) and self.tv_sec == other.tv_sec and self.tv_nsec == other.tv_nsec

    def hashCode(self):
        value = self.tv_sec & 0xffffffffffffffff
        return jcollections._int32((value ^ (value >> 32)) * 31 + self.tv_nsec)

    def toString(self):
        return 'StructTimespec{tv_sec=%d, tv_nsec=%d}' % (self.tv_sec, self.tv_nsec)


def _timespec(seconds, nanoseconds):
    return StructTimespec(int(seconds), int(nanoseconds) % 1000000000)


@java_class('android.system.StructStat')
class StructStat(JavaObject):
    def __init__(self, *arguments):
        names = ('st_dev', 'st_ino', 'st_mode', 'st_nlink', 'st_uid', 'st_gid', 'st_rdev', 'st_size')
        for name, value in zip(names, arguments[:8]):
            setattr(self, name, int(value))
        if len(arguments) == 13 and isinstance(arguments[8], StructTimespec):
            self.st_atim, self.st_mtim, self.st_ctim = arguments[8], arguments[9], arguments[10]
            self.st_blksize, self.st_blocks = int(arguments[11]), int(arguments[12])
        else:
            self.st_atim = StructTimespec(int(arguments[8]), 0)
            self.st_mtim = StructTimespec(int(arguments[9]), 0)
            self.st_ctim = StructTimespec(int(arguments[10]), 0)
            self.st_blksize, self.st_blocks = int(arguments[11]), int(arguments[12])
        self.st_atime = self.st_atim.tv_sec
        self.st_mtime = self.st_mtim.tv_sec
        self.st_ctime = self.st_ctim.tv_sec

    def toString(self):
        fields = ('st_atim', 'st_atime', 'st_blksize', 'st_blocks', 'st_ctim', 'st_ctime', 'st_dev', 'st_gid', 'st_ino', 'st_mode', 'st_mtim', 'st_mtime',
                  'st_nlink', 'st_rdev', 'st_size', 'st_uid')
        return 'StructStat{' + ', '.join('%s=%s' % (name, jcollections.jstr(getattr(self, name))) for name in fields) + '}'


def _stat_result(result):
    return StructStat(result.st_dev, result.st_ino, result.st_mode, result.st_nlink, result.st_uid, result.st_gid,
                      getattr(result, 'st_rdev', 0), result.st_size,
                      _timespec(result.st_atime_ns // 1000000000, result.st_atime_ns), _timespec(result.st_mtime_ns // 1000000000, result.st_mtime_ns),
                      _timespec(result.st_ctime_ns // 1000000000, result.st_ctime_ns), getattr(result, 'st_blksize', 0), getattr(result, 'st_blocks', 0))


@java_class('android.system.StructStatVfs')
class StructStatVfs(JavaObject):
    def __init__(self, bsize, frsize, blocks, bfree, bavail, files, ffree, favail, fsid, flag, namemax):
        self.f_bsize = int(bsize)
        self.f_frsize = int(frsize)
        self.f_blocks = int(blocks)
        self.f_bfree = int(bfree)
        self.f_bavail = int(bavail)
        self.f_files = int(files)
        self.f_ffree = int(ffree)
        self.f_favail = int(favail)
        self.f_fsid = int(fsid)
        self.f_flag = int(flag)
        self.f_namemax = int(namemax)

    def toString(self):
        fields = ('f_bavail', 'f_bfree', 'f_blocks', 'f_bsize', 'f_favail', 'f_ffree', 'f_files', 'f_flag', 'f_frsize', 'f_fsid', 'f_namemax')
        return 'StructStatVfs{' + ', '.join('%s=%d' % (name, getattr(self, name)) for name in fields) + '}'


@java_class('android.system.StructUtsname')
class StructUtsname(JavaObject):
    def __init__(self, sysname, nodename, release, version, machine):
        self.sysname = sysname
        self.nodename = nodename
        self.release = release
        self.version = version
        self.machine = machine

    def toString(self):
        return 'StructUtsname{machine=%s, nodename=%s, release=%s, sysname=%s, version=%s}' % (
            self.machine, self.nodename, self.release, self.sysname, self.version)


@java_class('android.system.StructPollfd')
class StructPollfd(JavaObject):
    def __init__(self):
        self.fd = None
        self.events = 0
        self.revents = 0
        self.userData = None

    def toString(self):
        return 'StructPollfd[fd=%s, events=%d, revents=%d]' % (jcollections.jstr(self.fd), self.events, self.revents)


@java_class('android.system.OsConstants')
class OsConstants(JavaObject):
    @staticmethod
    def errnoName(value):
        return _ERRNO_NAMES.get(int(value))

    @staticmethod
    def gaiName(value):
        return {1: 'EAI_AGAIN', 2: 'EAI_BADFLAGS', 3: 'EAI_FAIL', 4: 'EAI_FAMILY', 6: 'EAI_MEMORY', 7: 'EAI_NODATA', 8: 'EAI_NONAME',
                9: 'EAI_SERVICE', 10: 'EAI_SOCKTYPE', 11: 'EAI_SYSTEM', 12: 'EAI_BADHINTS', 13: 'EAI_PROTOCOL', 14: 'EAI_OVERFLOW'}.get(int(value))

    @staticmethod
    def S_ISBLK(mode):
        return (int(mode) & 0o170000) == 0o60000

    @staticmethod
    def S_ISCHR(mode):
        return (int(mode) & 0o170000) == 0o20000

    @staticmethod
    def S_ISDIR(mode):
        return (int(mode) & 0o170000) == 0o40000

    @staticmethod
    def S_ISFIFO(mode):
        return (int(mode) & 0o170000) == 0o10000

    @staticmethod
    def S_ISREG(mode):
        return (int(mode) & 0o170000) == 0o100000

    @staticmethod
    def S_ISLNK(mode):
        return (int(mode) & 0o170000) == 0o120000

    @staticmethod
    def S_ISSOCK(mode):
        return (int(mode) & 0o170000) == 0o140000

    @staticmethod
    def WEXITSTATUS(status):
        return (int(status) & 0xff00) >> 8

    @staticmethod
    def WCOREDUMP(status):
        return (int(status) & 0x80) != 0

    @staticmethod
    def WTERMSIG(status):
        return int(status) & 0x7f

    @staticmethod
    def WSTOPSIG(status):
        return OsConstants.WEXITSTATUS(status)

    @staticmethod
    def WIFEXITED(status):
        return OsConstants.WTERMSIG(status) == 0

    @staticmethod
    def WIFSTOPPED(status):
        return OsConstants.WTERMSIG(status) == 0x7f

    @staticmethod
    def WIFSIGNALED(status):
        return OsConstants.WTERMSIG(status + 1) >= 2


for _name, _value in _LINUX_ERRNO.items():
    setattr(OsConstants, _name, _value)
OsConstants.EWOULDBLOCK = _LINUX_ERRNO['EAGAIN']
OsConstants.ENOTSUP = _LINUX_ERRNO['EOPNOTSUPP']
for _name, _value in (('O_RDONLY', 0), ('O_ACCMODE', 3), ('O_SYNC', _SYNC)) + _OPEN_FLAGS:
    setattr(OsConstants, _name, _value)
for _name, _value in (
        ('S_IFMT', 0o170000), ('S_IFSOCK', 0o140000), ('S_IFLNK', 0o120000), ('S_IFREG', 0o100000), ('S_IFBLK', 0o60000), ('S_IFDIR', 0o40000),
        ('S_IFCHR', 0o20000), ('S_IFIFO', 0o10000), ('S_ISUID', 0o4000), ('S_ISGID', 0o2000), ('S_ISVTX', 0o1000), ('S_IRWXU', 0o700),
        ('S_IRUSR', 0o400), ('S_IWUSR', 0o200), ('S_IXUSR', 0o100), ('S_IRWXG', 0o70), ('S_IRGRP', 0o40), ('S_IWGRP', 0o20), ('S_IXGRP', 0o10),
        ('S_IRWXO', 0o7), ('S_IROTH', 0o4), ('S_IWOTH', 0o2), ('S_IXOTH', 0o1), ('F_OK', 0), ('R_OK', 4), ('W_OK', 2), ('X_OK', 1),
        ('SEEK_SET', 0), ('SEEK_CUR', 1), ('SEEK_END', 2), ('F_DUPFD', 0), ('F_GETFD', 1), ('F_SETFD', 2), ('F_GETFL', 3), ('F_SETFL', 4),
        ('F_DUPFD_CLOEXEC', 1030), ('FD_CLOEXEC', 1), ('STDIN_FILENO', 0), ('STDOUT_FILENO', 1), ('STDERR_FILENO', 2),
        ('AF_UNSPEC', 0), ('AF_UNIX', 1), ('AF_INET', 2), ('AF_INET6', 10), ('AF_NETLINK', 16), ('AF_PACKET', 17),
        ('SOCK_STREAM', 1), ('SOCK_DGRAM', 2), ('SOCK_RAW', 3), ('SOCK_SEQPACKET', 5), ('SOCK_NONBLOCK', 0x800), ('SOCK_CLOEXEC', 0x80000),
        ('IPPROTO_IP', 0), ('IPPROTO_ICMP', 1), ('IPPROTO_TCP', 6), ('IPPROTO_UDP', 17), ('IPPROTO_IPV6', 41), ('IPPROTO_ICMPV6', 58),
        ('IPPROTO_RAW', 255), ('SOL_SOCKET', 1), ('SO_DEBUG', 1), ('SO_REUSEADDR', 2), ('SO_TYPE', 3), ('SO_ERROR', 4), ('SO_DONTROUTE', 5),
        ('SO_BROADCAST', 6), ('SO_SNDBUF', 7), ('SO_RCVBUF', 8), ('SO_KEEPALIVE', 9), ('SO_OOBINLINE', 10), ('SO_LINGER', 13), ('SO_RCVLOWAT', 18),
        ('SO_SNDLOWAT', 19), ('SO_RCVTIMEO', 20), ('SO_SNDTIMEO', 21), ('TCP_NODELAY', 1), ('MSG_OOB', 1), ('MSG_PEEK', 2), ('MSG_DONTROUTE', 4),
        ('MSG_CTRUNC', 8), ('MSG_TRUNC', 0x20), ('MSG_DONTWAIT', 0x40), ('MSG_EOR', 0x80), ('MSG_WAITALL', 0x100), ('MSG_NOSIGNAL', 0x4000),
        ('SHUT_RD', 0), ('SHUT_WR', 1), ('SHUT_RDWR', 2), ('POLLIN', 1), ('POLLPRI', 2), ('POLLOUT', 4), ('POLLERR', 8), ('POLLHUP', 16),
        ('POLLNVAL', 32), ('POLLRDNORM', 64), ('POLLRDBAND', 128), ('POLLWRNORM', 256), ('POLLWRBAND', 512), ('PROT_NONE', 0), ('PROT_READ', 1),
        ('PROT_WRITE', 2), ('PROT_EXEC', 4), ('MAP_SHARED', 1), ('MAP_PRIVATE', 2), ('MAP_FIXED', 16), ('MAP_ANONYMOUS', 32), ('MS_ASYNC', 1),
        ('MS_INVALIDATE', 2), ('MS_SYNC', 4), ('MCL_CURRENT', 1), ('MCL_FUTURE', 2), ('SIGHUP', 1), ('SIGINT', 2), ('SIGQUIT', 3), ('SIGILL', 4),
        ('SIGTRAP', 5), ('SIGABRT', 6), ('SIGBUS', 7), ('SIGFPE', 8), ('SIGKILL', 9), ('SIGUSR1', 10), ('SIGSEGV', 11), ('SIGUSR2', 12),
        ('SIGPIPE', 13), ('SIGALRM', 14), ('SIGTERM', 15), ('SIGSTKFLT', 16), ('SIGCHLD', 17), ('SIGCONT', 18), ('SIGSTOP', 19), ('SIGTSTP', 20),
        ('SIGTTIN', 21), ('SIGTTOU', 22), ('SIGURG', 23), ('SIGXCPU', 24), ('SIGXFSZ', 25), ('SIGVTALRM', 26), ('SIGPROF', 27), ('SIGWINCH', 28),
        ('SIGIO', 29), ('SIGPWR', 30), ('SIGSYS', 31), ('SIGRTMIN', 32), ('SIGRTMAX', 64), ('WNOHANG', 1), ('WUNTRACED', 2), ('WEXITED', 4),
        ('WSTOPPED', 2), ('WCONTINUED', 8), ('WNOWAIT', 0x01000000), ('EAI_AGAIN', 2), ('EAI_BADFLAGS', 3), ('EAI_FAIL', 4), ('EAI_FAMILY', 5),
        ('EAI_MEMORY', 6), ('EAI_NODATA', 7), ('EAI_NONAME', 8), ('EAI_OVERFLOW', 14), ('EAI_SERVICE', 9), ('EAI_SOCKTYPE', 10),
        ('EAI_SYSTEM', 11), ('EAI_BADHINTS', 12), ('EAI_PROTOCOL', 13), ('AI_PASSIVE', 1), ('AI_CANONNAME', 2), ('AI_NUMERICHOST', 4),
        ('AI_NUMERICSERV', 8), ('AI_V4MAPPED', 0x800), ('AI_ALL', 0x100), ('AI_ADDRCONFIG', 0x400), ('NI_NUMERICHOST', 1), ('NI_NUMERICSERV', 2),
        ('NI_NOFQDN', 4), ('NI_NAMEREQD', 8), ('NI_DGRAM', 16), ('_SC_ARG_MAX', 0), ('_SC_CHILD_MAX', 2), ('_SC_CLK_TCK', 6), ('_SC_NGROUPS_MAX', 3),
        ('_SC_OPEN_MAX', 4), ('_SC_PAGESIZE', 39), ('_SC_PAGE_SIZE', 40), ('_SC_NPROCESSORS_CONF', 96), ('_SC_NPROCESSORS_ONLN', 97),
        ('_SC_PHYS_PAGES', 98), ('_SC_AVPHYS_PAGES', 99), ('ST_RDONLY', 1), ('ST_NOSUID', 2), ('IFF_UP', 1), ('IFF_LOOPBACK', 8),
        ('IFF_RUNNING', 0x40), ('IFF_MULTICAST', 0x1000), ('IFF_BROADCAST', 2), ('IFF_POINTOPOINT', 0x10), ('XATTR_CREATE', 1),
        ('XATTR_REPLACE', 2), ('UDP_GRO', 104), ('UDP_SEGMENT', 103), ('TIOCOUTQ', 0x5411), ('FIONREAD', 0x541b), ('SPLICE_F_MOVE', 1),
        ('IP_TOS', 1), ('IP_TTL', 2), ('IP_MULTICAST_IF', 32), ('IP_MULTICAST_TTL', 33), ('IP_MULTICAST_LOOP', 34), ('IPV6_V6ONLY', 26),
        ('IPV6_UNICAST_HOPS', 16), ('IPV6_MULTICAST_IF', 17), ('IPV6_MULTICAST_HOPS', 18), ('IPV6_MULTICAST_LOOP', 19), ('IPV6_TCLASS', 67),
        ('MCAST_JOIN_GROUP', 42), ('MCAST_LEAVE_GROUP', 45), ('EFD_CLOEXEC', 0x80000), ('EFD_NONBLOCK', 0x800), ('EFD_SEMAPHORE', 1),
        ('MFD_CLOEXEC', 1), ('RLIMIT_NOFILE', 7), ('RT_SCOPE_UNIVERSE', 0), ('PR_GET_DUMPABLE', 3), ('PR_SET_DUMPABLE', 4),
        ('PR_SET_NO_NEW_PRIVS', 38), ('CAP_SYS_ADMIN', 21), ('TCP_USER_TIMEOUT', 18), ('SO_PASSCRED', 16), ('SO_PEERCRED', 17),
        ('SO_BINDTODEVICE', 25), ('SO_SNDBUFFORCE', 32), ('SO_RCVBUFFORCE', 33), ('NETLINK_ROUTE', 0), ('ARPHRD_ETHER', 1)):
    setattr(OsConstants, _name, _value)


def _read_into(function_name, descriptor, target, offset, count, position=None):
    from onegram.emulation.java_nio import ByteBuffer
    if isinstance(target, ByteBuffer):
        remaining = target.remaining()
        data = _call(function_name, os.pread if position is not None else os.read, descriptor, remaining, *([position] if position is not None else []))
        target.put(java_io._byte_array(data))
        return len(data)
    offset, count = int(offset), int(count)
    if offset < 0 or count < 0 or offset + count > len(target):
        raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'length=%d; regionStart=%d; regionLength=%d' % (len(target), offset, count))
    data = _call(function_name, os.pread if position is not None else os.read, descriptor, count, *([position] if position is not None else []))
    for index, value in enumerate(data):
        target[offset + index] = value - 256 if value > 127 else value
    return len(data)


def _write_from(function_name, descriptor, source, offset, count, position=None):
    from onegram.emulation.java_nio import ByteBuffer
    if isinstance(source, ByteBuffer):
        remaining = source.remaining()
        chunk = jvm.array_type('byte')([0] * remaining)
        mark = source.position()
        source.get(chunk)
        data = bytes(int(value) & 0xff for value in chunk)
        written = _call(function_name, os.pwrite if position is not None else os.write, descriptor, data, *([position] if position is not None else []))
        source.position(mark + written)
        return written
    offset, count = int(offset), int(count)
    if offset < 0 or count < 0 or offset + count > len(source):
        raise _exc('java.lang.ArrayIndexOutOfBoundsException', 'length=%d; regionStart=%d; regionLength=%d' % (len(source), offset, count))
    data = bytes(int(value) & 0xff for value in source[offset:offset + count])
    return _call(function_name, os.pwrite if position is not None else os.write, descriptor, data, *([position] if position is not None else []))


def _libc():
    found = ctypes.util.find_library('c')
    return ctypes.CDLL(found, use_errno=True) if found else ctypes.CDLL(None, use_errno=True)


def _xattr_function(name):
    function = getattr(os, name, None)
    if function is not None:
        return function
    return None


@java_class('android.system.Os')
class Os(JavaObject):
    def __init__(self):
        raise _exc('java.lang.IllegalAccessError', 'android.system.Os')

    @staticmethod
    def access(path, mode):
        if not os.access(_path(path), int(mode)):
            error = _errno.ENOENT if not os.path.lexists(_path(path)) else _errno.EACCES
            raise ErrnoException('access', linux_errno(error))
        return True

    @staticmethod
    def chmod(path, mode):
        _call('chmod', os.chmod, _path(path), int(mode))

    @staticmethod
    def chown(path, uid, gid):
        _call('chown', os.chown, _path(path), int(uid), int(gid))

    @staticmethod
    def lchown(path, uid, gid):
        _call('lchown', os.lchown, _path(path), int(uid), int(gid))

    @staticmethod
    def fchmod(fd, mode):
        _call('fchmod', os.fchmod, _descriptor(fd), int(mode))

    @staticmethod
    def fchown(fd, uid, gid):
        _call('fchown', os.fchown, _descriptor(fd), int(uid), int(gid))

    @staticmethod
    def close(fd):
        descriptor = _descriptor(fd)
        if isinstance(fd, FileDescriptor):
            fd._descriptor = -1
        _call('close', os.close, descriptor)

    @staticmethod
    def dup(fd):
        return FileDescriptor(_call('dup', os.dup, _descriptor(fd)))

    @staticmethod
    def dup2(fd, target):
        return FileDescriptor(_call('dup2', os.dup2, _descriptor(fd), int(target)))

    @staticmethod
    def environ():
        return jvm.array_type('java.lang.String')(['%s=%s' % item for item in os.environ.items()])

    @staticmethod
    def getenv(name):
        return os.environ.get(jcollections.jstr(name))

    @staticmethod
    def setenv(name, value, overwrite):
        name = jcollections.jstr(name)
        if not name or '=' in name:
            raise ErrnoException('setenv', OsConstants.EINVAL)
        if overwrite or name not in os.environ:
            os.environ[name] = jcollections.jstr(value)

    @staticmethod
    def unsetenv(name):
        name = jcollections.jstr(name)
        if not name or '=' in name:
            raise ErrnoException('unsetenv', OsConstants.EINVAL)
        os.environ.pop(name, None)

    @staticmethod
    def fstat(fd):
        return _stat_result(_call('fstat', os.fstat, _descriptor(fd)))

    @staticmethod
    def stat(path):
        return _stat_result(_call('stat', os.stat, _path(path)))

    @staticmethod
    def lstat(path):
        return _stat_result(_call('lstat', os.lstat, _path(path)))

    @staticmethod
    def _statvfs(result):
        return StructStatVfs(result.f_bsize, result.f_frsize, result.f_blocks, result.f_bfree, result.f_bavail, result.f_files, result.f_ffree,
                             result.f_favail, getattr(result, 'f_fsid', 0), result.f_flag, result.f_namemax)

    @staticmethod
    def statvfs(path):
        return Os._statvfs(_call('statvfs', os.statvfs, _path(path)))

    @staticmethod
    def fstatvfs(fd):
        return Os._statvfs(_call('fstatvfs', os.fstatvfs, _descriptor(fd)))

    @staticmethod
    def fsync(fd):
        _call('fsync', os.fsync, _descriptor(fd))

    @staticmethod
    def fdatasync(fd):
        _call('fdatasync', getattr(os, 'fdatasync', os.fsync), _descriptor(fd))

    @staticmethod
    def ftruncate(fd, length):
        _call('ftruncate', os.ftruncate, _descriptor(fd), int(length))

    @staticmethod
    def truncate(path, length):
        _call('truncate', os.truncate, _path(path), int(length))

    @staticmethod
    def getpid():
        return os.getpid()

    @staticmethod
    def getppid():
        return os.getppid()

    @staticmethod
    def gettid():
        return threading.get_native_id()

    @staticmethod
    def getuid():
        return os.getuid()

    @staticmethod
    def geteuid():
        return os.geteuid()

    @staticmethod
    def getgid():
        return os.getgid()

    @staticmethod
    def getegid():
        return os.getegid()

    @staticmethod
    def isatty(fd):
        try:
            return os.isatty(_descriptor(fd))
        except OSError:
            return False

    @staticmethod
    def kill(pid, signal):
        _call('kill', os.kill, int(pid), int(signal))

    @staticmethod
    def link(old, new):
        _call('link', os.link, _path(old), _path(new))

    @staticmethod
    def symlink(old, new):
        _call('symlink', os.symlink, _path(old), _path(new))

    @staticmethod
    def readlink(path):
        return _call('readlink', os.readlink, _path(path))

    @staticmethod
    def realpath(path):
        resolved = os.path.realpath(_path(path))
        if not os.path.exists(resolved):
            raise ErrnoException('realpath', OsConstants.ENOENT)
        return resolved

    @staticmethod
    def lseek(fd, offset, whence):
        return _call('lseek', os.lseek, _descriptor(fd), int(offset), int(whence))

    @staticmethod
    def mkdir(path, mode):
        _call('mkdir', os.mkdir, _path(path), int(mode))

    @staticmethod
    def mkfifo(path, mode):
        _call('mkfifo', os.mkfifo, _path(path), int(mode))

    @staticmethod
    def open(path, flags, mode):
        return FileDescriptor(_call('open', os.open, _path(path), _host_flags(flags), int(mode)))

    @staticmethod
    def pipe():
        reader, writer = _call('pipe', os.pipe)
        return jvm.array_type(FileDescriptor)([FileDescriptor(reader), FileDescriptor(writer)])

    @staticmethod
    def pipe2(flags):
        reader, writer = _call('pipe2', os.pipe)
        flags = int(flags)
        for descriptor in (reader, writer):
            if flags & OsConstants.O_CLOEXEC:
                os.set_inheritable(descriptor, False)
            if flags & OsConstants.O_NONBLOCK:
                os.set_blocking(descriptor, False)
        return jvm.array_type(FileDescriptor)([FileDescriptor(reader), FileDescriptor(writer)])

    @staticmethod
    def read(fd, buffer, *arguments):
        if arguments:
            return _read_into('read', _descriptor(fd), buffer, arguments[0], arguments[1])
        return _read_into('read', _descriptor(fd), buffer, 0, 0)

    @staticmethod
    def pread(fd, buffer, *arguments):
        if len(arguments) == 3:
            return _read_into('pread', _descriptor(fd), buffer, arguments[0], arguments[1], int(arguments[2]))
        return _read_into('pread', _descriptor(fd), buffer, 0, 0, int(arguments[0]))

    @staticmethod
    def write(fd, buffer, *arguments):
        if arguments:
            return _write_from('write', _descriptor(fd), buffer, arguments[0], arguments[1])
        return _write_from('write', _descriptor(fd), buffer, 0, 0)

    @staticmethod
    def pwrite(fd, buffer, *arguments):
        if len(arguments) == 3:
            return _write_from('pwrite', _descriptor(fd), buffer, arguments[0], arguments[1], int(arguments[2]))
        return _write_from('pwrite', _descriptor(fd), buffer, 0, 0, int(arguments[0]))

    @staticmethod
    def remove(path):
        target = _path(path)
        if os.path.isdir(target) and not os.path.islink(target):
            _call('remove', os.rmdir, target)
        else:
            _call('remove', os.unlink, target)

    @staticmethod
    def unlink(path):
        _call('unlink', os.unlink, _path(path))

    @staticmethod
    def rename(old, new):
        _call('rename', os.rename, _path(old), _path(new))

    @staticmethod
    def rmdir(path):
        _call('rmdir', os.rmdir, _path(path))

    @staticmethod
    def sendfile(out_fd, in_fd, offset, count):
        source = _descriptor(in_fd)
        target = _descriptor(out_fd)
        count = int(count)
        if offset is None:
            data = _call('sendfile', os.read, source, count)
            return _call('sendfile', os.write, target, data)
        position = int(offset.value)
        data = _call('sendfile', os.pread, source, count, position)
        written = _call('sendfile', os.write, target, data)
        offset.value = position + written
        return written

    @staticmethod
    def strerror(value):
        name = _ERRNO_NAMES.get(int(value))
        if name is None:
            return 'Unknown error %d' % int(value)
        return _STRERROR.get(name, 'Unknown error %d' % int(value))

    @staticmethod
    def sysconf(name):
        key = _SYSCONF.get(int(name))
        if key is None:
            raise _exc('java.lang.IllegalArgumentException', 'unknown sysconf name %d' % int(name))
        try:
            return int(os.sysconf(key))
        except (ValueError, OSError):
            if key in ('SC_NPROCESSORS_CONF', 'SC_NPROCESSORS_ONLN'):
                return os.cpu_count() or 1
            raise ErrnoException('sysconf', OsConstants.EINVAL)

    @staticmethod
    def umask(mask):
        return os.umask(int(mask))

    @staticmethod
    def uname():
        info = os.uname()
        return StructUtsname(info.sysname, info.nodename, info.release, info.version, info.machine)

    @staticmethod
    def waitpid(pid, status, options):
        result_pid, result_status = _call('waitpid', os.waitpid, int(pid), int(options))
        if status is not None:
            status.value = result_status
        return result_pid

    @staticmethod
    def getxattr(path, name):
        return Os._xattr('getxattr', _path(path), jcollections.jstr(name))

    @staticmethod
    def setxattr(path, name, value, flags):
        Os._xattr_set(_path(path), jcollections.jstr(name), bytes(int(item) & 0xff for item in value), int(flags))

    @staticmethod
    def removexattr(path, name):
        Os._xattr_remove(_path(path), jcollections.jstr(name))

    @staticmethod
    def listxattr(path):
        return Os._xattr_list(_path(path))

    @staticmethod
    def _xattr(function_name, path, name):
        function = _xattr_function('getxattr')
        if function is not None:
            return java_io._byte_array(_call(function_name, function, path, name))
        libc = _libc()
        getter = libc.getxattr
        getter.argtypes = (ctypes.c_char_p, ctypes.c_char_p, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_uint32, ctypes.c_int)
        getter.restype = ctypes.c_ssize_t
        size = getter(os.fsencode(path), name.encode('utf-8'), None, 0, 0, 0)
        if size < 0:
            raise ErrnoException(function_name, linux_errno(ctypes.get_errno()))
        buffer = ctypes.create_string_buffer(max(size, 1))
        size = getter(os.fsencode(path), name.encode('utf-8'), buffer, size, 0, 0)
        if size < 0:
            raise ErrnoException(function_name, linux_errno(ctypes.get_errno()))
        return java_io._byte_array(buffer.raw[:size])

    @staticmethod
    def _xattr_set(path, name, value, flags):
        function = _xattr_function('setxattr')
        if function is not None:
            _call('setxattr', function, path, name, value, flags)
            return
        libc = _libc()
        setter = libc.setxattr
        setter.argtypes = (ctypes.c_char_p, ctypes.c_char_p, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_uint32, ctypes.c_int)
        setter.restype = ctypes.c_int
        darwin_flags = (0x0002 if flags & 1 else 0) | (0x0004 if flags & 2 else 0)
        if setter(os.fsencode(path), name.encode('utf-8'), value, len(value), 0, darwin_flags) < 0:
            raise ErrnoException('setxattr', linux_errno(ctypes.get_errno()))

    @staticmethod
    def _xattr_remove(path, name):
        function = _xattr_function('removexattr')
        if function is not None:
            _call('removexattr', function, path, name)
            return
        libc = _libc()
        remover = libc.removexattr
        remover.argtypes = (ctypes.c_char_p, ctypes.c_char_p, ctypes.c_int)
        remover.restype = ctypes.c_int
        if remover(os.fsencode(path), name.encode('utf-8'), 0) < 0:
            raise ErrnoException('removexattr', linux_errno(ctypes.get_errno()))

    @staticmethod
    def _xattr_list(path):
        function = _xattr_function('listxattr')
        if function is not None:
            return jvm.array_type('java.lang.String')(_call('listxattr', function, path))
        libc = _libc()
        lister = libc.listxattr
        lister.argtypes = (ctypes.c_char_p, ctypes.c_void_p, ctypes.c_size_t, ctypes.c_int)
        lister.restype = ctypes.c_ssize_t
        size = lister(os.fsencode(path), None, 0, 0)
        if size < 0:
            raise ErrnoException('listxattr', linux_errno(ctypes.get_errno()))
        buffer = ctypes.create_string_buffer(max(size, 1))
        size = lister(os.fsencode(path), buffer, size, 0)
        if size < 0:
            raise ErrnoException('listxattr', linux_errno(ctypes.get_errno()))
        names = [item.decode('utf-8', 'replace') for item in buffer.raw[:size].split(b'\x00') if item]
        return jvm.array_type('java.lang.String')(names)

    @staticmethod
    def fcntlInt(fd, command, argument):
        import fcntl
        command = int(command)
        if command == OsConstants.F_SETFL:
            return _call('fcntl', fcntl.fcntl, _descriptor(fd), fcntl.F_SETFL, _host_flags(argument))
        if command == OsConstants.F_SETFD:
            return _call('fcntl', fcntl.fcntl, _descriptor(fd), fcntl.F_SETFD, int(argument))
        if command == OsConstants.F_DUPFD:
            return _call('fcntl', fcntl.fcntl, _descriptor(fd), fcntl.F_DUPFD, int(argument))
        raise ErrnoException('fcntl', OsConstants.EINVAL)

    @staticmethod
    def fcntlVoid(fd, command):
        import fcntl
        command = int(command)
        if command == OsConstants.F_GETFD:
            return _call('fcntl', fcntl.fcntl, _descriptor(fd), fcntl.F_GETFD)
        if command == OsConstants.F_GETFL:
            host = _call('fcntl', fcntl.fcntl, _descriptor(fd), fcntl.F_GETFL)
            result = host & os.O_ACCMODE
            for name, value in _OPEN_FLAGS[2:]:
                bit = getattr(os, name, 0)
                if bit and host & bit:
                    result |= value
            return result
        raise ErrnoException('fcntl', OsConstants.EINVAL)


@java_class('android.system.Int64Ref')
class Int64Ref(JavaObject):
    def __init__(self, value):
        self.value = int(value)

    def toString(self):
        return 'Int64Ref{value=%d}' % self.value


@java_class('android.system.Int32Ref')
class Int32Ref(JavaObject):
    def __init__(self, value):
        self.value = int(value)

    def toString(self):
        return 'Int32Ref{value=%d}' % self.value

