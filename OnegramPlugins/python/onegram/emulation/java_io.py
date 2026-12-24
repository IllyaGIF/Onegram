import array
import codecs
import inspect
import io
import json
import os
import struct
import threading

from onegram import jvm
from onegram.jvm import JavaObject, java_class, java_interface


def _exc(name, message=None):
    cls = jvm.require_class(name)._python_class
    return cls(message) if message is not None else cls()


def _exception(name, message):
    return _exc(name, message)


@java_class('java.io.IOException')
class IOException(jvm.JavaException, OSError):
    java_name = 'java.io.IOException'


@java_class('java.io.FileNotFoundException')
class FileNotFoundException(IOException):
    java_name = 'java.io.FileNotFoundException'


@java_class('java.io.EOFException')
class EOFException(IOException):
    java_name = 'java.io.EOFException'


@java_class('java.io.UnsupportedEncodingException')
class UnsupportedEncodingException(IOException):
    java_name = 'java.io.UnsupportedEncodingException'


@java_class('java.io.InterruptedIOException')
class InterruptedIOException(IOException):
    java_name = 'java.io.InterruptedIOException'
    bytesTransferred = 0


@java_class('java.io.UTFDataFormatException')
class UTFDataFormatException(IOException):
    java_name = 'java.io.UTFDataFormatException'


@java_class('java.io.CharConversionException')
class CharConversionException(IOException):
    java_name = 'java.io.CharConversionException'


@java_class('java.io.SyncFailedException')
class SyncFailedException(IOException):
    java_name = 'java.io.SyncFailedException'


@java_class('java.io.ObjectStreamException')
class ObjectStreamException(IOException):
    java_name = 'java.io.ObjectStreamException'


@java_class('java.io.NotSerializableException')
class NotSerializableException(ObjectStreamException):
    java_name = 'java.io.NotSerializableException'


@java_class('java.io.InvalidClassException')
class InvalidClassException(ObjectStreamException):
    java_name = 'java.io.InvalidClassException'


@java_class('java.io.StreamCorruptedException')
class StreamCorruptedException(ObjectStreamException):
    java_name = 'java.io.StreamCorruptedException'


_RuntimeException = jvm.require_class('java.lang.RuntimeException')._python_class


@java_class('java.io.UncheckedIOException')
class UncheckedIOException(_RuntimeException):
    java_name = 'java.io.UncheckedIOException'

    def __init__(self, *arguments):
        if len(arguments) == 2:
            _RuntimeException.__init__(self, arguments[0])
            self.__cause__ = arguments[1]
            return
        cause = arguments[0] if arguments else None
        _RuntimeException.__init__(self, *(() if cause is None else (str(cause),)))
        self.__cause__ = cause

    def getCause(self):
        return self.__cause__


def _byte_array(data):
    return jvm.array_type('byte')(_signed_list(data))


def _signed_list(data):
    return [value - 256 if value > 127 else value for value in data]


def _check_range(buffer, offset, length):
    if buffer is None:
        raise _exc('java.lang.NullPointerException', 'buffer == null')
    offset = int(offset)
    length = int(length)
    if offset < 0 or length < 0 or offset + length > len(buffer):
        raise _exc('java.lang.IndexOutOfBoundsException', 'length=%d; regionStart=%d; regionLength=%d' % (len(buffer), offset, length))
    return offset, length


def read_bytes(buffer, offset, length):
    if isinstance(buffer, (bytes, bytearray, memoryview)):
        return bytes(buffer[offset:offset + length])
    if isinstance(buffer, str):
        return buffer[offset:offset + length].encode('latin-1', 'replace')
    if isinstance(buffer, jvm.JavaArray) and buffer.element.getName() == 'byte':
        return array.array('b', list.__getitem__(buffer, slice(offset, offset + length))).tobytes()
    return bytes(int(value) & 0xff for value in buffer[offset:offset + length])


def store_bytes(buffer, offset, data):
    if isinstance(buffer, bytearray):
        buffer[offset:offset + len(data)] = data
    elif isinstance(buffer, list):
        list.__setitem__(buffer, slice(offset, offset + len(data)), _signed_list(data))
    else:
        for index, value in enumerate(data):
            buffer[offset + index] = value - 256 if value > 127 else value


def _arguments_buffer(arguments):
    buffer = arguments[0]
    if len(arguments) == 1:
        return buffer, 0, (len(buffer) if buffer is not None else 0)
    return buffer, arguments[1], arguments[2]


def _chunk(stream, size):
    reader = getattr(stream, '_read_chunk', None)
    if reader is not None:
        return reader(size)
    buffer = jvm.array_type('byte')(size)
    count = stream.read(buffer, 0, size)
    if count < 0:
        return b''
    return read_bytes(buffer, 0, count) if count else None


def _write_bytes(stream, data):
    writer = getattr(stream, 'write_python', None)
    if writer is not None:
        writer(data)
    else:
        stream.write(_byte_array(data), 0, len(data))


@java_interface('java.io.Closeable')
class Closeable(jvm.require_class('java.lang.AutoCloseable')._python_class):
    def close(self):
        pass

    def __enter__(self):
        return self

    def __exit__(self, kind, value, traceback):
        self.close()
        return False


@java_interface('java.io.Flushable')
class Flushable(JavaObject):
    def flush(self):
        pass


@java_interface('java.io.Serializable')
class Serializable(JavaObject):
    pass


@java_interface('java.io.Externalizable')
class Externalizable(Serializable):
    pass


@java_interface('java.io.DataInput')
class DataInput(JavaObject):
    pass


@java_interface('java.io.DataOutput')
class DataOutput(JavaObject):
    pass


@java_interface('java.io.FileFilter')
class FileFilter(JavaObject):
    def accept(self, path):
        raise _exc('java.lang.AbstractMethodError', 'java.io.FileFilter.accept')


@java_interface('java.io.FilenameFilter')
class FilenameFilter(JavaObject):
    def accept(self, directory, name):
        raise _exc('java.lang.AbstractMethodError', 'java.io.FilenameFilter.accept')


@java_class('java.io.FileDescriptor')
class FileDescriptor(JavaObject):
    def __init__(self, descriptor=-1):
        self._descriptor = int(descriptor)

    def valid(self):
        if self._descriptor < 0:
            return False
        try:
            os.fstat(self._descriptor)
            return True
        except OSError:
            return False

    def sync(self):
        try:
            os.fsync(self._descriptor)
        except OSError as error:
            raise SyncFailedException(str(error)) from error

    def fileno(self):
        return self._descriptor


setattr(FileDescriptor, 'in', FileDescriptor(0))
FileDescriptor.out = FileDescriptor(1)
FileDescriptor.err = FileDescriptor(2)


@java_class('java.io.InputStream')
class InputStream(Closeable):
    def __init__(self, *arguments):
        pass

    def read(self, *arguments):
        if not arguments:
            raise _exc('java.lang.AbstractMethodError', 'java.io.InputStream.read()')
        buffer, offset, length = _arguments_buffer(arguments)
        offset, length = _check_range(buffer, offset, length)
        if length == 0:
            return 0
        first = self.read()
        if first == -1:
            return -1
        data = bytearray((first & 0xff,))
        while len(data) < length:
            try:
                value = self.read()
            except IOException:
                break
            if value == -1:
                break
            data.append(value & 0xff)
        store_bytes(buffer, offset, data)
        return len(data)

    def readAllBytes(self):
        return _byte_array(self.read_python())

    def read_python(self, limit=None):
        chunks = []
        total = 0
        while limit is None or total < limit:
            size = 8192 if limit is None else min(8192, limit - total)
            chunk = _chunk(self, size)
            if chunk is None:
                continue
            if not chunk:
                break
            chunks.append(chunk)
            total += len(chunk)
        return b''.join(chunks)

    def readNBytes(self, *arguments):
        if len(arguments) == 1:
            count = int(arguments[0])
            if count < 0:
                raise _exc('java.lang.IllegalArgumentException', 'len < 0')
            return _byte_array(self.read_python(count))
        buffer, offset, length = arguments
        offset, length = _check_range(buffer, offset, length)
        total = 0
        while total < length:
            count = self.read(buffer, offset + total, length - total)
            if count < 0:
                break
            total += count
        return total

    def skip(self, count):
        count = int(count)
        if count <= 0:
            return 0
        remaining = count
        size = min(2048, remaining)
        buffer = jvm.array_type('byte')(size)
        while remaining > 0:
            read = self.read(buffer, 0, min(size, remaining))
            if read < 0:
                break
            remaining -= read
        return count - remaining

    def skipNBytes(self, count):
        count = int(count)
        while count > 0:
            skipped = self.skip(count)
            if skipped > 0:
                count -= skipped
            elif skipped == 0:
                if self.read() == -1:
                    raise EOFException()
                count -= 1
            else:
                raise IOException('Unable to skip exactly')

    def available(self):
        return 0

    def close(self):
        pass

    def mark(self, limit):
        pass

    def reset(self):
        raise IOException('mark/reset not supported')

    def markSupported(self):
        return False

    def transferTo(self, output):
        if output is None:
            raise _exc('java.lang.NullPointerException', 'out')
        total = 0
        buffer = jvm.array_type('byte')(8192)
        while True:
            count = self.read(buffer, 0, 8192)
            if count < 0:
                return total
            output.write(buffer, 0, count)
            total += count

    @staticmethod
    def nullInputStream():
        return _NullInputStream()


class _NullInputStream(InputStream):
    def __init__(self):
        self._closed = False

    def _check(self):
        if self._closed:
            raise IOException('Stream closed')

    def read(self, *arguments):
        self._check()
        if arguments:
            buffer, offset, length = _arguments_buffer(arguments)
            _check_range(buffer, offset, length)
            return 0 if int(length) == 0 else -1
        return -1

    def available(self):
        self._check()
        return 0

    def close(self):
        self._closed = True


