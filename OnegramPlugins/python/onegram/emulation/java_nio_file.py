import errno
import os
import re
import shutil
import stat
import tempfile
import threading

from onegram import jcollections, jvm
from onegram.emulation import java_io, java_nio
from onegram.emulation.java_lang_core import Enum, define_enum
from onegram.jvm import JavaObject, java_class, java_interface

_IllegalArgumentException = jvm.require_class('java.lang.IllegalArgumentException')._python_class
_IllegalStateException = jvm.require_class('java.lang.IllegalStateException')._python_class
_Comparable = jvm.require_class('java.lang.Comparable')._python_class
_Iterable = jvm.require_class('java.lang.Iterable')._python_class


def _exc(name, message=None):
    return jcollections._exc(name, message)


@java_class('java.nio.file.FileSystemException')
class FileSystemException(java_io.IOException):
    java_name = 'java.nio.file.FileSystemException'

    def __init__(self, file=None, other=None, reason=None):
        self._file = file
        self._other = other
        self._reason = reason
        java_io.IOException.__init__(self, self.getMessage())

    def getFile(self):
        return self._file

    def getOtherFile(self):
        return self._other

    def getReason(self):
        return self._reason

    def getMessage(self):
        if self._file is None and self._other is None:
            return self._reason
        text = '' if self._file is None else str(self._file)
        if self._other is not None:
            text += ' -> ' + str(self._other)
        if self._reason is not None:
            text += ': ' + self._reason
        return text

    def __str__(self):
        return self.getMessage() or ''


def _file_exception(name):
    return jvm.register(type(name.rsplit('.', 1)[-1], (FileSystemException,), {'java_name': name, '__module__': __name__}), name)


FileAlreadyExistsException = _file_exception('java.nio.file.FileAlreadyExistsException')
NoSuchFileException = _file_exception('java.nio.file.NoSuchFileException')
DirectoryNotEmptyException = _file_exception('java.nio.file.DirectoryNotEmptyException')
NotDirectoryException = _file_exception('java.nio.file.NotDirectoryException')
AccessDeniedException = _file_exception('java.nio.file.AccessDeniedException')
AtomicMoveNotSupportedException = _file_exception('java.nio.file.AtomicMoveNotSupportedException')
NotLinkException = _file_exception('java.nio.file.NotLinkException')
FileSystemLoopException = _file_exception('java.nio.file.FileSystemLoopException')


@java_class('java.nio.file.InvalidPathException')
class InvalidPathException(_IllegalArgumentException):
    java_name = 'java.nio.file.InvalidPathException'

    def __init__(self, text, reason, index=-1):
        self._input = text
        self._reason = reason
        self._index = int(index)
        _IllegalArgumentException.__init__(self, self.getMessage())

    def getInput(self):
        return self._input

    def getReason(self):
        return self._reason

    def getIndex(self):
        return self._index

    def getMessage(self):
        text = self._reason
        if self._index > -1:
            text += ' at index %d' % self._index
        return text + ': ' + self._input


@java_class('java.nio.channels.ClosedChannelException')
class ClosedChannelException(java_io.IOException):
    java_name = 'java.nio.channels.ClosedChannelException'


@java_class('java.nio.channels.AsynchronousCloseException')
class AsynchronousCloseException(ClosedChannelException):
    java_name = 'java.nio.channels.AsynchronousCloseException'


@java_class('java.nio.channels.ClosedByInterruptException')
class ClosedByInterruptException(AsynchronousCloseException):
    java_name = 'java.nio.channels.ClosedByInterruptException'


@java_class('java.nio.channels.NonReadableChannelException')
class NonReadableChannelException(_IllegalStateException):
    java_name = 'java.nio.channels.NonReadableChannelException'


@java_class('java.nio.channels.NonWritableChannelException')
class NonWritableChannelException(_IllegalStateException):
    java_name = 'java.nio.channels.NonWritableChannelException'


@java_class('java.nio.channels.OverlappingFileLockException')
class OverlappingFileLockException(_IllegalStateException):
    java_name = 'java.nio.channels.OverlappingFileLockException'


def os_error(error, path, other=None):
    code = getattr(error, 'errno', None)
    file = None if path is None else str(path)
    target = None if other is None else str(other)
    if code == errno.ENOENT:
        return NoSuchFileException(file, target, None)
    if code == errno.EEXIST:
        return FileAlreadyExistsException(file, target, None)
    if code == errno.ENOTEMPTY:
        return DirectoryNotEmptyException(file, target, None)
    if code in (errno.EACCES, errno.EPERM):
        return AccessDeniedException(file, target, None)
    if code == errno.ENOTDIR:
        return NotDirectoryException(file, target, None)
    if code == errno.ELOOP:
        return FileSystemException(file, target, 'Too many levels of symbolic links or unable to access attributes of symbolic link')
    return FileSystemException(file, target, os.strerror(code) if code else str(error))


@java_interface('java.nio.file.OpenOption')
class OpenOption(JavaObject):
    pass


@java_interface('java.nio.file.CopyOption')
class CopyOption(JavaObject):
    pass


@java_class('java.nio.file.StandardOpenOption')
class StandardOpenOption(Enum, OpenOption):
    pass


define_enum(StandardOpenOption, ('READ', 'WRITE', 'APPEND', 'TRUNCATE_EXISTING', 'CREATE', 'CREATE_NEW', 'DELETE_ON_CLOSE', 'SPARSE', 'SYNC', 'DSYNC'))


@java_class('java.nio.file.StandardCopyOption')
class StandardCopyOption(Enum, CopyOption):
    pass


define_enum(StandardCopyOption, ('REPLACE_EXISTING', 'COPY_ATTRIBUTES', 'ATOMIC_MOVE'))


@java_class('java.nio.file.LinkOption')
class LinkOption(Enum, OpenOption, CopyOption):
    pass


define_enum(LinkOption, ('NOFOLLOW_LINKS',))


@java_class('java.nio.file.FileVisitOption')
class FileVisitOption(Enum):
    pass


define_enum(FileVisitOption, ('FOLLOW_LINKS',))


@java_class('java.nio.file.FileVisitResult')
class FileVisitResult(Enum):
    pass


define_enum(FileVisitResult, ('CONTINUE', 'TERMINATE', 'SKIP_SUBTREE', 'SKIP_SIBLINGS'))


@java_interface('java.nio.file.FileVisitor')
class FileVisitor(JavaObject):
    def preVisitDirectory(self, directory, attributes):
        raise _exc('java.lang.AbstractMethodError', 'preVisitDirectory')

    def visitFile(self, file, attributes):
        raise _exc('java.lang.AbstractMethodError', 'visitFile')

    def visitFileFailed(self, file, error):
        raise _exc('java.lang.AbstractMethodError', 'visitFileFailed')

    def postVisitDirectory(self, directory, error):
        raise _exc('java.lang.AbstractMethodError', 'postVisitDirectory')


