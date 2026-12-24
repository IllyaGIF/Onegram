import datetime
import os
import struct
import threading
import time
import zipfile
import zlib

from onegram import jcollections, jvm
from onegram.emulation import java_io, java_nio
from onegram.jvm import JavaObject, java_class, java_interface

_IllegalArgumentException = jvm.require_class('java.lang.IllegalArgumentException')._python_class
_IllegalStateException = jvm.require_class('java.lang.IllegalStateException')._python_class


def _exc(name, message=None):
    return jcollections._exc(name, message)


@java_class('java.util.zip.ZipException')
class ZipException(java_io.IOException):
    java_name = 'java.util.zip.ZipException'


@java_class('java.util.zip.DataFormatException')
class DataFormatException(jvm.require_class('java.lang.Exception')._python_class):
    java_name = 'java.util.zip.DataFormatException'


@java_class('java.util.zip.ZipError')
class ZipError(jvm.require_class('java.lang.InternalError')._python_class):
    java_name = 'java.util.zip.ZipError'


def _bytes_of(buffer, offset=0, length=None):
    if length is None:
        length = len(buffer) - int(offset)
    offset, length = java_io._check_range(buffer, offset, length)
    return java_io.read_bytes(buffer, offset, length)


def _buffer_arguments(arguments):
    if not arguments:
        return None
    buffer = arguments[0]
    if isinstance(buffer, java_nio.ByteBuffer):
        return java_nio.take_bytes(buffer, buffer.remaining())
    if len(arguments) == 3:
        return _bytes_of(buffer, arguments[1], arguments[2])
    return _bytes_of(buffer)


@java_interface('java.util.zip.Checksum')
class Checksum(JavaObject):
    def update(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], int):
            raise _exc('java.lang.AbstractMethodError', 'java.util.zip.Checksum.update(int)')
        data = _buffer_arguments(arguments)
        for value in data:
            self.update(value)


@java_class('java.util.zip.CRC32')
class CRC32(Checksum):
    def __init__(self):
        self._value = 0

    def update(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], int):
            self._value = zlib.crc32(bytes((arguments[0] & 0xff,)), self._value)
            return
        self._value = zlib.crc32(_buffer_arguments(arguments), self._value)

    def update_python(self, data):
        self._value = zlib.crc32(bytes(data), self._value)

    def getValue(self):
        return self._value & 0xffffffff

    def reset(self):
        self._value = 0


_CRC32C_TABLE = []
for _index in range(256):
    _crc = _index
    for _ in range(8):
        _crc = (_crc >> 1) ^ 0x82f63b78 if _crc & 1 else _crc >> 1
    _CRC32C_TABLE.append(_crc)


@java_class('java.util.zip.CRC32C')
class CRC32C(Checksum):
    def __init__(self):
        self._value = 0xffffffff

    def update(self, *arguments):
        data = bytes((arguments[0] & 0xff,)) if len(arguments) == 1 and isinstance(arguments[0], int) else _buffer_arguments(arguments)
        crc = self._value
        table = _CRC32C_TABLE
        for value in data:
            crc = table[(crc ^ value) & 0xff] ^ (crc >> 8)
        self._value = crc

    def getValue(self):
        return (~self._value) & 0xffffffff

    def reset(self):
        self._value = 0xffffffff


@java_class('java.util.zip.Adler32')
class Adler32(Checksum):
    def __init__(self):
        self._value = 1

    def update(self, *arguments):
        data = bytes((arguments[0] & 0xff,)) if len(arguments) == 1 and isinstance(arguments[0], int) else _buffer_arguments(arguments)
        self._value = zlib.adler32(data, self._value)

    def update_python(self, data):
        self._value = zlib.adler32(bytes(data), self._value)

    def getValue(self):
        return self._value & 0xffffffff

    def reset(self):
        self._value = 1