@java_class('java.io.OutputStream')
class OutputStream(Closeable, Flushable):
    def __init__(self, *arguments):
        pass

    def write(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], int):
            raise _exc('java.lang.AbstractMethodError', 'java.io.OutputStream.write(int)')
        buffer, offset, length = _arguments_buffer(arguments)
        offset, length = _check_range(buffer, offset, length)
        for value in read_bytes(buffer, offset, length):
            self.write(value)

    def flush(self):
        pass

    def close(self):
        pass

    @staticmethod
    def nullOutputStream():
        return _NullOutputStream()


class _NullOutputStream(OutputStream):
    def __init__(self):
        self._closed = False

    def write(self, *arguments):
        if self._closed:
            raise IOException('Stream closed')
        if len(arguments) > 1 or not isinstance(arguments[0], int):
            buffer, offset, length = _arguments_buffer(arguments)
            _check_range(buffer, offset, length)

    def close(self):
        self._closed = True


class _HandleInput(InputStream):
    def _bind(self, handle):
        self._handle = handle
        self._closed = False

    def _check(self):
        if self._closed:
            raise IOException('Stream Closed')

    def read(self, *arguments):
        self._check()
        if not arguments:
            data = self._handle.read(1)
            return data[0] if data else -1
        buffer, offset, length = _arguments_buffer(arguments)
        offset, length = _check_range(buffer, offset, length)
        if length == 0:
            return 0
        data = self._handle.read(length)
        if not data:
            return -1
        store_bytes(buffer, offset, data)
        return len(data)

    def _read_chunk(self, size):
        self._check()
        return self._handle.read(size)

    def read_python(self, limit=None):
        self._check()
        return self._handle.read() if limit is None else self._handle.read(limit)

    def skip(self, count):
        self._check()
        count = int(count)
        if count <= 0:
            return 0
        try:
            position = self._handle.tell()
            end = self._handle.seek(0, io.SEEK_END)
            target = min(end, position + count)
            self._handle.seek(target)
            return target - position
        except (OSError, io.UnsupportedOperation):
            return len(self._handle.read(count))

    def available(self):
        self._check()
        try:
            position = self._handle.tell()
            end = self._handle.seek(0, io.SEEK_END)
            self._handle.seek(position)
            return max(0, min(end - position, 2147483647))
        except (OSError, io.UnsupportedOperation):
            return 0

    def close(self):
        if not self._closed:
            self._closed = True
            self._handle.close()


class _HandleOutput(OutputStream):
    def _bind(self, handle):
        self._handle = handle
        self._closed = False

    def write(self, *arguments):
        if self._closed:
            raise IOException('Stream Closed')
        if len(arguments) == 1 and isinstance(arguments[0], int):
            self._handle.write(bytes((arguments[0] & 0xff,)))
            return
        buffer, offset, length = _arguments_buffer(arguments)
        offset, length = _check_range(buffer, offset, length)
        self._handle.write(read_bytes(buffer, offset, length))

    def write_python(self, data):
        if self._closed:
            raise IOException('Stream Closed')
        self._handle.write(bytes(data))

    def flush(self):
        if not self._closed:
            self._handle.flush()

    def close(self):
        if not self._closed:
            self._closed = True
            self._handle.close()


def _path_of(target):
    if isinstance(target, str):
        return target
    if hasattr(target, 'getPath'):
        return target.getPath()
    return os.fspath(target)


def _open_file(path, mode):
    try:
        return open(path, mode)
    except FileNotFoundError as error:
        raise FileNotFoundException('%s: open failed: ENOENT (No such file or directory)' % path) from error
    except IsADirectoryError as error:
        raise FileNotFoundException('%s: open failed: EISDIR (Is a directory)' % path) from error
    except PermissionError as error:
        raise FileNotFoundException('%s: open failed: EACCES (Permission denied)' % path) from error
    except OSError as error:
        raise FileNotFoundException('%s: open failed: %s' % (path, error)) from error


@java_class('java.io.FileInputStream')
class FileInputStream(_HandleInput):
    def __init__(self, source):
        if source is None:
            raise _exc('java.lang.NullPointerException', 'file == null')
        if isinstance(source, FileDescriptor):
            self._bind(os.fdopen(os.dup(source.fileno()), 'rb'))
            self._path = None
            self._descriptor = source
            return
        self._path = _path_of(source)
        self._bind(_open_file(self._path, 'rb'))
        self._descriptor = None

    def getFD(self):
        if self._descriptor is None:
            self._descriptor = FileDescriptor(self._handle.fileno())
        return self._descriptor

    def getChannel(self):
        from onegram.emulation import java_nio_file
        return java_nio_file.FileChannel.from_handle(self._handle, True, False)


@java_class('java.io.FileOutputStream')
class FileOutputStream(_HandleOutput):
    def __init__(self, target, append=False):
        if target is None:
            raise _exc('java.lang.NullPointerException', 'file == null')
        if isinstance(target, FileDescriptor):
            self._bind(os.fdopen(os.dup(target.fileno()), 'wb'))
            self._path = None
            self._descriptor = target
            return
        self._path = _path_of(target)
        self._bind(_open_file(self._path, 'ab' if append else 'wb'))
        self._descriptor = None

    def getFD(self):
        if self._descriptor is None:
            self._descriptor = FileDescriptor(self._handle.fileno())
        return self._descriptor

    def getChannel(self):
        from onegram.emulation import java_nio_file
        return java_nio_file.FileChannel.from_handle(self._handle, False, True)


@java_class('java.io.ByteArrayInputStream')
class ByteArrayInputStream(InputStream):
    def __init__(self, data, offset=0, length=None):
        if data is None:
            raise _exc('java.lang.NullPointerException')
        self.buf = data
        self._data = read_bytes(data, 0, len(data))
        offset = int(offset)
        self.pos = offset
        self.count = len(self._data) if length is None else min(offset + int(length), len(self._data))
        self.mark_position = offset

    def read(self, *arguments):
        if not arguments:
            if self.pos < self.count:
                value = self._data[self.pos]
                self.pos += 1
                return value
            return -1
        buffer, offset, length = _arguments_buffer(arguments)
        offset, length = _check_range(buffer, offset, length)
        if self.pos >= self.count:
            return -1
        length = min(length, self.count - self.pos)
        if length <= 0:
            return 0
        store_bytes(buffer, offset, self._data[self.pos:self.pos + length])
        self.pos += length
        return length

    def _read_chunk(self, size):
        data = self._data[self.pos:min(self.count, self.pos + size)]
        self.pos += len(data)
        return data

    def read_python(self, limit=None):
        end = self.count if limit is None else min(self.count, self.pos + limit)
        data = self._data[self.pos:end]
        self.pos = end
        return data

    def skip(self, count):
        skipped = max(0, min(int(count), self.count - self.pos))
        self.pos += skipped
        return skipped

    def available(self):
        return self.count - self.pos

    def markSupported(self):
        return True

    def mark(self, limit):
        self.mark_position = self.pos

    def reset(self):
        self.pos = self.mark_position

    def close(self):
        pass


@java_class('java.io.ByteArrayOutputStream')
class ByteArrayOutputStream(OutputStream):
    def __init__(self, size=32):
        if int(size) < 0:
            raise _exc('java.lang.IllegalArgumentException', 'Negative initial size: %d' % int(size))
        self._data = bytearray()

    @property
    def count(self):
        return len(self._data)

    def write(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], int):
            self._data.append(arguments[0] & 0xff)
            return
        buffer, offset, length = _arguments_buffer(arguments)
        offset, length = _check_range(buffer, offset, length)
        self._data.extend(read_bytes(buffer, offset, length))

    def write_python(self, data):
        self._data.extend(data)

    def writeBytes(self, data):
        self.write(data, 0, len(data))

    def writeTo(self, output):
        _write_bytes(output, bytes(self._data))

    def reset(self):
        del self._data[:]

    def toByteArray(self):
        return _byte_array(self._data)

    def python_bytes(self):
        return bytes(self._data)

    def size(self):
        return len(self._data)

    def toString(self, *arguments):
        encoding = _codec(arguments[0]) if arguments and not isinstance(arguments[0], int) else 'utf-8'
        return bytes(self._data).decode(encoding, 'replace')

    def close(self):
        pass


@java_class('java.io.FilterInputStream')
class FilterInputStream(InputStream):
    def __init__(self, stream):
        self.__dict__['in'] = stream

    def _source(self):
        return self.__dict__['in']

    def read(self, *arguments):
        if not arguments:
            return self._source().read()
        buffer, offset, length = _arguments_buffer(arguments)
        return self._source().read(buffer, offset, length)

    def skip(self, count):
        return self._source().skip(count)

    def available(self):
        return self._source().available()

    def close(self):
        self._source().close()

    def mark(self, limit):
        self._source().mark(limit)

    def reset(self):
        self._source().reset()

    def markSupported(self):
        return self._source().markSupported()


@java_class('java.io.FilterOutputStream')
class FilterOutputStream(OutputStream):
    def __init__(self, stream):
        self.out = stream
        self._closed = False

    def write(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], int):
            self.out.write(arguments[0])
            return
        buffer, offset, length = _arguments_buffer(arguments)
        offset, length = _check_range(buffer, offset, length)
        for value in read_bytes(buffer, offset, length):
            self.write(value)

    def flush(self):
        self.out.flush()

    def close(self):
        if self._closed:
            return
        self._closed = True
        failure = None
        try:
            self.flush()
        except Exception as error:
            failure = error
        self.out.close()
        if failure is not None:
            raise failure