@java_class('java.nio.file.SimpleFileVisitor')
class SimpleFileVisitor(FileVisitor):
    def __init__(self):
        pass

    def preVisitDirectory(self, directory, attributes):
        if directory is None or attributes is None:
            raise _exc('java.lang.NullPointerException')
        return FileVisitResult.CONTINUE

    def visitFile(self, file, attributes):
        if file is None or attributes is None:
            raise _exc('java.lang.NullPointerException')
        return FileVisitResult.CONTINUE

    def visitFileFailed(self, file, error):
        raise error

    def postVisitDirectory(self, directory, error):
        if error is not None:
            raise error
        return FileVisitResult.CONTINUE


@java_interface('java.nio.file.PathMatcher')
class PathMatcher(JavaObject):
    def matches(self, path):
        raise _exc('java.lang.AbstractMethodError', 'matches')


class _RegexMatcher(PathMatcher):
    def __init__(self, pattern):
        self._pattern = pattern

    def matches(self, path):
        return self._pattern.fullmatch(str(path)) is not None


def _glob_to_regex(glob):
    result = []
    index = 0
    in_group = False
    while index < len(glob):
        character = glob[index]
        if character == '*':
            if index + 1 < len(glob) and glob[index + 1] == '*':
                result.append('.*')
                index += 1
            else:
                result.append('[^/]*')
        elif character == '?':
            result.append('[^/]')
        elif character == '{':
            if in_group:
                raise _exc('java.util.regex.PatternSyntaxException', 'Cannot nest groups')
            result.append('(?:')
            in_group = True
        elif character == '}' and in_group:
            result.append(')')
            in_group = False
        elif character == ',' and in_group:
            result.append('|')
        elif character == '[':
            end = glob.find(']', index + 1)
            if end == -1:
                raise _exc('java.util.regex.PatternSyntaxException', 'Missing ]')
            body = glob[index + 1:end]
            if body.startswith('!'):
                body = '^' + body[1:]
            result.append('[' + body.replace('\\', '\\\\') + ']')
            index = end
        elif character == '\\' and index + 1 < len(glob):
            index += 1
            result.append(re.escape(glob[index]))
        else:
            result.append(re.escape(character))
        index += 1
    if in_group:
        raise _exc('java.util.regex.PatternSyntaxException', 'Missing }')
    return ''.join(result)


@java_interface('java.nio.file.Watchable')
class Watchable(JavaObject):
    pass


@java_interface('java.nio.file.Path')
class Path(_Comparable, _Iterable, Watchable):
    @staticmethod
    def of(first, *more):
        return Paths.get(first, *more)


class UnixPath(Path):
    def __init__(self, text):
        if '\x00' in text:
            raise InvalidPathException(text, 'Nul character not allowed', text.index('\x00'))
        self._path = java_io._normalize(text)

    def __fspath__(self):
        return self._path

    def _names(self):
        return [name for name in self._path.split('/') if name]

    def getFileSystem(self):
        return FileSystems.getDefault()

    def isAbsolute(self):
        return self._path.startswith('/')

    def getRoot(self):
        return UnixPath('/') if self.isAbsolute() else None

    def getFileName(self):
        if not self._path:
            return self
        names = self._names()
        return UnixPath(names[-1]) if names else None

    def getParent(self):
        names = self._names()
        if not names:
            return None
        if len(names) == 1:
            return self.getRoot()
        prefix = '/' if self.isAbsolute() else ''
        return UnixPath(prefix + '/'.join(names[:-1]))

    def getNameCount(self):
        return len(self._names()) if self._path else 1

    def getName(self, index):
        names = self._names() if self._path else ['']
        index = int(index)
        if index < 0 or index >= len(names):
            raise _IllegalArgumentException()
        return UnixPath(names[index])

    def subpath(self, start, end):
        names = self._names()
        start, end = int(start), int(end)
        if start < 0 or start >= len(names) or end > len(names) or start >= end:
            raise _IllegalArgumentException()
        return UnixPath('/'.join(names[start:end]))

    def startsWith(self, other):
        other = other if isinstance(other, UnixPath) else UnixPath(str(other))
        if other.isAbsolute() != self.isAbsolute():
            return False
        mine, theirs = self._names(), other._names()
        return len(theirs) <= len(mine) and mine[:len(theirs)] == theirs and (bool(theirs) or other.isAbsolute() or not other._path)

    def endsWith(self, other):
        other = other if isinstance(other, UnixPath) else UnixPath(str(other))
        if other.isAbsolute():
            return other._path == self._path
        mine, theirs = self._names(), other._names()
        return len(theirs) <= len(mine) and (not theirs and not other._path or mine[len(mine) - len(theirs):] == theirs)

    def normalize(self):
        result = []
        for name in self._names():
            if name == '.':
                continue
            if name == '..':
                if result and result[-1] != '..':
                    result.pop()
                    continue
                if self.isAbsolute():
                    continue
            result.append(name)
        prefix = '/' if self.isAbsolute() else ''
        return UnixPath(prefix + '/'.join(result))

    def resolve(self, other):
        other = other if isinstance(other, UnixPath) else UnixPath(str(other))
        if other.isAbsolute():
            return other
        if not other._path:
            return self
        if not self._path:
            return other
        return UnixPath(self._path.rstrip('/') + '/' + other._path)

    def resolveSibling(self, other):
        parent = self.getParent()
        other = other if isinstance(other, UnixPath) else UnixPath(str(other))
        return other if parent is None else parent.resolve(other)

    def relativize(self, other):
        other = other if isinstance(other, UnixPath) else UnixPath(str(other))
        if other.isAbsolute() != self.isAbsolute():
            raise _IllegalArgumentException("'other' is different type of Path")
        mine, theirs = self._names(), other._names()
        common = 0
        while common < len(mine) and common < len(theirs) and mine[common] == theirs[common]:
            common += 1
        parts = ['..'] * (len(mine) - common) + theirs[common:]
        return UnixPath('/'.join(parts))

    def toAbsolutePath(self):
        return self if self.isAbsolute() else UnixPath(os.path.join(os.getcwd(), self._path))

    def toRealPath(self, *options):
        absolute = self.toAbsolutePath()._path
        if not os.path.exists(absolute):
            raise NoSuchFileException(self._path, None, None)
        if LinkOption.NOFOLLOW_LINKS in options:
            return UnixPath(os.path.abspath(absolute))
        return UnixPath(os.path.realpath(absolute))

    def toFile(self):
        return java_io.File(self._path)

    def toUri(self):
        return self.toFile().getAbsoluteFile().toURI()

    def iterator(self):
        return jcollections.JavaIterator([UnixPath(name) for name in self._names()])

    def __iter__(self):
        return iter([UnixPath(name) for name in self._names()])

    def compareTo(self, other):
        return (self._path > other._path) - (self._path < other._path)

    def equals(self, other):
        return isinstance(other, UnixPath) and other._path == self._path

    def hashCode(self):
        from onegram.emulation.java_lang_core import String
        return String.hashCode(self._path)

    def toString(self):
        return self._path

    def __eq__(self, other):
        return self.equals(other)

    def __hash__(self):
        return hash(self._path)

    def __repr__(self):
        return self._path

    def __str__(self):
        return self._path


jvm.bind(UnixPath, 'sun.nio.fs.UnixPath')


def _path(value):
    if isinstance(value, UnixPath):
        return value
    if isinstance(value, java_io.File):
        return UnixPath(value.getPath())
    if value is None:
        raise _exc('java.lang.NullPointerException')
    return UnixPath(str(value))