@java_class('java.util.zip.Deflater')
class Deflater(JavaObject):
    DEFLATED = 8
    NO_COMPRESSION = 0
    BEST_SPEED = 1
    BEST_COMPRESSION = 9
    DEFAULT_COMPRESSION = -1
    FILTERED = 1
    HUFFMAN_ONLY = 2
    DEFAULT_STRATEGY = 0
    NO_FLUSH = 0
    SYNC_FLUSH = 2
    FULL_FLUSH = 3

    def __init__(self, level=-1, nowrap=False):
        level = int(level)
        if (level < 0 or level > 9) and level != -1:
            raise _IllegalArgumentException('invalid compression level')
        self._level = level
        self._nowrap = bool(nowrap)
        self._strategy = 0
        self._input = b''
        self._output = bytearray()
        self._finish = False
        self._finished = False
        self._read = 0
        self._written = 0
        self._ended = False
        self._new_compressor()

    def _new_compressor(self):
        strategy = (zlib.Z_DEFAULT_STRATEGY, zlib.Z_FILTERED, zlib.Z_HUFFMAN_ONLY)[self._strategy]
        self._compressor = zlib.compressobj(self._level, zlib.DEFLATED, -15 if self._nowrap else 15, 8, strategy)

    def _check(self):
        if self._ended:
            raise _exc('java.lang.NullPointerException', 'Deflater has been closed')

    def setInput(self, *arguments):
        self._check()
        self._input += _buffer_arguments(arguments)

    def setDictionary(self, *arguments):
        self._check()
        dictionary = _buffer_arguments(arguments)
        strategy = (zlib.Z_DEFAULT_STRATEGY, zlib.Z_FILTERED, zlib.Z_HUFFMAN_ONLY)[self._strategy]
        self._compressor = zlib.compressobj(self._level, zlib.DEFLATED, -15 if self._nowrap else 15, 8, strategy, dictionary)

    def setStrategy(self, strategy):
        if int(strategy) not in (0, 1, 2):
            raise _IllegalArgumentException()
        self._strategy = int(strategy)

    def setLevel(self, level):
        level = int(level)
        if (level < 0 or level > 9) and level != -1:
            raise _IllegalArgumentException('invalid compression level')
        self._level = level

    def needsInput(self):
        return not self._input and not self._output

    def finish(self):
        self._finish = True

    def finished(self):
        return self._finished and not self._output

    def deflate(self, buffer, *arguments):
        self._check()
        if isinstance(buffer, java_nio.ByteBuffer):
            mode = int(arguments[0]) if arguments else Deflater.NO_FLUSH
            data = self._produce(buffer.remaining(), mode)
            java_nio.put_bytes(buffer, data)
            return len(data)
        offset = int(arguments[0]) if arguments else 0
        length = int(arguments[1]) if len(arguments) > 1 else len(buffer) - offset
        mode = int(arguments[2]) if len(arguments) > 2 else Deflater.NO_FLUSH
        offset, length = java_io._check_range(buffer, offset, length)
        data = self._produce(length, mode)
        java_io.store_bytes(buffer, offset, data)
        return len(data)

    def _produce(self, limit, mode):
        if self._input:
            self._read += len(self._input)
            self._output.extend(self._compressor.compress(self._input))
            self._input = b''
        if self._finish and not self._finished:
            self._output.extend(self._compressor.flush(zlib.Z_FINISH))
            self._finished = True
        elif mode == Deflater.SYNC_FLUSH:
            self._output.extend(self._compressor.flush(zlib.Z_SYNC_FLUSH))
        elif mode == Deflater.FULL_FLUSH:
            self._output.extend(self._compressor.flush(zlib.Z_FULL_FLUSH))
        data = bytes(self._output[:limit])
        del self._output[:limit]
        self._written += len(data)
        return data

    def getAdler(self):
        return 1

    def getTotalIn(self):
        return self._read & 0x7fffffff

    def getTotalOut(self):
        return self._written & 0x7fffffff

    def getBytesRead(self):
        return self._read

    def getBytesWritten(self):
        return self._written

    def reset(self):
        self._check()
        self._input = b''
        self._output = bytearray()
        self._finish = False
        self._finished = False
        self._read = 0
        self._written = 0
        self._new_compressor()

    def end(self):
        self._ended = True
        self._input = b''
        self._output = bytearray()

    def close(self):
        self.end()


@java_class('java.util.zip.Inflater')
class Inflater(JavaObject):
    def __init__(self, nowrap=False):
        self._nowrap = bool(nowrap)
        self._dictionary = None
        self._reset_state()
        self._ended = False

    def _reset_state(self):
        self._decompressor = zlib.decompressobj(-15 if self._nowrap else 15) if self._dictionary is None else zlib.decompressobj(
            -15 if self._nowrap else 15, self._dictionary)
        self._input = b''
        self._output = bytearray()
        self._finished = False
        self._needs_dictionary = False
        self._read = 0
        self._written = 0

    def _check(self):
        if self._ended:
            raise _exc('java.lang.NullPointerException', 'Inflater has been closed')

    def setInput(self, *arguments):
        self._check()
        self._input += _buffer_arguments(arguments)

    def setDictionary(self, *arguments):
        self._check()
        self._dictionary = _buffer_arguments(arguments)
        pending = self._input
        self._decompressor = zlib.decompressobj(-15 if self._nowrap else 15, self._dictionary)
        self._input = pending
        self._needs_dictionary = False

    def getRemaining(self):
        return len(self._input)

    def needsInput(self):
        return not self._input and not self._output and not self._finished

    def needsDictionary(self):
        return self._needs_dictionary

    def finished(self):
        return self._finished and not self._output

    def inflate(self, buffer, *arguments):
        self._check()
        if isinstance(buffer, java_nio.ByteBuffer):
            data = self._produce(buffer.remaining())
            java_nio.put_bytes(buffer, data)
            return len(data)
        offset = int(arguments[0]) if arguments else 0
        length = int(arguments[1]) if len(arguments) > 1 else len(buffer) - offset
        offset, length = java_io._check_range(buffer, offset, length)
        data = self._produce(length)
        java_io.store_bytes(buffer, offset, data)
        return len(data)

    def _produce(self, limit):
        if self._input and not self._finished:
            before = len(self._input)
            try:
                produced = self._decompressor.decompress(self._input)
            except zlib.error as error:
                text = str(error)
                if 'dictionary' in text:
                    self._needs_dictionary = True
                    return b''
                raise DataFormatException(text.split(': ', 1)[-1]) from error
            self._output.extend(produced)
            if self._decompressor.eof:
                self._finished = True
                self._input = self._decompressor.unused_data
            else:
                self._input = self._decompressor.unconsumed_tail
            self._read += before - len(self._input)
        data = bytes(self._output[:limit])
        del self._output[:limit]
        self._written += len(data)
        return data

    def getAdler(self):
        return 1

    def getTotalIn(self):
        return self._read & 0x7fffffff

    def getTotalOut(self):
        return self._written & 0x7fffffff

    def getBytesRead(self):
        return self._read

    def getBytesWritten(self):
        return self._written

    def reset(self):
        self._check()
        self._dictionary = None
        self._reset_state()

    def end(self):
        self._ended = True
        self._input = b''
        self._output = bytearray()

    def close(self):
        self.end()