@java_class('java.io.BufferedInputStream')
class BufferedInputStream(FilterInputStream):
    def __init__(self, stream, size=8192):
        size = int(size)
        if size <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'Buffer size <= 0')
        FilterInputStream.__init__(self, stream)
        self._size = size
        self.buf = bytearray()
        self.pos = 0
        self.markpos = -1
        self.marklimit = 0
        self._closed = False

    def _check(self):
        if self._closed or self.__dict__['in'] is None:
            raise IOException('Stream closed')

    def _fill(self):
        if self.markpos < 0:
            self.buf = bytearray()
            self.pos = 0
        elif len(self.buf) - self.markpos >= self.marklimit:
            self.markpos = -1
            self.buf = bytearray()
            self.pos = 0
        elif self.markpos > 0:
            del self.buf[:self.markpos]
            self.pos -= self.markpos
            self.markpos = 0
        chunk = _chunk(self._source(), self._size)
        if chunk:
            self.buf.extend(chunk)
        return chunk

    def _read_chunk(self, size):
        self._check()
        if self.pos >= len(self.buf):
            if self.markpos < 0:
                return _chunk(self._source(), size)
            chunk = self._fill()
            if not chunk:
                return chunk
        data = bytes(self.buf[self.pos:self.pos + size])
        self.pos += len(data)
        return data

    def read(self, *arguments):
        self._check()
        if not arguments:
            while self.pos >= len(self.buf):
                chunk = self._fill()
                if chunk is None:
                    continue
                if not chunk:
                    return -1
            value = self.buf[self.pos]
            self.pos += 1
            return value
        buffer, offset, length = _arguments_buffer(arguments)
        offset, length = _check_range(buffer, offset, length)
        if length == 0:
            return 0
        total = 0
        while total < length:
            if self.pos >= len(self.buf):
                if total > 0 and self._source().available() <= 0:
                    break
                if self.markpos < 0 and length - total >= self._size:
                    count = self._source().read(buffer, offset + total, length - total)
                    if count < 0:
                        break
                    total += count
                    continue
                chunk = self._fill()
                if chunk is None:
                    continue
                if not chunk:
                    break
            take = min(length - total, len(self.buf) - self.pos)
            store_bytes(buffer, offset + total, bytes(self.buf[self.pos:self.pos + take]))
            self.pos += take
            total += take
        return total if total > 0 else -1

    def skip(self, count):
        self._check()
        count = int(count)
        if count <= 0:
            return 0
        available = len(self.buf) - self.pos
        if available <= 0:
            if self.markpos < 0:
                return self._source().skip(count)
            if not self._fill():
                return 0
            available = len(self.buf) - self.pos
        skipped = min(available, count)
        self.pos += skipped
        return skipped

    def available(self):
        self._check()
        return min(2147483647, (len(self.buf) - self.pos) + self._source().available())

    def mark(self, limit):
        self.marklimit = int(limit)
        self.markpos = self.pos

    def reset(self):
        self._check()
        if self.markpos < 0:
            raise IOException('Resetting to invalid mark')
        self.pos = self.markpos

    def markSupported(self):
        return True

    def close(self):
        if self._closed:
            return
        self._closed = True
        source = self.__dict__['in']
        self.__dict__['in'] = None
        self.buf = bytearray()
        if source is not None:
            source.close()


@java_class('java.io.BufferedOutputStream')
class BufferedOutputStream(FilterOutputStream):
    def __init__(self, stream, size=8192):
        size = int(size)
        if size <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'Buffer size <= 0')
        FilterOutputStream.__init__(self, stream)
        self._size = size
        self.buf = bytearray()

    @property
    def count(self):
        return len(self.buf)

    def _flush_buffer(self):
        if self.buf:
            data = bytes(self.buf)
            self.buf = bytearray()
            _write_bytes(self.out, data)

    def write(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], int):
            if len(self.buf) >= self._size:
                self._flush_buffer()
            self.buf.append(arguments[0] & 0xff)
            return
        buffer, offset, length = _arguments_buffer(arguments)
        offset, length = _check_range(buffer, offset, length)
        if length >= self._size:
            self._flush_buffer()
            self.out.write(buffer, offset, length)
            return
        if length > self._size - len(self.buf):
            self._flush_buffer()
        self.buf.extend(read_bytes(buffer, offset, length))

    def write_python(self, data):
        if len(data) >= self._size:
            self._flush_buffer()
            _write_bytes(self.out, data)
            return
        if len(data) > self._size - len(self.buf):
            self._flush_buffer()
        self.buf.extend(data)

    def flush(self):
        self._flush_buffer()
        self.out.flush()


def _utf16_units(text):
    from onegram.emulation.java_lang_core import utf16
    return utf16(text)


def _compose(units):
    from onegram.emulation.java_lang_core import compose
    return compose(units)


def encode_modified_utf8(text):
    result = bytearray()
    for unit in _utf16_units(text):
        code = ord(unit)
        if 0x0001 <= code <= 0x007f:
            result.append(code)
        elif code <= 0x07ff:
            result.append(0xc0 | (code >> 6))
            result.append(0x80 | (code & 0x3f))
        else:
            result.append(0xe0 | (code >> 12))
            result.append(0x80 | ((code >> 6) & 0x3f))
            result.append(0x80 | (code & 0x3f))
    return bytes(result)


def decode_modified_utf8(data):
    units = []
    index = 0
    length = len(data)
    while index < length:
        first = data[index]
        if first < 0x80:
            units.append(chr(first))
            index += 1
        elif first >> 5 == 0x6:
            if index + 1 >= length or data[index + 1] & 0xc0 != 0x80:
                raise UTFDataFormatException('malformed input around byte %d' % index)
            units.append(chr(((first & 0x1f) << 6) | (data[index + 1] & 0x3f)))
            index += 2
        elif first >> 4 == 0xe:
            if index + 2 >= length or data[index + 1] & 0xc0 != 0x80 or data[index + 2] & 0xc0 != 0x80:
                raise UTFDataFormatException('malformed input around byte %d' % index)
            units.append(chr(((first & 0x0f) << 12) | ((data[index + 1] & 0x3f) << 6) | (data[index + 2] & 0x3f)))
            index += 3
        else:
            raise UTFDataFormatException('malformed input around byte %d' % index)
    return _compose(''.join(units))


class _DataReading(object):
    def _exact(self, count):
        raise NotImplementedError

    def readBoolean(self):
        return self._exact(1)[0] != 0

    def readByte(self):
        return struct.unpack('>b', self._exact(1))[0]

    def readUnsignedByte(self):
        return self._exact(1)[0]

    def readShort(self):
        return struct.unpack('>h', self._exact(2))[0]

    def readUnsignedShort(self):
        return struct.unpack('>H', self._exact(2))[0]

    def readChar(self):
        return chr(struct.unpack('>H', self._exact(2))[0])

    def readInt(self):
        return struct.unpack('>i', self._exact(4))[0]

    def readLong(self):
        return struct.unpack('>q', self._exact(8))[0]

    def readFloat(self):
        from onegram.emulation.java_lang_core import Float32
        return Float32(struct.unpack('>f', self._exact(4))[0])

    def readDouble(self):
        return struct.unpack('>d', self._exact(8))[0]

    def readUTF(self):
        length = self.readUnsignedShort()
        return decode_modified_utf8(self._exact(length))


class _DataWriting(object):
    def _emit(self, data):
        raise NotImplementedError

    def writeBoolean(self, value):
        self._emit(b'\x01' if value else b'\x00')

    def writeByte(self, value):
        self._emit(bytes((int(value) & 0xff,)))

    def writeShort(self, value):
        self._emit(struct.pack('>H', int(value) & 0xffff))

    def writeChar(self, value):
        self._emit(struct.pack('>H', (ord(value) if isinstance(value, str) else int(value)) & 0xffff))

    def writeInt(self, value):
        self._emit(struct.pack('>I', int(value) & 0xffffffff))

    def writeLong(self, value):
        self._emit(struct.pack('>Q', int(value) & 0xffffffffffffffff))

    def writeFloat(self, value):
        self._emit(struct.pack('>f', float(value)))

    def writeDouble(self, value):
        self._emit(struct.pack('>d', float(value)))

    def writeBytes(self, text):
        self._emit(bytes(ord(character) & 0xff for character in _utf16_units(str(text))))

    def writeChars(self, text):
        self._emit(b''.join(struct.pack('>H', ord(unit)) for unit in _utf16_units(str(text))))

    def writeUTF(self, text):
        data = encode_modified_utf8(str(text))
        if len(data) > 65535:
            raise UTFDataFormatException('encoded string too long: %d bytes' % len(data))
        self._emit(struct.pack('>H', len(data)) + data)


@java_class('java.io.DataInputStream')
class DataInputStream(FilterInputStream, _DataReading, DataInput):
    def __init__(self, stream):
        FilterInputStream.__init__(self, stream)

    def _exact(self, count):
        data = bytearray()
        while len(data) < count:
            chunk = _chunk(self._source(), count - len(data))
            if chunk is None:
                continue
            if not chunk:
                raise EOFException()
            data.extend(chunk)
        return bytes(data)

    def readFully(self, buffer, offset=0, length=None):
        if length is None:
            length = len(buffer)
        offset, length = _check_range(buffer, offset, length)
        total = 0
        while total < length:
            count = self._source().read(buffer, offset + total, length - total)
            if count < 0:
                raise EOFException()
            total += count

    def skipBytes(self, count):
        total = 0
        count = int(count)
        while total < count:
            skipped = self._source().skip(count - total)
            if skipped <= 0:
                break
            total += skipped
        return total

    def readLine(self):
        result = []
        while True:
            value = self._source().read()
            if value == -1:
                return ''.join(result) if result else None
            if value == 0x0a:
                return ''.join(result)
            if value == 0x0d:
                following = self._source().read()
                if following != 0x0a and following != -1:
                    if not isinstance(self._source(), PushbackInputStream):
                        self.__dict__['in'] = PushbackInputStream(self._source())
                    self._source().unread(following)
                return ''.join(result)
            result.append(chr(value))