@java_class('java.nio.file.Paths')
class Paths(JavaObject):
    @staticmethod
    def get(first, *more):
        if not isinstance(first, str) and hasattr(first, 'getScheme'):
            scheme = first.getScheme()
            if scheme is not None and scheme.lower() != 'file':
                raise _exc('java.nio.file.FileSystemNotFoundException', 'Provider "%s" not installed' % scheme)
            return UnixPath(first.getPath())
        if len(more) == 1 and isinstance(more[0], (list, tuple)):
            more = tuple(more[0])
        parts = [str(first)] + [str(part) for part in more if str(part)]
        return UnixPath('/'.join(part for part in parts if part) if len(parts) > 1 else parts[0])


@java_class('java.nio.file.FileSystemNotFoundException')
class FileSystemNotFoundException(jvm.require_class('java.lang.RuntimeException')._python_class):
    java_name = 'java.nio.file.FileSystemNotFoundException'


@java_class('java.nio.file.FileSystem')
class FileSystem(java_io.Closeable):
    def getSeparator(self):
        return '/'

    def getPath(self, first, *more):
        return Paths.get(first, *more)

    def getRootDirectories(self):
        return jcollections.ArrayList([UnixPath('/')])

    def isOpen(self):
        return True

    def isReadOnly(self):
        return False

    def close(self):
        raise _exc('java.lang.UnsupportedOperationException')

    def getPathMatcher(self, syntax_and_pattern):
        text = str(syntax_and_pattern)
        if ':' not in text:
            raise _IllegalArgumentException()
        syntax, pattern = text.split(':', 1)
        if syntax.lower() == 'glob':
            return _RegexMatcher(re.compile(_glob_to_regex(pattern), re.DOTALL))
        if syntax.lower() == 'regex':
            from onegram.emulation import java_regex
            return _RegexMatcher(java_regex.compile_pattern(pattern, 0))
        raise _exc('java.lang.UnsupportedOperationException', "Syntax '%s' not recognized" % syntax)

    def supportedFileAttributeViews(self):
        return jcollections.HashSet(['basic', 'posix', 'unix', 'owner'])

    def provider(self):
        return None


_default_file_system = FileSystem()


@java_class('java.nio.file.FileSystems')
class FileSystems(JavaObject):
    @staticmethod
    def getDefault():
        return _default_file_system