@java_class('java.util.zip.DeflaterOutputStream')
class DeflaterOutputStream(java_io.FilterOutputStream):
    @property
    def _deflater(self):
        return self.__dict__['def']

    def __init__(self, stream, *arguments):
        java_io.FilterOutputStream.__init__(self, stream)
        deflater = None
        size = 512
        sync_flush = False
        for argument in arguments:
            if isinstance(argument, Deflater):
                deflater = argument
            elif isinstance(argument, bool):
                sync_flush = argument
            elif isinstance(argument, int):
                size = argument
        if size <= 0:
            raise _IllegalArgumentException('buffer size <= 0')
        self._owns_deflater = deflater is None
        self.__dict__['def'] = deflater if deflater is not None else Deflater()
        self._size = size
        self._sync_flush = sync_flush
        self._finished = False

    def _drain(self, mode=Deflater.NO_FLUSH):
        buffer = jvm.array_type('byte')(self._size)
        while True:
            count = self._deflater.deflate(buffer, 0, self._size, mode)
            if count <= 0:
                break
            self.out.write(buffer, 0, count)
            if count < self._size and mode == Deflater.NO_FLUSH:
                break

    def write(self, *arguments):
        if self._finished:
            raise java_io.IOException('write beyond end of stream')
        if len(arguments) == 1 and isinstance(arguments[0], int):
            data = bytes((arguments[0] & 0xff,))
        else:
            buffer, offset, length = java_io._arguments_buffer(arguments)
            offset, length = java_io._check_range(buffer, offset, length)
            data = java_io.read_bytes(buffer, offset, length)
        self.write_python(data)

    def write_python(self, data):
        if not data:
            return
        self._deflater.setInput(java_io._byte_array(data), 0, len(data))
        self._drain()

    def finish(self):
        if not self._deflater.finished():
            self._deflater.finish()
            while not self._deflater.finished():
                self._drain()
        self._finished = True

    def flush(self):
        if self._sync_flush and not self._deflater.finished():
            self._drain(Deflater.SYNC_FLUSH)
        self.out.flush()

    def close(self):
        if self._closed:
            return
        self.finish()
        if self._owns_deflater:
            self._deflater.end()
        self._closed = True
        self.out.close()


@java_class('java.util.zip.InflaterInputStream')
class InflaterInputStream(java_io.FilterInputStream):
    def __init__(self, stream, inflater=None, size=512):
        java_io.FilterInputStream.__init__(self, stream)
        if int(size) <= 0:
            raise _IllegalArgumentException('buffer size <= 0')
        self._owns_inflater = inflater is None
        self.inf = inflater if inflater is not None else Inflater()
        self._size = int(size)
        self._closed = False
        self._eof = False

    def _check(self):
        if self._closed:
            raise java_io.IOException('Stream closed')

    def _fill(self):
        chunk = java_io._chunk(self._source(), self._size)
        if chunk is None:
            return True
        if not chunk:
            raise java_io.EOFException('Unexpected end of ZLIB input stream')
        self.inf.setInput(java_io._byte_array(chunk), 0, len(chunk))
        return True

    def _read_chunk(self, size):
        self._check()
        while not self._eof:
            if self.inf.finished() or self.inf.needsDictionary():
                self._eof = True
                break
            if self.inf.needsInput():
                self._fill()
            data = self.inf._produce(size)
            if data:
                return data
        return b''

    def read(self, *arguments):
        self._check()
        if not arguments:
            data = self._read_chunk(1)
            return data[0] if data else -1
        buffer, offset, length = java_io._arguments_buffer(arguments)
        offset, length = java_io._check_range(buffer, offset, length)
        if length == 0:
            return 0
        try:
            data = self._read_chunk(length)
        except DataFormatException as error:
            raise ZipException(str(error) or 'Invalid ZLIB data format') from error
        if not data:
            return -1
        java_io.store_bytes(buffer, offset, data)
        return len(data)

    def available(self):
        self._check()
        return 0 if self._eof else 1

    def skip(self, count):
        count = int(count)
        if count < 0:
            raise _IllegalArgumentException('negative skip length')
        total = 0
        while total < count:
            data = self._read_chunk(min(512, count - total))
            if not data:
                break
            total += len(data)
        return total

    def markSupported(self):
        return False

    def mark(self, limit):
        pass

    def reset(self):
        raise java_io.IOException('mark/reset not supported')

    def close(self):
        if not self._closed:
            if self._owns_inflater:
                self.inf.end()
            self._closed = True
            self._source().close()


