import codecs
import struct

from onegram import jvm
from onegram.jvm import JavaObject, java_class


def _exception(name, base_name):
    base = jvm.require_class(base_name)._python_class
    return jvm.register(type(name.rsplit('.', 1)[-1], (base,), {'java_name': name, '__module__': __name__}), name)


BufferOverflowException = _exception('java.nio.BufferOverflowException', 'java.lang.RuntimeException')
BufferUnderflowException = _exception('java.nio.BufferUnderflowException', 'java.lang.RuntimeException')
ReadOnlyBufferException = _exception('java.nio.ReadOnlyBufferException', 'java.lang.UnsupportedOperationException')
InvalidMarkException = _exception('java.nio.InvalidMarkException', 'java.lang.IllegalStateException')
CharacterCodingException = _exception('java.nio.charset.CharacterCodingException', 'java.io.IOException')
UnsupportedCharsetException = _exception('java.nio.charset.UnsupportedCharsetException', 'java.lang.IllegalArgumentException')
IllegalCharsetNameException = _exception('java.nio.charset.IllegalCharsetNameException', 'java.lang.IllegalArgumentException')


@java_class('java.nio.ByteOrder')
class ByteOrder(JavaObject):
    def __init__(self, name, code):
        self._name = name
        self._code = code

    @staticmethod
    def nativeOrder():
        import sys
        return ByteOrder.LITTLE_ENDIAN if sys.byteorder == 'little' else ByteOrder.BIG_ENDIAN

    def toString(self):
        return self._name


ByteOrder.BIG_ENDIAN = ByteOrder('BIG_ENDIAN', '>')
ByteOrder.LITTLE_ENDIAN = ByteOrder('LITTLE_ENDIAN', '<')


class _ByteStore(object):
    def __init__(self, data):
        self.data = data

    @staticmethod
    def wrap(source):
        if isinstance(source, bytearray):
            return _ByteStore(source)
        java = getattr(type(source), '__javaclass__', None)
        if java is not None and java.isArray():
            return _ArrayStore(source)
        return _ByteStore(bytearray(bytes(source)))

    def __len__(self):
        return len(self.data)

    def read(self, start, length):
        return bytes(self.data[start:start + length])

    def write(self, start, values):
        self.data[start:start + len(values)] = values

    def array(self):
        return jvm.array_type('byte')([value - 256 if value > 127 else value for value in self.data])


class _ArrayStore(_ByteStore):
    def read(self, start, length):
        return bytes(value & 0xff for value in self.data[start:start + length])

    def write(self, start, values):
        for offset, value in enumerate(values):
            self.data[start + offset] = value - 256 if value > 127 else value

    def array(self):
        return self.data


@java_class('java.nio.Buffer')
class Buffer(JavaObject):
    _unit = 1

    def _setup(self, capacity, position=0, limit=None, mark=-1, read_only=False):
        self._capacity = capacity
        self._position = position
        self._limit = capacity if limit is None else limit
        self._mark = mark
        self._read_only = read_only

    def capacity(self):
        return self._capacity

    def position(self, *arguments):
        if not arguments:
            return self._position
        value = int(arguments[0])
        if value < 0 or value > self._limit:
            raise jvm.require_class('java.lang.IllegalArgumentException')._python_class('newPosition > limit: (%d > %d)' % (value, self._limit))
        if self._mark > value:
            self._mark = -1
        self._position = value
        return self

    def limit(self, *arguments):
        if not arguments:
            return self._limit
        value = int(arguments[0])
        if value < 0 or value > self._capacity:
            raise jvm.require_class('java.lang.IllegalArgumentException')._python_class('newLimit > capacity: (%d > %d)' % (value, self._capacity))
        self._limit = value
        if self._position > value:
            self._position = value
        if self._mark > value:
            self._mark = -1
        return self

    def mark(self):
        self._mark = self._position
        return self

    def reset(self):
        if self._mark < 0:
            raise InvalidMarkException()
        self._position = self._mark
        return self

    def clear(self):
        self._position = 0
        self._limit = self._capacity
        self._mark = -1
        return self

    def flip(self):
        self._limit = self._position
        self._position = 0
        self._mark = -1
        return self

    def rewind(self):
        self._position = 0
        self._mark = -1
        return self

    def remaining(self):
        return max(0, self._limit - self._position)

    def hasRemaining(self):
        return self._position < self._limit

    def isReadOnly(self):
        return self._read_only

    def isDirect(self):
        return False

    def _next(self, count=1):
        if self._limit - self._position < count:
            raise BufferUnderflowException()
        position = self._position
        self._position += count
        return position

    def _next_put(self, count=1):
        if self._read_only:
            raise ReadOnlyBufferException()
        if self._limit - self._position < count:
            raise BufferOverflowException()
        position = self._position
        self._position += count
        return position

    def _check(self, index, count=1):
        index = int(index)
        if index < 0 or count > self._limit - index:
            raise jvm.require_class('java.lang.IndexOutOfBoundsException')._python_class('index=%d out of bounds (limit=%d)' % (index, self._limit))
        return index