@java_class('java.io.DataOutputStream')
class DataOutputStream(FilterOutputStream, _DataWriting, DataOutput):
    def __init__(self, stream):
        FilterOutputStream.__init__(self, stream)
        self.written = 0

    def _count(self, amount):
        self.written = min(2147483647, self.written + amount)

    def _emit(self, data):
        _write_bytes(self.out, data)
        self._count(len(data))

    def write(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], int):
            self.out.write(arguments[0])
            self._count(1)
            return
        buffer, offset, length = _arguments_buffer(arguments)
        offset, length = _check_range(buffer, offset, length)
        self.out.write(buffer, offset, length)
        self._count(length)

    def flush(self):
        self.out.flush()

    def size(self):
        return self.written


@java_class('java.io.PushbackInputStream')
class PushbackInputStream(FilterInputStream):
    def __init__(self, stream, size=1):
        size = int(size)
        if size <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'size <= 0')
        FilterInputStream.__init__(self, stream)
        self._size = size
        self._pushed = bytearray()
        self._closed = False

    def _check(self):
        if self._closed:
            raise IOException('Stream closed')

    def read(self, *arguments):
        self._check()
        if not arguments:
            if self._pushed:
                return self._pushed.pop(0)
            return self._source().read()
        buffer, offset, length = _arguments_buffer(arguments)
        offset, length = _check_range(buffer, offset, length)
        if length == 0:
            return 0
        taken = bytes(self._pushed[:length])
        del self._pushed[:length]
        store_bytes(buffer, offset, taken)
        total = len(taken)
        if total < length:
            count = self._source().read(buffer, offset + total, length - total)
            if count == -1:
                return total if total else -1
            total += count
        return total

    def unread(self, *arguments):
        self._check()
        if len(arguments) == 1 and isinstance(arguments[0], int):
            if len(self._pushed) >= self._size:
                raise IOException('Push back buffer is full')
            self._pushed.insert(0, arguments[0] & 0xff)
            return
        buffer, offset, length = _arguments_buffer(arguments)
        offset, length = _check_range(buffer, offset, length)
        if length > self._size - len(self._pushed):
            raise IOException('Push back buffer is full')
        self._pushed[0:0] = read_bytes(buffer, offset, length)

    def available(self):
        self._check()
        return min(2147483647, len(self._pushed) + self._source().available())

    def skip(self, count):
        self._check()
        count = int(count)
        if count <= 0:
            return 0
        taken = min(count, len(self._pushed))
        del self._pushed[:taken]
        if taken < count:
            taken += self._source().skip(count - taken)
        return taken

    def markSupported(self):
        return False

    def mark(self, limit):
        pass

    def reset(self):
        raise IOException('mark/reset not supported')

    def close(self):
        if self._closed:
            return
        self._closed = True
        self._pushed = bytearray()
        self._source().close()


@java_class('java.io.SequenceInputStream')
class SequenceInputStream(InputStream):
    def __init__(self, first, second=None):
        if second is not None:
            self._streams = [first, second]
        elif hasattr(first, 'hasMoreElements'):
            self._streams = []
            while first.hasMoreElements():
                self._streams.append(first.nextElement())
        else:
            self._streams = list(first)
        self._index = 0

    def _current(self):
        return self._streams[self._index] if self._index < len(self._streams) else None

    def _advance(self):
        current = self._current()
        if current is not None:
            current.close()
            self._index += 1

    def read(self, *arguments):
        while True:
            current = self._current()
            if current is None:
                if arguments:
                    buffer, offset, length = _arguments_buffer(arguments)
                    _check_range(buffer, offset, length)
                    return 0 if int(length) == 0 else -1
                return -1
            result = current.read(*arguments)
            if result != -1:
                return result
            self._advance()

    def available(self):
        current = self._current()
        return current.available() if current is not None else 0

    def close(self):
        while self._current() is not None:
            self._advance()


class _Pipe(object):
    def __init__(self, size):
        self.buffer = bytearray()
        self.size = size
        self.condition = threading.Condition()
        self.writer_closed = False
        self.reader_closed = False
        self.connected = False


@java_class('java.io.PipedInputStream')
class PipedInputStream(InputStream):
    PIPE_SIZE = 1024

    def __init__(self, *arguments):
        source = None
        size = PipedInputStream.PIPE_SIZE
        for argument in arguments:
            if isinstance(argument, PipedOutputStream):
                source = argument
            elif isinstance(argument, int):
                size = argument
        if size <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'Pipe Size <= 0')
        self._pipe = _Pipe(size)
        if source is not None:
            source.connect(self)

    def connect(self, source):
        source.connect(self)

    def read(self, *arguments):
        pipe = self._pipe
        if not pipe.connected:
            raise IOException('Pipe not connected')
        if pipe.reader_closed:
            raise IOException('Pipe closed')
        if arguments:
            buffer, offset, length = _arguments_buffer(arguments)
            offset, length = _check_range(buffer, offset, length)
            if length == 0:
                return 0
        else:
            length = 1
        with pipe.condition:
            while not pipe.buffer:
                if pipe.writer_closed:
                    return -1
                pipe.condition.wait(1.0)
            data = bytes(pipe.buffer[:length])
            del pipe.buffer[:len(data)]
            pipe.condition.notify_all()
        if not arguments:
            return data[0]
        store_bytes(buffer, offset, data)
        return len(data)

    def available(self):
        with self._pipe.condition:
            return len(self._pipe.buffer)

    def close(self):
        with self._pipe.condition:
            self._pipe.reader_closed = True
            self._pipe.buffer = bytearray()
            self._pipe.condition.notify_all()


@java_class('java.io.PipedOutputStream')
class PipedOutputStream(OutputStream):
    def __init__(self, sink=None):
        self._sink = None
        if sink is not None:
            self.connect(sink)

    def connect(self, sink):
        if sink is None:
            raise _exc('java.lang.NullPointerException')
        if self._sink is not None or sink._pipe.connected:
            raise IOException('Already connected')
        sink._pipe.connected = True
        self._sink = sink

    def write(self, *arguments):
        if self._sink is None:
            raise IOException('Pipe not connected')
        if len(arguments) == 1 and isinstance(arguments[0], int):
            data = bytes((arguments[0] & 0xff,))
        else:
            buffer, offset, length = _arguments_buffer(arguments)
            offset, length = _check_range(buffer, offset, length)
            data = read_bytes(buffer, offset, length)
        pipe = self._sink._pipe
        position = 0
        with pipe.condition:
            while position < len(data):
                if pipe.reader_closed or pipe.writer_closed:
                    raise IOException('Pipe closed')
                space = pipe.size - len(pipe.buffer)
                if space <= 0:
                    pipe.condition.wait(1.0)
                    continue
                pipe.buffer.extend(data[position:position + space])
                position += space
                pipe.condition.notify_all()

    def flush(self):
        if self._sink is not None:
            with self._sink._pipe.condition:
                self._sink._pipe.condition.notify_all()

    def close(self):
        if self._sink is not None:
            with self._sink._pipe.condition:
                self._sink._pipe.writer_closed = True
                self._sink._pipe.condition.notify_all()


def _char_array(text):
    return jvm.array_type('char')(list(text))


def read_chars(buffer, offset, length):
    if isinstance(buffer, str):
        return buffer[offset:offset + length]
    return ''.join(buffer[offset:offset + length])


def store_chars(buffer, offset, text):
    if isinstance(buffer, list):
        list.__setitem__(buffer, slice(offset, offset + len(text)), list(text))
    else:
        for index, character in enumerate(text):
            buffer[offset + index] = character


@java_class('java.io.Reader')
class Reader(Closeable, jvm.require_class('java.lang.Readable')._python_class):
    def __init__(self, lock=None):
        self.lock = lock if lock is not None else self

    def read(self, *arguments):
        if not arguments:
            buffer = _char_array('\x00')
            count = self.read(buffer, 0, 1)
            return -1 if count == -1 else ord(buffer[0])
        if len(arguments) == 1 and hasattr(arguments[0], 'put') and hasattr(arguments[0], 'remaining'):
            target = arguments[0]
            length = target.remaining()
            buffer = _char_array('\x00' * length)
            count = self.read(buffer, 0, length)
            if count > 0:
                target.put(read_chars(buffer, 0, count))
            return count
        if len(arguments) == 1:
            return self.read(arguments[0], 0, len(arguments[0]))
        raise _exc('java.lang.AbstractMethodError', 'java.io.Reader.read(char[], int, int)')

    def read_units(self, limit=None):
        pieces = []
        total = 0
        size = 8192
        buffer = _char_array('\x00' * size)
        while limit is None or total < limit:
            want = size if limit is None else min(size, limit - total)
            count = self.read(buffer, 0, want)
            if count < 0:
                break
            pieces.append(read_chars(buffer, 0, count))
            total += count
        return ''.join(pieces)

    def skip(self, count):
        count = int(count)
        if count < 0:
            raise _exc('java.lang.IllegalArgumentException', 'skip value is negative')
        remaining = count
        buffer = _char_array('\x00' * min(8192, max(1, count)))
        while remaining > 0:
            read = self.read(buffer, 0, min(len(buffer), remaining))
            if read == -1:
                break
            remaining -= read
        return count - remaining

    def ready(self):
        return False

    def markSupported(self):
        return False

    def mark(self, limit):
        raise IOException('mark() not supported')

    def reset(self):
        raise IOException('reset() not supported')

    def close(self):
        raise _exc('java.lang.AbstractMethodError', 'java.io.Reader.close()')

    def transferTo(self, output):
        total = 0
        buffer = _char_array('\x00' * 8192)
        while True:
            count = self.read(buffer, 0, 8192)
            if count < 0:
                return total
            output.write(buffer, 0, count)
            total += count

    @staticmethod
    def nullReader():
        return StringReader('')