@java_class('java.util.zip.InflaterOutputStream')
class InflaterOutputStream(java_io.FilterOutputStream):
    def __init__(self, stream, inflater=None, size=512):
        java_io.FilterOutputStream.__init__(self, stream)
        self._owns_inflater = inflater is None
        self.inf = inflater if inflater is not None else Inflater()
        self._size = int(size)

    def write(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], int):
            data = bytes((arguments[0] & 0xff,))
        else:
            buffer, offset, length = java_io._arguments_buffer(arguments)
            offset, length = java_io._check_range(buffer, offset, length)
            data = java_io.read_bytes(buffer, offset, length)
        self.write_python(data)

    def write_python(self, data):
        self.inf.setInput(java_io._byte_array(data), 0, len(data))
        while True:
            try:
                produced = self.inf._produce(self._size)
            except DataFormatException as error:
                raise ZipException(str(error) or 'Invalid ZLIB data format') from error
            if not produced:
                break
            java_io._write_bytes(self.out, produced)

    def finish(self):
        self.flush()

    def close(self):
        if self._closed:
            return
        self.finish()
        if self._owns_inflater:
            self.inf.end()
        self._closed = True
        self.out.close()


@java_class('java.util.zip.DeflaterInputStream')
class DeflaterInputStream(java_io.FilterInputStream):
    @property
    def _deflater(self):
        return self.__dict__['def']

    def __init__(self, stream, deflater=None, size=512):
        java_io.FilterInputStream.__init__(self, stream)
        self._owns_deflater = deflater is None
        self.__dict__['def'] = deflater if deflater is not None else Deflater()
        self._size = int(size)
        self._eof = False

    def _read_chunk(self, size):
        while True:
            if self._deflater.finished():
                return b''
            if self._deflater.needsInput() and not self._eof:
                chunk = java_io._chunk(self._source(), self._size)
                if chunk is None:
                    continue
                if not chunk:
                    self._eof = True
                    self._deflater.finish()
                else:
                    self._deflater.setInput(java_io._byte_array(chunk), 0, len(chunk))
            data = self._deflater._produce(size, Deflater.NO_FLUSH)
            if data:
                return data

    def read(self, *arguments):
        if not arguments:
            data = self._read_chunk(1)
            return data[0] if data else -1
        buffer, offset, length = java_io._arguments_buffer(arguments)
        offset, length = java_io._check_range(buffer, offset, length)
        if length == 0:
            return 0
        data = self._read_chunk(length)
        if not data:
            return -1
        java_io.store_bytes(buffer, offset, data)
        return len(data)

    def available(self):
        return 0 if self._deflater.finished() else 1

    def close(self):
        if self._owns_deflater:
            self._deflater.end()
        self._source().close()


@java_class('java.util.zip.CheckedInputStream')
class CheckedInputStream(java_io.FilterInputStream):
    def __init__(self, stream, checksum):
        java_io.FilterInputStream.__init__(self, stream)
        self._checksum = checksum

    def read(self, *arguments):
        if not arguments:
            value = self._source().read()
            if value != -1:
                self._checksum.update(value)
            return value
        buffer, offset, length = java_io._arguments_buffer(arguments)
        count = self._source().read(buffer, offset, length)
        if count > 0:
            self._checksum.update(buffer, int(offset), count)
        return count

    def skip(self, count):
        buffer = jvm.array_type('byte')(512)
        total = 0
        count = int(count)
        while total < count:
            read = self.read(buffer, 0, min(512, count - total))
            if read < 0:
                break
            total += read
        return total

    def getChecksum(self):
        return self._checksum


@java_class('java.util.zip.CheckedOutputStream')
class CheckedOutputStream(java_io.FilterOutputStream):
    def __init__(self, stream, checksum):
        java_io.FilterOutputStream.__init__(self, stream)
        self._checksum = checksum

    def write(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], int):
            self.out.write(arguments[0])
            self._checksum.update(arguments[0])
            return
        buffer, offset, length = java_io._arguments_buffer(arguments)
        self.out.write(buffer, offset, length)
        self._checksum.update(buffer, int(offset), int(length))

    def getChecksum(self):
        return self._checksum


_GZIP_MAGIC = 0x8b1f