_FORMATS = {'Short': ('h', 2), 'Char': ('H', 2), 'Int': ('i', 4), 'Long': ('q', 8), 'Float': ('f', 4), 'Double': ('d', 8)}


class ByteBuffer(Buffer):
    def __init__(self, store, offset, capacity, position=0, limit=None, read_only=False, order=None, direct=False):
        self._store = store
        self._offset = offset
        self._order = order or ByteOrder.BIG_ENDIAN
        self._direct = direct
        self._setup(capacity, position, limit, -1, read_only)

    @staticmethod
    def allocate(capacity):
        if capacity < 0:
            raise jvm.require_class('java.lang.IllegalArgumentException')._python_class('capacity < 0: (%d < 0)' % capacity)
        return ByteBuffer(_ByteStore(bytearray(int(capacity))), 0, int(capacity))

    @staticmethod
    def allocateDirect(capacity):
        result = ByteBuffer.allocate(capacity)
        result._direct = True
        return result

    @staticmethod
    def wrap(source, offset=0, length=None):
        store = _ByteStore.wrap(source)
        if length is None:
            return ByteBuffer(store, 0, len(store))
        offset, length = int(offset), int(length)
        if offset < 0 or length < 0 or offset + length > len(store):
            raise jvm.require_class('java.lang.IndexOutOfBoundsException')._python_class()
        return ByteBuffer(store, 0, len(store), offset, offset + length)

    def isDirect(self):
        return self._direct

    def hasArray(self):
        return not self._read_only and not self._direct

    def array(self):
        if self._read_only:
            raise ReadOnlyBufferException()
        if self._direct:
            raise jvm.require_class('java.lang.UnsupportedOperationException')._python_class()
        return self._store.array()

    def arrayOffset(self):
        if self._read_only:
            raise ReadOnlyBufferException()
        return self._offset

    def order(self, *arguments):
        if not arguments:
            return self._order
        self._order = arguments[0]
        return self

    def _read(self, index, length):
        return self._store.read(self._offset + index, length)

    def _write(self, index, data):
        self._store.write(self._offset + index, data)

    def get(self, *arguments):
        if not arguments:
            return _signed(self._read(self._next(), 1)[0])
        first = arguments[0]
        if isinstance(first, int) and not isinstance(first, bool):
            if len(arguments) == 1:
                return _signed(self._read(self._check(first), 1)[0])
            index, destination = int(first), arguments[1]
            offset = int(arguments[2]) if len(arguments) > 2 else 0
            length = int(arguments[3]) if len(arguments) > 3 else len(destination) - offset
            self._check(index, length)
            for position, value in enumerate(self._read(index, length)):
                destination[offset + position] = _signed(value)
            return self
        destination = first
        offset = int(arguments[1]) if len(arguments) > 1 else 0
        length = int(arguments[2]) if len(arguments) > 2 else len(destination) - offset
        if length > self.remaining():
            raise BufferUnderflowException()
        start = self._next(length)
        for position, value in enumerate(self._read(start, length)):
            destination[offset + position] = _signed(value)
        return self

    def put(self, *arguments):
        first = arguments[0]
        if isinstance(first, ByteBuffer):
            if first is self:
                raise jvm.require_class('java.lang.IllegalArgumentException')._python_class('The source buffer is this buffer')
            length = first.remaining()
            data = first._read(first._next(length), length)
            self._write(self._next_put(length), data)
            return self
        if isinstance(first, int) and not isinstance(first, bool):
            if len(arguments) == 1:
                self._write(self._next_put(), bytes([first & 0xff]))
                return self
            second = arguments[1]
            if isinstance(second, int) and not isinstance(second, bool):
                if self._read_only:
                    raise ReadOnlyBufferException()
                self._write(self._check(first), bytes([second & 0xff]))
                return self
            index, source = int(first), second
            offset = int(arguments[2]) if len(arguments) > 2 else 0
            length = int(arguments[3]) if len(arguments) > 3 else len(source) - offset
            if self._read_only:
                raise ReadOnlyBufferException()
            self._check(index, length)
            self._write(index, bytes(value & 0xff for value in source[offset:offset + length]))
            return self
        source = first
        offset = int(arguments[1]) if len(arguments) > 1 else 0
        length = int(arguments[2]) if len(arguments) > 2 else len(source) - offset
        if length > self.remaining():
            raise BufferOverflowException()
        data = bytes(value & 0xff for value in source[offset:offset + length])
        self._write(self._next_put(length), data)
        return self

    def _pack(self, kind, value):
        code, size = _FORMATS[kind]
        if kind == 'Char':
            value = ord(value) if isinstance(value, str) else int(value)
        return struct.pack(self._order._code + code, _coerce(code, value)), size

    def _unpack(self, kind, data):
        code, _size = _FORMATS[kind]
        value = struct.unpack(self._order._code + code, data)[0]
        return chr(value) if kind == 'Char' else value

    def slice(self, *arguments):
        if arguments:
            index, length = int(arguments[0]), int(arguments[1])
            self._check(index, length)
            return ByteBuffer(self._store, self._offset + index, length, 0, length, self._read_only, ByteOrder.BIG_ENDIAN, self._direct)
        remaining = self.remaining()
        return ByteBuffer(self._store, self._offset + self._position, remaining, 0, remaining, self._read_only, ByteOrder.BIG_ENDIAN, self._direct)

    def duplicate(self):
        result = ByteBuffer(self._store, self._offset, self._capacity, self._position, self._limit, self._read_only, self._order, self._direct)
        result._mark = self._mark
        return result

    def asReadOnlyBuffer(self):
        result = self.duplicate()
        result._read_only = True
        return result

    def compact(self):
        if self._read_only:
            raise ReadOnlyBufferException()
        remaining = self.remaining()
        data = self._read(self._position, remaining)
        self._write(0, data)
        self._position = remaining
        self._limit = self._capacity
        self._mark = -1
        return self

    def _view(self, kind):
        size = _FORMATS[kind][1]
        return _TYPED[kind](self, kind, self._offset + self._position, self.remaining() // size, self._order)

    def asShortBuffer(self):
        return self._view('Short')

    def asCharBuffer(self):
        return self._view('Char')

    def asIntBuffer(self):
        return self._view('Int')

    def asLongBuffer(self):
        return self._view('Long')

    def asFloatBuffer(self):
        return self._view('Float')

    def asDoubleBuffer(self):
        return self._view('Double')

    def compareTo(self, other):
        left = self._read(self._position, self.remaining())
        right = other._read(other._position, other.remaining())
        for a, b in zip(left, right):
            if _signed(a) != _signed(b):
                return _signed(a) - _signed(b)
        return len(left) - len(right)

    def equals(self, other):
        return isinstance(other, ByteBuffer) and self.remaining() == other.remaining() and self.compareTo(other) == 0

    def hashCode(self):
        value = 1
        data = self._read(self._position, self.remaining())
        for byte in reversed(data):
            value = (31 * value + _signed(byte)) & 0xffffffff
        return value - (1 << 32) if value & 0x80000000 else value

    def toString(self):
        return 'java.nio.%s[pos=%d lim=%d cap=%d]' % ('DirectByteBuffer' if self._direct else 'HeapByteBuffer', self._position, self._limit, self._capacity)


def _signed(value):
    return value - 256 if value > 127 else value


def _coerce(code, value):
    if code in 'fd':
        return float(value)
    bits = {'h': 16, 'H': 16, 'i': 32, 'q': 64}[code]
    value = int(value) & ((1 << bits) - 1)
    if code == 'H':
        return value
    return value - (1 << bits) if value >> (bits - 1) else value


def _accessors(kind):
    code, size = _FORMATS[kind]

    def get(self, *arguments):
        if arguments:
            index = self._check(arguments[0], size)
        else:
            index = self._next(size)
        return self._unpack(kind, self._read(index, size))

    def put(self, *arguments):
        if len(arguments) == 2:
            if self._read_only:
                raise ReadOnlyBufferException()
            index = self._check(arguments[0], size)
            value = arguments[1]
        else:
            index = self._next_put(size)
            value = arguments[0]
        data, _size = self._pack(kind, value)
        self._write(index, data)
        return self
    setattr(ByteBuffer, 'get' + kind, get)
    setattr(ByteBuffer, 'put' + kind, put)


for _kind in _FORMATS:
    _accessors(_kind)
jvm.register(ByteBuffer, 'java.nio.ByteBuffer')
jvm.register(type('HeapByteBuffer', (ByteBuffer,), {'__module__': __name__}), 'java.nio.HeapByteBuffer')
MappedByteBuffer = jvm.register(type('MappedByteBuffer', (ByteBuffer,), {'__module__': __name__, 'load': lambda self: self, 'isLoaded': lambda self: True, 'force': lambda self, *arguments: self}), 'java.nio.MappedByteBuffer')


class _TypedBuffer(Buffer):
    def __init__(self, source, kind, offset, capacity, order, position=0, limit=None, read_only=None):
        self._source = source
        self._kind = kind
        self._offset = offset
        self._order_value = order
        self._size = _FORMATS[kind][1]
        self._setup(capacity, position, limit, -1, source._read_only if read_only is None else read_only)

    def order(self):
        return self._order_value

    def _address(self, index):
        return self._offset + index * self._size

    def _get_at(self, index):
        data = self._source._store.read(self._address(index), self._size)
        code = _FORMATS[self._kind][0]
        value = struct.unpack(self._order_value._code + code, data)[0]
        return chr(value) if self._kind == 'Char' else value

    def _put_at(self, index, value):
        code = _FORMATS[self._kind][0]
        if self._kind == 'Char':
            value = ord(value) if isinstance(value, str) else int(value)
        self._source._store.write(self._address(index), struct.pack(self._order_value._code + code, _coerce(code, value)))

    def get(self, *arguments):
        if not arguments:
            return self._get_at(self._next())
        first = arguments[0]
        if isinstance(first, int) and not isinstance(first, bool):
            return self._get_at(self._check(first))
        destination = first
        offset = int(arguments[1]) if len(arguments) > 1 else 0
        length = int(arguments[2]) if len(arguments) > 2 else len(destination) - offset
        if length > self.remaining():
            raise BufferUnderflowException()
        for position in range(length):
            destination[offset + position] = self._get_at(self._next())
        return self

    def put(self, *arguments):
        first = arguments[0]
        if len(arguments) == 2 and isinstance(first, int) and not isinstance(first, bool) and not isinstance(arguments[1], (list, tuple)):
            if self._read_only:
                raise ReadOnlyBufferException()
            self._put_at(self._check(first), arguments[1])
            return self
        if isinstance(first, (list, tuple, str)):
            offset = int(arguments[1]) if len(arguments) > 1 else 0
            length = int(arguments[2]) if len(arguments) > 2 else len(first) - offset
            if length > self.remaining():
                raise BufferOverflowException()
            for position in range(length):
                self._put_at(self._next_put(), first[offset + position])
            return self
        if isinstance(first, _TypedBuffer):
            while first.hasRemaining():
                self._put_at(self._next_put(), first.get())
            return self
        self._put_at(self._next_put(), first)
        return self

    def slice(self):
        remaining = self.remaining()
        return _TYPED[self._kind](self._source, self._kind, self._address(self._position), remaining, self._order_value, 0, remaining, self._read_only)

    def duplicate(self):
        return _TYPED[self._kind](self._source, self._kind, self._offset, self._capacity, self._order_value, self._position, self._limit, self._read_only)

    def asReadOnlyBuffer(self):
        result = self.duplicate()
        result._read_only = True
        return result

    def hasArray(self):
        return False

    def toString(self):
        if self._kind == 'Char':
            return ''.join(self._get_at(index) for index in range(self._position, self._limit))
        return 'java.nio.ByteBufferAs%sBuffer[pos=%d lim=%d cap=%d]' % (self._kind, self._position, self._limit, self._capacity)

    def length(self):
        return self.remaining()

    def charAt(self, index):
        return self._get_at(self._position + int(index))


_TYPED = {}
for _kind in _FORMATS:
    _TYPED[_kind] = jvm.register(type(_kind + 'Buffer', (_TypedBuffer,), {'__module__': __name__}), 'java.nio.%sBuffer' % _kind)


def _typed_allocate(kind):
    def allocate(capacity):
        size = _FORMATS[kind][1]
        backing = ByteBuffer.allocate(int(capacity) * size).order(ByteOrder.nativeOrder())
        return backing._view(kind)

    def wrap(values, offset=0, length=None):
        values = list(values)
        buffer = allocate(len(values))
        buffer.put(values)
        buffer.clear()
        if length is not None:
            buffer.position(int(offset))
            buffer.limit(int(offset) + int(length))
        return buffer
    cls = jvm.require_class('java.nio.%sBuffer' % kind)._python_class
    cls.allocate = staticmethod(allocate)
    cls.wrap = staticmethod(wrap)


for _kind in _FORMATS:
    _typed_allocate(_kind)

CharBuffer = jvm.require_class('java.nio.CharBuffer')._python_class
_char_wrap = CharBuffer.wrap


def _char_buffer_wrap(values, *arguments):
    if isinstance(values, str):
        buffer = _char_wrap(list(values))
        if len(arguments) == 2:
            buffer.position(int(arguments[0]))
            buffer.limit(int(arguments[1]))
        buffer._read_only = True
        return buffer
    return _char_wrap(values, *arguments)


CharBuffer.wrap = staticmethod(_char_buffer_wrap)


_ALIASES = {'utf-8': 'UTF-8', 'utf8': 'UTF-8', 'us-ascii': 'US-ASCII', 'ascii': 'US-ASCII', 'iso-8859-1': 'ISO-8859-1', 'latin1': 'ISO-8859-1',
            'iso8859_1': 'ISO-8859-1', 'utf-16': 'UTF-16', 'utf-16be': 'UTF-16BE', 'utf-16le': 'UTF-16LE', 'utf-32': 'UTF-32',
            'windows-1251': 'windows-1251', 'cp1251': 'windows-1251', 'windows-1252': 'windows-1252', 'koi8-r': 'KOI8-R'}


@java_class('java.nio.charset.Charset')
class Charset(JavaObject):
    _cache = {}

    def __init__(self, name):
        self._name = name
        self._codec = codecs.lookup(name).name

    @staticmethod
    def forName(name):
        key = str(name).strip()
        canonical = _ALIASES.get(key.lower(), key)
        cached = Charset._cache.get(canonical)
        if cached is not None:
            return cached
        try:
            codecs.lookup(canonical)
        except LookupError:
            raise UnsupportedCharsetException(key)
        result = Charset(canonical)
        Charset._cache[canonical] = result
        return result

    @staticmethod
    def defaultCharset():
        return Charset.forName('UTF-8')

    @staticmethod
    def isSupported(name):
        try:
            Charset.forName(name)
            return True
        except UnsupportedCharsetException:
            return False

    def name(self):
        return self._name

    displayName = name

    def codec(self):
        return self._codec

    def encode(self, value):
        text = value.toString() if hasattr(value, 'toString') and not isinstance(value, str) else str(value)
        data = text.encode(self._codec, 'replace' if self._codec != 'utf-8' else 'surrogatepass')
        return ByteBuffer.wrap(bytearray(data))

    def decode(self, buffer):
        data = buffer._read(buffer._position, buffer.remaining())
        buffer._position = buffer._limit
        return _char_buffer_wrap(data.decode(self._codec, 'replace'))

    def toString(self):
        return self._name

    def equals(self, other):
        return isinstance(other, Charset) and other._codec == self._codec

    def hashCode(self):
        return hash(self._codec) & 0x7fffffff


@java_class('java.nio.charset.StandardCharsets')
class StandardCharsets(JavaObject):
    pass


StandardCharsets.UTF_8 = Charset.forName('UTF-8')
StandardCharsets.US_ASCII = Charset.forName('US-ASCII')
StandardCharsets.ISO_8859_1 = Charset.forName('ISO-8859-1')
StandardCharsets.UTF_16 = Charset.forName('UTF-16')
StandardCharsets.UTF_16BE = Charset.forName('UTF-16BE')
StandardCharsets.UTF_16LE = Charset.forName('UTF-16LE')


def remaining_bytes(buffer):
    if not isinstance(buffer, ByteBuffer):
        raise jvm.require_class('java.lang.IllegalArgumentException')._python_class('Expected a java.nio.ByteBuffer')
    return buffer._read(buffer.position(), buffer.remaining())


def take_bytes(buffer, count):
    count = min(int(count), buffer.remaining())
    return buffer._read(buffer._next(count), count)


def put_bytes(buffer, data):
    buffer._write(buffer._next_put(len(data)), bytes(data))


def element_size(buffer):
    if isinstance(buffer, ByteBuffer):
        return 1
    if isinstance(buffer, _TypedBuffer):
        return buffer._size
    raise jvm.require_class('java.lang.RuntimeException')._python_class('unsupported Buffer subclass')


def read_raw(buffer, count):
    if isinstance(buffer, ByteBuffer):
        return buffer._read(buffer.position(), count)
    return buffer._source._store.read(buffer._address(buffer.position()), count)


def write_raw(buffer, data):
    if isinstance(buffer, ByteBuffer):
        if buffer._read_only:
            raise ReadOnlyBufferException()
        buffer._write(buffer.position(), bytes(data))
        return
    if buffer._read_only:
        raise ReadOnlyBufferException()
    buffer._source._store.write(buffer._address(buffer.position()), bytes(data))


def charset_codec(value):
    if value is None:
        return 'utf-8'
    if isinstance(value, Charset):
        return value.codec()
    return Charset.forName(str(value)).codec()


MalformedInputException = _exception('java.nio.charset.MalformedInputException', 'java.nio.charset.CharacterCodingException')
UnmappableCharacterException = _exception('java.nio.charset.UnmappableCharacterException', 'java.nio.charset.CharacterCodingException')
CoderMalfunctionError = _exception('java.nio.charset.CoderMalfunctionError', 'java.lang.Error')


def _coding_exception(cls, length):
    error = cls('Input length = %d' % length)
    error._input_length = length
    return error


def _input_length(self):
    return self._input_length


MalformedInputException.getInputLength = _input_length
UnmappableCharacterException.getInputLength = _input_length


@java_class('java.nio.charset.CodingErrorAction')
class CodingErrorAction(JavaObject):
    def __init__(self, name):
        self._name = name

    def toString(self):
        return self._name


CodingErrorAction.IGNORE = CodingErrorAction('IGNORE')
CodingErrorAction.REPLACE = CodingErrorAction('REPLACE')
CodingErrorAction.REPORT = CodingErrorAction('REPORT')


@java_class('java.nio.charset.CoderResult')
class CoderResult(JavaObject):
    _UNDERFLOW, _OVERFLOW, _MALFORMED, _UNMAPPABLE = range(4)
    _NAMES = ('UNDERFLOW', 'OVERFLOW', 'MALFORMED', 'UNMAPPABLE')

    def __init__(self, kind, length=0):
        self._kind = kind
        self._length = length

    def isUnderflow(self):
        return self._kind == CoderResult._UNDERFLOW

    def isOverflow(self):
        return self._kind == CoderResult._OVERFLOW

    def isError(self):
        return self._kind >= CoderResult._MALFORMED

    def isMalformed(self):
        return self._kind == CoderResult._MALFORMED

    def isUnmappable(self):
        return self._kind == CoderResult._UNMAPPABLE

    def length(self):
        if not self.isError():
            raise jvm.require_class('java.lang.UnsupportedOperationException')._python_class()
        return self._length

    def throwException(self):
        if self._kind == CoderResult._UNDERFLOW:
            raise BufferUnderflowException()
        if self._kind == CoderResult._OVERFLOW:
            raise BufferOverflowException()
        if self._kind == CoderResult._MALFORMED:
            raise _coding_exception(MalformedInputException, self._length)
        raise _coding_exception(UnmappableCharacterException, self._length)

    def toString(self):
        name = CoderResult._NAMES[self._kind]
        return name + ('[%d]' % self._length if self.isError() else '')

    @staticmethod
    def malformedForLength(length):
        if int(length) <= 0:
            raise jvm.require_class('java.lang.IllegalArgumentException')._python_class('Non-positive length')
        return CoderResult(CoderResult._MALFORMED, int(length))

    @staticmethod
    def unmappableForLength(length):
        if int(length) <= 0:
            raise jvm.require_class('java.lang.IllegalArgumentException')._python_class('Non-positive length')
        return CoderResult(CoderResult._UNMAPPABLE, int(length))


CoderResult.UNDERFLOW = CoderResult(CoderResult._UNDERFLOW)
CoderResult.OVERFLOW = CoderResult(CoderResult._OVERFLOW)


def _units(text):
    from onegram.emulation.java_lang_core import utf16
    return utf16(text)


def _compose_units(units):
    from onegram.emulation.java_lang_core import compose
    return compose(units)


def _char_put(buffer, units):
    buffer.put(units)


def _char_take(buffer, count):
    return ''.join(buffer.get() for _ in range(count))


def _byte_length(codec, character):
    return len(character.encode(codec, 'surrogatepass'))


class _Coder(JavaObject):
    _RESET, _CODING, _END, _FLUSHED = range(4)

    def _setup(self, charset, average, maximum):
        self._charset = charset
        self._average = average
        self._maximum = maximum
        self._malformed = CodingErrorAction.REPORT
        self._unmappable = CodingErrorAction.REPORT
        self._state = _Coder._RESET

    def charset(self):
        return self._charset

    def malformedInputAction(self):
        return self._malformed

    def unmappableCharacterAction(self):
        return self._unmappable

    def onMalformedInput(self, action):
        if action is None:
            raise jvm.require_class('java.lang.IllegalArgumentException')._python_class('Null action')
        self._malformed = action
        return self

    def onUnmappableCharacter(self, action):
        if action is None:
            raise jvm.require_class('java.lang.IllegalArgumentException')._python_class('Null action')
        self._unmappable = action
        return self

    def reset(self):
        self._state = _Coder._RESET
        self._pending = b'' if isinstance(self, CharsetDecoder) else ''
        return self

    def _begin(self, end_of_input):
        if self._state == _Coder._FLUSHED or (self._state == _Coder._END and not end_of_input):
            raise jvm.require_class('java.lang.IllegalStateException')._python_class('Current state = %s, new state = %s' % (
                ('RESET', 'CODING', 'END', 'FLUSHED')[self._state], 'CODING_END' if end_of_input else 'CODING'))
        self._state = _Coder._END if end_of_input else _Coder._CODING


@java_class('java.nio.charset.CharsetDecoder')
class CharsetDecoder(_Coder):
    def __init__(self, charset, average=1.0, maximum=1.0):
        self._setup(charset, float(average), float(maximum))
        self._replacement = '\ufffd'
        self._pending = b''

    def averageCharsPerByte(self):
        return self._average

    def maxCharsPerByte(self):
        return self._maximum

    def replacement(self):
        return self._replacement

    def replaceWith(self, replacement):
        if not replacement:
            raise jvm.require_class('java.lang.IllegalArgumentException')._python_class('Empty replacement')
        self._replacement = str(replacement)
        return self

    def isAutoDetecting(self):
        return False

    def decode(self, *arguments):
        if len(arguments) == 1:
            source = arguments[0]
            self.reset()
            output = []
            data = take_bytes(source, source.remaining())
            text = self._decode_all(data, output)
            self._state = _Coder._FLUSHED
            return CharBuffer.wrap(list(text)) if text else CharBuffer.allocate(0)
        source, target, end_of_input = arguments
        self._begin(bool(end_of_input))
        return self._decode_into(source, target, bool(end_of_input))

    def _decode_all(self, data, output):
        codec = self._charset.codec()
        position = 0
        while position < len(data):
            try:
                text = data[position:].decode(codec, 'strict')
                output.append(text)
                break
            except UnicodeDecodeError as error:
                output.append(data[position:position + error.start].decode(codec, 'strict'))
                length = max(1, error.end - error.start)
                action = self._malformed
                if action is CodingErrorAction.REPORT:
                    raise _coding_exception(MalformedInputException, length)
                if action is CodingErrorAction.REPLACE:
                    output.append(self._replacement)
                position += error.start + length
        return ''.join(_units(piece) for piece in output)

    def _decode_into(self, source, target, end_of_input):
        codec = self._charset.codec()
        data = source._read(source.position(), source.remaining())
        decoder = codecs.getincrementaldecoder(codec)('strict')
        try:
            text = decoder.decode(data, final=end_of_input)
            consumed = len(data) - len(decoder.getstate()[0])
            failure = None
        except UnicodeDecodeError as error:
            text = data[:error.start].decode(codec, 'strict')
            consumed = error.start
            failure = max(1, error.end - error.start)
        room = target.remaining()
        used = 0
        written = 0
        for character in text:
            units = _units(character)
            if written + len(units) > room:
                source.position(source.position() + used)
                return CoderResult.OVERFLOW
            _char_put(target, units)
            written += len(units)
            used += _byte_length(codec, character)
        used = consumed
        source.position(source.position() + used)
        if failure is not None:
            action = self._malformed
            if action is CodingErrorAction.REPORT:
                return CoderResult.malformedForLength(failure)
            if action is CodingErrorAction.REPLACE:
                if target.remaining() < len(self._replacement):
                    return CoderResult.OVERFLOW
                _char_put(target, self._replacement)
            source.position(source.position() + failure)
            return self._decode_into(source, target, end_of_input)
        return CoderResult.UNDERFLOW

    def flush(self, target):
        if self._state == _Coder._END:
            self._state = _Coder._FLUSHED
            return CoderResult.UNDERFLOW
        if self._state != _Coder._FLUSHED:
            raise jvm.require_class('java.lang.IllegalStateException')._python_class('Current state = %s, new state = FLUSHED' % (
                ('RESET', 'CODING', 'END', 'FLUSHED')[self._state]))
        return CoderResult.UNDERFLOW

    def detectedCharset(self):
        raise jvm.require_class('java.lang.UnsupportedOperationException')._python_class()


@java_class('java.nio.charset.CharsetEncoder')
class CharsetEncoder(_Coder):
    def __init__(self, charset, average=1.0, maximum=1.0, replacement=None):
        self._setup(charset, float(average), float(maximum))
        self._replacement = b'?' if replacement is None else bytes(value & 0xff for value in replacement)
        self._pending = ''

    def averageBytesPerChar(self):
        return self._average

    def maxBytesPerChar(self):
        return self._maximum

    def replacement(self):
        return jvm.array_type('byte')([value - 256 if value > 127 else value for value in self._replacement])

    def replaceWith(self, replacement):
        if replacement is None or len(replacement) == 0:
            raise jvm.require_class('java.lang.IllegalArgumentException')._python_class('Empty replacement')
        self._replacement = bytes(value & 0xff for value in replacement)
        return self

    def isLegalReplacement(self, replacement):
        try:
            bytes(value & 0xff for value in replacement).decode(self._charset.codec(), 'strict')
            return True
        except UnicodeDecodeError:
            return False

    def canEncode(self, value):
        text = value if isinstance(value, str) else (value.toString() if hasattr(value, 'toString') else str(value))
        try:
            _compose_units(text).encode(self._charset.codec(), 'strict')
            return True
        except UnicodeEncodeError:
            return False

    def _text_of(self, source):
        return ''.join(source.get() for _ in range(source.remaining()))

    def encode(self, *arguments):
        if len(arguments) == 1:
            source = arguments[0]
            self.reset()
            units = self._text_of(source)
            codec = self._charset.codec()
            output = bytearray()
            text = _compose_units(units)
            position = 0
            while position < len(text):
                try:
                    output.extend(text[position:].encode(codec, 'strict'))
                    break
                except UnicodeEncodeError as error:
                    output.extend(text[position:position + error.start].encode(codec, 'strict'))
                    length = max(1, error.end - error.start)
                    lone = all('\ud800' <= character <= '\udfff' for character in text[position + error.start:position + error.start + length])
                    action = self._malformed if lone else self._unmappable
                    if action is CodingErrorAction.REPORT:
                        raise _coding_exception(MalformedInputException if lone else UnmappableCharacterException, length)
                    if action is CodingErrorAction.REPLACE:
                        output.extend(self._replacement)
                    position += error.start + length
            self._state = _Coder._FLUSHED
            return ByteBuffer.wrap(output)
        source, target, end_of_input = arguments
        self._begin(bool(end_of_input))
        codec = self._charset.codec()
        while source.hasRemaining():
            unit = source.get(source.position())
            if '\ud800' <= unit <= '\udbff':
                if source.remaining() < 2:
                    if not end_of_input:
                        return CoderResult.UNDERFLOW
                    return self._encode_error(source, target, 1, True)
                low = source.get(source.position() + 1)
                if not '\udc00' <= low <= '\udfff':
                    return self._encode_error(source, target, 1, True)
                character = _compose_units(unit + low)
                count = 2
            elif '\udc00' <= unit <= '\udfff':
                return self._encode_error(source, target, 1, True)
            else:
                character = unit
                count = 1
            try:
                data = character.encode(codec, 'strict')
            except UnicodeEncodeError:
                result = self._encode_error(source, target, count, False)
                if result is not None:
                    return result
                continue
            if target.remaining() < len(data):
                return CoderResult.OVERFLOW
            put_bytes(target, data)
            source.position(source.position() + count)
        return CoderResult.UNDERFLOW

    def _encode_error(self, source, target, length, malformed):
        action = self._malformed if malformed else self._unmappable
        if action is CodingErrorAction.REPORT:
            return CoderResult.malformedForLength(length) if malformed else CoderResult.unmappableForLength(length)
        if action is CodingErrorAction.REPLACE:
            if target.remaining() < len(self._replacement):
                return CoderResult.OVERFLOW
            put_bytes(target, self._replacement)
        source.position(source.position() + length)
        return None

    def flush(self, target):
        if self._state == _Coder._END:
            self._state = _Coder._FLUSHED
            return CoderResult.UNDERFLOW
        if self._state != _Coder._FLUSHED:
            raise jvm.require_class('java.lang.IllegalStateException')._python_class('Current state = %s, new state = FLUSHED' % (
                ('RESET', 'CODING', 'END', 'FLUSHED')[self._state]))
        return CoderResult.UNDERFLOW


_CODER_SIZES = {'utf-8': (1.0, 1.0, 1.1, 3.0), 'ascii': (1.0, 1.0, 1.0, 1.0), 'latin-1': (1.0, 1.0, 1.0, 1.0), 'utf-16': (0.5, 1.0, 2.0, 4.0),
                'utf-16-be': (0.5, 1.0, 2.0, 2.0), 'utf-16-le': (0.5, 1.0, 2.0, 2.0), 'utf-32': (0.25, 1.0, 4.0, 4.0)}


def _new_decoder(self):
    sizes = _CODER_SIZES.get(self._codec, (1.0, 1.0, 1.0, 4.0))
    return CharsetDecoder(self, sizes[0], sizes[1])


def _new_encoder(self):
    sizes = _CODER_SIZES.get(self._codec, (1.0, 1.0, 1.0, 4.0))
    return CharsetEncoder(self, sizes[2], sizes[3])


def _can_encode(self):
    return True


def _aliases(self):
    from onegram import jcollections
    return jcollections.HashSet([alias for alias, name in _ALIASES.items() if name == self._name and alias != self._name.lower()])


def _available_charsets():
    from onegram import jcollections
    result = jcollections.TreeMap()
    for name in sorted(set(_ALIASES.values())):
        result.put(name, Charset.forName(name))
    return result


def _compare_charset(self, other):
    left, right = self._name.lower(), other._name.lower()
    return (left > right) - (left < right)


Charset.newDecoder = _new_decoder
Charset.newEncoder = _new_encoder
Charset.canEncode = _can_encode
Charset.aliases = _aliases
Charset.availableCharsets = staticmethod(_available_charsets)
Charset.compareTo = _compare_charset
Charset.isRegistered = lambda self: True