def _text(value):
    from onegram.emulation.java_lang_core import value_string
    java = getattr(type(value), '__javaclass__', None)
    if java is not None and java.isArray() and java.getComponentType() is not None and java.getComponentType().getName() == 'char':
        return ''.join(value)
    return value_string(value)


def _sequence_text(value):
    from onegram.emulation.java_lang_core import value_string
    return 'null' if value is None else value_string(value)


@java_class('java.io.Writer')
class Writer(Closeable, Flushable, jvm.require_class('java.lang.Appendable')._python_class):
    def __init__(self, lock=None):
        self.lock = lock if lock is not None else self

    def write(self, *arguments):
        value = arguments[0]
        if len(arguments) == 1:
            if isinstance(value, int) and not isinstance(value, bool):
                self.write(_char_array(chr(value & 0xffff)), 0, 1)
                return
            if isinstance(value, str):
                units = _utf16_units(value)
                self.write(_char_array(units), 0, len(units))
                return
            self.write(value, 0, len(value))
            return
        if isinstance(value, str):
            units = _utf16_units(value)
            offset, length = int(arguments[1]), int(arguments[2])
            if offset < 0 or length < 0 or offset + length > len(units):
                raise _exc('java.lang.StringIndexOutOfBoundsException', 'offset %d, count %d, length %d' % (offset, length, len(units)))
            self.write(_char_array(units[offset:offset + length]), 0, length)
            return
        raise _exc('java.lang.AbstractMethodError', 'java.io.Writer.write(char[], int, int)')

    def append(self, *arguments):
        text = _sequence_text(arguments[0])
        if len(arguments) == 3:
            text = _compose(_utf16_units(text)[int(arguments[1]):int(arguments[2])])
        self.write(text)
        return self

    def flush(self):
        raise _exc('java.lang.AbstractMethodError', 'java.io.Writer.flush()')

    def close(self):
        raise _exc('java.lang.AbstractMethodError', 'java.io.Writer.close()')

    @staticmethod
    def nullWriter():
        return _NullWriter()


class _NullWriter(Writer):
    def write(self, *arguments):
        pass

    def flush(self):
        pass

    def close(self):
        pass


def _codec(charset):
    from onegram.emulation import java_nio
    if charset is None:
        return 'utf-8'
    try:
        return java_nio.charset_codec(charset)
    except Exception as error:
        if isinstance(charset, str):
            raise UnsupportedEncodingException(charset) from error
        raise


_HISTORICAL_NAMES = {'utf-8': 'UTF8', 'ascii': 'ASCII', 'latin-1': 'ISO8859_1', 'iso8859-1': 'ISO8859_1', 'utf-16': 'UTF-16',
                     'utf-16-le': 'UnicodeLittleUnmarked', 'utf-16-be': 'UnicodeBigUnmarked', 'cp1252': 'Cp1252', 'cp1251': 'Cp1251'}


def _historical_name(codec):
    name = codecs.lookup(codec).name
    return _HISTORICAL_NAMES.get(name, name.upper())


@java_class('java.io.InputStreamReader')
class InputStreamReader(Reader):
    def __init__(self, stream, charset=None):
        Reader.__init__(self, stream)
        if stream is None:
            raise _exc('java.lang.NullPointerException', 'in == null')
        self._stream = stream
        self._encoding = _codec(charset)
        self._decoder = codecs.getincrementaldecoder(self._encoding)(errors='replace')
        self._pending = ''
        self._eof = False
        self._closed = False

    def getEncoding(self):
        return None if self._closed else _historical_name(self._encoding)

    def _fill(self):
        chunk = _chunk(self._stream, 8192)
        if chunk is None:
            return
        if not chunk:
            self._pending += _utf16_units(self._decoder.decode(b'', final=True))
            self._eof = True
            return
        self._pending += _utf16_units(self._decoder.decode(chunk))

    def read(self, *arguments):
        if self._closed:
            raise IOException('stream closed')
        if len(arguments) != 3:
            return Reader.read(self, *arguments)
        buffer, offset, length = arguments
        offset, length = _check_range(buffer, offset, length)
        if length == 0:
            return 0
        while not self._pending and not self._eof:
            self._fill()
        if not self._pending:
            return -1
        taken = self._pending[:length]
        self._pending = self._pending[len(taken):]
        store_chars(buffer, offset, taken)
        return len(taken)

    def ready(self):
        if self._closed:
            raise IOException('stream closed')
        return bool(self._pending) or self._stream.available() > 0

    def close(self):
        if not self._closed:
            self._closed = True
            self._stream.close()


@java_class('java.io.OutputStreamWriter')
class OutputStreamWriter(Writer):
    def __init__(self, stream, charset=None):
        Writer.__init__(self, stream)
        if stream is None:
            raise _exc('java.lang.NullPointerException', 'out == null')
        self._stream = stream
        self._encoding = _codec(charset)
        self._encoder = codecs.getincrementalencoder(self._encoding)(errors='replace')
        self._high = ''
        self._closed = False

    def getEncoding(self):
        return None if self._closed else _historical_name(self._encoding)

    def write(self, *arguments):
        if self._closed:
            raise IOException('Stream closed')
        if len(arguments) != 3 or isinstance(arguments[0], str):
            return Writer.write(self, *arguments)
        buffer, offset, length = arguments
        offset, length = _check_range(buffer, offset, length)
        units = self._high + read_chars(buffer, offset, length)
        self._high = ''
        if units and '\ud800' <= units[-1] <= '\udbff':
            self._high = units[-1]
            units = units[:-1]
        data = self._encoder.encode(_compose(units))
        if data:
            _write_bytes(self._stream, data)

    def flush(self):
        if self._closed:
            raise IOException('Stream closed')
        self._stream.flush()

    def close(self):
        if self._closed:
            return
        data = self._encoder.encode(self._high, final=True)
        self._high = ''
        if data:
            _write_bytes(self._stream, data)
        self._closed = True
        self._stream.flush()
        self._stream.close()


@java_class('java.io.FileReader')
class FileReader(InputStreamReader):
    def __init__(self, source, charset=None):
        InputStreamReader.__init__(self, FileInputStream(source), charset)


@java_class('java.io.FileWriter')
class FileWriter(OutputStreamWriter):
    def __init__(self, target, *arguments):
        append = False
        charset = None
        for argument in arguments:
            if isinstance(argument, bool):
                append = argument
            elif argument is not None:
                charset = argument
        OutputStreamWriter.__init__(self, FileOutputStream(target, append), charset)


@java_class('java.io.StringReader')
class StringReader(Reader):
    def __init__(self, text):
        Reader.__init__(self)
        if text is None:
            raise _exc('java.lang.NullPointerException')
        self._units = _utf16_units(str(text))
        self._next = 0
        self._mark = 0
        self._closed = False

    def _check(self):
        if self._closed:
            raise IOException('Stream closed')

    def read(self, *arguments):
        self._check()
        if not arguments:
            if self._next >= len(self._units):
                return -1
            value = ord(self._units[self._next])
            self._next += 1
            return value
        if len(arguments) != 3:
            return Reader.read(self, *arguments)
        buffer, offset, length = arguments
        offset, length = _check_range(buffer, offset, length)
        if length == 0:
            return 0
        if self._next >= len(self._units):
            return -1
        taken = self._units[self._next:self._next + length]
        self._next += len(taken)
        store_chars(buffer, offset, taken)
        return len(taken)

    def skip(self, count):
        self._check()
        count = int(count)
        if self._next >= len(self._units):
            return 0
        target = max(-self._next, min(len(self._units) - self._next, count))
        self._next += target
        return target

    def ready(self):
        self._check()
        return True

    def markSupported(self):
        return True

    def mark(self, limit):
        if int(limit) < 0:
            raise _exc('java.lang.IllegalArgumentException', 'Read-ahead limit < 0')
        self._check()
        self._mark = self._next

    def reset(self):
        self._check()
        self._next = self._mark

    def close(self):
        self._closed = True


@java_class('java.io.CharArrayReader')
class CharArrayReader(StringReader):
    def __init__(self, buffer, offset=0, length=None):
        StringReader.__init__(self, '')
        text = read_chars(buffer, 0, len(buffer))
        if length is not None:
            text = text[:min(len(text), int(offset) + int(length))]
        self._units = text
        self._next = int(offset)
        self._mark = int(offset)


@java_class('java.io.StringWriter')
class StringWriter(Writer):
    def __init__(self, size=16):
        from onegram.emulation.java_lang_core import StringBuffer
        if int(size) < 0:
            raise _exc('java.lang.IllegalArgumentException', 'Negative buffer size')
        self._buffer = StringBuffer()
        Writer.__init__(self, self._buffer)

    def write(self, *arguments):
        value = arguments[0]
        if len(arguments) == 1:
            if isinstance(value, int) and not isinstance(value, bool):
                self._buffer.append(chr(value & 0xffff))
            elif isinstance(value, str):
                self._buffer.append(value)
            else:
                self._buffer.append(read_chars(value, 0, len(value)))
            return
        offset, length = int(arguments[1]), int(arguments[2])
        if isinstance(value, str):
            self._buffer.append(_compose(_utf16_units(value)[offset:offset + length]))
            return
        offset, length = _check_range(value, offset, length)
        self._buffer.append(read_chars(value, offset, length))

    def toString(self):
        return self._buffer.toString()

    def getBuffer(self):
        return self._buffer

    def flush(self):
        pass

    def close(self):
        pass