@java_class('java.util.zip.GZIPInputStream')
class GZIPInputStream(InflaterInputStream):
    GZIP_MAGIC = _GZIP_MAGIC

    def __init__(self, stream, size=512):
        InflaterInputStream.__init__(self, stream, Inflater(True), size)
        self._owns_inflater = True
        self.crc = CRC32()
        self._member_eof = False
        self._read_header(self._source())

    def _exact(self, source, count):
        data = bytearray()
        while len(data) < count:
            chunk = java_io._chunk(source, count - len(data))
            if chunk is None:
                continue
            if not chunk:
                raise java_io.EOFException()
            data.extend(chunk)
        return bytes(data)

    def _read_header(self, source):
        header = self._exact(source, 10)
        if struct.unpack('<H', header[:2])[0] != _GZIP_MAGIC:
            raise ZipException('Not in GZIP format')
        if header[2] != 8:
            raise ZipException('Unsupported compression method')
        flags = header[3]
        if flags & 4:
            extra = struct.unpack('<H', self._exact(source, 2))[0]
            self._exact(source, extra)
        if flags & 8:
            while self._exact(source, 1) != b'\x00':
                pass
        if flags & 16:
            while self._exact(source, 1) != b'\x00':
                pass
        if flags & 2:
            self._exact(source, 2)
        self.crc.reset()

    def _read_chunk(self, size):
        self._check()
        while True:
            if self._member_eof:
                return b''
            data = InflaterInputStream._read_chunk(self, size)
            if data:
                self.crc.update_python(data)
                return data
            if self._read_trailer():
                self._member_eof = True
                return b''

    def _read_trailer(self):
        remaining = self.inf._input
        source = self._source()
        trailer = remaining[:8]
        if len(trailer) < 8:
            trailer += self._exact(source, 8 - len(trailer))
            rest = b''
        else:
            rest = remaining[8:]
        crc, size = struct.unpack('<II', trailer)
        if crc != self.crc.getValue() or size != (self.inf.getBytesWritten() & 0xffffffff):
            raise ZipException('Corrupt GZIP trailer')
        if rest or source.available() > 0:
            prefix = java_io.ByteArrayInputStream(rest) if rest else None
            next_source = java_io.SequenceInputStream(prefix, source) if prefix is not None else source
            try:
                self._read_header(next_source)
            except (java_io.EOFException, ZipException):
                return True
            self.inf = Inflater(True)
            self._eof = False
            self.__dict__['in'] = next_source
            return False
        return True


@java_class('java.util.zip.GZIPOutputStream')
class GZIPOutputStream(DeflaterOutputStream):
    def __init__(self, stream, *arguments):
        size = 512
        sync_flush = False
        for argument in arguments:
            if isinstance(argument, bool):
                sync_flush = argument
            elif isinstance(argument, int):
                size = argument
        DeflaterOutputStream.__init__(self, stream, Deflater(Deflater.DEFAULT_COMPRESSION, True), size, sync_flush)
        self._owns_deflater = True
        self.crc = CRC32()
        header = bytes((0x1f, 0x8b, 8, 0, 0, 0, 0, 0, 0, 0xff))
        self.out.write(java_io._byte_array(header), 0, len(header))

    def write_python(self, data):
        DeflaterOutputStream.write_python(self, data)
        self.crc.update_python(data)

    def finish(self):
        if self._finished:
            return
        DeflaterOutputStream.finish(self)
        trailer = struct.pack('<II', self.crc.getValue(), self._deflater.getBytesRead() & 0xffffffff)
        self.out.write(java_io._byte_array(trailer), 0, len(trailer))


def _dos_time(milliseconds):
    if milliseconds is None or milliseconds < 0:
        return None
    moment = datetime.datetime.fromtimestamp(milliseconds / 1000.0)
    if moment.year < 1980:
        moment = datetime.datetime(1980, 1, 1)
    return (moment.year, moment.month, moment.day, moment.hour, moment.minute, moment.second)


@java_class('java.util.zip.ZipEntry')
class ZipEntry(jvm.require_class('java.lang.Cloneable')._python_class):
    STORED = 0
    DEFLATED = 8

    def __init__(self, source):
        if source is None:
            raise _exc('java.lang.NullPointerException', 'name')
        if isinstance(source, ZipEntry):
            self.__dict__.update(source.__dict__)
            return
        name = str(source)
        if len(name.encode('utf-8')) > 0xffff:
            raise _IllegalArgumentException('entry name too long')
        self._name = name
        self._time = -1
        self._size = -1
        self._compressed = -1
        self._crc = -1
        self._method = -1
        self._extra = None
        self._comment = None
        self._offset = 0

    def getName(self):
        return self._name

    def isDirectory(self):
        return self._name.endswith('/')

    def getTime(self):
        return self._time

    def setTime(self, value):
        self._time = int(value)

    def getLastModifiedTime(self):
        if self._time == -1:
            return None
        from onegram.emulation import java_nio_file
        return java_nio_file.FileTime.fromMillis(self._time)

    def setLastModifiedTime(self, value):
        self._time = value.toMillis()
        return self

    def getSize(self):
        return self._size

    def setSize(self, value):
        if int(value) < 0:
            raise _IllegalArgumentException('invalid entry size')
        self._size = int(value)

    def getCompressedSize(self):
        return self._compressed

    def setCompressedSize(self, value):
        self._compressed = int(value)

    def getCrc(self):
        return self._crc

    def setCrc(self, value):
        if int(value) < 0 or int(value) > 0xffffffff:
            raise _IllegalArgumentException('invalid entry crc-32')
        self._crc = int(value)

    def getMethod(self):
        return self._method

    def setMethod(self, value):
        if int(value) not in (0, 8):
            raise _IllegalArgumentException('invalid compression method')
        self._method = int(value)

    def getExtra(self):
        return None if self._extra is None else java_io._byte_array(self._extra)

    def setExtra(self, value):
        self._extra = None if value is None else _bytes_of(value)

    def getComment(self):
        return self._comment

    def setComment(self, value):
        self._comment = value

    def clone(self):
        return ZipEntry(self)

    def hashCode(self):
        from onegram.emulation.java_lang_core import String
        return String.hashCode(self._name)

    def toString(self):
        return self._name