@java_class('java.nio.file.attribute.FileTime')
class FileTime(_Comparable):
    def __init__(self, nanoseconds):
        self._nanos = int(nanoseconds)

    @staticmethod
    def fromMillis(value):
        return FileTime(int(value) * 1000000)

    @staticmethod
    def from_python(seconds):
        return FileTime(int(round(seconds * 1e9)))

    def toMillis(self):
        return self._nanos // 1000000

    def to(self, unit):
        from onegram.emulation.java_util_concurrent import TimeUnit
        return unit.convert(self._nanos, TimeUnit.NANOSECONDS)

    def toInstant(self):
        from onegram.emulation import java_time
        return java_time.Instant.ofEpochSecond(self._nanos // 1000000000, self._nanos % 1000000000)

    def seconds(self):
        return self._nanos / 1e9

    def compareTo(self, other):
        return (self._nanos > other._nanos) - (self._nanos < other._nanos)

    def equals(self, other):
        return isinstance(other, FileTime) and other._nanos == self._nanos

    def hashCode(self):
        value = self._nanos & 0xffffffffffffffff
        result = (value ^ (value >> 32)) & 0xffffffff
        return result - (1 << 32) if result & 0x80000000 else result

    def toString(self):
        import datetime
        seconds, nanos = divmod(self._nanos, 1000000000)
        moment = datetime.datetime(1970, 1, 1) + datetime.timedelta(seconds=seconds)
        text = moment.strftime('%Y-%m-%dT%H:%M:%S')
        if nanos:
            fraction = ('%09d' % nanos).rstrip('0')
            text += '.' + fraction
        return text + 'Z'

    def __eq__(self, other):
        return self.equals(other)

    def __hash__(self):
        return hash(self._nanos)


setattr(FileTime, 'from', staticmethod(lambda value, unit: FileTime(unit.toNanos(value)) if hasattr(unit, 'toNanos') else FileTime.fromMillis(value)))


@java_interface('java.nio.file.attribute.BasicFileAttributes')
class BasicFileAttributes(JavaObject):
    pass


@java_interface('java.nio.file.attribute.PosixFileAttributes')
class PosixFileAttributes(BasicFileAttributes):
    pass


@java_class('java.nio.file.attribute.PosixFilePermission')
class PosixFilePermission(Enum):
    pass


define_enum(PosixFilePermission, ('OWNER_READ', 'OWNER_WRITE', 'OWNER_EXECUTE', 'GROUP_READ', 'GROUP_WRITE', 'GROUP_EXECUTE',
                                  'OTHERS_READ', 'OTHERS_WRITE', 'OTHERS_EXECUTE'))
_PERMISSION_BITS = (0o400, 0o200, 0o100, 0o040, 0o020, 0o010, 0o004, 0o002, 0o001)


def _permissions(mode):
    return jcollections.HashSet([permission for permission, bit in zip(PosixFilePermission.values(), _PERMISSION_BITS) if mode & bit])


def _mode(permissions):
    mode = 0
    for permission in permissions:
        mode |= _PERMISSION_BITS[permission.ordinal()]
    return mode


@java_class('java.nio.file.attribute.PosixFilePermissions')
class PosixFilePermissions(JavaObject):
    @staticmethod
    def toString(permissions):
        mode = _mode(permissions)
        return ''.join(letter if mode & bit else '-' for letter, bit in zip('rwxrwxrwx', _PERMISSION_BITS))

    @staticmethod
    def fromString(text):
        if text is None or len(text) != 9:
            raise _IllegalArgumentException('Invalid mode')
        result = jcollections.HashSet()
        for index, (letter, permission) in enumerate(zip('rwxrwxrwx', PosixFilePermission.values())):
            if text[index] == letter:
                result.add(permission)
            elif text[index] != '-':
                raise _IllegalArgumentException('Invalid mode')
        return result


class _Attributes(PosixFileAttributes):
    def __init__(self, result, path):
        self._stat = result
        self._path = path

    def lastModifiedTime(self):
        return FileTime(getattr(self._stat, 'st_mtime_ns', int(self._stat.st_mtime * 1e9)))

    def lastAccessTime(self):
        return FileTime(getattr(self._stat, 'st_atime_ns', int(self._stat.st_atime * 1e9)))

    def creationTime(self):
        birth = getattr(self._stat, 'st_birthtime', None)
        if birth is not None:
            return FileTime.from_python(birth)
        return self.lastModifiedTime()

    def isRegularFile(self):
        return stat.S_ISREG(self._stat.st_mode)

    def isDirectory(self):
        return stat.S_ISDIR(self._stat.st_mode)

    def isSymbolicLink(self):
        return stat.S_ISLNK(self._stat.st_mode)

    def isOther(self):
        return not (self.isRegularFile() or self.isDirectory() or self.isSymbolicLink())

    def size(self):
        return self._stat.st_size

    def fileKey(self):
        return '(dev=%x,ino=%d)' % (self._stat.st_dev, self._stat.st_ino)

    def permissions(self):
        return _permissions(self._stat.st_mode)

    def owner(self):
        return str(self._stat.st_uid)

    def group(self):
        return str(self._stat.st_gid)


jvm.bind(_Attributes, 'sun.nio.fs.UnixFileAttributes')


def _follow(options):
    return LinkOption.NOFOLLOW_LINKS not in options


def _stat(path, options=()):
    try:
        return os.stat(path._path, follow_symlinks=_follow(options))
    except OSError as error:
        raise os_error(error, path) from error


@java_interface('java.nio.file.DirectoryStream')
class DirectoryStream(java_io.Closeable, _Iterable):
    pass


@java_interface('java.nio.file.DirectoryStream$Filter')
class DirectoryStreamFilter(JavaObject):
    def accept(self, entry):
        raise _exc('java.lang.AbstractMethodError', 'accept')


DirectoryStream.Filter = DirectoryStreamFilter


class _DirectoryStream(DirectoryStream):
    def __init__(self, directory, accept):
        self._directory = directory
        self._accept = accept
        self._iterated = False
        self._closed = False

    def iterator(self):
        if self._closed:
            raise _IllegalStateException('Directory stream is closed')
        if self._iterated:
            raise _IllegalStateException('Iterator already obtained')
        self._iterated = True
        try:
            names = sorted(os.listdir(self._directory._path))
        except OSError as error:
            raise os_error(error, self._directory) from error
        entries = [self._directory.resolve(name) for name in names]
        if self._accept is not None:
            entries = [entry for entry in entries if self._accept(entry)]
        return jcollections.JavaIterator(entries)

    def __iter__(self):
        return iter(self.iterator())

    def close(self):
        self._closed = True


def _flags(options, default_read):
    options = list(options)
    if len(options) == 1 and isinstance(options[0], (list, tuple, set)):
        options = list(options[0])
    read = StandardOpenOption.READ in options
    write = StandardOpenOption.WRITE in options or StandardOpenOption.APPEND in options
    if not read and not write:
        if default_read:
            read = True
        else:
            write = True
    append = StandardOpenOption.APPEND in options
    if append and read:
        raise _IllegalArgumentException('READ + APPEND not allowed')
    flags = os.O_RDWR if read and write else (os.O_WRONLY if write else os.O_RDONLY)
    if write:
        if StandardOpenOption.CREATE_NEW in options:
            flags |= os.O_CREAT | os.O_EXCL
        elif StandardOpenOption.CREATE in options:
            flags |= os.O_CREAT
        if StandardOpenOption.TRUNCATE_EXISTING in options and not append:
            flags |= os.O_TRUNC
        if append:
            flags |= os.O_APPEND
        if StandardOpenOption.SYNC in options or StandardOpenOption.DSYNC in options:
            flags |= getattr(os, 'O_SYNC', 0)
    if LinkOption.NOFOLLOW_LINKS in options:
        flags |= getattr(os, 'O_NOFOLLOW', 0)
    return flags, read, write, append, StandardOpenOption.DELETE_ON_CLOSE in options


def _open(path, options, default_read):
    flags, read, write, append, delete = _flags(options, default_read)
    try:
        descriptor = os.open(path._path, flags, 0o666)
    except OSError as error:
        raise os_error(error, path) from error
    mode = ('r+b' if read and write else 'wb' if write else 'rb')
    if append:
        mode = 'ab' if not read else 'a+b'
    handle = os.fdopen(descriptor, mode)
    return handle, read, write, append, delete


@java_interface('java.nio.channels.Channel')
class Channel(java_io.Closeable):
    pass


@java_interface('java.nio.channels.ReadableByteChannel')
class ReadableByteChannel(Channel):
    pass


@java_interface('java.nio.channels.WritableByteChannel')
class WritableByteChannel(Channel):
    pass


@java_interface('java.nio.channels.ByteChannel')
class ByteChannel(ReadableByteChannel, WritableByteChannel):
    pass


@java_interface('java.nio.channels.SeekableByteChannel')
class SeekableByteChannel(ByteChannel):
    pass


@java_interface('java.nio.channels.GatheringByteChannel')
class GatheringByteChannel(WritableByteChannel):
    pass


@java_interface('java.nio.channels.ScatteringByteChannel')
class ScatteringByteChannel(ReadableByteChannel):
    pass


@java_interface('java.nio.channels.InterruptibleChannel')
class InterruptibleChannel(Channel):
    pass


@java_class('java.nio.channels.spi.AbstractInterruptibleChannel')
class AbstractInterruptibleChannel(InterruptibleChannel):
    def __init__(self):
        self._open = True
        self._close_lock = threading.Lock()

    def close(self):
        with self._close_lock:
            if not self._open:
                return
            self._open = False
        self.implCloseChannel()

    def implCloseChannel(self):
        raise _exc('java.lang.AbstractMethodError', 'implCloseChannel')

    def isOpen(self):
        return self._open

    def begin(self):
        pass

    def end(self, completed):
        if not self._open:
            raise AsynchronousCloseException()


@java_class('java.nio.channels.FileChannel$MapMode')
class MapMode(JavaObject):
    def __init__(self, name):
        self._name = name

    def toString(self):
        return self._name


MapMode.READ_ONLY = MapMode('READ_ONLY')
MapMode.READ_WRITE = MapMode('READ_WRITE')
MapMode.PRIVATE = MapMode('PRIVATE')


@java_class('java.nio.channels.FileLock')
class FileLock(java_io.Closeable):
    def __init__(self, channel, position, size, shared):
        self._channel = channel
        self._position = int(position)
        self._size = int(size)
        self._shared = bool(shared)
        self._valid = True

    def channel(self):
        return self._channel

    def acquiredBy(self):
        return self._channel

    def position(self):
        return self._position

    def size(self):
        return self._size

    def isShared(self):
        return self._shared

    def overlaps(self, position, size):
        return int(position) + int(size) > self._position and self._position + self._size > int(position)

    def isValid(self):
        return self._valid and self._channel.isOpen()

    def release(self):
        if not self._channel.isOpen():
            raise ClosedChannelException()
        if self._valid:
            self._valid = False
            self._channel._release(self)

    def close(self):
        self.release()

    def toString(self):
        return '%s[%d:%d %s %s]' % (type(self).__javaclass__.getName(), self._position, self._size, 'shared' if self._shared else 'exclusive',
                                    'valid' if self.isValid() else 'invalid')


@java_class('java.nio.channels.FileChannel')
class FileChannel(AbstractInterruptibleChannel, SeekableByteChannel, GatheringByteChannel, ScatteringByteChannel):
    MapMode = MapMode

    @staticmethod
    def open(path, *options):
        path = _path(path)
        handle, read, write, append, delete = _open(path, options, True)
        return _FileChannelImpl(handle, read, write, append, path if delete else None)

    @staticmethod
    def from_handle(handle, readable, writable):
        return _FileChannelImpl(handle, readable, writable, 'a' in getattr(handle, 'mode', ''), None, False)


class _FileChannelImpl(FileChannel):
    def __init__(self, handle, readable, writable, append, delete_path=None, owns=True):
        AbstractInterruptibleChannel.__init__(self)
        self._handle = handle
        self._readable = readable
        self._writable = writable
        self._append = append
        self._delete = delete_path
        self._owns = owns
        self._locks = []
        self._lock = threading.RLock()

    def _check(self):
        if not self._open:
            raise ClosedChannelException()

    def _check_read(self):
        self._check()
        if not self._readable:
            raise NonReadableChannelException()

    def _check_write(self):
        self._check()
        if not self._writable:
            raise NonWritableChannelException()

    def read(self, destination, *arguments):
        self._check_read()
        if isinstance(destination, (list, tuple)) or (hasattr(type(destination), '__javaclass__') and type(destination).__javaclass__.isArray()):
            buffers = list(destination)
            if arguments:
                offset, length = int(arguments[0]), int(arguments[1])
                buffers = buffers[offset:offset + length]
            total = 0
            for buffer in buffers:
                count = self.read(buffer)
                if count < 0:
                    return total if total else -1
                total += count
                if buffer.hasRemaining():
                    break
            return total
        with self._lock:
            if arguments:
                position = int(arguments[0])
                if position < 0:
                    raise _IllegalArgumentException('Negative position')
                saved = self._handle.tell()
                self._handle.seek(position)
                data = self._handle.read(destination.remaining())
                self._handle.seek(saved)
            else:
                data = self._handle.read(destination.remaining())
        if not data:
            return -1 if destination.remaining() > 0 else 0
        java_nio.put_bytes(destination, data)
        return len(data)

    def write(self, source, *arguments):
        self._check_write()
        if isinstance(source, (list, tuple)) or (hasattr(type(source), '__javaclass__') and type(source).__javaclass__.isArray()):
            buffers = list(source)
            if arguments:
                offset, length = int(arguments[0]), int(arguments[1])
                buffers = buffers[offset:offset + length]
            return sum(self.write(buffer) for buffer in buffers)
        data = java_nio.take_bytes(source, source.remaining())
        with self._lock:
            if arguments:
                position = int(arguments[0])
                if position < 0:
                    raise _IllegalArgumentException('Negative position')
                saved = self._handle.tell()
                self._handle.seek(position)
                self._handle.write(data)
                self._handle.flush()
                self._handle.seek(saved)
            else:
                self._handle.write(data)
                self._handle.flush()
        return len(data)

    def position(self, *arguments):
        self._check()
        with self._lock:
            if not arguments:
                return self._handle.tell()
            position = int(arguments[0])
            if position < 0:
                raise _IllegalArgumentException('Negative position')
            self._handle.seek(position)
            return self

    def size(self):
        self._check()
        with self._lock:
            self._handle.flush()
            return os.fstat(self._handle.fileno()).st_size

    def truncate(self, size):
        self._check_write()
        size = int(size)
        if size < 0:
            raise _IllegalArgumentException('Negative size')
        with self._lock:
            self._handle.flush()
            position = self._handle.tell()
            if size < os.fstat(self._handle.fileno()).st_size:
                self._handle.truncate(size)
            if position > size:
                self._handle.seek(size)
        return self

    def force(self, metadata):
        self._check()
        self._handle.flush()
        try:
            os.fsync(self._handle.fileno())
        except OSError as error:
            raise java_io.IOException(str(error)) from error

    def transferTo(self, position, count, target):
        self._check_read()
        position, count = int(position), int(count)
        with self._lock:
            saved = self._handle.tell()
            self._handle.seek(position)
            data = self._handle.read(count)
            self._handle.seek(saved)
        if not data:
            return 0
        return target.write(java_nio.ByteBuffer.wrap(bytearray(data)))

    def transferFrom(self, source, position, count):
        self._check_write()
        position, count = int(position), int(count)
        buffer = java_nio.ByteBuffer.allocate(min(count, 65536) if count > 0 else 0)
        total = 0
        while total < count:
            buffer.clear()
            buffer.limit(min(buffer.capacity(), count - total))
            read = source.read(buffer)
            if read <= 0:
                break
            buffer.flip()
            total += self.write(buffer, position + total)
        return total

    def map(self, mode, position, size):
        self._check()
        position, size = int(position), int(size)
        if mode is not MapMode.READ_ONLY and not self._writable:
            raise NonWritableChannelException()
        if not self._readable:
            raise NonReadableChannelException()
        with self._lock:
            saved = self._handle.tell()
            self._handle.seek(position)
            data = bytearray(self._handle.read(size))
            self._handle.seek(saved)
        if len(data) < size:
            data.extend(b'\x00' * (size - len(data)))
        buffer = java_nio.ByteBuffer.wrap(data)
        return buffer.asReadOnlyBuffer() if mode is MapMode.READ_ONLY else buffer

    def lock(self, position=0, size=0x7fffffffffffffff, shared=False):
        return self._acquire(position, size, shared, True)

    def tryLock(self, position=0, size=0x7fffffffffffffff, shared=False):
        return self._acquire(position, size, shared, False)

    def _acquire(self, position, size, shared, blocking):
        import fcntl
        self._check()
        if shared and not self._readable:
            raise NonReadableChannelException()
        if not shared and not self._writable:
            raise NonWritableChannelException()
        with self._lock:
            for existing in self._locks:
                if existing.overlaps(position, size):
                    raise OverlappingFileLockException()
            operation = (fcntl.LOCK_SH if shared else fcntl.LOCK_EX) | (0 if blocking else fcntl.LOCK_NB)
            try:
                fcntl.lockf(self._handle.fileno(), operation, int(size) if int(size) < 0x7fffffffffffffff else 0, int(position))
            except BlockingIOError:
                return None
            except OSError as error:
                if not blocking and error.errno in (errno.EAGAIN, errno.EACCES):
                    return None
                raise java_io.IOException(str(error)) from error
            lock = FileLock(self, position, size, shared)
            self._locks.append(lock)
            return lock

    def _release(self, lock):
        import fcntl
        with self._lock:
            if lock in self._locks:
                self._locks.remove(lock)
            try:
                fcntl.lockf(self._handle.fileno(), fcntl.LOCK_UN, lock.size() if lock.size() < 0x7fffffffffffffff else 0, lock.position())
            except OSError:
                pass

    def implCloseChannel(self):
        for lock in list(self._locks):
            lock._valid = False
        self._locks = []
        if self._owns:
            self._handle.close()
        if self._delete is not None:
            try:
                os.remove(self._delete._path)
            except OSError:
                pass


def _require_blocking(channel):
    from onegram.emulation.java_nio_channels import IllegalBlockingModeException, SelectableChannel
    if isinstance(channel, SelectableChannel) and not channel.isBlocking():
        raise IllegalBlockingModeException()


class _ChannelInputStream(java_io.InputStream):
    def __init__(self, channel):
        self._channel = channel

    def read(self, *arguments):
        _require_blocking(self._channel)
        if not arguments:
            buffer = java_nio.ByteBuffer.allocate(1)
            while True:
                count = self._channel.read(buffer)
                if count == -1:
                    return -1
                if count > 0:
                    return buffer.get(0) & 0xff
        buffer, offset, length = java_io._arguments_buffer(arguments)
        offset, length = java_io._check_range(buffer, offset, length)
        if length == 0:
            return 0
        target = java_nio.ByteBuffer.allocate(length)
        count = self._channel.read(target)
        if count <= 0:
            return count
        target.flip()
        java_io.store_bytes(buffer, offset, java_nio.take_bytes(target, count))
        return count

    def available(self):
        if isinstance(self._channel, SeekableByteChannel):
            return max(0, min(2147483647, self._channel.size() - self._channel.position()))
        return 0

    def close(self):
        self._channel.close()


class _ChannelOutputStream(java_io.OutputStream):
    def __init__(self, channel):
        self._channel = channel

    def write(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], int):
            data = bytes((arguments[0] & 0xff,))
        else:
            buffer, offset, length = java_io._arguments_buffer(arguments)
            offset, length = java_io._check_range(buffer, offset, length)
            data = java_io.read_bytes(buffer, offset, length)
        self.write_python(data)

    def write_python(self, data):
        _require_blocking(self._channel)
        buffer = java_nio.ByteBuffer.wrap(bytearray(data))
        while buffer.hasRemaining():
            self._channel.write(buffer)

    def close(self):
        self._channel.close()