@java_class('java.io.CharArrayWriter')
class CharArrayWriter(StringWriter):
    def toCharArray(self):
        return _char_array(_utf16_units(self._buffer.toString()))

    def size(self):
        return self._buffer.length()

    def reset(self):
        self._buffer.setLength(0)

    def writeTo(self, output):
        output.write(self._buffer.toString())


@java_class('java.io.FilterReader')
class FilterReader(Reader):
    def __init__(self, reader):
        Reader.__init__(self, reader)
        self.__dict__['in'] = reader

    def _source(self):
        return self.__dict__['in']

    def read(self, *arguments):
        return self._source().read(*arguments)

    def skip(self, count):
        return self._source().skip(count)

    def ready(self):
        return self._source().ready()

    def markSupported(self):
        return self._source().markSupported()

    def mark(self, limit):
        self._source().mark(limit)

    def reset(self):
        self._source().reset()

    def close(self):
        self._source().close()


@java_class('java.io.FilterWriter')
class FilterWriter(Writer):
    def __init__(self, writer):
        Writer.__init__(self, writer)
        self.out = writer

    def write(self, *arguments):
        self.out.write(*arguments)

    def flush(self):
        self.out.flush()

    def close(self):
        self.out.close()


class _Lines(object):
    def __init__(self, reader):
        self._reader = reader

    def __iter__(self):
        while True:
            line = self._reader.readLine()
            if line is None:
                return
            yield line


@java_class('java.io.BufferedReader')
class BufferedReader(Reader):
    def __init__(self, reader, size=8192):
        if int(size) <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'Buffer size <= 0')
        Reader.__init__(self, reader)
        self._reader = reader
        self._size = int(size)
        self._buffer = ''
        self._position = 0
        self._mark = -1
        self._mark_limit = 0
        self._skip_lf = False
        self._closed = False

    def _check(self):
        if self._closed:
            raise IOException('Stream closed')

    def _fill(self):
        if self._mark >= 0 and self._position - self._mark >= self._mark_limit:
            self._mark = -1
        if self._mark >= 0:
            keep = self._buffer[self._mark:]
            self._position -= self._mark
            self._mark = 0
        else:
            keep = ''
            self._position = 0
        buffer = _char_array('\x00' * self._size)
        count = self._reader.read(buffer, 0, self._size)
        while count == 0:
            count = self._reader.read(buffer, 0, self._size)
        if count < 0:
            self._buffer = keep
            return False
        self._buffer = keep + read_chars(buffer, 0, count)
        return True

    def _available(self):
        return len(self._buffer) - self._position

    def read(self, *arguments):
        self._check()
        if not arguments:
            while True:
                if self._available() <= 0 and not self._fill():
                    return -1
                character = self._buffer[self._position]
                self._position += 1
                if self._skip_lf:
                    self._skip_lf = False
                    if character == '\n':
                        continue
                return ord(character)
        if len(arguments) != 3:
            return Reader.read(self, *arguments)
        buffer, offset, length = arguments
        offset, length = _check_range(buffer, offset, length)
        if length == 0:
            return 0
        if self._available() <= 0 and not self._fill():
            return -1
        if self._skip_lf:
            self._skip_lf = False
            if self._buffer[self._position] == '\n':
                self._position += 1
                if self._available() <= 0 and not self._fill():
                    return -1
        taken = self._buffer[self._position:self._position + length]
        self._position += len(taken)
        store_chars(buffer, offset, taken)
        total = len(taken)
        while total < length and self._reader.ready():
            if self._available() <= 0 and not self._fill():
                break
            more = self._buffer[self._position:self._position + length - total]
            self._position += len(more)
            store_chars(buffer, offset + total, more)
            total += len(more)
        return total

    def readLine(self):
        self._check()
        pieces = []
        while True:
            if self._available() <= 0 and not self._fill():
                return ''.join(pieces) if pieces else None
            if self._skip_lf:
                self._skip_lf = False
                if self._buffer[self._position] == '\n':
                    self._position += 1
                    continue
            text = self._buffer
            start = self._position
            end = len(text)
            index = start
            while index < end and text[index] != '\n' and text[index] != '\r':
                index += 1
            pieces.append(text[start:index])
            if index < end:
                self._position = index + 1
                if text[index] == '\r':
                    self._skip_lf = True
                return _compose(''.join(pieces))
            self._position = end

    def lines(self):
        from onegram import jstreams
        return jstreams.Stream.of_iterable(_Lines(self))

    def skip(self, count):
        self._check()
        count = int(count)
        if count < 0:
            raise _exc('java.lang.IllegalArgumentException', 'skip value is negative')
        remaining = count
        while remaining > 0:
            if self._available() <= 0 and not self._fill():
                break
            if self._skip_lf:
                self._skip_lf = False
                if self._buffer[self._position] == '\n':
                    self._position += 1
                    continue
            step = min(remaining, self._available())
            self._position += step
            remaining -= step
        return count - remaining

    def ready(self):
        self._check()
        if self._skip_lf:
            if self._available() <= 0 and self._reader.ready():
                self._fill()
            if self._available() > 0 and self._buffer[self._position] == '\n':
                self._position += 1
            self._skip_lf = False
        return self._available() > 0 or self._reader.ready()

    def markSupported(self):
        return True

    def mark(self, limit):
        if int(limit) < 0:
            raise _exc('java.lang.IllegalArgumentException', 'Read-ahead limit < 0')
        self._check()
        self._mark = self._position
        self._mark_limit = int(limit)

    def reset(self):
        self._check()
        if self._mark < 0:
            raise IOException('Stream not marked')
        self._position = self._mark

    def close(self):
        if self._closed:
            return
        self._closed = True
        self._reader.close()


@java_class('java.io.LineNumberReader')
class LineNumberReader(BufferedReader):
    def __init__(self, reader, size=8192):
        BufferedReader.__init__(self, reader, size)
        self._line = 0
        self._marked_line = 0
        self._after_cr = False

    def getLineNumber(self):
        return self._line

    def setLineNumber(self, number):
        self._line = int(number)

    def _count(self, text):
        for character in text:
            if character == '\r':
                self._line += 1
                self._after_cr = True
            elif character == '\n':
                if not self._after_cr:
                    self._line += 1
                self._after_cr = False
            else:
                self._after_cr = False

    def read(self, *arguments):
        if not arguments:
            value = BufferedReader.read(self)
            if value == 0x0d:
                self._line += 1
                self._after_cr = True
                return 0x0a
            if value == 0x0a:
                if not self._after_cr:
                    self._line += 1
                self._after_cr = False
                return 0x0a
            self._after_cr = False
            return value
        result = BufferedReader.read(self, *arguments)
        if result > 0 and len(arguments) == 3:
            self._count(read_chars(arguments[0], int(arguments[1]), result))
        return result

    def readLine(self):
        line = BufferedReader.readLine(self)
        if line is not None:
            self._line += 1
        self._after_cr = False
        return line

    def mark(self, limit):
        BufferedReader.mark(self, limit)
        self._marked_line = self._line

    def reset(self):
        BufferedReader.reset(self)
        self._line = self._marked_line


@java_class('java.io.PushbackReader')
class PushbackReader(FilterReader):
    def __init__(self, reader, size=1):
        if int(size) <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'size <= 0')
        FilterReader.__init__(self, reader)
        self._size = int(size)
        self._pushed = ''

    def read(self, *arguments):
        if not arguments:
            if self._pushed:
                character, self._pushed = self._pushed[0], self._pushed[1:]
                return ord(character)
            return self._source().read()
        if len(arguments) != 3:
            return Reader.read(self, *arguments)
        buffer, offset, length = arguments
        offset, length = _check_range(buffer, offset, length)
        if length == 0:
            return 0
        taken = self._pushed[:length]
        self._pushed = self._pushed[len(taken):]
        store_chars(buffer, offset, taken)
        total = len(taken)
        if total < length:
            count = self._source().read(buffer, offset + total, length - total)
            if count == -1:
                return total if total else -1
            total += count
        return total

    def unread(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], int):
            text = chr(arguments[0] & 0xffff)
        elif len(arguments) == 1:
            text = read_chars(arguments[0], 0, len(arguments[0]))
        else:
            buffer, offset, length = arguments
            offset, length = _check_range(buffer, offset, length)
            text = read_chars(buffer, offset, length)
        if len(text) > self._size - len(self._pushed):
            raise IOException('Pushback buffer overflow')
        self._pushed = text + self._pushed

    def ready(self):
        return bool(self._pushed) or self._source().ready()

    def markSupported(self):
        return False

    def mark(self, limit):
        raise IOException('mark/reset not supported')

    def reset(self):
        raise IOException('mark/reset not supported')