def _entry_from_info(info, entry_type=ZipEntry):
    entry = entry_type(info.filename)
    entry._time = int(time.mktime(info.date_time + (0, 0, -1)) * 1000)
    entry._size = info.file_size
    entry._compressed = info.compress_size
    entry._crc = info.CRC
    entry._method = ZipEntry.DEFLATED if info.compress_type == zipfile.ZIP_DEFLATED else ZipEntry.STORED
    entry._extra = info.extra or None
    entry._comment = info.comment.decode('utf-8', 'replace') if info.comment else None
    entry._offset = info.header_offset
    return entry


@java_class('java.util.zip.ZipInputStream')
class ZipInputStream(java_io.InputStream):
    def __init__(self, stream, charset=None):
        if stream is None:
            raise _exc('java.lang.NullPointerException', 'in is null')
        self._stream = stream
        self._encoding = java_io._codec(charset)
        self._entry = None
        self._data = None
        self._position = 0
        self._closed = False
        self._pending = b''
        self._done = False

    def _check(self):
        if self._closed:
            raise java_io.IOException('Stream closed')

    def _exact(self, count):
        data = bytearray(self._pending[:count])
        self._pending = self._pending[count:]
        while len(data) < count:
            chunk = java_io._chunk(self._stream, max(4096, count - len(data)))
            if chunk is None:
                continue
            if not chunk:
                raise java_io.EOFException('Unexpected end of ZLIB input stream')
            data.extend(chunk)
        if len(data) > count:
            self._pending = bytes(data[count:]) + self._pending
            data = data[:count]
        return bytes(data)

    def _unread(self, data):
        self._pending = bytes(data) + self._pending

    def _next_raw(self, size):
        if self._pending:
            data, self._pending = self._pending, b''
            return data
        while True:
            chunk = java_io._chunk(self._stream, size)
            if chunk is not None:
                return chunk

    def _try_exact(self, count):
        try:
            return self._exact(count)
        except java_io.EOFException:
            return None

    def createZipEntry(self, name):
        return ZipEntry(name)

    def getNextEntry(self):
        self._check()
        if self._entry is not None:
            self.closeEntry()
        if self._done:
            return None
        signature = self._try_exact(4)
        if signature is None or struct.unpack('<I', signature)[0] != 0x04034b50:
            self._done = True
            return None
        header = self._exact(26)
        (version, flags, method, mod_time, mod_date, crc, compressed, size, name_length, extra_length) = struct.unpack('<HHHHHIIIHH', header)
        raw_name = self._exact(name_length)
        extra = self._exact(extra_length)
        name = raw_name.decode('utf-8' if flags & 0x800 else self._encoding, 'replace')
        entry = self.createZipEntry(name)
        entry._method = method
        entry._extra = extra or None
        try:
            moment = datetime.datetime(((mod_date >> 9) & 0x7f) + 1980, max(1, (mod_date >> 5) & 0x0f), max(1, mod_date & 0x1f),
                                       (mod_time >> 11) & 0x1f, (mod_time >> 5) & 0x3f, (mod_time & 0x1f) * 2)
            entry._time = int(time.mktime(moment.timetuple()) * 1000)
        except ValueError:
            entry._time = -1
        descriptor = bool(flags & 0x08)
        if method == ZipEntry.STORED:
            if descriptor and size == 0:
                raise ZipException('only DEFLATED entries can have EXT descriptor')
            data = self._exact(size)
            if zlib.crc32(data) & 0xffffffff != crc:
                raise ZipException('invalid entry CRC (expected 0x%x but got 0x%x)' % (crc, zlib.crc32(data) & 0xffffffff))
        elif method == ZipEntry.DEFLATED:
            decompressor = zlib.decompressobj(-15)
            output = bytearray()
            while not decompressor.eof:
                chunk = self._next_raw(4096)
                if not chunk:
                    raise java_io.EOFException('Unexpected end of ZLIB input stream')
                try:
                    output.extend(decompressor.decompress(chunk))
                except zlib.error as error:
                    raise ZipException(str(error)) from error
            self._unread(decompressor.unused_data)
            data = bytes(output)
            if descriptor:
                marker = self._exact(4)
                if struct.unpack('<I', marker)[0] == 0x08074b50:
                    crc, compressed, size = struct.unpack('<III', self._exact(12))
                else:
                    crc = struct.unpack('<I', marker)[0]
                    compressed, size = struct.unpack('<II', self._exact(8))
            if len(data) != size:
                raise ZipException('invalid entry size (expected %d but got %d bytes)' % (size, len(data)))
            if zlib.crc32(data) & 0xffffffff != crc:
                raise ZipException('invalid entry CRC (expected 0x%x but got 0x%x)' % (crc, zlib.crc32(data) & 0xffffffff))
        else:
            raise ZipException('invalid compression method')
        entry._crc = crc
        entry._size = size
        entry._compressed = compressed
        self._entry = entry
        self._data = data
        self._position = 0
        return entry

    def _finish_entry(self):
        self._entry = None
        self._data = None
        self._position = 0

    def closeEntry(self):
        self._check()
        self._finish_entry()

    def available(self):
        self._check()
        return 1 if self._entry is not None and self._position < len(self._data) else 0

    def read(self, *arguments):
        self._check()
        if self._entry is None:
            return -1 if not arguments else (0 if len(arguments) == 3 and int(arguments[2]) == 0 else -1)
        if not arguments:
            if self._position >= len(self._data):
                self._finish_entry()
                return -1
            value = self._data[self._position]
            self._position += 1
            return value
        buffer, offset, length = java_io._arguments_buffer(arguments)
        offset, length = java_io._check_range(buffer, offset, length)
        if length == 0:
            return 0
        if self._position >= len(self._data):
            self._finish_entry()
            return -1
        data = self._data[self._position:self._position + length]
        self._position += len(data)
        java_io.store_bytes(buffer, offset, data)
        return len(data)

    def _read_chunk(self, size):
        if self._entry is None:
            return b''
        data = self._data[self._position:self._position + size]
        if not data:
            self._finish_entry()
        self._position += len(data)
        return data

    def skip(self, count):
        count = int(count)
        if count < 0:
            raise _IllegalArgumentException('negative skip length')
        if self._entry is None:
            return 0
        skipped = min(count, len(self._data) - self._position)
        self._position += skipped
        return skipped

    def close(self):
        if not self._closed:
            self._closed = True
            self._stream.close()