class _StreamChannel(ByteChannel):
    def __init__(self, input_stream=None, output_stream=None):
        self._input = input_stream
        self._output = output_stream
        self._open = True

    def read(self, destination):
        if not self._open:
            raise ClosedChannelException()
        data = self._input.read_python(destination.remaining()) if hasattr(self._input, 'read_python') else bytes(self._input.readNBytes(destination.remaining()))
        if not data:
            return -1 if destination.remaining() > 0 else 0
        java_nio.put_bytes(destination, data)
        return len(data)

    def write(self, source):
        if not self._open:
            raise ClosedChannelException()
        data = java_nio.take_bytes(source, source.remaining())
        java_io._write_bytes(self._output, data)
        return len(data)

    def isOpen(self):
        return self._open

    def close(self):
        if self._open:
            self._open = False
            (self._input or self._output).close()


@java_class('java.nio.channels.Channels')
class Channels(JavaObject):
    @staticmethod
    def newInputStream(channel):
        return _ChannelInputStream(channel)

    @staticmethod
    def newOutputStream(channel):
        return _ChannelOutputStream(channel)

    @staticmethod
    def newChannel(stream):
        if isinstance(stream, java_io.InputStream):
            return _StreamChannel(input_stream=stream)
        return _StreamChannel(output_stream=stream)

    @staticmethod
    def newReader(channel, charset, *extra):
        return java_io.InputStreamReader(_ChannelInputStream(channel), charset)

    @staticmethod
    def newWriter(channel, charset, *extra):
        return java_io.OutputStreamWriter(_ChannelOutputStream(channel), charset)