@java_class('java.io.BufferedWriter')
class BufferedWriter(Writer):
    def __init__(self, writer, size=8192):
        if int(size) <= 0:
            raise _exc('java.lang.IllegalArgumentException', 'Buffer size <= 0')
        Writer.__init__(self, writer)
        self._writer = writer
        self._size = int(size)
        self._pending = []
        self._count = 0
        self._closed = False

    def _check(self):
        if self._closed:
            raise IOException('Stream closed')

    def _flush_buffer(self):
        if self._pending:
            text = ''.join(self._pending)
            self._pending = []
            self._count = 0
            self._writer.write(_char_array(text), 0, len(text))

    def write(self, *arguments):
        self._check()
        value = arguments[0]
        if len(arguments) == 1 and isinstance(value, int) and not isinstance(value, bool):
            text = chr(value & 0xffff)
        elif isinstance(value, str):
            text = _utf16_units(value)
            if len(arguments) == 3:
                offset, length = int(arguments[1]), int(arguments[2])
                text = text[offset:offset + length]
        else:
            if len(arguments) == 3:
                offset, length = _check_range(value, arguments[1], arguments[2])
            else:
                offset, length = 0, len(value)
            text = read_chars(value, offset, length)
        if len(text) >= self._size:
            self._flush_buffer()
            self._writer.write(_char_array(text), 0, len(text))
            return
        self._pending.append(text)
        self._count += len(text)
        if self._count >= self._size:
            self._flush_buffer()

    def newLine(self):
        self.write('\n')

    def flush(self):
        self._check()
        self._flush_buffer()
        self._writer.flush()

    def close(self):
        if self._closed:
            return
        try:
            self._flush_buffer()
        finally:
            self._closed = True
            self._writer.close()


def _format(arguments):
    from onegram.emulation.java_util_formatter import format_text
    return format_text(*arguments)


@java_class('java.io.PrintWriter')
class PrintWriter(Writer):
    def __init__(self, target, *arguments):
        auto_flush = False
        charset = None
        for argument in arguments:
            if isinstance(argument, bool):
                auto_flush = argument
            elif argument is not None:
                charset = argument
        if isinstance(target, Writer):
            self.out = target
        elif isinstance(target, OutputStream):
            self.out = BufferedWriter(OutputStreamWriter(target, charset))
        else:
            self.out = BufferedWriter(OutputStreamWriter(FileOutputStream(target), charset))
        Writer.__init__(self, self.out)
        self._auto_flush = auto_flush
        self._error = False
        self._closed = False

    def write(self, *arguments):
        if self._closed:
            self._error = True
            return
        try:
            self.out.write(*arguments)
        except IOException:
            self._error = True

    def _newline(self):
        self.write('\n')
        if self._auto_flush:
            self.flush()

    def print(self, value):
        self.write(_text(value))

    def println(self, *arguments):
        if arguments:
            self.write(_text(arguments[0]))
        self._newline()

    def printf(self, *arguments):
        self.write(_format(arguments))
        if self._auto_flush:
            self.flush()
        return self

    format = printf

    def flush(self):
        if self._closed:
            self._error = True
            return
        try:
            self.out.flush()
        except IOException:
            self._error = True

    def close(self):
        if self._closed:
            return
        try:
            self.out.close()
        except IOException:
            self._error = True
        self._closed = True

    def checkError(self):
        if not self._closed:
            self.flush()
        return self._error

    def setError(self):
        self._error = True

    def clearError(self):
        self._error = False


class _LogSink(object):
    def __init__(self, level, tag):
        self._level = level
        self._tag = tag
        self._buffer = ''

    def write(self, text):
        self._buffer += text
        while '\n' in self._buffer:
            line, self._buffer = self._buffer.split('\n', 1)
            from onegram import scope, sink
            record = scope.current_plugin()
            tag = '%s/%s' % (record.id, self._tag) if record is not None else self._tag
            sink.write(self._level, tag, line)

    def flush(self):
        if self._buffer:
            text, self._buffer = self._buffer, ''
            self.write(text + '\n')


class _SinkOutput(OutputStream):
    def __init__(self, sink, encoding):
        self._sink = sink
        self._decoder = codecs.getincrementaldecoder(encoding)(errors='replace')

    def write(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], int):
            data = bytes((arguments[0] & 0xff,))
        else:
            buffer, offset, length = _arguments_buffer(arguments)
            offset, length = _check_range(buffer, offset, length)
            data = read_bytes(buffer, offset, length)
        self.write_python(data)

    def write_python(self, data):
        text = self._decoder.decode(bytes(data))
        if text:
            self._sink.write(text)

    def flush(self):
        self._sink.flush()

    def close(self):
        self._sink.flush()


@java_class('java.io.PrintStream')
class PrintStream(FilterOutputStream):
    def __init__(self, target, *arguments):
        auto_flush = False
        encoding = 'utf-8'
        for argument in arguments:
            if isinstance(argument, bool):
                auto_flush = argument
            elif argument is not None:
                encoding = _codec(argument)
        if isinstance(target, _LogSink):
            stream = _SinkOutput(target, encoding)
        elif isinstance(target, OutputStream):
            stream = target
        else:
            stream = FileOutputStream(target)
        FilterOutputStream.__init__(self, stream)
        self._encoding = encoding
        self._auto_flush = auto_flush
        self._error = False
        self._encoder = codecs.getincrementalencoder(encoding)(errors='replace')

    @staticmethod
    def logging(level, tag):
        return PrintStream(_LogSink(level, tag), True)

    def _emit(self, text):
        if self._closed:
            self._error = True
            return
        try:
            data = self._encoder.encode(text)
            if data:
                _write_bytes(self.out, data)
            if self._auto_flush and '\n' in text:
                self.out.flush()
        except IOException:
            self._error = True

    def write(self, *arguments):
        if self._closed:
            self._error = True
            return
        try:
            if len(arguments) == 1 and isinstance(arguments[0], int):
                self.out.write(arguments[0])
                if self._auto_flush and arguments[0] == 0x0a:
                    self.out.flush()
                return
            buffer, offset, length = _arguments_buffer(arguments)
            offset, length = _check_range(buffer, offset, length)
            self.out.write(buffer, offset, length)
            if self._auto_flush:
                self.out.flush()
        except IOException:
            self._error = True

    def writeBytes(self, data):
        self.write(data, 0, len(data))

    def print(self, value):
        self._emit(_text(value))

    def println(self, *arguments):
        self._emit((_text(arguments[0]) if arguments else '') + '\n')

    def printf(self, *arguments):
        self._emit(_format(arguments))
        return self

    format = printf

    def append(self, *arguments):
        text = _sequence_text(arguments[0])
        if len(arguments) == 3:
            text = _compose(_utf16_units(text)[int(arguments[1]):int(arguments[2])])
        self._emit(text)
        return self

    def flush(self):
        try:
            if not self._closed:
                self.out.flush()
        except IOException:
            self._error = True

    def close(self):
        if self._closed:
            return
        try:
            self.out.flush()
            self.out.close()
        except IOException:
            self._error = True
        self._closed = True

    def checkError(self):
        self.flush()
        return self._error

    def setError(self):
        self._error = True

    def clearError(self):
        self._error = False


@java_class('java.io.RandomAccessFile')
class RandomAccessFile(Closeable, _DataReading, _DataWriting, DataInput, DataOutput):
    def __init__(self, target, mode):
        mode = str(mode)
        if mode not in ('r', 'rw', 'rws', 'rwd'):
            raise _exc('java.lang.IllegalArgumentException', 'Invalid mode: ' + mode)
        self._path = _path_of(target)
        self._mode = mode
        try:
            if mode == 'r':
                self._handle = open(self._path, 'rb')
            else:
                flags = os.O_RDWR | os.O_CREAT
                if mode in ('rws', 'rwd'):
                    flags |= getattr(os, 'O_SYNC', 0)
                self._handle = os.fdopen(os.open(self._path, flags, 0o666), 'r+b')
        except FileNotFoundError as error:
            raise FileNotFoundException('%s: open failed: ENOENT (No such file or directory)' % self._path) from error
        except OSError as error:
            raise FileNotFoundException('%s: open failed: %s' % (self._path, error)) from error
        self._closed = False

    def _check(self):
        if self._closed:
            raise IOException('Stream Closed')

    def _check_write(self):
        self._check()
        if self._mode == 'r':
            raise IOException('write failed: EBADF (Bad file descriptor)')

    def getFD(self):
        return FileDescriptor(self._handle.fileno())

    def getChannel(self):
        from onegram.emulation import java_nio_file
        return java_nio_file.FileChannel.from_handle(self._handle, True, self._mode != 'r')

    def read(self, *arguments):
        self._check()
        if not arguments:
            data = self._handle.read(1)
            return data[0] if data else -1
        buffer, offset, length = _arguments_buffer(arguments)
        offset, length = _check_range(buffer, offset, length)
        if length == 0:
            return 0
        data = self._handle.read(length)
        if not data:
            return -1
        store_bytes(buffer, offset, data)
        return len(data)

    def _exact(self, count):
        self._check()
        data = self._handle.read(count)
        if len(data) < count:
            raise EOFException()
        return data

    def readFully(self, buffer, offset=0, length=None):
        if length is None:
            length = len(buffer)
        offset, length = _check_range(buffer, offset, length)
        store_bytes(buffer, offset, self._exact(length))

    def skipBytes(self, count):
        self._check()
        count = int(count)
        if count <= 0:
            return 0
        position = self._handle.tell()
        end = os.fstat(self._handle.fileno()).st_size
        target = min(end, position + count)
        self._handle.seek(target)
        return target - position

    def write(self, *arguments):
        self._check_write()
        if len(arguments) == 1 and isinstance(arguments[0], int):
            self._handle.write(bytes((arguments[0] & 0xff,)))
            return
        buffer, offset, length = _arguments_buffer(arguments)
        offset, length = _check_range(buffer, offset, length)
        self._handle.write(read_bytes(buffer, offset, length))

    def _emit(self, data):
        self._check_write()
        self._handle.write(data)

    def getFilePointer(self):
        self._check()
        return self._handle.tell()

    def seek(self, position):
        self._check()
        if int(position) < 0:
            raise IOException('offset < 0: %d' % int(position))
        self._handle.seek(int(position))

    def length(self):
        self._check()
        self._handle.flush()
        return os.fstat(self._handle.fileno()).st_size

    def setLength(self, length):
        self._check_write()
        self._handle.flush()
        position = self._handle.tell()
        self._handle.truncate(int(length))
        if position > int(length):
            self._handle.seek(int(length))

    def close(self):
        if not self._closed:
            self._closed = True
            self._handle.close()

    def readLine(self):
        self._check()
        result = []
        while True:
            value = self._handle.read(1)
            if not value:
                return ''.join(result) if result else None
            if value == b'\n':
                return ''.join(result)
            if value == b'\r':
                position = self._handle.tell()
                if self._handle.read(1) != b'\n':
                    self._handle.seek(position)
                return ''.join(result)
            result.append(chr(value[0]))