class _StreamWriter(object):
    def __init__(self, stream):
        self._stream = stream
        self._position = 0

    def write(self, data):
        java_io._write_bytes(self._stream, bytes(data))
        self._position += len(data)
        return len(data)

    def tell(self):
        return self._position

    def flush(self):
        self._stream.flush()

    def seekable(self):
        return False


@java_class('java.util.zip.ZipOutputStream')
class ZipOutputStream(DeflaterOutputStream):
    STORED = 0
    DEFLATED = 8

    def __init__(self, stream, charset=None):
        java_io.FilterOutputStream.__init__(self, stream)
        self._encoding = java_io._codec(charset)
        self._writer = _StreamWriter(stream)
        self._archive = zipfile.ZipFile(self._writer, 'w', zipfile.ZIP_DEFLATED)
        self._method = ZipEntry.DEFLATED
        self._level = -1
        self._entry = None
        self._handle = None
        self._comment = None
        self._names = set()
        self._finished = False
        self.__dict__['def'] = Deflater(-1, True)
        self._owns_deflater = True

    def setComment(self, comment):
        if comment is not None and len(comment.encode(self._encoding)) > 0xffff:
            raise _IllegalArgumentException('ZIP file comment too long.')
        self._comment = comment

    def setMethod(self, method):
        if int(method) not in (0, 8):
            raise _IllegalArgumentException('invalid compression method')
        self._method = int(method)

    def setLevel(self, level):
        level = int(level)
        if (level < 0 or level > 9) and level != -1:
            raise _IllegalArgumentException('invalid compression level')
        self._level = level

    def putNextEntry(self, entry):
        if self._finished:
            raise java_io.IOException('Stream closed')
        if self._entry is not None:
            self.closeEntry()
        if entry.getName() in self._names:
            raise ZipException('duplicate entry: ' + entry.getName())
        method = entry.getMethod() if entry.getMethod() != -1 else self._method
        if method == ZipEntry.STORED and (entry.getSize() == -1 or entry.getCrc() == -1):
            if entry.getSize() == -1 and entry.getCompressedSize() != -1:
                entry.setSize(entry.getCompressedSize())
            if entry.getSize() == -1 or entry.getCrc() == -1:
                raise ZipException('STORED entry missing size, compressed size, or crc-32')
        self._names.add(entry.getName())
        info = zipfile.ZipInfo(entry.getName(), _dos_time(entry.getTime() if entry.getTime() != -1 else int(time.time() * 1000)))
        info.compress_type = zipfile.ZIP_DEFLATED if method == ZipEntry.DEFLATED else zipfile.ZIP_STORED
        if self._level != -1 and method == ZipEntry.DEFLATED:
            info._compresslevel = self._level
        if entry._extra:
            info.extra = entry._extra
        if entry.getComment():
            info.comment = entry.getComment().encode('utf-8')
        self._entry = entry
        self._entry_method = method
        self._entry_crc = 0
        self._entry_size = 0
        self._handle = self._archive.open(info, 'w', force_zip64=False)

    def write(self, *arguments):
        if len(arguments) == 1 and isinstance(arguments[0], int):
            data = bytes((arguments[0] & 0xff,))
        else:
            buffer, offset, length = java_io._arguments_buffer(arguments)
            offset, length = java_io._check_range(buffer, offset, length)
            data = java_io.read_bytes(buffer, offset, length)
        self.write_python(data)

    def write_python(self, data):
        if self._entry is None:
            raise ZipException('no current ZIP entry')
        self._handle.write(bytes(data))
        self._entry_crc = zlib.crc32(bytes(data), self._entry_crc)
        self._entry_size += len(data)

    def closeEntry(self):
        if self._entry is None:
            return
        entry = self._entry
        if self._entry_method == ZipEntry.STORED:
            if entry.getSize() != self._entry_size:
                self._handle.close()
                self._entry = None
                raise ZipException('invalid entry size (expected %d but got %d bytes)' % (entry.getSize(), self._entry_size))
            if entry.getCrc() != (self._entry_crc & 0xffffffff):
                self._handle.close()
                self._entry = None
                raise ZipException('invalid entry crc-32 (expected 0x%x but got 0x%x)' % (entry.getCrc(), self._entry_crc & 0xffffffff))
        self._handle.close()
        entry._size = self._entry_size
        entry._crc = self._entry_crc & 0xffffffff
        self._entry = None
        self._handle = None

    def finish(self):
        if self._finished:
            return
        if self._entry is not None:
            self.closeEntry()
        if self._comment is not None:
            self._archive.comment = self._comment.encode(self._encoding)
        self._archive.close()
        self._finished = True

    def flush(self):
        self.out.flush()

    def close(self):
        if self._closed:
            return
        self.finish()
        self._closed = True
        self.out.close()