def _visit_options(options):
    flat = []
    for option in options:
        if isinstance(option, (list, tuple, set)) or jcollections.is_collection(option):
            flat.extend(list(option))
        else:
            flat.append(option)
    return flat


def _copy_options(options):
    flat = _visit_options(options)
    return (StandardCopyOption.REPLACE_EXISTING in flat, StandardCopyOption.COPY_ATTRIBUTES in flat, StandardCopyOption.ATOMIC_MOVE in flat,
            LinkOption.NOFOLLOW_LINKS in flat)


def _exists(path, follow=True):
    try:
        os.stat(path._path, follow_symlinks=follow)
        return True
    except OSError:
        return False


@java_class('java.nio.file.Files')
class Files(JavaObject):
    @staticmethod
    def newInputStream(path, *options):
        path = _path(path)
        handle, read, write, append, delete = _open(path, _visit_options(options), True)
        stream = java_io.FileInputStream.__new__(java_io.FileInputStream)
        stream._bind(handle)
        stream._path = path._path
        stream._descriptor = None
        return stream

    @staticmethod
    def newOutputStream(path, *options):
        path = _path(path)
        flat = _visit_options(options)
        if not flat:
            flat = [StandardOpenOption.CREATE, StandardOpenOption.TRUNCATE_EXISTING, StandardOpenOption.WRITE]
        elif StandardOpenOption.WRITE not in flat and StandardOpenOption.APPEND not in flat:
            flat.append(StandardOpenOption.WRITE)
        handle, read, write, append, delete = _open(path, flat, False)
        stream = java_io.FileOutputStream.__new__(java_io.FileOutputStream)
        stream._bind(handle)
        stream._path = path._path
        stream._descriptor = None
        return stream

    @staticmethod
    def newByteChannel(path, *options):
        flat = _visit_options(options)
        return FileChannel.open(path, *flat)

    @staticmethod
    def newBufferedReader(path, charset=None):
        return java_io.BufferedReader(java_io.InputStreamReader(Files.newInputStream(path), charset))

    @staticmethod
    def newBufferedWriter(path, *arguments):
        charset = None
        options = []
        for argument in arguments:
            if isinstance(argument, (OpenOption,)) or (isinstance(argument, (list, tuple)) and argument and isinstance(argument[0], OpenOption)):
                options.append(argument)
            else:
                charset = argument
        return java_io.BufferedWriter(java_io.OutputStreamWriter(Files.newOutputStream(path, *options), charset))

    @staticmethod
    def newDirectoryStream(directory, *arguments):
        directory = _path(directory)
        if not os.path.isdir(directory._path):
            if not os.path.exists(directory._path):
                raise NoSuchFileException(directory._path, None, None)
            raise NotDirectoryException(directory._path, None, None)
        accept = None
        if arguments:
            selector = arguments[0]
            if isinstance(selector, str):
                matcher = FileSystems.getDefault().getPathMatcher('glob:' + selector)
                accept = lambda entry: matcher.matches(entry.getFileName())
            else:
                accept = lambda entry: bool(selector.accept(entry) if hasattr(selector, 'accept') else selector(entry))
        return _DirectoryStream(directory, accept)

    @staticmethod
    def createFile(path, *attributes):
        path = _path(path)
        try:
            descriptor = os.open(path._path, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o666)
        except OSError as error:
            raise os_error(error, path) from error
        os.close(descriptor)
        return path

    @staticmethod
    def createDirectory(path, *attributes):
        path = _path(path)
        try:
            os.mkdir(path._path)
        except OSError as error:
            raise os_error(error, path) from error
        return path

    @staticmethod
    def createDirectories(path, *attributes):
        path = _path(path)
        if os.path.isdir(path._path):
            return path
        if os.path.exists(path._path):
            raise FileAlreadyExistsException(path._path, None, None)
        try:
            os.makedirs(path._path, exist_ok=True)
        except OSError as error:
            raise os_error(error, path) from error
        return path

    @staticmethod
    def createTempFile(*arguments):
        from onegram import paths
        if len(arguments) >= 3 and (isinstance(arguments[0], UnixPath) or isinstance(arguments[0], java_io.File)):
            directory, prefix, suffix = _path(arguments[0])._path, arguments[1], arguments[2]
        else:
            directory, prefix, suffix = paths.get('cache'), arguments[0], arguments[1]
        descriptor, name = tempfile.mkstemp(prefix=str(prefix or ''), suffix='.tmp' if suffix is None else str(suffix), dir=directory)
        os.close(descriptor)
        return UnixPath(name)

    @staticmethod
    def createTempDirectory(*arguments):
        from onegram import paths
        if arguments and (isinstance(arguments[0], UnixPath) or isinstance(arguments[0], java_io.File)):
            directory, prefix = _path(arguments[0])._path, arguments[1] if len(arguments) > 1 else None
        else:
            directory, prefix = paths.get('cache'), arguments[0] if arguments else None
        return UnixPath(tempfile.mkdtemp(prefix=str(prefix or ''), dir=directory))

    @staticmethod
    def createSymbolicLink(link, target, *attributes):
        link = _path(link)
        try:
            os.symlink(_path(target)._path, link._path)
        except OSError as error:
            raise os_error(error, link) from error
        return link

    @staticmethod
    def createLink(link, existing):
        link = _path(link)
        try:
            os.link(_path(existing)._path, link._path)
        except OSError as error:
            raise os_error(error, link) from error
        return link

    @staticmethod
    def readSymbolicLink(link):
        link = _path(link)
        try:
            return UnixPath(os.readlink(link._path))
        except OSError as error:
            if error.errno == errno.EINVAL:
                raise NotLinkException(link._path, None, None) from error
            raise os_error(error, link) from error

    @staticmethod
    def delete(path):
        path = _path(path)
        try:
            if os.path.isdir(path._path) and not os.path.islink(path._path):
                os.rmdir(path._path)
            else:
                os.remove(path._path)
        except OSError as error:
            if error.errno in (errno.ENOTEMPTY, errno.EEXIST) and os.path.isdir(path._path):
                raise DirectoryNotEmptyException(path._path, None, None) from error
            raise os_error(error, path) from error

    @staticmethod
    def deleteIfExists(path):
        path = _path(path)
        if not os.path.lexists(path._path):
            return False
        Files.delete(path)
        return True

    @staticmethod
    def copy(source, target, *options):
        if isinstance(source, java_io.InputStream):
            target = _path(target)
            replace = StandardCopyOption.REPLACE_EXISTING in _visit_options(options)
            if os.path.lexists(target._path):
                if not replace:
                    raise FileAlreadyExistsException(target._path, None, None)
                Files.delete(target)
            with open(target._path, 'wb') as handle:
                data = source.read_python()
                handle.write(data)
            return len(data)
        if isinstance(target, java_io.OutputStream):
            source = _path(source)
            try:
                with open(source._path, 'rb') as handle:
                    data = handle.read()
            except OSError as error:
                raise os_error(error, source) from error
            java_io._write_bytes(target, data)
            return len(data)
        source, target = _path(source), _path(target)
        replace, attributes, atomic, nofollow = _copy_options(options)
        if not _exists(source, not nofollow):
            raise NoSuchFileException(source._path, None, None)
        if os.path.lexists(target._path):
            if not replace:
                raise FileAlreadyExistsException(target._path, None, None)
            try:
                Files.delete(target)
            except DirectoryNotEmptyException:
                raise
        try:
            if os.path.isdir(source._path) and not (nofollow and os.path.islink(source._path)):
                os.mkdir(target._path)
                if attributes:
                    shutil.copystat(source._path, target._path)
            elif nofollow and os.path.islink(source._path):
                os.symlink(os.readlink(source._path), target._path)
            elif attributes:
                shutil.copy2(source._path, target._path)
            else:
                shutil.copyfile(source._path, target._path)
        except OSError as error:
            raise os_error(error, source, target) from error
        return target

    @staticmethod
    def move(source, target, *options):
        source, target = _path(source), _path(target)
        replace, attributes, atomic, nofollow = _copy_options(options)
        if not os.path.lexists(source._path):
            raise NoSuchFileException(source._path, None, None)
        if os.path.lexists(target._path) and not atomic:
            if not replace:
                raise FileAlreadyExistsException(target._path, None, None)
            Files.delete(target)
        try:
            os.rename(source._path, target._path)
        except OSError as error:
            if error.errno == errno.EXDEV:
                if atomic:
                    raise AtomicMoveNotSupportedException(source._path, target._path, 'Invalid cross-device link') from error
                try:
                    shutil.move(source._path, target._path)
                except OSError as nested:
                    raise os_error(nested, source, target) from nested
                return target
            raise os_error(error, source, target) from error
        return target

    @staticmethod
    def exists(path, *options):
        return _exists(_path(path), _follow(_visit_options(options)))

    @staticmethod
    def notExists(path, *options):
        path = _path(path)
        try:
            os.stat(path._path, follow_symlinks=_follow(_visit_options(options)))
            return False
        except FileNotFoundError:
            return True
        except OSError:
            return False

    @staticmethod
    def isDirectory(path, *options):
        try:
            return stat.S_ISDIR(os.stat(_path(path)._path, follow_symlinks=_follow(_visit_options(options))).st_mode)
        except OSError:
            return False

    @staticmethod
    def isRegularFile(path, *options):
        try:
            return stat.S_ISREG(os.stat(_path(path)._path, follow_symlinks=_follow(_visit_options(options))).st_mode)
        except OSError:
            return False

    @staticmethod
    def isSymbolicLink(path):
        return os.path.islink(_path(path)._path)

    @staticmethod
    def isHidden(path):
        name = _path(path).getFileName()
        return name is not None and str(name).startswith('.')

    @staticmethod
    def isReadable(path):
        return os.access(_path(path)._path, os.R_OK)

    @staticmethod
    def isWritable(path):
        return os.access(_path(path)._path, os.W_OK)

    @staticmethod
    def isExecutable(path):
        return os.access(_path(path)._path, os.X_OK)

    @staticmethod
    def isSameFile(first, second):
        first, second = _path(first), _path(second)
        if first.equals(second):
            return True
        left, right = _stat(first), _stat(second)
        return left.st_dev == right.st_dev and left.st_ino == right.st_ino

    @staticmethod
    def size(path):
        return _stat(_path(path)).st_size

    @staticmethod
    def getLastModifiedTime(path, *options):
        path = _path(path)
        return _Attributes(_stat(path, _visit_options(options)), path).lastModifiedTime()

    @staticmethod
    def setLastModifiedTime(path, time):
        path = _path(path)
        try:
            current = os.stat(path._path)
            os.utime(path._path, ns=(current.st_atime_ns, time._nanos))
        except OSError as error:
            raise os_error(error, path) from error
        return path

    @staticmethod
    def getPosixFilePermissions(path, *options):
        return _permissions(_stat(_path(path), _visit_options(options)).st_mode)

    @staticmethod
    def setPosixFilePermissions(path, permissions):
        path = _path(path)
        try:
            os.chmod(path._path, _mode(permissions))
        except OSError as error:
            raise os_error(error, path) from error
        return path

    @staticmethod
    def readAttributes(path, kind, *options):
        path = _path(path)
        attributes = _Attributes(_stat(path, _visit_options(options)), path)
        if isinstance(kind, str):
            view, _sep, names = kind.rpartition(':')
            result = jcollections.HashMap()
            wanted = None if names == '*' else set(names.split(','))
            values = {'lastModifiedTime': attributes.lastModifiedTime(), 'lastAccessTime': attributes.lastAccessTime(),
                      'creationTime': attributes.creationTime(), 'size': attributes.size(), 'isRegularFile': attributes.isRegularFile(),
                      'isDirectory': attributes.isDirectory(), 'isSymbolicLink': attributes.isSymbolicLink(), 'isOther': attributes.isOther(),
                      'fileKey': attributes.fileKey()}
            if view in ('posix', 'unix'):
                values.update({'permissions': attributes.permissions(), 'owner': attributes.owner(), 'group': attributes.group()})
            for key, value in values.items():
                if wanted is None or key in wanted:
                    result.put(key, value)
            return result
        return attributes

    @staticmethod
    def getAttribute(path, attribute, *options):
        name = str(attribute).rpartition(':')[2]
        return Files.readAttributes(path, str(attribute).rpartition(':')[0] + ':' + name if ':' in str(attribute) else 'basic:' + name,
                                    *options).get(name)

    @staticmethod
    def readAllBytes(path):
        path = _path(path)
        try:
            with open(path._path, 'rb') as handle:
                return java_io._byte_array(handle.read())
        except OSError as error:
            raise os_error(error, path) from error

    @staticmethod
    def readString(path, charset=None):
        path = _path(path)
        try:
            with open(path._path, 'rb') as handle:
                data = handle.read()
        except OSError as error:
            raise os_error(error, path) from error
        codec = java_io._codec(charset)
        try:
            return data.decode(codec)
        except UnicodeDecodeError as error:
            raise jvm.require_class('java.nio.charset.MalformedInputException')._python_class(error.end - error.start) from error

    @staticmethod
    def readAllLines(path, charset=None):
        reader = Files.newBufferedReader(path, charset)
        lines = jcollections.ArrayList()
        try:
            while True:
                line = reader.readLine()
                if line is None:
                    return lines
                lines.add(line)
        finally:
            reader.close()

    @staticmethod
    def lines(path, charset=None):
        reader = Files.newBufferedReader(path, charset)
        stream = reader.lines()
        return stream.onClose(reader.close) if hasattr(stream, 'onClose') else stream

    @staticmethod
    def write(path, data, *arguments):
        path = _path(path)
        if isinstance(data, (bytes, bytearray)) or (hasattr(type(data), '__javaclass__') and type(data).__javaclass__.isArray()):
            payload = java_io.read_bytes(data, 0, len(data))
            options = arguments
        else:
            charset = None
            options = []
            for argument in arguments:
                if isinstance(argument, OpenOption) or (isinstance(argument, (list, tuple)) and argument and isinstance(argument[0], OpenOption)):
                    options.append(argument)
                else:
                    charset = argument
            codec = java_io._codec(charset)
            separator = '\n'
            payload = b''.join((str(line) + separator).encode(codec) for line in list(data))
        stream = Files.newOutputStream(path, *options)
        try:
            stream.write_python(payload)
        finally:
            stream.close()
        return path

    @staticmethod
    def writeString(path, text, *arguments):
        charset = None
        options = []
        for argument in arguments:
            if isinstance(argument, OpenOption) or (isinstance(argument, (list, tuple)) and argument and isinstance(argument[0], OpenOption)):
                options.append(argument)
            else:
                charset = argument
        codec = java_io._codec(charset)
        stream = Files.newOutputStream(_path(path), *options)
        try:
            stream.write_python(java_io._compose(str(text)).encode(codec))
        finally:
            stream.close()
        return _path(path)

    @staticmethod
    def list(directory):
        from onegram import jstreams
        stream = Files.newDirectoryStream(directory)
        return jstreams.Stream.of_iterable(list(stream.iterator()))

    @staticmethod
    def walk(start, *arguments):
        from onegram import jstreams
        depth = 2147483647
        options = []
        for argument in arguments:
            if isinstance(argument, int) and not isinstance(argument, bool):
                depth = int(argument)
            else:
                options.append(argument)
        follow = FileVisitOption.FOLLOW_LINKS in _visit_options(options)
        start = _path(start)
        _stat(start)
        result = []

        def descend(path, level):
            result.append(path)
            if level >= depth:
                return
            if os.path.isdir(path._path) and (follow or not os.path.islink(path._path)):
                try:
                    names = sorted(os.listdir(path._path))
                except OSError as error:
                    raise jvm.require_class('java.io.UncheckedIOException')._python_class(os_error(error, path)) from error
                for name in names:
                    descend(path.resolve(name), level + 1)
        descend(start, 0)
        return jstreams.Stream.of_iterable(result)

    @staticmethod
    def find(start, depth, matcher, *options):
        return Files.walk(start, depth, *options).filter(lambda path: _call_matcher(matcher, path))

    @staticmethod
    def walkFileTree(start, *arguments):
        if len(arguments) == 1:
            options, depth, visitor = (), 2147483647, arguments[0]
        else:
            options, depth, visitor = arguments[0], int(arguments[1]), arguments[2]
        follow = FileVisitOption.FOLLOW_LINKS in _visit_options([options] if not isinstance(options, (list, tuple, set)) and options else options)
        start = _path(start)

        def visit(path, level):
            try:
                attributes = _Attributes(os.stat(path._path, follow_symlinks=follow), path)
            except OSError as error:
                return visitor.visitFileFailed(path, os_error(error, path))
            if not attributes.isDirectory() or level >= depth:
                return visitor.visitFile(path, attributes)
            result = visitor.preVisitDirectory(path, attributes)
            if result is FileVisitResult.TERMINATE:
                return result
            if result is FileVisitResult.SKIP_SUBTREE or result is FileVisitResult.SKIP_SIBLINGS:
                return FileVisitResult.CONTINUE if result is FileVisitResult.SKIP_SUBTREE else result
            failure = None
            try:
                names = sorted(os.listdir(path._path))
            except OSError as error:
                names = []
                failure = os_error(error, path)
            for name in names:
                child = visit(path.resolve(name), level + 1)
                if child is FileVisitResult.TERMINATE:
                    return child
                if child is FileVisitResult.SKIP_SIBLINGS:
                    break
            return visitor.postVisitDirectory(path, failure)
        visit(start, 0)
        return start

    @staticmethod
    def probeContentType(path):
        import mimetypes
        guess = mimetypes.guess_type(str(_path(path).getFileName() or ''))[0]
        return guess

    @staticmethod
    def getOwner(path, *options):
        return str(_stat(_path(path), _visit_options(options)).st_uid)

    @staticmethod
    def getFileStore(path):
        raise _exc('java.lang.UnsupportedOperationException', 'getFileStore')

    @staticmethod
    def mismatch(first, second):
        with open(_path(first)._path, 'rb') as left, open(_path(second)._path, 'rb') as right:
            left_data, right_data = left.read(), right.read()
        for index, (a, b) in enumerate(zip(left_data, right_data)):
            if a != b:
                return index
        return -1 if len(left_data) == len(right_data) else min(len(left_data), len(right_data))


def _call_matcher(matcher, path):
    test = getattr(matcher, 'test', None)
    if test is not None:
        return bool(test(path, _Attributes(os.lstat(path._path), path)))
    return bool(matcher(path, _Attributes(os.lstat(path._path), path)))