def _filter_accepts_name(file_filter):
    if isinstance(file_filter, FilenameFilter):
        return True
    if isinstance(file_filter, FileFilter):
        return False
    target = getattr(file_filter, 'accept', file_filter)
    try:
        parameters = [item for item in inspect.signature(target).parameters.values() if item.kind in (item.POSITIONAL_ONLY, item.POSITIONAL_OR_KEYWORD)]
    except (TypeError, ValueError):
        return False
    return len(parameters) >= 2


def _filter_call(file_filter, *arguments):
    accept = getattr(file_filter, 'accept', None)
    return bool(accept(*arguments) if accept is not None else file_filter(*arguments))


def _normalize(path):
    if not path:
        return ''
    result = []
    previous = ''
    for character in path:
        if character == '/' and previous == '/':
            continue
        result.append(character)
        previous = character
    text = ''.join(result)
    if len(text) > 1 and text.endswith('/'):
        text = text[:-1]
    return text


@java_class('java.io.File')
class File(JavaObject):
    separator = '/'
    separatorChar = '/'
    pathSeparator = ':'
    pathSeparatorChar = ':'

    def __init__(self, parent, child=None):
        if child is None:
            if parent is None:
                raise _exc('java.lang.NullPointerException')
            path = parent if isinstance(parent, str) else _path_of(parent)
        else:
            base = '' if parent is None else (parent if isinstance(parent, str) else _path_of(parent))
            child = str(child)
            if base:
                path = '/' + child.lstrip('/') if base == '/' else base.rstrip('/') + '/' + child.lstrip('/')
            else:
                path = child
        self._path = _normalize(path)

    def __fspath__(self):
        return self._path

    def getPath(self):
        return self._path

    def getAbsolutePath(self):
        if self._path.startswith('/'):
            return self._path
        return os.path.join(os.getcwd(), self._path) if self._path else os.getcwd()

    def getAbsoluteFile(self):
        return File(self.getAbsolutePath())

    def getCanonicalPath(self):
        return os.path.realpath(self.getAbsolutePath())

    def getCanonicalFile(self):
        return File(self.getCanonicalPath())

    def getName(self):
        return self._path[self._path.rfind('/') + 1:]

    def getParent(self):
        index = self._path.rfind('/')
        if index < 0:
            return None
        if index == 0:
            return '/' if len(self._path) > 1 else None
        return self._path[:index]

    def getParentFile(self):
        parent = self.getParent()
        return File(parent) if parent is not None else None

    def exists(self):
        return os.path.exists(self._path)

    def isFile(self):
        return os.path.isfile(self._path)

    def isDirectory(self):
        return os.path.isdir(self._path)

    def isHidden(self):
        return self.getName().startswith('.')

    def isAbsolute(self):
        return self._path.startswith('/')

    def canRead(self):
        return os.access(self._path, os.R_OK)

    def canWrite(self):
        return os.access(self._path, os.W_OK)

    def canExecute(self):
        return os.access(self._path, os.X_OK)

    def length(self):
        try:
            return os.path.getsize(self._path)
        except OSError:
            return 0

    def lastModified(self):
        try:
            return int(os.path.getmtime(self._path) * 1000)
        except OSError:
            return 0

    def setLastModified(self, milliseconds):
        if int(milliseconds) < 0:
            raise _exc('java.lang.IllegalArgumentException', 'time < 0')
        try:
            os.utime(self._path, (milliseconds / 1000.0, milliseconds / 1000.0))
            return True
        except OSError:
            return False

    def createNewFile(self):
        try:
            descriptor = os.open(self._path, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
            os.close(descriptor)
            return True
        except FileExistsError:
            return False
        except OSError as error:
            raise IOException(str(error)) from error

    def delete(self):
        try:
            if os.path.isdir(self._path) and not os.path.islink(self._path):
                os.rmdir(self._path)
            else:
                os.remove(self._path)
            return True
        except OSError:
            return False

    def deleteOnExit(self):
        _exit_deletions.register(self.getAbsolutePath())

    def mkdir(self):
        try:
            os.mkdir(self._path)
            return True
        except OSError:
            return False

    def mkdirs(self):
        if os.path.exists(self._path):
            return False
        try:
            os.makedirs(self._path)
            return True
        except OSError:
            return False

    def renameTo(self, destination):
        if destination is None:
            raise _exc('java.lang.NullPointerException')
        try:
            os.rename(self._path, destination.getPath())
            return True
        except OSError:
            return False

    def list(self, file_filter=None):
        try:
            names = sorted(os.listdir(self._path))
        except OSError:
            return None
        if file_filter is not None:
            names = [name for name in names if _filter_call(file_filter, self, name)]
        return jvm.array_type('java.lang.String')(names)

    def listFiles(self, file_filter=None):
        try:
            names = sorted(os.listdir(self._path))
        except OSError:
            return None
        by_name = file_filter is not None and _filter_accepts_name(file_filter)
        files = []
        for name in names:
            if file_filter is not None:
                if by_name:
                    if not _filter_call(file_filter, self, name):
                        continue
                elif not _filter_call(file_filter, File(self, name)):
                    continue
            files.append(File(self, name))
        return jvm.array_type('java.io.File')(files)

    @staticmethod
    def listRoots():
        return jvm.array_type('java.io.File')([File('/')])

    def toURI(self):
        from onegram.emulation import java_net_uri
        path = self.getAbsolutePath()
        if os.path.isdir(path) and not path.endswith('/'):
            path += '/'
        return java_net_uri.URI('file', None, path, None)

    def toURL(self):
        return self.toURI().toURL()

    def toPath(self):
        from onegram.emulation import java_nio_file
        return java_nio_file.Paths.get(self._path)

    def getFreeSpace(self):
        try:
            stat = os.statvfs(self._path)
            return stat.f_bfree * stat.f_frsize
        except OSError:
            return 0

    def getTotalSpace(self):
        try:
            stat = os.statvfs(self._path)
            return stat.f_blocks * stat.f_frsize
        except OSError:
            return 0

    def getUsableSpace(self):
        try:
            stat = os.statvfs(self._path)
            return stat.f_bavail * stat.f_frsize
        except OSError:
            return 0

    def _chmod(self, bit, enable, owner_only):
        try:
            mode = os.stat(self._path).st_mode
            mask = bit if owner_only else bit | (bit >> 3) | (bit >> 6)
            os.chmod(self._path, (mode | mask) if enable else (mode & ~mask))
            return True
        except OSError:
            return False

    def setReadable(self, readable, owner_only=True):
        return self._chmod(0o400, readable, owner_only)

    def setWritable(self, writable, owner_only=True):
        return self._chmod(0o200, writable, owner_only)

    def setExecutable(self, executable, owner_only=True):
        return self._chmod(0o100, executable, owner_only)

    def setReadOnly(self):
        return self._chmod(0o200, False, False)

    def equals(self, other):
        return isinstance(other, File) and other._path == self._path

    def hashCode(self):
        from onegram.emulation.java_lang_core import String
        return String.hashCode(self._path) ^ 1234321

    def compareTo(self, other):
        return (self._path > other._path) - (self._path < other._path)

    def toString(self):
        return self._path

    def __eq__(self, other):
        return isinstance(other, File) and other._path == self._path

    def __hash__(self):
        return hash(self._path)

    @staticmethod
    def createTempFile(prefix, suffix, directory=None):
        import tempfile
        from onegram import paths
        if len(str(prefix)) < 3:
            raise _exc('java.lang.IllegalArgumentException', 'prefix must be at least 3 characters')
        folder = directory.getPath() if directory is not None else paths.get('cache')
        descriptor, path = tempfile.mkstemp(prefix=str(prefix), suffix=str(suffix if suffix is not None else '.tmp'), dir=folder)
        os.close(descriptor)
        return File(path)


class _ExitDeletions(object):
    def __init__(self):
        self._lock = threading.Lock()
        self._paths = None

    def _file(self):
        from onegram import paths
        return os.path.join(paths.get('data'), 'delete_on_exit.json')

    def _load(self):
        if self._paths is None:
            try:
                with open(self._file(), 'r', encoding='utf-8') as handle:
                    self._paths = [str(path) for path in json.load(handle)]
            except (OSError, ValueError):
                self._paths = []
        return self._paths

    def _store(self):
        temporary = self._file() + '.tmp'
        with open(temporary, 'w', encoding='utf-8') as handle:
            json.dump(self._paths, handle)
        os.replace(temporary, self._file())

    def register(self, path):
        with self._lock:
            pending = self._load()
            if path not in pending:
                pending.append(path)
                self._store()

    def run(self):
        with self._lock:
            pending = list(reversed(self._load()))
            self._paths = []
            try:
                os.remove(self._file())
            except OSError:
                pass
        for path in pending:
            try:
                if os.path.isdir(path) and not os.path.islink(path):
                    os.rmdir(path)
                elif os.path.lexists(path):
                    os.remove(path)
            except OSError:
                continue


_exit_deletions = _ExitDeletions()


def run_exit_deletions():
    _exit_deletions.run()