@java_class('java.util.zip.ZipFile')
class ZipFile(java_io.Closeable):
    OPEN_READ = 1
    OPEN_DELETE = 4

    def __init__(self, source, *arguments):
        mode = ZipFile.OPEN_READ
        charset = None
        for argument in arguments:
            if isinstance(argument, int) and not isinstance(argument, bool):
                mode = argument
            elif argument is not None:
                charset = argument
        self._path = source.getPath() if isinstance(source, java_io.File) else str(source)
        self._encoding = java_io._codec(charset)
        try:
            self._archive = zipfile.ZipFile(self._path, 'r', metadata_encoding=self._encoding)
        except FileNotFoundError as error:
            raise java_io.FileNotFoundException('%s (No such file or directory)' % self._path) from error
        except zipfile.BadZipFile as error:
            raise ZipException('zip file is empty' if os.path.getsize(self._path) == 0 else 'error in opening zip file') from error
        except OSError as error:
            raise java_io.IOException(str(error)) from error
        self._lock = threading.Lock()
        self._closed = False
        if mode & ZipFile.OPEN_DELETE:
            try:
                os.remove(self._path)
            except OSError:
                pass

    def _check(self):
        if self._closed:
            raise _IllegalStateException('zip file closed')

    def _wrap(self, info):
        return _entry_from_info(info)

    def getName(self):
        return self._path

    def getComment(self):
        self._check()
        comment = self._archive.comment
        return comment.decode(self._encoding, 'replace') if comment else None

    def getEntry(self, name):
        self._check()
        if name is None:
            raise _exc('java.lang.NullPointerException', 'name')
        try:
            return self._wrap(self._archive.getinfo(name))
        except KeyError:
            try:
                return self._wrap(self._archive.getinfo(name + '/'))
            except KeyError:
                return None

    def entries(self):
        self._check()
        from onegram.emulation.java_util_collections import Collections
        return Collections.enumeration(jcollections.ArrayList([self._wrap(info) for info in self._archive.infolist()]))

    def stream(self):
        self._check()
        from onegram import jstreams
        return jstreams.Stream.of_iterable([self._wrap(info) for info in self._archive.infolist()])

    def size(self):
        self._check()
        return len(self._archive.infolist())

    def getInputStream(self, entry):
        self._check()
        if entry is None:
            raise _exc('java.lang.NullPointerException', 'entry')
        try:
            with self._lock:
                data = self._archive.read(entry.getName())
        except KeyError:
            return None
        except zipfile.BadZipFile as error:
            raise ZipException(str(error)) from error
        return java_io.ByteArrayInputStream(data)

    def close(self):
        if not self._closed:
            self._closed = True
            self._archive.close()

